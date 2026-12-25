import SwiftUI
import CoreImage.CIFilterBuiltins

struct Library: View {
    @Environment(Player.self) private var player
    @State private var preferences = false
    @State private var login = false
    @State private var confirmLogout = false
    private var account: Account { player.account }

    var body: some View {
        List {
            Section {
                if let user = account.profile {
                    HStack(spacing: 16) {
                        Artwork(url: Catalog.secureURL(user.avatarUrl), radius: 40).frame(width: 72, height: 72)
                        VStack(alignment: .leading, spacing: 7) {
                            Text(user.nickname).font(.title2.bold())
                            Label(account.vip ?? ((user.vipType ?? 0) > 0 ? "VIP 会员" : "网易云音乐"),
                                  systemImage: (user.vipType ?? 0) > 0 ? "crown.fill" : "music.note")
                                .font(.subheadline.weight(.medium)).foregroundStyle(.pink)
                        }
                        Spacer()
                        if account.busy { ProgressView() }
                    }
                } else {
                    Button { login = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 56)).foregroundStyle(.tertiary)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("登录网易云音乐").font(.headline).foregroundStyle(.primary)
                                Text("查看喜欢的音乐和私人歌单").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "qrcode").font(.title2).foregroundStyle(.pink)
                        }
                    }.buttonStyle(.plain)
                }
                if let notice = account.notice { Text(notice).font(.footnote).foregroundStyle(.secondary) }
            }.listRowSeparator(.hidden)

            if let list = account.likedList {
                NavigationLink { PlaylistView(list: list) } label: {
                    Label("我喜欢的音乐", systemImage: "heart.fill").badge(account.likedIDs?.count ?? list.trackCount ?? 0)
                }
            }
            if account.profile == nil || !player.favorites.isEmpty {
                NavigationLink {
                    TrackList(songs: player.favorites).navigationTitle("本地收藏")
                } label: { Label("本地收藏", systemImage: "star.fill").badge(player.favorites.count) }
            }
            NavigationLink {
                TrackList(songs: player.history).navigationTitle("最近播放")
            } label: { Label("最近播放", systemImage: "clock.arrow.circlepath").badge(player.history.count) }
            if account.profile != nil {
                playlistSection("自建歌单", account.created)
                playlistSection("收藏歌单", account.saved)
                Section {
                    Button("退出登录", role: .destructive) { confirmLogout = true }
                } footer: { Text("喜欢操作会同步到网易云音乐。最近播放与本地收藏仅保存在此设备。") }
            } else if !player.history.isEmpty {
                Section("最近播放") {
                    ForEach(player.history.prefix(6)) { song in SongRow(song: song, songs: player.history) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("我的")
        .toolbar { Button("设置", systemImage: "gearshape") { preferences = true } }
        .refreshable { if player.gateway.isEmpty { await account.refresh() } }
        .sheet(isPresented: $preferences) { SettingsView() }
        .sheet(isPresented: $login) { ScanLogin() }
        .confirmationDialog("退出将停止播放并清除此设备上的登录信息。", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { player.signOut() }
        }
    }

    private func playlistSection(_ title: String, _ lists: [Playlist]) -> some View {
        Section {
            if lists.isEmpty { Text(account.busy ? "载入中…" : "暂无歌单").foregroundStyle(.secondary) }
            ForEach(lists) { list in
                NavigationLink { PlaylistView(list: list) } label: {
                    HStack(spacing: 12) {
                        Artwork(url: list.art).frame(width: 60, height: 60)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(list.name).lineLimit(2)
                            Text("\(list.trackCount ?? 0) 首").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } header: { Text(title).font(.title2.bold()).foregroundStyle(.primary) }
    }
}

struct Search: View {
    @Environment(Player.self) private var player
    @State private var input: String
    init(input: String = "") { _input = State(initialValue: input) }
    @State private var results: [Song]?
    @State private var failure: String?
    @State private var retry = 0
    private var term: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            if term.isEmpty {
                List {
                    Section("按风格搜索") {
                        ForEach(["华语流行", "独立摇滚", "爵士", "迷幻电子", "钢琴", "说唱"], id: \.self) { style in
                            Button { input = style } label: { Label(style, systemImage: "magnifyingglass") }
                        }
                    }
                }.listStyle(.plain)
            } else if let failure {
                RetryPanel(message: failure) { retry += 1 }
            } else if let results {
                if results.isEmpty { ContentUnavailableView.search(text: term) }
                else { TrackList(songs: results) }
            } else { ProgressView("正在搜索") }
        }
        .navigationTitle("搜索")
        .searchable(text: $input, prompt: "歌曲、歌手或专辑")
        .scrollDismissesKeyboard(.immediately)
        .task(id: "\(player.gateway)|\(term)|\(retry)") {
            results = nil
            failure = nil
            guard !term.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(350))
                let songs = try await player.catalog.search(term)
                try Task.checkCancellation()
                results = songs
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}

struct SettingsView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lyricsSize") private var savedSize = 26.0
    @AppStorage("audioQuality") private var savedQuality = AudioQuality.high.rawValue
    @State private var fontSize = 26.0
    @State private var quality = AudioQuality.high.rawValue
    @State private var address = ""
    @State private var checking = false
    @State private var failure: String?
    private var trimmed: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("歌词") {
                    Text("听见每一个音符").font(.system(size: fontSize, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
                    HStack {
                        Image(systemName: "textformat.size.smaller")
                        Slider(value: $fontSize, in: 16...38, step: 1).accessibilityLabel("歌词字号")
                        Text("\(Int(fontSize))").monospacedDigit().frame(width: 32)
                    }
                }
                Section {
                    Picker("音频质量", selection: $quality) {
                        ForEach(AudioQuality.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                } header: { Text("播放") } footer: {
                    Text("下次载入歌曲时生效。实际音质受曲源、会员权限和音乐服务支持范围限制。")
                }

                Section {
                    TextField("默认直连网易云音乐", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .disabled(checking)
                    if !address.isEmpty {
                        Button("恢复默认地址") { address = "" }.disabled(checking)
                    }
                    if !Catalog.validGateway(trimmed) {
                        Text("请输入不含账号、密码和查询参数的 HTTPS 地址。").foregroundStyle(.red)
                    }
                    if checking { ProgressView("正在检查歌单接口") }
                    if let failure { Text(failure).foregroundStyle(.red) }
                } header: { Text("音乐服务") }
                footer: {
                    Text("留空使用网易云音乐公开接口。也可填写你信任的 NeteaseCloudMusicApi 兼容服务 HTTPS 根地址。搜索词和曲目编号会发送给该服务。切换服务将停止播放。登录时请先退出账号再更换服务。")
                }
                Section("关于云听") {
                    Text("第三方音乐客户端，与网易云音乐无隶属关系。可播放范围由音乐服务和地区授权决定。")
                    Text("登录后喜欢操作将同步到网易云。自定义服务仅支持访客模式。")
                }
            }
            .navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
            .onAppear { address = player.gateway; fontSize = savedSize; quality = savedQuality }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(checking) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        if trimmed.isEmpty || trimmed == player.gateway {
                            savedSize = fontSize; savedQuality = quality
                            player.configure(trimmed)
                            dismiss()
                            return
                        }
                        checking = true
                        failure = nil
                        Task {
                            defer { checking = false }
                            do {
                                _ = try await Catalog(gateway: trimmed).explore(category: "全部")
                                savedSize = fontSize; savedQuality = quality
                                player.configure(trimmed)
                                dismiss()
                            } catch { failure = error.localizedDescription }
                        }
                    }.disabled((player.account.profile != nil && !trimmed.isEmpty) || checking || !Catalog.validGateway(trimmed))
                }
            }
        }.interactiveDismissDisabled(checking)
    }
}
