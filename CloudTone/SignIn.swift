import SwiftUI
import WebKit
import CoreImage.CIFilterBuiltins

struct ScanLogin: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var web = true
    @State private var challenge: URL?
    @State private var attempt = LoginAttempt()
    @State private var revision = 0
    @State private var image: UIImage?
    @State private var status = ""
    @State private var webError: String?
    @State private var browser = WKWebsiteDataStore.nonPersistent()
    @State private var busy = false
    @State private var manual = false
    @State private var paused = false
    private var showingBrowser: Bool { web || challenge != nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if !player.gateway.isEmpty {
                    Spacer()
                    Text("账号仅用于网易云官方服务。切换到直连将停止当前播放。")
                    Button("切换为网易云直连") { player.configure("") }.buttonStyle(.borderedProminent)
                    Spacer()
                } else {
                    if challenge == nil {
                        Picker("登录方式", selection: Binding(get: { web }, set: { restart(web: $0) })) {
                            Text("官方网页登录").tag(true)
                            Text("直接扫码").tag(false)
                        }.pickerStyle(.segmented).padding(.horizontal)
                    }
                    if showingBrowser {
                        browserContent
                    } else {
                        qrContent
                    }
                }
            }
            .navigationTitle(challenge == nil ? "登录网易云音乐" : "网易云安全验证")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("重新加载", systemImage: "arrow.clockwise") { restart(web: web) }
                        .disabled(busy)
                }
            }
            .task(id: "\(revision)-\(player.gateway)") {
                guard player.gateway.isEmpty else { return }
                await run()
            }
            .onDisappear { attempt.cancel() }
        }
    }

    private var browserContent: some View {
        VStack(spacing: 8) {
            Text(challenge == nil
                 ? "请在网易云官网完成登录。可双指放大二维码，截图后用网易云扫一扫从相册识别。"
                 : "网易云要求安全验证（8821）。请完成下方验证后点「继续登录」。")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
            OfficialPage(url: challenge ?? LoginAttempt.official, store: browser,
                         seed: challenge == nil ? [] : attempt.browserSeed, failure: $webError)
                .id(revision).background(.white)
            if let message = webError ?? (status.isEmpty ? nil : status) {
                Text(message).font(.footnote).multilineTextAlignment(.center).padding(.horizontal)
            }
            if challenge != nil {
                Button("返回官方网页登录") { restart(web: true) }.disabled(busy)
            }
            Button { manual = true; paused = false } label: {
                if busy { ProgressView().frame(maxWidth: .infinity) }
                else { Text(challenge == nil ? "已在网页登录，检查账号" : "继续登录").frame(maxWidth: .infinity) }
            }.buttonStyle(.borderedProminent).controlSize(.large).disabled(busy).padding(.horizontal)
            Text("CloudMusicX 仅在本机使用网易云登录会话，不读取密码或验证码。")
                .font(.caption).foregroundStyle(.secondary).padding(.bottom, 10)
        }
    }

    private var qrContent: some View {
        ScrollView {
            VStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22).fill(.white)
                    if let image {
                        Image(uiImage: image).interpolation(.none).resizable().scaledToFit().padding(24)
                            .accessibilityLabel("网易云登录二维码")
                    } else if paused {
                        Image(systemName: "qrcode").font(.largeTitle).foregroundStyle(.gray)
                    } else { ProgressView().tint(.gray) }
                }.frame(width: 272, height: 272).shadow(color: .black.opacity(0.1), radius: 12)
                Text(status).font(.headline)
                Text("用网易云音乐扫一扫，确认登录后回到这里。同一部手机可先截图，再从相册识别。请勿分享二维码。")
                    .foregroundStyle(.secondary)
                Button("刷新二维码") { restart(web: false) }.buttonStyle(.bordered)
                Button("改用官方网页登录") { restart(web: true) }
            }.padding(24).multilineTextAlignment(.center)
        }
    }

    private func restart(web mode: Bool) {
        attempt.cancel()
        attempt = LoginAttempt()
        browser = .nonPersistent()
        challenge = nil
        image = nil
        webError = nil
        status = ""
        busy = false
        paused = false
        manual = false
        web = mode
        revision += 1
    }

    private func run() async {
        let login = attempt
        let version = revision
        var failures = 0
        while !Task.isCancelled && version == revision {
            do {
                if phase != .active || paused {
                    try await Task.sleep(for: .milliseconds(350))
                    continue
                }
                let step: LoginAttempt.Step
                if showingBrowser {
                    let cookies = await browser.httpCookieStore.allCookies()
                    try Task.checkCancellation()
                    guard version == revision else { return }
                    if !manual && !cookies.contains(where: { $0.name == "MUSIC_U" && !$0.value.isEmpty }) {
                        try await Task.sleep(for: .milliseconds(550))
                        continue
                    }
                    manual = false
                    busy = true
                    status = "正在核实账号…"
                    step = try await login.useBrowserSession(cookies, account: player.account, verification: challenge != nil)
                } else {
                    if image == nil {
                        status = "正在获取二维码…"
                        let url = try await login.begin()
                        let filter = CIFilter.qrCodeGenerator()
                        filter.message = Data(url.absoluteString.utf8)
                        filter.correctionLevel = "M"
                        guard let result = filter.outputImage?.transformed(by: .init(scaleX: 8, y: 8)),
                              let cg = CIContext().createCGImage(result, from: result.extent) else {
                            throw CatalogError.invalidResponse
                        }
                        image = UIImage(cgImage: cg)
                        status = "等待扫码"
                    }
                    try await Task.sleep(for: .seconds(2))
                    guard phase == .active else { continue }
                    step = try await login.poll(player.account)
                }
                guard version == revision else { return }
                busy = false
                failures = 0
                switch step {
                case .complete: dismiss(); return
                case .verify(let url):
                    if challenge != nil {
                        status = "网易云尚未认可验证，请在官网重新登录。"
                        paused = true
                    } else { challenge = url; status = "" }
                case .scanned, .waiting:
                    challenge = nil
                    status = "请在官方 App 内确认，正在等待登录结果…"
                }
            } catch {
                guard !Task.isCancelled, version == revision else { return }
                busy = false
                if error is URLError && failures < 3 {
                    failures += 1
                    status = "正在重新连接网易云…"
                    try? await Task.sleep(for: .seconds(1))
                    continue
                }
                if case SignInError.webRequired = error, !web {
                    restart(web: true)
                    status = "直接扫码需要额外验证，请使用网页中的登录入口。"
                    return
                }
                if case CatalogError.service(301) = error {
                    status = "官网尚未确认账号，请完成验证后重新检查。"
                } else { status = error.localizedDescription }
                if !showingBrowser { image = nil }
                paused = true
            }
        }
    }
}

