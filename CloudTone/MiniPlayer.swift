import SwiftUI

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    let song: Song
    let compact: Bool
    let expand: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            // An ordinary button can activate when a horizontal drag ends
            // over the accessory. Require a stationary tap on the title.
            HStack(spacing: 10) {
                Artwork(url: song.art, radius: 6).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.name).font(.subheadline.weight(.semibold))
                    Text(song.artist).font(.caption).foregroundStyle(.secondary)
                }.lineLimit(1)
                Spacer(minLength: 0)
            }.contentShape(Rectangle())
            .onTapGesture(perform: expand)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { expand() }
            Button { player.toggle() } label: {
                Group {
                    if player.loading { ProgressView().controlSize(.small) }
                    else { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                }.frame(width: 40, height: 44)
            }.accessibilityLabel(player.playing || player.loading ? "暂停" : "播放")
            if !compact {
                Button { player.step(1) } label: {
                    Image(systemName: "forward.fill").frame(width: 40, height: 44)
                }.accessibilityLabel("下一首")
            }
        }
        .buttonStyle(.plain).padding(.horizontal, 12)
        .contentShape(Rectangle())
    }
}

struct MiniAccessory: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let song: Song
    let expand: () -> Void
    let options: () -> Void

    var body: some View {
        MiniPlayer(song: song, compact: placement == .inline, expand: expand)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.42, maximumDistance: 12)
                .onEnded { _ in options() })
            .accessibilityAction(named: "播放选项", options)
    }
}

// While lifted, this capsule owns the glass and the song controls as a unit.
// The system accessory is removed for exactly the lifetime of this overlay.
struct MiniOptions: View {
    @Environment(Player.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduced
    let song: Song
    let source: CGRect
    let finish: (Bool) -> Void
    @State private var lifted = false
    @State private var returning = false

    var body: some View {
        GeometryReader { geo in
            let global = geo.frame(in: .global)
            let width = min(420, geo.size.width - 36)
            let height = min(332, max(150, geo.size.height - 108))
            let y = max(40, geo.size.height - height - 78)
            let origin = source.isEmpty ? CGPoint(x: geo.size.width / 2, y: geo.size.height - 80) :
                CGPoint(x: source.midX - global.minX, y: source.midY - global.minY)
            ZStack(alignment: .topLeading) {
                Color.black.opacity(lifted ? 0.23 : 0).ignoresSafeArea()
                    .contentShape(Rectangle()).onTapGesture { close() }
                let menuWidth = min(width, 288)
                ScrollView {
                    VStack(spacing: 0) {
                        action("正在播放", "arrow.up.left.and.arrow.down.right") { close(expand: true) }
                        Divider()
                        action(player.playing || player.loading ? "暂停" : "播放",
                               player.playing || player.loading ? "pause.fill" : "play.fill") {
                            player.toggle(); close()
                        }
                        action("上一首", "backward.fill") { player.step(-1); close() }
                        action("下一首", "forward.fill") { player.step(1); close() }
                        Divider()
                        action(player.queue.shuffled ? "关闭随机播放" : "随机播放", "shuffle") {
                            player.toggleShuffle(); close()
                        }
                        action(player.liked(song) ? "取消喜欢" : "喜欢", player.liked(song) ? "heart.slash" : "heart") {
                            player.like(song); close()
                        }
                        ShareLink(item: URL(string: "https://music.163.com/song?id=\(song.id)")!) {
                            row("分享歌曲", "square.and.arrow.up")
                        }
                    }.padding(.horizontal, 18).padding(.vertical, 10)
                }
                .scrollBounceBehavior(.basedOnSize)
                .buttonStyle(.plain)
                .frame(width: menuWidth, height: height)
                .glassEffect(.regular, in: .rect(cornerRadius: 28))
                .scaleEffect(lifted || reduced ? 1 : 0.45, anchor: .topTrailing)
                .opacity(lifted ? 1 : 0)
                .position(x: (geo.size.width + width - menuWidth) / 2, y: y + 42 + height / 2)
                MiniPlayer(song: song, compact: !lifted && source.width < 300) { close(expand: true) }
                    .frame(width: lifted || source.isEmpty ? width : source.width,
                           height: lifted || source.isEmpty ? 58 : source.height)
                    .glassEffect(.regular, in: .capsule)
                    .position(lifted || reduced ? CGPoint(x: geo.size.width / 2, y: y) : origin)
            }
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
        .onAppear {
            MenuFeedback.present()
            withAnimation(reduced ? nil : .spring(duration: 0.39, bounce: 0.06)) { lifted = true }
        }
    }

    private func row(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).frame(width: 22)
            Text(title)
            Spacer()
        }.frame(minHeight: 44).contentShape(Rectangle())
    }

    private func action(_ title: String, _ icon: String, run: @escaping () -> Void) -> some View {
        Button(action: run) { row(title, icon) }
    }

    private func close(expand: Bool = false) {
        guard !returning else { return }
        returning = true
        withAnimation(reduced ? nil : .spring(duration: 0.34, bounce: 0), completionCriteria: .removed) {
            lifted = false
        } completion: { finish(expand) }
    }
}
