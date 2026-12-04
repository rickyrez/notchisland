import SwiftUI
import AppKit
import CoreBluetooth
import EventKit

// MARK: - Status panduan izin
enum OnboardingState {
    private static let key = "onboardingCompleted"
    static var completed: Bool { UserDefaults.standard.bool(forKey: key) }
    static func markCompleted() { UserDefaults.standard.set(true, forKey: key) }
}

// MARK: - Data langkah
enum PermissionKind { case music, bluetooth, browsers, calendar }

struct OnboardingApp: Identifiable {
    let id: String          // bundle id, atau "sf:<nama simbol>" untuk ikon SF Symbol
    let name: String
    var isSymbol: Bool { id.hasPrefix("sf:") }
    var symbol: String { String(id.dropFirst(3)) }
}

struct OnboardingStep {
    let kind: PermissionKind
    let title: String
    let extra: String?
    let apps: [OnboardingApp]
}

enum OnboardingSteps {
    static let hint = "Pilih \u{201C}Izinkan\u{201D} saat macOS meminta izin atas nama NotchIsland."

    static let all: [OnboardingStep] = [
        OnboardingStep(
            kind: .music,
            title: "NotchIsland memerlukan izin untuk mengontrol dan menampilkan musik yang sedang diputar.",
            extra: "Aplikasi yang belum berjalan akan meminta izin saat pertama kali dibuka.",
            apps: [OnboardingApp(id: "com.apple.Music", name: "Music"),
                   OnboardingApp(id: "com.spotify.client", name: "Spotify")]),
        OnboardingStep(
            kind: .bluetooth,
            title: "NotchIsland memerlukan izin untuk menampilkan perangkat audio yang terhubung.",
            extra: nil,
            apps: [OnboardingApp(id: "sf:airpods", name: "AirPods"),
                   OnboardingApp(id: "sf:airpodspro", name: "AirPods Pro"),
                   OnboardingApp(id: "sf:airpodsmax", name: "AirPods Max")]),
        OnboardingStep(
            kind: .browsers,
            title: "NotchIsland memerlukan izin untuk mengenali dan memfokuskan tab yang sedang memutar audio.",
            extra: "Aktifkan juga \u{201C}Izinkan JavaScript dari Apple Events\u{201D} di menu Pengembang / Developer browser.",
            apps: [OnboardingApp(id: "com.apple.Safari", name: "Safari"),
                   OnboardingApp(id: "com.google.Chrome", name: "Chrome"),
                   OnboardingApp(id: "company.thebrowser.dia", name: "Dia")]),
        OnboardingStep(
            kind: .calendar,
            title: "NotchIsland memerlukan izin untuk menampilkan acara kalender yang akan datang.",
            extra: nil,
            apps: [OnboardingApp(id: "com.apple.iCal", name: "Kalender")])
    ]
}

// MARK: - Probe izin Bluetooth
final class BTProbe: NSObject, CBCentralManagerDelegate {
    var onResult: ((CBManagerAuthorization) -> Void)?
    private var central: CBCentralManager?
    private var fired = false

    func start() {
        let a = CBCentralManager.authorization
        if a != .notDetermined { fire(a); return }
        central = CBCentralManager(delegate: self, queue: .main)   // memicu dialog izin Bluetooth
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            self?.fire(CBCentralManager.authorization)               // jangan menunggu selamanya
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let a = CBCentralManager.authorization
        if a != .notDetermined { fire(a) }
    }

    private func fire(_ a: CBManagerAuthorization) {
        guard !fired else { return }
        fired = true
        onResult?(a)
    }
}

// MARK: - Alur
final class OnboardingFlow: ObservableObject {
    @Published var step = 0
    @Published var busy = false
    @Published var status: [String: String] = [:]
    var onFinish: () -> Void = {}

    private var probe: BTProbe?
    private let store = EKEventStore()

    var steps: [OnboardingStep] { OnboardingSteps.all }
    var isLast: Bool { step >= steps.count - 1 }

    func next() {
        if isLast {
            OnboardingState.markCompleted()
            onFinish()
        } else {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { step += 1 }
        }
    }

