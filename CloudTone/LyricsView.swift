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
                    let cursor = Verse.Cursor(lines: verses, time: player.displayTime,
                                              preview: preview, revision: player.seekRevision)
                    SyncedLyrics(lines: verses, cursor: cursor, preview: preview, immersive: immersive,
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
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("lyricsSize") private var lyricsSize = 26.0
    let lines: [Verse]
    let cursor: Verse.Cursor
    let preview: Double?
    let immersive: Bool
    var readingHeight: CGFloat? = nil
    let opening: Bool
    let presented: Bool
    @Binding var browsing: Bool
    @State private var layoutReady = false
    @State private var entered = false
    @State private var movement = LineMovement()
    @State private var sizes = RowSizes()
    private var active: Int? { cursor.index }
    private let lineSpacing: CGFloat = 25
    private let maximumBlur: CGFloat = 4
    private var blurMargin: CGFloat { ceil(maximumBlur * 4) }

    private func anchor(in height: CGFloat, visible: CGFloat) -> UnitPoint {
        let line = UIFont.systemFont(ofSize: lyricsSize, weight: .bold).lineHeight
        // Keep the original reading position in points, independent of the
        // area uncovered when the transport fades. scrollTo aligns both frames.
        let available = max(1, visible - line)
        let top = max(available * 0.105, available * 0.27 - line - lineSpacing)
        return UnitPoint(x: 0.5, y: top / max(1, height - line))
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
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                                    sizes.heights[index] = height
                                }
                                .modifier(FollowingLine(movement: movement, index: index,
                                                       enabled: !reduceMotion && !browsing && preview == nil))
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
                // A late network response and a cache hit both wait for the
                // presentation and the first valid layout before entering.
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
                    // Set the reading position before the entrance transaction.
                    // Releasing a cancelled dismissal must not replay the entrance.
                    withAnimation(nil) { proxy.scrollTo(active ?? 0, anchor: readingAnchor) }
                    let animate = !reduceMotion && !browsing && preview == nil
                    let start = LineMovement(focus: active ?? 0, distance: visible * (opening ? 0.60 : 0.25),
                                             available: opening ? 1.15 : 0.72)
                    withAnimation(animate ? start.spring : nil) {
                        movement = animate ? start : LineMovement()
                        entered = true
                    }
                }
                .onChange(of: cursor) { previous, current in
                    guard entered, presented, !browsing || current.revision != previous.revision else { return }
                    guard let previousIndex = previous.index, let next = current.index,
                          current.follows(previous), !reduceMotion, !browsing else {
                        withAnimation(nil) {
                            movement = LineMovement()
                            proxy.scrollTo(current.index ?? 0, anchor: readingAnchor)
                        }
                        return
                    }
                    let remaining = next + 1 < lines.count ? lines[next + 1].time - player.displayTime : 1
                    let natural = UIFont.systemFont(ofSize: lyricsSize, weight: .bold).lineHeight
                    let previousHeight = sizes.heights[previousIndex] ?? natural
                    let nextHeight = sizes.heights[next] ?? natural
                    let stride = previousHeight + lineSpacing + readingAnchor.y * (nextHeight - previousHeight)
                    let step = LineMovement(focus: next, distance: movement.distance + stride, available: remaining)
                    withAnimation(step.spring) {
                        movement = step
                        proxy.scrollTo(next, anchor: readingAnchor)
                    }
                }
                .onChange(of: presented) {
                    if presented && entered && !browsing {
                        withAnimation(nil) { proxy.scrollTo(active ?? 0, anchor: readingAnchor) }
                    }
                }
                .onChange(of: readingAnchor) {
                    if entered && !browsing { followLine(proxy, anchor: readingAnchor) }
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
        let reading = browsing || contrast == .increased || reduceTransparency
        let radius: CGFloat = current || reading ? 0 : (distance == 1 ? 3 : maximumBlur)
        let dim = reading ? 0.85 : 0.35
        let unfocused = browsing ? 0.72 : (reading ? 0.46 : 0.175)
        return Button {
            player.seek(verse.time)
        } label: {
            Group {
                if current {
                    let end = index + 1 < lines.count ? lines[index+1].time : min(player.duration, verse.time + 6)
                    HighlightedLine(verse: verse, end: end, preview: preview, dim: dim,
                                    lift: reduceMotion || browsing || preview != nil ? 0 : 2)
                } else {
                    Text(verse.text)
                }
            }
            .font(.system(size: lyricsSize, weight: .bold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            // Apply focus effects outside the time-driven glyph mask so
            // the change of focus cannot delay the incoming syllable.
            .animation(reduceMotion || preview != nil ? nil : .easeOut(duration: 0.12)) { line in
                line.blur(radius: radius)
                    .opacity(current ? 1 : unfocused)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(verse.text)
        .accessibilityHint("跳转至这一行")
    }
}

// Measurements affect only the next cue. Do not invalidate the scroll
// view as each lazy row reports its height.
private final class RowSizes {
    var heights: [Int: CGFloat] = [:]
}

private struct LineMovement {
    var focus = 0
    var distance: CGFloat = 0
    var available: TimeInterval = 1

    var spring: Animation {
        let pace = min(1.0, max(0.16, available * 0.8))
        return .interpolatingSpring(mass: 1, stiffness: 100, damping: 18)
            .speed(0.80 / pace)
    }

    func delay(for index: Int) -> TimeInterval {
        let order = min(5, max(0, index - focus))
        return Double(order) * min(0.05, max(0, available - 0.22) * 0.05)
    }
}

private struct FollowingLine: ViewModifier {
    let movement: LineMovement
    let index: Int
    let enabled: Bool

    func body(content: Content) -> some View {
        // The outer offset cancels the scroll during the follower's delay.
        // The inner one then tracks the same distance with a native spring.
        // They cancel exactly at rest, leaving layout and hit testing intact.
        let delay = movement.delay(for: index)
        let motion = enabled && movement.distance != 0 ? movement.spring.delay(delay) : nil
        content
            .animation(motion) { line in
                line.offset(y: -movement.distance)
            }
            .offset(y: movement.distance)
    }
}

private struct HighlightedLine: View {
    @Environment(Player.self) private var player
    let verse: Verse
    let end: Double
    let preview: Double?
    let dim: Double
    let lift: CGFloat

    var body: some View {
        let time = preview ?? player.displayTime
        let progress = verse.highlight(at: time, until: end)
        let index = Int(progress)
        let held = verse.cues.indices.contains(index) && verse.cues[index].end - verse.cues[index].start >= 0.45
        Text(verse.text).textRenderer(LyricFill(progress: progress, dim: dim, lift: lift, held: held))
    }
}

// Move ink only, preserving baselines for line breaking and scroll targeting.
private struct LyricFill: TextRenderer {
    let progress: Double
    let dim: Double
    let lift: CGFloat
    let held: Bool

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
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
                        if held && amount < 1 {
                            // Emphasize sustained syllables without moving the line.
                            let scale = 1 + CGFloat(1 - abs(2 * u - 1)) * 0.08
                            ink.translateBy(x: rect.midX, y: rect.midY)
                            ink.scaleBy(x: scale, y: scale)
                            ink.translateBy(x: -rect.midX, y: -rect.midY)
                        }
                    }
                    if amount <= 0 {
                        ink.opacity = dim
                    } else if amount < 1 && rect.width > 0 {
                        let feather = min(15, rect.width * 0.60)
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
