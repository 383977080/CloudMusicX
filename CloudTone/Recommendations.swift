import SwiftUI

enum RecommendationKind: String, CaseIterable {
    case daily = "每日推荐"
    case songs = "相似歌曲"
    case lineup = "相似阵容"

    var colors: [Color] {
        switch self {
        case .daily: [.orange, .pink, .red]
        case .songs: [.cyan, .blue, .indigo]
        case .lineup: [.pink, .purple, .indigo]
        }
    }
}

struct RecommendationCard: View {
    let kind: RecommendationKind
    let date: Date
    let artwork: URL?
    private let outline = RoundedRectangle(cornerRadius: 17, style: .continuous)

    var body: some View {
        Rectangle()
            .fill(LinearGradient(colors: kind.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    let edge = proxy.size.width
                    ZStack {
                        if let artwork {
                            Artwork(url: artwork, radius: 0, pixels: 600)
                                .blur(radius: 10).scaleEffect(1.2).opacity(0.28)
                        }
                        motif(edge).offset(y: -edge * 0.10)
                    }.frame(width: edge, height: proxy.size.height)
                }
                // The scaled artwork and rings extend into adjacent links.
                .allowsHitTesting(false)
            }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.42)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                Text(kind.rawValue).font(.title.bold()).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.65).padding(18)
            }
            .clipShape(outline)
            .overlay(outline.strokeBorder(.primary.opacity(0.06)).allowsHitTesting(false))
            .contentShape(.interaction, outline)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(kind.rawValue)
    }

    @ViewBuilder private func motif(_ edge: CGFloat) -> some View {
        switch kind {
        case .daily:
            VStack(spacing: 0) {
                Text(date, format: .dateTime.weekday(.wide))
                    .font(.system(size: edge * 0.095, weight: .bold))
                    .foregroundStyle(.pink).lineLimit(1).minimumScaleFactor(0.65)
                Text(verbatim: String(Calendar.current.component(.day, from: date)))
                    .font(.system(size: edge * 0.29, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(Color(white: 0.14))
            }
            .frame(width: edge * 0.55, height: edge * 0.55)
            .background(.white, in: .rect(cornerRadius: edge * 0.12))
            .shadow(color: .black.opacity(0.2), radius: 6, y: 4)
        case .songs:
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    Circle().strokeBorder(.white.opacity(0.32 - Double(i) * 0.06), lineWidth: 1.4)
                        .frame(width: edge * (0.52 + CGFloat(i) * 0.2))
                }
                Image(systemName: "waveform").font(.system(size: edge * 0.30, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .lineup:
            ZStack {
                ForEach([-1, 1, 0], id: \.self) { i in
                    let size = edge * (i == 0 ? 0.44 : 0.32)
                    Circle().fill(.white.opacity(i == 0 ? 1 : 0.67))
                        .overlay {
                            Image(systemName: "person.fill").resizable().scaledToFit()
                                .foregroundStyle(Color.indigo.opacity(i == 0 ? 0.87 : 0.46))
                                .frame(width: size * 0.84).offset(y: size * 0.12)
                        }
                        .clipShape(Circle()).frame(width: size, height: size)
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
                        .offset(x: CGFloat(i) * edge * 0.235, y: edge * (i == 0 ? 0.06 : -0.07))
                }
            }
        }
    }
}

struct RecommendationPage: View {
    @Environment(Player.self) private var player
    let kind: RecommendationKind
    // Freeze the basis of each list while the user plays songs from it.
    @State private var seed: Song?
    @State private var songs: [Song]
    @State private var lineup: Lineup?
    @State private var retry = 0
    @State private var loading = true
    @State private var login = false
    @State private var error: String?

    init(kind: RecommendationKind, seed: Song?, initialDaily: [Song]) {
        self.kind = kind
        _seed = State(initialValue: seed)
        _songs = State(initialValue: kind == .daily ? initialDaily : [])
    }

    var body: some View {
        Group {
            if let error {
                RetryPanel(message: error) { retry += 1 }
            } else if loading && songs.isEmpty && lineup == nil {
                ProgressView()
            } else if let lineup, !lineup.artists.isEmpty {
                artistList(lineup)
            } else if !songs.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    if kind == .songs, let seed {
                        basis(seed, message: "根据《\(seed.name)》推荐")
                    }
                    TrackList(songs: songs)
                }
            } else {
                ContentUnavailableView {
                    Label(kind == .daily ? "今日暂无推荐" : "暂无相似推荐", systemImage: "music.note.list")
                } description: {
                    Text(kind == .daily ? "稍后再试，或登录网易云获取个人推荐。" : "可以播放另一首歌曲，再回来查看。")
                } actions: {
                    if player.account.profile == nil { Button("登录网易云音乐") { login = true } }
                    Button("重试") { retry += 1 }
                }
            }
        }
        .navigationTitle(kind.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $login) { ScanLogin() }
        .task(id: "\(player.sourceKey)|\(retry)") { await fetch() }
    }

    private func basis(_ song: Song, message: String) -> some View {
        HStack(spacing: 12) {
            Artwork(url: song.art).frame(width: 48, height: 48)
            Text(message).font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer()
        }.padding(.horizontal, 20).padding(.vertical, 10)
    }

    private func artistList(_ result: Lineup) -> some View {
        ScrollView {
            if let seed {
                basis(seed, message: result.fromSimilarTracks ? "来自《\(seed.name)》的相似歌曲" : "与 \(seed.artist) 风格相似的歌手")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130, maximum: 190), spacing: 20)], spacing: 22) {
                ForEach(result.artists) { person in
                    NavigationLink { PerformerSongs(artist: person) } label: {
                        VStack(spacing: 10) {
                            Artwork(url: person.image, radius: 0, pixels: 400)
                                .aspectRatio(1, contentMode: .fit).clipShape(Circle())
                            Text(person.name).font(.headline).lineLimit(1)
                        }
                    }.buttonStyle(.plain)
                }
            }.padding(20)
        }
    }

    private func fetch() async {
        error = nil
        loading = true
        defer { if !Task.isCancelled { loading = false } }
        do {
            let catalog = player.catalog
            if kind == .daily {
                if songs.isEmpty || retry > 0 { songs = try await catalog.daily() }
                return
            }
            if seed == nil {
                seed = player.current ?? player.history.first ?? player.account.frequent.first
                if seed == nil { seed = try? await catalog.daily().first }
                if seed == nil { seed = try await catalog.tracks(3778678).first }
            }
            guard let seed else { return }
            if kind == .songs { songs = try await catalog.similar(to: seed) }
            else { lineup = try await catalog.lineup(for: seed) }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

private struct PerformerSongs: View {
    @Environment(Player.self) private var player
    let artist: Performer
    @State private var songs: [Song]?
    @State private var retry = 0
    @State private var failure: String?

    var body: some View {
        Group {
            if let failure { RetryPanel(message: failure) { retry += 1 } }
            else if let songs { TrackList(songs: songs) }
            else { ProgressView() }
        }
        .navigationTitle(artist.name)
        .task(id: "\(player.sourceKey)|\(retry)") {
            failure = nil
            do { songs = try await player.catalog.popularSongs(by: artist.id) }
            catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}
