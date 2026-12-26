from pathlib import Path
import plistlib,json
def key(n):
    return 'B'+str(n).zfill(23)
app='A00000000000000000000002'
project=Path("CloudTone.xcodeproj")
data=plistlib.loads(Path("project.xml").read_bytes())
objs=data['objects']
root=objs[data['rootObject']]
root['targets'].append(key(1))
root['attributes']['TargetAttributes'][key(1)]={'TestTargetID':app}
objs[root['mainGroup']]['children'].append(key(4))
objs[root['productRefGroup']]['children'].append(key(3))
objs[key(1)] = dict(isa='PBXNativeTarget', name='CloudToneUITests', productName='CloudToneUITests', productReference=key(3),
                   productType='com.apple.product-type.bundle.ui-testing',buildConfigurationList=key(2),
                   buildPhases=[key(6),key(7)],buildRules=[],dependencies=[key(8)])
objs[key(2)] = dict(isa='XCConfigurationList',buildConfigurations=[key(10),key(11)],defaultConfigurationIsVisible='0',defaultConfigurationName='Debug')
objs[key(3)] = dict(isa='PBXFileReference', explicitFileType='wrapper.cfbundle', path='CloudToneUITests.xctest',sourceTree='BUILT_PRODUCTS_DIR')
objs[key(4)] = dict(isa='PBXFileReference',lastKnownFileType='sourcecode.swift',path='CloudToneUITests.swift',sourceTree='<group>')
objs[key(5)] = dict(isa='PBXBuildFile',fileRef=key(4))
for n,ty in [(6,'PBXSourcesBuildPhase'),(7,'PBXFrameworksBuildPhase')]:
    objs[key(n)]=dict(isa=ty, buildActionMask='2147483647',files=[key(5)] if n==6 else [],runOnlyForDeploymentPostprocessing='0')
objs[key(8)] = dict(isa='PBXTargetDependency',target=app,targetProxy=key(9))
objs[key(9)] = dict(isa='PBXContainerItemProxy',containerPortal=data['rootObject'],proxyType='1',remoteGlobalIDString=app,remoteInfo='CloudTone')
for n,name in [(10,'Debug'),(11,'Release')]:
    objs[key(n)] = dict(isa='XCBuildConfiguration',name=name,buildSettings=dict(
        GENERATE_INFOPLIST_FILE='YES',PRODUCT_BUNDLE_IDENTIFIER='com.example.CloudToneUITests',PRODUCT_NAME='CloudToneUITests',
        TEST_TARGET_NAME='CloudTone',TARGETED_DEVICE_FAMILY='1',SWIFT_VERSION='5.0',CODE_SIGN_STYLE='Automatic'))
(project/'project.pbxproj').write_bytes(plistlib.dumps(data))
def ref(identifier,name,ext):
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{identifier}" BuildableName="{name}.{ext}" BlueprintName="{name}" ReferencedContainer="container:CloudTone.xcodeproj"/>'
ar=ref(app,'CloudTone','app')
tr=ref(key(1),'CloudToneUITests','xctest')
scheme=project/'xcshareddata/xcschemes/LibraryChecks.xcscheme'
scheme.parent.mkdir(parents=True,exist_ok=True)
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme version="1.7" LastUpgradeVersion="2700">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
  <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{ar}</BuildActionEntry>
  <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{tr}</BuildActionEntry>
 </BuildActionEntries></BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
  <Testables><TestableReference skipped="NO">{tr}</TestableReference></Testables>
  <MacroExpansion>{ar}</MacroExpansion>
 </TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB"><BuildableProductRunnable runnableDebuggingMode="0">{ar}</BuildableProductRunnable></LaunchAction>
</Scheme>''')
p=Path('CloudTone/Account.swift')
p.write_text(p.read_text()+'''
extension Account {
    func sampleLibrary() {
        let urls = ["https://p1.music.126.net/Pzxy6py26NgNmhJjYMf2RQ==/109951169724216323.jpg",
                    "https://p2.music.126.net/Qvenb5t_hL37b7hRfscjaw==/109951169686160429.jpg",
                    "https://p1.music.126.net/nl3_xgb3EkQ8E_PBPeKxSg==/109951172477768747.jpg",
                    "https://p2.music.126.net/KEyTobXu64eE_5XKe1Wtsw==/109951174306188045.jpg"]
        profile = Profile(userId: 10101, nickname: "测试用户", avatarUrl: urls[3], vipType: 11)
        vip = 6
        lists = [Playlist(id: 1, name: "我的歌单", coverImgUrl: urls[1], trackCount: 10, userId: 10101),
                 Playlist(id: 2, name: "我的收藏", coverImgUrl: urls[2], trackCount: 11, userId: 20)]
        for i in 0..<14 {
            likedSongs.append(Song(id: 1000+i, name: "测试歌曲 " + String(i+1) + " · 长标题与播放按钮间距测试", artist: "测试歌手", album: "示例专辑 " + String(i+1), art: URL(string: urls[i % 4]), seconds: 123, artistID: 9876, albumID: 1234+i))
        }
        likedIDs = Set(likedSongs.map { $0.id })
    }
}
''')
p=Path('CloudTone/Player.swift')
s=p.read_text().replace('        restore()', '''        if !ProcessInfo.processInfo.arguments.contains("-guest") {
            account.sampleLibrary()
            UserDefaults.standard.set("lyrics", forKey: "player.page")
            history = account.likedSongs
            queue.load(history, startingAt: history[1])
            duration = 123
            let file = Bundle.main.url(forResource: "silence", withExtension: "wav")!
            audio.replaceCurrentItem(with: AVPlayerItem(url: file))
            seek(20.25)
        }''')
a=s.index('    private func start(at')
b=s.index('    private func fail(',a)
p.write_text(s[:a]+'''    private func start(at offset: Double = 0) {
        duration = 123
        position = 22.3
        restoring = true
    }

