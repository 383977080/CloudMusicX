import Foundation

struct MailPage<Entry: Decodable>: Decodable {
    let code: Int
    let msgs: [Entry]?
    let more: Bool?
    let message: String?

    func entries() throws -> [Entry] {
        guard code == 200 else { throw MailError(code: code, message: message) }
        guard let msgs else { throw CatalogError.invalidResponse }
        return msgs
    }
}

struct MailError: LocalizedError {
    let code: Int
    let message: String?
    var errorDescription: String? {
        if code == 301 { return "登录已过期，请在设置中重新登录。" }
        return message ?? "私信服务暂不可用（\(code)）"
    }
}

struct Contact: Decodable, Identifiable {
    let userId: Int
    let nickname: String?
    let avatarUrl: String?
    var id: Int { userId }
    var name: String { nickname ?? "用户 \(userId)" }
}

// NetEase may return the message as nested JSON, a JSON string or plain text.
struct MailBody: Decodable {
    let text: String
    private struct Payload: Decodable {
        struct Share: Decodable { let name: String? }
        let msg: String?
        let song, playlist, album: Share?
        var display: String {
            var parts = [String]()
            if let msg, !msg.isEmpty { parts.append(msg) }
            if let name = song?.name { parts.append("♫ " + name) }
            if let name = playlist?.name { parts.append("歌单 · " + name) }
            if let name = album?.name { parts.append("专辑 · " + name) }
            return parts.isEmpty ? "请在网易云音乐中查看此消息" : parts.joined(separator: "\n")
        }
    }
    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let raw = try? value.decode(String.self) {
            if let body = try? JSONDecoder().decode(Payload.self, from: Data(raw.utf8)) {
                text = body.display
            } else {
                text = raw.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") ? "请在网易云音乐中查看此消息" : raw
            }
        } else {
            text = (try? value.decode(Payload.self))?.display ?? "请在网易云音乐中查看此消息"
        }
    }
}

struct Conversation: Decodable {
    let fromUser, toUser: Contact?
    let lastMsg: MailBody?
    let lastMsgTime: Int64?
    let newMsgCount: Int?
    func peer(owner: Int) -> Contact? {
        [fromUser, toUser].compactMap { $0 }.first { $0.id != owner && $0.id > 0 }
    }
}

struct MailItem: Decodable, Identifiable {
    let id: Int64
    let time: Int64
    let fromUser: Contact?
    let msg: MailBody
    var date: Date { Date(timeIntervalSince1970: Double(time) / 1000) }
}
