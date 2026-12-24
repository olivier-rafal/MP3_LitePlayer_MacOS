import Foundation

final class PlaylistStore: ObservableObject {
    @Published var playlists: [Playlist] = [] {
        didSet { save() }
    }

    private let file = URL.applicationSupportDirectory.appending(path: "LecteurMP3/playlists.json")

    init() {
        guard let data = try? Data(contentsOf: file) else { return }
        if let saved = try? JSONDecoder().decode([Playlist].self, from: data) {
            playlists = saved
        } else {
            // Fichier abîmé : on le met de côté au lieu de l'écraser.
            try? FileManager.default.moveItem(at: file, to: file.appendingPathExtension("bak-\(UUID())"))
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? JSONEncoder().encode(playlists).write(to: file, options: .atomic)
    }

    func create(with urls: [URL] = []) -> Playlist.ID {
        var number = playlists.count + 1
        while playlists.contains(where: { $0.name == "Playlist \(number)" }) { number += 1 }
        let playlist = Playlist(name: "Playlist \(number)", paths: urls.map(\.path))
        playlists.append(playlist)
        return playlist.id
    }

    func update(_ id: Playlist.ID, _ change: (inout Playlist) -> Void) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        change(&playlists[i])
    }
}
