import SwiftUI
import AVKit

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let song: Song
    let expand: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: expand) {
                HStack(spacing: 10) {
                    Artwork(url: song.art, radius: 6).frame(width: 34, height: 34)
                    Text(song.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }
            Button { player.toggle() } label: {
                Group {
                    if player.loading { ProgressView() }
                    else { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                }.frame(width: 40, height: 40)
            }.accessibilityLabel(player.playing || player.loading ? "暂停" : "播放")
            if placement != .inline {
                Button { player.step(1) } label: {
                    Image(systemName: "forward.fill").frame(width: 40, height: 40)
                }.accessibilityLabel("下一首")
            }
        }.buttonStyle(.plain).padding(.horizontal, 12)
    }
}

private struct AirPlay: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .white
        picker.activeTintColor = .systemPink
        return picker
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct NowPlaying: View {
    private enum Page { case cover, lyrics, queue }
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var page = Page.cover
    @State private var scrub: Double?

    var body: some View {
        if let song = player.current {
            GeometryReader { geo in
                let wide = geo.size.width > geo.size.height
                let size = max(100, min(geo.size.width - 64, geo.size.height - 355, 490))
                let layout = wide ? AnyLayout(HStackLayout(spacing: 32)) : AnyLayout(VStackLayout(spacing: 16))
                ScrollView {
                    VStack(spacing: 10) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.compact.down").font(.title.bold())
                                .foregroundStyle(.white.opacity(0.65)).frame(width: 64, height: 36)
                        }.accessibilityLabel("收起播放器")
                        layout {
                            stage(song)
                                .frame(maxWidth: .infinity)
                                .frame(height: wide ? max(210, geo.size.height - 75) : size)
                            controls(song).frame(maxWidth: 520)
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, wide ? 24 : 30)
                    .frame(minHeight: geo.size.height)
                }.scrollBounceBehavior(.basedOnSize)
            }
            .background {
                ZStack {
                    Color.indigo
                    Artwork(url: song.art, radius: 0, pixels: 200)
                        .scaleEffect(1.6).blur(radius: 70).id(song.id)
                        .animation(.easeInOut, value: song.id)
                    LinearGradient(colors: [.black.opacity(0.25), .black.opacity(0.72)],
                                   startPoint: .top, endPoint: .bottom)
                }.ignoresSafeArea()
            }
            .preferredColorScheme(.dark)
            .tint(.white)
            .onChange(of: song.id) { scrub = nil }
        }
    }

    @ViewBuilder private func stage(_ song: Song) -> some View {
        switch page {
        case .cover:
            Artwork(url: song.art, radius: 16, pixels: 1000)
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: .black.opacity(0.34), radius: 22, y: 14)
                .scaleEffect(player.playing ? 1 : 0.86)
                .animation(.spring(duration: 0.4), value: player.playing)
        case .lyrics: LyricsView(song: song).id(song.id)
        case .queue:
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading) {
                        Text("播放队列").font(.title.bold())
                        ForEach(player.queue.songs) { item in
                            SongRow(song: item, songs: player.queue.songs).id(item.id)
                        }
                    }
                }.onAppear { proxy.scrollTo(song.id, anchor: .center) }
            }
        }
    }

    private func controls(_ song: Song) -> some View {
        VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.name).font(.title2.bold())
                    Text(song.artist).font(.title3).foregroundStyle(.secondary)
                }.lineLimit(1)
                Spacer()
                Button { player.like(song) } label: {
                    Image(systemName: player.liked(song) ? "heart.fill" : "heart").font(.title3)
                        .frame(width: 44, height: 44).background(.white.opacity(0.16), in: Circle())
                }.accessibilityLabel(player.liked(song) ? "取消收藏" : "收藏")
            }
            timeline
            HStack {
                Spacer()
                Button { player.step(-1) } label: { Image(systemName: "backward.fill") }.accessibilityLabel("上一首")
                Spacer()
                Button { player.toggle() } label: {
                    Group {
                        if player.loading { ProgressView().controlSize(.large) }
                        else { Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 46)) }
                    }.frame(width: 64, height: 60)
                }.accessibilityLabel(player.playing || player.loading ? "暂停" : "播放")
                Spacer()
                Button { player.step(1) } label: { Image(systemName: "forward.fill") }.accessibilityLabel("下一首")
                Spacer()
            }.font(.title)
            HStack {
                pageButton(.lyrics, "quote.bubble", "歌词")
                Spacer()
                Button { player.cycleMode() } label: {
                    Image(systemName: player.queue.mode.icon).frame(width: 44, height: 44)
                        .background(player.queue.mode == .sequential ? .white.opacity(0) : .white.opacity(0.2), in: Circle())
                }.accessibilityLabel(player.queue.mode.label)
                Spacer()
                AirPlay().frame(width: 44, height: 44)
                Spacer()
                pageButton(.queue, "list.bullet", "播放队列")
            }.font(.title3)
        }
    }

    private func pageButton(_ target: Page, _ icon: String, _ label: String) -> some View {
        Button { withAnimation { page = page == target ? .cover : target } } label: {
            Image(systemName: icon).frame(width: 44, height: 44)
                .background(.white.opacity(page == target ? 0.2 : 0), in: Circle())
        }.accessibilityLabel(label)
    }

    private var timeline: some View {
        let total = max(1, player.duration)
        let value = min(scrub ?? player.position, total)
        return VStack(spacing: 0) {
            Slider(value: Binding(get: { value }, set: { scrub = $0 }), in: 0...total) { editing in
                if !editing, let time = scrub { player.seek(time); scrub = nil }
            }.disabled(player.loading || player.duration <= 0).accessibilityLabel("播放进度")
            HStack {
                Text(stamp(value))
                Spacer()
                Text("−" + stamp(player.duration - value))
            }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private func stamp(_ seconds: Double) -> String {
        let value = Int(max(0, seconds))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

private struct LyricsView: View {
    @Environment(Player.self) private var player
    let song: Song
    @State private var verses: [Verse]?
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let failure { RetryPanel(message: failure) { retry += 1 } }
            else if let verses {
                if verses.isEmpty { Text("暂无同步歌词").foregroundStyle(.secondary) }
                else {
                    let active = verses.lastIndex { $0.time <= player.position }
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 20) {
                                ForEach(verses.indices, id: \.self) { i in
                                    Button { player.seek(verses[i].time) } label: {
                                        Text(verses[i].text).font(.title2.bold()).multilineTextAlignment(.leading)
                                            .foregroundStyle(.white.opacity(i == active ? 1 : 0.46))
                                    }.id(i)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 48)
                        }.onChange(of: active, initial: true) {
                            if let active { withAnimation { proxy.scrollTo(active, anchor: .center) } }
                        }
                    }
                }
            } else { ProgressView() }
        }
        .task(id: retry) {
            failure = nil
            do { verses = try await player.catalog.lyrics(song.id) }
            catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}
