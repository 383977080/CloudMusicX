import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum AudioQuality: Int, CaseIterable, Identifiable {
    case standard = 128000, better = 192000, high = 320000, lossless = 999000
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .standard: "标准 · 128 kbps"
        case .better: "较高 · 192 kbps"
        case .high: "极高 · 320 kbps"
        case .lossless: "无损 · 优先"
        }
    }
    static var selected: AudioQuality {
        AudioQuality(rawValue: UserDefaults.standard.integer(forKey: "audioQuality")) ?? .high
    }
}

struct Song: Identifiable, Codable, Hashable, Sendable {
    let id: Int
    let name: String
    let artist: String
    let album: String
    let art: URL?
    let seconds: Double
    // Optional so queues saved by 1.2 still decode.
    var artistID: Int? = nil
    var albumID: Int? = nil
}

struct Performer: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let image: URL?
}

struct Lineup: Sendable {
    let artists: [Performer]
    let fromSimilarTracks: Bool
}


struct Playlist: Identifiable, Decodable, Hashable, Sendable {
    let id: Int
    let name: String
    let coverImgUrl: String?
    let trackCount: Int?
    var userId: Int? = nil
    var specialType: Int? = nil
    var subscribed: Bool? = nil
    var art: URL? { Catalog.secureURL(coverImgUrl) }
}

enum CatalogError: LocalizedError {
    case address, invalidResponse, service(Int), restricted

    var errorDescription: String? {
        switch self {
        case .address: return "请输入有效的 HTTPS 服务地址。"
        case .invalidResponse: return "无法识别音乐服务返回的数据，请检查服务设置。"
        case .service(let code): return "音乐服务暂不可用（\(code)）。请稍后重试。"
        case .restricted: return "当前账号或地区没有完整播放权限，请选择其他歌曲。"
        }
    }
}

struct Catalog: Sendable {
    let gateway: String
    var session: URLSession = .shared
    private var direct: Bool { gateway.isEmpty }

    static func secureURL(_ raw: String?) -> URL? {
        guard let raw, var parts = URLComponents(string: raw),
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              ["http", "https"].contains(parts.scheme?.lowercased() ?? "") else { return nil }
        parts.scheme = "https"
        return parts.url
    }

    static func validGateway(_ raw: String) -> Bool {
        if raw.isEmpty { return true }
        guard raw.lowercased().hasPrefix("https://"), let url = secureURL(raw) else { return false }
        return url.query == nil && url.fragment == nil
    }

    func request(_ path: String, _ query: [String: String]) throws -> URLRequest {
        guard Self.validGateway(gateway),
              let base = URL(string: direct ? "https://music.163.com/api" : gateway),
              var parts = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        else { throw CatalogError.address }
        parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url else { throw CatalogError.address }
        var req = URLRequest(url: url, timeoutInterval: 16)
        if direct { req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer") }
        return req
    }

    private func get(_ path: String, _ query: [String: String]) async throws -> Response {
        try Task.checkCancellation()
        let (data, response) = try await session.data(for: request(path, query))
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw CatalogError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw CatalogError.service(http.statusCode) }
        do { return try Self.decode(data) }
        catch is DecodingError { throw CatalogError.invalidResponse }
    }

    static func decode(_ data: Data) throws -> Response {
        let result = try JSONDecoder().decode(Response.self, from: data)
        guard result.code == 200 else { throw CatalogError.service(result.code) }
        return result
    }

    func explore(category: String) async throws -> [Playlist] {
        let value = try await get(direct ? "playlist/list" : "top/playlist",
                                  ["cat": category, "order": "hot", "offset": "0", "limit": "18"])
        guard let lists = value.playlists else { throw CatalogError.invalidResponse }
        return lists
    }

    func daily() async throws -> [Song] {
        let path = direct ? "v3/discovery/recommend/songs" : "recommend/songs"
        let (bytes, _) = try await session.data(for: request(path, [:]))
        struct Reply: Decodable {
            struct Payload: Decodable { let dailySongs: [Track]? }
            let code: Int
            let data: Payload?
        }
        let r = try JSONDecoder().decode(Reply.self, from: bytes)
        guard r.code == 200 else { throw CatalogError.service(r.code) }
        return (r.data?.dailySongs ?? []).map(\.song)
    }

