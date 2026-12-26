import SwiftUI

struct MiniPlayer: View {
    // The same source survives track changes and both accessory placements.
    static let artworkID = "playingArtwork"
    @Environment(Player.self) private var player
    let song: Song
    let playback: Namespace.ID
    let compact: Bool
    let expand: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            // An ordinary button can activate when a horizontal drag ends
            // over the accessory. Require a stationary tap on the title.
            HStack(spacing: 10) {
                Artwork(url: song.art, radius: 6).frame(width: 36, height: 36)
                    .matchedTransitionSource(id: Self.artworkID, in: playback)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.name).font(.subheadline.weight(.semibold))
                    Text(song.artist).font(.caption).foregroundStyle(.secondary)
                }.lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .clipped()
            }.contentShape(Rectangle())
            .onTapGesture(perform: expand)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { expand() }
            Button { player.toggle() } label: {
                Group {
                    if player.loading { ProgressView().controlSize(.small) }
                    else { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                }.frame(width: 44, height: 44)
            }.accessibilityLabel(player.playing || player.loading ? "暂停" : "播放")
                .accessibilityIdentifier("mini.playPause")
            if !compact {
                Button { player.step(1) } label: {
                    Image(systemName: "forward.fill").frame(width: 44, height: 44)
                }.accessibilityLabel("下一首")
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, compact ? 9 : 12)
        .padding(.trailing, compact ? 0 : 12)
        .contentShape(Rectangle())
    }
}

struct MiniAccessory: View {
    @Environment(Player.self) private var player
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let song: Song
    let playback: Namespace.ID
    let expand: () -> Void
    let search: () -> Void

    var body: some View {
        // Keep tab roles stable throughout the system's minimization. Reserve
        // the trailing hit target in the same layout pass as the compact player.
        HStack(spacing: 8) {
            controls
                .frame(minWidth: 0, maxWidth: .infinity)
            if placement == .inline {
                Button(action: search) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(.trailing, 4)
                .fixedSize()
                .layoutPriority(1)
                .accessibilityLabel("搜索")
                .accessibilityIdentifier("mini.search")
            }
        }
    }

    private var controls: some View {
        MiniPlayer(song: song, playback: playback, compact: placement == .inline, expand: expand)
            .contentShape(.contextMenuPreview, Capsule())
            .contextMenu {
                Button("正在播放", systemImage: "arrow.up.left.and.arrow.down.right", action: expand)
                Button(player.playing || player.loading ? "暂停" : "播放",
                       systemImage: player.playing || player.loading ? "pause.fill" : "play.fill") {
                    player.toggle()
                }
                Button("上一首", systemImage: "backward.fill") { player.step(-1) }
                Button("下一首", systemImage: "forward.fill") { player.step(1) }
                Divider()
                Button(player.queue.shuffled ? "关闭随机播放" : "随机播放", systemImage: "shuffle") {
                    player.toggleShuffle()
                }
                SongActions(song: song)
            }
    }
}
