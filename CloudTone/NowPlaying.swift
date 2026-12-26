import SwiftUI

struct NowPlaying: View {
    private enum Page: String { case cover, lyrics, queue }
    @Environment(Player.self) private var player
    let miniFrame: CGRect
    let didClose: () -> Void
    @State private var opened = false
    @State private var closing = false
    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var page = Page(rawValue: UserDefaults.standard.string(forKey: "player.page") ?? "") ?? .cover
    private enum Destination: Identifiable {
        case artist(Song), album(Song), search(String)
        var id: String {
            switch self {
            case .artist(let song): return "artist-\(song.id)"
            case .album(let song): return "album-\(song.id)"
            case .search(let name): return "search-\(name)"
            }
        }
    }
    @State private var destination: Destination?
    @State private var controlsHidden = false
    @State private var activity = 0
    @State private var choosingRoute = false
    @GestureState private var dragging = false

    private var immersive: Bool { page == .lyrics && controlsHidden && !voiceOver }
    private var idleKey: Int? {
        guard page == .lyrics, !immersive, !voiceOver, !dragging,
              scrub == nil, !choosingRoute, destination == nil else { return nil }
        return activity
    }

    private func reveal() {
        guard page == .lyrics else { return }
        activity &+= 1
        if controlsHidden {
            withAnimation(reduced ? nil : .spring(duration: 0.35, bounce: 0.04)) { controlsHidden = false }
        }
    }

    @State private var scrub: Double?
    var body: some View {
        if let song = player.current {
            GeometryReader { geo in
                surface(song, geo: geo)
                    .simultaneousGesture(pullGesture(top: geo.safeAreaInsets.top))
            }
            .onAppear {
                withAnimation(reduced ? nil : .timingCurve(0.18, 0.80, 0.23, 1, duration: 0.46)) {
                    opened = true
                }
            }
            .onChange(of: page) { UserDefaults.standard.set(page.rawValue, forKey: "player.page") }
            .sheet(item: $destination) { target in
                NavigationStack {
                    Group {
                        switch target {
                        case .artist(let track): PlayerArtist(song: track)
                        case .album(let track): AlbumPage(source: track)
                        case .search(let name): Search(input: name)
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭", systemImage: "xmark") { destination = nil }
                        }
                    }
                }.tint(.pink)
            }
            .onChange(of: dragging) {
                if !dragging && !closing && pull > 0 { rebound() }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded { reveal() })
            .simultaneousGesture(DragGesture(minimumDistance: 3).updating($dragging) { _, value, _ in
                value = true
            })
            .task(id: idleKey) {
                guard let token = idleKey else { return }
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                guard !Task.isCancelled, token == idleKey else { return }
                withAnimation(reduced ? nil : .easeInOut(duration: 0.4)) { controlsHidden = true }
            }
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { dismiss() }
            .tint(.white)
            .onChange(of: song.id) { scrub = nil; activity &+= 1 }
        }
    }

    private func surface(_ song: Song, geo: GeometryProxy) -> some View {
        let safe = geo.safeAreaInsets
        let screen = CGRect(x: -safe.leading, y: -safe.top,
                            width: geo.size.width + safe.leading + safe.trailing,
                            height: geo.size.height + safe.top + safe.bottom)
        let origin = geo.frame(in: .global).origin
        let source = miniFrame.offsetBy(dx: -origin.x, dy: -origin.y)
        let target = source.width > 0 && source.height > 0 && screen.contains(source) ? source :
            CGRect(x: 20, y: geo.size.height - 104, width: max(1, geo.size.width - 40), height: 50)
        return playerContent(song, size: geo.size)
            .frame(width: geo.size.width, height: geo.size.height)
            .padding(safe)
            .environment(\.colorScheme, .dark)
            .modifier(PlayerZoom(song: song, screen: screen, mini: target,
                                 expansion: opened || reduced ? 1 : 0, pull: reduced ? 0 : pull))
    }

    private func pullGesture(top: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .onChanged { value in
                guard !closing, page == .cover || value.startLocation.y <= top + 92 else { return }
                let delta = value.translation
                if pull > 0 || delta.height > abs(delta.width) * 1.45 { pull = max(0, delta.height) }
            }
            .onEnded { value in
                guard pull > 0, !closing else { return }
                if pull > 140 || (pull > 35 && value.predictedEndTranslation.height > 185) {
                    dismiss()
                } else { rebound() }
            }
    }

    private func rebound() {
        withAnimation(reduced ? nil : .spring(duration: 0.34, bounce: 0.04)) { pull = 0 }
    }

    private func dismiss() {
        guard !closing else { return }
        closing = true
        withAnimation(reduced ? nil : .timingCurve(0.28, 0.57, 0.22, 1, duration: 0.39), completionCriteria: .removed) {
            opened = false
        } completion: {
            didClose()
        }
    }

