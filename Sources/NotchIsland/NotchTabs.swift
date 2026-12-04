import SwiftUI
import AppKit
import CoreAudio

// MARK: - Daftar tab panel expanded
enum NotchTab: String, CaseIterable, Identifiable {
    case home, words, system, focus, prayer, vocab, mirror
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .words: return "character.book.closed.fill"
        case .system: return "cpu"
        case .focus: return "timer"
        case .prayer: return "moon.stars.fill"
        case .vocab: return "rectangle.stack.fill"
        case .mirror: return "camera.fill"
        }
    }
    var title: String {
        switch self {
        case .home: return "Beranda"
        case .words: return "Words of Today"
        case .system: return "Sistem"
        case .focus: return "Fokus / Pomodoro"
        case .prayer: return "Jadwal sholat"
        case .vocab: return "Kosakata"
        case .mirror: return "Cermin kamera"
        }
    }
    var prefKey: String { "tab_" + rawValue }
    var defaultEnabled: Bool { self != .mirror }
    var isEnabled: Bool { self == .home || Pref.bool(prefKey, defaultEnabled) }
    static var enabled: [NotchTab] { allCases.filter { $0.isEnabled } }
}

// MARK: - Format
enum Fmt {
    static func speed(_ bytesPerSec: Double) -> String {
        let bits = Pref.string("statNetUnit", "bytes") == "bits"
        var x = bits ? bytesPerSec * 8 : bytesPerSec
        let units = bits ? ["bps", "Kbps", "Mbps", "Gbps"] : ["B/s", "KB/s", "MB/s", "GB/s"]
        var i = 0
        while x >= 1000 && i < units.count - 1 { x /= 1000; i += 1 }
        let num = (x >= 100 || i == 0) ? String(format: "%.0f", x) : String(format: "%.1f", x)
        return num + " " + units[i]
    }

    static func mmss(_ t: Double) -> String {
        let s = Int(ceil(max(0, t)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Cincin timer kecil (untuk pill)
struct TimerRing: View {
    let progress: Double
    let color: Color
    var size: CGFloat = 18
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.2), lineWidth: 2.2)
            Circle().trim(from: 0, to: CGFloat(progress))
                .stroke(color, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

struct PrivacyDot: View {
    let color: Color
    let on: Bool
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: color.opacity(0.9), radius: 3)
            .opacity(on ? 1 : 0)
    }
}

// MARK: - Tab Sistem
struct SystemTab: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        let s = model.stats
        VStack(spacing: 4) {
            if Pref.bool("statCPU", true) {
                bar("cpu", "CPU", String(format: "%.0f%%", s.cpu * 100), s.cpu)
            }
            if Pref.bool("statRAM", true) {
                bar("memorychip", "RAM",
                    String(format: "%.1f / %.0f GB", s.ramUsed / 1_073_741_824, s.ramTotal / 1_073_741_824),
                    s.ramTotal > 0 ? s.ramUsed / s.ramTotal : 0)
            }
            if Pref.bool("statNet", true) {
                line("arrow.up.arrow.down", "Jaringan", "\u{2193} \(Fmt.speed(s.rxSpeed))   \u{2191} \(Fmt.speed(s.txSpeed))")
            }
            if Pref.bool("statBattery", true) {
                line("thermometer.medium", "Baterai", batteryText(s))
            }
        }
        .padding(.horizontal, 20)
    }

    private func batteryText(_ s: SystemStats.Snapshot) -> String {
        var parts: [String] = []
        if let t = s.batteryTemp { parts.append(String(format: "%.1f\u{00B0}C", t)) }
        if let c = s.batteryCycles { parts.append("\(c) siklus") }
        return parts.isEmpty ? "\u{2013}" : parts.joined(separator: " \u{00B7} ")
    }

    private func color(_ f: Double) -> Color { f < 0.6 ? .green : (f < 0.85 ? .orange : .red) }

    private func bar(_ symbol: String, _ title: String, _ value: String, _ f: Double) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(AppFont.sf(11)).foregroundColor(.gray).frame(width: 16)
                Text(title).font(AppFont.sf(11)).foregroundColor(.gray)
                Spacer()
                Text(value).font(AppFont.sf(11, .semibold)).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule().fill(color(f)).frame(width: g.size.width * CGFloat(min(1, max(0, f))))
                }
            }
            .frame(height: 4)
        }
        .frame(height: 28)
    }

    private func line(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(AppFont.sf(11)).foregroundColor(.gray).frame(width: 16)
            Text(title).font(AppFont.sf(11)).foregroundColor(.gray)
            Spacer()
            Text(value).font(AppFont.sf(11, .semibold)).monospacedDigit()
        }
        .frame(height: 28)
    }
}

