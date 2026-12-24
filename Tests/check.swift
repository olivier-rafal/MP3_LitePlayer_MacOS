// Vérifie la logique, le lecteur (sans son) et les playlists, sans Xcode : ./build.sh test
import Foundation

@main
enum Check {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["10.mp3", "2.MP3", "sub/1.mp3", "note.txt", ".cache.mp3"] {
            let url = root.appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Data().write(to: url)
        }
        let found = Scanner.mp3s(in: [root, root]).map(\.lastPathComponent)
        precondition(found == ["2.MP3", "10.mp3", "1.mp3"], "scan : \(found)")

        var queue = PlayQueue()
        queue.load(count: 50, start: 7, shuffled: true)
        precondition(queue.current == 7 && queue.order.sorted() == Array(0..<50))
        precondition(queue.next() && queue.previous() && queue.current == 7)
        queue.setShuffled(false)
        precondition(queue.current == 7 && queue.order == Array(0..<50))
        queue.load(count: 1, start: nil, shuffled: false)
        precondition(!queue.next() && !queue.previous())
        try checkPlayer(in: root)
        try checkStore(in: root)
        print("OK")
    }

    /// Les fichiers illisibles sont sautés dans le bon sens, sans fausse lecture.
    static func checkPlayer(in root: URL) throws {
        let bad = root.appending(path: "10.mp3")   // vide, donc illisible
        let short = try silence(0.3, at: root.appending(path: "court.wav"))
        let long = try silence(30, at: root.appending(path: "long.wav"))
        let player = Player()
        player.shuffled = false
        player.volume = 0
        defer { ["shuffled", "volume"].forEach(UserDefaults.standard.removeObject) }

        player.play([short, bad])
        precondition(player.isPlaying && player.current == short)
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        precondition(!player.isPlaying && player.message != nil, "fin de liste illisible")

        player.play([short, bad, long], startingAt: 2)
        player.previous()
        precondition(player.current == short && player.isPlaying, "précédent bloqué")
        player.next()
        precondition(player.current == long, "suivant")

        player.play([long, bad])
        player.next()
        precondition(player.current == long && player.isPlaying, "suivant sans morceau lisible")

        player.play([bad])
        precondition(player.current == nil && !player.isPlaying, "liste entièrement illisible")
    }

    static func checkStore(in root: URL) throws {
        let file = root.appending(path: "data/playlists.json")
        let store = PlaylistStore(file: file)
        _ = store.create(with: [file])
        precondition(store.error == nil && PlaylistStore(file: file).playlists == store.playlists)
        // Dossier impossible à créer : « note.txt » est un fichier.
        let blocked = PlaylistStore(file: root.appending(path: "note.txt/playlists.json"))
        _ = blocked.create()
        precondition(blocked.error != nil, "échec d'enregistrement silencieux")
    }

    /// WAV muet : 8 kHz, mono, 16 bits.
    static func silence(_ seconds: Double, at url: URL) throws -> URL {
        let size = Int(8000 * seconds) * 2
        var data = Data()
        func int(_ value: Int, _ bytes: Int) {
            for i in 0..<bytes { data.append(UInt8(value >> (8 * i) & 255)) }
        }
        data += Data("RIFF".utf8); int(36 + size, 4)
        data += Data("WAVEfmt ".utf8); int(16, 4); int(1, 2); int(1, 2)
        int(8000, 4); int(16000, 4); int(2, 2); int(16, 2)
        data += Data("data".utf8); int(size, 4)
        try (data + Data(count: size)).write(to: url)
        return url
    }
}
