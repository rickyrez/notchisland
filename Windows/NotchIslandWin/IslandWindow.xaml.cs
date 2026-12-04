using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using System.Windows.Threading;
using WinForms = System.Windows.Forms;

namespace NotchIsland
{
    /// <summary>
    /// "Pulau" hitam di tengah atas layar (versi Windows dari notch NotchIsland).
    /// Mode: Idle (jam) -> Ringkas (musik) -> HUD (volume/kecerahan/baterai) -> Terbuka (saat kursor di atasnya).
    /// </summary>
    public partial class IslandWindow : Window
    {
        private enum Mode { Idle, Compact, Hud, Expanded }

        // Ukuran tiap mode (DIP)
        private static readonly Size IdleSize = new(140, 30);
        private static readonly Size CompactSize = new(300, 34);
        private static readonly Size CompactNoTitleSize = new(190, 34);
        private static readonly Size HudSize = new(320, 36);
        private const double ExpandedWidth = 400;
        private const double ExpandedBaseHeight = 152;
        private const double ExpandedLyricExtra = 22;
        private const double BottomRadiusSmall = 15;
        private const double BottomRadiusLarge = 24;

        private readonly MediaService _media = new();
        private readonly BrightnessWatcher _brightness = new();
        private readonly AppSettings _s = AppSettings.Current;

        private Mode _mode = Mode.Idle;
        private bool _hover;
        private DateTime _hudUntil = DateTime.MinValue;
        private DateTime _leftAt = DateTime.MinValue;
        private bool _hiddenFullscreen;

        private List<LyricLine> _lyrics = new();
        private string _lyricsKey = "";
        private int _lyricIndex = -1;
        private string _floatingText = "";
        private bool _floatingShown;

        private float? _lastVol;
        private bool? _lastMute;
        private PowerState? _lastPower;

        private readonly List<Rectangle> _eqBars = new();
        private bool _eqRunning;

        private readonly DispatcherTimer _cursorTimer = new(DispatcherPriority.Input) { Interval = TimeSpan.FromMilliseconds(40) };
        private readonly DispatcherTimer _uiTimer = new() { Interval = TimeSpan.FromMilliseconds(200) };
        private readonly DispatcherTimer _audioTimer = new() { Interval = TimeSpan.FromMilliseconds(150) };
        private readonly DispatcherTimer _slowTimer = new() { Interval = TimeSpan.FromSeconds(1) };

        public IslandWindow()
        {
            InitializeComponent();

            SourceInitialized += (_, _) => MakeToolWindow();
            Loaded += async (_, _) =>
            {
                PositionOnScreen();
                UpdateClip();
                BuildEq(CompactEq, 3, 12);
                BuildEq(ExpEq, 4, 16);
                ApplyMode(BaseMode(), animate: false);
                await _media.StartAsync();
            };
            Island.SizeChanged += (_, _) => UpdateClip();
            Microsoft.Win32.SystemEvents.DisplaySettingsChanged += (_, _) => Dispatcher.BeginInvoke(PositionOnScreen);

            _media.Changed += OnMediaChanged;
            _media.TrackChanged += OnTrackChanged;

            _brightness.Changed += pct => Dispatcher.BeginInvoke(() =>
            {
                if (_s.BrightnessHud) ShowHud("", pct / 100.0, $"{pct}");
            });
            _brightness.Start();

            // kontrol
            PlayBtn.Click += (_, _) => _media.PlayPause();
            NextBtn.Click += (_, _) => _media.Next();
            BackBtn.Click += (_, _) => _media.Previous();
            ShuffleBtn.Click += (_, _) => _media.ToggleShuffle();
            SettingsBtn.Click += (_, _) => (Application.Current as App)?.ShowSettings();
            Track.MouseLeftButtonDown += (_, e) =>
            {
                if (_media.Duration <= 0 || !_media.CanSeek) return;
                var f = Math.Clamp(e.GetPosition(Track).X / Math.Max(1, Track.ActualWidth), 0, 1);
                _media.Seek(f * _media.Duration);
                UpdateProgress();
            };
            Island.MouseWheel += (_, e) =>
            {
                if (!_s.ScrollVolume) return;
                SystemVolume.Adjust(e.Delta / 120f * 0.02f);
                e.Handled = true;
            };

            _cursorTimer.Tick += (_, _) => CheckCursor();
            _uiTimer.Tick += (_, _) => UiTick();
            _audioTimer.Tick += (_, _) => PollAudio();
            _slowTimer.Tick += (_, _) => SlowTick();
            _cursorTimer.Start(); _uiTimer.Start(); _audioTimer.Start(); _slowTimer.Start();

            AppSettings.Changed += () => Dispatcher.BeginInvoke(() => { ApplyMode(CurrentTargetMode(), true, force: true); UpdateFloating(); });

            UiTick();
            SlowTick();
        }

