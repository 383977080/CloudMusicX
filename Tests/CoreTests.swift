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
        let yrc = Verse.parseYRC("""
        {"type":"metadata"}
        [6100,500](6100,500,0)终
        [1000,4000](1000,500,0)甲(2000,1000,0)乙丙(3500,500,0)🧑🏽‍🚀
        [xxx,invalid]
        [7000,500](0,500,0)invalid
        """)
        precondition(yrc.count == 2 && yrc[0].text == "甲乙丙🧑🏽‍🚀" && yrc[0].cues.count == 4)
        precondition(Verse.current(in: yrc, at: 0.99) == nil)
        precondition(Verse.current(in: yrc, at: 1) == 0 && Verse.current(in: yrc, at: 6.1) == 1)
        for (t, value) in [(0.5,0.0), (1.25,0.5), (1.8,1), (2.75,2.5), (3.4,3), (3.75,3.5), (4.5,4), (1.0,0)] {
            precondition(abs(yrc[0].highlight(at: t, until: 6.1) - value) < 0.0001)
        }
        let basic = Verse(time: 1, text: "测试进度")
        precondition(basic.highlight(at: 2, until: 3) == 2)
        precondition(basic.highlight(at: 6, until: 0) == 4)
        precondition(Verse.parseYRC("invalid").isEmpty && Verse.current(in: [], at: 3) == nil)
        print("PASS: YRC onsets, gaps, Unicode, word subdivision, seek, malformed rows and LRC timing")
        let timing = Verse.parseYRC("\u{feff}" + #"""
        {"t":0,"c":[{"tx":"测试"},{"tx":"说明"}]}
        [2000,2000](2000,800,0)ab (2500,500,0)甲(注)(3400,0,0)乙
        [5000,1000](5000,600,0)好(4900,20,0)错
        """#)
        precondition(timing.count == 2 && timing[0].text == "测试说明")
        precondition(timing[1].text == "ab 甲(注)乙")
        precondition(timing[1].cues[1].end == 2.5 && timing[1].cues[2].start == 2.5)
        precondition(timing[1].highlight(at: 3.2, until: 4) == 7)
        precondition(timing[1].highlight(at: 3.4, until: 4) == 8)
        precondition(Verse.parseYRC(#"{"t":0,"c":[{"tx":"metadata"}]}"#).isEmpty)
        print("PASS: YRC credits, BOM, overlap, whitespace, gaps and zero-length cues")
        let pickup = Verse.parseYRC("[3200,500](3000,400,0)甲(3400,600,0)乙")
        precondition(pickup.count == 1 && pickup[0].time == 3)
        precondition(abs(pickup[0].highlight(at: 3.7, until: 5) - 1.5) < 0.00001)
        let delayed = Verse.parse("\u{feff}[Offset:-225]\n[00:04.10]测试")
        precondition(delayed.count == 1 && abs(delayed[0].time - 4.325) < 0.00001)
        let series = (0..<3600).map { Verse(time: Double($0), text: "测试") }
        func cursor(_ time: Double, _ revision: Int = 0, preview: Double? = nil) -> Verse.Cursor {
            Verse.Cursor(lines: series, time: time, preview: preview, revision: revision)
        }
        precondition(cursor(1).follows(cursor(0.999)))
        precondition(!cursor(1, 1).follows(cursor(0.999)))
        precondition(!cursor(0, preview: 1.2).follows(cursor(0.999)))
        precondition(!cursor(1).follows(cursor(0.1, preview: 0.8)))
        precondition(!cursor(55).follows(cursor(14)) && !cursor(11).follows(cursor(12)))
        // Uneven delivery, repeated samples during stalls and backwards seeks.
        for second in stride(from: 3599, through: 0, by: -7) {
            for fraction in [0.0, 0.013, 0.22, 0.22, 0.787, 0.999] {
                let t = Double(second) + fraction
                precondition(cursor(t).index == second)
                precondition(abs(series[second].highlight(at: t, until: Double(second + 1)) - fraction * 2) < 1e-9)
            }
        }
        print("PASS: late YRC headers, signed LRC offsets, hour-long media clock, stalls, scrubbing and precise seeks")
        let mailbox = try JSONDecoder().decode(MailPage<Conversation>.self, from: Data(#"""
        {"code":200,"msgs":[{"fromUser":{"userId":1},"toUser":{"userId":2,"nickname":"演示"},"lastMsg":"{\"msg\":\"测试\"}","newMsgCount":1}]}
        """#.utf8))
        let conversations = try mailbox.entries()
        precondition(conversations[0].peer(owner: 1)?.name == "演示")
        precondition(conversations[0].peer(owner: 2)?.id == 1 && conversations[0].lastMsg?.text == "测试")
        let messages = try JSONDecoder().decode(MailPage<MailItem>.self, from: Data(#"""
        {"code":200,"msgs":[{"id":27,"time":999,"msg":{"song":{"name":"示例"}}},{"id":28,"time":1000,"msg":"普通文字"}]}
        """#.utf8))
        let entries = try messages.entries()
        precondition(entries[0].msg.text == "♫ 示例" && entries[1].msg.text == "普通文字")
        let expired = try JSONDecoder().decode(MailPage<Conversation>.self, from: Data(#"{"code":301}"#.utf8))
        precondition((try? expired.entries()) == nil)
        print("PASS: private mail peers, nested messages, shared titles, plain text and expired login")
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
        var edited = queue
        edited.select(next)
        edited.playNext(first)
        precondition(edited.current == next && edited.songs == [next, first])
        edited.shuffle()
        let extra = Song(id: 3, name: "3", artist: "", album: "", art: nil, seconds: 60)
        edited.playNext(extra)
        edited.playNext(extra)
        precondition(edited.current == next && edited.songs == [next, extra, first])
        edited.shuffle()
        precondition(edited.songs == [next, extra, first] && edited.current == next)
        precondition(edited.advance(1, automatic: false) && edited.current == extra)
        print("PASS: Play Next in both queue orders")
        precondition(PlaybackSnapshot(queue: queue, gateway: "", position: first.seconds).resumeTime == 0)
        precondition(AudioQuality.allCases.map(\.rawValue) == [128000,192000,320000,999000])
        let item = try JSONDecoder().decode(Playlist.self, from: Data(#"{"id":1,"name":"Liked","specialType":5,"userId":42}"#.utf8))
        precondition(item.userId == 42 && item.specialType == 5)
        let payload = try Catalog.decode(Data(#"""
        {"code":200,"playlist":{
          "trackIds":[{"id":1,"at":1734567890123},{"id":2,"at":1734567890456},{"id":3,"at":1734567890456},{"id":4,"at":0},{"id":5}],
          "tracks":[
            {"id":2,"name":"A 10","dt":4000,"ar":[{"name":"Beta"}],"al":{"name":"D"}},
            {"id":1,"name":"A 2","dt":7000,"ar":[{"name":"Café"}],"al":{"name":"A"}},
            {"id":4,"name":"D","dt":8000,"ar":[{"name":"D"}],"al":{"name":"E"}},
            {"id":3,"name":"A 10","dt":5000,"ar":[{"name":"Alpha"}],"al":{"name":"夜空"}}
          ]}}
        """#.utf8))
        var page = PlaylistTracks(payload.playlist!)
        var partial = PlaylistTracks(ids: [1, 2, 1])
        partial.includeMissing([2, 4, 3, 1, 3])
        precondition(partial.ids == [1, 2, 4, 3])
        precondition(page.songs.map(\.id) == [1,2,3,4])
        precondition(page.newestFirst.map(\.id) == [2,3,1,4])
        precondition(TrackOrder.oldest.apply(to: page.songs, added: page.added).map(\.id) == [1,2,3,4])
        precondition(TrackOrder.newest.apply(to: page.songs) == page.songs)
        precondition(TrackOrder.oldest.apply(to: page.songs) == Array(page.songs.reversed()))
        precondition(TrackOrder.title.apply(to: page.songs).map(\.id) == [1,2,3,4])
        precondition(TrackOrder.artist.apply(to: [page.songs[1], page.songs[2]]).map(\.id) == [3,2])
        precondition(TrackOrder.album.apply(to: Array(page.songs.prefix(2))).map(\.id) == [1,2])
        precondition(TrackOrder.original.apply(to: page.songs) == page.songs)
        let visible = TrackOrder.length.apply(to: page.songs)
        precondition(visible.map(\.id) == [2,3,1,4])
        var sortedQueue = PlayQueue()
        sortedQueue.load(visible, startingAt: visible[0])
        precondition(sortedQueue.songs == visible && sortedQueue.advance(1, automatic: true) && sortedQueue.current?.id == 3)
        page.songs.insert(Song(id: 5, name: "E", artist: "", album: "", art: nil, seconds: 0), at: 0)
        page.restoreOrder()
        precondition(page.newestFirst.map(\.id) == [2,3,1,4,5])
        print("PASS: playlist dates, stable ordering, missing dates and sorted queue")
        let hot = try Catalog.hotTerms(from: Data(#"{"code":200,"result":{"hots":[{"first":" A "},{"first":"B"},{"first":"A"},{"first":""}]}}"#.utf8))
        precondition(hot == ["A", "B"])
        let related = try Catalog.decode(Data(#"{"code":200,"songs":[{"id":3,"name":"Demo","ar":[{"id":8,"name":"B"},{"id":9,"name":"C"}]},{"id":4,"name":"Demo 2","artists":[{"id":9,"name":"C"}]}]}"#.utf8))
        let people = Catalog.performers(in: related.songs!, excluding: first)
        precondition(people.map(\.id) == [9] && related.songs?.first?.song.artistID == 8)
        let legacy = try JSONDecoder().decode(Song.self, from: Data(#"{"id":124,"name":"Title","artist":"Artist","album":"Album","seconds":200}"#.utf8))
        precondition(legacy.artistID == nil && legacy.albumID == nil)
        let albumMetadata = try Catalog.decode(Data(#"""
        {"code":200, "album":{"id":31,"name":"合集","artist":{"name":"Various"},"picUrl":"http://example.org/art"},
         "songs":[{"id":91,"name":"One","al":{"id":31,"name":"合集"}},
                  {"id":89,"name":"Two","album":{"id":31,"name":"合集"}}]}
        """#.utf8))
        let album = try MusicAlbum(response: albumMetadata, id: 31, source: first)
        precondition(album.title == "合集" && album.artist == "Various" && album.art?.scheme == "https")
        precondition(album.songs.map(\.id) == [91,89] && album.songs.allSatisfy { $0.albumID == 31 })
        let another = Song(id: 93, name: "Other", artist: "Various", album: "合集", art: nil, seconds: 30, albumID: 32)
        let recent = AlbumPreview.recent(from: [album.songs[1], another, album.songs[0], legacy, legacy])
        precondition(recent.map(\.song.id) == [89,93,124] && recent.first?.title == "合集")
        precondition((try? MusicAlbum(response: albumMetadata, id: 32, source: first)) == nil)
        let nested = try Catalog.decode(Data(#"{"code":200,"album":{"id":31,"songs":[{"id":89,"name":"Two"}]}}"#.utf8))
        let gatewayAlbum = try MusicAlbum(response: nested, id: 31, source: first)
        precondition(gatewayAlbum.songs.map(\.id) == [89])
        print("PASS: album IDs, recent albums, duplicate and same-title albums, album track order")
        if CommandLine.arguments.count > 3 {
            let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]))
            let live = try MusicAlbum(response: Catalog.decode(data), id: 28539, source: first)
            precondition(live.songs.count == 11 && live.artist == "孙燕姿" && live.title == "未完成")
            precondition(AlbumPreview.recent(from: live.songs).count == 1)
            print("PASS: 11 tracks from the public album metadata resolve to one album")
        }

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
