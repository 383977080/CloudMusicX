import SwiftUI

struct Discover: View {
    @Environment(Player.self) private var player
    @State private var daily: [Song] = []
    @State private var playlists: [Playlist] = []
    @State private var chart: [Song] = []
    @State private var failure: String?
    @State private var loading = true
    @State private var login = false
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
        loading = true
        let catalog = player.catalog
        async let recommendations = try? catalog.daily()
        async let hits = try? catalog.tracks(3778678)
        let value = await recommendations
        guard !Task.isCancelled, sequence == version else { return }
        daily = value ?? []
        loading = false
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

    private var dailySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("每日推荐")
            if loading { ProgressView().frame(maxWidth: .infinity, minHeight: 210) }
            else if let song = daily.first {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(daily.prefix(8)) { item in
                            ZStack(alignment: .bottomLeading) {
                                NavigationLink {
                                    TrackList(songs: daily).navigationTitle("每日推荐")
                                } label: {
                                    Artwork(url: item.art, radius: 0, pixels: 1000)
                                        .overlay(LinearGradient(colors: [.black.opacity(0.08), .clear, .black.opacity(0.85)],
                                                                startPoint: .top, endPoint: .bottom))
                                        .overlay(alignment: .topLeading) {
                                            Text(date, format: .dateTime.month().day().weekday(.wide))
                                                .font(.subheadline.weight(.semibold)).padding(.horizontal, 13).padding(.vertical, 8)
                                                .background(.black.opacity(0.36), in: Capsule()).padding(15)
                                        }
                                        .overlay(alignment: .bottomLeading) {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(item.name).font(.title2.bold())
                                                Text(item.artist).foregroundStyle(.white.opacity(0.8))
                                            }.lineLimit(1).padding(18).padding(.trailing, 60)
                                        }
                                }.buttonStyle(.plain)
                                Button { player.play(item, in: daily) } label: {
                                    Image(systemName: "play.fill").font(.title3)
                                        .frame(width: 46, height: 46).glassEffect(.regular.interactive(), in: Circle())
                                }.accessibilityLabel("播放" + item.name)
                                    .frame(maxWidth: .infinity, alignment: .trailing).padding(16)
                            }.frame(height: 226).foregroundStyle(.white).clipShape(.rect(cornerRadius: 20))
                                .containerRelativeFrame(.horizontal) { width, _ in min(width * 0.94, 470) }
                        }
                    }.scrollTargetLayout()
                }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).contentMargins(.horizontal, 20)
                HStack {
                    Text("\(daily.count) 首 · 每日更新").foregroundStyle(.secondary)
                    Spacer()
                    Button("播放全部", systemImage: "play.fill") { player.play(song, in: daily) }
                }.font(.subheadline.weight(.medium)).padding(.horizontal, 20)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text(account.profile == nil ? "登录网易云音乐，获取今日推荐。" : "暂时无法获取今日推荐。")
                        .foregroundStyle(.secondary)
                    if account.profile == nil { Button("登录网易云音乐") { login = true }.buttonStyle(.borderedProminent) }
                    else { Button("重试") { reload += 1 }.buttonStyle(.bordered) }
                }.padding(.horizontal, 20)
            }
        }
    }

    private func card(_ list: Playlist) -> some View {
        NavigationLink { PlaylistView(list: list) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Artwork(url: list.art, radius: 13, pixels: 500).aspectRatio(1, contentMode: .fit)
                Text(list.name).lineLimit(2).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
            }
        }.buttonStyle(.plain)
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
            NavigationLink { TrackList(songs: songs).navigationTitle(title) } label: {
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
    @State private var songs: [Song]?
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let failure { RetryPanel(message: failure) { retry += 1 } }
            else if let songs { TrackList(songs: songs, cover: list) }
            else { ProgressView() }
        }
        .navigationTitle("歌单").navigationBarTitleDisplayMode(.inline)
        .task(id: "\(player.sourceKey)|\(retry)") {
            failure = nil
            do { songs = try await player.catalog.tracks(list.id) }
            catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}
