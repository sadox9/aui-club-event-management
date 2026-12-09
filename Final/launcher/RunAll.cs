// AUI Club, Event & Facility Management System - run_all.exe
// Finds the project folder (the one with run_all.ps1, Aui_schema_pg.sql and screenshot_queries.py),
// then starts run_all.ps1 with Windows PowerShell, bypassing the execution policy, in this window.
// Build: C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /out:..\run_all.exe RunAll.cs
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;

class RunAll
{
    static readonly string[] Needed = { "run_all.ps1", "Aui_schema_pg.sql", "Aui_sample_data_pg.sql",
                                        "Aui_queries_pg.sql", "Aui_normalization_pg.sql", "screenshot_queries.py" };
    static readonly HashSet<string> Skip = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        { "AppData", "node_modules", ".git", "Windows", "Program Files", "Program Files (x86)", "$Recycle.Bin" };

    static bool IsProject(string dir)
    {
        try { return Needed.All(f => File.Exists(Path.Combine(dir, f))); } catch { return false; }
    }

    // 1. this folder, the current folder, and every parent of both (also their "Final" subfolder)
    static string SearchUpwards(string start)
    {
        for (DirectoryInfo d = new DirectoryInfo(start); d != null; d = d.Parent)
        {
            if (IsProject(d.FullName)) return d.FullName;
            string final = Path.Combine(d.FullName, "Final");
            if (IsProject(final)) return final;
        }
        return null;
    }

    // 2. breadth-first search of the usual places (newest copy wins if there are several)
    static string SearchDown(IEnumerable<string> roots, int maxDepth)
    {
        var found = new List<string>();
        var level = roots.Where(Directory.Exists).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        for (int depth = 0; depth <= maxDepth && level.Count > 0; depth++)
        {
            var next = new List<string>();
            foreach (string dir in level)
            {
                if (!seen.Add(dir)) continue;
                if (IsProject(dir)) found.Add(dir);
                try
                {
                    foreach (string sub in Directory.GetDirectories(dir))
                    {
                        var info = new DirectoryInfo(sub);
                        if (Skip.Contains(info.Name) || info.Name.StartsWith(".")) continue;
                        if ((info.Attributes & FileAttributes.ReparsePoint) != 0) continue;
                        next.Add(sub);
                    }
                }
                catch { }
            }
            level = next;
        }
        return found.OrderByDescending(d => File.GetLastWriteTime(Path.Combine(d, "run_all.ps1"))).FirstOrDefault();
    }

    static int Main(string[] args)
    {
        Console.WriteLine("AUI Club, Event & Facility Management System");
        string exeDir = AppDomain.CurrentDomain.BaseDirectory;
        string temp = Path.GetTempPath();
        bool fromZip = exeDir.StartsWith(temp, StringComparison.OrdinalIgnoreCase);

        string project = SearchUpwards(exeDir) ?? SearchUpwards(Environment.CurrentDirectory);
        if (project == null)
        {
            Console.WriteLine("Looking for the project folder (this can take a few seconds)...");
            string home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            var roots = new List<string> {
                Environment.GetFolderPath(Environment.SpecialFolder.Desktop),
                Path.Combine(home, "Downloads"),
                Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
                Environment.GetEnvironmentVariable("OneDrive") ?? "",
                home };
            project = SearchDown(roots.Where(r => r != ""), 7);
        }

        int code = 1;
        if (project == null)
        {
            Console.WriteLine();
            Console.WriteLine("ERROR: could not find the project folder (run_all.ps1, the .sql files and screenshot_queries.py).");
            if (fromZip)
                Console.WriteLine("  You opened run_all.exe from inside the zip. Right-click the zip > Extract All..., then run run_all.exe from the extracted Final folder.");
            else
                Console.WriteLine("  Fix: extract the whole Final folder (Desktop, Downloads or Documents is fine) and run run_all.exe from it.");
        }
        else
        {
            Console.WriteLine("Project folder: " + project);
            var info = new ProcessStartInfo
            {
                FileName = "powershell.exe",
                Arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(project, "run_all.ps1") + "\" " + string.Join(" ", args),
                WorkingDirectory = project,
                UseShellExecute = false            // same window: the prompts and the hidden password work
            };
            try
            {
                using (Process p = Process.Start(info)) { p.WaitForExit(); code = p.ExitCode; }
            }
            catch (Exception e)
            {
                Console.WriteLine("ERROR: could not start PowerShell: " + e.Message);
            }
        }
        Console.WriteLine();
        Console.Write("Press Enter to close this window...");
        Console.ReadLine();
        return code;
    }
}