    func tracks(_ id: Int) async throws -> [Song] {
        try await playlist(id).songs
    }

    func playlist(_ id: Int) async throws -> PlaylistTracks {
        let response = try await get(direct ? "v6/playlist/detail" : "playlist/detail",
                                     ["id": String(id), "n": "500"])
        guard let data = response.playlist, data.tracks != nil || data.trackIds != nil else {
            throw CatalogError.invalidResponse
        }
        return PlaylistTracks(data)
    }

    // Playlist detail can contain many more IDs than full records.
    func completing(_ page: PlaylistTracks) async throws -> PlaylistTracks {
        let present = Set(page.songs.map(\.id))
        let missing = page.ids.filter { !present.contains($0) }
        var result = page
        for start in stride(from: 0, to: missing.count, by: 80) {
            try Task.checkCancellation()
            let batch = missing[start...].prefix(80).map(String.init).joined(separator: ",")
            let reply = try await get("song/detail", ["ids": direct ? "[\(batch)]" : batch])
            guard let tracks = reply.songs else { throw CatalogError.invalidResponse }
            result.songs.append(contentsOf: tracks.map(\.song))
        }
        result.restoreOrder()
        return result
    }

    func search(_ query: String) async throws -> [Song] {
        let response = try await get(direct ? "search/get" : "cloudsearch",
                                     ["keywords": query, "s": query, "type": "1", "offset": "0", "limit": "40"])
        guard let result = response.result else { throw CatalogError.invalidResponse }
        let songs = (result.songs ?? []).map(\.song)
        guard direct, !songs.isEmpty else { return songs }
        // The older search API often omits artwork. Preserve the original ranking.
        let ids = songs.map { String($0.id) }.joined(separator: ",")
        guard let details = try? await get("song/detail", ["ids": "[\(ids)]"]).songs else { return songs }
        let byID = Dictionary(details.map { ($0.id, $0.song) }, uniquingKeysWith: { first, _ in first })
        return songs.map { byID[$0.id] ?? $0 }
    }

    func artwork(_ id: Int) async throws -> URL? {
        try await get("song/detail", ["ids":"[\(id)]"]).songs?.first?.song.art
    }

    func stream(_ id: Int, quality: AudioQuality = .high) async throws -> URL {
        let bitrate = String(quality.rawValue)
        let response = try await get(direct ? "song/enhance/player/url" : "song/url",
                                     direct ? ["ids": "[\(id)]", "br": bitrate] : ["id": String(id), "br": bitrate])
        return try response.playableURL(for: id)
    }

    func lyrics(_ id: Int) async throws -> [Verse] {
        let fields = ["id": String(id), "lv": "-1", "yv": "-1", "kv": "-1", "tv": "-1", "rv": "-1"]
        if let data = try? await get(direct ? "song/lyric/v1" : "lyric/new", fields) {
            let synced = Verse.parseYRC(data.yrc?.lyric ?? "")
            if !synced.isEmpty { return synced }
            let basic = Verse.parse(data.lrc?.lyric ?? "")
            if !basic.isEmpty { return basic }
        }
        try Task.checkCancellation()
        let response = try await get(direct ? "song/lyric" : "lyric", ["id": String(id), "lv": "-1"])
        return Verse.parse(response.lrc?.lyric ?? "")
    }

    struct Response: Decodable {
        let code: Int
        let playlists: [Playlist]?
        let playlist: Collection?
        let result: Collection?
        let songs: [Track]?
        let artists: [Track.Artist]?
        let hotSongs: [Track]?
        let album: AlbumInfo?
        struct AlbumInfo: Decodable {
            let id: Int?
            let name, picUrl: String?
            let artist: Track.Artist?
            let artists: [Track.Artist]?
            let songs: [Track]?
        }
        let data: [Stream]?
        let lrc, yrc: Lyrics?
        struct Collection: Decodable {
            struct Entry: Decodable {
                let id: Int
                let at: Int64?
            }
            let tracks: [Track]?
            let songs: [Track]?
            let trackIds: [Entry]?
        }
        struct Lyrics: Decodable { let lyric: String? }
        struct Stream: Decodable {
            let id: Int
            let code: Int?
            let url: String?
            let freeTrialInfo: Trial?
            struct Trial: Decodable {}
        }
        func playableURL(for id: Int) throws -> URL {
            guard let item = data?.first(where: { $0.id == id }), item.code == 200,
                  item.freeTrialInfo == nil, let url = Catalog.secureURL(item.url)
            else { throw CatalogError.restricted }
            return url
        }
    }

