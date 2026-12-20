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
            foreach (var process in Process.GetProcessesByName("LinkBots-win7"))
            {
                if (process.Id == Process.GetCurrentProcess().Id || process.MainWindowHandle == IntPtr.Zero) continue;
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
