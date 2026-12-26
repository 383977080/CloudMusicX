import SwiftUI

struct LyricsView: View {
    @Environment(Player.self) private var player
    let song: Song
    let preview: Double?
    let immersive: Bool
    var readingHeight: CGFloat? = nil
    let opening: Bool
    @State private var verses: [Verse]?
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let failure { RetryPanel(message: failure) { retry += 1 } }
            else if let verses = verses ?? player.cachedLyrics(for: song.id) {
                if verses.isEmpty { Text("暂无同步歌词").foregroundStyle(.secondary) }
                else { SyncedLyrics(lines: verses, preview: preview, immersive: immersive, readingHeight: readingHeight, opening: opening) }
            } else { ProgressView() }
        }
        .task(id: retry) {
            failure = nil
            do {
                let lines = try await player.loadLyrics(for: song.id)
                try Task.checkCancellation()
                verses = lines
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}

private struct SyncedLyrics: View {
    @Environment(Player.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("lyricsSize") private var lyricsSize = 26.0
    let lines: [Verse]
    let preview: Double?
    let immersive: Bool
    var readingHeight: CGFloat? = nil
    let opening: Bool
    @State private var entrance: CGFloat = 0
    @State private var active: Int?
    @State private var browsing = false
    @State private var beat: CGFloat = 0
    private let lineSpacing: CGFloat = 23
    private var rowStride: CGFloat {
        UIFont.systemFont(ofSize: lyricsSize, weight: .bold).lineHeight + lineSpacing
    }
    private let maximumBlur: CGFloat = 3.8
    private var blurMargin: CGFloat { ceil(maximumBlur * 4) }

    private func anchor(in height: CGFloat, visible: CGFloat) -> UnitPoint {
        let line = UIFont.systemFont(ofSize: lyricsSize, weight: .bold).lineHeight
        // Keep the original reading position in points, independent of the
        // area uncovered when the transport fades. scrollTo aligns both frames.
        let available = max(1, visible - line)
        let top = max(available * 0.105, available * 0.27 - line - lineSpacing)
        return UnitPoint(x: 0.5, y: top / max(1, height - line))
    }

    private func updateLine() {
        let current = Verse.current(in: lines, at: preview ?? player.lyricTime)
        if active != current { active = current }
    }

    var body: some View {
        GeometryReader { area in
            let visible = min(readingHeight ?? area.size.height, area.size.height)
            let readingAnchor = anchor(in: area.size.height, visible: visible)
            let revealedHeight = immersive ? area.size.height : visible
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: lineSpacing) {
                        ForEach(lines.indices, id: \.self) { index in
                            row(index)
                                .modifier(LyricRise(beat: beat, entrance: reduceMotion || browsing || preview != nil ? 1 : entrance,
                                                   distance: index - (active ?? 0), stride: rowStride,
                                                   travel: visible * (opening ? 0.68 : 0.25)))
                                .id(index)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, blurMargin)
                    // Leave room to align even the first and last lines at the reading position.
                    .padding(.top, area.size.height * readingAnchor.y)
                    .padding(.bottom, area.size.height * (1 - readingAnchor.y))
                }
                .scrollIndicators(.hidden)
                .onScrollPhaseChange { _, phase in
                    browsing = phase == .tracking || phase == .interacting || phase == .decelerating
                }
                .mask(alignment: .top) {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .bottom)
                            .frame(height: visible * 0.09)
                        Color.white
                        LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: visible * 0.09)
                    }
                    .frame(height: revealedHeight)
                }
                .contentShape(Path(CGRect(x: 0, y: 0, width: area.size.width, height: revealedHeight)))
                .onAppear {
                    updateLine()
                    proxy.scrollTo(active ?? 0, anchor: readingAnchor)
                    withAnimation(reduceMotion ? nil : .linear(duration: opening ? 0.83 : 0.54)) {
                        entrance = 1
                    }
                }
                .onChange(of: active) { previous, next in
                    guard !browsing else { return }
                    if let previous, let next, next == previous + 1, !reduceMotion, preview == nil {
                        // Short lyric intervals must settle before the next cue.
                        let interval = next + 1 < lines.count ? lines[next + 1].time - lines[next].time : 1
                        let duration = min(0.61, max(0.12, interval * 0.80))
                        withAnimation(.linear(duration: duration)) {
                            beat += 1
                            proxy.scrollTo(next, anchor: readingAnchor)
                        }
                    } else if previous == nil {
                        proxy.scrollTo(next ?? 0, anchor: readingAnchor)
                    } else {
                        followLine(proxy, anchor: readingAnchor)
                    }
                }
                .onChange(of: readingAnchor) {
                    if !browsing { followLine(proxy, anchor: readingAnchor) }
                }
                .onChange(of: preview) { updateLine() }
                .onChange(of: player.position, initial: true) { updateLine() }
                .task(id: player.playing) {
                    updateLine()
                    guard player.playing else { return }
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .milliseconds(60)) } catch { return }
                        updateLine()
                    }
                }
            }
        }
        // Widen both the scroll clip and the fade mask. The matching inset
        // above preserves the text origin and wrapping while blur fades out.
        .padding(.horizontal, -blurMargin)
    }

    private func followLine(_ proxy: ScrollViewProxy, anchor: UnitPoint) {
        withAnimation(reduceMotion || preview != nil ? nil : .spring(duration: 0.43, bounce: 0)) {
            proxy.scrollTo(active ?? 0, anchor: anchor)
        }
    }

    private func row(_ index: Int) -> some View {
        let verse = lines[index]
        let current = index == active
        let distance = abs(index - (active ?? 0))
        let radius = current || reduceTransparency || browsing ? 0 : min(maximumBlur, 0.55 + CGFloat(distance) * 0.86)
        return Button {
            player.seek(verse.time)
            updateLine()
        } label: {
            Group {
                if current {
                    let end = index + 1 < lines.count ? lines[index+1].time : min(player.duration, verse.time + 6)
                    TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !player.playing || preview != nil)) { _ in
                        let time = preview ?? player.lyricTime
                        Text(verse.text)
                            .textRenderer(LyricFill(progress: verse.highlight(at: time, until: end),
                                                    lift: reduceMotion ? 0 : min(1.6, lyricsSize * 0.052)))
                    }
                } else {
                    Text(verse.text).opacity(browsing ? 0.68 : 0.46)
                }
            }
            .font(.system(size: lyricsSize, weight: .bold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .blur(radius: radius)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: current)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: browsing)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(verse.text)
        .accessibilityHint("跳转至这一行")
    }
}

