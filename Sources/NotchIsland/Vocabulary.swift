import Foundation
import SwiftUI

struct SavedWord: Codable, Identifiable, Equatable {
    var word: String
    var translation: String?
    var definition: String?
    var pos: String?
    var added: Date
    var interval: Int = 0          // hari sampai ulasan berikutnya
    var due: Date
    var reviews: Int = 0
    var id: String { word }
}

struct LookupState: Equatable {
    var word: String
    var pos: String? = nil
    var definition: String? = nil
    var translation: String? = nil
    var loading: Bool = true
    var saved: Bool = false
}

/// Kosakata tersimpan + pengulangan berjarak sederhana + streak harian.
final class VocabStore: ObservableObject {
    static let shared = VocabStore()

    @Published var words: [SavedWord] = []
    @Published var streak = 0
    @Published var reviewedToday = 0

    private let d = UserDefaults.standard
    private let key = "vocabWords"

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private func dayKey(_ date: Date = Date()) -> String { Self.dayFormatter.string(from: date) }

    init() {
        if let data = d.data(forKey: key), let w = try? JSONDecoder().decode([SavedWord].self, from: data) { words = w }
        streak = d.integer(forKey: "vocabStreak")
        let last = d.string(forKey: "vocabLastDay") ?? ""
        if !last.isEmpty, last != dayKey(), last != dayKey(Date().addingTimeInterval(-86400)) {
            streak = 0
            d.set(0, forKey: "vocabStreak")
        }
        reviewedToday = d.string(forKey: "vocabReviewDay") == dayKey() ? d.integer(forKey: "vocabReviewCount") : 0
    }

    private func save() {
        if let data = try? JSONEncoder().encode(words) { d.set(data, forKey: key) }
    }

    private func touchStreak() {
        let today = dayKey()
        let last = d.string(forKey: "vocabLastDay") ?? ""
        if last == today { return }
        streak = (last == dayKey(Date().addingTimeInterval(-86400))) ? streak + 1 : 1
        d.set(streak, forKey: "vocabStreak")
        d.set(today, forKey: "vocabLastDay")
    }

    func contains(_ w: String) -> Bool { words.contains { $0.word == w } }

    func add(_ w: SavedWord) {
        guard !contains(w.word) else { return }
        words.insert(w, at: 0)
        save()
        touchStreak()
    }

    func remove(_ w: String) { words.removeAll { $0.word == w }; save() }
    func clear() { words = []; save() }

    var due: [SavedWord] { words.filter { $0.due <= Date() }.sorted { $0.due < $1.due } }

    func review(_ word: String, known: Bool) {
        guard let i = words.firstIndex(where: { $0.word == word }) else { return }
        var w = words[i]
        w.reviews += 1
        if known {
            w.interval = max(1, w.interval * 2)
            w.due = Calendar.current.date(byAdding: .day, value: w.interval, to: Date()) ?? Date()
        } else {
            w.interval = 0
            w.due = Date().addingTimeInterval(600)     // muncul lagi sebentar lagi
        }
        words[i] = w
        reviewedToday += 1
        d.set(dayKey(), forKey: "vocabReviewDay")
        d.set(reviewedToday, forKey: "vocabReviewCount")
        touchStreak()
        save()
    }
}

/// Arti kata: definisi Inggris (Free Dictionary API / Wiktionary) + terjemahan Indonesia (MyMemory).
enum WordLookup {
    struct Result {
        var word: String
        var pos: String?
        var definition: String?
        var translation: String?
    }

    static func clean(_ raw: String) -> String {
        var s = raw.lowercased().trimmingCharacters(
            in: CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines).union(.symbols))
        if s.hasSuffix("\u{2019}s") || s.hasSuffix("'s") { s = String(s.dropLast(2)) }
        return s
    }

    static func lookup(_ raw: String, completion: @escaping (Result) -> Void) {
        let w = clean(raw)
        guard !w.isEmpty else { return }
        var def: WordOfDayService.DefInfo?
        var tr: String?
        let group = DispatchGroup()
        group.enter()
        WordOfDayService.fetchDefinition(w) { def = $0; group.leave() }
        group.enter()
        translate(w) { tr = $0; group.leave() }
        group.notify(queue: .main) {
            completion(Result(word: w, pos: def?.pos, definition: def?.definition, translation: tr))
        }
    }

    private static func translate(_ word: String, done: @escaping (String?) -> Void) {
        guard var c = URLComponents(string: "https://api.mymemory.translated.net/get") else { done(nil); return }
        c.queryItems = [URLQueryItem(name: "q", value: word), URLQueryItem(name: "langpair", value: "en|id")]
        guard let url = c.url else { done(nil); return }
        URLSession.shared.dataTask(with: URLRequest(url: url, timeoutInterval: 8)) { data, _, _ in
            guard let data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rd = root["responseData"] as? [String: Any],
                  let t = (rd["translatedText"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !t.isEmpty, !t.uppercased().contains("MYMEMORY"),
                  t.lowercased() != word.lowercased() else { done(nil); return }
            done(t.lowercased())
        }.resume()
    }
}

/// Tata letak yang membungkus ke baris berikutnya (untuk kata-kata lirik yang bisa diketuk).
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > maxW && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}
