using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace WowAuto.Desktop;

internal sealed class DisplayPower
{
    private const byte PowerMode = 0xD6;
    private const uint PowerOn = 0x01, DpmsOff = 0x04, DisplayOff = 0x05;
    private KeyboardWake? keyboard;
    private Task? operation;

    public async Task TurnOffUntilKey()
    {
        if (operation is not null)
            return;
        using var wake = new KeyboardWake();
        keyboard = wake;
        try
        {
            operation = Task.Run(() => PowerCycle(wake.Requested));
            await operation;
        }
        finally
        {
            keyboard = null;
            operation = null;
        }
    }

    public async Task Restore()
    {
        keyboard?.RequestWake();
        // The button handler reports errors from the same operation.
        if (operation is { } pending)
            await pending.ConfigureAwait(ConfigureAwaitOptions.SuppressThrowing);
    }

    private static async Task PowerCycle(Task wake)
    {
        var logical = new List<nint>();
        if (!EnumDisplayMonitors(0, 0, (monitor, _, _, _) => { logical.Add(monitor); return true; }, 0) || logical.Count == 0)
            throw new InvalidOperationException("当前 Windows 会话没有可控制的显示器。");

        var groups = new List<PhysicalMonitor[]>();
        var targets = new List<(PhysicalMonitor Display, uint OffValue)>();
        var changed = new List<PhysicalMonitor>();
        try
        {
            foreach (nint monitor in logical)
            {
                if (wake.IsCompleted)
                    return;
                if (!GetNumberOfPhysicalMonitorsFromHMONITOR(monitor, out uint count) || count == 0)
                    throw new InvalidOperationException("当前连接无法访问显示器的 DDC/CI 电源接口。");
                var physical = new PhysicalMonitor[count];
                if (!GetPhysicalMonitorsFromHMONITOR(monitor, count, physical))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "无法打开显示器的 DDC/CI 接口。");
                groups.Add(physical);
                foreach (PhysicalMonitor display in physical)
                {
                    if (wake.IsCompleted)
                        return;
                    if (ReadPowerOffValue(display.Handle) is not uint offValue)
                        throw new InvalidOperationException($"显示器「{display.Description}」需要通过当前连接提供 DDC/CI 的熄屏和亮屏控制。");
                    targets.Add((display, offValue));
                }
            }

            foreach (var (display, offValue) in targets)
            {
                if (wake.IsCompleted)
                    return;
                // A DDC write can reach the monitor before the driver reports an error.
                changed.Add(display);
                if (!SetVCPFeature(display.Handle, PowerMode, offValue))
                    throw new Win32Exception(Marshal.GetLastWin32Error(),
                        $"无法关闭显示器「{display.Description}」（DDC/CI D6={offValue:X2}）。");
            }
            await wake.ConfigureAwait(false);
        }
        finally
        {
            var failed = new List<string>();
            try
            {
                foreach (PhysicalMonitor display in changed)
                    if (!await RestoreMonitor(display.Handle).ConfigureAwait(false))
                        failed.Add(display.Description);
            }
            finally
            {
                foreach (PhysicalMonitor[] group in groups)
                    _ = DestroyPhysicalMonitors((uint)group.Length, group);
            }
            if (failed.Count > 0)
                throw new InvalidOperationException($"无法通过 DDC/CI 唤醒显示器「{string.Join("、", failed)}」。请按显示器的电源键恢复画面。");
        }
    }

    private static uint? ReadPowerOffValue(nint monitor)
    {
        if (!GetCapabilitiesStringLength(monitor, out uint length) || length == 0)
            return null;
        var capabilities = new StringBuilder(checked((int)length));
        if (!CapabilitiesRequestAndCapabilitiesReply(monitor, capabilities, length))
            return null;
        return SelectPowerOffValue(capabilities.ToString());
    }

    private static uint? SelectPowerOffValue(string capabilities)
    {
        Match power = Regex.Match(capabilities, @"\bD6\s*\(([^()]*)\)", RegexOptions.IgnoreCase);
        string[] values = power.Groups[1].Value.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        if (!values.Contains("01"))
            return null;
        if (values.Contains("04"))
            return DpmsOff;
        // D6 also defines a write-only display-off command, advertised by monitors such as the XG32UCWG.
        return values.Contains("05") ? DisplayOff : null;
    }

    private static async Task<bool> RestoreMonitor(nint monitor)
    {
        if (SetVCPFeature(monitor, PowerMode, PowerOn))
            return true;
        for (int retry = 0; retry < 2; retry++)
        {
            await Task.Delay(200).ConfigureAwait(false);
            if (SetVCPFeature(monitor, PowerMode, PowerOn))
                return true;
        }
        return false;
    }

    private sealed class KeyboardWake : NativeWindow, IDisposable
    {
        private const int WmInput = 0x00FF, WmPowerBroadcast = 0x0218, WmSessionChange = 0x02B1;
        private const int SessionConsoleDisconnect = 2, SessionRemoteDisconnect = 4, SessionLogoff = 6, SessionLock = 7;
        private const int PowerSuspend = 4;
        private const uint InputSink = 0x00000100, RemoveInput = 0x00000001, ReadRawInput = 0x10000003;
        private const uint KeyboardDevice = 1, KeyReleased = 1;
        private static readonly uint HeaderSize = (uint)Marshal.SizeOf<RawInputHeader>();
        private static readonly uint KeyboardSize = (uint)Marshal.SizeOf<RawKeyboardInput>();
        private readonly TaskCompletionSource wake = new(TaskCreationOptions.RunContinuationsAsynchronously);
        private bool inputRegistered, sessionRegistered;

        public KeyboardWake()
        {
            CreateHandle(new CreateParams());
            try
            {
                inputRegistered = RegisterKeyboard(InputSink, Handle);
                if (!inputRegistered)
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "无法监听实体键盘，已取消熄屏。");
                sessionRegistered = WTSRegisterSessionNotification(Handle, 0);
                if (!sessionRegistered)
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "无法监听 Windows 会话锁定，已取消熄屏。");
            }
            catch
            {
                Dispose();
                throw;
            }
        }

        public Task Requested => wake.Task;

        public void RequestWake() => wake.TrySetResult();

        protected override void WndProc(ref Message message)
        {
            if (message.Msg == WmInput && !Requested.IsCompleted)
            {
                uint size = KeyboardSize;
                uint read = GetRawInputData(message.LParam, ReadRawInput, out RawKeyboardInput input, ref size, HeaderSize);
                // SendInput does not supply a physical keyboard device.
                if (read == KeyboardSize && input.Header.Type == KeyboardDevice && input.Header.Device != 0 &&
                    (input.Flags & KeyReleased) == 0)
                    RequestWake();
            }
            else if ((message.Msg == WmSessionChange && message.WParam is SessionConsoleDisconnect or SessionRemoteDisconnect or SessionLogoff or SessionLock) ||
                     (message.Msg == WmPowerBroadcast && message.WParam == PowerSuspend))
                RequestWake();
            base.WndProc(ref message);
        }

        public void Dispose()
        {
            if (sessionRegistered)
                _ = WTSUnRegisterSessionNotification(Handle);
            if (inputRegistered)
                _ = RegisterKeyboard(RemoveInput, 0);
            DestroyHandle();
        }

        private static bool RegisterKeyboard(uint flags, nint window) =>
            RegisterRawInputDevices([new RawInputDevice { UsagePage = 0x01, Usage = 0x06, Flags = flags, Target = window }],
                1, (uint)Marshal.SizeOf<RawInputDevice>());
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct PhysicalMonitor
    {
        public nint Handle;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Description;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RawInputDevice
    {
        public ushort UsagePage, Usage;
        public uint Flags;
        public nint Target;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RawInputHeader
    {
        public uint Type, Size;
        public nint Device, WParam;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RawKeyboardInput
    {
        public RawInputHeader Header;
        public ushort MakeCode, Flags, Reserved, VirtualKey;
        public uint Message, ExtraInformation;
    }

    private delegate bool MonitorCallback(nint monitor, nint deviceContext, nint rect, nint data);
    [DllImport("user32.dll")] private static extern bool EnumDisplayMonitors(nint dc, nint clip, MonitorCallback callback, nint data);
    [DllImport("dxva2.dll")] private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(nint monitor, out uint count);
    [DllImport("dxva2.dll", SetLastError = true)] private static extern bool GetPhysicalMonitorsFromHMONITOR(nint monitor, uint count, [Out] PhysicalMonitor[] displays);
    [DllImport("dxva2.dll")] private static extern bool DestroyPhysicalMonitors(uint count, PhysicalMonitor[] displays);
    [DllImport("dxva2.dll")] private static extern bool GetCapabilitiesStringLength(nint monitor, out uint length);
    [DllImport("dxva2.dll", ExactSpelling = true, CharSet = CharSet.Ansi)] private static extern bool CapabilitiesRequestAndCapabilitiesReply(nint monitor, StringBuilder capabilities, uint length);
    [DllImport("dxva2.dll", SetLastError = true)] private static extern bool SetVCPFeature(nint monitor, byte code, uint value);
    [DllImport("user32.dll", SetLastError = true)] private static extern bool RegisterRawInputDevices(RawInputDevice[] devices, uint count, uint size);
    [DllImport("user32.dll")] private static extern uint GetRawInputData(nint input, uint command, out RawKeyboardInput data, ref uint size, uint headerSize);
    [DllImport("wtsapi32.dll", SetLastError = true)] private static extern bool WTSRegisterSessionNotification(nint window, uint flags);
    [DllImport("wtsapi32.dll")] private static extern bool WTSUnRegisterSessionNotification(nint window);
}
