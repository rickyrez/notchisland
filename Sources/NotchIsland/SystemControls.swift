import AppKit
import CoreAudio
import CoreGraphics

enum SystemControls {
    // MARK: Volume (CoreAudio, API publik)
    private static func defaultOutputDevice() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let st = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return (st == noErr && id != 0) ? id : nil
    }

    static func volume() -> Float? {
        guard let dev = defaultOutputDevice() else { return nil }
        var vol = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        // 'vmvc' = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
        var addr = AudioObjectPropertyAddress(
            mSelector: AudioObjectPropertySelector(0x766D7663),
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &vol) == noErr else { return nil }
        return vol
    }

    static func isMuted() -> Bool {
        guard let dev = defaultOutputDevice() else { return false }
        var m = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &m) == noErr else { return false }
        return m != 0
    }

    // MARK: Brightness (DisplayServices = API privat, hanya untuk pemakaian pribadi)
    private typealias GetBrightnessFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private static let getBrightnessFn: GetBrightnessFn? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
              let s = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(s, to: GetBrightnessFn.self)
    }()

    private typealias SetBrightnessFn = @convention(c) (UInt32, Float) -> Int32
    private static let setBrightnessFn: SetBrightnessFn? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
              let s = dlsym(h, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(s, to: SetBrightnessFn.self)
    }()

    /// Layar yang kecerahannya diatur: layar bawaan MacBook kalau ada, selain itu layar utama.
    static var brightnessDisplay: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var n: UInt32 = 0
        if CGGetOnlineDisplayList(16, &ids, &n) == .success,
           let builtin = ids.prefix(Int(n)).first(where: { CGDisplayIsBuiltin($0) != 0 }) {
            return builtin
        }
        return CGMainDisplayID()
    }

    static func brightness() -> Float? {
        guard let fn = getBrightnessFn else { return nil }
        var b: Float = 0
        return fn(brightnessDisplay, &b) == 0 ? b : nil
    }

    static var canSetBrightness: Bool { setBrightnessFn != nil && brightness() != nil }

    static func setBrightness(_ v: Float) {
        _ = setBrightnessFn?(brightnessDisplay, max(0, min(1, v)))
    }

    static func setMuted(_ on: Bool) {
        guard let dev = defaultOutputDevice() else { return }
        var m = UInt32(on ? 1 : 0)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
    }

    // MARK: Siri
    static func openSiri() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Siri.app"))
    }
}

// MARK: - Mengatur volume (untuk gestur scroll)
extension SystemControls {
    static func setVolume(_ v: Float) {
        guard let dev = defaultOutputDevice() else { return }
        var vol = max(0, min(1, v))
        var addr = AudioObjectPropertyAddress(
            mSelector: AudioObjectPropertySelector(0x766D7663),   // 'vmvc' VirtualMainVolume
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &vol)
    }

    static func adjustVolume(by delta: Float) {
        if let v = volume() { setVolume(v + delta) }
    }
}
