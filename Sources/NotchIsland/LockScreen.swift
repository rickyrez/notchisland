import AppKit
import SwiftUI
import Combine

// MARK: - Widget musik bergaya layar kunci

struct LockScreenPlayerView: View {
    @ObservedObject var model: NotchModel
    @State private var volume: Double = Double(SystemControls.volume() ?? 0.5)
    @State private var outputSymbol = LockScreenPlayerView.outputSymbol()
    @State private var scrubbing: Double?
    private let poll = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            header
            progress.padding(.top, 18)
            controls.padding(.top, 14)
            volumeRow.padding(.top, 14)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 18)
        .frame(width: LockScreenController.size.width, height: LockScreenController.size.height)
        // tanpa blur: hanya lapisan gelap tipis agar wallpaper tetap terlihat jelas
        .background(
            RoundedRectangle(cornerRadius: LockScreenController.corner, style: .continuous)
                .fill(Color.black.opacity(0.18))
        )
        .overlay(
            RoundedRectangle(cornerRadius: LockScreenController.corner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.55), radius: 2.5, y: 0.5)
        .environment(\.colorScheme, .dark)
        .onReceive(poll) { _ in
            if let v = SystemControls.volume() { volume = Double(SystemControls.isMuted() ? 0 : v) }
            outputSymbol = Self.outputSymbol()
        }
    }

    // Artwork + judul + artis + gelombang
    private var header: some View {
        HStack(spacing: 14) {
            Group {
                if let art = model.artwork {
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        Color.white.opacity(0.12)
                        Image(systemName: "music.note").font(.system(size: 22)).foregroundColor(.gray)
                    }
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                MarqueeText(text: model.trackTitle.isEmpty ? "Tidak ada yang diputar" : model.trackTitle,
                            font: .system(size: 15, weight: .semibold), color: .white)
                    .frame(height: 20)
                Text(model.trackArtist)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            WaveBars(active: model.isPlaying).frame(width: 24, height: 14)
        }
    }

    // Bar progres + waktu
    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let dur = max(model.trackDuration, 0)
            let pos = scrubbing ?? min(model.playbackTime(), dur > 0 ? dur : .infinity)
            HStack(spacing: 10) {
                Text(Self.time(pos))
                    .frame(width: 34, alignment: .leading)
                GeometryReader { g in
                    let f = dur > 0 ? CGFloat(pos / dur) : 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule().fill(Color.white.opacity(0.55)).frame(width: max(0, min(1, f)) * g.size.width)
                    }
                    .frame(height: 6)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            guard dur > 0, model.canControlNative else { return }
                            scrubbing = Double(max(0, min(1, v.location.x / g.size.width))) * dur
                        }
                        .onEnded { _ in
                            if let s = scrubbing { model.seek(to: s) }
                            scrubbing = nil
                        })
                }
                .frame(height: 14)
                Text("-" + Self.time(max(0, dur - pos)))
                    .frame(width: 40, alignment: .trailing)
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundColor(.white.opacity(0.45))
        }
    }

    // Acak, mundur 15, play/pause, maju 15, output
    private var controls: some View {
        HStack {
            iconButton("shuffle", 18, color: .white.opacity(model.canControlNative ? 0.45 : 0.2)) {
                model.toggleShuffle()
            }
            Spacer()
            iconButton("gobackward.15", 24) { skip(-15) }
            Spacer()
            iconButton(model.isPlaying ? "pause.fill" : "play.fill", 34) { model.media("playpause") }
            Spacer()
            iconButton("goforward.15", 24) { skip(15) }
            Spacer()
            iconButton(outputSymbol, 20, color: .white.opacity(0.45)) { }
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 4)
    }

    private var volumeRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill").font(.system(size: 12))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.18))
                    Capsule().fill(Color.white.opacity(0.55)).frame(width: CGFloat(volume) * g.size.width)
                }
                .frame(height: 6)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let nv = max(0, min(1, v.location.x / g.size.width))
                    volume = Double(nv)
                    if SystemControls.isMuted() { SystemControls.setMuted(false) }
                    SystemControls.setVolume(Float(nv))
                })
            }
            .frame(height: 14)
            Image(systemName: "speaker.wave.2.fill").font(.system(size: 12))
        }
        .foregroundColor(.white.opacity(0.45))
    }

    private func iconButton(_ symbol: String, _ size: CGFloat, color: Color = .white,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(color)
                .frame(width: 44, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func skip(_ delta: Double) {
        if model.canControlNative {
            let target = max(0, model.playbackTime() + delta)
            model.seek(to: model.trackDuration > 0 ? min(target, model.trackDuration - 1) : target)
        } else {
            model.media(delta < 0 ? "previous track" : "next track")
        }
    }

    static func time(_ t: Double) -> String {
        guard t.isFinite, t >= 0 else { return "0:00" }
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func outputSymbol() -> String {
        guard let id = AudioDevices.defaultOutput(), let n = AudioDevices.name(id)?.lowercased() else {
            return "laptopcomputer"
        }
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("headphone") || n.contains("buds") || n.contains("beats") { return "headphones" }
        if n.contains("display") || n.contains("hdmi") || n.contains("tv") { return "tv" }
        if n.contains("speaker") && !n.contains("macbook") { return "hifispeaker.fill" }
        return "laptopcomputer"
    }
}

/// Bar gelombang kecil di kanan atas (bergerak saat musik diputar)
private struct WaveBars: View {
    var active: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: !active)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<5, id: \.self) { i in
                    let base: [Double] = [0.9, 1.0, 0.75, 0.55, 0.3]
                    let h = active ? 0.3 + 0.7 * abs(sin(t * (2.2 + Double(i) * 0.7) + Double(i))) : base[i]
                    Capsule().fill(Color.white.opacity(0.45))
                        .frame(width: 2.5, height: max(3, 14 * h))
                }
            }
        }
    }
}

