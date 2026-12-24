import SwiftUI

struct ContentView: View {
    @EnvironmentObject var app: AppDelegate
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: PlaylistStore

    @State private var loaded: [URL] = []        // dernier dossier ouvert ou déposé
    @State private var shown: Playlist.ID?       // nil : « En cours »
    @State private var selection = Set<Int>()
    @State private var renaming: Playlist.ID?
    @State private var newName = ""
    @State private var missing = Set<URL>()      // fichiers affichés mais introuvables
    @State private var opening: Task<Void, Never>?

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
        .dropDestination(for: URL.self) { urls, _ in
            if let shown { add(urls, to: shown) } else { open(urls) }
            return true
        }
        .onChange(of: app.opened, initial: true) {
            guard !app.opened.isEmpty else { return }
            open(app.opened)
            app.opened = []
        }
        .task(id: Checked(urls: rows, current: player.current)) {
            let urls = rows
            let found = await Task.detached {
                Set(urls.filter { !FileManager.default.fileExists(atPath: $0.path) })
            }.value
            if !Task.isCancelled { missing = found }
        }
        .alert("Playlists non enregistrées", isPresented: Binding(get: { store.error != nil },
                                                                  set: { if !$0 { store.error = nil } })) {
        } message: {
            Text(store.error ?? "")
        }
        .toolbar { Button("Ouvrir…", systemImage: "folder", action: app.choose) }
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
                                  : "Playlist vide : glissez des MP3 ici, ou clic droit sur des morceaux")
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
    }

    private func row(_ url: URL) -> some View {
        let exists = !missing.contains(url)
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

    /// Remplace « En cours » et lance la lecture ; la dernière ouverture demandée l'emporte.
    private func open(_ urls: [URL]) {
        opening?.cancel()
        opening = Task { @MainActor in
            let found = await scan(urls)
            guard !Task.isCancelled, !found.isEmpty else { return }
            loaded = found
            shown = nil
            selection = []
            player.play(found)
        }
    }

    private func add(_ urls: [URL], to id: Playlist.ID) {
        Task { @MainActor in
            let found = await scan(urls)
            if !found.isEmpty { store.update(id) { $0.paths += found.map(\.path) } }
        }
    }

    /// Cherche les MP3 en arrière-plan, pour ne pas figer la fenêtre.
    @MainActor
    private func scan(_ urls: [URL]) async -> [URL] {
        player.message = "Recherche des MP3…"
        let found = await Task.detached { Scanner.mp3s(in: urls) }.value
        if !Task.isCancelled { player.message = found.isEmpty ? "Aucun MP3 trouvé" : nil }
        return found
    }
}

/// Ce qui déclenche une nouvelle vérification des fichiers : la liste ou le morceau change.
private struct Checked: Equatable {
    let urls: [URL]
    let current: URL?
}

struct Controls: View {
    @EnvironmentObject var player: Player

    var body: some View {
        VStack(spacing: 6) {
            Text(player.current?.deletingPathExtension().lastPathComponent ?? "—")
                .lineLimit(1)
            // Ligne toujours présente, pour que la fenêtre ne bouge pas quand un message apparaît.
            Text(player.message ?? " ")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Progress(player: player, clock: player.clock)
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
}

struct Progress: View {
    let player: Player
    @ObservedObject var clock: Clock

    var body: some View {
        HStack {
            Text(format(clock.time)).monospacedDigit()
            Slider(value: Binding(get: { clock.time }, set: { player.seek(to: $0) }),
                   in: 0...max(player.duration, 1))
                .disabled(player.current == nil)
            Text(format(player.duration)).monospacedDigit()
        }
    }

    private func format(_ seconds: TimeInterval) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}
