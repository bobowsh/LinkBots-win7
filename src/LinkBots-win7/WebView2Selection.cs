using System;

namespace LinkBotsWin7
{
    /// <summary>Which WebView2 runtime the shell should load.</summary>
    public enum WebView2Mode
    {
        /// <summary>The bundled Fixed Version runtime (109.0.1518.78), loaded from an explicit folder.</summary>
        Fixed109,
        /// <summary>A newer system (Evergreen) WebView2, loaded with a null browserExecutableFolder.</summary>
        Evergreen,
    }

    /// <summary>
    /// Pure decision logic for choosing the WebView2 runtime, kept free of WinForms/WebView2 calls so
    /// it can be unit tested. The decision is deliberately conservative: Windows 7 has no Evergreen
    /// WebView2 at all (Microsoft shipped Fixed Version 109 there, which is exactly what we bundle),
    /// so a pre-Windows-8 host is ALWAYS sent to Fixed 109, whatever the version probe says.
    /// </summary>
    public static class WebView2Selection
    {
        /// <summary>Set to 1/true to force the bundled Fixed 109 runtime (fallback and Win7 verification).</summary>
        public const string ForceFixedEnv = "LINKBOTS_WIN7_WEBVIEW2_FORCE_FIXED";

        /// <summary>True for the values that explicitly request the bundled runtime.</summary>
        public static bool IsForceFixed(string value)
        {
            if (string.IsNullOrWhiteSpace(value)) return false;
            var trimmed = value.Trim();
            return trimmed == "1"
                || string.Equals(trimmed, "true", StringComparison.OrdinalIgnoreCase)
                || string.Equals(trimmed, "yes", StringComparison.OrdinalIgnoreCase)
                || string.Equals(trimmed, "on", StringComparison.OrdinalIgnoreCase);
        }

        /// <summary>Parses a four-part dotted WebView2 version; null for anything unparseable.</summary>
        public static Version ParseVersion(string value)
        {
            if (string.IsNullOrWhiteSpace(value)) return null;
            Version parsed;
            return Version.TryParse(value.Trim(), out parsed) ? parsed : null;
        }

        /// <summary>Compares two dotted versions: -1 / 0 / 1, with null sorting below any real version.</summary>
        public static int Compare(string left, string right)
        {
            var l = ParseVersion(left);
            var r = ParseVersion(right);
            if (l == null && r == null) return 0;
            if (l == null) return -1;
            if (r == null) return 1;
            return l.CompareTo(r);
        }

        /// <summary>
        /// Evergreen is used only on a post-Win7 host that reports a system WebView2 strictly newer
        /// than the bundled version, with no force-fixed override. Every other case — including the
        /// Win7 case — stays on Fixed 109.
        /// </summary>
        public static WebView2Mode Choose(bool preWindows8, string availableVersion, string forceFixed)
        {
            if (preWindows8 || IsForceFixed(forceFixed)) return WebView2Mode.Fixed109;
            if (Compare(availableVersion, ShellPaths.FixedWebView2Version) > 0) return WebView2Mode.Evergreen;
            return WebView2Mode.Fixed109;
        }
    }
}