        // ================= Jendela =================

        private void MakeToolWindow()
        {
            var h = new WindowInteropHelper(this).Handle;
            int ex = Native.GetWindowLong(h, Native.GWL_EXSTYLE);
            // tidak muncul di Alt+Tab & tidak mencuri fokus saat diklik
            Native.SetWindowLong(h, Native.GWL_EXSTYLE, ex | Native.WS_EX_TOOLWINDOW | Native.WS_EX_NOACTIVATE);
        }

        private void PositionOnScreen()
        {
            var wa = SystemParameters.PrimaryScreenWidth;
            Left = Math.Round((wa - Width) / 2);
            Top = 0;
        }

        /// <summary>Bentuk pulau: atas rata dengan tepi layar, sudut bawah membulat.</summary>
        private void UpdateClip()
        {
            double w = Island.ActualWidth > 0 ? Island.ActualWidth : Island.Width;
            double h = Island.ActualHeight > 0 ? Island.ActualHeight : Island.Height;
            if (double.IsNaN(w) || double.IsNaN(h) || w <= 0 || h <= 0) return;
            double r = Math.Min(h / 2, h > 40 ? BottomRadiusLarge : BottomRadiusSmall);
            var g = new StreamGeometry();
            using (var c = g.Open())
            {
                c.BeginFigure(new Point(0, 0), true, true);
                c.LineTo(new Point(w, 0), false, false);
                c.LineTo(new Point(w, h - r), false, false);
                c.ArcTo(new Point(w - r, h), new Size(r, r), 0, false, SweepDirection.Clockwise, false, false);
                c.LineTo(new Point(r, h), false, false);
                c.ArcTo(new Point(0, h - r), new Size(r, r), 0, false, SweepDirection.Clockwise, false, false);
            }
            g.Freeze();
            Island.Clip = g;
        }

        // ================= Mode & animasi =================

        private Mode BaseMode() => _media.HasTrack ? Mode.Compact : Mode.Idle;

        private Mode CurrentTargetMode()
        {
            if (_hover) return Mode.Expanded;
            if (DateTime.UtcNow < _hudUntil) return Mode.Hud;
            return BaseMode();
        }

        private Size SizeFor(Mode m) => m switch
        {
            Mode.Idle => IdleSize,
            Mode.Compact => _s.ShowTitleInPill ? CompactSize : CompactNoTitleSize,
            Mode.Hud => HudSize,
            _ => new Size(ExpandedWidth, ExpandedBaseHeight + (PanelLyricVisible ? ExpandedLyricExtra : 0))
        };

        private bool PanelLyricVisible => _s.LyricsInPanel && _media.HasTrack && _lyrics.Count > 0;

