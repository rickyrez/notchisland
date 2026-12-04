using System;
using System.Collections.Generic;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;

namespace NotchIsland
{
    /// <summary>Jendela pengaturan bergaya Alcove (gelap, sidebar kiri, kartu bulat).</summary>
    public sealed class SettingsWindow : Window
    {
        private static readonly Brush Bg = new SolidColorBrush(Color.FromRgb(0x1C, 0x1C, 0x1E));
        private static readonly Brush SidebarBg = new SolidColorBrush(Color.FromRgb(0x16, 0x16, 0x18));
        private static readonly Brush CardBg = new SolidColorBrush(Color.FromRgb(0x2C, 0x2C, 0x2E));
        private static readonly Brush Divider = new SolidColorBrush(Color.FromArgb(0x22, 0xFF, 0xFF, 0xFF));
        private static readonly Brush Selected = new SolidColorBrush(Color.FromArgb(0x2A, 0xFF, 0xFF, 0xFF));

        private readonly AppSettings _s = AppSettings.Current;
        private readonly ContentControl _page = new();
        private readonly List<(Button btn, string key)> _nav = new();

        private record PageDef(string Key, string Title, string Glyph, Color Tile, Func<UIElement> Build);
        private readonly List<(string? group, PageDef[] pages)> _groups;

        public SettingsWindow()
        {
            Title = "Pengaturan NotchIsland";
            Width = 780; Height = 540; MinWidth = 680; MinHeight = 440;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = Bg;
            Foreground = Brushes.White;
            FontFamily = (FontFamily)Application.Current.FindResource("UiFont");
            try { Icon = BitmapFrame.Create(new Uri("pack://application:,,,/Assets/NotchIsland.ico")); } catch { }

            _groups = new()
            {
                (null, new[] { new PageDef("general", "Umum", "", Color.FromRgb(0x8E, 0x8E, 0x93), GeneralPage) }),
                ("Notifikasi", new[]
                {
                    new PageDef("battery", "Baterai", "", Color.FromRgb(0x30, 0xD1, 0x58), BatteryPage),
                    new PageDef("display", "Layar", "", Color.FromRgb(0x0A, 0x84, 0xFF), DisplayPage),
                    new PageDef("sound", "Suara", "", Color.FromRgb(0xFF, 0x37, 0x5F), SoundPage),
                }),
                ("Live Activities", new[]
                {
                    new PageDef("nowPlaying", "Sedang Diputar", "", Color.FromRgb(0xFF, 0x9F, 0x0A), NowPlayingPage),
                }),
                ("NotchIsland", new[]
                {
                    new PageDef("about", "Tentang", "", Color.FromRgb(0x5E, 0x5C, 0xE6), AboutPage),
                }),
            };

            var root = new Grid();
            root.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(210) });
            root.ColumnDefinitions.Add(new ColumnDefinition());

            // ---------- sidebar ----------
            var side = new StackPanel { Margin = new Thickness(10, 14, 10, 10) };
            foreach (var (group, pages) in _groups)
            {
                if (group != null)
                    side.Children.Add(new TextBlock
                    {
                        Text = group, FontSize = 11, FontWeight = FontWeights.SemiBold,
                        Foreground = (Brush)Application.Current.FindResource("Muted"),
                        Margin = new Thickness(10, 14, 0, 4)
                    });
                foreach (var p in pages)
                {
                    var row = new StackPanel { Orientation = Orientation.Horizontal };
                    row.Children.Add(Tile(p.Glyph, p.Tile, 22));
                    row.Children.Add(new TextBlock { Text = p.Title, FontSize = 13, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(9, 0, 0, 0) });
                    var b = new Button { Content = row, Style = (Style)Application.Current.FindResource("SidebarButton"), Margin = new Thickness(0, 1, 0, 1) };
                    var page = p;
                    b.Click += (_, _) => Show(page);
                    side.Children.Add(b);
                    _nav.Add((b, p.Key));
                }
            }
            var sideHost = new Border { Background = SidebarBg, Child = new ScrollViewer { Content = side, VerticalScrollBarVisibility = ScrollBarVisibility.Auto } };
            root.Children.Add(sideHost);

