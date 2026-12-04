using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media.Imaging;
using Windows.Media.Control;

namespace NotchIsland
{
    /// <summary>
    /// Membaca & mengontrol musik yang sedang diputar lewat API media Windows (GSMTC):
    /// Spotify, Chrome/Edge/Firefox (YouTube, YouTube Music, dll.), Media Player, dsb.
    /// Semua event dikirim ke thread UI.
    /// </summary>
    public sealed class MediaService
    {
        private GlobalSystemMediaTransportControlsSessionManager? _manager;
        private GlobalSystemMediaTransportControlsSession? _session;
        private string _lastKey = "";
        private bool _refreshing;
        private bool _refreshAgain;

        public string Title { get; private set; } = "";
        public string Artist { get; private set; } = "";
        public string Source { get; private set; } = "";
        public bool Playing { get; private set; }
        public bool HasTrack { get; private set; }
        public bool ShuffleOn { get; private set; }
        public bool CanSeek { get; private set; }
        public double Duration { get; private set; }
        public BitmapImage? Artwork { get; private set; }

        private double _position;
        private DateTime _positionStamp = DateTime.UtcNow;

        /// <summary>Status berubah (judul, play/pause, posisi, artwork).</summary>
        public event Action? Changed;
        /// <summary>Lagu berganti (dipanggil setelah Changed).</summary>
        public event Action? TrackChanged;

        public string TrackKey => _lastKey;

        /// <summary>Posisi saat ini (detik), diperkirakan dari waktu pembaruan terakhir.</summary>
        public double CurrentPosition
        {
            get
            {
                if (!Playing) return _position;
                var p = _position + (DateTime.UtcNow - _positionStamp).TotalSeconds;
                return Duration > 0 ? Math.Min(p, Duration) : p;
            }
        }

        public async Task StartAsync()
        {
            try { _manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync(); }
            catch { return; }

            _manager.CurrentSessionChanged += (_, _) => Ui(() => Attach());
            _manager.SessionsChanged += (_, _) => Ui(() => Attach());
            Attach();

            // Beberapa aplikasi jarang mengirim pembaruan posisi: segarkan berkala
            var t = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
            t.Tick += (_, _) => RequestRefresh();
            t.Start();
        }

        private void Attach()
        {
            if (_manager == null) return;
            GlobalSystemMediaTransportControlsSession? pick = null;
            try
            {
                var sessions = _manager.GetSessions();
                // utamakan yang sedang memutar, lalu sesi "saat ini" versi Windows
                pick = sessions.FirstOrDefault(s =>
                           s.GetPlaybackInfo()?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing)
                       ?? _manager.GetCurrentSession()
                       ?? sessions.FirstOrDefault();
            }
            catch { }

            if (!ReferenceEquals(pick, _session))
            {
                if (_session != null)
                {
                    _session.MediaPropertiesChanged -= OnSessionChanged;
                    _session.PlaybackInfoChanged -= OnSessionChanged;
                    _session.TimelinePropertiesChanged -= OnSessionChanged;
                }
                _session = pick;
                if (_session != null)
                {
                    _session.MediaPropertiesChanged += OnSessionChanged;
                    _session.PlaybackInfoChanged += OnSessionChanged;
                    _session.TimelinePropertiesChanged += OnSessionChanged;
                }
            }
            RequestRefresh();
        }

        private void OnSessionChanged(GlobalSystemMediaTransportControlsSession sender, object args) =>
            Ui(RequestRefresh);

        private void RequestRefresh()
        {
            if (_refreshing) { _refreshAgain = true; return; }
            _ = RefreshAsync();
        }

