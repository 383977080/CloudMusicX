import SwiftUI
import Combine

@main
struct CloudToneApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var player = Player()
    @Namespace private var transition
    @State private var expanded = false

    @State private var section = SectionTab.discover
    @State private var keyboard = false

    var body: some Scene {
        WindowGroup {
            TabView(selection: $section) {
                Tab("发现", systemImage: SectionTab.discover.icon, value: .discover) {
                    NavigationStack { Discover() }.toolbar(.hidden, for: .tabBar)
                }
                Tab("我的", systemImage: SectionTab.library.icon, value: .library) {
                    NavigationStack { Library() }.toolbar(.hidden, for: .tabBar)
                }
                Tab("搜索", systemImage: SectionTab.search.icon, value: .search) {
                    NavigationStack { Search() }.toolbar(.hidden, for: .tabBar)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 8) {
                if !keyboard {
                    VStack(spacing: 9) {
                        if let song = player.current {
                            MiniPlayer(song: song) { expanded = true }
                                .frame(maxWidth: 480, minHeight: 53)
                                .glassEffect(.regular, in: Capsule())
                                .matchedTransitionSource(id: "playing", in: transition)
                        }
                        CompactTabs(selection: $section)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 3)
                    .frame(maxWidth: .infinity)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboard = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboard = false }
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
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let cover {
                    Artwork(url: cover.art, radius: 16, pixels: 800)
                        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 245)
                        .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
                        .padding(.vertical, 22)
                    Text(cover.name).font(.title2.bold()).multilineTextAlignment(.center)
                    Text("可见曲目 · \(songs.count) 首").foregroundStyle(.secondary).font(.subheadline).padding(5)
                }
                if let first = songs.first {
                    HStack {
                        Button { player.play(first, in: songs) } label: {
                            Label("播放", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        Button {
                            let list = songs.shuffled()
                            if let start = list.first { player.play(start, in: list) }
                        } label: {
                            Label("随机播放", systemImage: "shuffle").frame(maxWidth: .infinity)
                        }
                    }.font(.headline).buttonStyle(.bordered).controlSize(.large).padding(.vertical, 16)
                }
                ForEach(songs) { song in
                    SongRow(song: song, songs: songs)
                    Divider().padding(.leading, 64)
                }
            }.padding(.horizontal, 20)
        }
        .overlay {
            if songs.isEmpty { ContentUnavailableView("暂无歌曲", systemImage: "music.note.list") }
        }
    }
}

private enum SectionTab: String, CaseIterable {
    case discover = "发现"
    case library = "我的"
    case search = "搜索"

    var icon: String {
        switch self {
        case .discover: "music.note.house.fill"
        case .library: "person.crop.circle.fill"
        case .search: "magnifyingglass"
        }
    }
}

private struct CompactTabs: View {
    @Binding var selection: SectionTab
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var highlight
    @ScaledMetric(relativeTo: .caption) private var buttonWidth: CGFloat = 76

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SectionTab.allCases, id: \.self) { tab in
                let selected = tab == selection
                Button {
                    withAnimation(reduced ? nil : .snappy(duration: 0.28)) { selection = tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon).font(.system(size: 21, weight: .medium))
                            .frame(height: 23)
                        Text(tab.rawValue).font(.caption2.weight(.semibold)).lineLimit(1)
                    }
                    .frame(width: min(86, max(66, buttonWidth)), height: 50)
                    .foregroundStyle(selected ? Color.pink : Color.primary)
                    .background {
                        if selected {
                            Capsule().fill(.primary.opacity(0.09))
                                .matchedGeometryEffect(id: "selected", in: highlight)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .contain)
    }
}