    func skip() { guard !busy else { return }; next() }

    func allow() {
        guard !busy else { return }
        busy = true
        let s = steps[step]
        switch s.kind {
        case .music, .browsers: requestAutomation(s.apps) { [weak self] in self?.complete() }
        case .bluetooth: requestBluetooth { [weak self] in self?.complete() }
        case .calendar: requestCalendar { [weak self] in self?.complete() }
        }
    }

    /// Tahan sebentar supaya status terlihat, lalu lanjut.
    private func complete() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            self?.busy = false
            self?.next()
        }
    }

    // Automation (Music, Spotify, Safari, Chrome, Dia): hanya untuk aplikasi yang sedang berjalan.
    // Yang belum berjalan akan memunculkan dialog macOS saat pertama kali dipakai.
    private func requestAutomation(_ apps: [OnboardingApp], done: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for app in apps {
                var text = ""
                if NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id) == nil {
                    text = "Tidak terpasang"
                } else if NSRunningApplication.runningApplications(withBundleIdentifier: app.id).isEmpty {
                    text = "Diminta saat dibuka"
                } else {
                    let target = NSAppleEventDescriptor(bundleIdentifier: app.id)
                    if let d = target.aeDesc {
                        let st = AEDeterminePermissionToAutomateTarget(d, AEEventClass(typeWildCard), AEEventID(typeWildCard), true)
                        text = st == 0 ? "Diizinkan" : (st == -1743 ? "Ditolak" : "Belum diminta")
                    }
                }
                DispatchQueue.main.async { self?.status[app.id] = text }
            }
            DispatchQueue.main.async(execute: done)
        }
    }

    private func requestBluetooth(done: @escaping () -> Void) {
        let p = BTProbe()
        probe = p
        p.onResult = { [weak self] auth in
            let text: String
            switch auth {
            case .allowedAlways: text = "Diizinkan"
            case .denied, .restricted: text = "Ditolak"
            default: text = "Belum diminta"
            }
            for a in OnboardingSteps.all[1].apps { self?.status[a.id] = text }
            done()
        }
        p.start()
    }

    private func requestCalendar(done: @escaping () -> Void) {
        let handler: (Bool, Error?) -> Void = { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.status["com.apple.iCal"] = granted ? "Diizinkan" : "Ditolak"
                done()
            }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: handler)
        } else {
            store.requestAccess(to: .event, completion: handler)
        }
    }
}

// MARK: - Tampilan (Liquid Glass)
struct OnboardingView: View {
    @ObservedObject var flow: OnboardingFlow

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                stepContent(flow.steps[flow.step])
                    .id(flow.step)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            footer
        }
        .frame(width: 380, height: 520)
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.06), .white.opacity(0.25)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .preferredColorScheme(.dark)
    }

    private func stepContent(_ s: OnboardingStep) -> some View {
        VStack(spacing: 0) {
            PermissionIllustration(kind: s.kind).padding(.top, 36)

            Text(s.title)
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .padding(.horizontal, 34)
                .padding(.top, 20)

            appRow(s).padding(.horizontal, 26).padding(.top, 20)

            Text(OnboardingSteps.hint)
                .font(.system(size: 12.5, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.6))
                .padding(.horizontal, 36)
                .padding(.top, 18)

            if let e = s.extra {
                Text(e)
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.42))
                    .padding(.horizontal, 40)
                    .padding(.top, 8)
            }

            Spacer(minLength: 0)

            Button { flow.allow() } label: {
                HStack(spacing: 8) {
                    if flow.busy { ProgressView().controlSize(.small) }
                    Text("Lanjutkan").font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .liquidGlass(in: Capsule())
            .padding(.horizontal, 64)
            .padding(.bottom, 6)
        }
    }

    private func appRow(_ s: OnboardingStep) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(s.apps.enumerated()), id: \.offset) { i, app in
                if i > 0 {
                    Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 70)
                }
                VStack(spacing: 7) {
                    iconView(app).frame(width: 42, height: 42)
                    Text(app.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(flow.status[app.id] ?? " ")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(statusColor(flow.status[app.id]))
                        .lineLimit(1)
                        .frame(height: 12)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 16)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    @ViewBuilder private func iconView(_ app: OnboardingApp) -> some View {
        if app.isSymbol {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black)
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                Image(systemName: app.symbol).font(.system(size: 20)).foregroundStyle(.white)
            }
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().scaledToFit()
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.12))
                Image(systemName: "questionmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private func statusColor(_ s: String?) -> Color {
        switch s {
        case "Diizinkan": return .green
        case "Ditolak": return .red
        default: return .white.opacity(0.5)
        }
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(0..<flow.steps.count, id: \.self) { i in
                    Circle()
                        .fill(i == flow.step ? Color.white : Color.white.opacity(0.28))
                        .frame(width: 7, height: 7)
                }
            }
            Spacer()
            Button("Lewati") { flow.skip() }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(.horizontal, 30)
        .padding(.bottom, 20)
        .padding(.top, 10)
    }
}