// The scroll view handles wrapping and hit testing. Each visible row adds
// a delayed push with a small overshoot, then lands on the exact scroll anchor.
private struct LyricRise: AnimatableModifier {
    var beat: CGFloat
    var entrance: CGFloat
    let distance: Int
    let stride: CGFloat
    let travel: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(beat, entrance) }
        set { beat = newValue.first; entrance = newValue.second }
    }

    private func push(_ phase: CGFloat, delay: CGFloat, bounce: CGFloat) -> CGFloat {
        let u = min(1, max(0, (phase - delay) / (1 - delay)))
        let v = u * u * (2 - u) - 1
        return 1 + v * v * ((1 + bounce) * v + bounce)
    }

    func body(content: Content) -> some View {
        let t = beat - floor(beat)
        let delay = min(0.24, CGFloat(abs(distance)) * (distance < 0 ? 0.02 : 0.048))
        let rise = push(t, delay: delay, bounce: 1.12)
        let entry = push(entrance, delay: 0.14 + delay * 0.68, bounce: 0.65)
        return content.offset(y: (t - rise) * stride + (1 - entry) * travel)
            .opacity(Double(min(1, max(0, entry * 2.6))))
    }
}

// Move ink only, preserving baselines for line breaking and scroll targeting.
private struct LyricFill: TextRenderer {
    let progress: Double
    let lift: CGFloat

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let dim = 0.46
        var index = 0
        for line in layout {
            for run in line {
                for glyph in run {
                    let amount = progress - Double(index)
                    index += 1
                    let rect = glyph.typographicBounds.rect
                    var ink = context
                    if amount > 0, lift > 0 {
                        let u = CGFloat(min(1, amount))
                        ink.translateBy(x: 0, y: -lift * u * u * (3 - 2 * u))
                    }
                    if amount <= 0 {
                        ink.opacity = dim
                    } else if amount < 1 && rect.width > 0 {
                        let feather = rect.width * 0.44
                        let front = rect.minX - feather + CGFloat(amount) * (rect.width + 2 * feather)
                        ink.clipToLayer { mask in
                            mask.fill(Path(rect.insetBy(dx: -2, dy: -3)), with: .linearGradient(
                                Gradient(colors: [.white, .white.opacity(dim)]),
                                startPoint: CGPoint(x: front - feather, y: rect.midY),
                                endPoint: CGPoint(x: front + feather, y: rect.midY)))
                        }
                    }
                    ink.draw(glyph)
                }
            }
        }
    }
}
