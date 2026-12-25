import SwiftUI

struct Library: View {
    @Environment(Player.self) private var player
    @State private var preferences = false
    var body: some View {
        List {
            NavigationLink {
                TrackList(songs: player.favorites).navigationTitle("我喜欢的音乐")
            } label: {
                Label("我喜欢的音乐", systemImage: "heart.fill")
                    .badge(player.favorites.count)
            }
            NavigationLink {
                TrackList(songs: player.history).navigationTitle("最近播放")
            } label: {
                Label("最近播放", systemImage: "clock.arrow.circlepath")
                    .badge(player.history.count)
            }
            if player.history.isEmpty {
                ContentUnavailableView("从一首歌开始", systemImage: "music.note",
                                       description: Text("播放过的歌曲会出现在这里。"))
                    .listRowSeparator(.hidden).padding(.top, 40)
            } else {
                Section {
                    ForEach(player.history) { song in SongRow(song: song, songs: player.history) }
                } header: { Text("最近播放").font(.title2.bold()).foregroundStyle(.primary) }
            }
        }
        .listStyle(.plain)
        .navigationTitle("资料库")
        .toolbar { Button("设置", systemImage: "gearshape") { preferences = true } }
        .sheet(isPresented: $preferences) { SettingsView() }
    }
}

struct Search: View {
    @Environment(Player.self) private var player
    @State private var input = ""
    @State private var results: [Song]?
    @State private var failure: String?
    @State private var retry = 0
    private var term: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            if term.isEmpty {
                List {
                    Section("按风格搜索") {
                        ForEach(["华语流行", "独立摇滚", "爵士", "迷幻电子", "钢琴", "说唱"], id: \.self) { style in
                            Button { input = style } label: { Label(style, systemImage: "magnifyingglass") }
                        }
                    }
                }.listStyle(.plain)
            } else if let failure {
                RetryPanel(message: failure) { retry += 1 }
            } else if let results {
                if results.isEmpty { ContentUnavailableView.search(text: term) }
                else { TrackList(songs: results) }
            } else { ProgressView("正在搜索") }
        }
        .navigationTitle("搜索")
        .searchable(text: $input, prompt: "歌曲、歌手或专辑")
        .scrollDismissesKeyboard(.immediately)
        .task(id: "\(player.gateway)|\(term)|\(retry)") {
            results = nil
            failure = nil
            guard !term.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(350))
                let songs = try await player.catalog.search(term)
                try Task.checkCancellation()
                results = songs
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}

struct SettingsView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var checking = false
    @State private var failure: String?
    private var trimmed: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("默认直连网易云音乐", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .disabled(checking)
                    if !address.isEmpty {
                        Button("恢复默认地址") { address = "" }.disabled(checking)
                    }
                    if !Catalog.validGateway(trimmed) {
                        Text("请输入不含账号、密码和查询参数的 HTTPS 地址。").foregroundStyle(.red)
                    }
                    if checking { ProgressView("正在检查歌单接口") }
                    if let failure { Text(failure).foregroundStyle(.red) }
                } header: { Text("音乐服务") }
                footer: {
                    Text("留空使用网易云音乐公开接口。也可填写你信任的 NeteaseCloudMusicApi 兼容服务 HTTPS 根地址。搜索词和曲目编号会发送给该服务。切换服务将停止播放。")
                }
                Section("关于云听") {
                    Text("第三方音乐客户端，与网易云音乐无隶属关系。可播放范围由音乐服务和地区授权决定。")
                    Text("收藏和最近播放仅保存在此设备上。")
                }
            }
            .navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
            .onAppear { address = player.gateway }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(checking) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        if trimmed.isEmpty || trimmed == player.gateway {
                            player.configure(trimmed)
                            dismiss()
                            return
                        }
                        checking = true
                        failure = nil
                        Task {
                            defer { checking = false }
                            do {
                                _ = try await Catalog(gateway: trimmed).explore(category: "全部")
                                player.configure(trimmed)
                                dismiss()
                            } catch { failure = error.localizedDescription }
                        }
                    }.disabled(checking || !Catalog.validGateway(trimmed))
                }
            }
        }.interactiveDismissDisabled(checking)
    }
}
