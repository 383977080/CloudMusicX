import AVFoundation
import UIKit
import MediaPlayer
import Observation

@Observable @MainActor
final class Player {
    private(set) var queue = PlayQueue()
    private(set) var favorites = Player.read("favorites")
    private(set) var history = Player.read("history")
    private(set) var gateway = UserDefaults.standard.string(forKey: "gateway") ?? ""
    private(set) var position = 0.0
    // The on-screen transport, active line and word mask all read this sample.
    private(set) var displayTime = 0.0
    private(set) var seekRevision = 0
    @ObservationIgnored private var seeking = false
    @ObservationIgnored private var displayObserver: Any?
    private(set) var duration = 0.0
    private(set) var playing = false
    private(set) var loading = false
    var errorMessage: String?
    var current: Song? { queue.current }
    let account = Account()
    var catalog: Catalog { Catalog(gateway: gateway, session: gateway.isEmpty ? account.session : .shared) }
    var sourceKey: String { gateway + "-" + String(account.profile?.userId ?? 0) }
    @ObservationIgnored private lazy var media = MPNowPlayingSession(players: [audio])
    @ObservationIgnored private var coverTask: Task<Void, Never>?
    @ObservationIgnored private var cover: MPMediaItemArtwork?
    @ObservationIgnored private let imageCache = NSCache<NSURL, UIImage>()
    // Only keep the current song in memory. Reopening can start the entrance
    // on the first frame without a second network request or YRC parse.
    @ObservationIgnored private var lyricCache: (source: String, id: Int, lines: [Verse])?

    func cachedLyrics(for id: Int) -> [Verse]? {
        guard let cache = lyricCache, cache.id == id, cache.source == sourceKey else { return nil }
        return cache.lines
    }

    func loadLyrics(for id: Int) async throws -> [Verse] {
        if let lines = cachedLyrics(for: id) { return lines }
        let key = sourceKey
        let lines = try await catalog.lyrics(id)
        try Task.checkCancellation()
        guard current?.id == id, key == sourceKey else { throw CancellationError() }
        lyricCache = (key, id, lines)
        return lines
    }

