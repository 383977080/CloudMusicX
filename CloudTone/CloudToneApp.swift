import SwiftUI

@main
struct CloudToneApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var player = Player()
    @Namespace private var transition
    @State private var expanded = false

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("发现", systemImage: "music.note.house.fill") {
                    NavigationStack { Discover() }
                }
                Tab("我的", systemImage: "person.crop.circle.fill") {
                    NavigationStack { Library() }
                }
                Tab("搜索", systemImage: "magnifyingglass") {
                    NavigationStack { Search() }
                }
            }
            .tabBarMinimizeBehavior(.never)
            .tabViewBottomAccessory(isEnabled: player.current != nil) {
                if let song = player.current {
                    MiniPlayer(song: song) { expanded = true }
                        .matchedTransitionSource(id: "playing", in: transition)
                }
            }
            .tint(.pink)
            .fullScreenCover(isPresented: $expanded) {
                NowPlaying().playbackErrors().navigationTransition(.zoom(sourceID: "playing", in: transition))
            }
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
        content.alert("喜欢列表", isPresented: Binding(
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
    var added: [Int: Int64] = [:]
    var newestFirst = false
    var showsControls = true
    @State private var query = ""
    @State private var order: TrackOrder = .original

    private var controls: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("筛选歌曲、歌手或专辑", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done)
                if !query.isEmpty {
                    Button("清除", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(.quaternary, in: .rect(cornerRadius: 12))
            Menu {
                Picker("排序方式", selection: $order) {
                    ForEach(TrackOrder.allCases, id: \.self) { mode in
                        if mode == .original {
                            Text(newestFirst ? "最近添加" : mode.rawValue).tag(mode)
                        } else if mode == .newest || mode == .oldest {
                            if !added.isEmpty || (newestFirst && mode == .oldest) {
                                Text(mode.rawValue).tag(mode)
                            }
                        } else { Text(mode.rawValue).tag(mode) }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down.circle" + (order == .original ? "" : ".fill"))
                    .font(.title2).frame(width: 44, height: 44)
            }
            .accessibilityLabel("排序方式")
            .accessibilityValue(newestFirst && order == .original ? "最近添加" : order.rawValue)
        }
        .padding(.top, 12)
    }

    var body: some View {
        let visible = order.apply(to: songs, query: query, added: added)
        ScrollView {
            LazyVStack(spacing: 0) {
                if let cover {
                    Artwork(url: cover.art, radius: 16, pixels: 800)
                        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 245)
                        .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
                        .padding(.vertical, 22)
                    Text(cover.name).font(.title2.bold()).multilineTextAlignment(.center)
                    Text("可见曲目 · \(visible.count) 首").foregroundStyle(.secondary).font(.subheadline).padding(5)
                }
                if showsControls { controls }
                if visible.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("暂无歌曲", systemImage: "music.note.list")
                    } else { ContentUnavailableView.search(text: query) }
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
        .scrollDismissesKeyboard(.interactively)
    }
}