    struct Track: Decodable {
        let id: Int
        let name: String
        let ar, artists: [Artist]?
        let al, album: Album?
        let dt, duration: Double?
        struct Artist: Decodable {
            let id: Int?
            let name, picUrl, img1v1Url: String?
            func performer(fallback: URL? = nil) -> Performer? {
                guard let id, id > 0, let name, !name.isEmpty else { return nil }
                let art = [img1v1Url, picUrl].compactMap(Catalog.secureURL).first {
                    !$0.path.contains("18686200114669622") && !$0.path.contains("5639395138885805")
                }
                return Performer(id: id, name: name, image: art ?? fallback)
            }
        }
        struct Album: Decodable {
            let id: Int?
            let name, picUrl: String?
        }
        var song: Song {
            let record = al ?? album
            let credits = (ar ?? artists ?? []).compactMap(\.name).joined(separator: " / ")
            return Song(id: id, name: name, artist: credits.isEmpty ? "未知歌手" : credits,
                        album: record?.name ?? "", art: Catalog.secureURL(record?.picUrl),
                        seconds: (dt ?? duration ?? 0) / 1000, artistID: (ar ?? artists)?.first?.id,
                        albumID: record?.id.flatMap { $0 > 0 ? $0 : nil })
        }
    }
}

struct Verse: Equatable, Sendable {
    let time: Double
    let text: String

    // A seek across one line looks like normal playback unless the player
    // also supplies a discontinuity token. Never animate a seek as a new cue.
    struct Cursor: Equatable, Sendable {
        let index: Int?
        let revision: Int
        let scrubbing: Bool

        init(lines: [Verse], time: Double, preview: Double?, revision: Int) {
            index = Verse.current(in: lines, at: preview ?? time)
            self.revision = revision
            scrubbing = preview != nil
        }

        func follows(_ previous: Self) -> Bool {
            guard !scrubbing, !previous.scrubbing, revision == previous.revision,
                  let prior = previous.index, let index else { return false }
            return index == prior + 1
        }
    }

    struct Cue: Equatable, Sendable {
        let start: Double
        let end: Double
    }

    // One cue per extended grapheme, including spaces. Multi-character words
    // share the duration of their own syllable, never the gap before the next.
    var cues: [Cue] = []

