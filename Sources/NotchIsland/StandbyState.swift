import SwiftUI
import AppKit

/// Data yang ditampilkan layar Standby. Dipakai bersama oleh aplikasi (jendela Standby)
/// dan screen saver; masing-masing mengisinya dari sumber yang berbeda.
final class StandbyState: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var album = ""
    @Published var isPlaying = false
    @Published var hasTrack = false
    @Published var artwork: NSImage?
    @Published var lyric = ""
    @Published var nextLyric = ""
    @Published var sourceName = ""

    // Posisi tidak di-publish; tampilan membacanya lewat TimelineView.
    var position: Double = 0
    var duration: Double = 0
    var stamp = Date()

    func currentPosition(at date: Date = Date()) -> Double {
        guard isPlaying else { return position }
        let p = position + max(0, date.timeIntervalSince(stamp))
        return duration > 0 ? min(p, duration) : p
    }
}
