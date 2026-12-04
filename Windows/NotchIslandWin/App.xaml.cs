using System;
using System.IO;
using System.Security.Principal;
using System.Threading;
using System.Windows;
using System.Windows.Threading;
using WinForms = System.Windows.Forms;

namespace NotchIsland
{
    public partial class App : Application
    {
        private Mutex? _single;
        private WinForms.NotifyIcon? _tray;
        private IslandWindow? _island;
        private SettingsWindow? _settings;

        public static bool IsAdmin
        {
            get
            {
                try { return new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator); }
                catch { return false; }
            }
        }

        protected override void OnStartup(StartupEventArgs e)
        {
            // satu instance saja
            _single = new Mutex(true, "NotchIsland.SingleInstance", out bool first);
            if (!first) { Shutdown(); return; }

            DispatcherUnhandledException += (_, ex) => { Log(ex.Exception); ex.Handled = true; };
            AppDomain.CurrentDomain.UnhandledException += (_, ex) => Log(ex.ExceptionObject as Exception);

            // animasi lebih halus di layar refresh rate tinggi
            System.Windows.Media.Animation.Timeline.DesiredFrameRateProperty.OverrideMetadata(
                typeof(System.Windows.Media.Animation.Timeline), new FrameworkPropertyMetadata(120));

            base.OnStartup(e);

            _island = new IslandWindow();
            _island.Show();

            SetupTray();

            // perbarui tugas "mulai saat login" (path .exe bisa berubah kalau dipindah)
            if (AppSettings.Current.StartAtLogin) StartupTask.Apply(true);
        }

        private void SetupTray()
        {
            System.Drawing.Icon? icon = null;
            try { icon = System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath ?? ""); } catch { }

            var menu = new WinForms.ContextMenuStrip();
            menu.Items.Add("Pengaturan…", null, (_, _) => ShowSettings());
            menu.Items.Add(new WinForms.ToolStripSeparator());
            menu.Items.Add("Keluar", null, (_, _) => Quit());

            _tray = new WinForms.NotifyIcon
            {
                Icon = icon ?? System.Drawing.SystemIcons.Application,
                Text = "NotchIsland",
                Visible = true,
                ContextMenuStrip = menu
            };
            _tray.DoubleClick += (_, _) => ShowSettings();
        }

        public void ShowSettings()
        {
            Dispatcher.Invoke(() =>
            {
                if (_settings == null || !_settings.IsLoaded)
                {
                    _settings = new SettingsWindow();
                    _settings.Closed += (_, _) => _settings = null;
                    _settings.Show();
                }
                if (_settings.WindowState == WindowState.Minimized) _settings.WindowState = WindowState.Normal;
                _settings.Activate();
            });
        }

        public void Quit()
        {
            if (_tray != null) { _tray.Visible = false; _tray.Dispose(); }
            _island?.Close();
            Shutdown();
        }

        protected override void OnExit(ExitEventArgs e)
        {
            if (_tray != null) { _tray.Visible = false; _tray.Dispose(); }
            base.OnExit(e);
        }

        public static void Log(Exception? ex)
        {
            if (ex == null) return;
            try
            {
                Directory.CreateDirectory(AppSettings.Folder);
                File.AppendAllText(Path.Combine(AppSettings.Folder, "error.log"),
                    $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {ex}\n\n");
            }
            catch { }
        }
    }
}