    func signOut() {
        lyricCache = nil
        account.logout()
        stopItem()
        queue = PlayQueue()
        clearResume()
        media.nowPlayingInfoCenter.nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func toggleShuffle() { queue.shuffle(); checkpoint(force: true); publish() }

    @ObservationIgnored private var savedSecond = -1
    @ObservationIgnored private var restoring = false
    private static let snapshotKey = "lastPlayback.v1"

    private func clearResume() {
        UserDefaults.standard.removeObject(forKey: Self.snapshotKey)
        UserDefaults.standard.set(true, forKey: "playbackMigrated")
        savedSecond = -1
        restoring = false
    }

    private func restore() {
        let prefs = UserDefaults.standard
        if let data = prefs.data(forKey: Self.snapshotKey),
           let state = try? JSONDecoder().decode(PlaybackSnapshot.self, from: data),
           state.gateway == gateway, let song = state.queue.current {
            queue = state.queue
            duration = song.seconds
            position = state.resumeTime
            displayTime = position
            restoring = true
        } else if !prefs.bool(forKey: "playbackMigrated"), let last = history.first {
            queue.load(history, startingAt: last)
            duration = last.seconds
            restoring = true
        }
        prefs.set(true, forKey: "playbackMigrated")
        if restoring { checkpoint(force: true) }
    }

    func checkpoint(force: Bool = false) {
        guard current != nil, !loading, restoring || audio.currentItem?.status == .readyToPlay else { return }
        let second = Int(position)
        guard force || abs(second - savedSecond) >= 5 else { return }
        savedSecond = second
        let snapshot = PlaybackSnapshot(queue: queue, gateway: gateway, position: ended ? 0 : position)
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.snapshotKey)
        }
    }


    @ObservationIgnored private let audio = AVPlayer()
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var collectionTask: Task<Void, Never>?
    var collectionError: String?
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
        media.automaticallyPublishesNowPlayingInfo = false
        configureRemote()
        restore()
    }

    private static func read(_ key: String) -> [Song] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Song].self, from: data)) ?? []
    }

    func configure(_ address: String) {
        guard account.profile == nil, gateway != address, Catalog.validGateway(address) else { return }
        gateway = address
        UserDefaults.standard.set(address, forKey: "gateway")
        stopItem()
        queue = PlayQueue()
        clearResume()
        media.nowPlayingInfoCenter.nowPlayingInfo = nil
    }

    func liked(_ song: Song) -> Bool {
        if account.profile != nil { return account.likedIDs?.contains(song.id) ?? false }
        return favorites.contains { $0.id == song.id }
    }
    func like(_ song: Song) {
        if account.profile != nil {
            Task { await account.toggleLike(song) }
            return
        }
        if liked(song) { favorites.removeAll { $0.id == song.id } }
        else { favorites.insert(song, at: 0) }
        UserDefaults.standard.set(try? JSONEncoder().encode(favorites), forKey: "favorites")
    }

    func play(_ song: Song, in songs: [Song]) {
        if songs == queue.songs { queue.select(song) }
        else { queue.load(songs, startingAt: song) }
        start()
    }

    func playNext(_ song: Song) {
        queue.playNext(song)
        checkpoint(force: true)
        publish()
    }

    func playCollection(shuffled: Bool, load: @escaping (Catalog) async throws -> [Song]) {
        collectionTask?.cancel()
        let source = sourceKey
        collectionError = nil
        collectionTask = Task {
            do {
                let songs = try await load(catalog)
                guard !Task.isCancelled, source == sourceKey else { return }
                guard let first = shuffled ? songs.randomElement() : songs.first else {
                    collectionError = "暂无可播放的歌曲。"
                    return
                }
                collectionTask = nil
                queue.load(songs, startingAt: first)
                if shuffled { queue.shuffle() }
                start()
            } catch {
                if !Task.isCancelled && source == sourceKey { collectionError = error.localizedDescription }
            }
        }
    }

    func cycleMode() {
        switch queue.mode {
        case .sequential: queue.mode = .repeatAll
        case .repeatAll: queue.mode = .repeatOne
        case .repeatOne: queue.mode = .sequential
        }
        checkpoint(force: true)
    }

    func step(_ delta: Int, automatic: Bool = false) {
        if queue.advance(delta, automatic: automatic) { start() }
        else { ended = true; pause() }
    }

    private func stopItem() {
        collectionTask?.cancel()
        collectionTask = nil
        restoring = false
        generation += 1
        seeking = false
        seekRevision &+= 1
        displayTime = 0
        pending?.cancel()
        coverTask?.cancel()
        cover = nil
        observation = nil
        audio.pause()
        audio.replaceCurrentItem(with: nil)
        playing = false
        loading = false
        ended = false
        position = 0
        resumeAfterInterruption = false
    }

    private func start(at offset: Double = 0) {
        guard let song = current else { return }
        stopItem()
        errorMessage = nil
        loading = true
        duration = song.seconds
        position = offset
        displayTime = offset
        publish()
        let version = generation
        loadArtwork(song, version: version)
        pending = Task { [self] in
            do {
                let url = try await catalog.stream(song.id, quality: .selected)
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
                            self.checkpoint(force: true)
                            self.publish()
                        }
                    }
                }
                audio.replaceCurrentItem(with: item)
                if offset > 0 {
                    await audio.seek(to: CMTime(seconds: offset, preferredTimescale: 600),
                                     toleranceBefore: .zero, toleranceAfter: .zero)
                    guard version == generation, !Task.isCancelled else { return }
                }
                loading = false
                tick()
                resume()
            } catch {
                if version == generation && !Task.isCancelled { fail(error.localizedDescription) }
            }
        }
    }

    private func fail(_ message: String) {
        stopItem()
        errorMessage = message
        media.nowPlayingInfoCenter.nowPlayingInfo = nil
    }

    func toggle() { playing || loading ? pause() : resume() }

    private func pause() {
        if loading { stopItem() }
        audio.pause()
        playing = false
        tick()
        checkpoint(force: true)
        publish()
    }

    private func resume() {
        guard !loading, current != nil else { return }
        guard audio.currentItem != nil else { start(at: restoring ? position : 0); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            if ended { seek(0) }
            media.becomeActiveIfPossible { [weak self] active in
                Task { @MainActor in if active { self?.publish() } }
            }
            audio.play()
            playing = true
            publish()
        } catch { fail(error.localizedDescription) }
    }

    func seek(_ value: Double) {
        guard value.isFinite, audio.currentItem != nil || restoring else { return }
        ended = false
        seekRevision &+= 1
        let request = seekRevision
        position = min(max(value, 0), duration)
        displayTime = position
        checkpoint(force: true)
        guard !restoring else { return }
        seeking = true
        // Do not let an in-flight seek or a callback from a replaced item
        // pull the playhead back to its old time.
        let target = CMTime(seconds: position, preferredTimescale: 60000)
        audio.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.seekRevision == request else { return }
                self.seeking = false
                self.tick()
                self.publish()
            }
        }
        publish()
    }

    private func sampleTime() {
        guard !loading, !seeking, !restoring, let item = audio.currentItem,
              item.status == .readyToPlay else {
            displayTime = position
            return
        }
        // Sample at delivery, so a busy main queue never replays stale ticks.
        let time = item.currentTime().seconds
        if time.isFinite { displayTime = max(0, time) }
    }

    func observeDisplayTime() {
        guard displayObserver == nil else { return }
        sampleTime()
        displayObserver = audio.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 60), queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.sampleTime() }
        }
    }

    func stopObservingDisplayTime() {
        guard let displayObserver else { return }
        audio.removeTimeObserver(displayObserver)
        self.displayObserver = nil
    }

    private func tick() {
        guard let item = audio.currentItem else { return }
        let total = item.duration.seconds
        if total.isFinite && total > 0 { duration = total }
        sampleTime()
        position = displayTime
        if playing { checkpoint() }
    }

    private func loadArtwork(_ song: Song, version: Int) {
        coverTask = Task {
            var source = song.art
            if source == nil, gateway.isEmpty {
                source = try? await catalog.artwork(song.id)
            }
            guard let url = source, version == generation else { return }
            let image: UIImage
            if let cached = imageCache.object(forKey: url as NSURL) { image = cached }
            else {
                let thumbnail = url.host?.hasSuffix(".music.126.net") == true && url.query == nil
                    ? url.appending(queryItems: [.init(name: "param", value: "600y600")]) : url
                guard let (data, _) = try? await URLSession.shared.data(from: thumbnail),
                      let decoded = UIImage(data: data), version == generation else { return }
                image = decoded
                imageCache.countLimit = 12
                imageCache.setObject(image, forKey: url as NSURL)
            }
            cover = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            publish()
        }
    }

    private func publish() {
        guard let song = current else { return }
        var info: [String: Any] = [
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: queue.index,
            MPNowPlayingInfoPropertyPlaybackQueueCount: queue.songs.count,
            MPMediaItemPropertyTitle: song.name,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
        if let cover { info[MPMediaItemPropertyArtwork] = cover }
        media.nowPlayingInfoCenter.nowPlayingInfo = info
    }

    private func configureRemote() {
        let commands = media.remoteCommandCenter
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
