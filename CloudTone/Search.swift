import SwiftUI

private struct BrowseCategory: Identifiable {
    let name: String
    let color: Color
    let artwork: URL?
    var id: String { name }

    init(_ name: String, _ rgb: Int, _ cover: String) {
        self.name = name
        color = Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
        artwork = URL(string: cover)
    }

    // NetEase category artwork. Opening a category requests its live playlist ranking.
    static let all: [BrowseCategory] = [
        .init("华语", 0xDC3459, "https://p1.music.126.net/_dDTpo1EwAG7InFB4PKZ6g==/109951172438982260.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzc3NjUzMzAxMzQwLzE1YWIvMjAyNjA4MTIzMjE1L3g4OTkxNzY3ODQ2NzM1MzI4LnBuZw==&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("流行", 0x7156DA, "https://p1.music.126.net/B9IRR-E5WWcRfvV-FUdaGA==/109951173048321034.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzg1MDg2OTE3MDE2L2E4MjMvMjAyNjExMjIxMDE1MTYveDU5MTE3OTc5MDU3MTY2NTQucG5n&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("摇滚", 0xC05329, "https://p1.music.126.net/K5S6RYIWQ2M-6GJF6N4TRw==/109951170220394654.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzU2ODgzNDA3NTAyLzJjNDkvMjAyNDExNDE2MTIxMy94MTU4MTczMzI5OTkzMzY4Ny5wbmc=&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("电子", 0x315BD6, "https://p1.music.126.net/G5ID_aehYPv0FTjmqPUxxw==/109951170653828240.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzU4OTkwNjY5NTE5L2I0MzQvMjAyNTIyNzE2NTEyL3g0NTgxNzQzMDYyNzEyMDc3LnBuZw==&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("说唱", 0x752699, "https://p1.music.126.net/rvRgNKtgKzVNsmfpAbsV_g==/109951169501612839.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzYxNzU4MjI2Mjc5Lzk5YTQvMjAyNTc4MTMxMjI4L3g0MjUxNzU0NjI5OTQ4MzMyLnBuZw==&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("民谣", 0x1C846B, "https://p1.music.126.net/QlfKnf220AX0tF9V4W8Rug==/109951170674539360.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzYxNjgwNjg5NzUxL2FkMmMvMjAyNTc1MTAxMjIyL3g2NTgxNzU0MzU5OTQyNjQ3LnBuZw==&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("欧美", 0x256291, "https://p1.music.126.net/Q83XMXSKhlGvhYPneOIgew==/109951172582006933.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("日语", 0xC64072, "https://p1.music.126.net/2tRXBL5EDWSiCizLQUGgWQ==/109951170566020188.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzU5Mjk0MjUzMzg0LzE2OGYvMjAyNTMxMTE0NDgzNC94OTYwMTc0NDM1NDExNDQ2NC5wbmc=&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("韩语", 0x6551BF, "https://p1.music.126.net/RDwURKf4MrmpQZy_5yN7kg==/109951173326704078.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("粤语", 0xAB393A, "https://p1.music.126.net/uKtKeYc3VQffuZjW8fQatQ==/109951172205458190.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("古典", 0x8A5630, "https://p1.music.126.net/dYd7EgMpwA_0w08rBnGyFQ==/109951168608913009.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzc4MDUzOTI3MTMwLzcwMDEvMjAyNjAyODExMzY0OC94NzcyMTc2OTU3MTQwODU0OC5wbmc=&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("爵士", 0x245898, "https://p1.music.126.net/zfbzviZzP8_WVOkkG557pA==/109951169263142886.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzMyODMyNTM3MzAyLzA5YWYvMjAyNDAxNjExMDM5L3g4NzUxNzA1Mzc0MDM5MTA0LnBuZw==&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("轻音乐", 0x19768C, "https://p1.music.126.net/zqG_SGgaSe3jL5fXnP09-A==/109951169369980358.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzU5Mjk5MDk4NjQ3LzYxNWYvMjAyNTMxMTE5NTk1NS94MjM0MTc0NDM3Mjc5NTAzMS5wbmc=&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("影视原声", 0x524599, "https://p1.music.126.net/i6RuMV73RPnlxu-2QSSNwQ==/109951173687443917.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzgxOTc1MDczNzM2Lzc3OTUvMjAyNjczMTQxODI4L3g2OTkxNzg1NzM3OTA4MDI1LnBuZw==&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("运动", 0xC84925, "https://p1.music.126.net/g7ovvorWShjCtn2QLauaCA==/109951169071652033.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzg0MjE5NDE5MzI5LzJkMjMvMjAyNjEwMTExNjQ3MS94NDYxMTc5NDM4NjgyMTMwMC5wbmc=&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
        .init("放松", 0x197862, "https://p1.music.126.net/ymfgwNZaIyMdp-XP9lw6mA==/109951171976565317.jpg?imageView=1&thumbnail=800y800&enlarge=1%7CimageView=1&watermark&type=1&image=b2JqL3c1bkRrTUtRd3JMRGpEekNtOE9tLzc3OTEyNDE2OTEwL2ZlNjAvMjAyNjAyMTExNTMxMC94Mjc1MTc2ODk2NzU5MDc4Ni5wbmc=&dx=0&dy=0%7Cwatermark&type=1&image=b2JqL3dvbkRsc0tVd3JMQ2xHakNtOEt4LzI3NjEwNDk3MDYyL2VlOTMvOTIxYS82NjE4LzdhMDc5ZDg0NTYyMDAwZmVkZWJmMjVjYjE4NjhkOWEzLnBuZw==&dx=0&dy=0%7CimageView=1&thumbnail=140y140&"),
    ]
}

struct Search: View {
    @Environment(Player.self) private var player
    @FocusState private var editing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var searchGlass
    @State private var input: String
    @State private var results: [Song]?
    @State private var failure: String?
    @State private var retry = 0
    @State private var trending: [String] = []
    @State private var trendError: String?
    @State private var showAll = false
    @State private var refreshID = 0
    private var term: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    init(input: String = "") { _input = State(initialValue: input) }

