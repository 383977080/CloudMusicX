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

private struct NetEase {
    let session: URLSession
    init(restore: Bool = false) {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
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
        if !fields.isEmpty {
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
        var expired = false
        for path in ["w/nuser/account/get","nuser/account/get"] {
            let r = try await call(path, as: Identity.self)
            if let profile = r.profile, profile.userId > 0, r.account?.id == profile.userId { return profile }
            if r.code == 301 || (r.code == 200 && r.account == nil) { expired = true }
        }
        throw CatalogError.service(expired ? 301 : 500)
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

    func vip() async throws -> String? {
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
        return "黑胶 VIP · Lv.\(level)"
    }
}

@MainActor @Observable
final class Account {
    private var api = NetEase(restore: true)
    var session: URLSession { api.session }
    private(set) var profile: Profile?
    private(set) var lists: [Playlist] = []
    private(set) var frequent: [Song] = []
    private(set) var vip: String?
    private(set) var likedIDs: Set<Int>?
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
        SessionStore.clear()
        api.session.invalidateAndCancel()
        api = NetEase()
        profile = nil
        lists = []
        likedIDs = nil
        activeLikes = []
        frequent = []
        vip = nil
        notice = nil
        busy = false
    }

    func refresh() async {
        guard api.hasSession, !busy else { return }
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
        if let ids = liked?.ids, activeLikes.isEmpty { likedIDs = Set(ids) }
        if likedIDs == nil, let list = likedList,
           let songs = try? await Catalog(gateway: "", session: session).tracks(list.id), version == revision {
            likedIDs = Set(songs.map(\.id))
        }
        guard version == revision else { return }
        notice = page == nil ? "歌单加载失败，请下拉重试。" : nil
        if !SessionStore.save(session) { notice = "签名未提供可用的钥匙串。登录仅在本次运行有效。" }
    }

    func toggleLike(_ id: Int) async {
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
            if like { self.likedIDs?.insert(id) } else { self.likedIDs?.remove(id) }
        } catch { if version == revision { likeError = "网易云未确认这次修改，请稍后再试。" } }
    }

    func scan(update: (URL?, String) -> Void) async throws {
        struct QR: Decodable { let code: Int; let unikey: String? }
        let candidate = NetEase()
        var accepted = false
        defer { if !accepted { candidate.session.invalidateAndCancel() } }
        let response: QR = try await candidate.call("login/qrcode/unikey", ["type":"3"])
        guard let key = response.unikey, !key.isEmpty else { throw CatalogError.service(response.code) }
        let url = URL(string:"https://music.163.com/login")!.appending(queryItems:[URLQueryItem(name:"codekey",value:key)])
        update(url, "等待扫码")
        let deadline = Date().addingTimeInterval(180)
        while Date() < deadline {
            try await Task.sleep(for: .seconds(2))
            let state: QR = try await candidate.call("login/qrcode/client/login", ["type":"3","key":key])
            switch state.code {
            case 800: update(nil, "二维码已过期，请刷新"); return
            case 801: continue
            case 802: update(url, "扫码成功，请在网易云音乐中确认")
            case 803, 200:
                guard candidate.hasSession else { throw CatalogError.service(301) }
                let user = try await candidate.identity()
                try Task.checkCancellation()
                logout()
                api = candidate
                accepted = true
                profile = user
                _ = SessionStore.save(session)
                Task { await self.refresh() }
                return
            default: throw CatalogError.service(state.code)
            }
        }
        update(nil, "二维码已过期，请刷新")
    }
}
