import AppKit

/// Efek suara pendek NotchIsland. Semua bunyi disintesis di dalam kode (gelombang sinus + envelope),
/// jadi tidak ada file audio yang perlu dibawa.
enum SoundFX: String, CaseIterable {
    case connect, disconnect, unlock, lock, charging, lowBattery, event, notify

    var label: String {
        switch self {
        case .connect: return "Perangkat terhubung"
        case .disconnect: return "Perangkat terputus"
        case .unlock: return "Layar dibuka"
        case .lock: return "Layar dikunci"
        case .charging: return "Charger dicolok"
        case .lowBattery: return "Baterai rendah"
        case .event: return "Acara kalender"
        case .notify: return "Notifikasi umum"
        }
    }

    /// Nada: (frekuensi Hz, mulai detik, durasi detik, kekuatan 0...1)
    private var notes: [(Double, Double, Double, Double)] {
        switch self {
        case .connect:    return [(659.25, 0, 0.16, 0.8), (987.77, 0.09, 0.30, 0.9)]           // E5 -> B5 naik
        case .disconnect: return [(880.00, 0, 0.14, 0.7), (587.33, 0.09, 0.28, 0.8)]           // A5 -> D5 turun
        case .unlock:     return [(1318.5, 0, 0.05, 0.5), (1760.0, 0.05, 0.18, 0.7)]           // klik terang
        case .lock:       return [(1174.7, 0, 0.05, 0.5), (783.99, 0.05, 0.16, 0.6)]           // klik redup
        case .charging:   return [(523.25, 0, 0.12, 0.6), (783.99, 0.07, 0.14, 0.7), (1046.5, 0.14, 0.3, 0.8)]
        case .lowBattery: return [(440.00, 0, 0.18, 0.8), (440.00, 0.24, 0.18, 0.8)]           // dua ketukan
        case .event:      return [(783.99, 0, 0.2, 0.7), (1046.5, 0.12, 0.2, 0.7), (1318.5, 0.24, 0.45, 0.8)]
        case .notify:     return [(987.77, 0, 0.25, 0.7)]
        }
    }

    private static var cache: [SoundFX: NSSound] = [:]
    private static var lastPlay: [SoundFX: Date] = [:]

    static var enabled: Bool { Pref.bool("soundEffects", true) }
    static func isOn(_ s: SoundFX) -> Bool { Pref.bool("sfx_\(s.rawValue)", true) }

    /// Mainkan bila diaktifkan di Pengaturan. `force` dipakai tombol "Dengar" di Pengaturan.
    static func play(_ s: SoundFX, force: Bool = false) {
        if !force {
            guard enabled, isOn(s) else { return }
            if let t = lastPlay[s], Date().timeIntervalSince(t) < 0.6 { return }   // cegah bunyi beruntun
        }
        lastPlay[s] = Date()
        let snd: NSSound
        if let c = cache[s] { snd = c } else {
            guard let made = NSSound(data: s.wav()) else { return }
            cache[s] = made; snd = made
        }
        snd.stop()
        snd.volume = Float(Pref.double("soundVolume", 0.5))
        snd.play()
    }

    /// Bangun data WAV 16-bit mono 44.1 kHz.
    private func wav() -> Data {
        let rate = 44_100.0
        let total = notes.map { $0.1 + $0.2 }.max() ?? 0.2
        let count = Int((total + 0.05) * rate)
        var buf = [Double](repeating: 0, count: count)

        for (freq, start, dur, amp) in notes {
            let s0 = Int(start * rate), n = Int(dur * rate)
            for i in 0..<n where s0 + i < count {
                let t = Double(i) / rate
                let attack = min(1, t / 0.006)                       // serangan cepat tanpa "klik"
                let decay = exp(-t * (4.5 / dur))                     // luruh eksponensial
                let tail = min(1, Double(n - i) / (0.01 * rate))      // ujung halus
                let env = attack * decay * tail * amp
                // nada dasar + sedikit harmonik supaya terdengar seperti lonceng kaca
                let v = sin(2 * .pi * freq * t) + 0.28 * sin(2 * .pi * freq * 2 * t) + 0.08 * sin(2 * .pi * freq * 3.01 * t)
                buf[s0 + i] += v * env
            }
        }
        let peak = max(buf.map { abs($0) }.max() ?? 1, 1)
        var pcm = Data(capacity: count * 2)
        for v in buf {
            var x = Int16(max(-1, min(1, v / peak * 0.8)) * Double(Int16.max)).littleEndian
            withUnsafeBytes(of: &x) { pcm.append(contentsOf: $0) }
        }

        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + pcm.count))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate) * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(UInt32(pcm.count))
        d.append(pcm)
        return d
    }
}
