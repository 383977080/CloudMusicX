import SwiftUI

struct Inbox: View {
    @Environment(Player.self) private var player
    @State private var login = false

    var body: some View {
        NavigationStack {
            Group {
                if let owner = player.account.profile?.userId {
                    Conversations(owner: owner)
                } else if player.account.busy {
                    ProgressView()
                } else {
                    ContentUnavailableView {
                        Label("登录后查看私信", systemImage: "bubble.left.and.bubble.right")
                    } description: {
                        Text("使用网易云音乐账号查看会话与回复。")
                    } actions: {
                        Button("登录网易云音乐") { login = true }.buttonStyle(.borderedProminent)
                    }
                }
            }.navigationTitle("私信")
        }
        .id(player.account.profile?.userId)
        .sheet(isPresented: $login) { ScanLogin() }
    }
}

private struct Conversations: View {
    @Environment(Player.self) private var player
    let owner: Int
    private struct Row: Identifiable {
        let peer: Contact
        let item: Conversation
        var id: Int { peer.id }
    }
    @State private var rows: [Row] = []
    @State private var offset = 0
    @State private var more = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        List {
            ForEach(rows) { row in
                NavigationLink {
                    Chat(owner: owner, peer: row.peer)
                } label: {
                    HStack(spacing: 12) {
                        AsyncImage(url: Catalog.secureURL(row.peer.avatarUrl)) { phase in
                            if let image = phase.image { image.resizable().scaledToFill() }
                            else { Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.secondary) }
                        }.frame(width: 50, height: 50).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(row.peer.name).font(.headline).lineLimit(1)
                                Spacer()
                                if let stamp = row.item.lastMsgTime {
                                    let date = Date(timeIntervalSince1970: Double(stamp) / 1000)
                                    Text(date, style: Calendar.current.isDateInToday(date) ? .time : .date)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            HStack {
                                Text(row.item.lastMsg?.text ?? "查看会话").lineLimit(2)
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Spacer()
                                if let unread = row.item.newMsgCount, unread > 0 {
                                    Text(unread > 99 ? "99+" : String(unread))
                                        .font(.caption2.bold()).foregroundStyle(.white)
                                        .padding(.horizontal, 6).frame(minHeight: 18).background(.pink, in: Capsule())
                                }
                            }
                        }
                    }.padding(.vertical, 5)
                }
            }
            if busy { ProgressView().frame(maxWidth: .infinity).listRowSeparator(.hidden) }
            else if let error {
                Button { Task { await load(reset: true) } } label: {
                    Label(error + "  轻点重试", systemImage: "arrow.clockwise")
                }
            } else if more {
                Button("更多会话") { Task { await load(reset: false) } }
            }
        }
        .listStyle(.plain)
        .overlay {
            if rows.isEmpty && !busy && error == nil {
                ContentUnavailableView("暂无私信", systemImage: "bubble.left.and.bubble.right")
            }
        }
        .task { await load(reset: true) }
        .refreshable { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let page = try await player.account.inbox(owner: owner, offset: reset ? 0 : offset)
            let list = try page.entries()
            guard !Task.isCancelled, player.account.profile?.userId == owner else { return }
            var updated = reset ? [] : rows
            var known = Set(updated.map(\.id))
            for item in list {
                if let peer = item.peer(owner: owner), known.insert(peer.id).inserted {
                    updated.append(Row(peer: peer, item: item))
                }
            }
            more = (page.more ?? (list.count == 30)) && updated.count > (reset ? 0 : rows.count)
            offset = (reset ? 0 : offset) + list.count
            rows = updated
            error = nil
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

private struct Chat: View {
    @Environment(Player.self) private var player
    let owner: Int
    let peer: Contact
    @State private var items = [MailItem]()
    @State private var draft = ""
    @State private var error: String?
    @State private var more = false
    @State private var busy = false
    @State private var sending = false
    @State private var scrollRequest = 0

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 13) {
                    if busy { ProgressView() }
                    else if more {
                        Button("查看更早的消息") { Task { await load(older: true) } }
                    }
                    if items.isEmpty && !busy && error == nil { Text("暂无消息").foregroundStyle(.secondary) }
                    ForEach(items) { item in
                        bubble(item)
                    }
                    Color.clear.frame(height: 1).id("end")
                }.padding(.horizontal, 16).padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onChange(of: scrollRequest) { proxy.scrollTo("end", anchor: .bottom) }
            .refreshable { await load() }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if let error {
                    Button { Task { await load() } } label: {
                        Label(error + "  刷新", systemImage: "arrow.clockwise").font(.footnote)
                    }
                }
                HStack(alignment: .bottom, spacing: 10) {
                    TextField("发送私信", text: $draft, axis: .vertical).lineLimit(1...4)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 21))
                        .disabled(sending)
                    Button { Task { await send() } } label: {
                        if sending { ProgressView().frame(width: 40, height: 40) }
                        else { Image(systemName: "arrow.up.circle.fill").font(.system(size: 36)) }
                    }.accessibilityLabel("发送")
                    .disabled(sending || busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.padding(.horizontal, 14).padding(.vertical, 8).background(.bar)
        }
        .navigationTitle(peer.name).navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func bubble(_ item: MailItem) -> some View {
        let mine = item.fromUser?.id == owner
        return VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
            Text(verbatim: item.msg.text)
                .textSelection(.enabled)
                .foregroundStyle(mine ? Color.white : Color.primary)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(mine ? Color.pink : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            Text(item.date.formatted(date: .abbreviated, time: .shortened))
                .font(.caption2).foregroundStyle(.secondary)
        }.padding(mine ? .leading : .trailing, 52)
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    private func load(older: Bool = false) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let before = older ? (items.first?.time ?? 0) : 0
            let page = try await player.account.history(owner: owner, peer: peer.id, before: before)
            let received = try page.entries()
            guard !Task.isCancelled, player.account.profile?.userId == owner else { return }
            var existing = Set(items.map(\.id))
            let additions = received.filter { existing.insert($0.id).inserted }
            items = (items + additions).sorted { ($0.time, $0.id) < ($1.time, $1.id) }
            if older || items.count == additions.count {
                more = !additions.isEmpty && (page.more ?? (received.count == 30))
            }
            if !older { scrollRequest += 1 }
            error = nil
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending, !busy else { return }
        sending = true
        defer { sending = false }
        do {
            try await player.account.reply(owner: owner, peer: peer.id, text: text)
            draft = ""
            await load()
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
