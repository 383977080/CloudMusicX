import Foundation

struct PlayQueue: Codable {
    enum Mode: String, Codable, CaseIterable {
        case sequential, repeatAll, repeatOne
        var icon: String {
            switch self {
            case .sequential: "arrow.right"
            case .repeatAll: "repeat"
            case .repeatOne: "repeat.1"
            }
        }
        var label: String {
            switch self {
            case .sequential: "顺序播放"
            case .repeatAll: "列表循环"
            case .repeatOne: "单曲循环"
            }
        }
    }
    var mode = Mode.sequential
    private(set) var songs: [Song] = []
    private(set) var index = 0
    private var original: [Song]?
    var shuffled: Bool { original != nil }
    mutating func select(_ song: Song) {
        if let next = songs.firstIndex(where: { $0.id == song.id }) { index = next }
    }
    mutating func shuffle() {
        guard let song = current else { return }
        if let order = original {
            songs = order
            original = nil
        } else {
            original = songs
            songs = [song] + songs.filter { $0.id != song.id }.shuffled()
        }
        select(song)
    }
    var current: Song? { songs.indices.contains(index) ? songs[index] : nil }

    mutating func playNext(_ song: Song) {
        guard let current, current.id != song.id else { return }
        func inserting(in list: [Song]) -> [Song] {
            var result = list.filter { $0.id != song.id }
            guard let i = result.firstIndex(where: { $0.id == current.id }) else { return list }
            result.insert(song, at: i + 1)
            return result
        }
        songs = inserting(in: songs)
        original = original.map(inserting)
        select(current)
    }

    mutating func load(_ list: [Song], startingAt song: Song) {
        original = nil
        var ids = Set<Int>()
        songs = list.filter { ids.insert($0.id).inserted }
        if !ids.contains(song.id) { songs.insert(song, at: 0) }
        index = songs.firstIndex { $0.id == song.id } ?? 0
    }

    mutating func advance(_ delta: Int, automatic: Bool) -> Bool {
        guard !songs.isEmpty else { return false }
        if automatic && mode == .repeatOne { return true }
        let next = index + delta
        if automatic && mode == .sequential && !songs.indices.contains(next) { return false }
        index = (next + songs.count) % songs.count
        return true
    }
}

enum MiniSwipe {
    static func step(x: CGFloat, y: CGFloat) -> Int? {
        guard abs(x) >= 42, abs(x) > 1.5 * abs(y) else { return nil }
        return x < 0 ? -1 : 1
    }
}

struct PlaybackSnapshot: Codable {
    let queue: PlayQueue
    let gateway: String
    let position: Double

    var resumeTime: Double {
        guard let song = queue.current, position.isFinite, position > 0,
              song.seconds <= 0 || position < song.seconds - 2 else { return 0 }
        return position
    }
}
