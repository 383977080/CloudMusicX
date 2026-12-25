import AVFoundation
import MediaPlayer
import Observation

@Observable @MainActor
final class Player {
    private(set) var queue = PlayQueue()
    private(set) var favorites = Player.read("favorites")
    private(set) var history = Player.read("history")
    private(set) var gateway = UserDefaults.standard.string(forKey: "gateway") ?? ""
    private(set) var position = 0.0
    private(set) var duration = 0.0
    private(set) var playing = false
    private(set) var loading = false
    var errorMessage: String?
    var current: Song? { queue.current }
    var catalog: Catalog { Catalog(gateway: gateway) }

    @ObservationIgnored private let audio = AVPlayer()
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var observation: NSKeyValueObservation?
    @ObservationIgnored private var clock: Any?
    @ObservationIgnored private var events: [NSObjectProtocol] = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var ended = false
    @ObservationIgnored private var resumeAfterInterruption = false

    // One player lives for the entire app session.
    init() {
        let interval = CMTime(seconds: 0.35, preferredTimescale: 600)
        clock = audio.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        let center = NotificationCenter.default
        for event in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification] {
            events.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, let item = note.object as? AVPlayerItem, item === self.audio.currentItem else { return }
                    if event == AVPlayerItem.didPlayToEndTimeNotification {
                        self.step(1, automatic: true)
                    } else { self.fail("播放中断，请检查网络后重试。") }
                }
            })
        }
        events.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
                if type == AVAudioSession.InterruptionType.began.rawValue {
                    self.resumeAfterInterruption = self.playing
                    self.pause()
                } else {
                    let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                    if self.resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                        self.resume()
                    }
                    self.resumeAfterInterruption = false
                }
            }
        })
        events.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    self?.pause()
                }
            }
        })
        configureRemote()
    }

    private static func read(_ key: String) -> [Song] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Song].self, from: data)) ?? []
    }

    func configure(_ address: String) {
        guard gateway != address, Catalog.validGateway(address) else { return }
        gateway = address
        UserDefaults.standard.set(address, forKey: "gateway")
        stopItem()
        queue = PlayQueue()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func liked(_ song: Song) -> Bool { favorites.contains { $0.id == song.id } }
    func like(_ song: Song) {
        if liked(song) { favorites.removeAll { $0.id == song.id } }
        else { favorites.insert(song, at: 0) }
        UserDefaults.standard.set(try? JSONEncoder().encode(favorites), forKey: "favorites")
    }

    func play(_ song: Song, in songs: [Song]) {
        queue.load(songs, startingAt: song)
        start()
    }

    func cycleMode() {
        switch queue.mode {
        case .sequential: queue.mode = .repeatAll
        case .repeatAll: queue.mode = .repeatOne
        case .repeatOne: queue.mode = .sequential
        }
    }

    func step(_ delta: Int, automatic: Bool = false) {
        if queue.advance(delta, automatic: automatic) { start() }
        else { ended = true; pause() }
    }

    private func stopItem() {
        generation += 1
        pending?.cancel()
        observation = nil
        audio.pause()
        audio.replaceCurrentItem(with: nil)
        playing = false
        loading = false
        ended = false
        position = 0
        resumeAfterInterruption = false
    }

    private func start() {
        guard let song = current else { return }
        stopItem()
        errorMessage = nil
        loading = true
        duration = song.seconds
        publish()
        let version = generation
        pending = Task {
            do {
                let url = try await catalog.stream(song.id)
                guard version == generation, !Task.isCancelled else { return }
                let item = AVPlayerItem(url: url)
                observation = item.observe(\.status, options: [.new]) { [weak self] _, _ in
                    Task { @MainActor in
                        guard let self, version == self.generation, let item = self.audio.currentItem else { return }
                        if item.status == .failed { self.fail("音频载入失败，请重试或选择其他歌曲。") }
                        else if item.status == .readyToPlay {
                            self.history.removeAll { $0.id == song.id }
                            self.history.insert(song, at: 0)
                            self.history = Array(self.history.prefix(60))
                            UserDefaults.standard.set(try? JSONEncoder().encode(self.history), forKey: "history")
                            self.tick()
                            self.publish()
                        }
                    }
                }
                audio.replaceCurrentItem(with: item)
                loading = false
                resume()
            } catch {
                if version == generation && !Task.isCancelled { fail(error.localizedDescription) }
            }
        }
    }

    private func fail(_ message: String) {
        stopItem()
        errorMessage = message
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func toggle() { playing || loading ? pause() : resume() }

    private func pause() {
        if loading { stopItem() }
        audio.pause()
        playing = false
        publish()
    }

    private func resume() {
        guard !loading, current != nil else { return }
        guard audio.currentItem != nil else { start(); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            if ended { seek(0) }
            audio.play()
            playing = true
            publish()
        } catch { fail(error.localizedDescription) }
    }

    func seek(_ value: Double) {
        guard audio.currentItem != nil, value.isFinite else { return }
        ended = false
        position = min(max(value, 0), duration)
        audio.seek(to: CMTime(seconds: position, preferredTimescale: 600))
        publish()
    }

    private func tick() {
        guard let item = audio.currentItem else { return }
        let total = item.duration.seconds
        if total.isFinite && total > 0 { duration = total }
        let time = item.currentTime().seconds
        if time.isFinite { position = max(0, time) }
    }

    private func publish() {
        guard let song = current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: song.name,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
    }

    private func configureRemote() {
        let commands = MPRemoteCommandCenter.shared()
        func register(_ command: MPRemoteCommand, _ action: @escaping @MainActor (Player) -> Void) {
            command.isEnabled = true
            command.addTarget { [weak self] _ in
                Task { @MainActor in if let self { action(self) } }
                return .success
            }
        }
        register(commands.playCommand) { $0.resume() }
        register(commands.pauseCommand) { $0.pause() }
        register(commands.togglePlayPauseCommand) { $0.toggle() }
        register(commands.nextTrackCommand) { $0.step(1) }
        register(commands.previousTrackCommand) { $0.step(-1) }
        commands.changePlaybackPositionCommand.isEnabled = true
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let time = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in self?.seek(time) }
            return .success
        }
    }
}