/// Ilustrasi kecil bergaya dialog izin macOS.
struct PermissionIllustration: View {
    let kind: PermissionKind

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.82, blue: 0.72),
                                                  Color(red: 0.16, green: 0.60, blue: 0.56)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 42, height: 42)
                    .overlay(Image(systemName: "hand.raised.fill").font(.system(size: 22)).foregroundStyle(.white))
                badge.offset(x: 8, y: 8)
            }
            Capsule().fill(Color.white.opacity(0.30)).frame(width: 96, height: 5).padding(.top, 6)
            Capsule().fill(Color.white.opacity(0.18)).frame(width: 52, height: 5)
            HStack(spacing: 6) {
                Capsule().fill(Color.white.opacity(0.16)).frame(width: 56, height: 18)
                Capsule()
                    .fill(kind == .music ? Color.white.opacity(0.16) : Color.orange)
                    .frame(width: 56, height: 18)
                    .overlay(Capsule().fill(Color.white.opacity(0.9)).frame(width: 18, height: 3))
            }
            .padding(.top, 8)
        }
        .frame(width: 150, height: 140)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder private var badge: some View {
        switch kind {
        case .music, .browsers:
            Circle().fill(Color(white: 0.38)).frame(width: 20, height: 20)
                .overlay(Image(systemName: "gearshape.fill").font(.system(size: 10)).foregroundStyle(.white))
        case .bluetooth:
            Circle().fill(Color.blue).frame(width: 20, height: 20)
                .overlay(Text("\u{16D2}").font(.system(size: 12, weight: .bold)).foregroundStyle(.white))
        case .calendar:
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white).frame(width: 20, height: 20)
                .overlay(
                    VStack(spacing: 0) {
                        Rectangle().fill(Color.red).frame(height: 6)
                        Text("\(Calendar.current.component(.day, from: Date()))")
                            .font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                            .frame(maxHeight: .infinity)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                )
        }
    }
}

// MARK: - Jendela
final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

final class OnboardingWindowController {
    private var window: NSWindow?
    private let onFinish: () -> Void

    init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

    func show() {
        window?.orderOut(nil)

        let flow = OnboardingFlow()
        flow.onFinish = { [weak self] in
            self?.close()
            self?.onFinish()
        }

        let size = NSSize(width: 380, height: 520)
        let w = KeyableWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.level = .floating
        w.appearance = NSAppearance(named: .darkAqua)

        // dasar kaca buram (blur di belakang jendela) + sudut membulat
        let fx = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        fx.material = .hudWindow
        fx.blendingMode = .behindWindow
        fx.state = .active
        fx.wantsLayer = true
        fx.layer?.cornerRadius = 34
        fx.layer?.cornerCurve = .continuous
        fx.layer?.masksToBounds = true

        let host = NSHostingView(rootView: OnboardingView(flow: flow))
        host.frame = fx.bounds
        host.autoresizingMask = [.width, .height]
        fx.addSubview(host)
        w.contentView = fx

        w.center()
        w.alphaValue = 0
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.45
            w.animator().alphaValue = 1
        }
        w.invalidateShadow()
        window = w
    }

    private func close() {
        guard let w = window else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            w.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            w.orderOut(nil)
            if self?.window === w { self?.window = nil }
        })
    }
}
