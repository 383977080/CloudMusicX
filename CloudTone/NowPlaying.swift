import SwiftUI

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(\.accessibilityReduceMotion) private var reduced
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.24))) private var translation: CGFloat = 0
    let song: Song
    let expand: () -> Void
    @State private var movingRight = false

    private var changeTransition: AnyTransition {
        if reduced { return .opacity }
        return .asymmetric(
            insertion: .move(edge: movingRight ? .leading : .trailing).combined(with: .opacity),
            removal: .move(edge: movingRight ? .trailing : .leading).combined(with: .opacity))
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: expand) {
                ZStack(alignment: .leading) {
                    HStack(spacing: 10) {
                        Artwork(url: song.art, radius: 6).frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(song.name).font(.subheadline.weight(.semibold))
                            Text(song.artist).font(.caption).foregroundStyle(.secondary)
                        }.lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .id(song.id)
                    .transition(changeTransition)
                    .offset(x: reduced ? 0 : translation)
                }
                .animation(reduced ? .linear(duration: 0.12) : .smooth(duration: 0.32), value: song.id)
                .clipped()
                .contentShape(Rectangle())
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
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 16)
                .updating($translation) { drag, value, _ in
                    let delta = drag.translation
                    if abs(delta.width) > abs(delta.height) * 1.5 {
                        value = max(-74, min(74, delta.width * 0.55))
                    }
                }
                .onChanged { drag in
                    if abs(drag.translation.width) > 12 { movingRight = drag.translation.width > 0 }
                }
                .onEnded { drag in
                    guard let step = MiniSwipe.step(x: drag.translation.width, y: drag.translation.height) else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    player.step(step)
                }
        )
        .musicMenu {
            Button("正在播放", systemImage: "arrow.up.left.and.arrow.down.right") { expand() }
            Button(player.playing || player.loading ? "暂停" : "播放",
                   systemImage: player.playing || player.loading ? "pause.fill" : "play.fill") { player.toggle() }
            Button("上一首", systemImage: "backward.fill") { player.step(-1) }
            Button("下一首", systemImage: "forward.fill") { player.step(1) }
            Divider()
            Button(player.queue.shuffled ? "关闭随机播放" : "随机播放", systemImage: "shuffle") { player.toggleShuffle() }
            SongActions(song: song)
        } preview: {
            MusicPreview(title: song.name, art: song.art, detail: song.artist, icon: "music.note")
        }
    }
}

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
    @AppStorage("player.page") private var page = Page.cover
    @State private var controlsHidden = false
    @State private var activity = 0
    @State private var choosingRoute = false
    @GestureState private var dragging = false

    private var immersive: Bool { page == .lyrics && controlsHidden && !voiceOver }
    private var idleKey: Int? {
        guard page == .lyrics, !immersive, !voiceOver, !dragging,
              scrub == nil, !choosingRoute, artist == nil else { return nil }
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
    @Namespace private var artwork
    var body: some View {
        if let song = player.current {
            GeometryReader { geo in
                surface(song, geo: geo)
                    .simultaneousGesture(pullGesture(top: geo.safeAreaInsets.top))
            }
            .onAppear {
                withAnimation(reduced ? .easeOut(duration: 0.16) : .spring(duration: 0.42, bounce: 0.04)) {
                    opened = true
                }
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
            .tint(.white)
            .onChange(of: song.id) { scrub = nil; activity &+= 1 }
        }
    }

    // Keep one full-size layout alive throughout the gesture. Only its mask,
    // scale and center interpolate, so releasing never resets the drag origin.
    private func surface(_ song: Song, geo: GeometryProxy) -> some View {
        let safe = geo.safeAreaInsets
        let width = geo.size.width + safe.leading + safe.trailing
        let height = geo.size.height + safe.top + safe.bottom
        let center = CGPoint(x: width / 2 - safe.leading, y: height / 2 - safe.top)
        let origin = geo.frame(in: .global).origin
        let valid = miniFrame.width > 0 && miniFrame.midY < height && miniFrame.midX < width
        let end = valid ? CGPoint(x: miniFrame.midX - origin.x, y: miniFrame.midY - origin.y)
                        : CGPoint(x: center.x, y: geo.size.height - 78)
        let full = opened || reduced
        let drag = reduced ? 0 : min(pull * 0.78, height * 0.62)
        let fraction = min(1, drag / 110)
        let radius = min(54, width * 0.13) * fraction * (2 - fraction)
        let scale = full ? 1 - min(0.11, drag / 2300) : 0.92
        // The blur extends outside the gradient. During a drag the entire
        // mask must shrink with the content. Only compensate the end target.
        let maskWidth = full ? width : (valid ? miniFrame.width : width - 40) / scale
        let maskHeight = full ? height : (valid ? miniFrame.height : 50) / scale
        return playerContent(song, size: geo.size)
            .frame(width: geo.size.width, height: geo.size.height)
            .padding(safe)
            .background { backdrop(song) }
            .mask {
                RoundedRectangle(cornerRadius: full ? radius : maskHeight / 2, style: .continuous)
                    .frame(width: maskWidth, height: maskHeight)
            }
            .scaleEffect(scale)
            .position(x: full ? center.x : end.x, y: full ? center.y + drag : end.y)
            .opacity(opened ? 1 : 0)
    }

    private func pullGesture(top: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .onChanged { value in
                guard !closing, page == .cover || value.startLocation.y <= top + 60 else { return }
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
        withAnimation(reduced ? .easeOut(duration: 0.16) : .smooth(duration: 0.36), completionCriteria: .removed) {
            opened = false
        } completion: {
            didClose()
        }
    }

    private func backdrop(_ song: Song) -> some View {
        ZStack {
            Color(white: 0.18)
            Artwork(url: song.art, radius: 0, pixels: 240)
                .scaleEffect(1.45).blur(radius: 65).id(song.id)
                .transition(.opacity)
            LinearGradient(colors: [.black.opacity(0.23), .black.opacity(0.59)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }.animation(reduced ? nil : .easeInOut(duration: 0.6), value: song.id)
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
                if page == .lyrics && !wide {
                    VStack(spacing: 12) {
                        header(song, compact: true)
                        // Reserve the same space in both states. Only change how
                        // much of the fixed lyric viewport is visible below.
                        VStack(spacing: 8) {
                            Color.clear.frame(height: readingHeight).allowsHitTesting(false)
                            transport(song, wide: false)
                        }
                        .background {
                            LyricsView(song: song, preview: scrub, immersive: immersive,
                                       readingHeight: readingHeight).id(song.id)
                        }
                    }
                } else {
                    layout {
                        VStack(spacing: 12) {
                            if page != .cover { header(song, compact: true) }
                            stage(song)
                                .frame(maxWidth: .infinity)
                                .frame(height: wide ? max(180, size.height - (page == .cover ? 52 : 116)) :
                                        (page == .cover ? coverSize : readingHeight))
                        }
                        transport(song, wide: wide)
                    }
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

    private func change(_ target: Page) {
        withAnimation(reduced ? nil : .spring(duration: 0.46, bounce: 0.08)) {
            controlsHidden = false
            activity &+= 1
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
        case .lyrics: LyricsView(song: song, preview: scrub, immersive: immersive).id(song.id)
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
        HStack(spacing: compact ? 10 : 2) {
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

private struct TransportPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .background { Circle().fill(.white.opacity(configuration.isPressed ? 0.15 : 0)) }
            .scaleEffect(configuration.isPressed && !reduced ? 0.84 : 1)
            .animation(reduced ? nil : .spring(duration: 0.26, bounce: 0.12), value: configuration.isPressed)
    }
}
