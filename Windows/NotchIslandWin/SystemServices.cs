using System;
using System.Diagnostics;
using System.Management;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;

namespace NotchIsland
{
    // ===================== Volume (Core Audio, COM) =====================

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    internal class MMDeviceEnumeratorComObject { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams,
                                   [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioEndpointVolume
    {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int UnregisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int GetChannelCount(out uint count);
        [PreserveSig] int SetMasterVolumeLevel(float levelDb, ref Guid ctx);
        [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid ctx);
        [PreserveSig] int GetMasterVolumeLevel(out float levelDb);
        [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
        [PreserveSig] int SetChannelVolumeLevel(uint ch, float levelDb, ref Guid ctx);
        [PreserveSig] int SetChannelVolumeLevelScalar(uint ch, float level, ref Guid ctx);
        [PreserveSig] int GetChannelVolumeLevel(uint ch, out float levelDb);
        [PreserveSig] int GetChannelVolumeLevelScalar(uint ch, out float level);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid ctx);
        [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
    }

    /// <summary>Volume & mute perangkat output default.</summary>
    public static class SystemVolume
    {
        private static IAudioEndpointVolume? _ep;
        private static DateTime _acquired = DateTime.MinValue;
        private static Guid _ctx = Guid.Empty;

        private static IAudioEndpointVolume? Endpoint()
        {
            // ambil ulang berkala supaya mengikuti pergantian perangkat (headset, speaker)
            if (_ep != null && (DateTime.UtcNow - _acquired).TotalSeconds < 3) return _ep;
            try
            {
                var en = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
                if (en.GetDefaultAudioEndpoint(0 /*eRender*/, 1 /*eMultimedia*/, out var dev) != 0) return _ep = null;
                var iid = typeof(IAudioEndpointVolume).GUID;
                if (dev.Activate(ref iid, 23 /*CLSCTX_ALL*/, IntPtr.Zero, out var o) != 0) return _ep = null;
                _ep = (IAudioEndpointVolume)o;
                _acquired = DateTime.UtcNow;
            }
            catch { _ep = null; }
            return _ep;
        }

        public static float? Level
        {
            get
            {
                var ep = Endpoint();
                if (ep == null) return null;
                try { return ep.GetMasterVolumeLevelScalar(out var v) == 0 ? v : null; } catch { _ep = null; return null; }
            }
        }

        public static bool Muted
        {
            get
            {
                var ep = Endpoint();
                try { return ep != null && ep.GetMute(out var m) == 0 && m; } catch { return false; }
            }
        }

        public static void SetLevel(float v)
        {
            var ep = Endpoint();
            if (ep == null) return;
            try
            {
                if (Muted) ep.SetMute(false, ref _ctx);
                ep.SetMasterVolumeLevelScalar(Math.Clamp(v, 0f, 1f), ref _ctx);
            }
            catch { _ep = null; }
        }

        public static void Adjust(float delta)
        {
            if (Level is float v) SetLevel(v + delta);
        }
    }

    // ===================== Kecerahan (WMI, layar laptop) =====================

    /// <summary>Membaca kecerahan layar bawaan laptop lewat WMI (di latar belakang).</summary>
    public sealed class BrightnessWatcher : IDisposable
    {
        private readonly CancellationTokenSource _cts = new();
        public event Action<int>? Changed;          // persen 0-100, dikirim di thread latar
        public bool Supported { get; private set; } = true;

        public void Start()
        {
            Task.Run(async () =>
            {
                int? last = null;
                while (!_cts.IsCancellationRequested && Supported)
                {
                    var b = Read();
                    if (b == null) { Supported = false; break; }
                    if (last != null && b != last) Changed?.Invoke(b.Value);
                    last = b;
                    try { await Task.Delay(400, _cts.Token); } catch { break; }
                }
            });
        }

        private static int? Read()
        {
            try
            {
                using var s = new ManagementObjectSearcher(@"root\WMI", "SELECT CurrentBrightness FROM WmiMonitorBrightness");
                foreach (ManagementObject o in s.Get())
                    using (o) return Convert.ToInt32(o["CurrentBrightness"]);
            }
            catch { }
            return null;
        }

        public void Dispose() => _cts.Cancel();
    }

    // ===================== Baterai =====================

    public readonly record struct PowerState(bool HasBattery, int Percent, bool Charging, bool PluggedIn);

    public static class Power
    {
        public static PowerState Read()
        {
            var ps = System.Windows.Forms.SystemInformation.PowerStatus;
            bool hasBattery = ps.BatteryChargeStatus != System.Windows.Forms.BatteryChargeStatus.NoSystemBattery
                              && ps.BatteryChargeStatus != System.Windows.Forms.BatteryChargeStatus.Unknown;
            int pct = (int)Math.Round(Math.Clamp(ps.BatteryLifePercent, 0f, 1f) * 100);
            bool plugged = ps.PowerLineStatus == System.Windows.Forms.PowerLineStatus.Online;
            bool charging = plugged && (ps.BatteryChargeStatus & System.Windows.Forms.BatteryChargeStatus.Charging) != 0;
            return new PowerState(hasBattery, pct, charging || (plugged && pct < 100), plugged);
        }
    }

    // ===================== Mulai saat login (Task Scheduler, hak tertinggi) =====================

    /// <summary>
    /// Aplikasi yang meminta hak Administrator tidak bisa dijalankan dari kunci Run biasa,
    /// jadi dipakai Task Scheduler dengan "Run with highest privileges" (tanpa dialog UAC saat login).
    /// </summary>
    public static class StartupTask
    {
        private const string TaskName = "NotchIsland";

        public static void Apply(bool enabled)
        {
            var exe = Environment.ProcessPath ?? "";
            if (string.IsNullOrEmpty(exe)) return;
            var args = enabled
                ? $"/Create /TN \"{TaskName}\" /TR \"\\\"{exe}\\\"\" /SC ONLOGON /RL HIGHEST /F"
                : $"/Delete /TN \"{TaskName}\" /F";
            try
            {
                var p = Process.Start(new ProcessStartInfo("schtasks.exe", args)
                {
                    CreateNoWindow = true,
                    UseShellExecute = false,
                    WindowStyle = ProcessWindowStyle.Hidden
                });
                p?.WaitForExit(5000);
            }
            catch { }
        }
    }

    // ===================== Win32 =====================

    internal static class Native
    {
        [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
        [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }

        [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
        [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        public static extern int GetClassName(IntPtr h, System.Text.StringBuilder sb, int max);
        [DllImport("user32.dll")] public static extern IntPtr GetShellWindow();
        [DllImport("user32.dll")] public static extern IntPtr GetDesktopWindow();
        [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int index);
        [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int index, int value);
        [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);

        public const int GWL_EXSTYLE = -20;
        public const int WS_EX_TOOLWINDOW = 0x00000080;
        public const int WS_EX_NOACTIVATE = 0x08000000;
        public const int WS_EX_TRANSPARENT = 0x00000020;

        /// <summary>Jendela di depan menutupi seluruh layar (game / video layar penuh)?</summary>
        public static bool ForegroundIsFullscreen(System.Windows.Forms.Screen screen)
        {
            var h = GetForegroundWindow();
            if (h == IntPtr.Zero || h == GetShellWindow() || h == GetDesktopWindow()) return false;
            var sb = new System.Text.StringBuilder(64);
            GetClassName(h, sb, 64);
            var cls = sb.ToString();
            if (cls is "Progman" or "WorkerW" or "Shell_TrayWnd") return false;
            if (!GetWindowRect(h, out var r)) return false;
            var b = screen.Bounds;
            return r.Left <= b.Left && r.Top <= b.Top && r.Right >= b.Right && r.Bottom >= b.Bottom;
        }
    }
}
