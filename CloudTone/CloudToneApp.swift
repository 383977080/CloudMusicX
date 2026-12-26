import SwiftUI

@main
struct CloudToneApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var player = Player()
    @State private var miniFrame = CGRect.zero
    private enum Section { case discover, inbox, library, search }
    @State private var selection = Section.discover
    @State private var expanded = false
    @State private var options = false

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selection) {
                Tab("发现", image: selection == .discover ? "TabDiscoverSelected" : "TabDiscover", value: .discover) {
                    NavigationStack { Discover() }
                }
                Tab("私信", image: selection == .inbox ? "TabInboxSelected" : "TabInbox", value: .inbox) {
                    Inbox()
                }
                Tab("我的", image: selection == .library ? "TabLibrarySelected" : "TabLibrary", value: .library) {
                    NavigationStack { Library() }
                }
                Tab("搜索", systemImage: "magnifyingglass", value: .search, role: .prominent) {
                    NavigationStack { Search() }
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .tabViewBottomAccessory(isEnabled: player.current != nil && !options) {
                if let song = player.current {
                    MiniAccessory(song: song) {
                        if !options { expanded = true }
                    } options: {
                        if !expanded { options = true }
                    }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                            if !expanded && !options && frame.width > 0 && frame.height > 0 { miniFrame = frame }
                        }
                }
            }
            .tint(.pink)
            .allowsHitTesting(!expanded && !options)
            .accessibilityHidden(expanded || options)
            .overlay {
                if options, let song = player.current {
                    MiniOptions(song: song, source: miniFrame) { openPlayer in
                        options = false
                        expanded = openPlayer
                    }
                    .transition(.identity)
                } else if expanded {
                    NowPlaying(miniFrame: miniFrame) { expanded = false }
                        .playbackErrors()
                        .transition(.identity)
                }
            }
            .onChange(of: player.current?.id) { if player.current == nil { expanded = false; options = false } }
            .playbackErrors(active: !expanded)
            .task { if player.gateway.isEmpty { await player.account.refresh() } }
            .onChange(of: phase) { if phase != .active { player.checkpoint(force: true) } }
            .environment(player)
        }
    }
}

private struct PlaybackErrors: ViewModifier {
    @Environment(Player.self) private var player
    var active: Bool

    func body(content: Content) -> some View {
        content.alert("无法载入歌曲", isPresented: Binding(
            get: { active && player.collectionError != nil },
            set: { if !$0 { player.collectionError = nil } }
        )) { Button("好") {} } message: { Text(player.collectionError ?? "") }
        .alert("喜欢列表", isPresented: Binding(
            get: { active && player.account.likeError != nil },
            set: { if !$0 { player.account.likeError = nil } }
        )) { Button("好") {} } message: { Text(player.account.likeError ?? "") }
        .alert("无法播放", isPresented: Binding(
            get: { active && player.errorMessage != nil },
            set: { if !$0 { player.errorMessage = nil } }
        )) {
            Button("重试") { player.toggle() }
            Button("取消", role: .cancel) {}
        } message: { Text(player.errorMessage ?? "") }
    }
}

extension View {
    func playbackErrors(active: Bool = true) -> some View { modifier(PlaybackErrors(active: active)) }
}

struct Artwork: View {
    let url: URL?
    var radius: CGFloat = 9
    var pixels = 200

    private var source: URL? {
        guard let url, url.query == nil, url.host?.hasSuffix(".music.126.net") == true else { return url }
        return url.appending(queryItems: [URLQueryItem(name: "param", value: "\(pixels)y\(pixels)")])
    }

