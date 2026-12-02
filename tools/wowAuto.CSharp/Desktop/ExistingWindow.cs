using System.Diagnostics;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
using WowAuto.Protocol;

namespace WowAuto.Desktop;

internal static class ExistingWindow
{
    private const int Restore = 9;
    private const uint EnabledPopup = 6;

    public static bool TryActivate()
    {
        // The session-specific, current-user command pipe identifies the existing client.
        using var pipe = new NamedPipeClientStream(".", Wire.PipeName, PipeDirection.InOut, PipeOptions.CurrentUserOnly);
        try { pipe.Connect(100); }
        catch (Exception error) when (error is TimeoutException or IOException or UnauthorizedAccessException) { return false; }

        if (!GetNamedPipeServerProcessId(pipe.SafePipeHandle, out int processId))
            return false;

        IntPtr window;
        try
        {
            using var process = Process.GetProcessById(processId);
            window = process.MainWindowHandle;
        }
        catch (Exception error) when (error is ArgumentException or InvalidOperationException) { return false; }
        if (window == IntPtr.Zero)
            return false;

        if (IsIconic(window) && !ShowWindowAsync(window, Restore))
            return false;

        // An open modal dialog owns input while the main window is disabled.
        IntPtr popup = GetWindow(window, EnabledPopup);
        SetForegroundWindow(popup != IntPtr.Zero && IsWindowVisible(popup) ? popup : window);
        return true;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GetNamedPipeServerProcessId(SafePipeHandle pipe, out int processId);
    [DllImport("user32.dll")]
    private static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")]
    private static extern bool ShowWindowAsync(IntPtr window, int command);
    [DllImport("user32.dll")]
    private static extern IntPtr GetWindow(IntPtr window, uint command);
    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr window);
}
