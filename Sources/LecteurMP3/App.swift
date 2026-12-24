import SwiftUI

@main
struct LecteurMP3App: App {
    @StateObject private var player = Player()
    @StateObject private var store = PlaylistStore()

    var body: some Scene {
        Window("Lecteur MP3", id: "main") {
            ContentView()
                .environmentObject(player)
                .environmentObject(store)
                .frame(minWidth: 640, minHeight: 400)
        }
    }
}