    static func parseYRC(_ input: String) -> [Verse] {
        // Timestamps on YRC syllables are absolute milliseconds, not offsets
        // from the line. Only numeric tags delimit syllables; keep punctuation.
        struct Credit: Decodable {
            struct Part: Decodable { let tx: String }
            let t: Int
            let c: [Part]
        }
        guard let pattern = try? NSRegularExpression(pattern: #"\((\d+),(\d+)(?:,-?\d+)?\)"#) else { return [] }
        var lines = [Verse]()
        var credits = [Verse]()
        for raw in input.split(whereSeparator: \.isNewline) {
            let row = raw.drop(while: { $0.isWhitespace || $0 == "\u{feff}" })
            if row.first == "{" {
                if let credit = try? JSONDecoder().decode(Credit.self, from: Data(row.utf8)), credit.t >= 0 {
                    let text = credit.c.map(\.tx).joined().trimmingCharacters(in: .whitespaces)
                    if !text.isEmpty { credits.append(Verse(time: Double(credit.t) / 1000, text: text)) }
                }
                continue
            }
            guard row.first == "[", let closing = row.firstIndex(of: "]") else { continue }
            let header = row[..<closing].dropFirst().split(separator: ",")
            guard header.count == 2, let start = Int(header[0]), start >= 0,
                  let duration = Int(header[1]), duration > 0 else { continue }
            let body = String(row[row.index(after: closing)...]) as NSString
            let tags = pattern.matches(in: body as String, range: NSRange(location: 0, length: body.length))
            var text = ""
            var cues = [Cue]()
            var previous = -1
            for (index, tag) in tags.enumerated() {
                let lower = NSMaxRange(tag.range)
                let upper = index + 1 < tags.count ? tags[index + 1].range.location : body.length
                let word = body.substring(with: NSRange(location: lower, length: upper - lower))
                guard !word.isEmpty, let from = Int(body.substring(with: tag.range(at: 1))),
                      let span = Int(body.substring(with: tag.range(at: 2))) else { continue }
                guard from >= previous else {
                    cues.removeAll()
                    break
                }
                previous = from
                let onset = Double(from) / 1000
                // Clamp overlapping intervals before subdividing. Trailing spaces
                // appear at the boundary and consume no part of the sung word.
                var end = (Double(from) + Double(span)) / 1000
                if index + 1 < tags.count, let next = Int(body.substring(with: tags[index+1].range(at: 1))) {
                    end = min(end, Double(next) / 1000)
                }
                let count = word.filter { !$0.isWhitespace }.count
                let step = max(0, end - onset) / Double(max(1, count))
                var time = onset
                for char in word {
                    let finish = char.isWhitespace ? time : time + step
                    cues.append(Cue(start: time, end: finish))
                    time = finish
                }
                text += word
            }
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty, text.count == cues.count else { continue }
            // Some headers are rounded or late. Accept intersecting ranges
            // and preserve the absolute syllable onsets, including pickups.
            let headerStart = Double(start) / 1000
            let headerEnd = (Double(start) + Double(duration)) / 1000
            guard let first = cues.first, let last = cues.last,
                  first.start <= headerEnd, last.end >= headerStart else { continue }
            lines.append(Verse(time: min(headerStart, first.start), text: text, cues: cues))
        }
        // A metadata-only YRC response must still fall back to LRC.
        guard !lines.isEmpty else { return [] }
        let occupied = Set(lines.map(\.time))
        lines.append(contentsOf: credits.filter { !occupied.contains($0.time) })
        return lines.sorted { $0.time < $1.time }
    }

    // Fractional character index drives the highlight, including pauses between words.
    func highlight(at position: Double, until next: Double) -> Double {
        guard position >= time else { return 0 }
        guard !cues.isEmpty else {
            let span = next > time ? next - time : 4
            return Double(text.count) * min(1, (position - time) / span)
        }
        for (index, cue) in cues.enumerated() {
            if position < cue.start { return Double(index) }
            if position < cue.end {
                return Double(index) + (position - cue.start) / (cue.end - cue.start)
            }
        }
        return Double(cues.count)
    }

    static func current(in lines: [Verse], at position: Double) -> Int? {
        var low = 0
        var high = lines.count
        while low < high {
            let mid = (low + high) / 2
            if lines[mid].time <= position { low = mid + 1 } else { high = mid }
        }
        return low == 0 ? nil : low - 1
    }

    static func parse(_ input: String) -> [Verse] {
        var lines: [Verse] = []
        var offset = 0.0
        for row in input.split(whereSeparator: \.isNewline) {
            var rest = row.drop(while: { $0.isWhitespace || $0 == "\u{feff}" })
            var stamps: [Double] = []
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<end].split(separator: ":")
                rest = rest[rest.index(after: end)...]
                guard tag.count == 2, let value = Double(tag[1]), value.isFinite else { continue }
                if tag[0].lowercased() == "offset" { offset = value / 1000 }
                else if let minutes = Int(tag[0]) { stamps.append(Double(minutes) * 60 + value) }
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { lines += stamps.map { Verse(time: $0, text: text) } }
        }
        return lines.sorted { $0.time < $1.time }.map { Verse(time: max(0, $0.time - offset), text: $0.text) }
    }
}