    private func playerContent(_ song: Song, size: CGSize) -> some View {
        let wide = size.width > size.height
        let inset = min(42, max(24, size.width * 0.082))
        let coverSize = max(100, min(size.width - 2 * inset, size.height - 383, 510))
        let gap = min(72, max(20, (size.height - coverSize - 360) * 0.70))
        let layout = wide ? AnyLayout(HStackLayout(spacing: 36)) : AnyLayout(VStackLayout(spacing: page == .cover ? gap : 8))
        let readingHeight = max(120, size.height - 377)
        return ScrollView {
            VStack(spacing: 0) {
                Button { dismiss() } label: {
                    Capsule().fill(.white.opacity(0.49)).frame(width: 38, height: 5)
                        .frame(maxWidth: .infinity).frame(height: wide ? 22 : 32).contentShape(Rectangle())
                }.accessibilityLabel("收起播放器")
                Spacer(minLength: 0)
                layout {
                    let columnWidth = wide ? (size.width - 84) / 2 : size.width - 2 * inset
                    let fullSize = wide ? min(columnWidth, max(180, size.height - 52)) : coverSize
                    let viewport = wide ? max(180, size.height - 116) : readingHeight
                    ZStack(alignment: .topLeading) {
                        if page != .cover {
                            VStack(spacing: 12) {
                                header(song, compact: true)
                                if page == .lyrics {
                                    // Keep a fixed viewport even when the transport hides.
                                    Color.clear.frame(height: viewport)
                                        .overlay(alignment: .top) {
                                            LyricsView(song: song, preview: scrub, immersive: immersive,
                                                       readingHeight: viewport, opening: !switchedPage)
                                                .id(song.id)
                                                .frame(height: wide ? viewport : viewport + 280)
                                        }
                                } else {
                                    queue(song).frame(height: viewport)
                                }
                            }
                            .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: page == .cover ? fullSize : viewport + 60, alignment: .top)
                    .overlay(alignment: .topLeading) {
                        movingCover(song, side: fullSize, width: columnWidth)
                    }
                    transport(song, wide: wide)
                }
                Color.clear.frame(height: wide ? 6 : 12).accessibilityHidden(true)
            }
            .padding(.horizontal, wide ? 24 : inset)
            .frame(minHeight: size.height)
        }.scrollBounceBehavior(.basedOnSize)
    }

    private func transport(_ song: Song, wide: Bool) -> some View {
        controls(song)
            .frame(maxWidth: 540)
            .opacity(immersive ? 0 : 1)
            .offset(x: immersive && wide && !reduced ? 50 : 0,
                    y: immersive && !wide && !reduced ? 50 : 0)
            .allowsHitTesting(!immersive)
            .accessibilityHidden(immersive)
    }

    @State private var switchedPage = false

    private func change(_ target: Page) {
        switchedPage = true
        withAnimation(reduced ? nil : .spring(duration: 0.46, bounce: 0.08)) {
            controlsHidden = false
            activity &+= 1
            page = target == page ? .cover : target
        }
    }

    // Keep the same decoded image, gesture and transport throughout both
    // directions. Only transform its layer, never resize the image per frame.
    private func movingCover(_ song: Song, side: CGFloat, width: CGFloat) -> some View {
        let compact = page != .cover
        let scale: CGFloat = compact ? 48 / side : (player.playing || reduced ? 1 : 0.80)
        let x = compact ? 0 : (width - side * scale) / 2
        let y = compact ? 0 : side * (1 - scale) / 2
        return Artwork(url: song.art, radius: compact ? side * 0.145 : 12, pixels: 1000)
            .frame(width: side, height: side)
            .id(song.id).transition(.opacity)
            .animation(reduced ? nil : .easeInOut(duration: 0.24), value: song.id)
            .shadow(color: .black.opacity(compact ? 0 : (player.playing ? 0.34 : 0.14)),
                    radius: player.playing ? 19 : 8, y: player.playing ? 14 : 5)
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: x, y: y)
            .animation(reduced ? nil : .spring(response: 0.48, dampingFraction: 0.82), value: player.playing)
            .gesture(DragGesture(minimumDistance: 28).onEnded { drag in
                let x = drag.translation.width, y = drag.translation.height
                if abs(x) > abs(y), abs(x) > 70 { player.step(x < 0 ? 1 : -1) }
            })
            .allowsHitTesting(!compact)
            .accessibilityHidden(true)
    }

