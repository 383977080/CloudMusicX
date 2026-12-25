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
p=Path('CloudTone/Player.swift')
p.write_text(p.read_text().replace('        restore()', '''        let sample = Song(id: 101, name: "播放页测试", artist: "云听", album: "示例专辑", art: URL(string: "https://p2.music.126.net/Qvenb5t_hL37b7hRfscjaw==/109951169686160429.jpg"), seconds: 174)
        queue.load([sample], startingAt: sample)
        position = 22.3
        duration = sample.seconds
        restoring = true
        playing = true'''))
p=Path('CloudTone/Catalog.swift')
s=p.read_text()
a=s.index('    func lyrics(')
b=s.index('    struct Response: Decodable',a)
s=s[:a]+'''    func lyrics(_ id: Int) async throws -> [Verse] {
        let sample = ["测试第一行", "检查两侧间距", "检查当前字号", "上方行逐渐淡出", "逐字高亮显示测试", "下方行逐渐淡入", "正在检查歌词位置", "此处为示例文本", "轻点空白处显示控件"]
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
# The simulator does not display the hardware volume control. For the
# external-route layout only, inject an offset UISlider to test realignment.
p=Path('CloudTone/OutputControls.swift')
s=p.read_text().replace('        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs','''        if CommandLine.arguments.contains("-testHeadset") {
            return destination(type: .bluetoothA2DP, name: "AirPods Pro")
        }
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs''')
s=s.replace('            slider.layoutIfNeeded()', '''            slider.layoutIfNeeded()
            let fixture = CommandLine.arguments.contains("-testHeadset")
            if fixture {
                let bar = (slider.viewWithTag(7891) as? UISlider) ?? UISlider(frame: .zero)
                bar.tag = 7891
                bar.value = 0.45
                bar.frame = CGRect(x: 0, y: -3, width: slider.bounds.width, height: 32)
                if bar.superview == nil { slider.addSubview(bar) }
                bar.layoutIfNeeded()
            }''')
s=s.replace('            slider.center.y += slider.bounds.midY - track.midY','''            slider.center.y += slider.bounds.midY - track.midY
            if fixture, let bar = slider.viewWithTag(7891) as? UISlider {
                let aligned = bar.convert(bar.trackRect(forBounds: bar.bounds), to: self)
                assert(abs(aligned.midY - bounds.midY) <= 0.5, "Track is off center")
            }''')
p.write_text(s)