        private void ApplyMode(Mode m, bool animate = true, bool force = false)
        {
            if (m == _mode && !force)
            {
                // tinggi panel bisa berubah (lirik muncul) saat tetap terbuka
                if (m == Mode.Expanded) AnimateSize(SizeFor(m), Ease.Morph, 0.32);
                return;
            }
            var prev = _mode;
            _mode = m;
            var target = SizeFor(m);

            if (!animate)
            {
                Island.Width = target.Width; Island.Height = target.Height;
            }
            else if (m == Mode.Expanded)
                AnimateSize(target, Ease.Open, 0.46);
            else if (prev == Mode.Expanded)
                AnimateSize(target, Ease.Close, 0.34);
            else
                AnimateSize(target, Ease.Morph, 0.36);

            // isi: yang lama hilang cepat, yang baru muncul sedikit terlambat
            Fade(IdleView, m == Mode.Idle, animate);
            Fade(CompactView, m == Mode.Compact, animate);
            Fade(HudView, m == Mode.Hud, animate);
            Fade(ExpandedView, m == Mode.Expanded, animate, delayIn: m == Mode.Expanded ? 0.07 : 0.05);

            if (m == Mode.Expanded && animate)
            {
                var a = new DoubleAnimation(0.94, 1, TimeSpan.FromSeconds(0.38))
                { BeginTime = TimeSpan.FromSeconds(0.05), EasingFunction = Ease.Open };
                ExpandedScale.BeginAnimation(ScaleTransform.ScaleXProperty, a);
                ExpandedScale.BeginAnimation(ScaleTransform.ScaleYProperty, a);
            }

            IslandShadow.Opacity = m == Mode.Expanded ? 0.5 : 0.3;
            UpdateFloating();
        }

        private void AnimateSize(Size to, IEasingFunction ease, double seconds)
        {
            var d = TimeSpan.FromSeconds(seconds);
            Island.BeginAnimation(WidthProperty, new DoubleAnimation(to.Width, d) { EasingFunction = ease }, HandoffBehavior.SnapshotAndReplace);
            Island.BeginAnimation(HeightProperty, new DoubleAnimation(to.Height, d) { EasingFunction = ease }, HandoffBehavior.SnapshotAndReplace);
            // lirik mengambang mengikuti tinggi pulau
            FloatingLyric.BeginAnimation(MarginProperty,
                new ThicknessAnimation(new Thickness(0, to.Height + 6, 0, 0), d) { EasingFunction = ease });
        }

        private static void Fade(FrameworkElement el, bool show, bool animate, double delayIn = 0.06)
        {
            el.IsHitTestVisible = show;
            if (!animate)
            {
                el.BeginAnimation(OpacityProperty, null);
                el.Opacity = show ? 1 : 0;
                return;
            }
            var a = show
                ? new DoubleAnimation(1, TimeSpan.FromSeconds(0.24)) { BeginTime = TimeSpan.FromSeconds(delayIn), EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } }
                : new DoubleAnimation(0, TimeSpan.FromSeconds(0.11)) { EasingFunction = new QuadraticEase { EasingMode = EasingMode.EaseIn } };
            el.BeginAnimation(OpacityProperty, a, HandoffBehavior.SnapshotAndReplace);
        }

        private static class Ease
        {
            /// membuka: sedikit memantul (gaya Dynamic Island)
            public static readonly IEasingFunction Open = new BackEase { Amplitude = 0.22, EasingMode = EasingMode.EaseOut };
            /// menutup: cepat tanpa pantulan
            public static readonly IEasingFunction Close = new QuinticEase { EasingMode = EasingMode.EaseOut };
            /// perubahan ukuran kecil
            public static readonly IEasingFunction Morph = new BackEase { Amplitude = 0.12, EasingMode = EasingMode.EaseOut };
        }

        // ================= Kursor (membuka / menutup panel) =================

