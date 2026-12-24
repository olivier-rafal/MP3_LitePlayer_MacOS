import AVFoundation
import MediaPlayer

final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var current: URL?
    @Published private(set) var isPlaying = false
    @Published var time: TimeInterval = 0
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
            self.time = audio.currentTime
        }
    }

    func play(_ list: [URL], startingAt start: Int? = nil) {
        guard !list.isEmpty else { return }
        tracks = list
        queue.load(count: list.count, start: start, shuffled: shuffled)
        startCurrent()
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
        if queue.next() { startCurrent() }
    }

    func previous() {
        if time <= 3, queue.previous() { startCurrent() } else { seek(to: 0) }
    }

    func seek(to seconds: TimeInterval) {
        audio?.currentTime = seconds
        time = seconds
        updateNowPlaying()
    }

    /// Lit le morceau courant ; saute les fichiers illisibles ou disparus.
    private func startCurrent() {
        message = nil
        while let index = queue.current {
            let url = tracks[index]
            if let player = try? AVAudioPlayer(contentsOf: url) {
                audio?.stop()
                audio = player
                player.delegate = self
                player.volume = Float(volume)
                current = url
                duration = player.duration
                time = 0
                resume()
                return
            }
            message = "Fichier illisible : \(url.lastPathComponent)"
            if !queue.next() { break }
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if queue.next() {
            startCurrent()
        } else {
            isPlaying = false
            time = 0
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
