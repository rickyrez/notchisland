import AppKit
import SwiftUI
import Combine

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class HoverHostingView<Content: View>: NSHostingView<Content> {
    var onHover: ((Bool) -> Void)?
    var onScroll: ((NSEvent) -> Void)?
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = area { removeTrackingArea(a) }
        let a = NSTrackingArea(rect: .zero,
                               options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(a)
        area = a
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) { onScroll?(event) }
}

final class NotchController {
    let model = NotchModel()
    private var panel: NotchPanel!
    private var bag = Set<AnyCancellable>()
    private var shrinkWork: DispatchWorkItem?

    init() {
        model.updateMetrics(for: Self.targetScreen())

        panel = NotchPanel(contentRect: .zero,
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let host = HoverHostingView(rootView: NotchView(model: model))
        host.onHover = { [weak self] inside in
            guard let self else { return }
            // area lirik transparan di bawah notch tidak membuka panel
            if inside && !self.model.isExpanded && self.model.floatingLyricsVisible
                && !self.triggerRect().contains(NSEvent.mouseLocation) { return }
            self.model.setHover(inside)
        }
        host.onScroll = { [weak self] e in self?.model.handleScroll(e) }
        panel.contentView = host

        applyFrame(model.windowSize)
        panel.orderFrontRegardless()

        // Ukuran jendela mengikuti state (expanded / live activity / collapsed)
        model.objectWillChange
            .receive(on: DispatchQueue.main)
            .map { [weak self] _ in self?.model.windowSize ?? .zero }
            .removeDuplicates()
            .sink { [weak self] _ in self?.syncFrame() }
            .store(in: &bag)

        model.displayPrefsChanged = { [weak self] in
            self?.repositionForScreen()
            self?.panel.sharingType = Pref.bool("hideFromCapture", false) ? .none : .readOnly
        }
        panel.sharingType = Pref.bool("hideFromCapture", false) ? .none : .readOnly
        installMouseMonitors()
        model.pointerInside = { [weak self] in self?.panel.frame.contains(NSEvent.mouseLocation) ?? false }
        // aturan sembunyi: pill tidak menangkap klik saat disembunyikan
        model.$hiddenByRule
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hidden in self?.panel.ignoresMouseEvents = hidden }
            .store(in: &bag)

        model.start()
    }

    static func targetScreen() -> NSScreen {
        let choice = Pref.string("displayChoice", "auto")
        let screens = NSScreen.screens
        if choice == "main", let s = screens.first { return s }
        if choice.hasPrefix("name:"), let s = screens.first(where: { $0.localizedName == String(choice.dropFirst(5)) }) { return s }
        return screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? screens[0]
    }

    // MARK: Pemantau mouse: kursor di area kamera/notch langsung membuka panel (seperti Alcove)
    private var monitors: [Any] = []

    private func installMouseMonitors() {
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged],
                                                     handler: { [weak self] _ in self?.checkPointer() }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved],
                                                    handler: { [weak self] e in self?.checkPointer(); return e }) {
            monitors.append(l)
        }
    }

    /// Area pemicu = notch fisik + toleransi kecil di kiri-kanan-bawah
    private func triggerRect() -> NSRect {
        let s = Self.targetScreen()
        let w = model.notchWidth + 16, h = model.notchHeight + 4
        return NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h)
    }

    private func checkPointer() {
        guard !model.hiddenByRule else { return }
        let p = NSEvent.mouseLocation
        if model.isExpanded {
            if panel.frame.insetBy(dx: -8, dy: -8).contains(p) || model.suppressCollapse { model.keepOpen() }
            else { model.setHover(false) }
        } else if triggerRect().contains(p) {
            model.setHover(true)
        }
    }

    func repositionForScreen() {
        model.updateMetrics(for: Self.targetScreen())
        applyFrame(model.windowSize)
    }

    private func syncFrame() {
        shrinkWork?.cancel()
        let target = model.windowSize
        let cur = panel.frame.size
        if target.width >= cur.width && target.height >= cur.height {
            applyFrame(target)          // membesar: langsung
        } else {
            let w = DispatchWorkItem { [weak self] in    // mengecil: tunggu animasi pegas benar-benar selesai
                guard let self else { return }
                self.applyFrame(self.model.windowSize)
            }
            shrinkWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + NotchAnim.settle, execute: w)
        }
    }

    private func applyFrame(_ size: CGSize) {
        let screen = Self.targetScreen()
        let f = NSRect(x: screen.frame.midX - size.width / 2,
                       y: screen.frame.maxY - size.height,
                       width: size.width, height: size.height)
        panel.setFrame(f, display: true)
    }
}
