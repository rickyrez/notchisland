import ScreenSaver
import SwiftUI
import AppKit

/// Screen saver "NotchIsland Standby": menampilkan lagu yang sedang diputar dalam gaya liquid glass.
/// Data utama datang dari aplikasi NotchIsland (notifikasi terdistribusi); kalau aplikasi tidak
/// berjalan, dipakai siaran bawaan Spotify (judul, artis, posisi + artwork dari oEmbed Spotify).
@objc(StandbySaverView)
final class StandbySaverView: ScreenSaverView {
    private let state = StandbyState()
    private var host: NSHostingView<StandbyView>?
    private var lastAppFeed = Date.distantPast
    private var lastSpotifyID = ""

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    private func setup() {
        animationTimeInterval = 1.0
        let h = NSHostingView(rootView: StandbyView(state: state))
        h.frame = bounds
        h.autoresizingMask = [.width, .height]
        addSubview(h)
        host = h

        let c = DistributedNotificationCenter.default()
        c.addObserver(self, selector: #selector(onApp(_:)),
                      name: Notification.Name("com.notchisland.standby.state"), object: nil)
        c.addObserver(self, selector: #selector(onArtwork(_:)),
                      name: Notification.Name("com.notchisland.standby.artwork"), object: nil)
        c.addObserver(self, selector: #selector(onSpotify(_:)),
                      name: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
    }

    override func startAnimation() {
        super.startAnimation()
        // minta aplikasi NotchIsland mengirim status terbaru sekarang
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.notchisland.standby.request"), object: nil, userInfo: nil, deliverImmediately: true)
    }

    override func animateOneFrame() { /* seluruh tampilan digambar SwiftUI */ }
    override var hasConfigureSheet: Bool { false }
    override var configureSheet: NSWindow? { nil }

    // MARK: Data dari aplikasi NotchIsland
    @objc private func onApp(_ n: Notification) {
        guard let u = n.userInfo else { return }
        lastAppFeed = Date()
        let title = u["title"] as? String ?? ""
        state.title = title
        state.artist = u["artist"] as? String ?? ""
        state.hasTrack = !title.isEmpty
        state.isPlaying = (u["playing"] as? Bool) ?? false
        state.position = (u["position"] as? Double) ?? 0
        state.duration = (u["duration"] as? Double) ?? 0
        state.stamp = Date()
        state.lyric = u["lyric"] as? String ?? ""
        state.nextLyric = u["next"] as? String ?? ""
        state.sourceName = u["source"] as? String ?? ""
        if title.isEmpty { state.artwork = nil }
    }

    @objc private func onArtwork(_ n: Notification) {
        guard let data = n.userInfo?["jpeg"] as? Data, let img = NSImage(data: data) else { return }
        state.artwork = img
    }

    // MARK: Cadangan: siaran bawaan Spotify
    @objc private func onSpotify(_ n: Notification) {
        if Date().timeIntervalSince(lastAppFeed) < 15 { return }   // data NotchIsland lebih lengkap
        guard let u = n.userInfo else { return }
        let name = u["Name"] as? String ?? ""
        state.title = name
        state.artist = u["Artist"] as? String ?? ""
        state.hasTrack = !name.isEmpty
        state.isPlaying = (u["Player State"] as? String) == "Playing"
        state.position = (u["Playback Position"] as? Double) ?? 0
        state.duration = ((u["Duration"] as? Double) ?? 0) / 1000
        state.stamp = Date()
        state.sourceName = "Spotify"
        state.lyric = ""
        state.nextLyric = ""
        if let id = u["Track ID"] as? String, id != lastSpotifyID {
            lastSpotifyID = id
            state.artwork = nil
            fetchSpotifyArtwork(trackID: id)
        }
    }

    private func fetchSpotifyArtwork(trackID: String) {
        guard let last = trackID.split(separator: ":").last,
              let oembed = URL(string: "https://open.spotify.com/oembed?url=https://open.spotify.com/track/\(last)")
        else { return }
        URLSession.shared.dataTask(with: oembed) { [weak self] data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let thumb = json["thumbnail_url"] as? String, let url = URL(string: thumb) else { return }
            URLSession.shared.dataTask(with: url) { [weak self] imgData, _, _ in
                guard let imgData, let img = NSImage(data: imgData) else { return }
                DispatchQueue.main.async {
                    if self?.lastSpotifyID == trackID { self?.state.artwork = img }
                }
            }.resume()
        }.resume()
    }
}
