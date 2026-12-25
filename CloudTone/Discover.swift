import SwiftUI

struct Discover: View {
    @Environment(Player.self) private var player
    @State private var playlists: [Playlist] = []
    @State private var chart: [Song] = []
    @State private var failure: String?
    @State private var chartFailure: String?
    @State private var category = "全部"
    @State private var preferences = false
    @State private var retry = 0
    private let categories = ["全部", "华语", "流行", "摇滚", "电子", "轻音乐", "爵士", "说唱", "民谣", "古典"]
    static let hotID = 3778678

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if playlists.isEmpty, let failure {
                    RetryPanel(message: failure) { retry += 1 }
                } else if playlists.isEmpty {
                    ProgressView("正在获取精选歌单").frame(maxWidth: .infinity, minHeight: 250)
                } else {
                    featured
                }
                Divider().padding(.horizontal, 20)
                chartSection
                Divider().padding(.horizontal, 20)
                shelves
            }.padding(.bottom, 24)
        }
        .navigationTitle("发现")
        .toolbar {
            Button("设置", systemImage: "gearshape") { preferences = true }
        }
        .sheet(isPresented: $preferences) { SettingsView() }
        .task(id: "\(player.gateway)|\(category)|\(retry)") { await loadPlaylists() }
        .task(id: "\(player.gateway)|\(retry)") { await loadChart() }
        .refreshable { await loadPlaylists(); await loadChart() }
    }

    private var featured: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(playlists.prefix(5)) { list in
                    NavigationLink { PlaylistView(list: list) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("精选歌单")
                                .font(.caption.bold()).foregroundStyle(.pink)
                            Text(list.name).font(.title3.weight(.semibold)).lineLimit(1)
                            Artwork(url: list.art, radius: 18, pixels: 1000)
                                .frame(height: 230)
                                .overlay(alignment: .bottomLeading) {
                                    Label("\(list.trackCount ?? 0) 首", systemImage: "music.note.list")
                                        .font(.caption.bold()).foregroundStyle(.white)
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(.black.opacity(0.45), in: Capsule()).padding(14)
                                }.padding(.top, 4)
                        }.containerRelativeFrame(.horizontal) { width, _ in min(480, width * 0.94) }
                    }.buttonStyle(.plain)
                }
            }.scrollTargetLayout()
        }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).contentMargins(.horizontal, 20)
    }

    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink { PlaylistView(list: Playlist(id: Self.hotID, name: "热歌榜", coverImgUrl: chart.first?.art?.absoluteString, trackCount: chart.count)) } label: {
                HStack {
                    Text("热歌榜").font(.title2.bold())
                    Image(systemName: "chevron.right").font(.headline).foregroundStyle(.secondary)
                }
            }.buttonStyle(.plain).padding(.horizontal, 20)
            if let chartFailure {
                RetryPanel(message: chartFailure) { retry += 1 }
            } else if chart.isEmpty { ProgressView().frame(maxWidth: .infinity, minHeight: 80) }
            else {
                ScrollView(.horizontal) {
                    HStack(spacing: 18) {
                        ForEach(0..<min(4, (chart.count + 2) / 3), id: \.self) { group in
                            VStack(spacing: 0) {
                                ForEach(group*3..<min(group*3+3, chart.count), id: \.self) { index in
                                    SongRow(song: chart[index], songs: chart, rank: index+1)
                                    if index % 3 != 2 { Divider().padding(.leading, 64) }
                                }
                            }.containerRelativeFrame(.horizontal) { width, _ in min(440, width * 0.94) }
                        }
                    }.scrollTargetLayout()
                }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).contentMargins(.horizontal, 20)
            }
        }
    }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("探索歌单").font(.title2.bold()).padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack {
                    ForEach(categories, id: \.self) { item in
                        Button(item) { category = item }
                            .font(.subheadline.bold()).padding(.horizontal, 16).padding(.vertical, 9)
                            .foregroundStyle(item == category ? Color.white : Color.primary)
                            .background(item == category ? Color.pink : Color.secondary.opacity(0.12), in: Capsule())
                    }
                }.padding(.horizontal, 20)
            }.scrollIndicators(.hidden)
            if let failure, !playlists.isEmpty {
                RetryPanel(message: failure) { retry += 1 }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 136, maximum: 235), spacing: 14)],
                      alignment: .leading, spacing: 20) {
                ForEach(playlists.dropFirst(5)) { list in
                    NavigationLink { PlaylistView(list: list) } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            Artwork(url: list.art, radius: 12, pixels: 500).aspectRatio(1, contentMode: .fit)
                            Text(list.name).lineLimit(2, reservesSpace: true).font(.subheadline)
                                .multilineTextAlignment(.leading)
                        }
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 20)
        }
    }

    private func loadPlaylists() async {
        failure = nil
        do {
            let value = try await player.catalog.explore(category: category)
            try Task.checkCancellation()
            playlists = value
            if value.isEmpty { failure = "这个分类还没有歌单。" }
        } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }

    private func loadChart() async {
        chartFailure = nil
        do {
            let songs = try await player.catalog.tracks(Self.hotID)
            try Task.checkCancellation()
            chart = songs
            if songs.isEmpty { chartFailure = "榜单暂时为空。" }
        } catch { if !Task.isCancelled { chartFailure = error.localizedDescription } }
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
        .task(id: "\(player.gateway)|\(retry)") {
            failure = nil
            do { songs = try await player.catalog.tracks(list.id) }
            catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}
