import SwiftUI

struct MiniPlayer: View {
    // The same source survives track changes and both accessory placements.
    static let artworkID = "playingArtwork"
    @Environment(Player.self) private var player
    let song: Song
    let playback: Namespace.ID
    let expand: () -> Void
    let search: () -> Void
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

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
            }.contentShape(Rectangle())
            .onTapGesture(perform: expand)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { expand() }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
            transport
        }
        .buttonStyle(.plain)
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .contentShape(Rectangle())
    }

    // The accessory owns the glass and the minimization animation. Keep both
    // controls in one fixed-width row, including during interactive reversal.
    private var transport: some View {
        let compact = placement == .inline
        return HStack(spacing: 8) {
            Button { player.toggle() } label: {
                Group {
                    if player.loading { ProgressView().controlSize(.small) }
                    else { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                }.frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(player.playing || player.loading ? "暂停" : "播放")
            .accessibilityIdentifier("mini.playPause")

            // Switch the symbol on the existing button. Inserting a glass
            // view here gives it a separate transition across the play icon.
            Button {
                if compact { search() } else { player.step(1) }
            } label: {
                Image(systemName: compact ? "magnifyingglass" : "forward.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .contentTransition(.identity)
                    .frame(width: 48, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(compact ? "搜索" : "下一首")
            .accessibilityIdentifier(compact ? "mini.search" : "mini.next")
        }
        .fixedSize()
        .layoutPriority(1)
    }
}

struct MiniAccessory: View {
    @Environment(Player.self) private var player
    let song: Song
    let playback: Namespace.ID
    let expand: () -> Void
    let search: () -> Void

    var body: some View {
        MiniPlayer(song: song, playback: playback, expand: expand, search: search)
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
