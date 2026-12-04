# NotchIsland untuk Windows

Versi Windows dari NotchIsland: "pulau" hitam di tengah atas layar, mirip notch/Dynamic Island.

## Cara pakai
1. Jalankan `NotchIsland.exe` (Windows 10 versi 2004+ atau Windows 11, 64-bit).
2. Windows akan meminta izin **Administrator** (UAC). Pilih **Ya**.
3. Kalau muncul "Windows protected your PC" (SmartScreen), klik **More info → Run anyway**,
   karena aplikasi ini tidak ditandatangani sertifikat resmi.
4. Arahkan kursor ke pulau di tengah atas layar untuk membuka panel.
5. Ikon NotchIsland ada di tray (pojok kanan bawah). Klik kanan untuk **Pengaturan…** atau **Keluar**.

Tidak perlu memasang .NET: semuanya sudah ada di dalam satu file .exe.

## Fitur
- Musik dari Spotify, Apple Music, YouTube/browser, dll. (kontrol media Windows): artwork, judul,
  progres yang bisa diklik untuk loncat, putar/jeda, maju, mundur, acak.
- Lirik tersinkron dari LRCLIB: satu baris di panel, dan lirik transparan mengambang di bawah pulau.
- HUD volume dan kecerahan di dalam pulau. Gulir mouse di atas pulau juga mengatur volume.
- Baterai bergaya iPhone (angka di dalam baterai), plus notifikasi charger dan baterai lemah.
- Disembunyikan otomatis saat game atau video layar penuh.
- **Buka saat login** memakai Task Scheduler dengan hak tertinggi, jadi tidak ada dialog UAC setiap login.

## Batasan Windows
- Laptop Windows tidak punya notch fisik, jadi pulau digambar di atas layar.
- Popup volume bawaan Windows tetap muncul; Windows tidak mengizinkan aplikasi lain menggantinya.
- Kecerahan hanya terbaca dari layar bawaan laptop (lewat WMI).

## Data
Pengaturan disimpan di `%AppData%\NotchIsland\settings.json`. Log galat disimpan di `error.log` di folder yang sama.

## Build ulang dari sumber
```
cd NotchIslandWin
dotnet publish -c Release
```
Hasilnya ada di `bin/Release/net8.0-windows10.0.19041.0/win-x64/publish/NotchIsland.exe`.