    private func queue(_ song: Song) -> some View {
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

    private func header(_ song: Song, compact: Bool) -> some View {
        HStack(spacing: compact ? 10 : 2) {
            if compact {
                Button { change(.cover) } label: {
                    Color.clear.frame(width: 48, height: 48).contentShape(Rectangle())
                }.accessibilityLabel("返回封面")
            }
            Menu {
                Button("前往艺人", systemImage: "music.mic") { destination = .artist(song) }
                Button("前往专辑", systemImage: "square.stack") { destination = .album(song) }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.name).font(compact ? .headline : .system(size: 22, weight: .bold))
                    Text(song.artist).font(compact ? .subheadline : .system(size: 20)).foregroundStyle(.white.opacity(0.68))
                }
                .lineLimit(1).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(song.name)，\(song.artist)")
            .accessibilityHint("前往艺人或专辑")
            Button { player.like(song) } label: {
                Image(systemName: player.liked(song) ? "star.fill" : "star")
                    .symbolEffect(.bounce, value: player.liked(song))
                    .font(.system(size: 17, weight: .semibold)).frame(width: 34, height: 34).background(.white.opacity(0.16), in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(player.liked(song) ? "取消喜欢" : "喜欢")
            Menu {
                Button(player.liked(song) ? "取消喜欢" : "喜欢", systemImage: "star") { player.like(song) }
                Button(player.queue.shuffled ? "关闭随机播放" : "随机播放", systemImage:"shuffle") { player.toggleShuffle() }
                Button(player.queue.mode.label, systemImage: "repeat") { player.cycleMode() }
                Button("搜索歌手", systemImage: "magnifyingglass") { destination = .search(song.artist) }
                ShareLink(item: URL(string:"https://music.163.com/song?id=\(song.id)")!) { Label("分享歌曲", systemImage:"square.and.arrow.up") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).frame(width: 34,height: 34)
                    .background(.white.opacity(0.16), in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("更多")
        }
    }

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
            VolumeRow()
            HStack(alignment: .center, spacing: 0) {
                pageButton(.lyrics, "quote.bubble", "歌词").frame(maxWidth: .infinity)
                OutputButton(presenting: $choosingRoute).frame(maxWidth: .infinity)
                pageButton(.queue, "list.bullet", "播放队列").frame(maxWidth: .infinity)
            }
            .font(.system(size: 21, weight: .medium))
            .padding(.bottom, 8)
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

private struct PlayerArtist: View {
    let song: Song
    @Environment(Player.self) private var player
    @State private var resolved: Performer?
    @State private var unavailable = false

    var body: some View {
        Group {
            if let resolved { PerformerSongs(artist: resolved) }
            else if unavailable { Search(input: song.artist) }
            else { ProgressView("正在加载艺人") }
        }
        .task(id: song.id) {
            let person = await player.catalog.primaryArtist(for: song)
            guard !Task.isCancelled else { return }
            resolved = person
            unavailable = person == nil
        }
    }
}

// Top, bottom and sides follow independent paths. During the drag the
// player travels as a sheet. The lower edge folds in only near the dock.
private struct PlayerZoom: AnimatableModifier {
    let song: Song
    let screen: CGRect
    let mini: CGRect
    var expansion: CGFloat
    var pull: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(expansion, pull) }
        set { expansion = newValue.first; pull = newValue.second }
    }

    private func smooth(_ value: CGFloat) -> CGFloat {
        let u = min(1, max(0, value))
        return u * u * (3 - 2 * u)
    }

    func body(content: Content) -> some View {
        let t = min(1, max(0, expansion))
        let drag = min(max(0, pull * 0.94), screen.height * 0.68, max(0, mini.minY - screen.minY))
        let corner = min(54, screen.width * 0.13)
        let top = mini.minY + (screen.minY + drag - mini.minY) * t
        let bottom = mini.maxY + (screen.maxY - mini.maxY) * smooth(t / 0.35) + drag * t
        let height = max(mini.height, bottom - top)
        let spread = 1 - pow(1 - t, 4)
        let width = mini.width + (screen.width - mini.width) * spread
        let x = mini.midX + (screen.midX - mini.midX) * spread
        let radius = min(height / 2, corner * max(smooth(drag / 96), smooth((1 - t) / 0.17)))
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let full = smooth((t - 0.39) / 0.36)
        let artwork = smooth((t - 0.08) / 0.62)
        return content
            .opacity(full)
            .frame(width: width, height: height, alignment: .top)
            .background {
                ZStack {
                    Rectangle().fill(.regularMaterial)
                    PlayerBackground(song: song)
                        .frame(width: screen.width, height: screen.height)
                        .opacity(artwork)
                }
            }
            .overlay(alignment: .top) {
                // Keep this thumbnail decoded while the sheet is open. Inserting
                // a new AsyncImage mid-dismissal flashes its placeholder.
                MiniPlayer(song: song, compact: mini.width < 300) {}
                    .frame(width: width, height: mini.height)
                    .opacity(1 - full)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .clipShape(shape)
            .position(x: x, y: top + height / 2)
    }
}

private struct PlayerBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let song: Song

    var body: some View {
        ZStack {
            Color(white: 0.18)
            Artwork(url: song.art, radius: 0, pixels: 240)
                .scaleEffect(1.45).blur(radius: 65).id(song.id)
                .transition(.opacity)
            LinearGradient(colors: [.black.opacity(0.23), .black.opacity(0.59)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }.animation(reduced ? nil : .easeInOut(duration: 0.6), value: song.id)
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
