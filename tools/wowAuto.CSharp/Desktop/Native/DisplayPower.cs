using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace WowAuto.Desktop;

internal sealed class DisplayPower
{
    private const byte PowerMode = 0xD6;
    private const uint PowerOn = 0x01, DpmsOff = 0x04;
    // The Philips 32M2N5800 enumerates as "Generic PnP Monitor" on this connection.
    private const string PhilipsDeviceId = @"MONITOR\PHLC400\";
    private KeyboardWake? keyboard;
    private Task? operation;

    public async Task TurnOffUntilKey()
    {
        if (operation is not null)
            return;
        // Filter by Windows hardware ID before registering input or opening any DDC/CI handles.
        nint monitor = FindPhilipsMonitor();
        if (monitor == 0)
            return;
        using var wake = new KeyboardWake();
        keyboard = wake;
        try
        {
            operation = Task.Run(() => PowerCycle(monitor, wake.Requested));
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

    private static async Task PowerCycle(nint monitor, Task wake)
    {
        if (wake.IsCompleted || !IsPhilips(monitor))
            return;
        if (!GetNumberOfPhysicalMonitorsFromHMONITOR(monitor, out uint count) || count != 1)
            throw new InvalidOperationException("无法单独控制飞利浦 32M2N5800，已跳过熄屏。");
        var physical = new PhysicalMonitor[count];
        if (!GetPhysicalMonitorsFromHMONITOR(monitor, count, physical))
            throw new Win32Exception(Marshal.GetLastWin32Error(), "无法打开飞利浦 32M2N5800 的 DDC/CI 接口。");
        try
        {
            nint handle = physical[0].Handle;
            if (!SupportsDpms(handle))
                throw new InvalidOperationException("飞利浦 32M2N5800 未提供 DDC/CI 待机和唤醒控制。");
            // The capabilities request can take seconds. Recheck the target before writing.
            if (wake.IsCompleted || !IsPhilips(monitor))
                return;
            try
            {
                if (!SetVCPFeature(handle, PowerMode, DpmsOff))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "无法关闭飞利浦 32M2N5800（DDC/CI D6=04）。");
                await wake.ConfigureAwait(false);
            }
            finally
            {
                // A DDC write can reach the monitor before the driver reports an error.
                if (!await RestoreMonitor(handle).ConfigureAwait(false))
                    throw new InvalidOperationException("无法通过 DDC/CI 唤醒飞利浦 32M2N5800。请按显示器的电源键恢复画面。");
            }
        }
        finally
        {
            _ = DestroyPhysicalMonitors(count, physical);
        }
    }

    private static nint FindPhilipsMonitor()
    {
        var logical = new List<nint>();
        if (!EnumDisplayMonitors(0, 0, (monitor, _, _, _) => { logical.Add(monitor); return true; }, 0))
            return 0;
        return logical.FirstOrDefault(IsPhilips);
    }

    private static bool IsPhilips(nint monitor)
    {
        var info = new MonitorInfo { Size = (uint)Marshal.SizeOf<MonitorInfo>() };
        if (!GetMonitorInfo(monitor, ref info))
            return false;

        const uint Active = 1;
        bool found = false;
        var device = new DisplayDevice { Size = (uint)Marshal.SizeOf<DisplayDevice>() };
        for (uint i = 0; EnumDisplayDevices(info.Device, i, ref device, 0); i++)
        {
            if ((device.StateFlags & Active) == 0)
                continue;
            // Skip mirrored outputs when the physical target would be ambiguous.
            if (found || !device.DeviceId.StartsWith(PhilipsDeviceId, StringComparison.OrdinalIgnoreCase))
                return false;
            found = true;
        }
        return found;
    }

    private static bool SupportsDpms(nint monitor)
    {
        if (!GetCapabilitiesStringLength(monitor, out uint length) || length == 0)
            return false;
        var capabilities = new StringBuilder(checked((int)length));
        if (!CapabilitiesRequestAndCapabilitiesReply(monitor, capabilities, length))
            return false;
        Match power = Regex.Match(capabilities.ToString(), @"\bD6\s*\(([^()]*)\)", RegexOptions.IgnoreCase);
        string[] values = power.Groups[1].Value.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        return values.Contains("01") && values.Contains("04");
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

    [StructLayout(LayoutKind.Sequential)]
    private struct NativeRect
    {
        public int Left, Top, Right, Bottom;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct MonitorInfo
    {
        public uint Size;
        public NativeRect Monitor, Work;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DisplayDevice
    {
        public uint Size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Description;
        public uint StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceId;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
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
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool GetMonitorInfo(nint monitor, ref MonitorInfo info);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool EnumDisplayDevices(string device, uint index, ref DisplayDevice display, uint flags);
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