extension Catalog {
    static func hotTerms(from data: Data) throws -> [String] {
        struct Response: Decodable {
            struct Entry: Decodable { let first, searchWord: String? }
            struct Result: Decodable { let hots: [Entry]? }
            struct Chart: Decodable { let itemList: [Entry]? }
            let code: Int
            let result: Result?
            let data: Chart?
        }
        let payload = try JSONDecoder().decode(Response.self, from: data)
        guard payload.code == 200 else { throw CatalogError.service(payload.code) }
        let entries = payload.result?.hots ?? payload.data?.itemList ?? []
        var seen = Set<String>()
        return entries.compactMap { entry in
            let value = (entry.first ?? entry.searchWord ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return !value.isEmpty && seen.insert(value).inserted ? value : nil
        }
    }

    func popularSearches() async throws -> [String] {
        let endpoints: [(String, [String:String])] = direct
            ? [("search/hot", ["type":"1111"]), ("search/chart/detail", ["id":"1"])]
            : [("search/hot", [:])]
        var lastError: Error = CatalogError.invalidResponse
        for (path, query) in endpoints {
            do {
                let (bytes, _) = try await session.data(for: request(path, query))
                try Task.checkCancellation()
                let terms = try Self.hotTerms(from: bytes)
                if !terms.isEmpty { return terms }
            } catch { try Task.checkCancellation(); lastError = error }
        }
        throw lastError
    }

    private func neighbors(_ id: Int) async throws -> [Track] {
        let response = try await get(direct ? "v1/discovery/simiSong" : "simi/song",
                                     [direct ? "songid" : "id": String(id), "limit":"30", "offset":"0"])
        var seen: Set<Int> = [id]
        return (response.songs ?? []).filter { seen.insert($0.id).inserted }
    }

    func similar(to song: Song) async throws -> [Song] {
        try await neighbors(song.id).map(\.song)
    }

    static func performers(in tracks: [Track], excluding seed: Song) -> [Performer] {
        var seen = Set<Int>()
        let credits = Set(seed.artist.components(separatedBy: " / "))
        return tracks.flatMap { track in
            (track.ar ?? track.artists ?? []).compactMap { $0.performer(fallback: track.song.art) }
        }.filter { $0.id != seed.artistID && !credits.contains($0.name) && seen.insert($0.id).inserted }
    }

    func primaryArtist(for song: Song) async -> Performer? {
        var track = song
        if (track.artistID ?? 0) <= 0 {
            let ids = direct ? "[\(song.id)]" : String(song.id)
            let response = try? await get("song/detail", ["ids": ids])
            if let detail = response?.songs?.first(where: { $0.id == song.id }) { track = detail.song }
        }
        guard let id = track.artistID, id > 0 else { return nil }
        let name = track.artist.components(separatedBy: " / ").first ?? track.artist
        return Performer(id: id, name: name, image: nil)
    }

    func lineup(for song: Song) async throws -> Lineup {
        let artist = await primaryArtist(for: song)?.id
        try Task.checkCancellation()
        if let artist, artist > 0 {
            let query = [direct ? "artistid" : "id": String(artist), "limit":"20", "offset":"0"]
            if let found = try? await get(direct ? "discovery/simiArtist" : "simi/artist", query).artists {
                var seen: Set<Int> = [artist]
                let people = found.compactMap { $0.performer() }.filter { seen.insert($0.id).inserted }
                if !people.isEmpty { return Lineup(artists: people, fromSimilarTracks: false) }
            }
        }
        try Task.checkCancellation()
        let tracks = try await neighbors(song.id)
        return Lineup(artists: Self.performers(in: tracks, excluding: song), fromSimilarTracks: true)
    }

    func popularSongs(by artistID: Int) async throws -> [Song] {
        let reply = try await get(direct ? "artist/\(artistID)" : "artists",
                                  direct ? [:] : ["id":String(artistID)])
        return (reply.hotSongs ?? []).map(\.song)
    }
}

struct PlaylistTracks: Sendable {
    private(set) var ids: [Int]
    let added: [Int: Int64]
    var songs: [Song]

    init(ids: [Int]) {
        var seen = Set<Int>()
        self.ids = ids.filter { seen.insert($0).inserted }
        added = [:]
        songs = []
    }

