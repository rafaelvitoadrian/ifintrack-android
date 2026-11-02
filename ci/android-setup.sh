#!/usr/bin/env bash
set -euo pipefail
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/opt/android-sdk-linux}}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
sdkmanager_bin="$(command -v sdkmanager || true)"
if [[ -z "$sdkmanager_bin" ]]; then
  sdkmanager_bin="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
fi
[[ -x "$sdkmanager_bin" ]] || { echo 'Android SDK command-line tools missing from runner image.' >&2; exit 1; }
# yes may receive SIGPIPE after sdkmanager closes its input.
(yes || true) | "$sdkmanager_bin" --licenses >/dev/null
"$sdkmanager_bin" 'platform-tools' 'platforms;android-34' 'platforms;android-35' 'platforms;android-36' 'build-tools;34.0.0' 'build-tools;35.0.0' 'ndk;27.0.12077973' 'cmake;3.22.1'
