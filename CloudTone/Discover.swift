import SwiftUI

struct Discover: View {
    @Environment(Player.self) private var player
    @State private var daily: [Song] = []
    @State private var playlists: [Playlist] = []
    @State private var chart: [Song] = []
    @State private var failure: String?
    @State private var login = false
    @State private var preferences = false
    @Namespace private var cards
    @State private var recommendation: RecommendationKind?
    @State private var reload = 0
    @State private var category = "全部"
    @State private var date = Date.now
    @State private var sequence = 0
    @Environment(\.scenePhase) private var phase

    private let radar = [
        Playlist(id: 3136952023, name: "私人雷达", coverImgUrl: "https://p1.music.126.net/J5Gf2W1XSuwOS0gegA9ryA==/109951168645398914.jpg", trackCount: 35),
        Playlist(id: 5320167908, name: "时光雷达", coverImgUrl: "https://p1.music.126.net/JgsoYaJgE6lJhTJ6yEghog==/109951168645396491.jpg", trackCount: 30),
        Playlist(id: 2829883282, name: "华语私人雷达", coverImgUrl: "https://p1.music.126.net/NaSOolKiCwxsljTiMWImTg==/109951169058725193.jpg", trackCount: 35)
    ]
    private let categories = ["全部", "华语", "流行", "摇滚", "电子", "轻音乐", "爵士", "说唱", "民谣", "古典"]
    private var account: Account { player.account }
    private var frequent: [Song] { account.frequent.isEmpty ? player.history : account.frequent }
    private var identity: String { "\(player.sourceKey)|\(reload)|\(Calendar.current.startOfDay(for: date))" }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                dailySection
                divider
                shelves("雷达歌单", radar)
                divider
                if !frequent.isEmpty {
                    songShelf(account.frequent.isEmpty ? "本机最近播放" : "最近常听", frequent)
                } else {
                    heading("最近常听")
                    if account.profile == nil {
                        Button("登录后查看本周常听歌曲", systemImage: "person.crop.circle") { login = true }
                            .padding(.horizontal, 20)
                    } else {
                        Text("暂无本周听歌记录").foregroundStyle(.secondary).padding(.horizontal, 20)
                    }
                }
                if !chart.isEmpty {
                    divider
                    songShelf("热歌榜", chart)
                }
                divider
                HStack {
                    heading("探索歌单")
                    Spacer()
                    Menu {
                        Picker("分类", selection: $category) {
                            ForEach(categories, id: \.self) { Text($0).tag($0) }
                        }
                    } label: { Label(category, systemImage: "chevron.down").font(.subheadline.bold()) }
                }.padding(.trailing, 20)
                if let failure { RetryPanel(message: failure) { reload += 1 } }
                else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 235), spacing: 14)], spacing: 18) {
                        ForEach(playlists) { card($0) }
                    }.padding(.horizontal, 20)
                }
            }.padding(.bottom, 24)
        }
        .navigationTitle("发现")
        .navigationDestination(item: $recommendation) { kind in
            RecommendationPage(kind: kind, seed: seed, initialDaily: daily)
                .navigationTransition(.zoom(sourceID: kind, in: cards))
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ProfileButton { preferences = true }
                    .buttonStyle(.plain)
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .sheet(isPresented: $preferences) { SettingsView() }
        .sheet(isPresented: $login) { ScanLogin() }
        .task(id: identity) { await refresh() }
        .task(id: "\(identity)|\(category)") { await explore() }
        .refreshable {
            if account.profile != nil { await account.refresh() }
            await refresh()
            await explore()
        }
        .onChange(of: phase) { if phase == .active { date = .now } }
    }

    private func refresh() async {
        sequence += 1
        let version = sequence
        let catalog = player.catalog
        async let recommendations = try? catalog.daily()
        async let hits = try? catalog.tracks(3778678)
        let value = await recommendations
        guard !Task.isCancelled, sequence == version else { return }
        daily = value ?? []
        let result = await hits
        guard !Task.isCancelled, sequence == version else { return }
        chart = result ?? []
    }

    private func explore() async {
        failure = nil
        let chosen = category
        do {
            let result = try await player.catalog.explore(category: chosen)
            guard !Task.isCancelled, chosen == category else { return }
            playlists = result
        } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }

    private var divider: some View { Divider().padding(.leading, 20) }
    private func heading(_ title: String) -> some View {
        Text(title).font(.title2.bold()).padding(.horizontal, 20)
    }

    private var seed: Song? {
        player.current ?? player.history.first ?? frequent.first ?? daily.first ?? chart.first
    }

    private var dailySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("专属精选推荐")
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(RecommendationKind.allCases, id: \.self) { kind in
                        let card = RecommendationCard(kind: kind, date: date,
                            artwork: kind == .daily ? daily.first?.art : seed?.art)
                        Button { recommendation = kind } label: {
                            card.matchedTransitionSource(id: kind, in: cards) {
                                $0.clipShape(.rect(cornerRadius: 17))
                            }
                        }
                        .buttonStyle(.plain)
                        .containerRelativeFrame(.horizontal) { width, _ in
                            min(316, width * 0.68)
                        }
                        .contentShape(.interaction, RoundedRectangle(cornerRadius: 17))
                        .musicMenu {
                            Button("查看" + kind.rawValue, systemImage: "arrow.right.circle") { recommendation = kind }
                            if kind == .daily {
                                PlayActions { catalog in
                                    if !daily.isEmpty { return daily }
                                    return try await catalog.daily()
                                }
                            } else if let seed {
                                if kind == .songs {
                                    PlayActions { try await $0.similar(to: seed) }
                                } else if let artistID = seed.artistID {
                                    Button("播放歌手热门歌曲", systemImage: "play.fill") {
                                        player.playCollection(shuffled: false) { try await $0.popularSongs(by: artistID) }
                                    }
                                }
                                Button("播放参考歌曲", systemImage: "music.note") { player.play(seed, in: [seed]) }
                            }
                        } preview: {
                            card.frame(width: 190, height: 190 * 4 / 3)
                        }
                    }
                }.scrollTargetLayout()
            }
            .safeAreaPadding(.horizontal, 20)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }.padding(.top, 6)
    }

    private func card(_ list: Playlist) -> some View {
        CardLink { PlaylistView(list: list) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Artwork(url: list.art, radius: 13, pixels: 500).aspectRatio(1, contentMode: .fit)
                Text(list.name).lineLimit(2).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
            }
        }.buttonStyle(.plain).playlistMenu(list)
    }

    private func shelves(_ title: String, _ items: [Playlist]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(title)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(items) { item in
                        card(item).containerRelativeFrame(.horizontal) { width, _ in min(198, width * 0.43) }
                    }
                }.scrollTargetLayout()
            }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).contentMargins(.horizontal, 20)
        }
    }

    private func songShelf(_ title: String, _ songs: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLink { TrackList(songs: songs).navigationTitle(title) } label: {
                HStack(spacing: 5) {
                    Text(title).font(.title2.bold())
                    Image(systemName:"chevron.right").font(.headline).foregroundStyle(.secondary)
                }
            }.buttonStyle(.plain).padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack(spacing: 18) {
                    ForEach(0..<min(4,(songs.count+2)/3), id: \.self) { group in
                        VStack(spacing: 0) {
                            ForEach(Array(songs.dropFirst(group * 3).prefix(3))) { song in
                                SongRow(song: song, songs: songs)
                                Divider().padding(.leading, 64)
                            }
                            Spacer(minLength: 0)
                        }.containerRelativeFrame(.horizontal) { width, _ in min(440, width * 0.94) }
                    }
                }.scrollTargetLayout()
            }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).contentMargins(.horizontal, 20)
        }
    }
}
struct PlaylistView: View {
    @Environment(Player.self) private var player
    let list: Playlist
    @State private var page: PlaylistTracks?
    @State private var loadingMore = false
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let failure { RetryPanel(message: failure) { retry += 1 } }
            else if let page {
                TrackList(songs: page.songs, cover: list, added: page.added)
                    .safeAreaInset(edge: .bottom) {
                        if loadingMore { ProgressView("正在加载其余歌曲…").padding(8).background(.regularMaterial, in: .capsule) }
                        else if page.ids.count > page.songs.count {
                            Button("部分歌曲暂不可用，重试") { retry += 1 }.buttonStyle(.bordered)
                        }
                    }
            }
            else { ProgressView() }
        }
        .navigationTitle("歌单").navigationBarTitleDisplayMode(.inline)
        .task(id: "\(player.sourceKey)|\(retry)") {
            failure = nil
            let catalog = player.catalog
            do {
                let initial = try await catalog.playlist(list.id)
                try Task.checkCancellation()
                page = initial
                loadingMore = initial.ids.count > initial.songs.count
                if loadingMore {
                    let complete = try? await catalog.completing(initial)
                    guard !Task.isCancelled else { return }
                    if let complete { page = complete }
                    loadingMore = false
                }
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}
