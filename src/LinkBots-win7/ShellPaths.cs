using System;
using System.Collections.Generic;
using System.IO;

namespace LinkBotsWin7
{
    /// <summary>
    /// Where LinkBots-win7 keeps its files and how it finds the DSH runtime it ships.
    /// The shell is self-contained: the runtime (Win7-patched node.exe + dsh-runtime + primary-runtime)
    /// sits next to the exe under runtime\, the WebView2 Fixed Version 109 runtime under WebView2\,
    /// and its own state under %APPDATA%\LinkBots-win7.
    /// </summary>
    public static class ShellPaths
    {
        /// <summary>The DSH profile this shell boots; the same name the Electron LinkBots shell uses.</summary>
        public const string ProfileName = "linkbot";

        /// <summary>The WebView2 Fixed Version runtime folder used on Win7 (109.0.1518.78).</summary>
        public const string FixedWebView2Version = "109.0.1518.78";

        /// <summary>True when <paramref name="dir"/> holds an unpacked DSH installation.</summary>
        public static bool IsRuntimeDir(string dir)
        {
            if (string.IsNullOrWhiteSpace(dir)) return false;
            try { return File.Exists(Path.Combine(dir, "node_modules", "@deepseek-ai", "dsh", "package.json")); }
            catch { return false; }
        }

        /// <summary>The first candidate that holds an unpacked DSH installation, or null.</summary>
        public static string FindRuntimeDir(IEnumerable<string> candidates)
        {
            foreach (var candidate in candidates)
            {
                if (string.IsNullOrWhiteSpace(candidate)) continue;
                string full;
                try { full = Path.GetFullPath(candidate); } catch { continue; }
                if (IsRuntimeDir(full)) return full;
            }
            return null;
        }

        /// <summary>Where the runtime may be, most specific first: next to the exe, then the runtime\ folder.</summary>
        public static IEnumerable<string> RuntimeCandidates(string appDir)
        {
            yield return Path.Combine(appDir, "runtime", "dsh-runtime");
            yield return Path.Combine(appDir, "runtime");
        }

        /// <summary>The bundled node.exe under primary-runtime first, then a node on PATH.</summary>
        public static string FindNodeExe(string appDir, string pathEnv)
        {
            var bundled = Path.Combine(appDir, "runtime", "primary-runtime", "dependencies", "node", "bin", "node.exe");
            if (File.Exists(bundled)) return bundled;
            foreach (var dir in (pathEnv ?? string.Empty).Split(new[] { Path.PathSeparator }, StringSplitOptions.RemoveEmptyEntries))
            {
                try
                {
                    var candidate = Path.Combine(dir.Trim().Trim('"'), "node.exe");
                    if (File.Exists(candidate)) return candidate;
                }
                catch { }
            }
            return null;
        }

        /// <summary>
        /// The WebView2 Fixed Version runtime folder: LINKBOTS_WIN7_WEBVIEW2_DIR, else the shared copy
        /// the installer puts in %LOCALAPPDATA%\WebView2\109.0.1518.78, else WebView2\ beside the exe
        /// (portable/dev fallback). Null when the folder does not hold msedgewebview2.exe.
        /// </summary>
        public static string FindWebView2Dir(string appDir, Func<string, string> readEnv)
        {
            var localAppData = readEnv("LOCALAPPDATA");
            if (string.IsNullOrWhiteSpace(localAppData))
                localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return FindWebView2Dir(appDir, readEnv, localAppData);
        }

        /// <summary>The same lookup with an explicit %LOCALAPPDATA% (for tests).</summary>
        public static string FindWebView2Dir(string appDir, Func<string, string> readEnv, string localAppData)
        {
            var configured = FirstEnv(readEnv, "LINKBOTS_WIN7_WEBVIEW2_DIR");
            var candidates = new List<string>();
            if (!string.IsNullOrWhiteSpace(configured)) candidates.Add(configured);
            if (!string.IsNullOrWhiteSpace(localAppData))
                candidates.Add(Path.Combine(localAppData, "WebView2", FixedWebView2Version));
            candidates.Add(Path.Combine(appDir, "WebView2"));
            foreach (var candidate in candidates)
            {
                try
                {
                    var full = Path.GetFullPath(candidate);
                    if (File.Exists(Path.Combine(full, "msedgewebview2.exe"))) return full;
                }
                catch { }
            }
            return null;
        }

        /// <summary>The DSH home of this shell: LINKBOTS_WIN7_DSH_HOME, else &lt;appData&gt;\data.</summary>
        public static string DshHome(string appData, string envValue)
        {
            return string.IsNullOrWhiteSpace(envValue) ? Path.Combine(appData, "data") : envValue;
        }

        /// <summary>
        /// The default DSH home of an installed shell: the <c>data</c> folder beside <c>app</c> — an
        /// exe in <c>D:\LinkBots-win7\app</c> gets <c>D:\LinkBots-win7\data</c>. Anywhere else (a dev
        /// run) it is &lt;appData&gt;\data.
        /// </summary>
        public static string DefaultDshHome(string appDir, string appData)
        {
            var trimmed = appDir.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            if (string.Equals(Path.GetFileName(trimmed), "app", StringComparison.OrdinalIgnoreCase))
            {
                var parent = Path.GetDirectoryName(trimmed);
                if (!string.IsNullOrEmpty(parent)) return Path.Combine(parent, "data");
            }
            return Path.Combine(appData, "data");
        }

        /// <summary>The default workspace: LINKBOTS_WIN7_WORKSPACE, else &lt;dshHome&gt;\workspace.</summary>
        public static string Workspace(string dshHome, string envValue)
        {
            return string.IsNullOrWhiteSpace(envValue) ? Path.Combine(dshHome, "workspace") : envValue;
        }

        /// <summary>The shell's own state folder: LINKBOTS_WIN7_APP_DATA, else %APPDATA%\LinkBots-win7.</summary>
        public static string AppData(string envValue)
        {
            return string.IsNullOrWhiteSpace(envValue)
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "LinkBots-win7")
                : envValue;
        }

        /// <summary>The profile directory of the booted profile under a DSH home.</summary>
        public static string ProfileDir(string dshHome)
        {
            return Path.Combine(dshHome, "profiles", ProfileName);
        }

        /// <summary>The dsh-win7 patched primary runtime (node.exe, Python, ...): runtime\primary-runtime beside the exe.</summary>
        public static string PrimaryRuntimeDir(string appDir) => Path.Combine(appDir, "runtime", "primary-runtime");

        /// <summary>dsh-win7's bundled PowerShell 7, prepended to PATH on Windows 7 (as the Electron shell does).</summary>
        public static string PwshDir(string appDir) => Path.Combine(appDir, "runtime", "pwsh");

        /// <summary>True on Windows 7 / Windows Server 2008 R2 (version 6.1): the pre-Windows 8 host environment.</summary>
        public static bool IsPreWindows8()
        {
            var v = Environment.OSVersion.Version;
            return v.Major == 6 && v.Minor < 2;
        }

        /// <summary>
        /// The first non-empty value among the environment variable <paramref name="names"/>: the
        /// LINKBOTS_WIN7_* name first, then the LinkBotsCs / Electron LinkBots names, so scripts
        /// written for the older shells keep working here too.
        /// </summary>
        public static string FirstEnv(Func<string, string> read, params string[] names)
        {
            foreach (var name in names)
            {
                var value = read(name);
                if (!string.IsNullOrWhiteSpace(value)) return value;
            }
            return null;
        }
    }
}
