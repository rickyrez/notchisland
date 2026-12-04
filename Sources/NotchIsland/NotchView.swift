import SwiftUI

/// Semua teks memakai San Francisco (SF Pro), font sistem resmi Apple.
enum AppFont {
    static func sf(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

/// Kurva animasi notch yang dipakai bersama (satu sumber supaya gerakan konsisten & halus)
enum NotchAnim {
    /// membuka: pegas lembut dengan sedikit pantulan
    static let open = Animation.spring(response: 0.48, dampingFraction: 0.8, blendDuration: 0.1)
    /// menutup: pegas cepat tanpa pantulan
    static let close = Animation.spring(response: 0.4, dampingFraction: 0.92, blendDuration: 0.1)
    /// perubahan ukuran kecil (live activity, sayap, tinggi tab)
    static let morph = Animation.spring(response: 0.42, dampingFraction: 0.86, blendDuration: 0.1)
    /// lama sampai animasi menutup benar-benar selesai (untuk mengecilkan jendela)
    static let settle: TimeInterval = 0.65
}

struct NotchShape: Shape {
    /// Radius lengkung "telinga" di sudut atas (cekung ke luar, menyatu dengan menu bar)
    var topRadius: CGFloat
    /// Radius sudut bawah (cembung)
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let t = max(0, topRadius)
        let b = max(0, min(bottomRadius, rect.height - t, (rect.width - 2 * t) / 2))
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t, y: rect.minY + t),
                       control: CGPoint(x: rect.minX + t, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t + b, y: rect.maxY),
                       control: CGPoint(x: rect.minX + t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b),
                       control: CGPoint(x: rect.maxX - t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.maxX - t, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

struct EqualizerBars: View {
    var active: Bool
    var color: Color = .green
    @State private var phase = false
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(color)
                    .frame(width: 2.5, height: active ? (phase ? CGFloat(6 + (i * 5) % 9) : CGFloat(12 - (i * 3) % 7)) : 4)
                    .animation(active ? .easeInOut(duration: 0.35 + Double(i) * 0.07).repeatForever(autoreverses: true) : .default, value: phase)
            }
        }
        .frame(height: 16)
        .onAppear { phase = true }
    }
}

struct ArtworkThumb: View {
    let image: NSImage?
    let size: CGFloat
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2).fill(Color.white.opacity(0.12))
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(AppFont.sf(size * 0.4)).foregroundColor(.white.opacity(0.7))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.2))
    }
}

// MARK: Root
struct NotchView: View {
    @ObservedObject var model: NotchModel
    @AppStorage("accentGlow") private var glow = false
    @AppStorage("accentGlowIntensity") private var glowIntensity = 0.6
    @AppStorage("contrastOutline") private var outline = false

