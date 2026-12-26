import Foundation
import Security
import Observation

// Never send a signed-in request to a redirect destination.
private final class OfficialOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private enum SessionStore {
    static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "CloudTone.music.163.com",
        kSecAttrAccount as String: "current"
    ]
    static func load() -> [HTTPCookie] {
        var lookup = query
        lookup[kSecReturnData as String] = true
        var ref: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &ref) == errSecSuccess,
              let data = ref as? Data,
              let cookies = try? JSONDecoder().decode([StoredCookie].self, from: data) else { return [] }
        return cookies.compactMap(\.cookie)
    }
    static func save(_ session: URLSession) -> Bool {
        let entries = (session.configuration.httpCookieStorage?.cookies ?? []).filter {
            ["MUSIC_U", "__csrf", "MUSIC_A", "NMTID", "MUSIC_R_T"].contains($0.name)
        }.map { StoredCookie(name: $0.name, value: $0.value, expires: $0.expiresDate) }
        guard entries.contains(where: { $0.name == "MUSIC_U" }),
              let bytes = try? JSONEncoder().encode(entries) else { return false }
        var attributes = query
        attributes[kSecValueData as String] = bytes
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary, [kSecValueData as String: bytes] as CFDictionary) == errSecSuccess
        }
        return status == errSecSuccess
    }
    static func clear() { SecItemDelete(query as CFDictionary) }
    struct StoredCookie: Codable {
        let name, value: String
        let expires: Date?
        var cookie: HTTPCookie? {
            var properties: [HTTPCookiePropertyKey: Any] = [
                .name: name, .value: value, .domain: "music.163.com", .path: "/", .secure: "TRUE"
            ]
            if let expires {
                guard expires > Date() else { return nil }
                properties[.expires] = expires
            }
            return HTTPCookie(properties: properties)
        }
    }
}

struct Profile: Decodable {
    let userId: Int
    let nickname: String
    let avatarUrl: String?
    let vipType: Int?
}
private struct Identity: Decodable {
    struct User: Decodable { let id: Int }
    let code: Int
    let account: User?
    let profile: Profile?
}

