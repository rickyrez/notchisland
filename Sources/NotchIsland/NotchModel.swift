import AppKit
import SwiftUI
import IOKit.ps
import EventKit
import AVFoundation
import Combine

struct LiveActivity: Equatable {
    enum Kind { case volume, brightness, charging, lowBattery, track, event, device, info }
    var kind: Kind
    var symbol: String
    var text: String = ""
    var progress: Double? = nil
    var tint: Color = .white
    var device: DeviceInfo? = nil
}

struct DeviceInfo: Equatable {
    var name: String
    var symbol: String
    var left: Int? = nil
    var right: Int? = nil
    var caseLevel: Int? = nil
    var main: Int? = nil

    var batteries: [(label: String, value: Int)] {
        var r: [(String, Int)] = []
        if let v = left { r.append(("L", v)) }
        if let v = right { r.append(("R", v)) }
        if let v = caseLevel { r.append(("Case", v)) }
        if left == nil && right == nil, let v = main { r.append(("", v)) }
        return r
    }

    static func == (a: DeviceInfo, b: DeviceInfo) -> Bool {
        a.name == b.name && a.symbol == b.symbol && a.left == b.left &&
        a.right == b.right && a.caseLevel == b.caseLevel && a.main == b.main
    }
}

final class NotchModel: ObservableObject {
    // MARK: Ukuran
    @Published var rawNotchWidth: CGFloat = 190
    @Published var rawNotchHeight: CGFloat = 32
    /// Ukuran notch yang dipakai = ukuran asli notch Mac + penyesuaian dari Pengaturan
    var notchWidth: CGFloat { max(100, rawNotchWidth + CGFloat(Pref.double("notchAdjustW", 0))) }
    var notchHeight: CGFloat { max(20, rawNotchHeight + CGFloat(Pref.double("notchAdjustH", 0))) }
    let wing: CGFloat = 95

    private var isDeviceActivity: Bool { activity?.kind == .device }
    /// Musik sedang diputar (dan live activity musik aktif)
    var musicActive: Bool { Pref.bool("laNowPlaying", true) && hasTrack && isPlaying }
    /// Mode ringkas: lirik melayang transparan di bawah notch (bukan bar hitam yang memanjang)
    var compactMusicNotch: Bool { Pref.bool("compactMusicNotch", true) }
    /// Artwork (kiri) + spektrum (kanan) selalu tampil saat musik diputar
    var musicWings: Bool { musicActive }
    var calendarShown: Bool { Pref.bool("laCalendar", true) && nextEventTitle != nil && nextEventDate != nil }

    // Aktivitas idle (seperti Alcove): isi pill saat tidak ada yang berjalan
    var idleMode: String { Pref.string("idleActivity", "playing") }
    var idleShowsTrack: Bool {
        guard Pref.bool("laNowPlaying", true), hasTrack else { return false }
        return ["playing", "duo", "recent"].contains(idleMode)
    }
    var idleShowsCalendar: Bool {
        guard Pref.bool("laCalendar", true) else { return false }
        switch idleMode {
        case "calendar", "duo": return true
        case "recent": return !hasTrack
        default: return false
        }
    }
    var idleWings: Bool { !musicActive && (idleShowsTrack || idleShowsCalendar) }
    var timerVisible: Bool { focus.running && Pref.bool("timerInPill", true) }
    var downloadVisible: Bool { downloadActive && Pref.bool("dlInPill", true) }
    var privacyVisible: Bool {
        (micActive && Pref.bool("privMic", true)) || (camActive && Pref.bool("privCam", true))
    }
    var showWings: Bool { musicWings || timerVisible || downloadVisible || privacyVisible || idleWings }
    private var isWide: Bool { activity != nil || showWings }
    let lyricBarHeight: CGFloat = 24

    var lyricBarVisible: Bool {
        !isExpanded && lyricsEnabled && activity == nil && musicActive && !lyrics.isEmpty
    }
    /// Lirik transparan di bawah notch (mode ringkas), bukan bar hitam
    var floatingLyricsVisible: Bool { lyricBarVisible && compactMusicNotch }
    let floatingLyricHeight: CGFloat = 38
    /// Lebar lirik mengambang: sedikit lebih lebar dari notch, baris panjang turun ke baris kedua
    var floatingLyricWidth: CGFloat { max(300, notchWidth + 130) }
    /// Lengkung "telinga" atas: 0 saat idle (menyatu dengan notch asli), 6 saat melebar, 16 saat expanded
    var topRadius: CGFloat { (isExpanded || isDeviceActivity) ? 16 : (isWide ? 6 : 0) }
    var bottomRadius: CGFloat { (isExpanded || isDeviceActivity) ? 22 : (isWide ? 14 : 10) }

    /// Lebar tambahan sayap: teks timer / kecepatan unduhan butuh ruang, titik privasi di tepi.
    var wingsExtra: CGFloat {
        var e: CGFloat = 0
        if timerVisible { e += 24 } else if downloadVisible && !musicWings { e += 52 }
        if privacyVisible { e += 20 }
        return e
    }

    var tabStripHeight: CGFloat { NotchTab.enabled.count > 1 ? 24 : 0 }

