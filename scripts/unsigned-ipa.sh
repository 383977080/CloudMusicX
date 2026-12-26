#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
out="$PWD/build"
mkdir -p "$out"

# Prefer a stable iOS 27 SDK if the hosted runner ships one.
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
    for xcode in /Applications/Xcode_27*.app; do
        if [[ -d "$xcode" && "$xcode" != *beta* ]]; then
            export DEVELOPER_DIR="$xcode/Contents/Developer"
        fi
    done
fi
xcodebuild -version
sdk=$(xcrun --sdk iphoneos --show-sdk-version)
target=27.0
case "$sdk" in
    26.0*|25.*|[12][0-4].*) echo "Requires iOS SDK 26.1 or later" >&2; exit 1 ;;
    26.*) target=26.1 ;;
esac
echo "iOS SDK $sdk, minimum iOS $target"
xcrun swiftc CloudTone/Catalog.swift CloudTone/Queue.swift CloudTone/Messages.swift Tests/CoreTests.swift -o "$work/tests"
"$work/tests"
xcodebuild build -project CloudTone.xcodeproj -scheme CloudTone \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$work/DerivedData" \
  IPHONEOS_DEPLOYMENT_TARGET="$target" ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  COMPILER_INDEX_STORE_ENABLE=NO

mkdir -p "$work/Payload"
app="$work/Payload/CloudTone.app"
ditto "$work/DerivedData/Build/Products/Release-iphoneos/CloudTone.app" "$app"
plutil -lint "$app/Info.plist"
exe=$(plutil -extract CFBundleExecutable raw "$app/Info.plist")
test -x "$app/$exe"
test -s "$app/Assets.car"
test ! -e "$app/embedded.mobileprovision"
xcrun lipo "$app/$exe" -verify_arch arm64
xcrun vtool -show-build "$app/$exe" | grep -E 'platform[[:space:]]+IOS[[:space:]]*$'
if codesign -dv "$app" 2>/dev/null; then
    echo "Unexpected signature" >&2; exit 1
fi
(cd "$work" && /usr/bin/zip -qry CloudTone-unsigned.ipa Payload)
unzip -tq "$work/CloudTone-unsigned.ipa"
mv "$work/CloudTone-unsigned.ipa" "$out/"
cd "$out"
shasum -a 256 CloudTone-unsigned.ipa | tee CloudTone-unsigned.ipa.sha256
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    echo "Unsigned arm64 device IPA · iOS SDK $sdk · minimum iOS $target" >> "$GITHUB_STEP_SUMMARY"
    cat CloudTone-unsigned.ipa.sha256 >> "$GITHUB_STEP_SUMMARY"
fi
