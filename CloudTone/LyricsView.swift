import SwiftUI

struct LyricsView: View {
    @Environment(Player.self) private var player
    let song: Song
    let preview: Double?
    let immersive: Bool
    @State private var verses: [Verse]?
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let failure { RetryPanel(message: failure) { retry += 1 } }
            else if let verses {
                if verses.isEmpty { Text("暂无同步歌词").foregroundStyle(.secondary) }
                else { SyncedLyrics(lines: verses, preview: preview, immersive: immersive) }
            } else { ProgressView() }
        }
        .task(id: retry) {
            failure = nil
            do {
                let lines = try await player.catalog.lyrics(song.id)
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
    @State private var active: Int?
    @State private var browsing = false
    private let readingAnchor = UnitPoint(x: 0.5, y: 0.27)

    private func updateLine() {
        let current = Verse.current(in: lines, at: preview ?? player.lyricTime)
        if active != current { active = current }
    }

    var body: some View {
        GeometryReader { area in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 23) {
                        ForEach(lines.indices, id: \.self) { index in
                            row(index).id(index)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Leave room to align even the first and last lines at the reading position.
                    .padding(.top, area.size.height * readingAnchor.y)
                    .padding(.bottom, area.size.height * (1 - readingAnchor.y))
                }
                .scrollIndicators(.hidden)
                .onScrollPhaseChange { _, phase in
                    browsing = phase == .tracking || phase == .interacting || phase == .decelerating
                }
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0), .init(color: .white, location: 0.09),
                        .init(color: .white, location: 0.91), .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .onChange(of: active, initial: true) {
                    if !browsing { followLine(proxy) }
                }
                .onChange(of: immersive) { followLine(proxy) }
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
    }

    private func followLine(_ proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.42)) {
            proxy.scrollTo(active ?? 0, anchor: readingAnchor)
        }
    }

    private func row(_ index: Int) -> some View {
        let verse = lines[index]
        let current = index == active
        let distance = abs(index - (active ?? 0))
        let radius = current || reduceTransparency || browsing ? 0 : min(3.8, 0.55 + Double(distance) * 0.86)
        return Button {
            player.seek(verse.time)
            updateLine()
        } label: {
            Group {
                if current {
                    let end = index + 1 < lines.count ? lines[index+1].time : min(player.duration, verse.time + 6)
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !player.playing || preview != nil)) { _ in
                        let time = preview ?? player.lyricTime
                        Text(verse.text)
                            .textRenderer(LyricFill(progress: verse.highlight(at: time, until: end)))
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

// Draw in layout order so the leading edge follows wrapped lines and glyph widths.
private struct LyricFill: TextRenderer {
    let progress: Double

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var index = 0
        for line in layout {
            for run in line {
                for glyph in run {
                    let amount = min(1, max(0, progress - Double(index)))
                    index += 1
                    if amount < 1 {
                        var dim = context
                        dim.opacity = 0.52
                        dim.draw(glyph)
                    }
                    if amount >= 1 {
                        context.draw(glyph)
                    } else if amount > 0 {
                        var lit = context
                        var rect = glyph.typographicBounds.rect
                        rect.size.width *= amount
                        lit.clip(to: Path(rect))
                        lit.draw(glyph)
                    }
                }
            }
        }
    }
}
