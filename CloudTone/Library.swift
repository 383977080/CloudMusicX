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
    @Namespace private var cards
    @State private var localFavorites = false
    @State private var showLikes = false
    @State private var gallery: Bool?
    private var account: Account { player.account }
    private var likes: [Song] { account.profile == nil ? player.favorites : account.likedSongs }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if let notice = account.notice { Text(notice).font(.footnote).foregroundStyle(.secondary) }
                let columns = typeSize.isAccessibilitySize ? 1 : 3
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns)) {
                    Button { showLikes = true } label: {
                        LibraryTile(title: "我喜欢的音乐", art: likes.first?.art, icon: "heart.fill",
                                    color: .pink, count: account.likedIDs?.count ?? likes.count)
                            .matchedTransitionSource(id: "likes", in: cards)
                    }
                    .musicMenu {
                        Button("查看喜欢的音乐", systemImage: "heart") { showLikes = true }
                        if !likes.isEmpty { PlayActions { _ in likes } }
                        if !player.favorites.isEmpty {
                            Button("本地收藏", systemImage: "star.fill") { localFavorites = true }
                        }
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
                .navigationTransition(.zoom(sourceID: "likes", in: cards))
        }
        .navigationDestination(isPresented: $showLikes) { LikedMusic().navigationTransition(.zoom(sourceID: "likes", in: cards)) }
        .navigationDestination(item: $gallery) { created in
            PlaylistGallery(title: created ? "自建歌单" : "收藏歌单", created: created)
                .navigationTransition(.zoom(sourceID: created, in: cards))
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
    }

    @ViewBuilder private func collection(_ title: String, created: Bool, icon: String, color: Color) -> some View {
        let lists = created ? account.created : account.saved
        let tile = LibraryTile(title: title, art: lists.first?.art, icon: icon, color: color,
                               count: account.profile == nil ? nil : lists.count)
        Button {
            if account.profile == nil { login = true } else { gallery = created }
        } label: { tile.matchedTransitionSource(id: created, in: cards) }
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

    private func recentAlbums(_ songs: [Song]) -> some View {
        LazyVGrid(columns: albumColumns, spacing: 20) {
            ForEach(AlbumPreview.recent(from: songs)) { item in
                CardLink { AlbumPage(source: item.song) } label: {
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

struct AlbumPage: View {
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
                            CardLink { PlaylistView(list: list) } label: {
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
    @State private var login = false
    @State private var confirmLogout = false

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version)（构建号 \(build)）"
    }

    private var identity: some View {
        VStack(spacing: 12) {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            Image("Brand").resizable().frame(width: 92, height: 92)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.black.opacity(0.06)))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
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
                }
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                identity
                accountInfo
                Section("播放") {
                    NavigationLink {
                        Form {
                            Section("预览") {
                                Text("听见每一个音符")
                                    .font(.system(size: fontSize, weight: .bold))
                                    .padding(.vertical, 14)
                            }
                            Section("歌词字号") {
                                HStack {
                                    Image(systemName: "textformat.size.smaller")
                                    Slider(value: $fontSize, in: 16...38, step: 1).accessibilityLabel("歌词字号")
                                    Text("\(Int(fontSize))").monospacedDigit().frame(width: 32)
                                }
                            }
                        }.navigationTitle("歌词设置")
                    } label: {
                        LabeledContent("歌词设置", value: "\(Int(fontSize)) pt")
                    }
                    NavigationLink {
                        Form {
                            Section {
                                Picker("音频质量", selection: $quality) {
                                    ForEach(AudioQuality.allCases) { Text($0.title).tag($0.rawValue) }
                                }.pickerStyle(.inline)
                            } footer: {
                                Text("下次载入歌曲时生效。实际音质受曲源、会员权限和音乐服务支持范围限制。")
                            }
                        }.navigationTitle("音频质量")
                    } label: {
                        LabeledContent("音频质量", value: (AudioQuality(rawValue: quality) ?? .high).title)
                    }
                }
                if player.account.profile != nil {
                    Section {
                        Button("退出登录", role: .destructive) { confirmLogout = true }
                            .frame(maxWidth: .infinity)
                            .confirmationDialog("退出将停止播放并清除此设备上的登录信息。", isPresented: $confirmLogout, titleVisibility: .visible) {
                                Button("退出登录", role: .destructive) { player.signOut(); dismiss() }
                            }
                    }
                }
                Section("关于 CloudMusicX") {
                    Text("CloudMusicX 是用原生 SwiftUI 构建的第三方网易云音乐客户端，专注于流畅的播放和逐字歌词体验。")
                    LabeledContent("版本", value: appVersion)
                    Text("本应用由第三方独立开发，与网易云音乐及 Apple 无官方关联。音乐、歌词、封面和商标归各自权利人所有。请仅使用你有权访问的内容。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    NavigationLink("隐私说明") { PrivacyDetails() }
                    NavigationLink("参考项目与致谢") { ProjectCredits() }
                    if let url = URL(string: "https://github.com/FFFFNP/CloudMusicX") {
                        Link("在 GitHub 查看项目", destination: url)
                    }
                }
            }
            .navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $login) { ScanLogin() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        savedSize = fontSize
                        savedQuality = quality
                        dismiss()
                    }
                }
            }
        }
        // Initialize once for this sheet, not on each return from a subpage.
        .onAppear { fontSize = savedSize; quality = savedQuality }
    }
}