    var body: some View {
        let size = model.isExpanded ? model.expandedSize : model.collapsedSize
        let topR = model.topRadius
        let bodyW = max(0, size.width - topR * 2)
        ZStack(alignment: .top) {
            NotchShape(topRadius: topR, bottomRadius: model.bottomRadius)
                .fill(Color.black)
                .frame(width: size.width, height: size.height)

            if glow && model.hasTrack && model.isPlaying {
                NotchShape(topRadius: topR, bottomRadius: model.bottomRadius)
                    .stroke(model.accentColor.opacity(glowIntensity), lineWidth: 1.2)
                    .frame(width: size.width, height: size.height)
                    .allowsHitTesting(false)
            }

            if outline && (model.isExpanded || model.showWings || model.activity != nil) {
                NotchShape(topRadius: topR, bottomRadius: model.bottomRadius)
                    .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                    .frame(width: size.width, height: size.height)
                    .allowsHitTesting(false)
            }

            if model.isExpanded {
                ExpandedContent(model: model)
                    .frame(width: bodyW, height: size.height, alignment: .top)
                    .transition(.asymmetric(
                        // muncul sedikit setelah bentuk mulai membesar, dari atas (gaya Dynamic Island)
                        insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .top))
                            .animation(.easeOut(duration: 0.3).delay(0.06)),
                        // hilang cepat sebelum bentuknya mengecil
                        removal: .opacity.animation(.easeIn(duration: 0.12))))
            } else if let a = model.activity {
                if a.kind == .device, let d = a.device {
                    DeviceActivityView(device: d, notchHeight: model.notchHeight)
                        .frame(width: bodyW, height: size.height, alignment: .top)
                } else {
                    ActivityView(activity: a, artwork: model.artwork,
                                 notchWidth: model.notchWidth, wing: model.wing)
                        .frame(width: bodyW, height: size.height)
                }
            } else if model.showWings {
                VStack(spacing: 0) {
                    CollapsedWings(model: model)
                        .frame(height: model.notchHeight)
                    if model.lyricBarVisible && !model.compactMusicNotch {
                        LyricBar(text: model.currentLyricText ?? "")
                            .frame(height: model.lyricBarHeight)
                    }
                }
                .frame(width: bodyW, height: size.height, alignment: .top)
            }
        }
        // isi selalu dipotong mengikuti bentuk notch yang sedang beranimasi -> tidak ada isi yang "bocor"
        .mask(alignment: .top) {
            NotchShape(topRadius: topR, bottomRadius: model.bottomRadius)
                .frame(width: size.width, height: size.height)
        }
        .overlay(alignment: .top) {
            if model.floatingLyricsVisible {
                FloatingLyric(text: model.currentLyricText ?? "")
                    .frame(width: model.floatingLyricWidth, height: model.floatingLyricHeight)
                    .padding(.top, size.height + 2)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opacity(model.hiddenByRule ? 0 : 1)
        .animation(.easeInOut(duration: 0.25), value: model.hiddenByRule)
        .animation(model.isExpanded ? NotchAnim.open : NotchAnim.close, value: model.isExpanded)
        .animation(NotchAnim.morph, value: model.activity)
        .animation(NotchAnim.morph, value: model.lyricBarVisible)
        .animation(.easeInOut(duration: 0.3), value: model.floatingLyricsVisible)
        .animation(NotchAnim.morph, value: model.expandedHeight)
        .animation(NotchAnim.morph, value: model.showWings)
    }
}

// MARK: Sayap pill saat collapsed (musik, timer, unduhan, privasi, aktivitas idle)
struct CollapsedWings: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        HStack(spacing: 0) {
            // titik privasi hanya memakan tempat saat menyala, supaya artwork tetap di tepi kiri
            if model.camActive && Pref.bool("privCam", true) {
                PrivacyDot(color: .green, on: true).frame(width: 12)
            }
            left.frame(width: 22)
            Spacer(minLength: model.notchWidth)
            right.frame(width: 22)
            if model.micActive && Pref.bool("privMic", true) {
                PrivacyDot(color: .orange, on: true).frame(width: 12)
            }
        }
        .padding(.horizontal, 7)
    }

    @ViewBuilder private var left: some View {
        if model.musicWings {
            ArtworkThumb(image: model.artwork, size: 18)
        } else if model.timerVisible {
            TimerRing(progress: model.focus.progress, color: model.focus.phase == .focus ? .orange : .green)
        } else if model.downloadVisible {
            Image(systemName: "arrow.down.circle.fill").font(AppFont.sf(14, .semibold)).foregroundColor(.green)
        } else if model.idleShowsTrack {
            ArtworkThumb(image: model.artwork, size: 18).opacity(0.85)
        } else if model.idleShowsCalendar {
            CalendarTile(size: 18)
        } else {
            Color.clear.frame(width: 18, height: 18)
        }
    }

    @ViewBuilder private var right: some View {
        if model.timerVisible {
            Text(Fmt.mmss(model.focus.remaining))
                .font(AppFont.sf(11, .semibold)).monospacedDigit().foregroundColor(.white)
        } else if model.musicWings {
            EqualizerBars(active: true, color: model.accentColor)
        } else if model.downloadVisible {
            Text(Fmt.speed(model.downloadSpeed))
                .font(AppFont.sf(10, .semibold)).foregroundColor(.white).lineLimit(1)
        } else if model.idleShowsTrack && model.idleShowsCalendar {
            CalendarTile(size: 18)
        } else if model.idleShowsTrack {
            EqualizerBars(active: false, color: model.accentColor.opacity(0.55))
        } else {
            Color.clear.frame(width: 16, height: 16)
        }
    }
}

