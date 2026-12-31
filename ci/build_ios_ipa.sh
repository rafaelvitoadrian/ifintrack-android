#!/usr/bin/env bash
# Build iFintrack for iPhone without a signature. Installing it needs a signature
# from an Apple account (Sideloadly, AltStore or Xcode).
set -euo pipefail
cd "$(dirname "$0")/../flutter_app"
flutter build ios --release --no-codesign --no-pub \
  "--dart-define=API_HOST=$API_HOST" "--dart-define=AGENT_HOST=$AGENT_HOST"
app=build/ios/iphoneos/Runner.app
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist"; }
[ "$(plist MinimumOSVersion)" = 18.0 ]
[ "$(plist CFBundleDisplayName)" = iFintrack ]
[ "$(plist CFBundleIdentifier)" = com.vito.ifintract ]
lipo -archs "$app/Runner" | grep -qx arm64
rm -rf build/ipa ../.ci-artifacts
mkdir -p build/ipa/Payload ../.ci-artifacts
cp -R "$app" build/ipa/Payload/
(cd build/ipa && zip -qry ../../../.ci-artifacts/iFintrack-iOS-unsigned.ipa Payload)
echo "iFintrack $(plist CFBundleShortVersionString) ($(plist CFBundleVersion)), iOS $(plist MinimumOSVersion)+"
shasum -a 256 ../.ci-artifacts/*.ipa
