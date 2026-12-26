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
