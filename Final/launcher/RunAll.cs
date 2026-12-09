// AUI Club, Event & Facility Management System - run_all.exe
// Runs run_all.ps1 with Windows PowerShell in this window (the same thing run_all.bat does).
// If run_all.ps1 is not next to the exe, PowerShell looks for the project folder.
// Build: C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /out:..\run_all.exe RunAll.cs
using System;
using System.Diagnostics;
using System.IO;

class RunAll
{
    static int Main(string[] args)
    {
        // run_all.ps1 in the same folder as this .exe
        string script = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "run_all.ps1");
        string command;
        // the PowerShell command to run: the script next to the exe, or a search for it
        if (File.Exists(script))
        {
            command = "-File \"" + script + "\" " + string.Join(" ", args);
        }
        else
        {
            // Windows copies a file opened from inside a zip to the Temp folder: tell the user to extract it
            if (AppDomain.CurrentDomain.BaseDirectory.StartsWith(Path.GetTempPath(), StringComparison.OrdinalIgnoreCase))
                Console.WriteLine("Note: run_all.exe seems to be opened from inside the zip. Extract the zip first (right-click > Extract All).");
            Console.WriteLine("run_all.ps1 is not next to run_all.exe; looking for the project folder...");
            command = "-Command \"$f = @([Environment]::GetFolderPath('Desktop'), (Join-Path $HOME 'Downloads'), " +
                      "[Environment]::GetFolderPath('MyDocuments'), $env:OneDrive) | Where-Object { $_ -and (Test-Path $_) } | " +
                      "ForEach-Object { Get-ChildItem $_ -Recurse -Depth 7 -Filter run_all.ps1 -ErrorAction SilentlyContinue } | " +
                      "Where-Object { Test-Path (Join-Path $_.DirectoryName 'screenshot_queries.py') } | " +
                      "Sort-Object LastWriteTime -Descending | Select-Object -First 1; " +
                      "if ($f) { & $f.FullName } else { Write-Host 'ERROR: could not find the project folder. Extract the whole Final folder and run run_all.exe from inside it.' }\"";
        }
        // -ExecutionPolicy Bypass: run the script even if PowerShell scripts are blocked on this computer
        var start = new ProcessStartInfo("powershell.exe", "-NoLogo -NoProfile -ExecutionPolicy Bypass " + command);
        start.UseShellExecute = false;        // same window, so the questions and the hidden password work
        int code = 1;
        // start PowerShell and wait until it ends
        using (Process p = Process.Start(start))
        {
            p.WaitForExit();
            code = p.ExitCode;
        }
        Console.WriteLine();
        // keep the window open so the messages can be read
        Console.Write("Press Enter to close this window...");
        Console.ReadLine();
        return code;
    }
}
