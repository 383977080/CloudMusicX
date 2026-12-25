import Foundation

struct PlayQueue {
    enum Mode: CaseIterable {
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
    var current: Song? { songs.indices.contains(index) ? songs[index] : nil }

    mutating func load(_ list: [Song], startingAt song: Song) {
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