    init(_ data: Catalog.Response.Collection) {
        let entries = data.trackIds ?? []
        let tracks = data.tracks ?? []
        var seen = Set<Int>()
        ids = (entries.map(\.id) + tracks.map(\.id)).filter { seen.insert($0).inserted }
        var times = [Int: Int64]()
        for entry in entries {
            if let time = entry.at, time > 0 { times[entry.id] = time }
        }
        added = times
        songs = tracks.map(\.song)
        restoreOrder()
    }

    mutating func includeMissing(_ other: [Int]) {
        var known = Set(ids)
        ids += other.filter { known.insert($0).inserted }
    }

    mutating func restoreOrder() {
        let byID = Dictionary(songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        songs = ids.compactMap { byID[$0] }
    }

    var newestFirst: [Song] {
        TrackOrder.newest.apply(to: songs, added: added)
    }
}

enum TrackOrder: String, CaseIterable {
    case original = "歌单顺序"
    case newest = "最近添加"
    case oldest = "最早添加"
    case title = "歌曲名"
    case artist = "歌手"
    case album = "专辑"
    case length = "时长"

    func apply(to songs: [Song], added: [Int: Int64] = [:]) -> [Song] {
        // Swift's stable sort preserves playlist order for equal or missing dates.
        switch self {
        case .original: return songs
        case .newest, .oldest:
            if added.isEmpty { return self == .newest ? songs : Array(songs.reversed()) }
            return songs.sorted { lhs, rhs in
                guard let left = added[lhs.id] else { return false }
                guard let right = added[rhs.id] else { return true }
                return self == .newest ? left > right : left < right
            }
        case .title: return songs.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .artist: return songs.sorted { $0.artist.localizedStandardCompare($1.artist) == .orderedAscending }
        case .album: return songs.sorted { $0.album.localizedStandardCompare($1.album) == .orderedAscending }
        case .length: return songs.sorted { $0.seconds < $1.seconds }
        }
    }
}

struct AlbumPreview: Identifiable, Sendable {
    enum Key: Hashable, Sendable {
        case album(Int)
        case legacy(String, String)
        case song(Int)
    }
    let id: Key
    let song: Song
    var title: String { song.album.isEmpty ? "未知专辑" : song.album }

    // The likes are already newest first. The first occurrence dates each album.
    static func recent(from likes: [Song]) -> [AlbumPreview] {
        var seen = Set<Key>()
        return likes.compactMap { song in
            let key: Key
            if let id = song.albumID, id > 0 {
                key = .album(id)
            } else if !song.album.isEmpty {
                key = .legacy(song.album, song.art?.path ?? song.artist)
            } else {
                key = .song(song.id)
            }
            guard seen.insert(key).inserted else { return nil }
            return AlbumPreview(id: key, song: song)
        }
    }
}

struct MusicAlbum: Sendable {
    let title: String
    let artist: String
    let art: URL?
    let songs: [Song]

    init(response: Catalog.Response, id: Int, source: Song) throws {
        let info = response.album
        guard info?.id == nil || info?.id == id else { throw CatalogError.invalidResponse }
        let tracks = response.songs ?? info?.songs ?? []
        guard !tracks.isEmpty else { throw CatalogError.invalidResponse }
        title = info?.name ?? tracks.first?.song.album ?? source.album
        let artists = (info?.artists ?? []).compactMap(\.name).joined(separator: " / ")
        artist = artists.isEmpty ? (info?.artist?.name ?? source.artist) : artists
        art = Catalog.secureURL(info?.picUrl) ?? source.art ?? tracks.first?.song.art
        songs = tracks.map(\.song)
    }
}

extension Catalog {
    func album(for song: Song) async throws -> MusicAlbum {
        // 1.4 and earlier persisted song titles and artwork without album IDs.
        var id = song.albumID
        if id == nil {
            let ids = direct ? "[\(song.id)]" : String(song.id)
            let details = try await get("song/detail", ["ids": ids])
            id = details.songs?.first(where: { $0.id == song.id })?.song.albumID
        }
        guard let id, id > 0 else { throw CatalogError.invalidResponse }
        let response = try await get(direct ? "v1/album/\(id)" : "album", direct ? [:] : ["id": String(id)])
        return try MusicAlbum(response: response, id: id, source: song)
    }
}
