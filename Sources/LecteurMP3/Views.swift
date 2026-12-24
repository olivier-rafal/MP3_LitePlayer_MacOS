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
                row(url, selected: selection.contains(index)).tag(index)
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
                VStack(spacing: 12) {
                    Image(systemName: "music.note")
                        .font(.system(size: 40))
                        .foregroundStyle(Color.accentColor)
                    Text(shown == nil ? "Glissez un dossier ou des MP3 ici"
                                      : "Playlist vide : glissez des MP3 ici, ou clic droit sur des morceaux")
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
        }
    }

    private func row(_ url: URL, selected: Bool) -> some View {
        let exists = !missing.contains(url)
        let playing = url == player.current
        return HStack {
            Image(systemName: "speaker.wave.2.fill")
                .foregroundStyle(selected ? Color.primary : Color.accentColor)
                .opacity(playing ? 1 : 0)
            Text(url.deletingPathExtension().lastPathComponent)
                .fontWeight(playing ? .semibold : .regular)
            Spacer()
            Text(exists ? url.deletingLastPathComponent().lastPathComponent : "introuvable")
                .foregroundStyle(exists ? Color.secondary : Color.red)
        }
        .lineLimit(1)
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(Color.accentColor.opacity(playing && !selected ? 0.16 : 0),
                    in: RoundedRectangle(cornerRadius: 6))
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
        HStack(spacing: 14) {
            Image(systemName: "music.note")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            // Largeur fixe, pour que les boutons ne bougent pas d'un morceau à l'autre.
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold).help(title)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).help(subtitle)
            }
            .lineLimit(1)
            .frame(width: 150, alignment: .leading)

            Button(action: player.previous) { icon("backward.end.fill") }
                .help("Piste précédente")
                .accessibilityLabel("Piste précédente")
            Button(action: player.toggle) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.accentColor, in: Circle())
                    .contentShape(Circle())
            }
            .help(player.isPlaying ? "Pause" : "Lecture")
            .accessibilityLabel(player.isPlaying ? "Pause" : "Lecture")
            Button(action: player.next) { icon("forward.end.fill") }
                .help("Piste suivante")
                .accessibilityLabel("Piste suivante")

            Progress(player: player, clock: player.clock)

            Button { player.shuffled.toggle() } label: {
                icon("shuffle")
                    .foregroundStyle(player.shuffled ? Color.accentColor : Color.secondary)
                    .background(Color.accentColor.opacity(player.shuffled ? 0.16 : 0),
                                in: RoundedRectangle(cornerRadius: 6))
            }
            .help("Lecture aléatoire")
            .accessibilityLabel("Lecture aléatoire")
            .accessibilityAddTraits(player.shuffled ? .isSelected : [])
            HStack(spacing: 6) {
                Image(systemName: "speaker.wave.2").foregroundStyle(.secondary).accessibilityHidden(true)
                Slider(value: $player.volume, in: 0...1)
                    .frame(width: 70)
                    .help("Volume")
                    .accessibilityLabel("Volume")
            }
        }
        .buttonStyle(.plain)
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var title: String {
        player.current?.deletingPathExtension().lastPathComponent ?? "Aucun morceau"
    }

    /// Le dossier du morceau, ou le message du moment s'il y en a un.
    private var subtitle: String {
        player.message ?? player.current?.deletingLastPathComponent().lastPathComponent ?? " "
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.title3)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
    }
}

struct Progress: View {
    let player: Player
    @ObservedObject var clock: Clock

    var body: some View {
        HStack {
            Text(format(clock.time))
            Slider(value: Binding(get: { clock.time }, set: { player.seek(to: $0) }),
                   in: 0...max(player.duration, 1))
                .disabled(player.current == nil)
                .accessibilityLabel("Position")
            Text(format(player.duration))
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    private func format(_ seconds: TimeInterval) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}