'''+s[b:])
p=Path("CloudTone/Catalog.swift")
s=p.read_text()
for name in ["daily","explore","tracks"]:
 a=s.index("{",s.index("    func "+name+"("))+1
 b=s.index("\n    }",a)
 s=s[:a]+"\n        []"+s[b:]
p.write_text(s)
# Replace the account extension entirely. The UI check cannot send messages.
p=Path('CloudTone/Account.swift')
s=p.read_text()
a=s.index('// Private messages always')
b=s.index('extension Account {\n    func sampleLibrary()',a)
p.write_text(s[:a]+'''extension Account {
    func inbox(owner: Int, offset: Int) async throws -> MailPage<Conversation> {
        let response = #"{"code":200,"msgs":[{"fromUser":{"userId":42,"nickname":"测试会话"},"toUser":{"userId":10101},"lastMsg":{"msg":"这是一条测试私信"},"lastMsgTime":1770000000000,"newMsgCount":2}]}"#
        return try JSONDecoder().decode(MailPage<Conversation>.self, from: Data(response.utf8))
    }
    func history(owner: Int, peer: Int, before: Int64) async throws -> MailPage<MailItem> {
        let response = #"{"code":200,"msgs":[{"id":31,"fromUser":{"userId":42},"time":1770000000000,"msg":{"msg":"这是一条测试私信"}},{"id":30,"fromUser":{"userId":10101},"time":1769999999000,"msg":"你好"}]}"#
        return try JSONDecoder().decode(MailPage<MailItem>.self, from: Data(response.utf8))
    }
    func reply(owner: Int, peer: Int, text: String) async throws { throw CatalogError.service(403) }
}

'''+s[b:])
p=Path('CloudTone/Catalog.swift')
s=p.read_text()
a=s.index('    func lyrics(')
b=s.index('    struct Response: Decodable',a)
s=s[:a]+'''    func lyrics(_ id: Int) async throws -> [Verse] {
        try await Task.sleep(for: .milliseconds(850))
        let sample = ["测试第一行", "检查两侧间距", "检查当前字号", "上方行逐渐淡出", "逐字高亮显示测试", "下方行逐渐淡入", "正在检查歌词位置", "测试较长的文字能否自然换行和跟随", "轻点空白处显示控件", "检查更多行的布局", "正在检查滚动效果", "末行测试"]
        var result = [String]()
        for (n, row) in sample.enumerated() {
            let stamp = n * 5000
            var line = "[" + String(stamp) + ",5000]"
            for (i, ch) in row.enumerated() {
                line += "(" + String(stamp + 500*i) + ",500,0)" + String(ch)
            }
            result.append(line)
        }
        return Verse.parseYRC(result.joined(separator: "\\n"))
    }

'''+s[b:]
p.write_text(s)
p=Path('CloudTone/Catalog.swift')
s=p.read_text()
for key,body in [("playlist(","PlaylistTracks(ids: [])"), ("similar(", "[]"),("album(for", "throw CatalogError.invalidResponse")]:
 a=s.index('{',s.index('    func '+key))+1
 b=s.index('\n    }',a)
 s=s[:a]+'\n        '+body+s[b:]
p.write_text(s)
p=Path('CloudTone/Player.swift')
s=p.read_text()
import wave
with wave.open('CloudTone/silence.wav','wb') as silent:
    silent.setparams((1,2,16000,0,'NONE',''))
    silent.writeframes(b'\0'*(123*16000*2))
s=s.replace('    func observeDisplayTime() {','''    var clockCheck = "pending"
    @ObservationIgnored var sampled = false
    func observeDisplayTime() {
        if !sampled {
            sampled = true
            Task { @MainActor in
                for _ in 0..<160 {
                    if audio.currentItem?.status == .readyToPlay && !seeking { break }
                    try? await Task.sleep(for: .milliseconds(50))
                }
                audio.play()
                playing = true
                try? await Task.sleep(for: .milliseconds(2400))
                let now = audio.currentTime().seconds
                let lag = abs(displayTime - now)
                pause()
                let paused = displayTime
                try? await Task.sleep(for: .milliseconds(350))
                let drift = abs(displayTime - paused)
                seek(16.2)
                seek(24.25)
                for _ in 0..<100 {
                    if !seeking { break }
                    try? await Task.sleep(for: .milliseconds(50))
                }
                let landing = abs(audio.currentTime().seconds - 24.25)
                let match = abs(displayTime - audio.currentTime().seconds)
                let ok = now > 20.25 && lag < 0.15 && drift < 0.02 && !seeking && landing < 0.02 && match < 0.02
                clockCheck = (ok ? "PASS " : "FAIL ") + [now,lag,drift,landing,match].description
                audio.play()
                playing = true
                try? await Task.sleep(for: .seconds(7))
                pause()
            }
        }''')
p.write_text(s)
p=Path('CloudTone/NowPlaying.swift')
p.write_text(p.read_text().replace('.accessibilityLabel("收起播放器")', '.accessibilityLabel("收起播放器").accessibilityValue(player.clockCheck)'))
