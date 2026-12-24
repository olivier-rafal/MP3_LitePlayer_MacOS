import SwiftUI

struct ContentView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: PlaylistStore

    @State private var loaded: [URL] = []        // dernier dossier ouvert ou déposé
    @State private var shown: Playlist.ID?       // nil : « En cours »
    @State private var selection = Set<Int>()
    @State private var renaming: Playlist.ID?
    @State private var newName = ""

    private var playlist: Playlist? { store.playlists.first { $0.id == shown } }
    private var rows: [URL] { playlist?.paths.map { URL(fileURLWithPath: $0) } ?? loaded }

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                sidebar
            } detail: {
                trackList
            }
            Divider()
            Controls()
        }
        .dropDestination(for: URL.self) { urls, _ in open(urls) }
        .toolbar { Button("Ouvrir…", systemImage: "folder", action: choose) }
        .onChange(of: shown) { selection = [] }
        .alert("Renommer la playlist", isPresented: Binding(get: { renaming != nil },
                                                             set: { if !$0 { renaming = nil } })) {
            TextField("Nom", text: $newName)
            Button("OK") {
                if let renaming, !newName.isEmpty { store.update(renaming) { $0.name = newName } }
            }
            Button("Annuler", role: .cancel) {}
        }
    }

    private var sidebar: some View {
        List(selection: Binding(get: { Optional(shown) }, set: { shown = $0 ?? nil })) {
            Label("En cours", systemImage: "music.note.list").tag(Playlist.ID?.none)
            Section("Playlists") {
                ForEach(store.playlists) { item in
                    Label(item.name, systemImage: "list.bullet")
                        .tag(Optional(item.id))
                        .contextMenu {
                            Button("Renommer…") { newName = item.name; renaming = item.id }
                            Button("Supprimer", role: .destructive) {
                                if shown == item.id { shown = nil }
                                store.playlists.removeAll { $0.id == item.id }
                            }
                        }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button("Nouvelle playlist", systemImage: "plus") { shown = store.create() }
                .buttonStyle(.borderless)
                .padding(8)
        }
    }

    private var trackList: some View {
        List(selection: $selection) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, url in
                row(url).tag(index)
            }
            .onMove(perform: shown == nil ? nil : { from, to in
                selection = []
                edit { $0.paths.move(fromOffsets: from, toOffset: to) }
            })
        }
        .contextMenu(forSelectionType: Int.self) { indexes in
            menu(for: indexes.sorted().filter(rows.indices.contains))
        } primaryAction: { indexes in
            if let index = indexes.first { player.play(rows, startingAt: index) }
        }
        .overlay {
            if rows.isEmpty {
                Text(shown == nil ? "Glissez un dossier ou des MP3 ici"
                                  : "Playlist vide : clic droit sur des morceaux pour les ajouter")
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
    }

    private func row(_ url: URL) -> some View {
        let exists = FileManager.default.fileExists(atPath: url.path)
        return HStack {
            Image(systemName: "speaker.wave.2.fill").opacity(url == player.current ? 1 : 0)
            Text(url.deletingPathExtension().lastPathComponent)
            Spacer()
            Text(exists ? url.deletingLastPathComponent().lastPathComponent : "introuvable")
                .foregroundStyle(exists ? Color.secondary : Color.red)
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private func menu(for indexes: [Int]) -> some View {
        if !indexes.isEmpty {
            let urls = indexes.map { rows[$0] }
            Menu("Ajouter à la playlist") {
                ForEach(store.playlists) { item in
                    Button(item.name) { store.update(item.id) { $0.paths += urls.map(\.path) } }
                }
                Divider()
                Button("Nouvelle playlist") { _ = store.create(with: urls) }
            }
            if shown != nil {
                Button("Retirer de la playlist") {
                    selection = []
                    edit { $0.paths.remove(atOffsets: IndexSet(indexes)) }
                }
            }
        }
    }

    private func edit(_ change: (inout Playlist) -> Void) {
        if let shown { store.update(shown, change) }
    }

    @discardableResult
    private func open(_ urls: [URL]) -> Bool {
        let found = Scanner.mp3s(in: urls)
        guard !found.isEmpty else {
            player.message = "Aucun MP3 trouvé"
            return false
        }
        loaded = found
        shown = nil
        selection = []
        player.play(found)
        return true
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.mp3]
        if panel.runModal() == .OK { open(panel.urls) }
    }
}

struct Controls: View {
    @EnvironmentObject var player: Player

    var body: some View {
        VStack(spacing: 6) {
            Text(player.message ?? player.current?.deletingPathExtension().lastPathComponent ?? "—")
                .lineLimit(1)
            HStack {
                Text(clock(player.time)).monospacedDigit()
                Slider(value: Binding(get: { player.time }, set: { player.seek(to: $0) }),
                       in: 0...max(player.duration, 1))
                Text(clock(player.duration)).monospacedDigit()
            }
            HStack(spacing: 20) {
                Toggle(isOn: $player.shuffled) { Image(systemName: "shuffle") }
                    .toggleStyle(.button)
                    .help("Lecture aléatoire")
                Button(action: player.previous) { Image(systemName: "backward.fill") }
                Button(action: player.toggle) {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").frame(width: 20)
                }
                Button(action: player.next) { Image(systemName: "forward.fill") }
                Image(systemName: "speaker.wave.2")
                Slider(value: $player.volume, in: 0...1).frame(width: 100)
            }
        }
        .padding(10)
    }

    private func clock(_ seconds: TimeInterval) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}
