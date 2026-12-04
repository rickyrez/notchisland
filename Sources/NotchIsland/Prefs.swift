import AppKit
import SwiftUI

/// Pembaca pengaturan (UserDefaults). Kunci & nilai bawaan harus sama dengan @AppStorage di SettingsView.
enum Pref {
    static func bool(_ k: String, _ d: Bool) -> Bool { UserDefaults.standard.object(forKey: k) as? Bool ?? d }
    static func int(_ k: String, _ d: Int) -> Int { UserDefaults.standard.object(forKey: k) as? Int ?? d }
    static func double(_ k: String, _ d: Double) -> Double { UserDefaults.standard.object(forKey: k) as? Double ?? d }
    static func string(_ k: String, _ d: String) -> String { UserDefaults.standard.string(forKey: k) ?? d }
}

enum Haptics {
    static func tap(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .alignment) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}

extension NSImage {
    /// Warna dominan (diutamakan yang cerah & jenuh) untuk aksen UI di latar hitam.
    func dominantColor() -> NSColor? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = 24, h = 24
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = pixels.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .low
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }

        var r = 0.0, g = 0.0, b = 0.0, wt = 0.0
        for i in 0..<(w * h) {
            let R = Double(pixels[i * 4]) / 255, G = Double(pixels[i * 4 + 1]) / 255, B = Double(pixels[i * 4 + 2]) / 255
            let mx = max(R, G, B), mn = min(R, G, B)
            let sat = mx == 0 ? 0 : (mx - mn) / mx
            let weight = sat * sat * mx + 0.02
            r += R * weight; g += G * weight; b += B * weight; wt += weight
        }
        guard wt > 0 else { return nil }
        let avg = NSColor(deviceRed: r / wt, green: g / wt, blue: b / wt, alpha: 1)
        var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
        avg.usingColorSpace(.deviceRGB)?.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
        if sat < 0.12 { return NSColor(white: 0.9, alpha: 1) }          // artwork hampir abu-abu
        return NSColor(hue: hue, saturation: min(1, max(sat, 0.5)), brightness: max(bri, 0.8), alpha: 1)
    }
}
