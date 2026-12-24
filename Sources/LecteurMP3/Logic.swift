// Logique sans interface : recherche des MP3, ordre de lecture, playlists.
import Foundation

enum Scanner {
    /// MP3 contenus dans les éléments donnés (fichiers ou dossiers, sous-dossiers compris).
    static func mp3s(in urls: [URL]) -> [URL] {
        var seen = Set<String>()
        return urls.flatMap(files).filter { seen.insert($0.path).inserted }
    }

    private static func files(at url: URL) -> [URL] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return [] }
        if !isDirectory.boolValue { return isMP3(url) ? [url] : [] }
        let found = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil,
                                                   options: [.skipsHiddenFiles])
        return (found?.compactMap { $0 as? URL }.filter(isMP3) ?? []).sorted(by: precedes)
    }

    private static func isMP3(_ url: URL) -> Bool { url.pathExtension.lowercased() == "mp3" }

    /// Par dossier puis par nom, avec 2 avant 10.
    private static func precedes(_ a: URL, _ b: URL) -> Bool {
        let folders = a.deletingLastPathComponent().path
            .localizedStandardCompare(b.deletingLastPathComponent().path)
        if folders != .orderedSame { return folders == .orderedAscending }
        return a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
    }
}

/// Ordre de lecture d'une liste de `count` morceaux, désignés par leur index.
struct PlayQueue {
    private(set) var order: [Int] = []
    private(set) var position = 0

    var current: Int? { order.indices.contains(position) ? order[position] : nil }

    /// `start` nil : commence au début (ou au hasard en mode aléatoire).
    mutating func load(count: Int, start: Int?, shuffled: Bool) {
        order = Array(0..<count)
        position = start ?? 0
        if shuffled {
            order.shuffle()
            if let start, let i = order.firstIndex(of: start) { order.swapAt(0, i) }
            position = 0
        }
    }

    mutating func setShuffled(_ shuffled: Bool) {
        load(count: order.count, start: current, shuffled: shuffled)
    }

    mutating func next() -> Bool {
        guard position + 1 < order.count else { return false }
        position += 1
        return true
    }

    mutating func previous() -> Bool {
        guard position > 0 else { return false }
        position -= 1
        return true
    }
}

struct Playlist: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var paths: [String] = []
}