fileprivate struct NetEase {
    let session: URLSession
    init(restore: Bool = false) {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.urlCredentialStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        if restore { SessionStore.load().forEach { config.httpCookieStorage?.setCookie($0) } }
        session = URLSession(configuration: config, delegate: OfficialOnly(), delegateQueue: nil)
    }
    var hasSession: Bool {
        session.configuration.httpCookieStorage?.cookies?.contains { $0.name == "MUSIC_U" && !$0.value.isEmpty } == true
    }

    func call<T: Decodable>(_ path: String, _ fields: [String:String] = [:], as: T.Type = T.self) async throws -> T {
        let catalog = Catalog(gateway: "", session: session)
        var req = try catalog.request(path, ["timestamp": String(Int(Date().timeIntervalSince1970 * 1000))])
        req.setValue("web", forHTTPHeaderField: "x-os")
        if !fields.isEmpty {
            req.setValue("https://music.163.com", forHTTPHeaderField: "Origin")
            req.httpMethod = "POST"
            var body = URLComponents()
            var parameters = fields
            if let csrf = session.configuration.httpCookieStorage?.cookies?.first(where: { $0.name == "__csrf" }) {
                parameters["csrf_token"] = csrf.value
            }
            body.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.httpBody = body.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: req)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.host == "music.163.com" else { throw CatalogError.invalidResponse }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func identity() async throws -> Profile {
        var expired = 0
        var last: Error = CatalogError.invalidResponse
        for path in ["w/nuser/account/get","nuser/account/get"] {
            do {
                let r = try await call(path, as: Identity.self)
                if r.code == 200, let id = r.account?.id, id > 0 {
                    if let profile = r.profile, id == profile.userId { return profile }
                    let detail: Identity = try await call("user/detail/\(id)")
                    if let profile = detail.profile, profile.userId == id { return profile }
                    last = CatalogError.invalidResponse
                } else if r.code == 301 || (r.code == 200 && r.account == nil) {
                    expired += 1
                } else { last = CatalogError.service(r.code) }
            } catch { try Task.checkCancellation(); last = error }
        }
        if expired == 2 { throw CatalogError.service(301) }
        throw last
    }

    func lists(_ uid: Int) async throws -> [Playlist] {
        struct Result: Decodable { let code: Int; let more: Bool?; let playlist: [Playlist]? }
        var all: [Playlist] = []
        var ids = Set<Int>()
        for _ in 0..<30 {
            let r: Result = try await call("user/playlist", ["uid":"\(uid)", "limit":"100", "offset":"\(all.count)", "includeVideo":"false"])
            guard let page = r.playlist else { throw CatalogError.service(r.code) }
            let fresh = page.filter { ids.insert($0.id).inserted }
            all += fresh
            if fresh.isEmpty || r.more != true { break }
        }
        return all
    }

    func frequent(_ uid: Int) async throws -> [Song] {
        struct Records: Decodable {
            struct Entry: Decodable { let song: Catalog.Track? }
            let weekData: [Entry]?
        }
        let records: Records = try await call("v1/play/record", ["uid":"\(uid)", "type":"1", "limit":"50"])
        return records.weekData?.compactMap { $0.song?.song } ?? []
    }

    func vip() async throws -> Int? {
        struct Reply: Decodable {
            struct Data: Decodable {
                struct Plan: Decodable { let vipLevel: Int?; let expireTime: Double? }
                let redVipLevel: Int?
                let redVipInfo: Plan?
            }
            let data: Data?
        }
        let r: Reply = try await call("music-vip-membership/front/vip/info")
        guard let info = r.data, let level = info.redVipLevel ?? info.redVipInfo?.vipLevel, level > 0 else { return nil }
        if let expiry = info.redVipInfo?.expireTime, expiry < Date().timeIntervalSince1970 * 1000 { return nil }
        return level
    }
}

@MainActor @Observable
final class Account {
    private var api = NetEase(restore: true)
    var session: URLSession { api.session }
    private(set) var profile: Profile?
    private(set) var lists: [Playlist] = []
    private(set) var frequent: [Song] = []
    private(set) var vip: Int?
    private(set) var likedIDs: Set<Int>?
    private(set) var likedSongs: [Song] = []
    private(set) var likedAdded: [Int: Int64] = [:]
    private(set) var loadingLikes = false
    private(set) var likesIncomplete = false
    @ObservationIgnored private var likeEdits: [Song] = []
    @ObservationIgnored private var likesTask: Task<Void, Never>?
    private(set) var busy = false
    var notice: String?
    var likeError: String?
    var activeLikes = Set<Int>()
    private var revision = 0
    var likedList: Playlist? { lists.first { $0.userId == profile?.userId && $0.specialType == 5 } }
    var created: [Playlist] { lists.filter { $0.userId == profile?.userId && $0.id != likedList?.id } }
    var saved: [Playlist] { lists.filter { $0.userId != profile?.userId } }

    func logout() {
        revision += 1
        likesTask?.cancel()
        SessionStore.clear()
        api.session.invalidateAndCancel()
        api = NetEase()
        profile = nil
        lists = []
        likeEdits = []
        likesTask = nil
        likedIDs = nil
        likedSongs = []
        likedAdded = [:]
        loadingLikes = false
        likesIncomplete = false
        activeLikes = []
        frequent = []
        vip = nil
        notice = nil
        busy = false
    }

    func refresh() async {
        guard api.hasSession, !busy, activeLikes.isEmpty else { return }
        busy = true
        let version = revision
        defer { if version == revision { busy = false } }
        do {
            let user = try await api.identity()
            guard version == revision else { return }
            profile = user
            await sync()
        } catch CatalogError.service(301) {
            if version == revision { logout(); notice = "登录已过期，请重新扫码。" }
        } catch {
            if version == revision && !Task.isCancelled { notice = "账号信息未能刷新，请下拉重试。" }
        }
    }

    private func sync() async {
        guard let uid = profile?.userId else { return }
        let version = revision
        let service = api
        struct Likes: Decodable { let ids: [Int]? }
        async let membership = try? service.vip()
        async let records = try? service.frequent(uid)
        async let likes = try? service.call("song/like/get", ["uid":"\(uid)"], as: Likes.self)
        let page = try? await service.lists(uid)
        let (level, week, liked) = await (membership, records, likes)
        guard version == revision, !Task.isCancelled else { return }
        vip = level
        if let page { lists = page }
        if let week { frequent = week }
        if let ids = liked?.ids { likedIDs = Set(ids) }
        loadLikedSongs(listID: likedList?.id, fallback: liked?.ids)
        notice = page == nil ? "歌单加载失败，请下拉重试。" : nil
        if !SessionStore.save(session) { notice = "签名未提供可用的钥匙串。登录仅在本次运行有效。" }
    }

    private func loadLikedSongs(listID: Int?, fallback: [Int]?) {
        likesTask?.cancel()
        likeEdits = []
        loadingLikes = true
        likesIncomplete = false
        let catalog = Catalog(gateway: "", session: session)
        let version = revision
        likesTask = Task {
            guard version == revision, !Task.isCancelled else { return }
            defer { if version == revision && !Task.isCancelled { loadingLikes = false } }
            var page: PlaylistTracks?
            if let listID { page = try? await catalog.playlist(listID) }
            guard version == revision, !Task.isCancelled else { return }
            if page == nil, let fallback { page = PlaylistTracks(ids: fallback) }
            guard var page else { likesIncomplete = true; return }
            // A truncated playlist may omit IDs that are still present in the likes response.
            if let fallback { page.includeMissing(fallback) }
            likedIDs = Set(page.ids)
            if !page.songs.isEmpty || page.ids.isEmpty { mergeLikes(page) }
            if page.ids.count > page.songs.count {
                do {
                    page = try await catalog.completing(page)
                    guard version == revision, !Task.isCancelled else { return }
                    mergeLikes(page)
                    likesIncomplete = page.songs.count < page.ids.count
                } catch {
                    if version == revision && !Task.isCancelled { likesIncomplete = true }
                }
            }
        }
    }

    // Preserve changes confirmed while a large playlist was loading.
    private func mergeLikes(_ page: PlaylistTracks) {
        let recentDates = likedAdded
        likedAdded = page.added
        for song in likeEdits {
            likedAdded[song.id] = recentDates[song.id]
            if likedSongs.contains(where: { $0.id == song.id }) { likedIDs?.insert(song.id) }
            else { likedIDs?.remove(song.id) }
        }
        let edited = Set(likeEdits.map(\.id))
        likedSongs = likeEdits.filter { likedIDs?.contains($0.id) == true }
            + page.newestFirst.filter { !edited.contains($0.id) && likedIDs?.contains($0.id) != false }
    }

    func toggleLike(_ song: Song) async {
        let id = song.id
        struct Status: Decodable { let code: Int }
        guard let likedIDs, !busy else { likeError = "请先在「我的」下拉刷新喜欢列表。"; return }
        guard activeLikes.insert(id).inserted else { return }
        let version = revision
        defer { if version == revision { activeLikes.remove(id) } }
        let like = !likedIDs.contains(id)
        do {
            let r: Status = try await api.call("radio/like", ["trackId":"\(id)", "like":String(like), "alg":"itembased", "time":"3"])
            guard version == revision else { return }
            guard r.code == 200 else { throw CatalogError.service(r.code) }
            if loadingLikes {
                likeEdits.removeAll { $0.id == id }
                likeEdits.insert(song, at: 0)
            }
            likedSongs.removeAll { $0.id == id }
            if like {
                self.likedIDs?.insert(id)
                if !likedAdded.isEmpty { likedAdded[id] = Int64(Date().timeIntervalSince1970 * 1000) }
                likedSongs.insert(song, at: 0)
            } else {
                self.likedIDs?.remove(id)
                likedAdded[id] = nil
            }
        } catch { if version == revision { likeError = "网易云未确认这次修改，请稍后再试。" } }
    }

    fileprivate func accept(_ candidate: NetEase) async throws {
        guard candidate.hasSession else { throw SignInError.notReady }
        let version = revision
        let user = try await candidate.identity()
        try Task.checkCancellation()
        guard version == revision else { throw CancellationError() }
        logout()
        api = candidate
        profile = user
        if !SessionStore.save(session) { notice = "本机钥匙串不可用，本次登录仅在应用运行期间有效。" }
        busy = true
        let active = revision
        Task {
            await sync()
            if revision == active { busy = false }
        }
    }
}

enum SignInError: LocalizedError {
    case notReady, expired, webRequired, rejected(Int)
    var errorDescription: String? {
        switch self {
        case .notReady: "还未收到网易云的登录确认，请在官方页面完成登录后重试。"
        case .expired: "二维码已过期，请刷新。"
        case .webRequired: "网易云要求额外验证（8821），请改用官方网页登录并完成验证。"
        case .rejected(let code): "网易云未确认登录（\(code)），请使用官方网页登录。"
        }
    }
}

// A single sheet owns one candidate. A failed verification never replaces an existing account.
@MainActor
final class LoginAttempt {
    private let candidate = NetEase()
    private var key: String?
    private var deadline = Date.distantPast
    private var accepted = false
    private struct Reply: Decodable {
        struct Payload: Decodable { let unikey, redirectUrl: String? }
        let code: Int
        let unikey, redirectUrl: String?
        let data: Payload?
    }
    enum Step { case waiting, scanned, verify(URL), complete }
    static let official = URL(string:"https://music.163.com/login")!

    static func trusted(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, let host = url.host?.lowercased() else { return false }
        return host == "music.163.com" || host.hasSuffix(".music.163.com") ||
            host == "qa-yyy.igame.163.com" || host == "reg.163.com" || host == "dl.reg.163.com" ||
            host == "passport.163.com" || host == "dun.163.com" || host.hasSuffix(".dun.163.com")
    }

    func cancel() {
        if !accepted { candidate.session.invalidateAndCancel() }
    }

    func begin() async throws -> URL {
        let reply: Reply = try await candidate.call("login/qrcode/unikey", ["type":"3"])
        if reply.code == 8821 { throw SignInError.webRequired }
        guard reply.code == 200, let value = reply.unikey ?? reply.data?.unikey, !value.isEmpty else {
            throw SignInError.rejected(reply.code)
        }
        key = value
        deadline = Date().addingTimeInterval(180)
        return Self.official.appending(queryItems:[URLQueryItem(name:"codekey", value:value)])
    }

    func poll(_ account: Account) async throws -> Step {
        guard let key, Date() < deadline else { throw SignInError.expired }
        if candidate.hasSession {
            try await finish(account)
            return .complete
        }
        let state: Reply = try await candidate.call("login/qrcode/client/login", ["type":"3","key":key])
        switch state.code {
        case 800: throw SignInError.expired
        case 801: return .waiting
        case 802: return .scanned
        case 803, 200:
            try await finish(account)
            return .complete
        case 8821:
            if let raw = state.redirectUrl ?? state.data?.redirectUrl,
               let link = URL(string: raw), Self.trusted(link) { return .verify(link) }
            throw SignInError.webRequired
        default: throw SignInError.rejected(state.code)
        }
    }

    var browserSeed: [HTTPCookie] {
        candidate.session.configuration.httpCookieStorage?.cookies(for: Self.official) ?? []
    }

    // Only the isolated browser created for this login can supply session cookies.
    func useBrowserSession(_ cookies: [HTTPCookie], account: Account, verification: Bool) async throws -> Step {
        let jar = candidate.session.configuration.httpCookieStorage
        for cookie in cookies {
            let domain = cookie.domain.lowercased()
            guard ["music.163.com",".music.163.com",".163.com"].contains(domain),
                  cookie.path == "/", cookie.expiresDate.map({$0 > Date()}) ?? true else { continue }
            jar?.setCookie(cookie)
        }
        if candidate.hasSession {
            try await finish(account)
            return .complete
        }
        if verification { return try await poll(account) }
        throw SignInError.notReady
    }

    private func finish(_ account: Account) async throws {
        try Task.checkCancellation()
        try await account.accept(candidate)
        accepted = true
    }
}

// Private messages always use the signed-in, ephemeral official session.
extension Account {
    func inbox(owner: Int, offset: Int) async throws -> MailPage<Conversation> {
        guard profile?.userId == owner else { throw CatalogError.service(301) }
        return try await api.call("msg/private/users", [
            "offset": String(offset), "limit": "30", "total": "true"
        ])
    }

    func history(owner: Int, peer: Int, before: Int64) async throws -> MailPage<MailItem> {
        guard profile?.userId == owner else { throw CatalogError.service(301) }
        return try await api.call("msg/private/history", [
            "userId": String(peer), "time": String(before), "limit": "30", "total": "true"
        ])
    }

    func reply(owner: Int, peer: Int, text: String) async throws {
        struct Result: Decodable { let code: Int; let message: String?; let msg: String? }
        guard profile?.userId == owner, peer > 0, peer != owner else { throw CatalogError.service(301) }
        let result: Result = try await api.call("msg/private/send", [
            "type": "text", "msg": text, "userIds": "[\(peer)]"
        ])
        guard result.code == 200 else { throw MailError(code: result.code, message: result.message ?? result.msg) }
    }
}