    var body: some View {
        VStack(spacing: 0) {
            searchBox
            Group {
                if term.isEmpty {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 22) {
                            suggestions
                            Divider()
                            VStack(alignment: .leading, spacing: 14) {
                                Text("浏览类别").font(.title2.bold())
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 138, maximum: 250), spacing: 12)], spacing: 12) {
                                    ForEach(BrowseCategory.all) { item in
                                        NavigationLink { CategoryPage(name: item.name) } label: {
                                            CategoryTile(item: item)
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }.padding(.horizontal, 20).padding(.vertical, 12)
                    }.refreshable { await loadPopular() }
                } else if let failure {
                    RetryPanel(message: failure) { retry += 1 }
                } else if let results {
                    if results.isEmpty { ContentUnavailableView.search(text: term) }
                    else { TrackList(songs: results, showsSort: false) }
                } else { ProgressView("正在搜索") }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollDismissesKeyboard(.immediately)
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(player.gateway)|\(refreshID)") { await loadPopular() }
        .task(id: "\(player.sourceKey)|\(term)|\(retry)") {
            results = nil
            failure = nil
            guard !term.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(300))
                let songs = try await player.catalog.search(term)
                try Task.checkCancellation()
                results = songs
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    private var searchBox: some View {
        let active = editing || !input.isEmpty
        return GlassEffectContainer(spacing: 16) {
            HStack(spacing: 10) {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(editing ? Color.pink : Color.secondary)
                        .accessibilityHidden(true)
                    TextField("歌曲、歌手或专辑", text: $input)
                        .focused($editing).submitLabel(.search).autocorrectionDisabled()
                        .onSubmit { editing = false }
                    if !input.isEmpty {
                        Button { input = ""; editing = true } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                .frame(width: 32, height: 44)
                        }.accessibilityLabel("清除搜索")
                    }
                }
                .padding(.leading, 16).padding(.trailing, input.isEmpty ? 16 : 8)
                .frame(minHeight: 48)
                .contentShape(Capsule())
                .onTapGesture { editing = true }
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("field", in: searchGlass)

                if active {
                    Button { editing = false; input = "" } label: {
                        Image(systemName: "xmark").font(.body.weight(.semibold))
                            .foregroundStyle(.primary).frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("取消搜索")
                    .glassEffect(.regular.interactive(), in: .circle)
                    .glassEffectID("cancel", in: searchGlass)
                    .glassEffectTransition(.matchedGeometry)
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.34), value: active)
        .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 10)
    }

