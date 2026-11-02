#!/usr/bin/env bash
set -euo pipefail
cd "${CI_PROJECT_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
flutter --version
flutter config --no-analytics
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/opt/android-sdk-linux}}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
python3 - <<'PY'
import os, pathlib, shutil
sdk = pathlib.Path(shutil.which('flutter')).resolve().parents[1]
pathlib.Path('flutter_app/android/local.properties').write_text(
    'sdk.dir=' + os.environ['ANDROID_HOME'] + '\nflutter.sdk=' + str(sdk) + '\n')
PY
chmod +x flutter_app/android/gradlew
cd flutter_app
flutter pub get --enforce-lockfile
