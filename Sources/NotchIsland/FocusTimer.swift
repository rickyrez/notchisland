import Foundation
import AppKit

/// Timer fokus / Pomodoro.
final class FocusTimer: ObservableObject {
    enum Phase {
        case focus, shortBreak, longBreak
        var title: String {
            switch self {
            case .focus: return "Fokus"
            case .shortBreak: return "Istirahat"
            case .longBreak: return "Istirahat panjang"
            }
        }
    }

    @Published var phase: Phase = .focus
    @Published var remaining: Double
    @Published var total: Double
    @Published var running = false
    @Published var completedFocus = 0
    var onPhaseFinished: ((Phase) -> Void)?

    private var timer: Timer?
    private var endDate: Date?

    init() {
        let d = FocusTimer.minutes(.focus) * 60
        total = d
        remaining = d
    }

    static func minutes(_ p: Phase) -> Double {
        switch p {
        case .focus: return Double(max(1, Pref.int("focusMinutes", 25)))
        case .shortBreak: return Double(max(1, Pref.int("breakMinutes", 5)))
        case .longBreak: return Double(max(1, Pref.int("longBreakMinutes", 15)))
        }
    }

    var progress: Double { total > 0 ? min(1, max(0, 1 - remaining / total)) : 0 }

    var sessionLabel: String {
        let every = max(1, Pref.int("timerLongEvery", 4))
        let n = phase == .focus ? (completedFocus % every) + 1
                                : (completedFocus % every == 0 ? every : completedFocus % every)
        return "Sesi \(n) dari \(every)"
    }

    func toggle() { running ? pause() : start() }

    func start() {
        guard !running else { return }
        if remaining <= 0 { remaining = total }
        endDate = Date().addingTimeInterval(remaining)
        running = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
    }

    func pause() {
        if let e = endDate { remaining = max(0, e.timeIntervalSinceNow) }
        running = false
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        pause()
        phase = .focus
        completedFocus = 0
        total = Self.minutes(.focus) * 60
        remaining = total
    }

    func skip() { finish(auto: false) }

    /// Kalau pengaturan durasi diubah saat timer belum jalan, ikut diperbarui.
    func syncDurationsIfIdle() {
        guard !running, remaining == total else { return }
        let t = Self.minutes(phase) * 60
        if t != total { total = t; remaining = t }
    }

    private func tick() {
        guard let e = endDate else { return }
        remaining = max(0, e.timeIntervalSinceNow)
        if remaining <= 0 { finish(auto: true) }
    }

    private func finish(auto: Bool) {
        let finished = phase
        timer?.invalidate()
        timer = nil
        running = false
        if finished == .focus { completedFocus += 1 }
        let every = max(1, Pref.int("timerLongEvery", 4))
        if finished == .focus { phase = (completedFocus % every == 0) ? .longBreak : .shortBreak } else { phase = .focus }
        total = Self.minutes(phase) * 60
        remaining = total
        if auto {
            onPhaseFinished?(finished)
            if Pref.bool("timerAutoNext", false) { start() }
        }
    }
}
