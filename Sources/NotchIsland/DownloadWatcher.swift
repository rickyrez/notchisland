import Foundation

/// Memantau folder unduhan: file sementara (.crdownload, .download, .part, ...) = sedang mengunduh.
final class DownloadWatcher {
    struct Result {
        var activeNames: [String] = []
        var speed: Double = 0            // byte/detik (jumlah semua unduhan)
        var finished: [String] = []
    }

    private static let partialExts: Set<String> = ["crdownload", "download", "part", "opdownload", "partial"]
    private var last: [String: (size: Int64, t: Date)] = [:]

    static var folder: URL {
        let p = Pref.string("dlPath", "")
        if !p.isEmpty { return URL(fileURLWithPath: p) }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")
    }

    func poll() -> Result {
        var r = Result()
        let fm = FileManager.default
        let dir = Self.folder
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
                                                      options: [.skipsHiddenFiles]) else { return r }
        let now = Date()
        var current: [String: Int64] = [:]
        for u in items where Self.partialExts.contains(u.pathExtension.lowercased()) {
            let isDir = (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            var size: Int64 = 0
            if isDir {
                if let en = fm.enumerator(at: u, includingPropertiesForKeys: [.fileSizeKey]) {
                    for case let f as URL in en {
                        size += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
                    }
                }
            } else {
                size = Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
            current[u.lastPathComponent] = size
        }

        for (name, size) in current {
            r.activeNames.append(name)
            if let prev = last[name] {
                let dt = now.timeIntervalSince(prev.t)
                if dt > 0, size >= prev.size { r.speed += Double(size - prev.size) / dt }
            }
        }
        for (name, _) in last where current[name] == nil {
            let base = (name as NSString).deletingPathExtension
            if fm.fileExists(atPath: dir.appendingPathComponent(base).path) { r.finished.append(base) }
        }
        last = current.mapValues { ($0, now) }
        return r
    }
}
