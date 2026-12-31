#!/usr/bin/env bash
set -euo pipefail
# Test builds use the same servers as the signed release.
flutter build apk --debug --no-pub --flavor "$FLAVOR" \
  "--dart-define=API_HOST=${API_HOST:-https://api-ifintrack.rafaelvito.online}" \
  "--dart-define=AGENT_HOST=${AGENT_HOST:-https://ai-ifintrack.rafaelvito.online}"
(cd android && ./gradlew --quiet -I ../../ci/android-dependencies.init.gradle :app:auditRuntimeDependencies "-PauditConfiguration=${FLAVOR}DebugRuntimeClasspath")
python3 ../ci/audit_android_packages.py build/app/audit-runtime.json
apk="build/app/outputs/flutter-apk/app-$FLAVOR-debug.apk"
tools="$ANDROID_HOME/build-tools/35.0.0"
"$tools/apksigner" verify "$apk"
"$tools/aapt" dump badging "$apk" > build/qa-badging.txt
grep -Fx "application-label:'iFintrack'" build/qa-badging.txt
mkdir -p ../.ci-artifacts
cp "build/app/outputs/flutter-apk/app-$FLAVOR-debug.apk" "../.ci-artifacts/iFintrack-$FLAVOR-QA.apk"