    var body: some View {
        Rectangle().fill(.quaternary)
            .overlay {
                AsyncImage(url: source) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else {
                        ZStack {
                            LinearGradient(colors: [.indigo.opacity(0.6), .pink.opacity(0.55)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                            Image(systemName: "music.note").foregroundStyle(.white)
                        }
                    }
                }
            }
            .clipShape(.rect(cornerRadius: radius))
    }
}

struct SongRow: View {
    @Environment(Player.self) private var player
    let song: Song
    let songs: [Song]
    var rank: Int? = nil
    var selected: Bool { player.current?.id == song.id }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                player.play(song, in: songs)
            } label: {
                HStack(spacing: 12) {
                    Artwork(url: song.art, radius: 7).frame(width: 52, height: 52)
                        .overlay {
                            if selected {
                                RoundedRectangle(cornerRadius: 7).fill(.black.opacity(0.42))
                                Image(systemName: "waveform").foregroundStyle(.white)
                            }
                        }
                    if let rank { Text("\(rank)").font(.headline).monospacedDigit() }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(song.name).foregroundStyle(selected ? Color.pink : Color.primary)
                        Text(song.artist).font(.subheadline).foregroundStyle(.secondary)
                    }.lineLimit(1)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { player.like(song) } label: {
                Image(systemName: player.liked(song) ? "heart.fill" : "heart")
                    .foregroundStyle(player.liked(song) ? Color.pink : Color.secondary)
                    .frame(width: 40, height: 44)
            }.buttonStyle(.plain)
                .accessibilityLabel(player.liked(song) ? "取消收藏" : "收藏")
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .musicMenu {
            Button("播放", systemImage: "play.fill") { player.play(song, in: songs) }
            if player.current != nil && !selected {
                Button("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward") {
                    player.playNext(song)
                }
            }
            SongActions(song: song)
        } preview: {
            MusicPreview(title: song.name, art: song.art, detail: song.artist, icon: "music.note")
        }
    }
}

struct RetryPanel: View {
    let message: String
    let retry: () -> Void
    var body: some View {
        ContentUnavailableView {
            Label("暂时无法加载", systemImage: "wifi.exclamationmark")
        } description: { Text(message) } actions: {
            Button("重新加载", action: retry).buttonStyle(.bordered)
        }
    }
}

struct TrackList: View {
    @Environment(Player.self) private var player
    let songs: [Song]
    var cover: Playlist? = nil
    var album: MusicAlbum? = nil
    var added: [Int: Int64] = [:]
    var newestFirst = false
    var showsSort = true
    @State private var order: TrackOrder = .original

    private var initialOrder: String {
        if newestFirst { return "最近添加" }
        return album == nil ? "歌单顺序" : "专辑顺序"
    }

    private var sortMenu: some View {
        Menu {
            Picker("排序方式", selection: $order) {
                ForEach(TrackOrder.allCases, id: \.self) { mode in
                    if mode == .original {
                        Text(initialOrder).tag(mode)
                    } else if mode == .newest || mode == .oldest {
                        if newestFirst ? (mode == .oldest) : !added.isEmpty {
                            Text(mode.rawValue).tag(mode)
                        }
                    } else { Text(mode.rawValue).tag(mode) }
                }
            }
        } label: {
            Label("排序", systemImage: "arrow.up.arrow.down")
                .foregroundStyle(order == .original ? Color.primary : Color.pink)
        }
        .accessibilityLabel("排序方式")
        .accessibilityValue(order == .original ? initialOrder : order.rawValue)
    }

    var body: some View {
        let visible = order.apply(to: songs, added: added)
        ScrollView {
            LazyVStack(spacing: 0) {
                if let title = album?.title ?? cover?.name {
                    Artwork(url: album?.art ?? cover?.art, radius: 16, pixels: 800)
                        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 245)
                        .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
                        .padding(.vertical, 22)
                    Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                    if let album {
                        Text(album.artist).font(.headline).foregroundStyle(.pink)
                            .multilineTextAlignment(.center).padding(.top, 3)
                    }
                    Text("共 \(visible.count) 首").foregroundStyle(.secondary).font(.subheadline).padding(5)
                }
                if visible.isEmpty {
                    ContentUnavailableView("暂无歌曲", systemImage: "music.note.list")
                }
                if let first = visible.first {
                    HStack {
                        Button { player.play(first, in: visible) } label: {
                            Label("播放", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        Button {
                            let list = visible.shuffled()
                            if let start = list.first { player.play(start, in: list) }
                        } label: {
                            Label("随机播放", systemImage: "shuffle").frame(maxWidth: .infinity)
                        }
                    }.font(.headline).buttonStyle(.bordered).controlSize(.large).padding(.vertical, 16)
                }
                ForEach(visible) { song in
                    SongRow(song: song, songs: visible)
                    Divider().padding(.leading, 64)
                }
            }.padding(.horizontal, 20)
        }
        .toolbar {
            if showsSort {
                ToolbarItem(placement: .topBarTrailing) { sortMenu }
            }
        }
    }
}