/// Teks yang bergulir pelan kalau terlalu panjang (seperti judul di layar kunci)
private struct MarqueeText: View {
    var text: String
    var font: Font
    var color: Color
    @State private var textWidth: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            let overflow = textWidth > g.size.width
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !overflow)) { ctx in
                let gap: CGFloat = 40
                let cycle = textWidth + gap
                let speed: CGFloat = 30
                let t = CGFloat(ctx.date.timeIntervalSinceReferenceDate)
                // jeda 2 detik di awal setiap putaran
                let period = cycle / speed + 2
                let local = t.truncatingRemainder(dividingBy: period)
                let offset = overflow ? -max(0, local - 2) * speed : 0
                HStack(spacing: gap) {
                    label
                    if overflow { label }
                }
                .offset(x: offset)
                .frame(width: g.size.width, alignment: .leading)
            }
            .clipped()
            .mask(
                LinearGradient(stops: [.init(color: overflow ? .clear : .black, location: 0),
                                       .init(color: .black, location: 0.06),
                                       .init(color: .black, location: 0.92),
                                       .init(color: overflow ? .clear : .black, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            )
        }
        .background(label.fixedSize().hidden().background(GeometryReader { p in
            Color.clear.onAppear { textWidth = p.size.width }
                .onChange(of: text) { _ in DispatchQueue.main.async { textWidth = p.size.width } }
        }))
    }

    private var label: some View {
        Text(text).font(font).foregroundColor(color).lineLimit(1).fixedSize()
    }
}

// MARK: - Menampilkan widget di layar kunci macOS

/// Memakai API privat SkyLight untuk menaruh jendela di "space" khusus dengan level di atas
/// layar kunci (teknik yang sama dengan aplikasi notch lain). Hanya untuk pemakaian pribadi.
private enum SkyLight {
    // CGSConnectionID = Int32, CGSSpaceID = UInt64
    private typealias MainConnFn = @convention(c) () -> Int32
    private typealias SpaceCreateFn = @convention(c) (Int32, Int32, Int32) -> UInt64
    private typealias SetLevelFn = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias ShowSpacesFn = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindowsFn = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    private static func sym<T>(_ name: String, _ t: T.Type) -> T? {
        guard let h = handle, let s = dlsym(h, name) else { return nil }
        return unsafeBitCast(s, to: t)
    }