private struct PrivacyDetails: View {
    var body: some View {
        List {
            Section("账号与登录") {
                Text("登录和安全验证通过网易云官方服务完成。应用使用登录会话访问你的账号，不保存密码或短信验证码。")
                Text("登录凭据保存在设备钥匙串中。若签名不支持钥匙串，登录仅在本次运行期间有效。")
            }
            Section("访问网易云服务") {
                Text("默认情况下，搜索词、歌曲和歌单标识会发送给网易云服务，用于获取结果、播放地址、歌词和封面。登录后，喜欢或取消喜欢会同步到你的网易云账号。")
                Text("打开私信时，应用向网易云请求会话和消息。消息历史仅在内存中显示。点「发送」后，回复内容和收件人信息会发送给网易云。")
            }
            Section("本机数据与退出登录") {
                Text("应用在本机保存访客收藏、播放历史、队列、进度和偏好设置。退出登录会停止播放，清除本机会话、当前队列和续播进度，保留访客收藏、播放历史及偏好设置。")
                Text("反馈问题时，请勿公开登录二维码、Cookie、私信或其他个人信息。")
            }
        }
        .navigationTitle("隐私说明")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ProjectCredits: View {
    var body: some View {
        List {
            Section("界面与交互") {
                Text("界面布局与播放交互参考了 Apple Music。")
                project("MeloX", "youshen2/MeloX", "播放器缩放转场和歌词逐行跟随")
                project("BetterLyrics", "jayfunc/BetterLyrics", "逐字高亮与长音表现")
            }
            Section("歌词解析与同步") {
                project("Lyricify Lyrics Helper", "WXRIW/Lyricify-Lyrics-Helper", "YRC 时间戳与署名行解析")
                project("Lyricify Lyrics Helper Swift", "WXRIW/Lyricify-Lyrics-Helper-Swift", "YRC 音节解析")
                project("Apple Music Like Lyrics", "amll-dev/applemusic-like-lyrics", "连续播放与进度跳转时的歌词同步")
                project("LyricsKit", "ddddxxx/LyricsKit", "时间偏移和当前行定位")
            }
            Section("图标来源") {
                project("Simple Icons", "simple-icons/simple-icons", "网易云音乐标志轮廓，调整了颜色和材质")
            }
            Section("许可说明") {
                Text("各参考项目的许可条款见对应仓库。CloudMusicX 目前未指定开源许可证。")
            }
        }
        .navigationTitle("参考项目与致谢")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func project(_ name: String, _ repository: String, _ description: String) -> some View {
        if let url = URL(string: "https://github.com/" + repository) {
            Link(destination: url) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(name, systemImage: "arrow.up.right.square")
                    Text(description).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}
