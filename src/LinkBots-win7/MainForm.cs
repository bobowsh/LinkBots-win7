using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace LinkBotsWin7
{
    /// <summary>
    /// The window: a WebView2 (Fixed Version 109.0.1518.78 on Win7) that shows DSH's own web
    /// interface, after the DSH Host has printed its authenticated URL. While it starts the window
    /// shows the Electron LinkBots shell's boot page (LB mark, LinkBot title, progress bar and
    /// failure block, see <see cref="BootPage"/>).
    /// </summary>
    public sealed class MainForm : Form
    {
        private readonly WebView2 _webView = new WebView2 { Dock = DockStyle.Fill, Visible = false };
        // Only the WebView2-unavailable fallback (and the moment before the boot page loads): the boot
        // page's own colours and opening line, so the hand-over to it does not flash another look.
        private readonly Label _status = new Label
        {
            Dock = DockStyle.Fill,
            TextAlign = ContentAlignment.MiddleCenter,
            Text = "正在启动…",
            BackColor = Color.FromArgb(0x0F, 0x11, 0x15),
            ForeColor = Color.FromArgb(0x98, 0xA1, 0xB3),
        };

        private DshHost _host;
        private bool _closing;
        private string _appData;
        private string _dshHome;
        private bool _showingBoot;
        private TaskCompletionSource<bool> _bootNavigation;
        private readonly FlowLayoutPanel _failActions = new FlowLayoutPanel
        {
            Dock = DockStyle.Bottom,
            Height = 48,
            Visible = false,
            FlowDirection = FlowDirection.LeftToRight,
            Padding = new Padding(8),
        };

        public MainForm()
        {
            Text = "LinkBots";
            BackColor = Color.FromArgb(0x0F, 0x11, 0x15); // the boot page's --bg, for the moment before it loads
            Icon = AppIcon.Load();
            Width = 1280;
            Height = 820;
            MinimumSize = new Size(900, 600);
            StartPosition = FormStartPosition.CenterScreen;
            // Frameless like the Electron shell: the DSH page draws the 40px caption band itself (see
            // PageInjection.FrameScript) and the caption buttons are its own, not the OS ones.
            FormBorderStyle = FormBorderStyle.None;
            MaximizedBounds = Screen.FromControl(this).WorkingArea;
            // ...but a FormBorderStyle.None window loses the system edge the Electron window still has.
            // WindowBorder paints a 1px border in this Padding ring (and adds Win11 rounded corners and
            // the drop shadow), so the window keeps a visible boundary like the Electron shell.
            Padding = new Padding(WindowBorder.Thickness);
            SetStyle(ControlStyles.ResizeRedraw, true);

            var retry = new Button { Text = "重试", AutoSize = true };
            retry.Click += async (sender, args) => { _failActions.Visible = false; _status.Text = "正在重新启动 LinkBots DSH…"; await RestartAsync(); };
            var openLogs = new Button { Text = "打开日志目录", AutoSize = true };
            openLogs.Click += (sender, args) => OpenPath(Path.Combine(_appData ?? ShellPaths.AppData(null), "logs"));
            var openData = new Button { Text = "打开数据目录", AutoSize = true };
            openData.Click += (sender, args) => OpenPath(_dshHome ?? DefaultDshHome());
            var exitWindow = new Button { Text = "关闭窗口", AutoSize = true };
            exitWindow.Click += (sender, args) => Close();
            _failActions.Controls.Add(retry);
            _failActions.Controls.Add(openLogs);
            _failActions.Controls.Add(openData);
            _failActions.Controls.Add(exitWindow);

            Controls.Add(_webView);
            Controls.Add(_status);
            Controls.Add(_failActions);

            Shown += async (sender, args) => await StartAsync();
            FormClosing += (sender, args) => { _closing = true; if (_host != null) _host.Dispose(); };
        }

        // CS_DROPSHADOW gives the frameless top-level window the system drop shadow the Electron
        // window has; the window already is a top-level popup (FormBorderStyle.None).
        protected override CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.ClassStyle |= WindowBorder.ClassStyleDropShadow;
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            WindowBorder.ApplyRoundedCorners(Handle);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            WindowBorder.Paint(e.Graphics, ClientSize);
        }

        private async Task StartAsync()
        {
            try
            {
                Func<string, string> env = name => Environment.GetEnvironmentVariable(name);
                var appData = ShellPaths.AppData(env("LINKBOTS_WIN7_APP_DATA"));
                _appData = appData;

                // The startup page is the Electron LinkBots boot page, so the WebView2 comes up first:
                // it stays up while the Host starts and receives the progress lines.
                try { await EnsureWebViewAsync(); }
                catch (Exception error)
                {
                    throw new InvalidOperationException(
                        "无法初始化 WebView2（需要系统 WebView2 或随包的 WebView2 Fixed Version "
                        + ShellPaths.FixedWebView2Version + " 运行时）：" + error.Message, error);
                }
                if (_closing) return;

                await ShowBootPageAsync();
                if (_closing) return;
                PostBootMessage(BootPage.StatusMessage("正在启动 DSH…"));

                var appDir = AppDomain.CurrentDomain.BaseDirectory;
                var dshHome = ShellPaths.FirstEnv(env, "LINKBOTS_WIN7_DSH_HOME")
                    ?? ShellPaths.DefaultDshHome(appDir, appData);
                _dshHome = dshHome;
                var workspace = ShellPaths.Workspace(dshHome, env("LINKBOTS_WIN7_WORKSPACE"));

                // The bundled runtime beside the exe wins over an environment override: a shell launched
                // from inside another LinkBots/DSH process inherits variables (LINKBOT_RUNTIME_DIR, ...)
                // that must not make it boot a different runtime than the one it ships.
                var runtimeCandidates = new List<string>();
                runtimeCandidates.AddRange(ShellPaths.RuntimeCandidates(appDir));
                runtimeCandidates.Add(env("LINKBOTS_WIN7_RUNTIME_DIR"));
                var runtimeDir = ShellPaths.FindRuntimeDir(runtimeCandidates);
                if (runtimeDir == null)
                    throw new InvalidOperationException(
                        "找不到 DSH 运行时：把 dsh-runtime 放到程序目录的 runtime\\dsh-runtime 下，或设置 LINKBOTS_WIN7_RUNTIME_DIR。");

                var bundledNode = Path.Combine(appDir, "runtime", "primary-runtime", "dependencies", "node", "bin", "node.exe");
                var nodeExe = File.Exists(bundledNode) ? bundledNode : env("LINKBOTS_WIN7_NODE");
                if (string.IsNullOrWhiteSpace(nodeExe) || !File.Exists(nodeExe))
                    nodeExe = ShellPaths.FindNodeExe(appDir, Environment.GetEnvironmentVariable("PATH"));
                if (nodeExe == null)
                    throw new InvalidOperationException("找不到 node.exe：把 node.exe 放到 runtime\\primary-runtime\\dependencies\\node\\bin\\ 下，或设置 LINKBOTS_WIN7_NODE。");

                Directory.CreateDirectory(dshHome);
                Directory.CreateDirectory(workspace);
                var factory = FactorySeed.Present(appDir);
                var profileCreated = ProfileBootstrap.Ensure(dshHome, factory ? FactorySeed.Bundles : null);
                if (factory)
                {
                    // Installed builds already have the factory payload unpacked into data\ by the
                    // installer (data\.factory-manifest.json) — startup copies nothing. A portable/dev
                    // run (no manifest) seeds once here and marks the home; upgrades come from the
                    // installer's manifest-based merge.
                    if (!FactorySeed.Seeded(dshHome))
                    {
                        FactorySeed.Copy(appDir, dshHome);
                        FactorySeed.MarkSeeded(dshHome);
                    }
                    if (!profileCreated) ProfileBootstrap.MergeBundles(dshHome, FactorySeed.Bundles);
                    // The dsh-bots shared workspace defaults to <DSH home>\bots\workspace: point it
                    // at this install's workspace root (a create or an upgrade; the user's own
                    // id: bots entry is left alone).
                    ProfileBootstrap.EnsureBotsWorkspace(dshHome, workspace);
                }

                var port = HostPort.Pick(Path.Combine(appData, "host-port.json"));

                _host = DshHost.Start(new DshHostOptions
                {
                    NodeExe = nodeExe,
                    CliJs = Path.Combine(runtimeDir, "node_modules", "@deepseek-ai", "dsh", "lib", "bin.js"),
                    DshHome = dshHome,
                    Workspace = workspace,
                    Port = port,
                    LogFile = Path.Combine(appData, "logs", "host.log"),
                    PrimaryRuntimeDir = ShellPaths.PrimaryRuntimeDir(appDir),
                    PwshDir = ShellPaths.PwshDir(appDir),
                    PreWindows8 = ShellPaths.IsPreWindows8(),
                });

                var url = await TaskTimeout.WithTimeout(_host.Url, TimeSpan.FromSeconds(180));
                if (_closing) return;
                _showingBoot = false;
                _webView.CoreWebView2.Navigate(url);
            }
            catch (Exception error)
            {
                if (!_closing) ShowFailure(error);
            }
        }

        /// <summary>Put the boot page in the WebView2 and wait until it has loaded.</summary>
        private async Task ShowBootPageAsync()
        {
            var core = _webView.CoreWebView2;
            if (core == null) throw new InvalidOperationException("WebView2 未初始化");
            var loaded = new TaskCompletionSource<bool>();
            _bootNavigation = loaded;
            _webView.Visible = true;
            _webView.BringToFront();
            core.Navigate(BootPage.Url);
            if (!await loaded.Task)
                throw new InvalidOperationException("无法加载启动页：" + BootPage.Url);
            _showingBoot = true;
            _status.Visible = false;
        }

        private void OnNavigationCompleted(object sender, CoreWebView2NavigationCompletedEventArgs e)
        {
            var pending = _bootNavigation;
            if (pending == null) return;
            _bootNavigation = null;
            pending.TrySetResult(e.IsSuccess);
        }

        private void PostBootMessage(string json)
        {
            try { var core = _webView.CoreWebView2; if (core != null) core.PostWebMessageAsJson(json); } catch { }
        }

        private async Task EnsureWebViewAsync()
        {
            if (_webView.CoreWebView2 != null) return;
            var appDir = AppDomain.CurrentDomain.BaseDirectory;
            var folder = Path.Combine(_appData ?? ShellPaths.AppData(null), "WebView2");
            Directory.CreateDirectory(folder);
            var environment = await CreateWebView2EnvironmentAsync(appDir, folder);
            await _webView.EnsureCoreWebView2Async(environment);
            var core = _webView.CoreWebView2;
            if (core == null) throw new InvalidOperationException("WebView2 未能初始化");
            core.NavigationStarting += OnNavigationStarting;
            core.NavigationCompleted += OnNavigationCompleted;
            core.NewWindowRequested += OnNewWindowRequested;
            core.WebMessageReceived += OnWebMessage;
            core.SetVirtualHostNameToFolderMapping(BootPage.Host, BootPage.Folder(AppDomain.CurrentDomain.BaseDirectory),
                CoreWebView2HostResourceAccessKind.Allow);
            HookAcceleratorKeys();
            // Polyfills first, then the desktop marker / frame / boot bridge (see PageInjection).
            await core.AddScriptToExecuteOnDocumentCreatedAsync(PageInjection.InitScript);
        }

        /// <summary>
        /// Evergreen (system WebView2) when the host supports it and reports a newer version; the
        /// bundled Fixed 109 otherwise. Windows 7 has no Evergreen at all, so it always takes Fixed
        /// 109. A failed Evergreen creation falls back to a Fixed 109 runtime when one is installed;
        /// when the installer skipped the bundled runtime (it does that when the system WebView2 is
        /// already newer) there is nothing to fall back to, so the failure names the fix instead of
        /// leaving the user with a dead window.
        /// </summary>
        private async Task<CoreWebView2Environment> CreateWebView2EnvironmentAsync(string appDir, string userDataFolder)
        {
            string available = null;
            try { available = CoreWebView2Environment.GetAvailableBrowserVersionString(null); }
            catch { }
            var mode = WebView2Selection.Choose(
                ShellPaths.IsPreWindows8(),
                available,
                Environment.GetEnvironmentVariable(WebView2Selection.ForceFixedEnv));

            Exception evergreenError = null;
            if (mode == WebView2Mode.Evergreen)
            {
                try
                {
                    // A null browserExecutableFolder lets the installed (Evergreen) WebView2 take over.
                    var evergreen = await CoreWebView2Environment.CreateAsync(null, userDataFolder, null);
                    WriteWebView2ModeLog("Evergreen " + (available ?? "unknown"));
                    return evergreen;
                }
                catch (Exception error)
                {
                    evergreenError = error;
                    WriteWebView2ModeLog("Evergreen unavailable (" + error.Message + "); falling back to Fixed "
                        + ShellPaths.FixedWebView2Version);
                }
            }

            var fixedDir = ShellPaths.FindWebView2Dir(appDir, name => Environment.GetEnvironmentVariable(name));
            if (fixedDir == null)
            {
                if (evergreenError != null)
                    throw new InvalidOperationException(
                        "系统 WebView2 初始化失败（" + evergreenError.Message + "），且本机没有随包的 WebView2 Fixed Version "
                        + ShellPaths.FixedWebView2Version + " 运行时（安装时系统 WebView2 版本更高，已跳过随包安装）。"
                        + "请先运行安装包同目录的 WebView2-Fixed-" + ShellPaths.FixedWebView2Version
                        + "-Setup.exe，或修复/重装系统的 WebView2 Runtime 后重试。");
                throw new InvalidOperationException(
                    "找不到 WebView2 Fixed Version " + ShellPaths.FixedWebView2Version + " 运行时：它应在 %LOCALAPPDATA%\\WebView2\\"
                    + ShellPaths.FixedWebView2Version + "（安装器放入）或程序目录的 WebView2\\ 下，也可设置 LINKBOTS_WIN7_WEBVIEW2_DIR。");
            }
            WriteWebView2ModeLog("Fixed " + ShellPaths.FixedWebView2Version + " (" + fixedDir + ")");
            return await CoreWebView2Environment.CreateAsync(fixedDir, userDataFolder);
        }

        /// <summary>Leave a small, token-free evidence trail of which WebView2 runtime was selected.</summary>
        private void WriteWebView2ModeLog(string message)
        {
            try
            {
                var dir = Path.Combine(_appData ?? ShellPaths.AppData(null), "logs");
                Directory.CreateDirectory(dir);
                File.AppendAllText(Path.Combine(dir, "webview2.log"),
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + message + Environment.NewLine);
            }
            catch { }
        }

        // The WinForms WebView2 control keeps its CoreWebView2Controller private and exposes no
        // AcceleratorKeyPressed event of its own; subscribe to the controller's event directly, so the
        // shell's shortcuts also work while the DSH page has focus.
        private void HookAcceleratorKeys()
        {
            try
            {
                var field = typeof(WebView2).GetField("_coreWebView2Controller", BindingFlags.NonPublic | BindingFlags.Instance);
                if (field != null)
                {
                    var controller = field.GetValue(_webView) as CoreWebView2Controller;
                    if (controller != null) controller.AcceleratorKeyPressed += OnAcceleratorKeyPressed;
                }
            }
            catch { }
        }

        // The window stays on the Host's loopback origin; a link to anywhere else is the user's browser.
        private void OnNavigationStarting(object sender, CoreWebView2NavigationStartingEventArgs e)
        {
            if (IsOwnAddress(e.Uri)) return;
            e.Cancel = true;
            OpenExternal(e.Uri);
        }

        private void OnNewWindowRequested(object sender, CoreWebView2NewWindowRequestedEventArgs e)
        {
            e.Handled = true;
            var core = _webView.CoreWebView2;
            if (core != null && IsOwnAddress(e.Uri)) { core.Navigate(e.Uri); return; }
            OpenExternal(e.Uri);
        }

        // The page's caption buttons and drag strip (PageInjection.FrameScript) and the boot page's
        // bridge (PageInjection.BootBridgeScript) post their actions here.
        private void OnWebMessage(object sender, CoreWebView2WebMessageReceivedEventArgs e)
        {
            // Only the shell's own pages may drive the window: the Host's loopback origin and the boot
            // page. A postMessage from any other document (an iframe, a page reached by a link) is ignored.
            if (!DshOutput.IsLoopbackUrl(e.Source) && !BootPage.IsBootUrl(e.Source)) return;
            string message;
            try { message = e.TryGetWebMessageAsString(); } catch { return; }
            try
            {
                var root = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(message);
                if (root == null || !root.ContainsKey("source")) return;
                var source = root["source"] as string;
                if (source == "linkbot-cs-caption")
                {
                    if (!root.ContainsKey("act")) return;
                    var act = root["act"] as string;
                    switch (act)
                    {
                        case "min": WindowState = FormWindowState.Minimized; break;
                        case "max": ToggleMaximize(); break;
                        case "close": Close(); break;
                        case "drag": BeginWindowDrag(); break;
                    }
                }
                else if (source == "linkbot-directory-picker")
                {
                    // The page's desktop folder-picker bridge (PageInjection.DirectoryPickerScript):
                    // show the native folder dialog on the UI thread and post the chosen path back.
                    var id = root.ContainsKey("id") ? root["id"] : null;
                    if (IsHandleCreated) BeginInvoke(new Action(() => PickDirectory(id)));
                }
                else if (source == "linkbot-cs-boot")
                {
                    if (!root.ContainsKey("cmd")) return;
                    var cmd = root["cmd"] as string;
                    if (cmd == "retry") { var ignored = RestartAsync(); }
                    else if (cmd == "openPath")
                    {
                        var what = root.ContainsKey("what") ? root["what"] as string : null;
                        if (what == "logs") OpenPath(Path.Combine(_appData ?? ShellPaths.AppData(null), "logs"));
                        else if (what == "data") OpenPath(_dshHome ?? DefaultDshHome());
                    }
                }
            }
            catch { }
        }

        /// <summary>
        /// The desktop folder picker (globalThis.__DSH_DIRECTORY_PICKER__.pick()): DSH's native directory
        /// picker and dsh-bots' "选择文件夹…" wait for the chosen path; cancel resolves null.
        /// </summary>
        private void PickDirectory(object id)
        {
            string path = null;
            try
            {
                using (var dialog = new FolderBrowserDialog())
                {
                    dialog.Description = "选择文件夹";
                    dialog.ShowNewFolderButton = true;
                    var start = _dshHome ?? DefaultDshHome();
                    if (!string.IsNullOrEmpty(start) && Directory.Exists(start)) dialog.SelectedPath = start;
                    if (dialog.ShowDialog(this) == DialogResult.OK) path = dialog.SelectedPath;
                }
            }
            catch { }
            try
            {
                var payload = new Dictionary<string, object>();
                payload["source"] = "linkbot-directory-picker";
                payload["id"] = id;
                payload["path"] = path;
                var core = _webView.CoreWebView2;
                if (core != null) core.PostWebMessageAsJson(new JavaScriptSerializer().Serialize(payload));
            }
            catch { }
        }

        private void ToggleMaximize()
        {
            WindowState = WindowState == FormWindowState.Maximized ? FormWindowState.Normal : FormWindowState.Maximized;
        }

        private const int WM_NCLBUTTONDOWN = 0xA1;
        private const int HTCAPTION = 2;

        [DllImport("user32.dll")]
        private static extern bool ReleaseCapture();

        [DllImport("user32.dll")]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

        private void BeginWindowDrag()
        {
            ReleaseCapture();
            SendMessage(Handle, WM_NCLBUTTONDOWN, (IntPtr)HTCAPTION, IntPtr.Zero);
        }

        private static bool IsOwnAddress(string uri)
        {
            return DshOutput.IsLoopbackUrl(uri)
                || BootPage.IsBootUrl(uri)
                || (uri != null && (uri.StartsWith("about:", StringComparison.OrdinalIgnoreCase)
                                   || uri.StartsWith("data:", StringComparison.OrdinalIgnoreCase)));
        }

        private static void OpenExternal(string url)
        {
            try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
        }

        private void ShowFailure(Exception error)
        {
            if (IsDisposed) return;
            if (_showingBoot)
            {
                // The boot page has the Electron shell's failure block (启动失败 + message + buttons).
                PostBootMessage(BootPage.ErrorMessage(error.Message));
            }
            else
            {
                // The boot page could not even be loaded (WebView2 missing): fall back to the label.
                if (_status.IsDisposed) return;
                _status.Visible = true;
                _status.BringToFront();
                _status.Text = "启动失败：\n" + error.Message;
                _failActions.Visible = true;
                _failActions.BringToFront();
            }
            if (_host != null) { _host.Stop(); _host = null; }
        }

        private string DefaultDshHome()
        {
            Func<string, string> env = name => Environment.GetEnvironmentVariable(name);
            var appData = ShellPaths.AppData(env("LINKBOTS_WIN7_APP_DATA"));
            return ShellPaths.FirstEnv(env, "LINKBOTS_WIN7_DSH_HOME")
                ?? ShellPaths.DefaultDshHome(AppDomain.CurrentDomain.BaseDirectory, appData);
        }

        private static void OpenPath(string path)
        {
            try
            {
                Directory.CreateDirectory(path);
                Process.Start(new ProcessStartInfo(path) { UseShellExecute = true });
            }
            catch { }
        }

        private async Task RestartAsync()
        {
            // Re-entry guard: a held/pressed-twice shortcut (or the retry button) must not start a
            // second Host while this one is still being replaced.
            if (_restarting) return;
            _restarting = true;
            try
            {
                if (_host != null) { _host.Dispose(); _host = null; }
                await StartAsync();
            }
            catch { }
            finally { _restarting = false; }
        }

        private bool _restarting;
        private bool _fullScreen;

        private void ToggleFullScreen()
        {
            _fullScreen = !_fullScreen;
            MaximizedBounds = _fullScreen ? Screen.FromControl(this).Bounds : Screen.FromControl(this).WorkingArea;
            WindowState = _fullScreen ? FormWindowState.Maximized : FormWindowState.Normal;
        }

        // Same shortcuts the Electron shell's (invisible) application menu registers.
        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            return HandleShortcut(keyData) || base.ProcessCmdKey(ref msg, keyData);
        }

        // WebView2 has its own window/focus: WinForms' ProcessCmdKey does not see keys while the page
        // is focused. The control forwards CoreWebView2Controller.AcceleratorKeyPressed for those.
        private void OnAcceleratorKeyPressed(object sender, CoreWebView2AcceleratorKeyPressedEventArgs e)
        {
            if (e.KeyEventKind != CoreWebView2KeyEventKind.KeyDown && e.KeyEventKind != CoreWebView2KeyEventKind.SystemKeyDown) return;
            var keyData = (Keys)e.VirtualKey | Control.ModifierKeys;
            if (HandleShortcut(keyData)) e.Handled = true;
        }

        private bool HandleShortcut(Keys keyData)
        {
            var core = _webView.CoreWebView2;
            switch (keyData)
            {
                case Keys.Control | Keys.Shift | Keys.F5: { var ignored = RestartAsync(); return true; }
                case Keys.Control | Keys.Shift | Keys.D: OpenPath(_dshHome ?? DefaultDshHome()); return true;
                case Keys.Control | Keys.Shift | Keys.L: OpenPath(Path.Combine(_appData ?? ShellPaths.AppData(null), "logs")); return true;
                case Keys.Control | Keys.R: if (core != null) core.Reload(); return true;
                case Keys.F12: if (core != null) core.OpenDevToolsWindow(); return true;
                case Keys.Control | Keys.D0: _webView.ZoomFactor = 1.0; return true;
                case Keys.Control | Keys.Oemplus: _webView.ZoomFactor = Math.Min(3.0, _webView.ZoomFactor + 0.1); return true;
                case Keys.Control | Keys.Add: _webView.ZoomFactor = Math.Min(3.0, _webView.ZoomFactor + 0.1); return true;
                case Keys.Control | Keys.OemMinus: _webView.ZoomFactor = Math.Max(0.3, _webView.ZoomFactor - 0.1); return true;
                case Keys.Control | Keys.Subtract: _webView.ZoomFactor = Math.Max(0.3, _webView.ZoomFactor - 0.1); return true;
                case Keys.F11: ToggleFullScreen(); return true;
                case Keys.Control | Keys.Q: Close(); return true;
            }
            return false;
        }
    }
}