// MARK: - Tab Fokus / Pomodoro
struct FocusTab: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        let f = model.focus
        let color: Color = f.phase == .focus ? .orange : .green
        HStack(spacing: 20) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.14), lineWidth: 6)
                Circle().trim(from: 0, to: CGFloat(f.progress))
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(Fmt.mmss(f.remaining))
                    .font(AppFont.sf(19, .bold))
                    .monospacedDigit()
            }
            .frame(width: 84, height: 84)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.phase.title).font(AppFont.sf(14, .semibold))
                    Text(f.sessionLabel).font(AppFont.sf(10.5)).foregroundColor(.gray)
                }
                HStack(spacing: 10) {
                    circle(f.running ? "pause.fill" : "play.fill") { f.toggle() }
                    circle("arrow.counterclockwise", 12) { f.reset() }
                    circle("forward.end.fill", 12) { f.skip() }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26)
    }

    private func circle(_ symbol: String, _ size: CGFloat = 14, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(AppFont.sf(size, .semibold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.white.opacity(0.13)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Tab Jadwal sholat
struct PrayerTab: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        let fmt = DateFormatter()
        let _ = { fmt.dateFormat = "HH:mm"; fmt.timeZone = PrayerSettings.currentLocation().tz }()
        VStack(spacing: 2) {
            HStack {
                Text(model.prayerCity).font(AppFont.sf(11, .semibold))
                Spacer()
                if let n = model.prayerNext {
                    Text("\(n.name) \(countdown(n.date))")
                        .font(AppFont.sf(11, .medium))
                        .foregroundColor(model.accentColor)
                }
            }
            .frame(height: 16)
            ForEach(model.prayerList) { p in
                let isNext = p.id == model.prayerNext?.id
                HStack {
                    Text(p.name)
                    Spacer()
                    Text(fmt.string(from: p.date)).monospacedDigit()
                }
                .font(AppFont.sf(11, isNext ? .bold : .regular))
                .foregroundColor(isNext ? model.accentColor : (p.id == "terbit" ? .gray : .white))
                .frame(height: 17)
            }
        }
        .padding(.horizontal, 22)
    }

    private func countdown(_ d: Date) -> String {
        let s = Int(d.timeIntervalSince(model.now))
        if s <= 0 { return "sekarang" }
        let h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "dalam \(h) j \(m) m" : "dalam \(max(1, m)) m"
    }
}

// MARK: - Tab Kosakata (kartu ulasan)
struct VocabTab: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var store: VocabStore
    @State private var revealed = false

    var body: some View {
        let due = store.due
        let goal = max(1, Pref.int("vocabGoal", 10))
        VStack(spacing: 6) {
            HStack {
                Text("Kosakata").font(AppFont.sf(11, .semibold))
                Text("\(store.words.count) kata").font(AppFont.sf(11)).foregroundColor(.gray)
                Spacer()
                if Pref.bool("vocabShowStreak", true) {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                        Text("\(store.streak) hari")
                    }
                    .font(AppFont.sf(11, .semibold))
                    .foregroundColor(.orange)
                }
            }
            .frame(height: 16)

            Group {
                if store.words.isEmpty {
                    Text("Ketuk kata di lirik (tab Beranda) untuk menyimpannya.")
                        .font(AppFont.sf(10.5)).foregroundColor(.gray).multilineTextAlignment(.center)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                } else if let w = due.first {
                    card(w)
                } else {
                    Text("Semua kartu hari ini sudah diulas.")
                        .font(AppFont.sf(12, .medium)).foregroundColor(.green)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: store.words.isEmpty ? 26 : 78)

            HStack(spacing: 8) {
                Text("Hari ini \(store.reviewedToday)/\(goal)").font(AppFont.sf(10)).foregroundColor(.gray)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(model.accentColor)
                            .frame(width: g.size.width * CGFloat(min(1, Double(store.reviewedToday) / Double(goal))))
                    }
                }
                .frame(height: 4)
            }
            .frame(height: 12)
        }
        .padding(.horizontal, 16)
    }

    private func card(_ w: SavedWord) -> some View {
        VStack(spacing: 4) {
            Text(w.word).font(AppFont.sf(20, .bold))
            if revealed {
                Text(w.translation ?? "\u{2013}").font(AppFont.sf(12, .medium)).foregroundColor(.orange)
                Text(w.definition ?? "").font(AppFont.sf(10)).foregroundColor(.gray)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if revealed {
                    pill("Belum hafal", .red) { store.review(w.word, known: false); revealed = false }
                    pill("Hafal", .green) { store.review(w.word, known: true); revealed = false }
                } else {
                    pill("Tampilkan arti", .white) { revealed = true }
                }
            }
        }
    }

    private func pill(_ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(AppFont.sf(11, .semibold))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(color.opacity(0.22)))
                .foregroundColor(color == .white ? .white : color)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Tab Cermin kamera
