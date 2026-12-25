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
        profile = Profile(userId: 1, nickname: "云听 · 布局测试", avatarUrl: nil, vipType: 1)
        lists = [Playlist(id: 1, name: "我的歌单", coverImgUrl: urls[1], trackCount: 10, userId: 1),
                 Playlist(id: 2, name: "我的收藏", coverImgUrl: urls[2], trackCount: 11, userId: 2)]
        for i in 0..<30 {
            let title = i < 2 ? "未完成" : "示例专辑 " + String(i)
            let imageIndex = i < 2 ? 0 : (i - 1) % urls.count
            let sid = i == 0 ? 287384 : (i == 1 ? 287398 : 1000+i)
            let aid = i < 2 ? 28539 : 1234+i
            likedSongs.append(Song(id: sid, name: "测试歌曲 " + String(i+1), artist: i < 2 ? "孙燕姿" : "测试歌手", album: title, art: URL(string: urls[imageIndex]), seconds: 123, albumID: aid))
        }
        likedIDs = Set(likedSongs.map { $0.id })
    }
}
''')
p=Path('CloudTone/Player.swift')
p.write_text(p.read_text().replace('        restore()', '''        account.sampleLibrary()
        queue.load(account.likedSongs, startingAt: account.likedSongs[0])'''))
