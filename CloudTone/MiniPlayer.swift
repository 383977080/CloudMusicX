import SwiftUI

struct MiniPlayer: View {
    // The same source survives track changes and both accessory placements.
    static let artworkID = "playingArtwork"
    @Environment(Player.self) private var player
    let song: Song
    let playback: Namespace.ID
    let expand: () -> Void
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var compact: Bool { placement == .inline }

    var body: some View {
        HStack(spacing: 4) {
            // An ordinary button can activate when a horizontal drag ends
            // over the accessory. Require a stationary tap on the title.
            HStack(spacing: compact ? 8 : 10) {
                Artwork(url: song.art, radius: 6)
                    .frame(width: compact ? 30 : 36, height: compact ? 30 : 36)
                    .matchedTransitionSource(id: Self.artworkID, in: playback)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.name).font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    Text(song.artist).font(compact ? .caption2 : .caption)
                        .foregroundStyle(compact ? Color.primary : Color.secondary)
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
        .padding(.leading, compact ? 16 : 10)
        .padding(.trailing, compact ? 8 : 4)
        .contentShape(Rectangle())
    }

    // TabView owns both outer buttons. Adapt only the accessory contents.
    private var transport: some View {
        HStack(spacing: 8) {
            Button { player.toggle() } label: {
                Group {
                    if player.loading { ProgressView().controlSize(.small) }
                    else { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                }.frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(player.playing || player.loading ? "暂停" : "播放")
            .accessibilityIdentifier("mini.playPause")

            if !compact {
                Button { player.step(1) } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 48, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("下一首")
                .accessibilityIdentifier("mini.next")
            }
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

    var body: some View {
        MiniPlayer(song: song, playback: playback, expand: expand)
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
