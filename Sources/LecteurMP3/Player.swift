import AVFoundation
import MediaPlayer

/// Position de lecture, à part pour que seule la barre de progression se redessine.
final class Clock: ObservableObject {
    @Published var time: TimeInterval = 0
}

final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var current: URL?
    @Published private(set) var isPlaying = false
    let clock = Clock()
    @Published private(set) var duration: TimeInterval = 0
    @Published var message: String?
    @Published var shuffled = UserDefaults.standard.bool(forKey: "shuffled") {
        didSet {
            queue.setShuffled(shuffled)
            UserDefaults.standard.set(shuffled, forKey: "shuffled")
        }
    }
    @Published var volume = UserDefaults.standard.object(forKey: "volume") as? Double ?? 0.8 {
        didSet {
            audio?.volume = Float(volume)
            UserDefaults.standard.set(volume, forKey: "volume")
        }
    }

    private var tracks: [URL] = []
    private var queue = PlayQueue()
    private var audio: AVAudioPlayer?
    private var timer: Timer?

    override init() {
        super.init()
        setUpMediaKeys()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, self.isPlaying, let audio = self.audio else { return }
            self.clock.time = audio.currentTime
        }
    }

    func play(_ list: [URL], startingAt start: Int? = nil) {
        guard !list.isEmpty else { return }
        tracks = list
        queue.load(count: list.count, start: start, shuffled: shuffled)
        message = nil
        if !startCurrent() && !move({ $0.next() }) { stop() }
    }

    func toggle() { isPlaying ? pause() : resume() }

    func resume() {
        guard let audio else { return }
        isPlaying = audio.play()
        updateNowPlaying()
    }

    func pause() {
        audio?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func next() {
        message = nil
        move { $0.next() }
    }

    func previous() {
        message = nil
        if clock.time > 3 || !move({ $0.previous() }) { seek(to: 0) }
    }

    func seek(to seconds: TimeInterval) {
        guard let audio else { return }
        audio.currentTime = seconds
        clock.time = seconds
        updateNowPlaying()
    }

    /// Avance (ou recule) jusqu'au prochain morceau lisible ; sinon, reste sur place.
    @discardableResult
    private func move(_ step: (inout PlayQueue) -> Bool) -> Bool {
        let start = queue
        while step(&queue) {
            if startCurrent() { return true }
        }
        queue = start
        return false
    }

    /// Lit le morceau courant ; renvoie false s'il est illisible ou a disparu.
    private func startCurrent() -> Bool {
        guard let index = queue.current else { return false }
        let url = tracks[index]
        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            message = "Fichier illisible : \(url.lastPathComponent)"
            return false
        }
        audio?.stop()
        audio = player
        player.delegate = self
        player.volume = Float(volume)
        current = url
        duration = player.duration
        clock.time = 0
        resume()
        return true
    }

    private func stop() {
        audio?.stop()
        audio = nil
        current = nil
        isPlaying = false
        duration = 0
        clock.time = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard player === audio else { return }
        message = nil
        if !move({ $0.next() }) {
            isPlaying = false
            clock.time = 0
            updateNowPlaying()
        }
    }

    private func setUpMediaKeys() {
        let center = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping (Player) -> Void) {
            command.addTarget { [weak self] _ in
                guard let self else { return .commandFailed }
                action(self)
                return .success
            }
        }
        on(center.playCommand) { $0.resume() }
        on(center.pauseCommand) { $0.pause() }
        on(center.togglePlayPauseCommand) { $0.toggle() }
        on(center.nextTrackCommand) { $0.next() }
        on(center.previousTrackCommand) { $0.previous() }
    }

    private func updateNowPlaying() {
        guard let current else { return }
        let info = MPNowPlayingInfoCenter.default()
        info.nowPlayingInfo = [
            MPMediaItemPropertyTitle: current.deletingPathExtension().lastPathComponent,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: audio?.currentTime ?? 0,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        info.playbackState = isPlaying ? .playing : .paused
    }
}