            // ---------- isi ----------
            var content = new ScrollViewer { Content = _page, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(26, 20, 26, 20) };
            Grid.SetColumn(content, 1);
            root.Children.Add(content);

            Content = root;
            Show(_groups[0].pages[0]);
        }

        private void Show(PageDef p)
        {
            foreach (var (btn, key) in _nav) btn.Background = key == p.Key ? Selected : Brushes.Transparent;

            var panel = new StackPanel();
            var header = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 16) };
            header.Children.Add(Tile(p.Glyph, p.Tile, 30));
            header.Children.Add(new TextBlock { Text = p.Title, FontSize = 22, FontWeight = FontWeights.Bold, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(12, 0, 0, 0) });
            panel.Children.Add(header);
            panel.Children.Add(p.Build());

            panel.Opacity = 0;
            panel.RenderTransform = new TranslateTransform(0, 8);
            _page.Content = panel;
            var d = TimeSpan.FromSeconds(0.22);
            var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
            panel.BeginAnimation(OpacityProperty, new DoubleAnimation(1, d) { EasingFunction = ease });
            panel.RenderTransform.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(0, d) { EasingFunction = ease });
        }

        // ================= Halaman =================

        private UIElement GeneralPage()
        {
            var sp = new StackPanel();
            sp.Children.Add(Card(
                Toggle("Buka saat login", "Berjalan otomatis dengan hak Administrator (Task Scheduler), tanpa dialog UAC.",
                    () => _s.StartAtLogin, v => { _s.StartAtLogin = v; StartupTask.Apply(v); }),
                Toggle("Sembunyikan saat layar penuh", "Pulau disembunyikan saat game atau video layar penuh.",
                    () => _s.HideInFullscreen, v => _s.HideInFullscreen = v)));
            sp.Children.Add(Footer("Arahkan kursor ke pulau di tengah atas layar untuk membuka panel. Klik kanan ikon di tray untuk keluar."));
            return sp;
        }

        private UIElement BatteryPage() => WithFooter(Card(
            Toggle("Notifikasi baterai", "Tampilkan saat charger dicolok/dicabut dan saat baterai di bawah 20%.",
                () => _s.BatteryAlerts, v => _s.BatteryAlerts = v)),
            Power.Read().HasBattery ? "Indikator baterai bergaya iPhone tampil di panel yang terbuka."
                                    : "Perangkat ini tidak memiliki baterai.");

        private UIElement DisplayPage() => WithFooter(Card(
            Toggle("HUD kecerahan", "Tampilkan perubahan kecerahan di pulau.",
                () => _s.BrightnessHud, v => _s.BrightnessHud = v)),
            "Hanya untuk layar bawaan laptop (dibaca lewat WMI). Monitor eksternal biasanya tidak didukung.");

        private UIElement SoundPage() => WithFooter(Card(
            Toggle("HUD volume", "Tampilkan perubahan volume di pulau.",
                () => _s.VolumeHud, v => _s.VolumeHud = v),
            Toggle("Gulir untuk mengatur volume", "Gulir roda mouse di atas pulau untuk menaikkan/menurunkan volume.",
                () => _s.ScrollVolume, v => _s.ScrollVolume = v)),
            "Popup volume bawaan Windows tetap muncul; Windows tidak mengizinkan aplikasi lain menggantinya.");

        private UIElement NowPlayingPage() => WithFooter(Card(
            Toggle("Judul lagu di pulau", "Tampilkan judul di samping artwork saat musik diputar.",
                () => _s.ShowTitleInPill, v => _s.ShowTitleInPill = v),
            Toggle("Lirik di panel", "Satu baris lirik tersinkron di panel yang terbuka.",
                () => _s.LyricsInPanel, v => _s.LyricsInPanel = v),
            Toggle("Lirik mengambang", "Lirik transparan di bawah pulau saat musik diputar.",
                () => _s.FloatingLyrics, v => _s.FloatingLyrics = v),
            Toggle("Notifikasi ganti lagu", "Tampilkan judul lagu baru sebentar.",
                () => _s.TrackChangeAlerts, v => _s.TrackChangeAlerts = v)),
            "Mendukung Spotify, Apple Music, YouTube di browser, dan aplikasi lain yang memakai kontrol media Windows. Lirik dari LRCLIB.");

        private UIElement AboutPage()
        {
            var ver = Assembly.GetExecutingAssembly().GetName().Version;
            var sp = new StackPanel();
            sp.Children.Add(Card(
                Info("Versi", ver != null ? $"{ver.Major}.{ver.Minor}.{ver.Build}" : "1.0.0"),
                Info("Hak akses", App.IsAdmin ? "Administrator ✓" : "Pengguna biasa"),
                Info("Sistem", Environment.OSVersion.VersionString),
                Info("Data", AppSettings.Folder)));
            var quit = new Button
            {
                Content = "Keluar", Padding = new Thickness(18, 6, 18, 6), Margin = new Thickness(0, 14, 0, 0),
                HorizontalAlignment = HorizontalAlignment.Left, Cursor = System.Windows.Input.Cursors.Hand
            };
            quit.Click += (_, _) => (Application.Current as App)?.Quit();
            sp.Children.Add(quit);
            return sp;
        }

        // ================= Komponen =================

        private static Border Tile(string glyph, Color color, double size) => new()
        {
            Width = size, Height = size, CornerRadius = new CornerRadius(size * 0.26),
            Background = new LinearGradientBrush(Lighten(color, 0.18), color, 90),
            Child = new TextBlock
            {
                Text = glyph, FontFamily = (FontFamily)Application.Current.FindResource("IconFont"),
                FontSize = size * 0.52, Foreground = Brushes.White,
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center
            }
        };

        private static Color Lighten(Color c, double f) => Color.FromRgb(
            (byte)(c.R + (255 - c.R) * f), (byte)(c.G + (255 - c.G) * f), (byte)(c.B + (255 - c.B) * f));

        private static Border Card(params UIElement[] rows)
        {
            var sp = new StackPanel();
            for (int i = 0; i < rows.Length; i++)
            {
                if (i > 0) sp.Children.Add(new Border { Height = 1, Background = Divider, Margin = new Thickness(14, 0, 0, 0) });
                sp.Children.Add(rows[i]);
            }
            return new Border { Background = CardBg, CornerRadius = new CornerRadius(12), Child = sp, Margin = new Thickness(0, 0, 0, 4) };
        }

        private UIElement Toggle(string title, string subtitle, Func<bool> get, Action<bool> set)
        {
            var g = new Grid { Margin = new Thickness(14, 10, 14, 10) };
            g.ColumnDefinitions.Add(new ColumnDefinition());
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var text = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 12, 0) };
            text.Children.Add(new TextBlock { Text = title, FontSize = 13 });
            text.Children.Add(new TextBlock
            {
                Text = subtitle, FontSize = 11.5, TextWrapping = TextWrapping.Wrap,
                Foreground = (Brush)Application.Current.FindResource("Muted"), Margin = new Thickness(0, 2, 0, 0)
            });
            g.Children.Add(text);
            var sw = new CheckBox { Style = (Style)Application.Current.FindResource("Switch"), IsChecked = get(), VerticalAlignment = VerticalAlignment.Center };
            sw.Click += (_, _) => { set(sw.IsChecked == true); _s.Save(); };
            Grid.SetColumn(sw, 1);
            g.Children.Add(sw);
            return g;
        }

        private static UIElement Info(string label, string value)
        {
            var g = new Grid { Margin = new Thickness(14, 10, 14, 10) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition());
            g.Children.Add(new TextBlock { Text = label, FontSize = 13 });
            var v = new TextBlock
            {
                Text = value, FontSize = 12.5, Foreground = (Brush)Application.Current.FindResource("Muted"),
                HorizontalAlignment = HorizontalAlignment.Right, TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(16, 0, 0, 0)
            };
            Grid.SetColumn(v, 1);
            g.Children.Add(v);
            return g;
        }

        private static TextBlock Footer(string text) => new()
        {
            Text = text, FontSize = 11.5, TextWrapping = TextWrapping.Wrap,
            Foreground = (Brush)Application.Current.FindResource("Muted"), Margin = new Thickness(6, 8, 6, 0)
        };

        private static UIElement WithFooter(UIElement card, string footer)
        {
            var sp = new StackPanel();
            sp.Children.Add(card);
            sp.Children.Add(Footer(footer));
            return sp;
        }
    }
}