// MARK: Ikon baterai bergaya iPhone (angka di dalam baterai)
struct BatteryBadge: View {
    let percent: Int
    let charging: Bool
    var width: CGFloat = 25
    var height: CGFloat = 12

    private var fillColor: Color {
        if charging { return .green }
        if percent <= 20 { return .red }
        return .white
    }

    var body: some View {
        let f = CGFloat(max(0, min(100, percent))) / 100
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height * 0.32, style: .continuous)
                    .fill(Color.white.opacity(0.35))
                RoundedRectangle(cornerRadius: height * 0.32, style: .continuous)
                    .fill(fillColor)
                    .frame(width: width * f)
                // angka "dilubangi" dari badan baterai, seperti di iPhone
                HStack(spacing: 0.5) {
                    if charging { Image(systemName: "bolt.fill").font(.system(size: height * 0.62, weight: .heavy)) }
                    Text("\(percent)").font(.system(size: height * 0.78, weight: .bold)).monospacedDigit()
                }
                .frame(width: width, height: height)
                .blendMode(.destinationOut)
            }
            .frame(width: width, height: height)
            .compositingGroup()
            Capsule().fill(Color.white.opacity(0.4)).frame(width: 1.5, height: height * 0.36)
        }
        .help("Baterai \(percent)%\(charging ? ", mengisi daya" : "")")
    }
}

// MARK: Lirik melayang (transparan) di bawah notch
struct FloatingLyric: View {
    let text: String
    var body: some View {
        ZStack {
            if !text.isEmpty {
                Text(text)
                    .id(text)
                    .font(AppFont.sf(12.5, .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .shadow(color: .black.opacity(0.85), radius: 1.5, x: 0, y: 0.5)
                    .shadow(color: .black.opacity(0.55), radius: 6, x: 0, y: 1)
                    .padding(.horizontal, 8)
                    .transition(.opacity)       // ganti baris dengan fade, tanpa baris terpotong
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .animation(.easeInOut(duration: 0.3), value: text)
    }
}

// MARK: Lirik di bawah notch
struct LyricBar: View {
    let text: String
    var body: some View {
        ZStack {
            Text(text.isEmpty ? "\u{266A}" : text)
                .id(text)
                .font(AppFont.sf(11.5, .medium))
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(1)
                .padding(.horizontal, 18)
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                        removal: .move(edge: .top).combined(with: .opacity)))
        }
        .frame(maxWidth: .infinity)
        .clipped()
        .animation(.easeInOut(duration: 0.3), value: text)
    }
}

// MARK: Live activity / HUD
struct ActivityView: View {
    let activity: LiveActivity
    let artwork: NSImage?
    let notchWidth: CGFloat
    let wing: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: wing)
            Spacer(minLength: notchWidth)
            right.frame(width: wing)
        }
    }

    @ViewBuilder private var left: some View {
        if activity.kind == .track {
            ArtworkThumb(image: artwork, size: 20)
        } else {
            Image(systemName: activity.symbol)
                .font(AppFont.sf(14, .semibold))
                .foregroundColor(activity.tint)
        }
    }

    @ViewBuilder private var right: some View {
        if let p = activity.progress {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25))
                Capsule().fill(Color.white).frame(width: max(0, min(1, p)) * 56)
            }
            .frame(width: 56, height: 5)
        } else {
            Text(activity.text)
                .font(AppFont.sf(11, .semibold))
                .foregroundColor(activity.kind == .track ? .white : activity.tint)
                .lineLimit(1)
                .padding(.horizontal, 6)
        }
    }
}

