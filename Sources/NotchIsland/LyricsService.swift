import Foundation

struct LyricLine: Equatable {
    let time: Double
    let text: String
}

/// Mengambil lirik tersinkron (format LRC) dari LRCLIB (https://lrclib.net), database lirik publik.
/// Lirik tidak disimpan di dalam aplikasi; hanya diambil saat lagu diputar dan di-cache di memori.
enum LyricsService {
    private static var cache: [String: [LyricLine]] = [:]
    private static let lock = NSLock()

    static func fetch(title: String, artist: String, duration: Double,
                      completion: @escaping ([LyricLine]) -> Void) {
        var t = clean(title)
        var a = clean(artist)
        // Judul YouTube biasanya "Artis - Lagu" dan artis kosong
        if a.isEmpty {
            let parts = t.components(separatedBy: " - ")
            if parts.count >= 2 { a = parts[0]; t = parts[1...].joined(separator: " - ") }
        }
        let key = (a + "|" + t).lowercased()
        lock.lock(); let hit = cache[key]; lock.unlock()
        if let hit { completion(hit); return }

        search([("track_name", t), ("artist_name", a)], duration: duration) { lines in
            if let lines { store(key, lines); completion(lines); return }
            search([("q", a + " " + t)], duration: duration) { lines in
                let r = lines ?? []
                store(key, r)
                completion(r)
            }
        }
    }

    private static func store(_ key: String, _ lines: [LyricLine]) {
        lock.lock(); cache[key] = lines; lock.unlock()
    }

    private static func search(_ items: [(String, String)], duration: Double,
                               done: @escaping ([LyricLine]?) -> Void) {
        guard var c = URLComponents(string: "https://lrclib.net/api/search") else { done(nil); return }
        c.queryItems = items.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = c.url else { done(nil); return }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("NotchIsland/1.0 (personal use)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { done(nil); return }
            let cands = arr.filter { ($0["syncedLyrics"] as? String)?.isEmpty == false }
            let diff: ([String: Any]) -> Double = { abs(($0["duration"] as? Double ?? 9999) - duration) }
            let ranked = duration > 0 ? cands.sorted { diff($0) < diff($1) } : cands
            for c in ranked {
                // versi rekaman yang durasinya beda jauh = intro/offset beda = lirik tidak sinkron
                if duration > 0 && diff(c) > 4 { break }
                guard let lrc = c["syncedLyrics"] as? String else { continue }
                let lines = parseLRC(lrc)
                if lines.isEmpty { continue }
                if duration > 0, let last = lines.last, last.time > duration + 8 { continue }
                done(lines)
                return
            }
            done(nil)
        }.resume()
    }

    static func parseLRC(_ lrc: String) -> [LyricLine] {
        guard let re = try? NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{1,2}(?:[.:]\\d{1,3})?)\\]") else { return [] }
        var out: [LyricLine] = []
        for raw in lrc.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let ms = re.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = ms.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            for m in ms {
                let mnt = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                out.append(LyricLine(time: mnt * 60 + sec, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    private static func clean(_ s: String) -> String {
        var r = s
        for pat in ["\\(.*?\\)", "\\[.*?\\]", "(?i)\\s*-\\s*topic$", "(?i)vevo$",
                    "(?i)official\\s+(music\\s+)?(video|audio|lyric video)"] {
            r = r.replacingOccurrences(of: pat, with: "", options: .regularExpression)
        }
        return r.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
