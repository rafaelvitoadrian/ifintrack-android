#!/usr/bin/env bash
# Run the native tests, then check that the app starts and stays open.
set -euo pipefail
cd "$(dirname "$0")/../flutter_app"
mkdir -p ../.ci-artifacts
flutter build ios --simulator --debug --no-pub \
  "--dart-define=API_HOST=$API_HOST" "--dart-define=AGENT_HOST=$AGENT_HOST"
device=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
found = [(tuple(map(int, re.findall(r"\d+", runtime))), d["name"], d["udid"])
         for runtime, devices in json.load(sys.stdin)["devices"].items() if "iOS" in runtime
         for d in devices if d["name"].startswith("iPhone")]
version, name, udid = min(d for d in found if d[0] >= (18,))
print(name, version, file=sys.stderr)
print(udid)')
xcodebuild test -quiet -workspace ios/Runner.xcworkspace -scheme Runner \
  -destination "id=$device" -only-testing:RunnerTests -parallel-testing-enabled NO
# The tests can leave the device shut down.
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" build/ios/iphonesimulator/Runner.app
xcrun simctl launch "$device" com.vito.ifintract
sleep 25
xcrun simctl spawn "$device" launchctl list | grep com.vito.ifintract
xcrun simctl io "$device" screenshot ../.ci-artifacts/ios-first-screen.png
