# NotchIsland
Aplikasi pribadi bergaya "Dynamic Island" untuk notch MacBook (kode orisinal).

## Fitur
- Panel menyatu dengan notch, mengembang saat kursor diarahkan ke sana
- Pemutar musik Spotify / Apple Music (judul, artis, prev/play/next) + equalizer saat collapse
- Jam & tanggal, persentase baterai + status charging
- Acara kalender berikutnya (24 jam)
- Artwork album (Spotify via URL, Apple Music via data artwork)
- Words of Today (tabel arti Indonesia di dalam aplikasi, definisi online dengan cadangan Wiktionary, tombol Coba lagi): satu kata Inggris baru setiap hari (definisi, lafal, contoh, terjemahan Indonesia, tombol pengucapan)
- HUD volume & brightness di notch (volume via CoreAudio, brightness via API privat DisplayServices)
- Live activity: charger dicolok/dicabut, baterai rendah (<=20%), ganti lagu, acara kalender <5 menit
- Animasi AirPods terhubung (ikon memantul, cincin baterai L/R/Case) + notifikasi saat terputus; tes lewat menu bar > Pratinjau animasi AirPods
- Deteksi musik di browser (Safari, Chrome, Dia): YouTube, YouTube Music, Spotify Web, SoundCloud, Apple Music Web, dll. Judul/artis/artwork dari Media Session, kontrol play/pause/next/prev, ketuk untuk fokus ke tab
- Sudut notch lebih akurat: lengkung "telinga" di atas menyatu dengan menu bar, sudut bawah membulat, animasi radius halus
- Lirik tersinkron (LRCLIB): baris aktif muncul di bawah notch saat collapsed, dan 2 baris (sekarang + berikutnya) di panel; toggle di menu bar
- Sinkronisasi lirik: posisi lagu dihaluskan + dikompensasi latensi, pencocokan versi lagu lebih ketat, offset lirik per lagu lewat menu bar (tersimpan)
- Panduan izin saat pertama dibuka (4 kartu liquid glass: musik, Bluetooth/AirPods, browser, kalender); dialog izin macOS baru muncul setelah panduan; bisa dibuka lagi dari Pengaturan
- Notch persis ukuran asli (standby), kursor di area kamera membuka panel otomatis (pemantau mouse global), Aktivitas idle ala Alcove (Musik/Kalender/Duo/Terakhir), panel Home dengan progres + seek + acak + output audio, menu bar ala Alcove (kontrol musik, Layar, Pengaturan), Pengaturan bersidebar (notifikasi per jenis, sembunyikan saat game/layar penuh/rekaman, paksa notch simulasi, pilih layar, garis tepi kontras)
- Fitur kustom (semua bisa diatur di Pengaturan): warna aksen dari artwork + cahaya tepi, gestur scroll (volume) & geser (ganti lagu) + getaran, timer fokus/Pomodoro di pill, pengalih output audio, jadwal sholat offline + notifikasi, indikator mikrofon/kamera, tab Sistem (CPU/RAM/jaringan/baterai), progres unduhan, aturan sembunyi (layar penuh / aplikasi tertentu), kosakata dari lirik (ketuk kata, kartu ulasan, streak), cermin kamera
- Menu bar ringkas: Layar (Otomatis / Layar Utama / tiap layar), Versi, Pengaturan... (⌘,), Keluar (⌘Q)
- Jendela Pengaturan liquid glass: sidebar berikon (Umum; Notifikasi: Baterai, Konektivitas, Layar, Suara; Live Activities: Sedang Diputar, Kalender, Timer, Sholat, Sistem, Layar Kunci; Tentang), kartu bersaklar oranye, pilihan Aktivitas Idle berbentuk ubin
- Mode Standby liquid glass: layar penuh (jam, artwork, judul, progres, lirik) muncul otomatis saat Mac diam & musik diputar (Pengaturan: 1/2/5 menit atau mati), atau lewat "Tampilkan Standby sekarang"
- Screen saver "NotchIsland Standby" (liquid glass): tampil saat screen saver aktif / layar terkunci lewat screen saver. Pasang lewat Pengaturan > Standby > "Pasang screen saver..."
- Tombol "Mulai screen saver sekarang" di Pengaturan: menampilkan Spotify liquid glass dan, kalau kata sandi diminta segera setelah screen saver, sekaligus mengunci layar
- Pemutar musik di layar kunci (gaya kartu hitam macOS): artwork, judul bergulir, progres yang bisa digeser, acak, mundur/maju 15 detik, play/pause, ikon output audio, slider volume. Pengaturan > Standby (posisi di bawah jam / di atas kolom kata sandi, pratinjau). Memakai API privat SkyLight
- HUD kecerahan & volume hanya di notch (tombol F1/F2/F10–F12 ditangkap, butuh izin Aksesibilitas)
- Tombol Siri (membuka Siri.app)
- Menu bar: buka saat login, keluar
- Mac tanpa notch tetap jalan (notch virtual di tengah atas)

## Build DMG (di Mac, macOS 13+)
1. Pasang Xcode atau `xcode-select --install`
2. Jalankan `./build_dmg.sh` dari root repository
3. Hasil: `build/NotchIsland.dmg`

## Pertama kali dibuka
Karena tidak ditandatangani Apple Developer ID: klik kanan app > Open > Open.
Izinkan akses Automation (Spotify/Music) dan Kalender saat diminta.