// MARK: Expanded
struct ExpandedContent: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Group {
                switch model.effectiveTab {
                case .home: HomeTab(model: model)
                case .words: WordsView(model: model)
                case .system: SystemTab(model: model)
                case .focus: FocusTab(model: model)
                case .prayer: PrayerTab(model: model)
                case .vocab: VocabTab(model: model, store: model.vocab)
                case .mirror: MirrorTab(camera: model.camera)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if model.tabStripHeight > 0 { tabStrip }
        }
        .foregroundColor(.white)
        .padding(.bottom, 6)
    }

    private var timeString: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: model.now)
    }

    private var topBar: some View {
        HStack(spacing: 7) {
            Text(timeString).font(AppFont.sf(12, .medium)).monospacedDigit()
            // Siri di kiri: sisi kanan sudah terisi baterai, jadi tidak tertutup notch
            Button { SystemControls.openSiri() } label: {
                Image(systemName: "waveform.circle.fill").font(AppFont.sf(15))
            }
            .buttonStyle(.plain)
            .help("Buka Siri")
            Spacer()
            BatteryBadge(percent: model.batteryPercent, charging: model.isCharging)
        }
        .padding(.horizontal, 16)
        .frame(height: model.notchHeight)
    }

    private var tabStrip: some View {
        HStack(spacing: 6) {
            ForEach(NotchTab.enabled) { t in
                let selected = t == model.effectiveTab
                Button { model.tab = t } label: {
                    Image(systemName: t.symbol)
                        .font(AppFont.sf(11))
                        .foregroundColor(selected ? model.accentColor : .gray)
                        .frame(width: 28, height: 20)
                        .background(Capsule().fill(selected ? Color.white.opacity(0.12) : Color.clear))
                }
                .buttonStyle(.plain)
                .help(t.title)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: model.tabStripHeight)
    }

    private var batteryIcon: String {
        switch model.batteryPercent {
        case ..<15: return "battery.0"
        case ..<40: return "battery.25"
        case ..<65: return "battery.50"
        case ..<90: return "battery.75"
        default: return "battery.100"
        }
    }
    private var batteryColor: Color {
        model.isCharging ? .green : (model.batteryPercent < 20 ? .red : .white)
    }
}

