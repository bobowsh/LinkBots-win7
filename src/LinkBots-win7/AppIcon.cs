using System.Drawing;
using System.Reflection;

namespace LinkBotsWin7
{
    /// <summary>
    /// The LinkBots application icon. assets\LinkBots.ico is the exe's ApplicationIcon (set in the
    /// .csproj) and is also compiled into this assembly, so MainForm can use the same multi-size icon
    /// for the window title bar, taskbar and Alt+Tab.
    /// </summary>
    public static class AppIcon
    {
        public const string ResourceName = "LinkBotsWin7.app.ico";

        public static Icon Load()
        {
            using (var stream = typeof(AppIcon).Assembly.GetManifestResourceStream(ResourceName))
            {
                return stream == null ? null : new Icon(stream);
            }
        }
    }
}
