import SwiftUI
import AudioToolbox

// The native context menu handles the lift, cancellation and selection.
@MainActor private enum MenuFeedback {
    static let tap: SystemSoundID? = {
        guard let url = Bundle.main.url(forResource: "MenuTap", withExtension: "wav") else { return nil }
        var id: SystemSoundID = 0
        return AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr ? id : nil
    }()
    static var last: Date = .distantPast
    static func present() {
        // A preview can be reattached when its artwork finishes loading.
        guard Date.now.timeIntervalSince(last) > 0.4 else { return }
        last = .now
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.45)
        if let tap { AudioServicesPlaySystemSound(tap) }
    }
}

extension View {
    func musicMenu<Actions: View, Preview: View>(
        @ViewBuilder actions: @escaping () -> Actions,
        @ViewBuilder preview: @escaping () -> Preview
    ) -> some View {
        contextMenu {
            actions()
        } preview: {
            preview().onAppear { MenuFeedback.present() }
        }
    }

    func playlistMenu(_ list: Playlist) -> some View {
        contentShape(.interaction, Rectangle())
            .musicMenu {
                PlayActions { catalog in
                    let page = try await catalog.playlist(list.id)
                    return try await catalog.completing(page).songs
                }
                ShareLink(item: URL(string: "https://music.163.com/playlist?id=\(list.id)")!) {
                    Label("分享歌单", systemImage: "square.and.arrow.up")
                }
            } preview: {
                MusicPreview(title: list.name, art: list.art)
            }
    }
}

struct MusicPreview: View {
    let title: String
    let art: URL?
    var detail: String? = nil
    var icon = "music.note.list"
    var color = Color.pink

    var body: some View {
        HStack(spacing: 13) {
            Group {
                if let art {
                    Artwork(url: art, radius: 11, pixels: 400)
                } else {
                    RoundedRectangle(cornerRadius: 11).fill(color.gradient)
                        .overlay { Image(systemName: icon).font(.title2).foregroundStyle(.white) }
                }
            }.frame(width: 66, height: 66)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).lineLimit(2)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(14).frame(width: 288)
    }
}

struct PlayActions: View {
    @Environment(Player.self) private var player
    let load: (Catalog) async throws -> [Song]

    var body: some View {
        Button("播放", systemImage: "play.fill") { player.playCollection(shuffled: false, load: load) }
        Button("随机播放", systemImage: "shuffle") { player.playCollection(shuffled: true, load: load) }
    }
}

struct SongActions: View {
    @Environment(Player.self) private var player
    let song: Song

    var body: some View {
        Button(player.liked(song) ? "取消喜欢" : "喜欢", systemImage: player.liked(song) ? "heart.slash" : "heart") {
            player.like(song)
        }
        ShareLink(item: URL(string: "https://music.163.com/song?id=\(song.id)")!) {
            Label("分享歌曲", systemImage: "square.and.arrow.up")
        }
    }
}
