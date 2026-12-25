import Foundation

@main
struct CoreTests {
    static func main() throws {
        let old = try Catalog.decode(Data(#"{"code":200,"result":{"songs":[{"id":1,"name":"A","artists":[{"name":"B"}],"album":{"name":"C","picUrl":"http://example.org/a"},"duration":20000}]}}"#.utf8))
        let modern = try Catalog.decode(Data(#"{"code":200,"playlist":{"tracks":[{"id":2,"name":"X","ar":[{"name":"Y"},{"name":"Z"}],"al":{"name":"D"},"dt":12345}]}}"#.utf8))
        let first = old.result!.songs![0].song
        let next = modern.playlist!.tracks![0].song
        precondition(first.seconds == 20 && first.album == "C" && first.artist == "B")
        precondition(first.art?.scheme == "https" && next.artist == "Y / Z" && next.seconds == 12.345)
        let catalog = Catalog(gateway: "")
        let request = try catalog.request("search/get", ["s": "A+B & 星"])
        precondition(request.url?.host == "music.163.com")
        precondition(request.url!.absoluteString.contains("A%2BB%20%26%20"))
        let service = Catalog(gateway: "https://example.org/v1")
        let route = try service.request("cloudsearch", [:])
        precondition(route.url?.path == "/v1/cloudsearch")
        for invalid in ["https://", "https://user:pass@example.org", "file:///foo", "http://example.org", "https://example.org?token=a"] {
            precondition(!Catalog.validGateway(invalid))
        }
        let ok = try Catalog.decode(Data(#"{"code":200,"data":[{"id":1,"code":200,"url":"https://example.org/a","freeTrialInfo":null}]}"#.utf8))
        let stream = try ok.playableURL(for: 1)
        precondition(stream.host == "example.org")
        precondition((try? ok.playableURL(for: 2)) == nil)
        for item in [#"{"id":1,"code":200,"url":null}"#, #"{"id":1,"code":200,"url":"https://example.org/a","freeTrialInfo":{"start":0}}"#, #"{"id":1,"code":403,"url":"https://example.org/a"}"#] {
            let denied = try Catalog.decode(Data("{\"code\":200,\"data\":[\(item)]}".utf8))
            precondition((try? denied.playableURL(for: 1)) == nil)
        }
        let lines = Verse.parse("[offset:100]\n[00:04.10][00:05.100]second\r\n[00:02.1]first\n[ar:name]\n[03:00.00]")
        precondition(lines.map(\.text) == ["first", "second", "second"])
        precondition(zip(lines.map(\.time), [2.0, 4.0, 5.0]).allSatisfy { abs($0 - $1) < 0.001 })
        var queue = PlayQueue()
        precondition(!queue.advance(1, automatic: true))
        queue.load([first, first, next], startingAt: first)
        precondition(queue.songs.count == 2)
        precondition(queue.advance(1, automatic: true) && queue.current == next)
        precondition(!queue.advance(1, automatic: true))
        queue.mode = .repeatAll
        precondition(queue.advance(1, automatic: true) && queue.current == first)
        queue.mode = .repeatOne
        precondition(queue.advance(1, automatic: true) && queue.current == first)
        precondition(queue.advance(-1, automatic: false) && queue.current == next)
        let ordered = queue.songs
        queue.shuffle()
        precondition(queue.shuffled && queue.current == next && Set(queue.songs) == Set(ordered))
        queue.select(first)
        queue.shuffle()
        precondition(!queue.shuffled && queue.songs == ordered && queue.current == first)
        let checkpoint = PlaybackSnapshot(queue: queue, gateway: "", position: 4)
        let saved = try JSONEncoder().encode(checkpoint)
        let restored = try JSONDecoder().decode(PlaybackSnapshot.self, from: saved)
        precondition(restored.queue.current == first && restored.resumeTime == 4)
        precondition(PlaybackSnapshot(queue: queue, gateway: "", position: first.seconds).resumeTime == 0)
        precondition(AudioQuality.allCases.map(\.rawValue) == [128000,192000,320000,999000])
        let item = try JSONDecoder().decode(Playlist.self, from: Data(#"{"id":1,"name":"Liked","specialType":5,"userId":42}"#.utf8))
        precondition(item.userId == 42 && item.specialType == 5)
        let hot = try Catalog.hotTerms(from: Data(#"{"code":200,"result":{"hots":[{"first":" A "},{"first":"B"},{"first":"A"},{"first":""}]}}"#.utf8))
        precondition(hot == ["A", "B"])
        let related = try Catalog.decode(Data(#"{"code":200,"songs":[{"id":3,"name":"Demo","ar":[{"id":8,"name":"B"},{"id":9,"name":"C"}]},{"id":4,"name":"Demo 2","artists":[{"id":9,"name":"C"}]}]}"#.utf8))
        let people = Catalog.performers(in: related.songs!, excluding: first)
        precondition(people.map(\.id) == [9] && related.songs?.first?.song.artistID == 8)
        let legacy = try JSONDecoder().decode(Song.self, from: Data(#"{"id":124,"name":"Title","artist":"Artist","album":"Album","seconds":200}"#.utf8))
        precondition(legacy.artistID == nil)
        print("PASS: trending, related artist deduplication and legacy songs")
        print("PASS: metadata, URL handling, access restrictions, timed lyrics and queue")
        if CommandLine.arguments.count > 2 {
            func fixture(_ name: String) throws -> Data {
                try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(name + ".json"))
            }
            for name in ["hot", "chart"] {
                let items = try Catalog.hotTerms(from: fixture(name))
                precondition(!items.isEmpty)
                print("PASS: \(items.count) search terms from \(name)")
            }
            let neighbors = try Catalog.decode(fixture("song")).songs!
            let artists = Catalog.performers(in: neighbors, excluding: first)
            let tracks = try Catalog.decode(fixture("top")).hotSongs!.map(\.song)
            precondition(!neighbors.isEmpty && !artists.isEmpty && !tracks.isEmpty)
            print("PASS: \(neighbors.count) similar tracks, \(artists.count) artists, \(tracks.count) popular songs")
        }
        if CommandLine.arguments.count > 1 {
            for file in ["lists", "chart", "search", "details"] {
                let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(file + ".json")
                let response = try Catalog.decode(Data(contentsOf: url))
                let count = response.playlists?.count ?? response.playlist?.tracks?.count ?? response.result?.songs?.count ?? response.songs?.count ?? 0
                precondition(count > 0)
                print("PASS: \(file), \(count) records")
            }
        }
    }
}