        private async Task RefreshAsync()
        {
            _refreshing = true;
            try
            {
                // sesi yang sedang memutar bisa berpindah (mis. jeda Spotify, putar YouTube)
                if (_manager != null && (_session == null || !IsPlaying(_session)))
                {
                    try
                    {
                        var playing = _manager.GetSessions().FirstOrDefault(IsPlaying);
                        if (playing != null && !ReferenceEquals(playing, _session)) { Attach(); return; }
                    }
                    catch { }
                }

                var s = _session;
                if (s == null) { Clear(); return; }

                GlobalSystemMediaTransportControlsSessionMediaProperties? props = null;
                try { props = await s.TryGetMediaPropertiesAsync(); } catch { }
                var pb = SafeGet(() => s.GetPlaybackInfo());
                var tl = SafeGet(() => s.GetTimelineProperties());

                var title = props?.Title ?? "";
                var artist = props?.Artist ?? "";
                if (string.IsNullOrWhiteSpace(artist)) artist = props?.AlbumArtist ?? "";
                if (string.IsNullOrWhiteSpace(title)) { Clear(); return; }

                Title = title;
                Artist = artist;
                Source = FriendlySource(s.SourceAppUserModelId);
                Playing = pb?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
                ShuffleOn = pb?.IsShuffleActive ?? false;
                CanSeek = pb?.Controls?.IsPlaybackPositionEnabled ?? false;
                HasTrack = true;

                if (tl != null)
                {
                    var dur = (tl.EndTime - tl.StartTime).TotalSeconds;
                    Duration = dur > 0 ? dur : 0;
                    _position = Math.Max(0, (tl.Position - tl.StartTime).TotalSeconds);
                    var stamp = tl.LastUpdatedTime.UtcDateTime;
                    _positionStamp = stamp.Year > 2000 && stamp <= DateTime.UtcNow ? stamp : DateTime.UtcNow;
                }

                var key = title + "|" + artist;
                bool newTrack = key != _lastKey;
                if (newTrack)
                {
                    _lastKey = key;
                    Artwork = null;
                    Changed?.Invoke();
                    TrackChanged?.Invoke();
                    Artwork = await LoadArtworkAsync(props);
                }
                else if (Artwork == null && props?.Thumbnail != null)
                {
                    Artwork = await LoadArtworkAsync(props);
                }
                Changed?.Invoke();
            }
            finally
            {
                _refreshing = false;
                if (_refreshAgain) { _refreshAgain = false; RequestRefresh(); }
            }
        }

        private static bool IsPlaying(GlobalSystemMediaTransportControlsSession s)
        {
            try { return s.GetPlaybackInfo()?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing; }
            catch { return false; }
        }

        private void Clear()
        {
            bool had = HasTrack;
            HasTrack = false; Playing = false; Title = ""; Artist = ""; Source = "";
            Duration = 0; _position = 0; Artwork = null; _lastKey = "";
            if (had) Changed?.Invoke();
        }

        private static async Task<BitmapImage?> LoadArtworkAsync(GlobalSystemMediaTransportControlsSessionMediaProperties? props)
        {
            if (props?.Thumbnail == null) return null;
            try
            {
                using var ras = await props.Thumbnail.OpenReadAsync();
                using var src = ras.AsStreamForRead();
                var ms = new MemoryStream();
                await src.CopyToAsync(ms);
                ms.Position = 0;
                var img = new BitmapImage();
                img.BeginInit();
                img.CacheOption = BitmapCacheOption.OnLoad;
                img.DecodePixelWidth = 160;
                img.StreamSource = ms;
                img.EndInit();
                img.Freeze();
                return img;
            }
            catch { return null; }
        }

        // ---- Kontrol ----
        public async void PlayPause() { try { if (_session != null) await _session.TryTogglePlayPauseAsync(); } catch { } }
        public async void Next() { try { if (_session != null) await _session.TrySkipNextAsync(); } catch { } }
        public async void Previous() { try { if (_session != null) await _session.TrySkipPreviousAsync(); } catch { } }

        public async void Seek(double seconds)
        {
            if (_session == null) return;
            _position = Math.Max(0, seconds); _positionStamp = DateTime.UtcNow;
            Changed?.Invoke();
            try { await _session.TryChangePlaybackPositionAsync((long)(seconds * 10_000_000)); } catch { }
        }

        public async void SkipBy(double delta)
        {
            if (CanSeek) Seek(Math.Max(0, Math.Min(Duration > 0 ? Duration - 1 : double.MaxValue, CurrentPosition + delta)));
            else if (delta < 0) Previous(); else Next();
            await Task.CompletedTask;
        }

        public async void ToggleShuffle()
        {
            try { if (_session != null) await _session.TryChangeShuffleActiveAsync(!ShuffleOn); } catch { }
        }

        // ---- Bantuan ----
        private static T? SafeGet<T>(Func<T> f) where T : class
        {
            try { return f(); } catch { return null; }
        }

        private static void Ui(Action a)
        {
            var d = Application.Current?.Dispatcher;
            if (d == null) return;
            if (d.CheckAccess()) a(); else d.BeginInvoke(a);
        }

        private static string FriendlySource(string id)
        {
            var s = (id ?? "").ToLowerInvariant();
            if (s.Contains("spotify")) return "Spotify";
            if (s.Contains("chrome")) return "Chrome";
            if (s.Contains("msedge") || s.Contains("edge")) return "Edge";
            if (s.Contains("firefox")) return "Firefox";
            if (s.Contains("opera")) return "Opera";
            if (s.Contains("brave")) return "Brave";
            if (s.Contains("zunemusic") || s.Contains("media")) return "Media Player";
            if (s.Contains("applemusic") || s.Contains("itunes")) return "Apple Music";
            if (s.Contains("vlc")) return "VLC";
            return string.IsNullOrEmpty(id) ? "" : Path.GetFileNameWithoutExtension(id);
        }
    }
}
