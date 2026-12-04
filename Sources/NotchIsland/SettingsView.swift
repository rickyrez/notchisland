import SwiftUI
import AppKit
import ServiceManagement

/// Aksi yang dijalankan dari jendela Pengaturan (diisi oleh AppDelegate).
struct SettingsActions {
    var showStandbyNow: () -> Void
    var installSaver: () -> Void
    var requestBrowserAccess: () -> Void
    var previewAirPods: () -> Void
    var showOnboarding: () -> Void
    var startSaverNow: () -> Void
    var previewLockScreen: () -> Void = {}
}

// MARK: - Halaman

private enum SettingsPage: String, CaseIterable, Identifiable {
    case general
    case battery, connectivity, display, sound
    case nowPlaying, calendar, timers, prayer, system, lockScreen
    case about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "Umum"
        case .battery: return "Baterai"
        case .connectivity: return "Konektivitas"
        case .display: return "Layar"
        case .sound: return "Suara"
        case .nowPlaying: return "Sedang Diputar"
        case .calendar: return "Kalender"
        case .timers: return "Timer"
        case .prayer: return "Sholat"
        case .system: return "Sistem"
        case .lockScreen: return "Layar Kunci"
        case .about: return "Tentang"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .battery: return "bolt.fill"
        case .connectivity: return "headphones"
        case .display: return "sun.max.fill"
        case .sound: return "speaker.wave.2.fill"
        case .nowPlaying: return "play.fill"
        case .calendar: return "calendar"
        case .timers: return "timer"
        case .prayer: return "moon.stars.fill"
        case .system: return "cpu"
        case .lockScreen: return "lock.fill"
        case .about: return "info"
        }
    }

    /// Warna ubin ikon (gradasi atas -> bawah)
    var colors: [Color] {
        switch self {
        case .general: return [Color(white: 0.62), Color(white: 0.45)]
        case .battery: return [Color(red: 1.0, green: 0.62, blue: 0.35), Color(red: 0.98, green: 0.42, blue: 0.22)]
        case .connectivity: return [Color(red: 0.35, green: 0.88, blue: 0.62), Color(red: 0.12, green: 0.72, blue: 0.48)]
        case .display: return [Color(red: 0.78, green: 0.52, blue: 1.0), Color(red: 0.6, green: 0.34, blue: 0.96)]
        case .sound: return [Color(red: 1.0, green: 0.42, blue: 0.85), Color(red: 0.88, green: 0.24, blue: 0.7)]
        case .nowPlaying: return [Color(red: 1.0, green: 0.38, blue: 0.45), Color(red: 0.92, green: 0.2, blue: 0.3)]
        case .calendar: return [.white, Color(white: 0.9)]
        case .timers: return [Color(red: 1.0, green: 0.7, blue: 0.3), Color(red: 0.96, green: 0.5, blue: 0.16)]
        case .prayer: return [Color(red: 0.35, green: 0.8, blue: 0.85), Color(red: 0.12, green: 0.6, blue: 0.7)]
        case .system: return [Color(red: 0.4, green: 0.65, blue: 1.0), Color(red: 0.2, green: 0.45, blue: 0.95)]
        case .lockScreen: return [Color(white: 0.2), Color(white: 0.08)]
        case .about: return [Color(white: 0.62), Color(white: 0.45)]
        }
    }
}

