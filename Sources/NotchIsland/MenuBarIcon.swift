import AppKit

/// Ikon menu bar: siluet pil notch (garis luar + titik + 4 bar audio), mengikuti logo aplikasi.
/// Dibuat sebagai "template image" (hanya alpha), jadi macOS otomatis mewarnainya
/// hitam/putih sesuai tema menu bar, bukan lonjong putih polos.
enum MenuBarIcon {
    static func make() -> NSImage {
        let size = NSSize(width: 28, height: 16)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            // Pil luar (outline)
            let pillRect = NSRect(x: 1.7, y: 2.2, width: 24.6, height: 11.6)
            let pill = NSBezierPath(roundedRect: pillRect, xRadius: pillRect.height / 2, yRadius: pillRect.height / 2)
            pill.lineWidth = 1.4
            pill.stroke()

            // Titik di kiri
            NSBezierPath(ovalIn: NSRect(x: 5.1, y: 6.3, width: 3.4, height: 3.4)).fill()

            // Empat bar audio di kanan
            let heights: [CGFloat] = [3.6, 6.6, 2.6, 5.6]
            for (i, h) in heights.enumerated() {
                let x = 14.9 + CGFloat(i) * 2.1
                let bar = NSBezierPath(roundedRect: NSRect(x: x, y: 8 - h / 2, width: 1.25, height: h),
                                       xRadius: 0.62, yRadius: 0.62)
                bar.fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "NotchIsland"
        return image
    }
}
