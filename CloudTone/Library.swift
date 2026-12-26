import SwiftUI
import CoreImage.CIFilterBuiltins

private let albumColumns = [GridItem(.adaptive(minimum: 132, maximum: 225), spacing: 14, alignment: .top)]

struct ProfileAvatar: View {
    @Environment(Player.self) private var player
    let size: CGFloat

    var body: some View {
        AsyncImage(url: Catalog.secureURL(player.account.profile?.avatarUrl)) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable().scaledToFit().foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.primary.opacity(0.08)))
        .accessibilityHidden(true)
    }
}

struct ProfileButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { ProfileAvatar(size: 30) }
            .accessibilityLabel("设置")
    }
}

struct Library: View {
    @Environment(Player.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var preferences = false
    @State private var login = false
    @State private var confirmLogout = false
    @State private var localFavorites = false
    @State private var showLikes = false
    @State private var gallery: Bool?
    private var account: Account { player.account }
    private var likes: [Song] { account.profile == nil ? player.favorites : account.likedSongs }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                accountRow.padding(.top, 6)
                if let notice = account.notice { Text(notice).font(.footnote).foregroundStyle(.secondary) }
                let columns = typeSize.isAccessibilitySize ? 1 : 3
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns)) {
                    Button { showLikes = true } label: {
                        LibraryTile(title: "我喜欢的音乐", art: likes.first?.art, icon: "heart.fill",
                                    color: .pink, count: account.likedIDs?.count ?? likes.count)
                    }
                    .musicMenu {
                        Button("查看喜欢的音乐", systemImage: "heart") { showLikes = true }
                        if !likes.isEmpty { PlayActions { _ in likes } }
                    } preview: {
                        MusicPreview(title: "我喜欢的音乐", art: likes.first?.art, icon: "heart.fill")
                    }
                    collection("自建歌单", created: true, icon: "music.note.list", color: .indigo)
                    collection("收藏歌单", created: false, icon: "bookmark.fill", color: .orange)
                }
                .buttonStyle(.plain)

                Divider()
                HStack {
                    Text("最近添加").font(.title2.bold())
                    if account.loadingLikes { ProgressView() }
                }
                if account.likesIncomplete {
                    Button("部分收藏未能加载，点此重试") { Task { await account.refresh() } }
                        .font(.subheadline)
                }
                if !likes.isEmpty {
                    recentAlbums(likes)
                } else if !account.loadingLikes && !account.busy && !account.likesIncomplete {
                    Text("点按歌曲旁的爱心，喜欢的歌曲所在的专辑会显示在这里。")
                        .foregroundStyle(.secondary)
                }
                if account.profile == nil && !player.history.isEmpty {
                    Text("最近播放").font(.title2.bold())
                    ForEach(player.history.prefix(6)) { song in SongRow(song: song, songs: player.history) }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .navigationTitle("我的")
        .navigationDestination(isPresented: $localFavorites) {
            TrackList(songs: player.favorites, newestFirst: true).navigationTitle("本地收藏")
        }
        .navigationDestination(isPresented: $showLikes) { LikedMusic() }
        .navigationDestination(item: $gallery) { created in
            PlaylistGallery(title: created ? "自建歌单" : "收藏歌单", created: created)
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink { TrackList(songs: player.history).navigationTitle("最近播放") } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }.accessibilityLabel("最近播放")
                ProfileButton { preferences = true }
            }
        }
        .refreshable { if player.gateway.isEmpty { await account.refresh() } }
        .sheet(isPresented: $preferences) { SettingsView() }
        .sheet(isPresented: $login) { ScanLogin() }
        .confirmationDialog("退出将停止播放并清除此设备上的登录信息。", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { player.signOut() }
        }
    }

    @ViewBuilder private func collection(_ title: String, created: Bool, icon: String, color: Color) -> some View {
        let lists = created ? account.created : account.saved
        let tile = LibraryTile(title: title, art: lists.first?.art, icon: icon, color: color,
                               count: account.profile == nil ? nil : lists.count)
        Button {
            if account.profile == nil { login = true } else { gallery = created }
        } label: { tile }
        .musicMenu {
            if account.profile == nil {
                Button("登录网易云音乐", systemImage: "person.crop.circle") { login = true }
            } else {
                Button("查看" + title, systemImage: icon) { gallery = created }
                Button("刷新歌单", systemImage: "arrow.clockwise") { Task { await account.refresh() } }
            }
        } preview: {
            MusicPreview(title: title, art: lists.first?.art, icon: icon, color: color)
        }
    }

    private var accountRow: some View {
        HStack(spacing: 10) {
            if let user = account.profile {
                ProfileAvatar(size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(user.nickname).font(.headline)
                    Text(account.vip.map { "黑胶 VIP · Lv." + String($0) } ?? ((user.vipType ?? 0) > 0 ? "VIP 会员" : "网易云音乐"))
                        .font(.subheadline).foregroundStyle(.pink)
                }.lineLimit(1)
                if account.busy { ProgressView() }
            } else {
                Button("登录网易云音乐", systemImage: "qrcode") { login = true }.font(.headline)
            }
            Spacer(minLength: 0)
            Menu {
                if account.profile == nil || !player.favorites.isEmpty {
                    Button("本地收藏", systemImage: "star.fill") { localFavorites = true }
                }
                if account.profile != nil {
                    Button("退出登录", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        confirmLogout = true
                    }
                }
            } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }
            .accessibilityLabel("更多")
        }.font(.title3)
    }

    private func recentAlbums(_ songs: [Song]) -> some View {
        LazyVGrid(columns: albumColumns, spacing: 20) {
            ForEach(AlbumPreview.recent(from: songs)) { item in
                NavigationLink { AlbumPage(source: item.song) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Artwork(url: item.song.art, radius: 12, pixels: 600)
                            .aspectRatio(1, contentMode: .fit)
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
                            .padding(.bottom, 4)
                        Text(item.title).font(.body).lineLimit(1)
                        Text(item.song.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.buttonStyle(.plain)
                .contentShape(Rectangle())
                .musicMenu {
                    PlayActions { try await $0.album(for: item.song).songs }
                    if let id = item.song.albumID {
                        ShareLink(item: URL(string: "https://music.163.com/album?id=\(id)")!) {
                            Label("分享专辑", systemImage: "square.and.arrow.up")
                        }
                    }
                } preview: {
                    MusicPreview(title: item.title, art: item.song.art, detail: item.song.artist)
                }
            }
        }
    }
}

private struct AlbumPage: View {
    @Environment(Player.self) private var player
    let source: Song
    @State private var album: MusicAlbum?
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let album {
                TrackList(songs: album.songs, album: album)
            } else if let failure {
                RetryPanel(message: failure) { retry += 1 }
            } else {
                ProgressView("正在加载专辑")
            }
        }
        .navigationTitle("专辑")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(player.sourceKey)|\(source.id)|\(retry)") {
            failure = nil
            album = nil
            do {
                let result = try await player.catalog.album(for: source)
                try Task.checkCancellation()
                album = result
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}

private struct LibraryTile: View {
    let title: String
    let art: URL?
    let icon: String
    let color: Color
    let count: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            RoundedRectangle(cornerRadius: 12).fill(color.gradient)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let art {
                        Artwork(url: art, radius: 12, pixels: 480)
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
                            .overlay(alignment: .bottomLeading) {
                                Image(systemName: icon).font(.footnote.bold()).foregroundStyle(.white)
                                    .frame(width: 28, height: 28)
                                    .background(.black.opacity(0.48), in: .circle).padding(7)
                            }
                    } else {
                        Image(systemName: icon).font(.largeTitle).foregroundStyle(.white)
                    }
                }
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
            if let count {
                Text("\(count)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct LikedMusic: View {
    @Environment(Player.self) private var player
    var body: some View {
        let account = player.account
        let songs = account.profile == nil ? player.favorites : account.likedSongs
        Group {
            if songs.isEmpty && (account.busy || account.loadingLikes) { ProgressView() }
            else {
                TrackList(songs: songs, added: account.likedAdded, newestFirst: true)
                    .safeAreaInset(edge: .bottom) {
                        if account.likesIncomplete {
                            Button("部分收藏未能加载，重试") { Task { await account.refresh() } }.buttonStyle(.bordered)
                        }
                    }
            }
        }.navigationTitle("我喜欢的音乐")
    }
}

private struct PlaylistGallery: View {
    @Environment(Player.self) private var player
    let title: String
    let created: Bool

    var body: some View {
        let lists = created ? player.account.created : player.account.saved
        Group {
            if lists.isEmpty {
                if player.account.busy { ProgressView() }
                else { ContentUnavailableView("暂无歌单", systemImage: "music.note.list") }
            } else {
                ScrollView {
                    LazyVGrid(columns: albumColumns, spacing: 20) {
                        ForEach(lists) { list in
                            NavigationLink { PlaylistView(list: list) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Artwork(url: list.art, radius: 12, pixels: 600).aspectRatio(1, contentMode: .fit)
                                    Text(list.name).lineLimit(2).multilineTextAlignment(.leading)
                                    Text("\(list.trackCount ?? 0) 首").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }.buttonStyle(.plain).playlistMenu(list)
                        }
                    }.padding(20)
                }
            }
        }.navigationTitle(title)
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
    @State private var login = false
    @State private var failure: String?
    private var trimmed: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var identity: some View {
        VStack(spacing: 12) {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            Image("Brand").resizable().frame(width: 92, height: 92)
                .clipShape(shape)
                .overlay { Color.clear.glassEffect(.clear, in: shape) }
                .shadow(color: .red.opacity(0.18), radius: 12, y: 6)
            Text("CloudMusicX").font(.title2.bold())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .listRowBackground(Color.clear)
    }

    private var accountInfo: some View {
        Section("网易云音乐账号") {
            if let user = player.account.profile {
                HStack(spacing: 14) {
                    ProfileAvatar(size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(user.nickname).font(.headline)
                        Text("ID " + String(user.userId)).font(.subheadline).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                LabeledContent("黑胶 VIP 等级") {
                    if let vip = player.account.vip {
                        Text("Lv." + String(vip))
                            .fontWeight(.semibold).foregroundStyle(.pink)
                    } else if player.account.busy {
                        ProgressView()
                    } else {
                        Text(user.vipType == 0 ? "未开通" : "暂无等级信息")
                    }
                }
            } else {
                Button { login = true } label: {
                    HStack(spacing: 12) {
                        ProfileAvatar(size: 38)
                        Text("登录网易云音乐")
                    }
                }.disabled(checking)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                identity
                accountInfo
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
                Section("关于 CloudMusicX") {
                    Text("第三方音乐客户端，与网易云音乐无隶属关系。可播放范围由音乐服务和地区授权决定。")
                    Text("登录后喜欢操作将同步到网易云。自定义服务仅支持访客模式。")
                }
            }
            .navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $login) { ScanLogin() }
            .onChange(of: player.gateway) { address = player.gateway }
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