        private void CheckCursor()
        {
            if (_hiddenFullscreen || !IsVisible) return;
            if (!Native.GetCursorPos(out var p)) return;
            var src = PresentationSource.FromVisual(this);
            if (src?.CompositionTarget == null) return;
            var pt = src.CompositionTarget.TransformFromDevice.Transform(new Point(p.X, p.Y));

            double w = Island.ActualWidth, h = Island.ActualHeight;
            double x = Left + (ActualWidth - w) / 2;
            Rect rect = _hover
                ? new Rect(x - 14, Top, w + 28, h + 14)                 // toleransi saat terbuka
                : new Rect(x - 10, Top, w + 20, Math.Max(h, 30) + 4);    // area pemicu saat tertutup

            bool inside = rect.Contains(pt);
            if (inside)
            {
                _leftAt = DateTime.MinValue;
                if (!_hover) { _hover = true; ApplyMode(Mode.Expanded); }
            }
            else if (_hover)
            {
                if (_leftAt == DateTime.MinValue) _leftAt = DateTime.UtcNow;
                else if ((DateTime.UtcNow - _leftAt).TotalMilliseconds > 220)
                {
                    _hover = false; _leftAt = DateTime.MinValue;
                    ApplyMode(CurrentTargetMode());
                }
            }
        }

        // ================= Musik =================

        private void OnMediaChanged()
        {
            var title = _media.HasTrack ? _media.Title : "Tidak ada musik";
            var artist = _media.HasTrack ? (_media.Artist.Length > 0 ? _media.Artist : _media.Source) : "Putar musik di Spotify, YouTube, dll.";
            CompactTitle.Text = _media.Title;
            ExpTitle.Text = title;
            ExpArtist.Text = artist;
            PlayBtn.Content = _media.Playing ? "" : "";
            ShuffleBtn.Foreground = _media.ShuffleOn ? (Brush)FindResource("Accent") : (Brush)FindResource("Muted");
            ProgressRow.Visibility = _media.HasTrack ? Visibility.Visible : Visibility.Collapsed;

            Brush art = _media.Artwork != null
                ? new ImageBrush(_media.Artwork) { Stretch = Stretch.UniformToFill }
                : new SolidColorBrush(Color.FromRgb(0x2C, 0x2C, 0x2E));
            CompactArt.Background = art;
            ExpArt.Background = art;
            ExpArtGlyph.Visibility = _media.Artwork == null ? Visibility.Visible : Visibility.Collapsed;

            SetEq(_media.Playing);
            UpdateProgress();
            if (!_hover && DateTime.UtcNow >= _hudUntil) ApplyMode(BaseMode());
            UpdateFloating();
        }

        private async void OnTrackChanged()
        {
            var key = _media.TrackKey;
            _lyrics = new List<LyricLine>();
            _lyricIndex = -1;
            _lyricsKey = key;
            PanelLyric.Text = "";
            UpdateLyricVisibility();

            if (_s.TrackChangeAlerts && !_hover && _media.Playing && _mode == Mode.Compact)
                ShowHud("", null, _media.Title, seconds: 2.2);

            var lines = await LyricsService.FetchAsync(_media.Title, _media.Artist, _media.Duration);
            if (_lyricsKey != key) return;     // lagu sudah berganti lagi
            _lyrics = lines;
            UpdateLyricVisibility();
            UiTick();
        }

        private void UpdateLyricVisibility()
        {
            PanelLyric.Visibility = PanelLyricVisible ? Visibility.Visible : Visibility.Collapsed;
            if (_mode == Mode.Expanded) ApplyMode(Mode.Expanded);
        }

        private void UpdateProgress()
        {
            double dur = _media.Duration, pos = _media.CurrentPosition;
            PosText.Text = Fmt(pos);
            RemainText.Text = dur > 0 ? "-" + Fmt(Math.Max(0, dur - pos)) : "";
            TrackFill.Width = dur > 0 ? Math.Clamp(pos / dur, 0, 1) * Math.Max(0, Track.ActualWidth) : 0;
            Track.Cursor = _media.CanSeek ? Cursors.Hand : Cursors.Arrow;
        }

        private static string Fmt(double t)
        {
            if (double.IsNaN(t) || t < 0) t = 0;
            int s = (int)t;
            return $"{s / 60}:{s % 60:00}";
        }

        // ================= Lirik =================