    /// Tinggi isi tiap tab (tanpa ruang kosong di bawah)
    func contentHeight(for tab: NotchTab) -> CGFloat {
        switch tab {
        case .home:
            var h: CGFloat = 28 + 5 + 20                 // artwork + kontrol
            if hasTrack { h += 5 + 10 }                  // bar progres
            if lookup != nil { h += 5 + 66 }
            else if hasTrack && !lyrics.isEmpty { h += 5 + 16 }   // lirik satu baris
            if calendarShown { h += 5 + 14 }
            return h
        case .words:
            return wordsContentHeight
        case .system:
            let n = [Pref.bool("statCPU", true), Pref.bool("statRAM", true),
                     Pref.bool("statNet", true), Pref.bool("statBattery", true)].filter { $0 }.count
            return n == 0 ? 40 : CGFloat(n) * 28 + CGFloat(n - 1) * 4
        case .focus: return 92
        case .prayer: return 136
        case .vocab: return vocab.words.isEmpty ? 70 : 122
        case .mirror: return 136
        }
    }

    /// Perkiraan tinggi isi tab Words of Today (sedikit longgar agar teks tidak terpotong)
    private var wordsContentHeight: CGFloat {
        guard let w = wordOfDay else { return 44 }
        var h: CGFloat = 24 + 5 + 16
        if let d = w.definition {
            let lines = min(3, max(1, Int(ceil(Double(d.count) / 56.0))))
            h += 5 + CGFloat(lines) * 14
            if let e = w.example {
                let el = min(2, max(1, Int(ceil(Double(e.count + 2) / 62.0))))
                h += 5 + CGFloat(el) * 13
            }
        } else {
            h += 5 + 28
        }
        return h
    }

    var expandedHeight: CGFloat { notchHeight + contentHeight(for: effectiveTab) + 10 + tabStripHeight }
    /// Lebar panel: cukup untuk jam & baterai di kiri-kanan notch, tidak lebih
    var expandedBodyWidth: CGFloat { max(320, notchWidth + 2 * 86) }
    var expandedSize: CGSize { CGSize(width: expandedBodyWidth + 2 * 16, height: expandedHeight) }
    var collapsedSize: CGSize {
        let r = topRadius * 2
        if let a = activity {
            if a.kind == .device { return CGSize(width: max(notchWidth + wing * 2, 380) + r, height: notchHeight + 66) }
            return CGSize(width: notchWidth + wing * 2 + r, height: notchHeight)
        }
        if lyricBarVisible && !compactMusicNotch {
            return CGSize(width: max(notchWidth + 60, 260) + wingsExtra + r, height: notchHeight + lyricBarHeight)
        }
        // standby = persis ukuran notch asli; ada isi: sayap tipis 32 pt per sisi + tambahan
        let w: CGFloat = showWings ? 80 + wingsExtra : 0   // 40 pt per sisi: isi tidak tertutup notch
        return CGSize(width: notchWidth + w + r, height: notchHeight)
    }
    var windowSize: CGSize {
        if isExpanded { return expandedSize }
        let c = collapsedSize
        if floatingLyricsVisible {
            return CGSize(width: max(c.width, floatingLyricWidth), height: c.height + floatingLyricHeight)
        }
        return c
    }

    // MARK: State
    @Published var isExpanded = false
    @Published var tab: NotchTab = .home {
        didSet {
            if tab == .words { refreshWord() }
            if tab == .system { stats = statsSampler.sample() }
        }
    }
    @Published var now = Date()
    @Published var batteryPercent = 100
    @Published var isCharging = false
    @Published var isPluggedIn = false
    @Published var trackTitle = ""
    @Published var trackArtist = ""
    @Published var isPlaying = false
    @Published var hasTrack = false
    @Published var artwork: NSImage? { didSet { updateAccent() } }
    @Published var sourceName = ""
    @Published var browserTarget: BrowserTrack?
    @Published var lyrics: [LyricLine] = []
    @Published var currentLyricIndex: Int?
    @Published var lyricsEnabled: Bool = UserDefaults.standard.object(forKey: "lyricsEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(lyricsEnabled, forKey: "lyricsEnabled") }
    }
    var currentLyricText: String? {
        guard let i = currentLyricIndex, lyrics.indices.contains(i) else { return nil }
        return lyrics[i].text
    }
    var nextLyricText: String? {
        guard let i = currentLyricIndex, lyrics.indices.contains(i + 1) else { return nil }
        let t = lyrics[i + 1].text
        return t.isEmpty ? nil : t
    }
    var canFocusTab: Bool { browserTarget != nil }
    var trackKey: String { lastTrackKey }
    @Published var nextEventTitle: String?
    @Published var nextEventDate: Date?
    @Published var activity: LiveActivity?

    private var mediaApp = ""
    private var lastTrackKey = ""
    private var collapseWork: DispatchWorkItem?
    private var activityWork: DispatchWorkItem?
    private let store = EKEventStore()
    private var timers: [Timer] = []

    private var batteryLoaded = false
    private let browserQueue = DispatchQueue(label: "notchisland.browser")
    private var scanning = false
    private(set) var position: Double = 0
    private(set) var positionStamp = Date()
    private(set) var trackDuration: Double = 0
    private var nativeActive = false
    private let bluetooth = BluetoothMonitor()
    private var lastDeviceEvent: [String: Date] = [:]
    private var lastVol: Float?
    private var lastMute: Bool?
    private var lastBright: Float?
    private var notifiedEventDate: Date?

