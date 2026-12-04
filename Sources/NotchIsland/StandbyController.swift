import AppKit
import SwiftUI

/// 1) Jendela Standby layar penuh (liquid glass) saat Mac diam & musik diputar, atau lewat menu.
/// 2) Menyiarkan status musik (lewat notifikasi terdistribusi) ke screen saver "NotchIsland Standby".
final class StandbyController {
    let state = StandbyState()
    private let model: NotchModel
    private var window: NSWindow?
    private var timer: Timer?
    private var shownAt = Date.distantPast
    private(set) var isShown = false

    /// Detik diam sebelum Standby otomatis muncul (0 = mati). Bawaan 120 detik.
    var autoSeconds: Double {
        get { UserDefaults.standard.object(forKey: "standbyAutoSeconds") as? Double ?? 120 }
        set { UserDefaults.standard.set(newValue, forKey: "standbyAutoSeconds") }
    }

    // ---- siaran ke screen saver ----
    private var saverActive = false
    private var lastKey = ""
    private var lastLyric = ""
    private var lastArtKey = ""
    private var lastPlaying = false
    private var lastBeat = Date.distantPast

    init(model: NotchModel) {
        self.model = model
        let c = DistributedNotificationCenter.default()
        let activate: (Notification) -> Void = { [weak self] _ in
            self?.saverActive = true
            self?.broadcast(force: true)
        }
        let deactivate: (Notification) -> Void = { [weak self] _ in self?.saverActive = false }
        c.addObserver(forName: Notification.Name("com.notchisland.standby.request"), object: nil, queue: .main, using: activate)
        c.addObserver(forName: Notification.Name("com.apple.screensaver.didstart"), object: nil, queue: .main, using: activate)
        c.addObserver(forName: Notification.Name("com.apple.screensaver.didstop"), object: nil, queue: .main, using: deactivate)
        c.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main, using: deactivate)

        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
    }

    // MARK: Loop
    private func tick() {
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                                                           eventType: CGEventType(rawValue: ~0)!)
        if isShown {
            syncState()
            // gerakan mouse / tombol apa pun menutup Standby
            if idle < 0.8 && Date().timeIntervalSince(shownAt) > 1.5 { hide() }
        } else if autoSeconds > 0, idle >= autoSeconds, model.hasTrack, model.isPlaying {
            show()
        }
        broadcast(force: false)
    }

    // MARK: Jendela Standby
    func toggle() { isShown ? hide() : show() }

    func show() {
        guard !isShown else { return }
        syncState()
        let screen = NotchController.targetScreen()
        let w = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.level = .screenSaver
        w.backgroundColor = .black
        w.isOpaque = true
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let host = NSHostingView(rootView: StandbyView(state: state))
        host.frame = NSRect(origin: .zero, size: screen.frame.size)
        w.contentView = host
        w.setFrame(screen.frame, display: true)
        w.alphaValue = 0
        w.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.7
            w.animator().alphaValue = 1
        }
        window = w
        isShown = true
        shownAt = Date()
    }

    func hide() {
        guard isShown, let w = window else { return }
        isShown = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.4
            w.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            w.orderOut(nil)
            if self?.window === w { self?.window = nil }
        })
    }

    private func syncState() {
        if state.title != model.trackTitle { state.title = model.trackTitle }
        if state.artist != model.trackArtist { state.artist = model.trackArtist }
        if state.isPlaying != model.isPlaying { state.isPlaying = model.isPlaying }
        if state.hasTrack != model.hasTrack { state.hasTrack = model.hasTrack }
        if state.artwork !== model.artwork { state.artwork = model.artwork }
        let lyric = model.currentLyricText ?? ""
        if state.lyric != lyric { state.lyric = lyric }
        let next = model.nextLyricText ?? ""
        if state.nextLyric != next { state.nextLyric = next }
        if state.sourceName != model.sourceName { state.sourceName = model.sourceName }
        state.position = model.position
        state.stamp = model.positionStamp
        state.duration = model.trackDuration
    }

    // MARK: Siaran ke screen saver
    private func broadcast(force: Bool) {
        guard saverActive else { return }
        let key = model.trackKey
        let lyric = model.currentLyricText ?? ""
        let changed = force || key != lastKey || lyric != lastLyric || model.isPlaying != lastPlaying
        guard changed || Date().timeIntervalSince(lastBeat) >= 4 else { return }

        let info: [String: Any] = [
            "title": model.trackTitle,
            "artist": model.trackArtist,
            "playing": model.isPlaying,
            "position": model.playbackTime(),
            "duration": model.trackDuration,
            "lyric": lyric,
            "next": model.nextLyricText ?? "",
            "source": model.sourceName,
            "key": key
        ]
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.notchisland.standby.state"), object: nil, userInfo: info, deliverImmediately: true)

        // artwork dikirim terpisah & hanya saat lagu berganti (ukuran kecil)
        if let art = model.artwork, force || lastArtKey != key, let data = Self.jpeg(art) {
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name("com.notchisland.standby.artwork"), object: nil,
                userInfo: ["key": key, "jpeg": data], deliverImmediately: true)
            lastArtKey = key
        }
        lastKey = key; lastLyric = lyric; lastPlaying = model.isPlaying; lastBeat = Date()
    }

    private static func jpeg(_ image: NSImage, maxSide: CGFloat = 320) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(size.width, size.height))
        let w = max(1, Int(size.width * scale)), h = max(1, Int(size.height * scale))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: w, height: h), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
}