// MARK: Home tab (gaya Alcove: artwork, progres, kontrol, lirik)
struct HomeTab: View {
    @ObservedObject var model: NotchModel
    @AppStorage("vocabTapWords") private var tapWords = true
    @AppStorage("audioSwitcher") private var audioSwitcher = true

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 9) {
                ArtworkThumb(image: model.artwork, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.hasTrack ? model.trackTitle : "Tidak ada musik")
                        .font(AppFont.sf(12, .semibold)).lineLimit(1)
                    Text(model.hasTrack ? model.trackArtist : "Putar musik di Spotify, Apple Music, atau browser")
                        .font(AppFont.sf(10.5)).foregroundColor(.gray).lineLimit(1)
                    if model.canFocusTab {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.forward.app").font(AppFont.sf(9))
                            Text("\(model.sourceName) \u{00B7} fokus ke tab").font(AppFont.sf(9, .medium))
                        }
                        .foregroundColor(.blue)
                    }
                }
                Spacer(minLength: 0)
                if model.hasTrack {
                    EqualizerBars(active: model.isPlaying,
                                  color: model.accentColor.opacity(model.isPlaying ? 1 : 0.5))
                }
            }
            .frame(height: 28)
            .contentShape(Rectangle())
            .onTapGesture { if model.canFocusTab { model.focusBrowserTab() } }

            if model.hasTrack { ProgressRow(model: model) }

            controls

            if let lk = model.lookup {
                LookupCard(model: model, lk: lk).transition(.opacity)
            } else if model.hasTrack && !model.lyrics.isEmpty {
                lyricBlock
            }

            if model.calendarShown, let title = model.nextEventTitle, let date = model.nextEventDate {
                HStack(spacing: 6) {
                    Image(systemName: "calendar").foregroundColor(.orange).font(AppFont.sf(10))
                    Text(title).font(AppFont.sf(10, .medium)).lineLimit(1)
                    Spacer()
                    Text(date, style: .time).font(AppFont.sf(10)).foregroundColor(.gray)
                }
                .frame(height: 14)
            }
        }
        .padding(.horizontal, 16)
    }

    private var controls: some View {
        let native = model.canControlNative
        return HStack {
            Spacer(minLength: 0)
            button("shuffle", 9, color: native ? .gray : .gray.opacity(0.35)) { model.toggleShuffle() }
                .disabled(!native)
            Spacer(minLength: 0)
            button("backward.fill", 10) { model.media("previous track") }
            Spacer(minLength: 0)
            button(model.isPlaying ? "pause.fill" : "play.fill", 14) { model.media("playpause") }
            Spacer(minLength: 0)
            button("forward.fill", 10) { model.media("next track") }
            Spacer(minLength: 0)
            if audioSwitcher { AudioOutputButton(model: model) } else { Color.clear.frame(width: 26, height: 26) }
            Spacer(minLength: 0)
        }
        .frame(height: 20)
    }

    private func button(_ symbol: String, _ size: CGFloat, color: Color = .white,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(AppFont.sf(size, .semibold))
                .foregroundColor(color)
                .frame(width: 28, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var lyricBlock: some View {
        let cur = model.currentLyricText ?? ""
        // satu baris saja (tanpa baris berikutnya) supaya panel tetap kecil
        return Group {
            if tapWords && !cur.isEmpty {
                HStack(spacing: 3) {
                    ForEach(Array(cur.split(separator: " ").enumerated()), id: \.offset) { _, w in
                        Button { model.lookupWord(String(w)) } label: {
                            Text(String(w)).font(AppFont.sf(11, .semibold)).fixedSize()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .fixedSize()
            } else {
                Text(cur.isEmpty ? "\u{266A}" : cur).font(AppFont.sf(11, .semibold)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 16)
        .clipped()
        .id(cur)
        .transition(.opacity)
    }
}

/// Bar progres dengan waktu berjalan dan sisa, bisa digeser untuk seek (Spotify / Apple Music).
struct ProgressRow: View {
    @ObservedObject var model: NotchModel
    @State private var dragFraction: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let dur = model.trackDuration
            let live = dur > 0 ? min(model.playbackTime(), dur) : model.playbackTime()
            let pos = dragFraction.map { $0 * dur } ?? live
            let frac = dur > 0 ? min(1, max(0, pos / dur)) : 0
            HStack(spacing: 8) {
                Text(Self.fmt(pos))
                    .font(AppFont.sf(9.5, .medium)).monospacedDigit().foregroundColor(.gray)
                    .frame(width: 32, alignment: .leading)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.16)).frame(height: 4)
                        Capsule().fill(Color.white.opacity(0.8)).frame(width: g.size.width * frac, height: 4)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                guard model.canControlNative, dur > 0 else { return }
                                dragFraction = min(1, max(0, v.location.x / max(1, g.size.width)))
                            }
                            .onEnded { _ in
                                if let f = dragFraction, dur > 0 { model.seek(to: f * dur) }
                                dragFraction = nil
                            }
                    )
                }
                .frame(height: 10)
                Text(dur > 0 ? "-" + Self.fmt(max(0, dur - pos)) : "")
                    .font(AppFont.sf(9.5, .medium)).monospacedDigit().foregroundColor(.gray)
                    .frame(width: 36, alignment: .trailing)
            }
        }
        .frame(height: 10)
    }

    private static func fmt(_ t: Double) -> String {
        let s = Int(max(0, t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: Words of Today
struct WordsView: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        if let w = model.wordOfDay {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(w.word.capitalized).font(AppFont.sf(20, .bold))
                    if let p = w.phonetic {
                        Text(p).font(AppFont.sf(11)).foregroundColor(.gray).lineLimit(1)
                    }
                    Spacer()
                    Button { model.speakWord() } label: {
                        Image(systemName: "speaker.wave.2.fill").font(AppFont.sf(12))
                    }
                    .buttonStyle(.plain)
                    .help("Dengarkan pengucapan")
                }
                HStack(spacing: 6) {
                    if let pos = w.partOfSpeech {
                        Text(pos)
                            .font(AppFont.sf(9, .semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    if let tr = w.translation {
                        Text("\u{2192} \(tr)").font(AppFont.sf(11, .medium)).foregroundColor(.orange)
                    }
                    Spacer()
                    Text("Words of Today").font(AppFont.sf(9, .medium)).foregroundColor(.gray)
                }
                if let d = w.definition {
                    Text(d).font(AppFont.sf(11)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    if let e = w.example {
                        Text("\u{201C}\(e)\u{201D}").font(AppFont.sf(10)).italic()
                            .foregroundColor(.gray).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    HStack(spacing: 8) {
                        Text("Definisi Inggris belum bisa dimuat. Periksa internet.")
                            .font(AppFont.sf(10)).foregroundColor(.gray).lineLimit(2)
                        Spacer(minLength: 0)
                        Button { model.refreshWord(force: true) } label: {
                            Text("Coba lagi").font(AppFont.sf(10, .semibold)).foregroundColor(.blue)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("Memuat kata hari ini\u{2026}")
                .font(AppFont.sf(11)).foregroundColor(.gray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: AirPods connected
struct BatteryRing: View {
    let label: String
    let percent: Int
    @State private var shown = false

    private var color: Color { percent <= 20 ? .red : .green }

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.18), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: shown ? CGFloat(percent) / 100 : 0)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(percent)")
                    .font(AppFont.sf(10, .bold))
                    .monospacedDigit()
                    .foregroundColor(.white)
            }
            .frame(width: 32, height: 32)
            Text(label.isEmpty ? " " : label)
                .font(AppFont.sf(8, .medium))
                .foregroundColor(.gray)
        }
        .transition(.scale.combined(with: .opacity))
        .onAppear { withAnimation(.easeOut(duration: 0.9).delay(0.15)) { shown = true } }
    }
}

struct DeviceActivityView: View {
    let device: DeviceInfo
    let notchHeight: CGFloat
    @State private var appear = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: notchHeight)   // area di belakang notch fisik
            HStack(spacing: 12) {
                Image(systemName: device.symbol)
                    .font(AppFont.sf(32))
                    .foregroundColor(.white)
                    .scaleEffect(appear ? 1 : 0.3)
                    .opacity(appear ? 1 : 0)
                    .rotationEffect(.degrees(appear ? 0 : -12))
                    .animation(.spring(response: 0.55, dampingFraction: 0.5).delay(0.08), value: appear)

                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name)
                        .font(AppFont.sf(13, .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Circle().fill(Color.green).frame(width: 5, height: 5)
                        Text("Terhubung").font(AppFont.sf(10)).foregroundColor(.gray)
                    }
                }
                .opacity(appear ? 1 : 0)
                .offset(x: appear ? 0 : -8)
                .animation(.easeOut(duration: 0.35).delay(0.2), value: appear)

                Spacer(minLength: 8)

                HStack(spacing: 10) {
                    ForEach(device.batteries, id: \.label) { b in
                        BatteryRing(label: b.label, percent: b.value)
                    }
                }
            }
            .padding(.horizontal, 24)
            .frame(maxHeight: .infinity)
        }
        .onAppear { appear = true }
    }
}