    private func loadPopular() async {
        trendError = nil
        do {
            let values = try await player.catalog.popularSearches()
            try Task.checkCancellation()
            trending = values
        } catch { if !Task.isCancelled { trendError = "暂时无法获取热搜" } }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("热门推荐").font(.title2.bold())
                Spacer()
                if trending.count > 8 {
                    Button(showAll ? "收起" : "全部") { withAnimation(.snappy) { showAll.toggle() } }
                        .font(.subheadline.weight(.medium))
                }
            }
            if let trendError {
                HStack {
                    Text(trendError).foregroundStyle(.secondary)
                    Button("重试") { refreshID += 1 }
                }.font(.subheadline)
            } else if trending.isEmpty {
                ProgressView().frame(maxWidth: .infinity, minHeight: 56)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 0) {
                ForEach(Array(trending.prefix(showAll ? trending.count : 8).enumerated()), id: \.element) { index, name in
                    Button { editing = false; input = name } label: {
                        HStack(spacing: 9) {
                            Text("\(index + 1)").font(.subheadline.bold().monospacedDigit())
                                .foregroundStyle(index < 3 ? Color.pink : Color.secondary).frame(width: 21)
                            Text(name).font(.body).lineLimit(1)
                            Spacer(minLength: 0)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

private struct CategoryTile: View {
    let item: BrowseCategory

    var body: some View {
        item.color
            .aspectRatio(1.64, contentMode: .fit)
            .overlay {
                GeometryReader { box in
                    let side = box.size.height * 1.04
                    ZStack {
                        LinearGradient(colors: [.white.opacity(0.17), .clear, .black.opacity(0.12)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        Artwork(url: item.artwork, radius: 7, pixels: 320)
                            .frame(width: side, height: side)
                            .rotationEffect(.degrees(14)).shadow(color: .black.opacity(0.38), radius: 9, y: 4)
                            .position(x: box.size.width * 0.82, y: box.size.height * 0.55)
                        LinearGradient(colors: [item.color.opacity(0.98), item.color.opacity(0.78), .clear],
                                       startPoint: .bottomLeading, endPoint: UnitPoint(x: 0.82,y: 0.24))
                    }
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text(item.name).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.76)
                    .foregroundStyle(.white).shadow(color: .black.opacity(0.22), radius: 3, y: 1)
                    .padding(13)
            }
            .clipShape(.rect(cornerRadius: 14))
            .accessibilityElement(children: .ignore).accessibilityLabel(item.name)
    }
}

private struct CategoryPage: View {
    @Environment(Player.self) private var player
    let name: String
    @State private var lists: [Playlist]?
    @State private var error: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let error { RetryPanel(message: error) { retry += 1 } }
            else if let lists {
                if lists.isEmpty { ContentUnavailableView("暂无歌单", systemImage: "music.note.list") }
                else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 136, maximum: 228), spacing: 14)], spacing: 20) {
                            ForEach(lists) { list in
                                NavigationLink { PlaylistView(list: list) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Artwork(url: list.art, radius: 12, pixels: 500).aspectRatio(1, contentMode: .fit)
                                        Text(list.name).lineLimit(2, reservesSpace: true)
                                            .font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                                    }
                                }.buttonStyle(.plain)
                            }
                        }.padding(20)
                    }.refreshable { await load() }
                }
            } else { ProgressView() }
        }
        .navigationTitle(name)
        .task(id: "\(player.sourceKey)|\(retry)") { await load() }
    }

    private func load() async {
        error = nil
        do { lists = try await player.catalog.explore(category: name) }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