        private void TickLyrics()
        {
            if (_lyrics.Count == 0 || !_media.HasTrack) { SetFloating(""); return; }
            double t = _media.CurrentPosition + 0.25;     // kompensasi latensi
            int idx = -1;
            for (int i = 0; i < _lyrics.Count; i++)
            {
                if (_lyrics[i].Time <= t) idx = i; else break;
            }
            if (idx == _lyricIndex) return;
            _lyricIndex = idx;
            var text = idx >= 0 ? _lyrics[idx].Text : "";
            PanelLyric.Text = text.Length > 0 ? text : "♪";
            SetFloating(text);
        }

        private void SetFloating(string text)
        {
            if (text == _floatingText) return;
            _floatingText = text;
            // ganti baris dengan fade: hilang cepat, teks baru muncul
            var outAnim = new DoubleAnimation(0, TimeSpan.FromSeconds(0.12));
            outAnim.Completed += (_, _) =>
            {
                FloatingLyric.Text = _floatingText;
                UpdateFloating(force: true);
            };
            if (_floatingShown) FloatingLyric.BeginAnimation(OpacityProperty, outAnim);
            else { FloatingLyric.Text = text; UpdateFloating(force: true); }
        }

        private void UpdateFloating(bool force = false)
        {
            bool show = _s.FloatingLyrics && _mode == Mode.Compact && _media.Playing
                        && !_hiddenFullscreen && !string.IsNullOrWhiteSpace(_floatingText);
            if (show == _floatingShown && !force) return;
            _floatingShown = show;
            FloatingLyric.BeginAnimation(OpacityProperty,
                new DoubleAnimation(show ? 1 : 0, TimeSpan.FromSeconds(show ? 0.22 : 0.15)),
                HandoffBehavior.SnapshotAndReplace);
        }

        // ================= HUD =================

        private void ShowHud(string glyph, double? fraction, string value, double seconds = 1.6)
        {
            HudIcon.Text = glyph;
            if (fraction is double f)
            {
                HudBarHost.Visibility = Visibility.Visible;
                HudText.Visibility = Visibility.Collapsed;
                HudValue.Text = value;
                double barW = HudView.Width - 16 - 20 - 28 - 16 - 28;   // perkiraan lebar bar
                HudBarFill.BeginAnimation(WidthProperty,
                    new DoubleAnimation(Math.Clamp(f, 0, 1) * Math.Max(40, barW), TimeSpan.FromSeconds(0.14)),
                    HandoffBehavior.SnapshotAndReplace);
            }
            else
            {
                HudBarHost.Visibility = Visibility.Collapsed;
                HudText.Visibility = Visibility.Visible;
                HudText.Text = value;
                HudValue.Text = "";
            }
            _hudUntil = DateTime.UtcNow.AddSeconds(seconds);
            if (!_hover) ApplyMode(Mode.Hud);
        }

        private void ShowHudText(string glyph, string text, string value, Brush? tint = null, double seconds = 2.2)
        {
            ShowHud(glyph, null, text, seconds);
            HudValue.Text = value;
            HudIcon.Foreground = tint ?? Brushes.White;
        }

        // ================= Timer =================

        private void UiTick()
        {
            var now = DateTime.Now.ToString("HH:mm");
            if (IdleClock.Text != now) { IdleClock.Text = now; ExpClock.Text = now; }

            if (_mode == Mode.Hud && DateTime.UtcNow >= _hudUntil && !_hover)
            {
                HudIcon.Foreground = Brushes.White;
                ApplyMode(BaseMode());
            }
            if (_mode == Mode.Expanded) UpdateProgress();
            TickLyrics();
        }

        private void PollAudio()
        {
            if (!_s.VolumeHud) { _lastVol = null; return; }
            var v = SystemVolume.Level;
            if (v == null) return;
            bool m = SystemVolume.Muted;
            if (_lastVol is float lv && _lastMute is bool lm && (Math.Abs(v.Value - lv) > 0.004f || m != lm))
            {
                float level = m ? 0 : v.Value;
                string glyph = level <= 0 ? "" : level < 0.34 ? "" : level < 0.67 ? "" : "";
                ShowHud(glyph, level, $"{(int)Math.Round(level * 100)}");
            }
            _lastVol = v; _lastMute = m;
        }