    func updateMetrics(for screen: NSScreen) {
        let h = screen.safeAreaInsets.top
        if !Pref.bool("forceSimNotch", false), h > 0,
           let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            rawNotchHeight = h
            rawNotchWidth = screen.frame.width - l.width - r.width
        } else {
            rawNotchHeight = 28      // notch simulasi (layar tanpa notch / dipaksa)
            rawNotchWidth = 180
        }
    }

    // MARK: Hover
    func setHover(_ inside: Bool) {
        collapseWork?.cancel()
        if inside {
            if !isExpanded && Pref.bool("hapticExpand", true) { Haptics.tap() }
            activityWork?.cancel()
            withAnimation(NotchAnim.open) {
                activity = nil
                isExpanded = true
            }
        } else {
            if suppressCollapse { return }
            let w = DispatchWorkItem { [weak self] in
                withAnimation(NotchAnim.close) { self?.isExpanded = false }
            }
            collapseWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w)
        }
    }

    // MARK: Live activity
    func show(_ a: LiveActivity, duration: TimeInterval = 2.2) {
        guard !isExpanded else { return }
        switch a.kind {
        case .volume: guard Pref.bool("notifSound", true) else { return }
        case .brightness: guard Pref.bool("notifDisplay", true) else { return }
        case .charging, .lowBattery: guard Pref.bool("notifBattery", true) else { return }
        case .track: guard Pref.bool("notifTrack", true) else { return }
        case .event: guard Pref.bool("notifCalendar", true), Pref.bool("laCalendar", true) else { return }
        case .device: guard Pref.bool("notifConnectivity", true) else { return }
        case .info: break
        }
        activityWork?.cancel()
        withAnimation(NotchAnim.morph) { activity = a }
        let w = DispatchWorkItem { [weak self] in
            withAnimation(NotchAnim.morph) { self?.activity = nil }
        }
        activityWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: w)
    }

    // MARK: Start
    /// Layanan yang memicu dialog izin macOS (Bluetooth, Automation, Kalender) baru jalan
    /// setelah panduan izin pertama selesai, supaya dialognya muncul berurutan dan jelas konteksnya.
    private(set) var permissionsReady = OnboardingState.completed
    private var bluetoothStarted = false

    func enablePermissionedServices() {
        permissionsReady = true
        if !bluetoothStarted { bluetoothStarted = true; bluetooth.start() }
        requestCalendar()
        refreshMedia()
        // Izin Aksesibilitas: dibutuhkan agar HUD kecerahan/volume hanya tampil di notch
        if Pref.bool("replaceSystemHUD", true) && !MediaKeyInterceptor.isTrusted
            && !UserDefaults.standard.bool(forKey: "askedAccessibility") {
            UserDefaults.standard.set(true, forKey: "askedAccessibility")
            MediaKeyInterceptor.requestPermission()
        }
    }

    func start() {
        bluetooth.onConnect = { [weak self] name, addr in self?.deviceConnected(name: name, address: addr) }
        bluetooth.onDisconnect = { [weak self] name, _ in self?.deviceDisconnected(name: name) }
        if permissionsReady { enablePermissionedServices() }
        setupFeatures()
        refreshBattery(); pollHardware(); refreshWord()
        timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.now = Date() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.refreshMedia() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.pollHardware() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tickLyrics() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refreshBattery() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refreshEvent() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in self?.refreshWord() })
    }

    // MARK: Tombol kecerahan/volume (menggantikan HUD bawaan macOS)
    private func setupMediaKeys() {
        let keys = MediaKeyInterceptor.shared
        keys.onKey = { [weak self] key, fine in self?.handleMediaKey(key, fine: fine) }
        keys.start()
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { _ in
                if Pref.bool("replaceSystemHUD", true) { keys.start() } else { keys.stop() }
            }
            .store(in: &cancellables)
    }

    private func handleMediaKey(_ key: MediaKeyInterceptor.Key, fine: Bool) {
        let step: Float = fine ? 1.0 / 64 : 1.0 / 16   // sama seperti macOS
        func snap(_ v: Float) -> Float { max(0, min(1, (v / step).rounded() * step)) }
        switch key {
        case .brightnessUp, .brightnessDown:
            let cur = SystemControls.brightness() ?? 0.5
            let nb = snap(cur + (key == .brightnessUp ? step : -step))
            SystemControls.setBrightness(nb)
            lastBright = nb
            show(LiveActivity(kind: .brightness, symbol: "sun.max.fill", progress: Double(nb)), duration: 1.6)
        case .volumeUp, .volumeDown:
            let cur = SystemControls.volume() ?? 0.5
            let nv = snap(cur + (key == .volumeUp ? step : -step))
            if SystemControls.isMuted() { SystemControls.setMuted(false) }
            SystemControls.setVolume(nv)
            showVolumeHUD(level: nv, muted: false)
        case .mute:
            let m = !SystemControls.isMuted()
            SystemControls.setMuted(m)
            showVolumeHUD(level: SystemControls.volume() ?? 0, muted: m)
        }
    }

    private func showVolumeHUD(level v: Float, muted m: Bool) {
        lastVol = v; lastMute = m
        let level: Float = m ? 0 : v
        let sym = level == 0 ? "speaker.slash.fill"
            : level < 0.34 ? "speaker.wave.1.fill"
            : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        show(LiveActivity(kind: .volume, symbol: sym, progress: Double(level)), duration: 1.6)
    }

    // MARK: HUD volume & brightness
    private func pollHardware() {
        if let v = SystemControls.volume() {
            let m = SystemControls.isMuted()
            if let lv = lastVol, let lm = lastMute, abs(v - lv) > 0.001 || m != lm {
                let level: Float = m ? 0 : v
                let sym = level == 0 ? "speaker.slash.fill"
                    : level < 0.34 ? "speaker.wave.1.fill"
                    : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
                show(LiveActivity(kind: .volume, symbol: sym, progress: Double(level)), duration: 1.6)
            }
            lastVol = v; lastMute = m
        }
        if let b = SystemControls.brightness() {
            if let lb = lastBright {
                if abs(b - lb) > 0.03 {
                    show(LiveActivity(kind: .brightness, symbol: "sun.max.fill", progress: Double(b)), duration: 1.6)
                    lastBright = b
                }
            } else { lastBright = b }
        }
    }

    // MARK: Offset lirik (per lagu, tersimpan)
    private var trackOffsets: [String: Double] =
        UserDefaults.standard.dictionary(forKey: "lyricOffsets") as? [String: Double] ?? [:]

    var currentLyricOffset: Double { trackOffsets[lastTrackKey] ?? 0 }

    /// delta > 0 = lirik muncul lebih awal, delta < 0 = lebih lambat, nil = reset untuk lagu ini
    func adjustLyricOffset(_ delta: Double?) {
        guard !lastTrackKey.isEmpty else { return }
        objectWillChange.send()
        var off = trackOffsets[lastTrackKey] ?? 0
        if let d = delta { off = max(-10, min(10, ((off + d) * 10).rounded() / 10)) } else { off = 0 }
        if off == 0 { trackOffsets.removeValue(forKey: lastTrackKey) } else { trackOffsets[lastTrackKey] = off }
        UserDefaults.standard.set(trackOffsets, forKey: "lyricOffsets")
        tickLyrics()
        show(LiveActivity(kind: .info, symbol: "timer", text: String(format: "%+.1fs", off)), duration: 1.4)
    }

    // MARK: Lirik
    private func fetchLyrics(title: String, artist: String, duration: Double, key: String) {
        LyricsService.fetch(title: title, artist: artist, duration: duration) { [weak self] lines in
            DispatchQueue.main.async {
                guard let self, self.lastTrackKey == key else { return }
                self.lyrics = lines
                self.tickLyrics()
            }
        }
    }

    func playbackTime() -> Double {
        isPlaying ? position + Date().timeIntervalSince(positionStamp) : position
    }

    private func tickLyrics() {
        guard !lyrics.isEmpty else {
            if currentLyricIndex != nil { currentLyricIndex = nil }
            return
        }
        let t = playbackTime() + 0.2 + (trackOffsets[lastTrackKey] ?? 0)
        var idx: Int? = nil
        for (i, l) in lyrics.enumerated() {
            if l.time <= t { idx = i } else { break }
        }
        if idx != currentLyricIndex {
            withAnimation(.easeInOut(duration: 0.3)) { currentLyricIndex = idx }
        }
    }

    // MARK: AirPods / Bluetooth
    static func deviceSymbol(_ name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        return "headphones"
    }

    func deviceConnected(name: String, address: String) {
        if let t = lastDeviceEvent[address], Date().timeIntervalSince(t) < 10 { return }
        lastDeviceEvent[address] = Date()
        var info = DeviceInfo(name: name, symbol: Self.deviceSymbol(name))
        show(LiveActivity(kind: .device, symbol: info.symbol, text: name, device: info), duration: 6)

        // baterai baru tersedia beberapa detik setelah terhubung
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let lv = BluetoothBattery.fetch(address: address) else { return }
            DispatchQueue.main.async {
                guard let self, self.activity?.device?.name == name else { return }
                info.left = lv.left; info.right = lv.right
                info.caseLevel = lv.caseLevel; info.main = lv.main
                self.show(LiveActivity(kind: .device, symbol: info.symbol, text: name, device: info), duration: 4.5)
            }
        }
    }

    func deviceDisconnected(name: String) {
        guard Pref.bool("notifConnectivity", true) else { return }
        show(LiveActivity(kind: .info, symbol: Self.deviceSymbol(name), text: "Terputus", tint: .gray), duration: 2.2)
    }

    /// Pratinjau animasi dari menu bar (tanpa perlu AirPods).
    func previewDevice() {
        let info = DeviceInfo(name: "AirPods Pro", symbol: "airpodspro", left: 85, right: 90, caseLevel: 60)
        show(LiveActivity(kind: .device, symbol: info.symbol, text: info.name, device: info), duration: 5)
    }

    // MARK: Battery
    func refreshBattery() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        var cap = batteryPercent, ch = isCharging, ac = isPluggedIn
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any] else { continue }
            if let c = d[kIOPSCurrentCapacityKey] as? Int { cap = c }
            if let c = d[kIOPSIsChargingKey] as? Bool { ch = c }
            if let s = d[kIOPSPowerSourceStateKey] as? String { ac = (s == kIOPSACPowerValue) }
        }
        let prevAC = isPluggedIn, prevCap = batteryPercent
        batteryPercent = cap; isCharging = ch; isPluggedIn = ac
        guard batteryLoaded else { batteryLoaded = true; return }

        if ac != prevAC {
            show(LiveActivity(kind: .charging,
                              symbol: ac ? "bolt.fill" : "battery.100",
                              text: "\(cap)%",
                              tint: ac ? .green : .white), duration: 2.5)
        } else if !ac && cap <= 20 && prevCap > 20 {
            show(LiveActivity(kind: .lowBattery, symbol: "battery.25", text: "\(cap)%", tint: .red), duration: 4)
        }
    }

    // MARK: Media (Spotify & Apple Music)
    /// Hasil membaca Spotify / Music (dibaca di antrean latar belakang)
    private struct NativeTrack {
        let app: String, title: String, artist: String, playing: Bool
        let position: Double, duration: Double, artworkURL: String?, stamp: Date
    }
    private var mediaPolling = false

    /// AppleScript ke Spotify/Music bisa makan puluhan-ratusan ms. Dijalankan di antrean latar belakang
    /// (antrean yang sama dengan skrip browser, supaya NSAppleScript tidak jalan bersamaan) agar
    /// thread utama tidak tersendat dan animasi notch tetap halus.
    func refreshMedia() {
        guard permissionsReady, !mediaPolling else { return }
        mediaPolling = true
        browserQueue.async { [weak self] in
            let found = Self.readNativePlayer()
            DispatchQueue.main.async {
                guard let self else { return }
                self.mediaPolling = false
                if let t = found {
                    self.nativeActive = true
                    if self.mediaApp != t.app { self.mediaApp = t.app }
                    if self.browserTarget != nil { self.browserTarget = nil }
                    if self.sourceName != t.app { self.sourceName = t.app }
                    self.applyTrack(title: t.title, artist: t.artist, playing: t.playing, app: t.app,
                                    artworkURL: t.artworkURL, position: t.position, duration: t.duration, stamp: t.stamp)
                } else {
                    self.nativeActive = false
                    self.mediaApp = ""
                    self.scanBrowsers()
                }
            }
        }
    }

    private static func readNativePlayer() -> NativeTrack? {
        let apps = [("Spotify", "com.spotify.client"), ("Music", "com.apple.Music")]
        for (name, bundle) in apps {
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty else { continue }
            let extra = name == "Spotify" ? " & \"||\" & (artwork url of current track)" : ""
            let src = """
            tell application "\(name)"
                if player state is stopped then return ""
                return (name of current track) & "||" & (artist of current track) & "||" & (player state as string) & "||" & (player position as string) & "||" & (duration of current track as string)\(extra)
            end tell
            """
            var err: NSDictionary?
            let t0 = Date()
            let result = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue
            let stamp = t0.addingTimeInterval(Date().timeIntervalSince(t0) / 2)
            guard let out = result, !out.isEmpty else { continue }
            let p = out.components(separatedBy: "||")
            guard p.count >= 5 else { continue }
            let pos = Double(p[3].replacingOccurrences(of: ",", with: ".")) ?? 0
            var dur = Double(p[4].replacingOccurrences(of: ",", with: ".")) ?? 0
            if name == "Spotify" { dur /= 1000 }   // Spotify memberi durasi dalam milidetik
            return NativeTrack(app: name, title: p[0], artist: p[1], playing: p[2] == "playing",
                               position: pos, duration: dur, artworkURL: p.count > 5 ? p[5] : nil, stamp: stamp)
        }
        return nil
    }

    private func applyTrack(title: String, artist: String, playing: Bool, app: String, artworkURL: String?,
                            position pos: Double, duration dur: Double, stamp: Date) {
        let key = title + "|" + artist
        if key == lastTrackKey && isPlaying && playing {
            // lagu sama & sedang jalan: haluskan posisi (Spotify sering melaporkan posisi agak telat/loncat)
            let predicted = position + stamp.timeIntervalSince(positionStamp)
            position = abs(pos - predicted) < 2.0 ? predicted + (pos - predicted) * 0.3 : pos
        } else {
            position = pos
        }
        positionStamp = stamp
        trackDuration = dur
        if trackTitle != title { trackTitle = title }
        if trackArtist != artist { trackArtist = artist }
        if isPlaying != playing { isPlaying = playing }
        if !hasTrack { hasTrack = true }
        if key != lastTrackKey {
            let first = lastTrackKey.isEmpty
            lastTrackKey = key
            artwork = nil
            lyrics = []; currentLyricIndex = nil
            lookup = nil
            loadArtwork(app: app, urlString: artworkURL, key: key)
            fetchLyrics(title: title, artist: artist, duration: dur, key: key)
            if !first && playing {
                show(LiveActivity(kind: .track, symbol: "music.note", text: title), duration: 3)
            }
        }
    }

    private func clearTrack() {
        hasTrack = false; isPlaying = false; lastTrackKey = ""; artwork = nil
        lyrics = []; currentLyricIndex = nil
        browserTarget = nil; sourceName = ""
    }

    // MARK: Media dari browser (Safari / Chrome / Dia)
    private func scanBrowsers() {
        guard !scanning else { return }
        scanning = true
        let preferred = browserTarget != nil ? lastTrackKey : ""
        browserQueue.async { [weak self] in
            let result = BrowserMedia.scan(preferredKey: preferred)
            DispatchQueue.main.async {
                guard let self else { return }
                self.scanning = false
                guard !self.nativeActive else { return }
                if let t = result {
                    self.browserTarget = t
                    self.sourceName = t.browser.name
                    self.applyTrack(title: t.title, artist: t.artist, playing: t.playing,
                                    app: "Browser", artworkURL: t.artwork.isEmpty ? nil : t.artwork,
                                    position: t.position, duration: t.duration, stamp: t.stamp)
                } else {
                    self.clearTrack()
                }
            }
        }
    }

    func focusBrowserTab() {
        guard let t = browserTarget else { return }
        browserQueue.async { BrowserMedia.focus(t) }
    }

    private func loadArtwork(app: String, urlString: String?, key: String) {
        if app != "Music", let s = urlString, let url = URL(string: s) {
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let img = NSImage(data: data) else { return }
                DispatchQueue.main.async { if self?.lastTrackKey == key { self?.artwork = img } }
            }.resume()
        } else if app == "Music" {
            let src = """
            tell application "Music"
                try
                    return data of artwork 1 of current track
                end try
            end tell
            """
            browserQueue.async { [weak self] in
                var err: NSDictionary?
                let d = NSAppleScript(source: src)?.executeAndReturnError(&err)
                guard err == nil, let data = d?.data, let img = NSImage(data: data) else { return }
                DispatchQueue.main.async { if self?.lastTrackKey == key { self?.artwork = img } }
            }
        }
    }

    func media(_ command: String) {
        if let t = browserTarget {
            browserQueue.async { BrowserMedia.control(t, command: command) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.refreshMedia() }
            return
        }
        guard !mediaApp.isEmpty else { return }
        let app = mediaApp
        browserQueue.async { _ = NSAppleScript(source: "tell application \"\(app)\" to \(command)")?.executeAndReturnError(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.refreshMedia() }
    }

    // MARK: Calendar
    func requestCalendar() {
        let handler: (Bool, Error?) -> Void = { [weak self] granted, _ in
            if granted { DispatchQueue.main.async { self?.refreshEvent() } }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: handler)
        } else {
            store.requestAccess(to: .event, completion: handler)
        }
    }

    func refreshEvent() {
        let start = Date()
        let end = Calendar.current.date(byAdding: .hour, value: 24, to: start) ?? start
        let pred = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let ev = store.events(matching: pred)
            .filter { !$0.isAllDay && $0.startDate > start.addingTimeInterval(-600) }
            .sorted { $0.startDate < $1.startDate }
            .first
        nextEventTitle = ev?.title
        nextEventDate = ev?.startDate

        if let d = ev?.startDate, d.timeIntervalSinceNow > 0, d.timeIntervalSinceNow < 300, notifiedEventDate != d {
            notifiedEventDate = d
            let mins = max(1, Int(d.timeIntervalSinceNow / 60))
            show(LiveActivity(kind: .event, symbol: "calendar", text: "\(mins) mnt", tint: .orange), duration: 4)
        }
    }

    // MARK: Fitur tambahan (timer, sholat, sistem, privasi, unduhan, gestur, kosakata, cermin)
    let focus = FocusTimer()
    let vocab = VocabStore.shared
    let camera = CameraMirror()
    private let statsSampler = SystemStats()
    private let downloads = DownloadWatcher()
    private var cancellables = Set<AnyCancellable>()
    var suppressCollapse = false
    var pointerInside: () -> Bool = { false }

    @Published var stats = SystemStats.Snapshot()
    @Published var micActive = false
    @Published var camActive = false
    @Published var downloadActive = false
    @Published var downloadSpeed = 0.0
    @Published var hiddenByRule = false
    @Published var accent = Color.green
    @Published var lookup: LookupState?
    @Published var prayerList: [PrayerTime] = []
    @Published var prayerNext: PrayerTime?
    @Published var prayerCity = ""

    private var featureTicks = 0
    private var notifiedPrayers = Set<String>()
    private var swipeAccum: CGFloat = 0
    private var swipeFired = false

    var accentColor: Color { Pref.bool("accentFromArtwork", true) ? accent : .green }
    var effectiveTab: NotchTab { tab.isEnabled ? tab : .home }

    private func setupFeatures() {
        focus.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        vocab.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        focus.onPhaseFinished = { [weak self] phase in self?.timerFinished(phase) }
        // ubah pengaturan => hitung ulang ukuran / tampilan
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
                self?.checkDisplayPrefs()
            }
            .store(in: &cancellables)
        timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.featureTick() })
        refreshPrayer()
        setupMediaKeys()
    }

    private func featureTick() {
        featureTicks += 1

        // indikator mikrofon & kamera
        let mic = Pref.bool("privMic", true) ? Privacy.micInUse() : false
        let cam = Pref.bool("privCam", true) ? Privacy.cameraInUse() : false
        if mic != micActive {
            micActive = mic
            if mic && Pref.bool("privToast", true) {
                show(LiveActivity(kind: .info, symbol: "mic.fill", text: "Mikrofon aktif", tint: .orange), duration: 2)
            }
        }
        if cam != camActive {
            camActive = cam
            if cam && Pref.bool("privToast", true) {
                show(LiveActivity(kind: .info, symbol: "video.fill", text: "Kamera aktif", tint: .green), duration: 2)
            }
        }

        // unduhan
        if Pref.bool("dlEnabled", false) { pollDownloads() } else if downloadActive { downloadActive = false }

        updateHideRules()
        focus.syncDurationsIfIdle()

        // statistik hanya diambil saat tab Sistem terlihat
        if isExpanded && effectiveTab == .system && featureTicks % max(1, Pref.int("statsInterval", 2)) == 0 {
            stats = statsSampler.sample()
        }

        if featureTicks % 5 == 0 { refreshPrayer() }
        checkPrayerAlerts()
    }

    // MARK: Unduhan
    private func pollDownloads() {
        let r = downloads.poll()
        let active = !r.activeNames.isEmpty
        if active != downloadActive { downloadActive = active }
        if abs(downloadSpeed - r.speed) > 1 { downloadSpeed = r.speed }
        if !r.finished.isEmpty && Pref.bool("dlNotify", true) {
            show(LiveActivity(kind: .info, symbol: "arrow.down.circle.fill", text: "Selesai", tint: .green), duration: 3)
            Haptics.tap(.levelChange)
        }
    }

    // MARK: Aturan sembunyi
    private func updateHideRules() {
        var hide = false
        if Pref.bool("hideFullscreen", false), frontmostIsFullscreen() { hide = true }
        if Pref.bool("hideGaming", false), frontmostIsGame() { hide = true }
        let apps = UserDefaults.standard.stringArray(forKey: "hideApps") ?? []
        if !apps.isEmpty, let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, apps.contains(id) { hide = true }
        if hide != hiddenByRule { hiddenByRule = hide }
    }

    private func frontmostIsFullscreen() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let screen = NotchController.targetScreen().frame
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        for w in list {
            guard let pid = w[kCGWindowOwnerPID as String] as? Int, pid == Int(app.processIdentifier),
                  let layer = w[kCGWindowLayer as String] as? Int, layer == 0,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
            let wd = b["Width"] ?? 0, ht = b["Height"] ?? 0
            if wd >= screen.width - 1 && ht >= screen.height - notchHeight - 2 { return true }
        }
        return false
    }

    // MARK: Jadwal sholat
    func refreshPrayer() {
        let r = PrayerCalc.today()
        prayerList = r.list
        prayerNext = r.next
        prayerCity = r.city
    }

    private func checkPrayerAlerts() {
        let nowD = Date()
        let day = WordOfDayService.dateKey()
        let remind = Pref.int("prayerReminder", 0)
        for p in prayerList where Pref.bool("prayerNotify_" + p.id, p.id != "terbit") {
            let since = nowD.timeIntervalSince(p.date)
            let key = p.id + day
            if since >= 0 && since < 90 && !notifiedPrayers.contains(key) {
                notifiedPrayers.insert(key)
                show(LiveActivity(kind: .info, symbol: "moon.stars.fill", text: p.name, tint: .yellow), duration: 8)
                if Pref.bool("prayerSound", true) { NSSound(named: NSSound.Name("Glass"))?.play() }
                Haptics.tap(.levelChange)
            }
            if remind > 0 {
                let until = p.date.timeIntervalSince(nowD)
                let rkey = key + "r"
                if until > 0, until <= Double(remind) * 60, until > Double(remind) * 60 - 90, !notifiedPrayers.contains(rkey) {
                    notifiedPrayers.insert(rkey)
                    show(LiveActivity(kind: .info, symbol: "bell.fill", text: "\(p.name) \(remind) mnt", tint: .yellow), duration: 5)
                }
            }
        }
    }

    // MARK: Timer fokus selesai
    private func timerFinished(_ phase: FocusTimer.Phase) {
        let focusDone = phase == .focus
        show(LiveActivity(kind: .info, symbol: focusDone ? "cup.and.saucer.fill" : "timer",
                          text: focusDone ? "Istirahat!" : "Fokus lagi",
                          tint: focusDone ? .green : .orange), duration: 5)
        if Pref.bool("timerSound", true) {
            NSSound(named: NSSound.Name(Pref.string("timerSoundName", "Glass")))?.play()
        }
        Haptics.tap(.levelChange)
    }

    // MARK: Gestur scroll di notch
    func handleScroll(_ e: NSEvent) {
        guard Pref.bool("gestureEnabled", true) else { return }
        let natural: CGFloat = e.isDirectionInvertedFromDevice ? -1 : 1
        let invert: CGFloat = Pref.bool("gestureInvert", false) ? -1 : 1
        let dx = e.scrollingDeltaX * natural * invert
        let dy = e.scrollingDeltaY * natural * invert
        if e.phase == .began || e.phase == .mayBegin { swipeAccum = 0; swipeFired = false }

        if abs(dx) > abs(dy) {
            if Pref.bool("gestureSwipe", true), !swipeFired {
                swipeAccum += dx
                if abs(swipeAccum) > 70 {
                    swipeFired = true
                    media(swipeAccum > 0 ? "previous track" : "next track")
                    if Pref.bool("hapticGesture", true) { Haptics.tap(.levelChange) }
                }
            }
        } else if Pref.bool("gestureVolume", true) {
            SystemControls.adjustVolume(by: Float(dy) * Float(Pref.double("gestureSensitivity", 0.004)))
        }
        if e.phase == .ended || e.phase == .cancelled { swipeAccum = 0; swipeFired = false }
    }

    // MARK: Warna aksen dari artwork
    private func updateAccent() {
        if let art = artwork, let c = art.dominantColor() { accent = Color(nsColor: c) } else { accent = .green }
    }

    // MARK: Kosakata dari lirik
    func lookupWord(_ raw: String) {
        let w = WordLookup.clean(raw)
        guard w.count > 1 else { return }
        withAnimation { lookup = LookupState(word: w, loading: true, saved: vocab.contains(w)) }
        WordLookup.lookup(w) { [weak self] r in
            guard let self, self.lookup?.word == r.word else { return }
            self.lookup = LookupState(word: r.word, pos: r.pos, definition: r.definition, translation: r.translation,
                                      loading: false, saved: self.vocab.contains(r.word))
        }
    }

    func saveLookup() {
        guard let l = lookup, !l.saved else { return }
        vocab.add(SavedWord(word: l.word, translation: l.translation, definition: l.definition, pos: l.pos,
                            added: Date(), interval: 0, due: Date()))
        lookup?.saved = true
        Haptics.tap()
    }

    func closeLookup() { withAnimation { lookup = nil } }

    // MARK: Kontrol pemutar (seek, acak, tampilkan sumber)
    var canControlNative: Bool { browserTarget == nil && !mediaApp.isEmpty }

    func seek(to seconds: Double) {
        guard canControlNative else { return }
        let app = mediaApp
        browserQueue.async {
            _ = NSAppleScript(source: "tell application \"\(app)\" to set player position to \(Int(seconds))")?
                .executeAndReturnError(nil)
        }
        position = seconds
        positionStamp = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.refreshMedia() }
    }

    func toggleShuffle() {
        guard canControlNative else { return }
        let cmd = mediaApp == "Spotify" ? "set shuffling to not shuffling" : "set shuffle enabled to not shuffle enabled"
        let app = mediaApp
        browserQueue.async { _ = NSAppleScript(source: "tell application \"\(app)\" to \(cmd)")?.executeAndReturnError(nil) }
    }

    func showSource() {
        if browserTarget != nil { focusBrowserTab(); return }
        let ids = ["Spotify": "com.spotify.client", "Music": "com.apple.Music"]
        if let id = ids[mediaApp], let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            app.activate(options: [.activateIgnoringOtherApps])
        }
    }

    /// Dipanggil pemantau mouse supaya panel tidak menutup selama kursor masih di dalam.
    func keepOpen() { collapseWork?.cancel() }

    // MARK: Layar / notch (dipantau saat pengaturan berubah)
    var displayPrefsChanged: (() -> Void)?
    private var displaySignature = ""

    private func checkDisplayPrefs() {
        let sig = [Pref.string("displayChoice", "auto"), "\(Pref.bool("forceSimNotch", false))",
                   "\(Pref.bool("hideFromCapture", false))", "\(Pref.double("notchAdjustW", 0))",
                   "\(Pref.double("notchAdjustH", 0))"].joined(separator: "|")
        if sig != displaySignature {
            displaySignature = sig
            displayPrefsChanged?()
        }
    }

    // MARK: Sembunyikan saat bermain game
    private var gameCache: [String: Bool] = [:]
    private func frontmostIsGame() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier else { return false }
        if let c = gameCache[id] { return c }
        var isGame = false
        if let url = app.bundleURL,
           let cat = Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String {
            isGame = cat.contains("games")
        }
        gameCache[id] = isGame
        return isGame
    }

    // MARK: Words of Today
    @Published var wordOfDay: WordOfDay?
    private let synth = AVSpeechSynthesizer()

    private var wordLoading = false
    private var wordRetries = 0
    private var lastWordAttempt = Date.distantPast

    /// Memuat kata hari ini. Dicoba ulang otomatis (tiap 45 dtk, maks 6x) kalau definisi online belum bisa diambil.
    func refreshWord(force: Bool = false) {
        if let w = wordOfDay, w.date == WordOfDayService.dateKey(), w.definition != nil { return }
        if wordLoading { return }
        if !force && Date().timeIntervalSince(lastWordAttempt) < 15 { return }
        wordLoading = true
        lastWordAttempt = Date()
        WordOfDayService.load { [weak self] w in
            DispatchQueue.main.async {
                guard let self else { return }
                self.wordLoading = false
                self.wordOfDay = w
                if w.definition == nil, self.wordRetries < 6 {
                    self.wordRetries += 1
                    DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in self?.refreshWord() }
                } else if w.definition != nil {
                    self.wordRetries = 0
                }
            }
        }
    }

    func speakWord() {
        guard let w = wordOfDay?.word else { return }
        let u = AVSpeechUtterance(string: w)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        u.rate = 0.42
        synth.speak(u)
    }
}
