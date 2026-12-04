import AppKit
import ApplicationServices
import CoreAudio
import CoreGraphics

/// Menangkap tombol kecerahan & volume (F1/F2, F10–F12) lewat CGEventTap supaya HUD bawaan macOS
/// tidak muncul. NotchIsland lalu mengatur kecerahan/volume sendiri dan hanya menampilkan HUD di notch.
/// Butuh izin Aksesibilitas (Pengaturan Sistem > Privasi & Keamanan > Aksesibilitas).
final class MediaKeyInterceptor {
    static let shared = MediaKeyInterceptor()

    enum Key { case brightnessUp, brightnessDown, volumeUp, volumeDown, mute }

    /// Dipanggil di main thread setiap kali tombol ditangani. `fine` = Shift+Option (langkah 1/4).
    var onKey: ((Key, _ fine: Bool) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var retryTimer: Timer?

    var isRunning: Bool { tap != nil }
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Minta izin Aksesibilitas (memunculkan dialog macOS) bila belum diberikan.
    static func requestPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Mulai menangkap tombol. Kalau izin belum ada, coba lagi tiap 2 detik sampai diizinkan.
    func start() {
        guard Pref.bool("replaceSystemHUD", true) else { stop(); return }
        if tap != nil { return }
        if installTap() { retryTimer?.invalidate(); retryTimer = nil; return }
        if retryTimer == nil {
            retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                guard let self else { return }
                if !Pref.bool("replaceSystemHUD", true) { self.retryTimer?.invalidate(); self.retryTimer = nil; return }
                if self.installTap() { self.retryTimer?.invalidate(); self.retryTimer = nil }
            }
        }
    }

    func stop() {
        retryTimer?.invalidate(); retryTimer = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil
    }

    private func installTap() -> Bool {
        guard AXIsProcessTrusted() else { return false }
        // NSSystemDefined = 14, keyDown = 10, keyUp = 11
        let mask: CGEventMask = (1 << 14) | (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: mediaKeyCallback,
                                        userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        tap = t; source = src
        return true
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // macOS mematikan tap kalau terlalu lama / input pengguna; nyalakan lagi
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        let flags = event.flags
        let fine = flags.contains(.maskShift) && flags.contains(.maskAlternate)

        // Tombol media "system defined" (subtype 8)
        if type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 {
            let code = (ns.data1 & 0xFFFF0000) >> 16
            let state = (ns.data1 & 0xFF00) >> 8   // 0x0A = down, 0x0B = up
            let key: Key?
            switch code {
            case 0: key = .volumeUp          // NX_KEYTYPE_SOUND_UP
            case 1: key = .volumeDown        // NX_KEYTYPE_SOUND_DOWN
            case 2: key = .brightnessUp      // NX_KEYTYPE_BRIGHTNESS_UP
            case 3: key = .brightnessDown    // NX_KEYTYPE_BRIGHTNESS_DOWN
            case 7: key = .mute              // NX_KEYTYPE_MUTE
            default: key = nil
            }
            guard let key, supports(key) else { return Unmanaged.passUnretained(event) }
            if state == 0x0A { dispatch(key, fine) }
            return nil   // telan event => HUD bawaan macOS tidak muncul
        }

        // Beberapa keyboard (Apple Silicon / eksternal) mengirim kecerahan sebagai keyDown 144/145
        if type == .keyDown || type == .keyUp {
            let kc = event.getIntegerValueField(.keyboardEventKeycode)
            let key: Key? = kc == 144 ? .brightnessUp : kc == 145 ? .brightnessDown : nil
            guard let key, supports(key) else { return Unmanaged.passUnretained(event) }
            if type == .keyDown { dispatch(key, fine) }
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    /// Hanya tangkap kecerahan kalau kita benar-benar bisa mengaturnya (mis. layar bawaan);
    /// kalau tidak, biarkan macOS yang menangani supaya tombolnya tetap berfungsi.
    private func supports(_ key: Key) -> Bool {
        switch key {
        case .brightnessUp, .brightnessDown: return SystemControls.canSetBrightness
        case .volumeUp, .volumeDown, .mute: return SystemControls.volume() != nil
        }
    }

    private func dispatch(_ key: Key, _ fine: Bool) {
        DispatchQueue.main.async { [weak self] in self?.onKey?(key, fine) }
    }
}

private func mediaKeyCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let me = Unmanaged<MediaKeyInterceptor>.fromOpaque(userInfo).takeUnretainedValue()
    return me.handle(type: type, event: event)
}
