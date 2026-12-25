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
        let response = try await get(direct ? "v6/playlist/detail" : "playlist/detail",
                                     ["id": String(id), "n": "500"])
        guard let tracks = response.playlist?.tracks else { throw CatalogError.invalidResponse }
        return tracks.map(\.song)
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
        let response = try await get(direct ? "song/lyric" : "lyric", ["id": String(id), "lv": "-1"])
        return Verse.parse(response.lrc?.lyric ?? "")
    }

    struct Response: Decodable {
        let code: Int
        let playlists: [Playlist]?
        let playlist: Collection?
        let result: Collection?
        let songs: [Track]?
        let data: [Stream]?
        let lrc: Lyrics?
        struct Collection: Decodable { let tracks: [Track]?; let songs: [Track]? }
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
        struct Artist: Decodable { let name: String? }
        struct Album: Decodable { let name, picUrl: String? }
        var song: Song {
            let record = al ?? album
            let credits = (ar ?? artists ?? []).compactMap(\.name).joined(separator: " / ")
            return Song(id: id, name: name, artist: credits.isEmpty ? "未知歌手" : credits,
                        album: record?.name ?? "", art: Catalog.secureURL(record?.picUrl),
                        seconds: (dt ?? duration ?? 0) / 1000)
        }
    }
}

struct Verse: Equatable, Sendable {
    let time: Double
    let text: String

    static func parse(_ input: String) -> [Verse] {
        var lines: [Verse] = []
        var offset = 0.0
        for row in input.split(whereSeparator: \.isNewline) {
            var rest = row[...]
            var stamps: [Double] = []
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<end].split(separator: ":")
                rest = rest[rest.index(after: end)...]
                guard tag.count == 2, let value = Double(tag[1]), value.isFinite else { continue }
                if tag[0] == "offset" { offset = value / 1000 }
                else if let minutes = Int(tag[0]) { stamps.append(Double(minutes) * 60 + value) }
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { lines += stamps.map { Verse(time: $0, text: text) } }
        }
        return lines.sorted { $0.time < $1.time }.map { Verse(time: max(0, $0.time - offset), text: $0.text) }
    }
}
