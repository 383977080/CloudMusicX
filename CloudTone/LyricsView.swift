import SwiftUI

struct LyricsView: View {
    @Environment(Player.self) private var player
    let song: Song
    let preview: Double?
    let immersive: Bool
    var readingHeight: CGFloat? = nil
    let opening: Bool
    let presented: Bool
    @Binding var browsing: Bool
    @State private var verses: [Verse]?
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let failure { RetryPanel(message: failure) { retry += 1 } }
            else if let verses = verses ?? player.cachedLyrics(for: song.id) {
                if verses.isEmpty { Text("暂无同步歌词").foregroundStyle(.secondary) }
                else {
                    SyncedLyrics(lines: verses, preview: preview, immersive: immersive,
                                 readingHeight: readingHeight, opening: opening,
                                 presented: presented, browsing: $browsing)
                }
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
    let presented: Bool
    @Binding var browsing: Bool
    @State private var layoutReady = false
    @State private var entered = false
    @State private var active: Int?
    private let lineSpacing: CGFloat = 23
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
                // Animate the viewport once, not each lazy row. A late network
                // response and a cache hit both wait for the same two signals.
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.containerSize.height > 0 && geometry.contentSize.height > 0
                } action: { _, ready in
                    layoutReady = ready
                }
                .offset(y: entered || reduceMotion ? 0 : visible * (opening ? 0.60 : 0.25))
                .opacity(entered || reduceMotion ? 1 : 0)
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
                .onChange(of: presented && layoutReady, initial: true) {
                    guard presented, layoutReady, !entered else { return }
                    updateLine()
                    // Set the reading position before the entrance transaction.
                    // Releasing a cancelled dismissal must not replay the entrance.
                    withAnimation(nil) { proxy.scrollTo(active ?? 0, anchor: readingAnchor) }
                    let motion = Animation.spring(duration: opening ? 0.98 : 0.60, bounce: 0.14)
                    withAnimation(reduceMotion || browsing || preview != nil ? nil : motion) {
                        entered = true
                    }
                }
                .onChange(of: active) { previous, next in
                    guard entered, presented, !browsing else { return }
                    if let previous, let next, next == previous + 1, !reduceMotion, preview == nil {
                        // Short lyric intervals must settle before the next cue.
                        let interval = next + 1 < lines.count ? lines[next + 1].time - lines[next].time : 1
                        let duration = min(0.70, max(0.12, interval * 0.80))
                        withAnimation(.spring(duration: duration, bounce: 0.12)) {
                            proxy.scrollTo(next, anchor: readingAnchor)
                        }
                    } else if previous == nil {
                        proxy.scrollTo(next ?? 0, anchor: readingAnchor)
                    } else {
                        followLine(proxy, anchor: readingAnchor)
                    }
                }
                .onChange(of: readingAnchor) {
                    if entered && !browsing { followLine(proxy, anchor: readingAnchor) }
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
        withAnimation(reduceMotion || preview != nil ? nil : .smooth) {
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
                        let u = UnitCurve.easeInOut.value(at: min(1, amount))
                        ink.translateBy(x: 0, y: -lift * CGFloat(u))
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
