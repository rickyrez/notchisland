import SwiftUI
import AppKit

// MARK: - Liquid Glass
// macOS 26 (Tahoe) + Xcode 26: memakai efek kaca asli `glassEffect`.
// Sistem / Xcode lebih lama: tiruan kaca (material + highlight pinggir) dengan tampilan serupa.
extension View {
    @ViewBuilder
    func liquidGlass<S: InsettableShape>(in shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.glassFallback(shape)
        }
        #else
        self.glassFallback(shape)
        #endif
    }

    func glassFallback<S: InsettableShape>(_ shape: S) -> some View {
        self
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.60), .white.opacity(0.08), .white.opacity(0.28)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.28), radius: 26, y: 14)
    }
}

// MARK: - Tampilan Standby
struct StandbyView: View {
    @ObservedObject var state: StandbyState

    var body: some View {
        GeometryReader { geo in
            let u = max(0.3, min(geo.size.width / 1440, geo.size.height / 900))
            ZStack {
                background
                VStack(spacing: 28 * u) {
                    clock(u)
                    Spacer(minLength: 0)
                    if state.hasTrack {
                        nowPlaying(u)
                        lyrics(u)
                    } else {
                        idle(u)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 48 * u)
                .padding(.horizontal, 40 * u)
                .frame(maxWidth: .infinity)
                .animation(.easeInOut(duration: 0.35), value: state.lyric)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .background(Color.black)
        .ignoresSafeArea()
    }

    // ----- latar: artwork diburamkan, atau gradasi gelap -----
    @ViewBuilder private var background: some View {
        if let art = state.artwork {
            Image(nsImage: art)
                .resizable()
                .scaledToFill()
                .blur(radius: 70)
                .saturation(1.5)
                .scaleEffect(1.35)
                .overlay(Color.black.opacity(0.42))
        } else {
            LinearGradient(colors: [Color(red: 0.07, green: 0.07, blue: 0.12),
                                    Color(red: 0.17, green: 0.15, blue: 0.33)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    // ----- jam -----
    private func clock(_ u: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(spacing: 2 * u) {
                Text(ctx.date, style: .time)
                    .font(.system(size: 72 * u, weight: .semibold))
                    .monospacedDigit()
                Text(ctx.date, format: Date.FormatStyle().weekday(.wide).day().month(.wide)
                        .locale(Locale(identifier: "id_ID")))
                    .font(.system(size: 20 * u, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 48 * u)
            .padding(.vertical, 20 * u)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 40 * u, style: .continuous))
        }
    }

    // ----- kartu sedang diputar -----
    private func nowPlaying(_ u: CGFloat) -> some View {
        HStack(spacing: 40 * u) {
            artworkView(u)
            VStack(alignment: .leading, spacing: 10 * u) {
                HStack(spacing: 8 * u) {
                    Circle().fill(Color.green).frame(width: 9 * u, height: 9 * u)
                    Text(state.sourceName.isEmpty ? "Sedang diputar" : state.sourceName)
                        .font(.system(size: 17 * u, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                    if !state.isPlaying {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 14 * u))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                }
                Text(state.title)
                    .font(.system(size: 40 * u, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                Text(state.artist)
                    .font(.system(size: 26 * u, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)
                progress(u).padding(.top, 14 * u)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(36 * u)
        .frame(maxWidth: 980 * u)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 56 * u, style: .continuous))
    }

    private func artworkView(_ u: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30 * u, style: .continuous).fill(Color.white.opacity(0.14))
            if let art = state.artwork {
                Image(nsImage: art).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 80 * u))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(width: 260 * u, height: 260 * u)
        .clipShape(RoundedRectangle(cornerRadius: 30 * u, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 28 * u, y: 14 * u)
    }

    private func progress(_ u: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let pos = state.currentPosition(at: ctx.date)
            let dur = max(state.duration, 0)
            let frac = dur > 0 ? min(1, max(0, pos / dur)) : 0
            VStack(spacing: 8 * u) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.22))
                        Capsule().fill(Color.white.opacity(0.92)).frame(width: g.size.width * frac)
                    }
                }
                .frame(height: 7 * u)
                HStack {
                    Text(Self.fmt(pos))
                    Spacer()
                    Text(dur > 0 ? Self.fmt(dur) : "")
                }
                .font(.system(size: 15 * u, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private static func fmt(_ t: Double) -> String {
        let s = Int(max(0, t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // ----- lirik -----
    @ViewBuilder private func lyrics(_ u: CGFloat) -> some View {
        if !state.lyric.isEmpty {
            VStack(spacing: 8 * u) {
                Text(state.lyric)
                    .font(.system(size: 34 * u, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !state.nextLyric.isEmpty {
                    Text(state.nextLyric)
                        .font(.system(size: 22 * u, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 44 * u)
            .padding(.vertical, 24 * u)
            .frame(maxWidth: 980 * u)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 44 * u, style: .continuous))
            .id(state.lyric)
            .transition(.opacity)
        }
    }

    // ----- tidak ada musik -----
    private func idle(_ u: CGFloat) -> some View {
        VStack(spacing: 10 * u) {
            Image(systemName: "music.note")
                .font(.system(size: 54 * u))
            Text("Tidak ada musik yang diputar")
                .font(.system(size: 26 * u, weight: .semibold))
            Text("Putar lagu di Spotify atau Apple Music")
                .font(.system(size: 18 * u))
                .foregroundStyle(.white.opacity(0.65))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 60 * u)
        .padding(.vertical, 40 * u)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 50 * u, style: .continuous))
    }
}