        private void SlowTick()
        {
            // Baterai
            var p = Power.Read();
            BatteryBadge.Visibility = p.HasBattery ? Visibility.Visible : Visibility.Collapsed;
            if (p.HasBattery)
            {
                BatteryText.Text = p.Percent.ToString();
                BatteryBolt.Visibility = p.Charging ? Visibility.Visible : Visibility.Collapsed;
                BatteryFill.Width = 26 * p.Percent / 100.0;
                BatteryFill.Background = p.Charging ? new SolidColorBrush(Color.FromRgb(0x30, 0xD1, 0x58))
                    : p.Percent <= 20 ? new SolidColorBrush(Color.FromRgb(0xFF, 0x45, 0x3A)) : Brushes.White;

                if (_s.BatteryAlerts && _lastPower is PowerState lp)
                {
                    if (p.PluggedIn != lp.PluggedIn)
                        ShowHudText(p.PluggedIn ? "" : "", p.PluggedIn ? "Mengisi daya" : "Charger dicabut",
                                    $"{p.Percent}%", p.PluggedIn ? new SolidColorBrush(Color.FromRgb(0x30, 0xD1, 0x58)) : null);
                    else if (!p.PluggedIn && p.Percent <= 20 && lp.Percent > 20)
                        ShowHudText("", "Baterai lemah", $"{p.Percent}%", new SolidColorBrush(Color.FromRgb(0xFF, 0x45, 0x3A)), 3);
                }
                _lastPower = p;
            }

            // Sembunyikan saat aplikasi layar penuh (game, video)
            bool hide = _s.HideInFullscreen && Native.ForegroundIsFullscreen(WinForms.Screen.PrimaryScreen!);
            if (hide != _hiddenFullscreen)
            {
                _hiddenFullscreen = hide;
                Root.BeginAnimation(OpacityProperty, new DoubleAnimation(hide ? 0 : 1, TimeSpan.FromSeconds(0.2)));
                Root.IsHitTestVisible = !hide;
                if (hide && _hover) { _hover = false; ApplyMode(CurrentTargetMode()); }
                UpdateFloating();
            }

            // tetap di paling atas (beberapa aplikasi menimpa jendela topmost)
            if (!hide) { Topmost = false; Topmost = true; }
        }

        // ================= Equalizer =================

        private void BuildEq(Panel host, int count, double height)
        {
            var accent = (Brush)FindResource("Accent");
            for (int i = 0; i < count; i++)
            {
                var r = new Rectangle
                {
                    Width = 2.6, Height = height, RadiusX = 1.3, RadiusY = 1.3, Fill = accent,
                    Margin = new Thickness(1.2, 0, 1.2, 0), VerticalAlignment = VerticalAlignment.Center,
                    RenderTransformOrigin = new Point(0.5, 0.5),
                    RenderTransform = new ScaleTransform(1, 0.3)
                };
                host.Children.Add(r);
                _eqBars.Add(r);
            }
        }

        private void SetEq(bool on)
        {
            if (on == _eqRunning) return;
            _eqRunning = on;
            int i = 0;
            foreach (var r in _eqBars)
            {
                var st = (ScaleTransform)r.RenderTransform;
                if (on)
                {
                    var a = new DoubleAnimation(0.25, 1, TimeSpan.FromSeconds(0.32 + (i % 4) * 0.07))
                    {
                        AutoReverse = true, RepeatBehavior = RepeatBehavior.Forever,
                        EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut },
                        BeginTime = TimeSpan.FromSeconds((i % 4) * 0.09)
                    };
                    st.BeginAnimation(ScaleTransform.ScaleYProperty, a);
                }
                else
                {
                    st.BeginAnimation(ScaleTransform.ScaleYProperty, new DoubleAnimation(0.3, TimeSpan.FromSeconds(0.2)));
                }
                r.Opacity = on ? 1 : 0.5;
                i++;
            }
        }

        protected override void OnClosed(EventArgs e)
        {
            _brightness.Dispose();
            base.OnClosed(e);
        }
    }
}
