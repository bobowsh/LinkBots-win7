using System;
using System.IO;
using System.Text;

namespace LinkBotsWin7
{
    /// <summary>
    /// Scripts the shell puts into every page before DSH's own scripts run (WebView2
    /// <c>AddScriptToExecuteOnDocumentCreatedAsync</c>). They bring over what the Electron shell's
    /// preload.cjs does, plus the JavaScript APIs the DSH 0.3.0 frontend expects but Chromium 109
    /// (the last Win7 engine: WebView2 Fixed Version 109.0.1518.78) does not have.
    ///
    /// The scripts live as embedded resources under <c>inject\*.js</c> so they stay valid
    /// JavaScript (checked by node) and the C# remains C# 6 / VS2015 syntax.
    /// </summary>
    public static class PageInjection
    {
        private static readonly string PolyfillText = Read("polyfill.js");
        private static readonly string CssFallbackText = Read("css-fallback.js");
        private static readonly string DesktopMarkerText = Read("desktop-marker.js");
        private static readonly string DirectoryPickerText = Read("directory-picker.js");
        private static readonly string HideOfficialEntriesText = Read("hide-official-entries.js");
        private static readonly string FrameText = Read("frame.js");
        private static readonly string BootBridgeText = Read("boot-bridge.js");
        private static readonly string BootChromeText = Read("boot-chrome.js");
        private static readonly string BotsStartupText = Read("bots-startup.js");
        private static readonly string LoadingScreenText = Read("loading-screen.js");

        private static string Read(string name)
        {
            var resource = "LinkBotsWin7.inject." + name;
            using (var stream = typeof(PageInjection).Assembly.GetManifestResourceStream(resource))
            {
                if (stream == null) throw new InvalidOperationException("missing embedded script: " + resource);
                using (var reader = new StreamReader(stream, Encoding.UTF8))
                {
                    return reader.ReadToEnd();
                }
            }
        }

        /// <summary>
        /// Chromium 109 polyfills for the DSH Web frontend. The 0.3.0-rc.3 client bundles call
        /// <c>Promise.withResolvers</c> (Chrome 119+) and <c>AbortSignal.any</c> (Chrome 116+); without
        /// them the page throws on load and stops at "加载中…". The remaining entries cover the other
        /// post-109 standard APIs the frontend bundles can reach (Array change-by-copy, groupBy,
        /// Array.fromAsync, URL.canParse, String well-formed helpers, ArrayBuffer transfer).
        /// </summary>
        public static string PolyfillScript { get { return PolyfillText; } }

        /// <summary>
        /// Chromium 109 CSS fallback: CSS color-mix() (Chrome 111+) and light-dark() (Chrome 123+) are
        /// dropped whole by 109, taking tinted chips/tags, card fills, selection colours and hover washes
        /// with them. The script rewrites the page's style blocks and same-origin stylesheets, resolving
        /// var() chains and pre-mixing the colours to plain rgba(); a no-op in a newer engine.
        /// </summary>
        public static string CssFallbackScript { get { return CssFallbackText; } }

        /// <summary>
        /// DSH's "this is a desktop shell" marker: the web frontend checks only for the presence of
        /// <c>dshDesktop</c> to drop the web welcome notice and the automatic API-key onboarding.
        /// Without a <c>protocolVersion</c> the optional desktop bridges stay undefined and the web
        /// behaviour is kept (same as the Electron preload: <c>contextBridge.exposeInMainWorld('dshDesktop', {})</c>).
        /// </summary>
        public static string DesktopMarkerScript { get { return DesktopMarkerText; } }

        /// <summary>
        /// The desktop folder-picker bridge (globalThis.__DSH_DIRECTORY_PICKER__.pick()): DSH 0.3.0's
        /// native directory picker and dsh-bots' "选择文件夹…" (LegacyImportModal / add project / add skill
        /// from a folder) call it when present. MainForm opens the WinForms FolderBrowserDialog and posts
        /// the chosen path (or null on cancel) back as a web message.
        /// </summary>
        public static string DirectoryPickerScript { get { return DirectoryPickerText; } }

        /// <summary>
        /// Hide DeepSeek's own entries in the sidebar account menu: "Sign in / 登录" (user icon) and
        /// "Feedback / 意见反馈" (paper-plane icon); "Settings / 设置" stays. The menu items are created
        /// each time the menu opens, so a persistent stylesheet keyed on the menu primitive's stable
        /// role + icon attributes is used (same selectors as the Electron preload).
        /// </summary>
        public static string HideOfficialEntriesScript { get { return HideOfficialEntriesText; } }

        /// <summary>
        /// The frameless window frame, the way the Electron preload does it on Windows: mark the
        /// document so DSH's own layout reserves the 40px caption row (data-windows-titlebar), then add
        /// the minimize/maximize/close buttons at its right end (the browser has no titleBarOverlay)
        /// and report a drag on the band. The clicks arrive as web messages in MainForm.
        /// </summary>
        public static string FrameScript { get { return FrameText; } }

        /// <summary>
        /// The boot page's bridge: the Electron shell exposes <c>window.linkbot</c> from its preload.
        /// <c>onStatus(listener)</c> receives <c>{text}</c> progress lines and <c>{error}</c> failures,
        /// <c>retry()</c> starts the Host again, <c>openPath('logs'|'data')</c> opens a folder. Here the
        /// page's chrome.webview postMessage pair carries the same calls; MainForm answers them.
        /// </summary>
        public static string BootBridgeScript { get { return BootBridgeText; } }

        /// <summary>
        /// The window's caption buttons and drag strip over the boot page. The Electron shell gets
        /// them from its native titleBarOverlay; here they are HTML like FrameScript's, but the boot
        /// page's CSP (style-src 'self') blocks an injected &lt;style&gt;, so the rules come from the
        /// same-origin boot-chrome.css this script links.
        /// </summary>
        public static string BootChromeScript { get { return BootChromeText; } }

        /// <summary>
        /// Startup view: open the Bots view if the page lands on the default home (same fallback as
        /// LinkBotsCs' BotsStartupScript) and fold Harness's left sidebar away when the Bots view is
        /// showing at startup — dsh-bots' own foldSidebar only fires on the panel transition, which the
        /// automatic start-up entry can beat, leaving the sidebar expanded beside the Bots panel.
        /// </summary>
        public static string BotsStartupScript { get { return BotsStartupText; } }

        /// <summary>Restyle DSH's own "正在加载设置…" splash to match the shell boot page (dark, centered, LB mark + bar).</summary>
        public static string LoadingScreenScript { get { return LoadingScreenText; } }

        /// <summary>All the page scripts, in order. The Chromium 109 polyfills go first so the page's own scripts see them.</summary>
        public static string InitScript
        {
            get
            {
                return PolyfillText.TrimEnd() + "\n"
                    + CssFallbackText.TrimEnd() + "\n"
                    + DesktopMarkerText.TrimEnd() + "\n"
                    + DirectoryPickerText.TrimEnd() + "\n"
                    + HideOfficialEntriesText.TrimEnd() + "\n"
                    + FrameText.TrimEnd() + "\n"
                    + BootBridgeText.TrimEnd() + "\n"
                    + BootChromeText.TrimEnd() + "\n"
                    + BotsStartupText.TrimEnd() + "\n"
                    + LoadingScreenText.TrimEnd();
            }
        }
    }
}
