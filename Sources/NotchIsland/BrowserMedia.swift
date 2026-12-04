import AppKit

enum Browser: CaseIterable {
    case safari, chrome, dia

    var name: String {
        switch self {
        case .safari: return "Safari"
        case .chrome: return "Chrome"
        case .dia: return "Dia"
        }
    }
    var bundleID: String {
        switch self {
        case .safari: return "com.apple.Safari"
        case .chrome: return "com.google.Chrome"
        case .dia: return "company.thebrowser.dia"   // ubah di sini kalau bundle ID Dia berbeda
        }
    }
    var isChromium: Bool { self != .safari }
}

struct BrowserTrack {
    var browser: Browser
    var win: Int
    var tab: Int
    var url: String
    var title: String
    var artist: String
    var artwork: String
    var playing: Bool
    var position: Double = 0
    var duration: Double = 0
    var stamp: Date = Date()
}

enum BrowserMedia {
    /// Situs musik/video yang dipantau
    static let domains = ["music.youtube.com", "youtube.com", "open.spotify.com", "soundcloud.com",
                          "music.apple.com", "deezer.com", "tidal.com", "bandcamp.com", "music.amazon"]

    // MARK: JavaScript yang dijalankan di dalam tab
    private static let mediaJS = "(function(){var l=Array.from(document.querySelectorAll('video,audio'));var m=l.find(function(e){return !e.paused&&!e.ended;});var e=m||l[0];var md=navigator.mediaSession&&navigator.mediaSession.metadata;var a=(md&&md.artwork&&md.artwork.length)?md.artwork[md.artwork.length-1].src:'';return (m?'1':'0')+'||'+(md&&md.title?md.title:document.title)+'||'+(md?md.artist:'')+'||'+a+'||'+(e?e.currentTime:0)+'||'+(e&&isFinite(e.duration)?e.duration:0);})()"

    private static let playPauseJS = "(function(){var l=Array.from(document.querySelectorAll('video,audio'));var m=l.find(function(e){return !e.paused;})||l[0];if(m){if(m.paused){m.play();}else{m.pause();}}return 'ok';})()"

    private static let nextJS = "(function(){var s=['.next-button','[data-testid=control-button-skip-forward]','.ytp-next-button','.skipControl__next','[aria-label=Next]'];for(var i=0;i<s.length;i++){var e=document.querySelector(s[i]);if(e){e.click();return 'ok';}}return 'none';})()"

    private static let prevJS = "(function(){var s=['.previous-button','[data-testid=control-button-skip-back]','.ytp-prev-button','.skipControl__previous','[aria-label=Previous]'];for(var i=0;i<s.length;i++){var e=document.querySelector(s[i]);if(e){e.click();return 'ok';}}var m=document.querySelector('video,audio');if(m){m.currentTime=0;}return 'seek';})()"

    // MARK: Helper AppleScript
    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func run(_ src: String) -> String? {
        var err: NSDictionary?
        let d = NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let e = err { NSLog("BrowserMedia AppleScript error: \(e)"); return nil }
        return d?.stringValue
    }

    private static func isRunning(_ b: Browser) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: b.bundleID).isEmpty
    }

    private static func listScript(_ b: Browser) -> String {
        """
        tell application id "\(b.bundleID)"
            set out to ""
            repeat with wi from 1 to (count of windows)
                try
                    set us to URL of every tab of window wi
                    repeat with ti from 1 to (count of us)
                        try
                            set out to out & wi & "##" & ti & "##" & (item ti of us) & linefeed
                        end try
                    end repeat
                end try
            end repeat
            return out
        end tell
        """
    }

    private static func jsScript(_ b: Browser, win: Int, tab: Int, js: String) -> String {
        if b.isChromium {
            return "tell application id \"\(b.bundleID)\" to return (execute (tab \(tab) of window \(win)) javascript \"\(esc(js))\")"
        }
        return "tell application id \"\(b.bundleID)\" to return (do JavaScript \"\(esc(js))\" in tab \(tab) of window \(win))"
    }

    private static func listTabs(_ b: Browser) -> [(win: Int, tab: Int, url: String)] {
        guard let out = run(listScript(b)) else { return [] }
        var r: [(Int, Int, String)] = []
        for line in out.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let p = line.components(separatedBy: "##")
            guard p.count >= 3, let w = Int(p[0]), let t = Int(p[1]) else { continue }
            r.append((w, t, p[2...].joined(separator: "##")))
        }
        return r
    }

    // MARK: Scan: cari tab yang sedang memutar musik
    static func scan(preferredKey: String) -> BrowserTrack? {
        var fallback: BrowserTrack?
        for b in Browser.allCases where isRunning(b) {
            for t in listTabs(b) where domains.contains(where: { t.url.contains($0) }) {
                guard let r = run(jsScript(b, win: t.win, tab: t.tab, js: mediaJS)) else { continue }
                let f = r.components(separatedBy: "||")
                guard f.count >= 6 else { continue }
                let track = BrowserTrack(browser: b, win: t.win, tab: t.tab, url: t.url,
                                         title: f[1], artist: f[2], artwork: f[3], playing: f[0] == "1",
                                         position: Double(f[4]) ?? 0, duration: Double(f[5]) ?? 0, stamp: Date())
                if track.playing { return track }
                // tab yang di-pause tetap ditampilkan agar bisa di-resume dari notch
                if fallback == nil, !preferredKey.isEmpty, (track.title + "|" + track.artist) == preferredKey {
                    fallback = track
                }
            }
        }
        return fallback
    }

    /// Posisi window/tab bisa berubah (urutan z), jadi cari ulang berdasarkan URL.
    private static func locate(_ t: BrowserTrack) -> (win: Int, tab: Int) {
        if let m = listTabs(t.browser).first(where: { $0.url == t.url }) { return (m.win, m.tab) }
        return (t.win, t.tab)
    }

    // MARK: Kontrol
    static func control(_ t: BrowserTrack, command: String) {
        let js: String
        switch command {
        case "playpause": js = playPauseJS
        case "next track": js = nextJS
        case "previous track": js = prevJS
        default: return
        }
        let pos = locate(t)
        _ = run(jsScript(t.browser, win: pos.win, tab: pos.tab, js: js))
    }

    // MARK: Fokus ke tab
    static func focus(_ t: BrowserTrack) {
        let pos = locate(t)
        let src: String
        if t.browser.isChromium {
            src = """
            tell application id "\(t.browser.bundleID)"
                activate
                set active tab index of window \(pos.win) to \(pos.tab)
                set index of window \(pos.win) to 1
            end tell
            """
        } else {
            src = """
            tell application id "\(t.browser.bundleID)"
                activate
                set current tab of window \(pos.win) to tab \(pos.tab) of window \(pos.win)
                set index of window \(pos.win) to 1
            end tell
            """
        }
        _ = run(src)
    }

    // MARK: Izin Automation
    static func isInstalled(_ b: Browser) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: b.bundleID) != nil
    }
    static func isRunningPublic(_ b: Browser) -> Bool { isRunning(b) }

    /// noErr = diizinkan, -1743 = ditolak, -600 = app belum berjalan
    static func permissionStatus(_ b: Browser, ask: Bool) -> OSStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: b.bundleID)
        guard let desc = target.aeDesc else { return -1 }
        return AEDeterminePermissionToAutomateTarget(desc, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask)
    }
}