/// Ubin ikon bergaya macOS (kotak membulat bergradasi + simbol putih)
private struct IconTile: View {
    let page: SettingsPage
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(LinearGradient(colors: page.colors, startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
            if page == .calendar {
                CalendarTile(size: size)
            } else {
                Image(systemName: page.symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
    }
}

/// Teks kecil penjelas di bawah kartu
struct SettingsFooter: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Latar liquid glass

private struct GlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let g = NSGlassEffectView()
            g.cornerRadius = 0
            g.tintColor = NSColor.black.withAlphaComponent(0.35)
            return g
        }
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Jendela utama Pengaturan

struct SettingsView: View {
    @ObservedObject var model: NotchModel
    let standby: StandbyController?
    let actions: SettingsActions
    @State private var page: SettingsPage = .general

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 236)
                .background(Color.black.opacity(0.22))
            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    IconTile(page: page, size: 26)
                    Text(page.title).font(.system(size: 20, weight: .bold))
                }
                .padding(.horizontal, 28)
                .padding(.top, 22)
                .padding(.bottom, 2)
                detail
                    .scrollContentBackground(.hidden)
                    .id(page)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .tint(.orange)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlassBackground().ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                row(.general)
                header("Notifikasi")
                ForEach([SettingsPage.battery, .connectivity, .display, .sound]) { row($0) }
                header("Live Activities")
                ForEach([SettingsPage.nowPlaying, .calendar, .timers, .prayer, .system, .lockScreen]) { row($0) }
                header("NotchIsland")
                row(.about)
            }
            .padding(.horizontal, 12)
            .padding(.top, 52)          // ruang untuk tombol jendela (merah/kuning/hijau)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.never)
    }

    private func header(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 18)
            .padding(.bottom, 4)
    }

    private func row(_ p: SettingsPage) -> some View {
        Button { page = p } label: {
            HStack(spacing: 10) {
                IconTile(page: p)
                Text(p.title).font(.system(size: 14, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(page == p ? Color.white.opacity(0.12) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var detail: some View {
        switch page {
        case .general: GeneralPane(model: model, actions: actions)
        case .battery: BatteryPane()
        case .connectivity: ConnectivityPane(actions: actions)
        case .display: DisplayPane()
        case .sound: SoundPane()
        case .nowPlaying: NowPlayingPane(model: model, actions: actions)
        case .calendar: CalendarPane()
        case .timers: FocusPane()
        case .prayer: PrayerPane()
        case .system: SystemPane()
        case .lockScreen: StandbyPane(standby: standby, actions: actions)
        case .about: AboutPane(actions: actions)
        }
    }
}

// MARK: - Umum
private struct GeneralPane: View {
    @ObservedObject var model: NotchModel
    let actions: SettingsActions

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage("accentFromArtwork") private var accentFromArtwork = true
    @AppStorage("accentGlow") private var glow = false
    @AppStorage("accentGlowIntensity") private var glowIntensity = 0.6
    @AppStorage("hapticExpand") private var hapticExpand = true
    @AppStorage("contrastOutline") private var outline = false
    @AppStorage("idleActivity") private var idle = "playing"
    @AppStorage("tab_words") private var tabWords = true
    @AppStorage("tab_system") private var tabSystem = true
    @AppStorage("tab_focus") private var tabFocus = true
    @AppStorage("tab_prayer") private var tabPrayer = true
    @AppStorage("tab_vocab") private var tabVocab = true
    @AppStorage("tab_mirror") private var tabMirror = false
    @AppStorage("hideFullscreen") private var hideFullscreen = false
    @AppStorage("hideGaming") private var hideGaming = false
    @AppStorage("hideFromCapture") private var hideCapture = false
    @AppStorage("forceSimNotch") private var forceSim = false
    @AppStorage("displayChoice") private var displayChoice = "auto"
    @AppStorage("notchAdjustW") private var adjW = 0.0
    @AppStorage("notchAdjustH") private var adjH = 0.0
    @State private var hideApps: [String] = UserDefaults.standard.stringArray(forKey: "hideApps") ?? []

    var body: some View {
        Form {
            Section {
                Toggle("Buka saat login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { setLaunchAtLogin($0) }
                Toggle("Sembunyikan saat layar penuh", isOn: $hideFullscreen)
                Toggle("Sembunyikan saat bermain game", isOn: $hideGaming)
                Toggle("Sembunyikan dari rekaman layar", isOn: $hideCapture)
                Toggle("Paksa notch simulasi", isOn: $forceSim)
                Picker(selection: $displayChoice) {
                    Label("Otomatis (layar dengan notch)", systemImage: "laptopcomputer").tag("auto")
                    Label("Layar utama", systemImage: "display").tag("main")
                    ForEach(NSScreen.screens, id: \.localizedName) {
                        Label($0.localizedName, systemImage: "display").tag("name:" + $0.localizedName)
                    }
                } label: { Text("Tampilkan di") }
            }

            Section("Aktivitas Idle") {
                Toggle(isOn: Binding(get: { idle == "recent" }, set: { idle = $0 ? "recent" : "playing" })) {
                    Label("Terakhir diputar", systemImage: "clock.arrow.circlepath")
                }
                HStack(spacing: 10) {
                    tile("none", "Tidak ada") {
                        Image(systemName: "nosign").font(.system(size: 22, weight: .medium)).foregroundStyle(.secondary)
                    }
                    tile("playing", "Musik") { playIcon(28) }
                    tile("calendar", "Kalender") { CalendarTile(size: 28) }
                    tile("duo", "Duo") {
                        HStack(spacing: -6) { playIcon(26); CalendarTile(size: 26) }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Perilaku") {
                Toggle("Garis tepi kontras", isOn: $outline)
                Toggle("Cahaya tepi saat musik diputar", isOn: $glow)
                if glow {
                    Slider(value: $glowIntensity, in: 0.1...1) { Text("Intensitas cahaya") }
                }
                Toggle("Warna aksen dari artwork album", isOn: $accentFromArtwork)
                Toggle("Getaran saat panel membuka", isOn: $hapticExpand)
            }

            Section("Tab di panel") {
                Toggle("Words of Today", isOn: $tabWords)
                Toggle("Sistem", isOn: $tabSystem)
                Toggle("Fokus / Pomodoro", isOn: $tabFocus)
                Toggle("Jadwal sholat", isOn: $tabPrayer)
                Toggle("Kosakata", isOn: $tabVocab)
                Toggle("Cermin kamera", isOn: $tabMirror)
            }

            Section {
                ForEach(hideApps, id: \.self) { id in
                    HStack {
                        Text(appName(id))
                        Spacer()
                        Button {
                            hideApps.removeAll { $0 == id }
                            save()
                        } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain)
                    }
                }
                Menu("Tambah aplikasi\u{2026}") {
                    ForEach(runningApps, id: \.processIdentifier) { app in
                        Button(app.localizedName ?? app.bundleIdentifier ?? "?") {
                            if let id = app.bundleIdentifier, !hideApps.contains(id) {
                                hideApps.append(id)
                                save()
                            }
                        }
                    }
                }
            } header: {
                Text("Sembunyikan saat aplikasi aktif")
            }

            Section {
                Stepper("Lebar: \(Int(adjW)) pt", value: $adjW, in: -20...20, step: 1)
                Stepper("Tinggi: \(Int(adjH)) pt", value: $adjH, in: -10...10, step: 1)
                Button("Kembalikan ke ukuran asli") { adjW = 0; adjH = 0 }
            } header: {
                Text("Ukuran notch")
            } footer: {
                SettingsFooter("Ukuran pill otomatis sama dengan notch Mac-mu. Sesuaikan hanya kalau terlihat berbeda.")
            }
        }
        .formStyle(.grouped)
    }

    private func playIcon(_ size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(LinearGradient(colors: SettingsPage.nowPlaying.colors, startPoint: .top, endPoint: .bottom))
            Image(systemName: "play.fill").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }

    private func tile<Icon: View>(_ id: String, _ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        let selected = idle == id
        return Button { idle = id } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(selected ? Color(red: 0.35, green: 0.2, blue: 0.22) : Color.white.opacity(0.08))
                    icon()
                }
                .frame(height: 62)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(selected ? Color.orange : Color.clear, lineWidth: 2.5)
                        .padding(-4)
                )
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var runningApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }
    }

    private func appName(_ id: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return id
    }

    private func save() { UserDefaults.standard.set(hideApps, forKey: "hideApps") }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Login item error: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - Notifikasi: Baterai
private struct BatteryPane: View {
    @AppStorage("notifBattery") private var battery = true
    var body: some View {
        Form {
            Section {
                Toggle("Notifikasi baterai", isOn: $battery)
            } footer: {
                SettingsFooter("Tampil di pill saat charger dicolok / dicabut dan saat baterai tinggal 20% atau kurang.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Notifikasi: Konektivitas
private struct ConnectivityPane: View {
    let actions: SettingsActions
    @AppStorage("notifConnectivity") private var connectivity = true
    var body: some View {
        Form {
            Section {
                Toggle("Notifikasi AirPods & headphone", isOn: $connectivity)
                Button("Pratinjau animasi AirPods") { actions.previewAirPods() }
            } footer: {
                SettingsFooter("Ikon memantul dan cincin baterai L/R/Case saat perangkat Bluetooth terhubung, serta pemberitahuan saat terputus.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - HUD kecerahan & volume (dipakai di Layar dan Suara)
private struct SystemHUDSection: View {
    @AppStorage("replaceSystemHUD") private var replaceHUD = true
    @State private var axTrusted = MediaKeyInterceptor.isTrusted

    var body: some View {
        Section {
            Toggle("Ganti HUD bawaan macOS", isOn: $replaceHUD)
            HStack {
                Text("Izin Aksesibilitas")
                Spacer()
                Text(axTrusted ? "Diizinkan" : "Belum diizinkan")
                    .foregroundStyle(axTrusted ? .green : .orange)
            }
            if !axTrusted {
                Button("Beri izin Aksesibilitas\u{2026}") {
                    MediaKeyInterceptor.requestPermission()
                    MediaKeyInterceptor.openAccessibilitySettings()
                }
            }
        } header: {
            Text("HUD sistem")
        } footer: {
            SettingsFooter("Saat aktif, HUD kecerahan & volume hanya tampil di notch. Butuh izin Aksesibilitas; tanpa itu HUD macOS dan notch muncul bersamaan.")
        }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            axTrusted = MediaKeyInterceptor.isTrusted
        }
    }
}

// MARK: - Notifikasi: Layar
private struct DisplayPane: View {
    @AppStorage("notifDisplay") private var display = true
    var body: some View {
        Form {
            Section { Toggle("HUD kecerahan di notch", isOn: $display) }
            SystemHUDSection()
        }
        .formStyle(.grouped)
    }
}

// MARK: - Notifikasi: Suara
private struct SoundPane: View {
    @AppStorage("notifSound") private var sound = true
    @AppStorage("audioSwitcher") private var audioSwitcher = true
    var body: some View {
        Form {
            Section {
                Toggle("HUD volume di notch", isOn: $sound)
                Toggle("Tombol pengalih output audio di panel", isOn: $audioSwitcher)
            }
            SystemHUDSection()
        }
        .formStyle(.grouped)
    }
}

// MARK: - Live Activity: Kalender
private struct CalendarPane: View {
    @AppStorage("laCalendar") private var laCalendar = true
    @AppStorage("notifCalendar") private var notifCalendar = true
    var body: some View {
        Form {
            Section {
                Toggle("Tampilkan acara berikutnya", isOn: $laCalendar)
                Toggle("Notifikasi saat acara akan mulai", isOn: $notifCalendar)
            } footer: {
                SettingsFooter("Ikon tanggal di pill dan acara dalam 24 jam ke depan di panel. Notifikasi muncul 5 menit sebelum acara.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Tentang
private struct AboutPane: View {
    let actions: SettingsActions
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage ?? NSImage())
                        .resizable().frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NotchIsland").font(.system(size: 17, weight: .bold))
                        Text("Versi \(version)").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                Button("Tampilkan panduan izin\u{2026}") { actions.showOnboarding() }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Musik
private struct NowPlayingPane: View {
    @ObservedObject var model: NotchModel
    let actions: SettingsActions
    @ObservedObject private var vocab = VocabStore.shared

    @AppStorage("audioSwitcher") private var audioSwitcher = true
    @AppStorage("laNowPlaying") private var laNowPlaying = true
    @AppStorage("notifTrack") private var notifTrack = true
    @AppStorage("compactMusicNotch") private var compactMusic = true
    @AppStorage("vocabTapWords") private var tapWords = true
    @AppStorage("vocabGoal") private var vocabGoal = 10
    @AppStorage("vocabShowStreak") private var showStreak = true
    @AppStorage("gestureEnabled") private var gestureEnabled = true
    @AppStorage("gestureVolume") private var gestureVolume = true
    @AppStorage("gestureSwipe") private var gestureSwipe = true
    @AppStorage("gestureInvert") private var gestureInvert = false
    @AppStorage("gestureSensitivity") private var sensitivity = 0.004
    @AppStorage("hapticGesture") private var hapticGesture = true
    @State private var browserStatus: [String: String] = [:]

    var body: some View {
        Form {
            Section {
                Toggle("Tampilkan musik di pill", isOn: $laNowPlaying)
                Toggle("Notifikasi saat lagu berganti", isOn: $notifTrack)
                Toggle("Lirik melayang transparan saat musik diputar", isOn: $compactMusic)
            } footer: {
                SettingsFooter("Saat aktif, lirik tampil transparan di bawah notch, bukan di bar hitam. Artwork & spektrum tetap tampil di kiri-kanan notch.")
            }
            Section("Lirik") {
                Toggle("Tampilkan lirik di notch", isOn: $model.lyricsEnabled)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Penyesuaian waktu lagu ini")
                        Text(model.hasTrack ? model.trackTitle : "Tidak ada lagu yang diputar")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button("\u{2212}0,5") { model.adjustLyricOffset(-0.5) }
                    Text(offsetText).monospacedDigit().frame(width: 70)
                    Button("+0,5") { model.adjustLyricOffset(0.5) }
                    Button("Reset") { model.adjustLyricOffset(nil) }
                }
                .disabled(!model.hasTrack)
                Text("Plus = lirik muncul lebih awal, minus = lebih lambat. Tersimpan per lagu.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Kosakata dari lirik") {
                Toggle("Ketuk kata di lirik untuk melihat arti & menyimpan", isOn: $tapWords)
                Stepper("Target ulasan harian: \(vocabGoal) kartu", value: $vocabGoal, in: 1...100)
                Toggle("Tampilkan streak harian", isOn: $showStreak)
                DisclosureGroup("Kata tersimpan (\(vocab.words.count))") {
                    ForEach(Array(vocab.words.prefix(40))) { w in
                        HStack {
                            Text(w.word).fontWeight(.semibold)
                            Text(w.translation ?? "").foregroundStyle(.secondary)
                            Spacer()
                            Button { vocab.remove(w.word) } label: { Image(systemName: "trash") }
                                .buttonStyle(.plain)
                        }
                    }
                    if !vocab.words.isEmpty {
                        Button("Hapus semua kata", role: .destructive) { vocab.clear() }
                    }
                }
            }

            Section("Pemutar") {
                Toggle("Tombol pengalih output audio di panel", isOn: $audioSwitcher)
            }

            Section("Gestur di notch") {
                Toggle("Aktifkan gestur scroll / geser", isOn: $gestureEnabled)
                Toggle("Scroll atas-bawah mengatur volume", isOn: $gestureVolume).disabled(!gestureEnabled)
                Toggle("Geser kiri-kanan = lagu sebelumnya / berikutnya", isOn: $gestureSwipe).disabled(!gestureEnabled)
                Slider(value: $sensitivity, in: 0.001...0.012) { Text("Kepekaan volume") }.disabled(!gestureEnabled)
                Toggle("Balik arah gestur", isOn: $gestureInvert).disabled(!gestureEnabled)
                Toggle("Getaran saat ganti lagu", isOn: $hapticGesture).disabled(!gestureEnabled)
            }

            Section("Musik di browser") {
                ForEach(Browser.allCases, id: \.name) { b in
                    HStack {
                        Text(b.name)
                        Spacer()
                        Text(browserStatus[b.name] ?? "\u{2026}").foregroundStyle(statusColor(browserStatus[b.name]))
                    }
                }
                Button("Atur izin Safari, Chrome, Dia\u{2026}") {
                    actions.requestBrowserAccess()
                    refreshBrowserStatus()
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { refreshBrowserStatus() }
    }

    private var offsetText: String {
        String(format: "%+.1f dtk", model.currentLyricOffset).replacingOccurrences(of: ".", with: ",")
    }

    private func statusColor(_ s: String?) -> Color {
        switch s {
        case "Diizinkan": return .green
        case "Ditolak": return .red
        default: return .secondary
        }
    }

    private func refreshBrowserStatus() {
        var d: [String: String] = [:]
        for b in Browser.allCases {
            if !BrowserMedia.isInstalled(b) { d[b.name] = "Tidak terpasang"; continue }
            if !BrowserMedia.isRunningPublic(b) { d[b.name] = "Belum berjalan"; continue }
            switch BrowserMedia.permissionStatus(b, ask: false) {
            case 0: d[b.name] = "Diizinkan"
            case -1743: d[b.name] = "Ditolak"
            default: d[b.name] = "Belum diminta"
            }
        }
        browserStatus = d
    }
}


// MARK: - Fokus / Pomodoro
private struct FocusPane: View {
    @AppStorage("focusMinutes") private var focusMinutes = 25
    @AppStorage("breakMinutes") private var breakMinutes = 5
    @AppStorage("longBreakMinutes") private var longBreakMinutes = 15
    @AppStorage("timerLongEvery") private var longEvery = 4
    @AppStorage("timerAutoNext") private var autoNext = false
    @AppStorage("timerInPill") private var inPill = true
    @AppStorage("timerSound") private var sound = true
    @AppStorage("timerSoundName") private var soundName = "Glass"

    var body: some View {
        Form {
            Section("Durasi") {
                Stepper("Fokus: \(focusMinutes) menit", value: $focusMinutes, in: 1...180)
                Stepper("Istirahat pendek: \(breakMinutes) menit", value: $breakMinutes, in: 1...60)
                Stepper("Istirahat panjang: \(longBreakMinutes) menit", value: $longBreakMinutes, in: 1...90)
                Stepper("Istirahat panjang setiap \(longEvery) sesi fokus", value: $longEvery, in: 2...10)
            }
            Section("Perilaku") {
                Toggle("Mulai sesi berikutnya otomatis", isOn: $autoNext)
                Toggle("Tampilkan timer di pill saat berjalan", isOn: $inPill)
            }
            Section("Saat sesi selesai") {
                Toggle("Bunyi", isOn: $sound)
                Picker("Pilihan bunyi", selection: $soundName) {
                    ForEach(["Glass", "Ping", "Hero", "Submarine", "Funk", "Tink", "Pop", "Purr"], id: \.self) { Text($0).tag($0) }
                }
                .disabled(!sound)
                Button("Coba bunyi") { NSSound(named: NSSound.Name(soundName))?.play() }
                    .disabled(!sound)
            }
        }
        .formStyle(.grouped)
    }
}


// MARK: - Sholat
private struct PrayerPane: View {
    @AppStorage("prayerCity") private var city = "jambi"
    @AppStorage("prayerLat") private var lat = -1.6101
    @AppStorage("prayerLon") private var lon = 103.6131
    @AppStorage("prayerTz") private var tz = "Asia/Jakarta"
    @AppStorage("prayerMethod") private var method = "kemenag"
    @AppStorage("prayerAsr") private var asr = 1
    @AppStorage("prayerIhtiyat") private var ihtiyat = 2
    @AppStorage("prayerReminder") private var reminder = 0
    @AppStorage("prayerSound") private var sound = true
    @AppStorage("prayerNotify_subuh") private var nSubuh = true
    @AppStorage("prayerNotify_terbit") private var nTerbit = false
    @AppStorage("prayerNotify_dzuhur") private var nDzuhur = true
    @AppStorage("prayerNotify_ashar") private var nAshar = true
    @AppStorage("prayerNotify_maghrib") private var nMaghrib = true
    @AppStorage("prayerNotify_isya") private var nIsya = true

    var body: some View {
        Form {
            Section("Lokasi") {
                Picker("Kota", selection: $city) {
                    ForEach(PrayerSettings.cities) { Text($0.name).tag($0.id) }
                    Text("Lokasi kustom\u{2026}").tag("custom")
                }
                if city == "custom" {
                    TextField("Lintang (mis. -1.6101)", value: $lat, format: .number)
                    TextField("Bujur (mis. 103.6131)", value: $lon, format: .number)
                    Picker("Zona waktu", selection: $tz) {
                        Text("WIB (Asia/Jakarta)").tag("Asia/Jakarta")
                        Text("WITA (Asia/Makassar)").tag("Asia/Makassar")
                        Text("WIT (Asia/Jayapura)").tag("Asia/Jayapura")
                    }
                }
            }
            Section("Perhitungan") {
                Picker("Metode", selection: $method) {
                    ForEach(PrayerMethod.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Mazhab Ashar", selection: $asr) {
                    Text("Syafi\u{2019}i / Maliki / Hanbali").tag(1)
                    Text("Hanafi").tag(2)
                }
                Stepper("Ihtiyat (kehati-hatian): \(ihtiyat) menit", value: $ihtiyat, in: 0...10)
                Text("Dihitung offline dengan rumus astronomi. Bandingkan dengan jadwal resmi setempat dan sesuaikan ihtiyat bila perlu.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Notifikasi di pill") {
                Toggle("Subuh", isOn: $nSubuh)
                Toggle("Terbit (syuruq)", isOn: $nTerbit)
                Toggle("Dzuhur", isOn: $nDzuhur)
                Toggle("Ashar", isOn: $nAshar)
                Toggle("Maghrib", isOn: $nMaghrib)
                Toggle("Isya", isOn: $nIsya)
                Picker("Pengingat sebelum waktu", selection: $reminder) {
                    Text("Tidak ada").tag(0)
                    Text("5 menit").tag(5)
                    Text("10 menit").tag(10)
                    Text("15 menit").tag(15)
                    Text("30 menit").tag(30)
                }
                Toggle("Bunyi notifikasi", isOn: $sound)
            }
        }
        .formStyle(.grouped)
    }
}


// MARK: - Sistem, privasi, unduhan, kamera
private struct SystemPane: View {
    @AppStorage("statCPU") private var statCPU = true
    @AppStorage("statRAM") private var statRAM = true
    @AppStorage("statNet") private var statNet = true
    @AppStorage("statBattery") private var statBattery = true
    @AppStorage("statsInterval") private var interval = 2
    @AppStorage("statNetUnit") private var netUnit = "bytes"
    @AppStorage("privMic") private var privMic = true
    @AppStorage("privCam") private var privCam = true
    @AppStorage("privToast") private var privToast = true
    @AppStorage("dlEnabled") private var dlEnabled = false
    @AppStorage("dlPath") private var dlPath = ""
    @AppStorage("dlInPill") private var dlInPill = true
    @AppStorage("dlNotify") private var dlNotify = true
    @AppStorage("mirrorFlip") private var mirrorFlip = true

    var body: some View {
        Form {
            Section("Statistik sistem (tab Sistem)") {
                Toggle("CPU", isOn: $statCPU)
                Toggle("RAM", isOn: $statRAM)
                Toggle("Kecepatan jaringan", isOn: $statNet)
                Toggle("Suhu & siklus baterai", isOn: $statBattery)
                Picker("Pembaruan", selection: $interval) {
                    Text("Setiap 1 detik").tag(1)
                    Text("Setiap 2 detik").tag(2)
                    Text("Setiap 5 detik").tag(5)
                }
                Picker("Satuan jaringan", selection: $netUnit) {
                    Text("Byte (MB/s)").tag("bytes")
                    Text("Bit (Mbps)").tag("bits")
                }
            }

            Section("Indikator privasi di pill") {
                Toggle("Titik oranye saat mikrofon dipakai", isOn: $privMic)
                Toggle("Titik hijau saat kamera dipakai", isOn: $privCam)
                Toggle("Notifikasi singkat saat mulai dipakai", isOn: $privToast)
            }

            Section("Progres unduhan") {
                Toggle("Pantau folder unduhan", isOn: $dlEnabled)
                Text("macOS akan meminta izin akses folder saat pertama diaktifkan.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(dlPath.isEmpty ? "Folder: Unduhan (bawaan)" : "Folder: \(dlPath)")
                        .lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Pilih\u{2026}") {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true
                        p.canChooseFiles = false
                        if p.runModal() == .OK, let u = p.url { dlPath = u.path }
                    }
                    if !dlPath.isEmpty { Button("Bawaan") { dlPath = "" } }
                }
                .disabled(!dlEnabled)
                Toggle("Tampilkan kecepatan di pill", isOn: $dlInPill).disabled(!dlEnabled)
                Toggle("Notifikasi saat unduhan selesai", isOn: $dlNotify).disabled(!dlEnabled)
            }

            Section("Cermin kamera") {
                Toggle("Balik gambar seperti cermin", isOn: $mirrorFlip)
                Text("Aktifkan tab-nya di Umum > Tab di panel. Kamera hanya menyala saat tab terlihat.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}


// MARK: - Standby
private struct StandbyPane: View {
    let standby: StandbyController?
    let actions: SettingsActions
    @State private var standbySeconds: Int
    @AppStorage("lockScreenPlayer") private var lockPlayer = true
    @AppStorage("lockScreenPosition") private var lockPosition = "aboveUser"

    init(standby: StandbyController?, actions: SettingsActions) {
        self.standby = standby
        self.actions = actions
        _standbySeconds = State(initialValue: Int(standby?.autoSeconds ?? 120))
    }

    var body: some View {
        Form {
            Section("Standby layar penuh (liquid glass)") {
                Picker("Muncul otomatis saat Mac diam", selection: $standbySeconds) {
                    Text("Mati").tag(0)
                    Text("1 menit").tag(60)
                    Text("2 menit").tag(120)
                    Text("5 menit").tag(300)
                }
                .onChange(of: standbySeconds) { standby?.autoSeconds = Double($0) }
                Button("Tampilkan Standby sekarang") { actions.showStandbyNow() }
            }
            Section("Pemutar musik di layar kunci") {
                Toggle("Tampilkan pemutar saat layar terkunci", isOn: $lockPlayer)
                Picker("Posisi", selection: $lockPosition) {
                    Text("Di bawah jam").tag("top")
                    Text("Di atas foto profil").tag("aboveUser")
                }
                .disabled(!lockPlayer)
                Button("Pratinjau 6 detik") { actions.previewLockScreen() }.disabled(!lockPlayer)
                Text("Muncul hanya saat ada lagu. Bisa play/pause, mundur/maju 15 detik, geser progres, dan atur volume langsung dari layar kunci.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Screen saver") {
                Button("Pasang screen saver\u{2026}") { actions.installSaver() }
                Button("Mulai screen saver sekarang (kunci layar)") { actions.startSaverNow() }
                Text("Agar terkunci: Pengaturan Sistem > Layar Kunci > minta kata sandi \u{201C}Segera\u{201D} setelah screen saver dimulai.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Jendela Pengaturan (dibuat ulang tiap dibuka supaya nilainya selalu segar).
final class SettingsWindowController {
    private var window: NSWindow?
    private let model: NotchModel
    private let standby: StandbyController?
    private let actions: SettingsActions
    private let size = NSSize(width: 820, height: 640)

    init(model: NotchModel, standby: StandbyController?, actions: SettingsActions) {
        self.model = model
        self.standby = standby
        self.actions = actions
    }

    func show() {
        let hosting = NSHostingController(rootView: SettingsView(model: model, standby: standby, actions: actions))
        hosting.sizingOptions = []          // ukuran jendela tetap, tidak diatur SwiftUI
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Pengaturan NotchIsland"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.isOpaque = false
            w.backgroundColor = .clear
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.contentViewController = hosting
            w.setContentSize(size)
            w.center()
            window = w
        } else {
            window?.contentViewController = hosting
            window?.setContentSize(size)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
