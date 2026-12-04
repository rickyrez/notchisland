using System;
using System.IO;
using System.Text.Json;

namespace NotchIsland
{
    /// <summary>Pengaturan aplikasi, disimpan di %AppData%\NotchIsland\settings.json.</summary>
    public sealed class AppSettings
    {
        // Umum
        public bool StartAtLogin { get; set; } = false;
        public bool HideInFullscreen { get; set; } = true;

        // Notifikasi (HUD di pulau)
        public bool VolumeHud { get; set; } = true;
        public bool BrightnessHud { get; set; } = true;
        public bool BatteryAlerts { get; set; } = true;
        public bool TrackChangeAlerts { get; set; } = true;

        // Sedang diputar
        public bool LyricsInPanel { get; set; } = true;
        public bool FloatingLyrics { get; set; } = true;
        public bool ScrollVolume { get; set; } = true;
        public bool ShowTitleInPill { get; set; } = true;

        public static string Folder =>
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "NotchIsland");
        private static string FilePath => Path.Combine(Folder, "settings.json");

        public static AppSettings Current { get; } = Load();
        public static event Action? Changed;

        private static AppSettings Load()
        {
            try
            {
                if (File.Exists(FilePath))
                    return JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(FilePath)) ?? new AppSettings();
            }
            catch { /* file rusak -> pakai bawaan */ }
            return new AppSettings();
        }

        public void Save()
        {
            try
            {
                Directory.CreateDirectory(Folder);
                File.WriteAllText(FilePath, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));
            }
            catch { }
            Changed?.Invoke();
        }
    }
}
