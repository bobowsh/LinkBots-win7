using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

namespace LinkBotsWin7
{
    public sealed class DshHostOptions
    {
        public string NodeExe { get; set; }

        /// <summary>&lt;runtime&gt;\node_modules\@deepseek-ai\dsh\lib\bin.js — the DSH CLI entry.</summary>
        public string CliJs { get; set; }

        public string DshHome { get; set; }
        public string Workspace { get; set; }
        public int Port { get; set; }
        public string Profile { get; set; }
        public string LogFile { get; set; }

        /// <summary>app\runtime\primary-runtime: the dsh-win7 patched Node/Python runtime (DSH_PRIMARY_RUNTIME).</summary>
        public string PrimaryRuntimeDir { get; set; }

        /// <summary>app\runtime\pwsh: dsh-win7's PowerShell 7, put on PATH on Windows 7 (as the Electron shell does).</summary>
        public string PwshDir { get; set; }

        /// <summary>app\officecli: the bundled OfficeCLI tool; its bin is put on PATH and OFFICECLI_BIN set.</summary>
        public string OfficeCliDir { get; set; }

        /// <summary>True on Windows 7 / Server 2008 R2: prepend the bundled pwsh to PATH.</summary>
        public bool PreWindows8 { get; set; }

        public DshHostOptions()
        {
            Profile = ShellPaths.ProfileName;
        }
    }

    /// <summary>
    /// The DSH Host: `node bin.js --profile linkbot --port &lt;p&gt; --no-open`, whose stdout prints the
    /// authenticated URL once the web interface is ready. This is the same DSH boot the Electron shell
    /// does through its host.mjs / desktop-host; the URL is read from stdout instead of an IPC channel.
    /// </summary>
    public sealed class DshHost : IDisposable
    {
        private const int StderrTailChars = 8 * 1024;

