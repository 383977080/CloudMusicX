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

struct ScanLogin: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var message = "正在获取二维码…"
    @State private var retry = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text("扫码登录").font(.largeTitle.bold())
                    if !player.gateway.isEmpty {
                        Text("扫码仅使用网易云官方服务。切换到直连将停止当前播放。")
                        Button("切换为网易云直连") { player.configure("") }.buttonStyle(.borderedProminent)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22).fill(.white).shadow(color: .black.opacity(0.1), radius: 12)
                            if let image {
                                Image(uiImage: image).interpolation(.none).resizable().scaledToFit().padding(22)
                                    .accessibilityLabel("网易云登录二维码")
                            } else if message.hasPrefix("正在") { ProgressView().tint(.gray) }
                            else { Image(systemName: "qrcode").font(.system(size: 70)).foregroundStyle(.gray) }
                        }.frame(width: 252, height: 252)
                        Text(message).font(.headline)
                        Text("使用网易云音乐 App 扫码并确认。\n在同一部手机上，可先截图，再从网易云扫一扫的相册中选取。确认后请返回云听。")
                            .foregroundStyle(.secondary)
                        Button("刷新二维码", systemImage: "arrow.clockwise") { retry += 1 }.buttonStyle(.bordered)
                        Text("请勿分享二维码。仅在本机钥匙串保存网易云登录会话。").font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(28).multilineTextAlignment(.center)
            }
            .toolbar { Button("关闭") { dismiss() } }
            .task(id: "\(retry)\(player.gateway)") {
                guard player.gateway.isEmpty else { return }
                image = nil
                message = "正在获取二维码…"
                do {
                    try await player.account.scan { url, state in
                        message = state
                        guard let url else { image = nil; return }
                        let filter = CIFilter.qrCodeGenerator()
                        filter.message = Data(url.absoluteString.utf8)
                        filter.correctionLevel = "M"
                        if let result = filter.outputImage?.transformed(by: .init(scaleX: 8, y: 8)),
                           let cg = CIContext().createCGImage(result, from: result.extent) {
                            image = UIImage(cgImage: cg)
                        }
                    }
                    if player.account.profile != nil { dismiss() }
                } catch {
                    guard !Task.isCancelled else { return }
                    image = nil
                    message = "登录未完成，请刷新重试。\n" + error.localizedDescription
                }
            }
        }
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
    @State private var address = ""
    @State private var checking = false
    @State private var failure: String?
    private var trimmed: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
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
            .onAppear { address = player.gateway }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(checking) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        if trimmed.isEmpty || trimmed == player.gateway {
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
