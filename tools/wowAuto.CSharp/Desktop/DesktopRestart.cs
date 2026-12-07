using System.Diagnostics;
using System.Globalization;
using System.Text;

namespace WowAuto.Desktop;

internal static class DesktopRestart
{
    public static void AfterExit(string executable, string workingDirectory, string? dataRoot)
    {
        // A separate process waits for Windows to release the old executable image.
        using var current = Process.GetCurrentProcess();
        var helper = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"))
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            WorkingDirectory = workingDirectory
        };
        foreach (string option in new[] { "-NoLogo", "-NoProfile", "-NonInteractive", "-EncodedCommand",
                     Convert.ToBase64String(Encoding.Unicode.GetBytes(LaunchAfterExit)) })
            helper.ArgumentList.Add(option);
        helper.Environment["WOWAUTO_RESTART_PID"] = current.Id.ToString(CultureInfo.InvariantCulture);
        helper.Environment["WOWAUTO_RESTART_STARTED"] = current.StartTime.ToUniversalTime().Ticks.ToString(CultureInfo.InvariantCulture);
        helper.Environment["WOWAUTO_RESTART_EXE"] = executable;
        helper.Environment["WOWAUTO_RESTART_ARGS"] = dataRoot is null ? "" : "--data-root " + QuotePath(dataRoot);

        using var child = Process.Start(helper) ?? throw new InvalidOperationException("无法启动重启进程。");
    }

    private static string QuotePath(string path)
    {
        // Windows paths cannot contain quotes. Double trailing backslashes before the closing quote.
        int trailing = path.Length - path.TrimEnd('\\').Length;
        return "\"" + path + new string('\\', trailing) + "\"";
    }

    private const string LaunchAfterExit = """
        $ErrorActionPreference = 'Stop'
        try {
            $previous = $null
            try { $previous = [Diagnostics.Process]::GetProcessById([int]$env:WOWAUTO_RESTART_PID) }
            catch [ArgumentException] {}
            if ($previous) {
                try {
                    if (!$previous.WaitForExit(0) -and
                        $previous.StartTime.ToUniversalTime().Ticks -eq [long]$env:WOWAUTO_RESTART_STARTED -and
                        !$previous.WaitForExit(30000)) {
                        throw '旧版 wowAuto 尚未退出。'
                    }
                } catch [InvalidOperationException] {
                    if (!$previous.HasExited) { throw }
                } finally { $previous.Dispose() }
            }

            $start = [Diagnostics.ProcessStartInfo]::new()
            $start.FileName = $env:WOWAUTO_RESTART_EXE
            $start.Arguments = [string]$env:WOWAUTO_RESTART_ARGS
            $start.WorkingDirectory = [Environment]::CurrentDirectory
            $start.UseShellExecute = $false
            foreach ($key in 'WOWAUTO_RESTART_PID', 'WOWAUTO_RESTART_STARTED', 'WOWAUTO_RESTART_EXE', 'WOWAUTO_RESTART_ARGS') {
                $start.EnvironmentVariables.Remove($key)
            }
            $wait = [Diagnostics.Stopwatch]::StartNew()
            while ($true) {
                try {
                    $next = [Diagnostics.Process]::Start($start)
                    $next.Dispose()
                    break
                } catch {
                    $cause = $_.Exception.GetBaseException()
                    if ($wait.ElapsedMilliseconds -ge 10000 -or
                        $cause -isnot [ComponentModel.Win32Exception] -or $cause.NativeErrorCode -notin 2, 3, 5, 32, 33) {
                        throw
                    }
                    Start-Sleep -Milliseconds 200
                }
            }
        } catch {
            Add-Type -AssemblyName System.Windows.Forms
            [void][Windows.Forms.MessageBox]::Show($_.Exception.GetBaseException().Message, 'wowAuto 重启失败',
                [Windows.Forms.MessageBoxButtons]::OK, [Windows.Forms.MessageBoxIcon]::Error)
        }
        """;
}