private struct OfficialPage: UIViewRepresentable {
    let url: URL
    let store: WKWebsiteDataStore
    let seed: [HTTPCookie]
    @Binding var failure: String?

    func makeCoordinator() -> Delegate { Delegate(failure: $failure) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.defaultWebpagePreferences.preferredContentMode = url == LoginAttempt.official ? .desktop : .recommended
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        context.coordinator.load = Task { @MainActor [weak view] in
            for cookie in seed { await store.httpCookieStore.setCookie(cookie) }
            guard !Task.isCancelled, LoginAttempt.trusted(url) else { return }
            view?.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 35))
        }
        return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Delegate) {
        coordinator.load?.cancel()
        view.navigationDelegate = nil
        view.stopLoading()
    }
    @MainActor final class Delegate: NSObject, WKNavigationDelegate {
        var load: Task<Void, Never>?
        let failure: Binding<String?>
        init(failure: Binding<String?>) { self.failure = failure }
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            if action.targetFrame?.isMainFrame == false {
                decisionHandler(url.scheme == "https" || url.scheme == "about" ? .allow : .cancel)
                return
            }
            guard LoginAttempt.trusted(url) else { decisionHandler(.cancel); return }
            if action.targetFrame == nil { decisionHandler(.cancel); view.load(action.request) }
            else { decisionHandler(.allow) }
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { failure.wrappedValue = nil }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled {
                failure.wrappedValue = "官网加载失败，请点右上角重新加载。"
            }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
    }
}
