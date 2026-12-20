using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace LinkBotsWin7
{
    internal static class Program
    {
        [STAThread]
        private static void Main()
        {
            // Single instance, like the Electron shell: a second launch brings the first window forward
            // instead of starting a second DSH Host (two Hosts would fight over host-port.json).
            bool createdNew;
            using (var mutex = new System.Threading.Mutex(true, @"Local\LinkBots-win7", out createdNew))
            {
                if (!createdNew)
                {
                    BringExistingToFront();
                    return;
                }

                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new MainForm());
            }
        }

        private static void BringExistingToFront()
        {
            // The process is now LinkBots.exe, the same image name as the Electron LinkBots app: match
            // the exact executable path so a second launch never raises the other product's window.
            var self = Process.GetCurrentProcess();
            string selfPath;
            try { selfPath = self.MainModule.FileName; }
            catch { return; }
            foreach (var process in Process.GetProcessesByName("LinkBots"))
            {
                if (process.Id == self.Id || process.MainWindowHandle == IntPtr.Zero) continue;
                try
                {
                    if (!string.Equals(process.MainModule.FileName, selfPath, StringComparison.OrdinalIgnoreCase)) continue;
                }
                catch { continue; }
                ShowWindow(process.MainWindowHandle, SW_RESTORE);
                SetForegroundWindow(process.MainWindowHandle);
                return;
            }
        }

        private const int SW_RESTORE = 9;

        [DllImport("user32.dll")]
        private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

        [DllImport("user32.dll")]
        private static extern bool SetForegroundWindow(IntPtr hWnd);
    }
}