    private static let connection: Int32? = sym("SLSMainConnectionID", MainConnFn.self).map { $0() }

    private static let space: UInt64? = {
        guard let c = connection,
              let create = sym("SLSSpaceCreate", SpaceCreateFn.self),
              let level = sym("SLSSpaceSetAbsoluteLevel", SetLevelFn.self),
              let show = sym("SLSShowSpaces", ShowSpacesFn.self) else { return nil }
        let s = create(c, 1, 0)
        guard s != 0 else { return nil }
        _ = level(c, s, 400)                       // di atas layar kunci
        _ = show(c, [NSNumber(value: s)] as CFArray)
        return s
    }()

    /// Pindahkan jendela ke space di atas layar kunci. false = API tidak tersedia.
    @discardableResult
    static func delegate(_ window: NSWindow) -> Bool {
        guard let c = connection, let s = space,
              let add = sym("SLSSpaceAddWindowsAndRemoveFromSpaces", AddWindowsFn.self) else { return false }
        _ = add(c, s, [NSNumber(value: window.windowNumber)] as CFArray, 7)
        return true
    }
}

private final class LockScreenPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class LockScreenController {
    static let size = CGSize(width: 345, height: 196)
    static let corner: CGFloat = 34

    private let model: NotchModel
    private var window: LockScreenPanel?
    private var locked = false
    private var previewing = false
    private var visible = false
    private var cancellables = Set<AnyCancellable>()

    var enabled: Bool { Pref.bool("lockScreenPlayer", true) }

    init(model: NotchModel) {
        self.model = model
        // Jendela dibuat & dipindah ke space layar kunci sejak awal (selagi belum terkunci),
        // lalu hanya ditampilkan / disembunyikan lewat alpha.
        makeWindow()

        let c = DistributedNotificationCenter.default()
        c.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = true
            self?.model.refreshMedia()
            self?.update()
        }
        c.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = false
            self?.update()
        }
        model.$hasTrack.removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.update() } }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reposition() }
            .store(in: &cancellables)
    }

    private func update() {
        let want = (locked || previewing) && enabled && model.hasTrack
        want ? show() : hide()
    }

    /// Pratinjau dari Pengaturan (tanpa mengunci layar)
    func preview() {
        previewing = true
        update()
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            self?.previewing = false
            self?.update()
        }
    }

    private func frame(on screen: NSScreen) -> NSRect {
        let s = Self.size
        let f = screen.frame
        let y: CGFloat
        if Pref.string("lockScreenPosition", "aboveUser") == "top" {
            y = f.maxY - f.height * 0.36 - s.height          // di bawah jam
        } else {
            y = f.minY + f.height * 0.215                     // tepat di atas foto profil pengguna
        }
        return NSRect(x: f.midX - s.width / 2, y: y, width: s.width, height: s.height)
    }

    private func makeWindow() {
        let screen = NotchController.targetScreen()
        let w = LockScreenPanel(contentRect: frame(on: screen), styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.level = .screenSaver
        w.canBecomeVisibleWithoutLogin = true
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        w.ignoresMouseEvents = true
        w.alphaValue = 0
        let host = NSHostingView(rootView: LockScreenPlayerView(model: model))
        host.frame = NSRect(origin: .zero, size: Self.size)
        w.contentView = host                       // tanpa kaca/blur
        w.hasShadow = false
        w.orderFrontRegardless()
        SkyLight.delegate(w)
        window = w
    }

    private func reposition() {
        window?.setFrame(frame(on: NotchController.targetScreen()), display: true)
    }

    private func show() {
        guard let w = window else { return }
        reposition()
        w.orderFrontRegardless()
        w.ignoresMouseEvents = false
        guard !visible else { return }
        visible = true
        NSAnimationContext.runAnimationGroup { $0.duration = 0.35; w.animator().alphaValue = 1 }
    }

    private func hide() {
        guard let w = window, visible else { return }
        visible = false
        w.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; w.animator().alphaValue = 0 }
    }
}