        private static readonly Regex GitConfigKey = new Regex(
            @"^GIT_CONFIG_(?:COUNT|PARAMETERS|(?:KEY|VALUE)_\d+)$",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        private readonly Process _process;
        private readonly TaskCompletionSource<string> _url = new TaskCompletionSource<string>();
        private readonly StringBuilder _stderr = new StringBuilder();
        private readonly object _gate = new object();
        private readonly string _logFile;
        private bool _stopped;

        private DshHost(Process process, string logFile)
        {
            _process = process;
            _logFile = logFile;
        }

        /// <summary>Completes with the Host's authenticated launch URL once it is ready.</summary>
        public Task<string> Url { get { return _url.Task; } }

        /// <summary>The process id of the started Node Host (0 before start), for diagnostics/tests.</summary>
        public int ProcessId
        {
            get { try { return _process.Id; } catch { return 0; } }
        }

        /// <summary>Quote one argument for a Windows command line (the .NET Framework ProcessStartInfo has no ArgumentList).</summary>
        public static string QuoteArgument(string argument)
        {
            if (argument == null) return "\"\"";
            if (argument.Length > 0 && argument.IndexOfAny(new[] { ' ', '\t', '\n', '\v', '"' }) < 0) return argument;
            var sb = new StringBuilder();
            sb.Append('"');
            var backslashes = 0;
            foreach (var ch in argument)
            {
                if (ch == '\\') { backslashes++; continue; }
                if (ch == '"')
                {
                    sb.Append('\\', backslashes * 2 + 1);
                    sb.Append('"');
                    backslashes = 0;
                    continue;
                }
                if (backslashes > 0) { sb.Append('\\', backslashes); backslashes = 0; }
                sb.Append(ch);
            }
            if (backslashes > 0) sb.Append('\\', backslashes * 2);
            sb.Append('"');
            return sb.ToString();
        }

        /// <summary>The CLI arguments of the Host (without the node exe), quoted for ProcessStartInfo.Arguments.</summary>
        public static string BuildArguments(DshHostOptions options)
        {
            var args = new List<string>
            {
                options.CliJs,
                "--profile",
                options.Profile,
                "--port",
                options.Port.ToString(CultureInfo.InvariantCulture),
                "--no-open",
            };
            var sb = new StringBuilder();
            for (var i = 0; i < args.Count; i++)
            {
                if (i > 0) sb.Append(' ');
                sb.Append(QuoteArgument(args[i]));
            }
            return sb.ToString();
        }

        public static DshHost Start(DshHostOptions options)
        {
            if (options == null) throw new ArgumentNullException("options");
            if (string.IsNullOrWhiteSpace(options.NodeExe) || !File.Exists(options.NodeExe))
                throw new InvalidOperationException("找不到 node.exe：" + options.NodeExe);
            if (string.IsNullOrWhiteSpace(options.CliJs) || !File.Exists(options.CliJs))
                throw new InvalidOperationException("找不到 DSH CLI 入口：" + options.CliJs);

            var psi = new ProcessStartInfo(options.NodeExe)
            {
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8,
                WorkingDirectory = options.Workspace,
                Arguments = BuildArguments(options),
            };

            string batchFile = null;
            try
            {
                ConfigureEnvironment(psi, options);
            }
            catch (ArgumentException)
            {
                // The parent process environment has keys that differ only by case (for example both
                // HTTP_PROXY and http_proxy): .NET Framework's case-insensitive StringDictionary throws
                // when ProcessStartInfo copies it. Fall back to a batch launcher that sets the variables
                // itself; the inherited environment stays untouched.
                psi = BuildBatchLauncher(options, out batchFile);
            }

            var process = new Process { EnableRaisingEvents = true };
            var host = new DshHost(process, options.LogFile);
            process.OutputDataReceived += (_, e) => host.OnStdout(e.Data);
            process.ErrorDataReceived += (_, e) => host.OnStderr(e.Data);
            process.Exited += (sender, args) => host.OnExited();
            try
            {
                host.StartProcess(psi, batchFile);
            }
            catch (Exception error)
            {
                host.Dispose();
                throw new InvalidOperationException("启动 DSH Host 失败：" + error.Message, error);
            }
            return host;
        }

        private void StartProcess(ProcessStartInfo psi, string batchFile)
        {
            _process.StartInfo = psi;
            if (batchFile != null) _batchFile = batchFile;
            _process.Start();
            _process.BeginOutputReadLine();
            _process.BeginErrorReadLine();
        }

        private string _batchFile;

        private static void ConfigureEnvironment(ProcessStartInfo psi, DshHostOptions options)
        {
            var env = psi.EnvironmentVariables;

            // Scrub environment variables a parent LinkBots/DSH process may have left (its runtime
            // path, profile dir, session id, ...) so the child Host boots the runtime this shell
            // ships, not the one it happened to be started from.
            var telemetry = env["DSH_TELEMETRY_DISABLED"];
            var keys = new List<string>();
            foreach (string key in env.Keys) keys.Add(key);
            foreach (var key in keys)
            {
                if (GitConfigKey.IsMatch(key)) { env.Remove(key); continue; }
                if (key.StartsWith("DSH_", StringComparison.OrdinalIgnoreCase)
                    || key.StartsWith("LINKBOT_", StringComparison.OrdinalIgnoreCase)) env.Remove(key);
            }

            env["DSH_HOME"] = options.DshHome;
            env["DSH_TELEMETRY_DISABLED"] = string.IsNullOrEmpty(telemetry) ? "1" : telemetry;
            if (!string.IsNullOrWhiteSpace(options.PrimaryRuntimeDir) && Directory.Exists(options.PrimaryRuntimeDir))
                env["DSH_PRIMARY_RUNTIME"] = options.PrimaryRuntimeDir;

            var prepend = new List<string>();
            if (!string.IsNullOrWhiteSpace(options.OfficeCliDir) && Directory.Exists(options.OfficeCliDir))
            {
                var officeCli = options.OfficeCliDir;
                var exe = Path.Combine(officeCli, "runtime", "officecli.exe");
                if (File.Exists(exe)) env["OFFICECLI_BIN"] = exe;
                var bin = Path.Combine(officeCli, "bin");
                if (Directory.Exists(bin)) prepend.Add(bin);
            }
            if (options.PreWindows8 && !string.IsNullOrWhiteSpace(options.PwshDir) && File.Exists(Path.Combine(options.PwshDir, "pwsh.exe")))
                prepend.Add(options.PwshDir);
            if (prepend.Count > 0)
            {
                var oldPath = env["PATH"];
                env["PATH"] = string.Join(Path.PathSeparator.ToString(), prepend.ToArray()) + (string.IsNullOrEmpty(oldPath) ? "" : Path.PathSeparator + oldPath);
            }
        }

        private static ProcessStartInfo BuildBatchLauncher(DshHostOptions options, out string batchFile)
        {
            var dir = Path.Combine(options.DshHome, "logs");
            Directory.CreateDirectory(dir);
            batchFile = Path.Combine(dir, "dsh-host-launch.cmd");
            var sb = new StringBuilder();
            sb.Append("@echo off\r\n");
            sb.Append("setlocal\r\n");
            sb.Append("set \"DSH_HOME=").Append(options.DshHome).Append("\"\r\n");
            sb.Append("set \"DSH_TELEMETRY_DISABLED=").Append(string.IsNullOrEmpty(Environment.GetEnvironmentVariable("DSH_TELEMETRY_DISABLED")) ? "1" : Environment.GetEnvironmentVariable("DSH_TELEMETRY_DISABLED")).Append("\"\r\n");
            if (!string.IsNullOrWhiteSpace(options.PrimaryRuntimeDir) && Directory.Exists(options.PrimaryRuntimeDir))
                sb.Append("set \"DSH_PRIMARY_RUNTIME=").Append(options.PrimaryRuntimeDir).Append("\"\r\n");
            if (!string.IsNullOrWhiteSpace(options.OfficeCliDir) && Directory.Exists(options.OfficeCliDir))
            {
                var exe = Path.Combine(options.OfficeCliDir, "runtime", "officecli.exe");
                if (File.Exists(exe)) sb.Append("set \"OFFICECLI_BIN=").Append(exe).Append("\"\r\n");
                var bin = Path.Combine(options.OfficeCliDir, "bin");
                if (Directory.Exists(bin)) sb.Append("set \"PATH=").Append(bin).Append(";%PATH%\"\r\n");
            }
            if (options.PreWindows8 && !string.IsNullOrWhiteSpace(options.PwshDir) && File.Exists(Path.Combine(options.PwshDir, "pwsh.exe")))
                sb.Append("set \"PATH=").Append(options.PwshDir).Append(";%PATH%\"\r\n");
            sb.Append("\"").Append(options.NodeExe).Append("\" ").Append(BuildArguments(options)).Append("\r\n");
            File.WriteAllText(batchFile, sb.ToString(), new ASCIIEncoding());
            return new ProcessStartInfo(Environment.GetEnvironmentVariable("ComSpec") ?? "cmd.exe")
            {
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8,
                WorkingDirectory = options.Workspace,
                Arguments = "/d /s /c \"\"" + batchFile + "\"\"",
            };
        }

        private void OnStdout(string line)
        {
            if (line == null) return;
            Log("stdout: " + DshOutput.Redact(line));
            if (_url.Task.IsCompleted) return;
            var url = DshOutput.FindAuthenticatedUrl(line);
            if (url != null && DshOutput.IsLoopbackUrl(url)) _url.TrySetResult(url);
        }

        private void OnStderr(string line)
        {
            if (line == null) return;
            lock (_gate)
            {
                _stderr.AppendLine(line);
                if (_stderr.Length > StderrTailChars) _stderr.Remove(0, _stderr.Length - StderrTailChars);
            }
            Log("stderr: " + DshOutput.Redact(line));
        }

        private void OnExited()
        {
            if (_url.Task.IsCompleted) return;
            _url.TrySetException(new InvalidOperationException("DSH Host 在给出访问地址前就退出了。\n" + StderrTail()));
        }

        /// <summary>The Host's last stderr, with the launch token hidden.</summary>
        public string StderrTail()
        {
            lock (_gate) return DshOutput.Redact(_stderr.ToString()).Trim();
        }

        private const long MaxLogBytes = 8 * 1024 * 1024; // rotate host.log -> host.log.1 past this, as the Electron shell does

        private void Log(string text)
        {
            if (_logFile == null) return;
            // stdout/stderr arrive on thread-pool threads; one lock keeps the rotate + append together.
            lock (_gate)
            {
                try
                {
                    Directory.CreateDirectory(Path.GetDirectoryName(_logFile));
                    try
                    {
                        if (File.Exists(_logFile) && new FileInfo(_logFile).Length > MaxLogBytes)
                        {
                            var old = _logFile + ".1";
                            if (File.Exists(old)) File.Delete(old);
                            File.Move(_logFile, old);
                        }
                    }
                    catch { }
                    File.AppendAllText(_logFile, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + text + "\n");
                }
                catch { }
            }
        }

        private static void KillTree(int pid)
        {
            try
            {
                var psi = new ProcessStartInfo("taskkill", "/PID " + pid.ToString(CultureInfo.InvariantCulture) + " /T /F")
                {
                    UseShellExecute = false,
                    CreateNoWindow = true,
                };
                using (var killer = Process.Start(psi))
                {
                    if (killer != null) killer.WaitForExit(5000);
                }
            }
            catch { }
        }

        /// <summary>End the Host and its child processes (DSH spawns tools of its own).</summary>
        public void Stop()
        {
            if (_stopped) return;
            _stopped = true;
            try
            {
                if (!_process.HasExited)
                {
                    KillTree(_process.Id);
                    try { if (!_process.HasExited) _process.Kill(); } catch { }
                }
            }
            catch { }
            try { if (_batchFile != null && File.Exists(_batchFile)) File.Delete(_batchFile); } catch { }
        }

        public void Dispose()
        {
            Stop();
            try { _process.Dispose(); } catch { }
        }
    }
}
