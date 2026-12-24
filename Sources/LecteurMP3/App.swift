import SwiftUI
import UniformTypeIdentifiers

@main
enum Main {
    static func main() {
        // Accent orange pour cette app seulement ; à fixer avant qu'AppKit ne lise ses couleurs.
        let defaults = UserDefaults.standard
        var domain = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        domain["AppleAccentColor"] = 1
        defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
        LecteurMP3App.main()
    }
}

struct LecteurMP3App: App {
    @NSApplicationDelegateAdaptor private var app: AppDelegate
    @StateObject private var store = PlaylistStore()

    var body: some Scene {
        Window("Lecteur MP3", id: "main") {
            ContentView()
                .environmentObject(app)
                .environmentObject(app.player)
                .environmentObject(store)
                .frame(minWidth: 700, minHeight: 400)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Ouvrir…", action: app.choose).keyboardShortcut("o")
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let player = Player()
    /// Éléments à ouvrir, venus du Finder ou du panneau ; ContentView les prend en charge.
    @Published var opened: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Espace = lecture/pause, sauf pendant une saisie ou dans une boîte de dialogue.
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [player] event in
            guard event.charactersIgnoringModifiers == " ",
                  event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]),
                  let window = event.window, !(window is NSPanel), window.attachedSheet == nil,
                  !(window.firstResponder is NSText) else { return event }
            if !event.isARepeat { player.toggle() }
            return nil
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        opened += urls
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.mp3]
        if panel.runModal() == .OK { opened += panel.urls }
    }
}