struct MirrorTab: View {
    @ObservedObject var camera: CameraMirror

    var body: some View {
        Group {
            if camera.authorized == false {
                VStack(spacing: 8) {
                    Text("Izin kamera dibutuhkan.").font(AppFont.sf(12)).foregroundColor(.gray)
                    Button("Buka Pengaturan Kamera") {
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                            NSWorkspace.shared.open(u)
                        }
                    }
                }
            } else {
                CameraPreview(session: camera.session, mirrored: Pref.bool("mirrorFlip", true))
                    .frame(width: 232, height: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
    }
}

// MARK: - Kartu arti kata (dari lirik)
struct LookupCard: View {
    @ObservedObject var model: NotchModel
    let lk: LookupState

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(lk.word).font(AppFont.sf(13, .bold))
                if let p = lk.pos {
                    Text(p).font(AppFont.sf(9, .semibold))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                Spacer()
                Button { model.saveLookup() } label: {
                    HStack(spacing: 3) {
                        Image(systemName: lk.saved ? "checkmark" : "plus")
                        Text(lk.saved ? "Tersimpan" : "Simpan")
                    }
                    .font(AppFont.sf(10, .semibold))
                    .foregroundColor(lk.saved ? .green : model.accentColor)
                }
                .buttonStyle(.plain)
                .disabled(lk.saved || lk.loading)
                Button { model.closeLookup() } label: {
                    Image(systemName: "xmark").font(AppFont.sf(10, .bold)).foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            }
            if lk.loading {
                ProgressView().controlSize(.small)
            } else {
                if let t = lk.translation {
                    Text(t).font(AppFont.sf(11, .medium)).foregroundColor(.orange).lineLimit(1)
                }
                Text(lk.definition ?? "Arti tidak ditemukan.")
                    .font(AppFont.sf(10)).foregroundColor(.gray).lineLimit(2)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 66, maxHeight: 66, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.08)))
    }
}

// MARK: - Pengalih output audio
final class AudioMenuTarget: NSObject {
    static let shared = AudioMenuTarget()
    @objc func pick(_ item: NSMenuItem) { AudioDevices.setDefaultOutput(AudioDeviceID(item.tag)) }
}

struct AudioOutputButton: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        Button { showMenu() } label: {
            Image(systemName: "headphones")
                .font(AppFont.sf(10, .semibold))
                .foregroundColor(.gray)
                .frame(width: 28, height: 20)
        }
        .buttonStyle(.plain)
        .help("Pilih output audio")
    }

    private func showMenu() {
        let menu = NSMenu()
        let current = AudioDevices.defaultOutput()
        for d in AudioDevices.outputs() {
            let item = NSMenuItem(title: d.name, action: #selector(AudioMenuTarget.pick(_:)), keyEquivalent: "")
            item.target = AudioMenuTarget.shared
            item.tag = Int(d.id)
            item.state = (d.id == current) ? .on : .off
            menu.addItem(item)
        }
        model.suppressCollapse = true               // jangan menutup panel selama menu terbuka
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        model.suppressCollapse = false
        if !model.pointerInside() { model.setHover(false) }
    }
}

// MARK: - Ikon kalender kecil (tanggal hari ini)
struct CalendarTile: View {
    var size: CGFloat = 18
    var body: some View {
        let day = Calendar.current.component(.day, from: Date())
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(Color.white)
            VStack(spacing: 0) {
                Rectangle().fill(Color.red).frame(height: size * 0.3)
                Text("\(day)")
                    .font(AppFont.sf(size * 0.5, .bold))
                    .foregroundColor(.black)
                    .frame(maxHeight: .infinity)
            }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
        }
        .frame(width: size, height: size)
    }
}
