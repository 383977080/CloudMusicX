import SwiftUI
import AVKit
import MediaPlayer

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

private struct Volume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.showsRouteButton = false
        view.tintColor = .white
        return view
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

struct NowPlaying: View {
    private enum Page { case cover, lyrics, queue }
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var page = Page.cover
    @State private var scrub: Double?
    @Namespace private var artwork
    @GestureState private var slide: CGFloat = 0

    var body: some View {
        if let song = player.current {
            GeometryReader { geo in
                let wide = geo.size.width > geo.size.height
                let inset = min(42, max(24, geo.size.width * 0.082))
                let size = max(100, min(geo.size.width - 2 * inset, geo.size.height - 383, 510))
                let gap = min(46, max(18, (geo.size.height - size - 354) * 0.5))
                let layout = wide ? AnyLayout(HStackLayout(spacing: 36)) : AnyLayout(VStackLayout(spacing: page == .cover ? gap : 8))
                ScrollView {
                    VStack(spacing: 0) {
                        Button { dismiss() } label: {
                            Capsule().fill(.white.opacity(0.49)).frame(width: 38, height: 5)
                                .frame(maxWidth: .infinity).frame(height: wide ? 22 : 32).contentShape(Rectangle())
                        }.accessibilityLabel("收起播放器")
                        Spacer(minLength: 0)
                        layout {
                            VStack(spacing: 12) {
                                if page != .cover { header(song, compact: true) }
                                stage(song)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: wide ? max(180, geo.size.height - (page == .cover ? 52 : 116)) :
                                            (page == .cover ? size : max(120, geo.size.height - 417)))
                            }
                            controls(song).frame(maxWidth: 540)
                        }
                        Spacer(minLength: 6)
                    }.padding(.horizontal, wide ? 24 : inset)
                        .frame(minHeight: geo.size.height)
                }.scrollBounceBehavior(.basedOnSize)
            }
            .background {
                ZStack {
                    Color(white: 0.18)
                    Artwork(url: song.art, radius: 0, pixels: 240)
                        .scaleEffect(1.45).blur(radius: 65).id(song.id)
                        .transition(.opacity)
                    LinearGradient(colors: [.black.opacity(0.23), .black.opacity(0.59)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }.ignoresSafeArea().animation(reduced ? nil : .easeInOut(duration: 0.6), value: song.id)
            }
            .offset(y: reduced ? 0 : slide)
            .scaleEffect(reduced ? 1 : 1 - min(0.065,slide / 3500), anchor: .top)
            .simultaneousGesture(DragGesture(minimumDistance: 16)
                .updating($slide) { value, offset, _ in
                    guard page == .cover || value.startLocation.y < 50 else { return }
                    if value.translation.height > abs(value.translation.width) * 1.4 {
                        offset = value.translation.height * 0.75
                    }
                }.onEnded { value in
                    if (page == .cover || value.startLocation.y < 50),
                       value.translation.height > abs(value.translation.width) * 1.4,
                       value.predictedEndTranslation.height > 175 { dismiss() }
                })
            .animation(reduced ? nil : .spring(duration: 0.35), value: slide == 0)
            .preferredColorScheme(.dark)
            .tint(.white)
            .onChange(of: song.id) { scrub = nil }
        }
    }

    private func change(_ target: Page) {
        withAnimation(reduced ? nil : .spring(duration: 0.46, bounce: 0.08)) {
            page = target == page ? .cover : target
        }
    }

    @ViewBuilder private func stage(_ song: Song) -> some View {
        switch page {
        case .cover:
            Artwork(url: song.art, radius: 12, pixels: 1000)
                .aspectRatio(1, contentMode: .fit)
                .id(song.id).transition(.opacity)
                .animation(reduced ? nil : .easeInOut(duration: 0.24), value: song.id)
                .shadow(color: .black.opacity(player.playing ? 0.34 : 0.14), radius: player.playing ? 19 : 8, y: player.playing ? 14 : 5)
                .scaleEffect(player.playing || reduced ? 1 : 0.80)
                .animation(reduced ? nil : .spring(response: 0.48, dampingFraction: 0.82), value: player.playing)
                .matchedGeometryEffect(id: "art", in: artwork)
                .gesture(DragGesture(minimumDistance: 28).onEnded { drag in
                    let x = drag.translation.width, y = drag.translation.height
                    if abs(x) > abs(y), abs(x) > 70 { player.step(x < 0 ? 1 : -1) }

                })
        case .lyrics: LyricsView(song: song).id(song.id)
        case .queue:
            VStack {
                HStack {
                    Text("播放队列").font(.title2.bold())
                    Spacer()
                    Button { player.toggleShuffle() } label: {
                        Image(systemName: "shuffle").frame(width: 44, height: 40)
                            .background(.white.opacity(player.queue.shuffled ? 0.26 : 0.06), in: .rect(cornerRadius: 10))
                    }.accessibilityLabel(player.queue.shuffled ? "关闭随机播放" : "随机播放")
                    Button { player.cycleMode() } label: {
                        Image(systemName: player.queue.mode == .repeatOne ? "repeat.1" : "repeat")
                            .frame(width: 44, height: 40)
                            .background(.white.opacity(player.queue.mode == .sequential ? 0.06 : 0.26), in: .rect(cornerRadius: 10))
                    }.accessibilityLabel(player.queue.mode.label)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading) {
                            ForEach(player.queue.songs) { item in
                                SongRow(song: item, songs: player.queue.songs).id(item.id)
                            }
                        }
                    }.onChange(of: song.id, initial: true) { proxy.scrollTo(song.id, anchor: .center) }
                }
            }
        }
    }

    private func header(_ song: Song, compact: Bool) -> some View {
        HStack(spacing: 2) {
            if compact {
                Button { change(.cover) } label: {
                    Artwork(url: song.art, radius: 7, pixels: 400)
                        .matchedGeometryEffect(id: "art", in: artwork).frame(width: 48, height: 48)
                }.accessibilityLabel("返回封面")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.name).font(compact ? .headline : .system(size: 22, weight: .bold))
                Text(song.artist).font(compact ? .subheadline : .system(size: 20)).foregroundStyle(.white.opacity(0.68))
            }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Button { player.like(song) } label: {
                Image(systemName: player.liked(song) ? "star.fill" : "star")
                    .symbolEffect(.bounce, value: player.liked(song))
                    .font(.system(size: 17, weight: .semibold)).frame(width: 34, height: 34).background(.white.opacity(0.16), in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(player.liked(song) ? "取消喜欢" : "喜欢")
            Menu {
                Button(player.liked(song) ? "取消喜欢" : "喜欢", systemImage: "star") { player.like(song) }
                Button(player.queue.shuffled ? "关闭随机播放" : "随机播放", systemImage:"shuffle") { player.toggleShuffle() }
                Button(player.queue.mode.label, systemImage: "repeat") { player.cycleMode() }
                Button("搜索歌手", systemImage: "magnifyingglass") { artist = song.artist }
                ShareLink(item: URL(string:"https://music.163.com/song?id=\(song.id)")!) { Label("分享歌曲", systemImage:"square.and.arrow.up") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).frame(width: 34,height: 34)
                    .background(.white.opacity(0.16), in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("更多")
        }
        .sheet(isPresented: Binding(get: { artist != nil }, set: { if !$0 { artist = nil } })) {
            NavigationStack { Search(input: artist ?? "") }
        }
    }
    @State private var artist: String?

    private func controls(_ song: Song) -> some View {
        VStack(spacing: 13) {
            if page == .cover { header(song, compact: false) }
            timeline
            HStack {
                Button { player.step(-1) } label: { Image(systemName:"backward.fill").frame(maxWidth: .infinity, minHeight: 64) }
                    .accessibilityLabel("上一首")
                Button { player.toggle() } label: {
                    Group {
                        if player.loading { ProgressView().controlSize(.large) }
                        else { Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 49, weight: .medium))
                                .contentTransition(.symbolEffect(.replace)) }
                    }.frame(maxWidth: .infinity, minHeight: 64)
                }.accessibilityLabel(player.playing || player.loading ? "暂停" : "播放")
                Button { player.step(1) } label: { Image(systemName:"forward.fill").frame(maxWidth: .infinity, minHeight: 64) }
                    .accessibilityLabel("下一首")
            }.font(.system(size: 32, weight: .medium)).buttonStyle(TransportPress()).padding(.vertical, 5)
            HStack(spacing: 12) {
                Image(systemName:"speaker.fill")
                Volume().frame(height: 32)
                Image(systemName:"speaker.wave.3.fill")
            }.font(.footnote).foregroundStyle(.white.opacity(0.72))
            HStack {
                Spacer()
                pageButton(.lyrics, "quote.bubble", "歌词")
                Spacer()
                AirPlay().frame(width: 44, height: 44)
                Spacer()
                pageButton(.queue, "list.bullet", "播放队列")
                Spacer()
            }.font(.system(size: 21, weight: .medium))
        }
    }

    private func pageButton(_ target: Page, _ icon: String, _ title: String) -> some View {
        Button { change(target) } label: {
            Image(systemName: icon).frame(width: 44, height: 44)
                .background(.white.opacity(page == target ? 0.22 : 0), in: .rect(cornerRadius: 12))
        }.accessibilityLabel(title)
    }

    private var timeline: some View {
        let total = max(1, player.duration)
        let value = min(scrub ?? player.position, total)
        return VStack(spacing: 0) {
            GeometryReader { bar in
                let width = max(1, bar.size.width)
                Capsule().fill(.white.opacity(0.24))
                    .overlay(alignment: .leading) {
                        Capsule().fill(.white.opacity(scrub == nil ? 0.72 : 1)).frame(width: width * value / total)
                    }.frame(height: scrub == nil ? 6 : 12)
                    .animation(.snappy(duration: 0.2), value: scrub == nil)
                    .frame(height: 30).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                        scrub = min(1, max(0, drag.location.x / width)) * total
                    }.onEnded { _ in if let scrub { player.seek(scrub) }; scrub = nil })
            }.frame(height: 30)
                .accessibilityElement().accessibilityLabel("播放进度").accessibilityValue(stamp(value))
                .accessibilityAdjustableAction { player.seek(value + ($0 == .increment ? 10 : -10)) }
                .disabled(player.loading || player.duration <= 0)
            HStack {
                Text(stamp(value))
                Spacer()
                Text("−" + stamp(player.duration - value))
            }.font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.68))
        }
    }

    private func stamp(_ seconds: Double) -> String {
        let value = Int(max(0, seconds))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

private struct TransportPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .background { Circle().fill(.white.opacity(configuration.isPressed ? 0.15 : 0)) }
            .scaleEffect(configuration.isPressed && !reduced ? 0.84 : 1)
            .animation(reduced ? nil : .spring(duration: 0.26, bounce: 0.12), value: configuration.isPressed)
    }
}

private struct LyricsView: View {
    @AppStorage("lyricsSize") private var lyricsSize = 26.0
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
                                        Text(verses[i].text).font(.system(size: lyricsSize, weight: .bold)).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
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
