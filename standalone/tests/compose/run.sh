#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk="${ANDROID_HOME:?Set ANDROID_HOME}"
tools="$sdk/build-tools/${BUILD_TOOLS:-36.0.0}"
platform="$sdk/platforms/android-36/android.jar"
export PATH="$JAVA_HOME/bin:$sdk/platform-tools:$PATH"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
xcrun --sdk macosx swiftc ../../ios/Compose.swift main.swift -o "$out/tests"
"$out/tests"
xcrun --sdk iphonesimulator swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios17.4-simulator -import-objc-header ../../../packages/blood-native/ios/blood_app.h -typecheck ../../ios/{Wire,Storage,Modules,Compose}.swift
mkdir "$out/classes"
javac --release 11 -classpath "$platform" -d "$out/classes" ../../android/src/dev/bloodnative/tour/Compose.java ComposeTests.java
"$tools/d8" --min-api 28 --lib "$platform" --output "$out" "$out"/classes/dev/bloodnative/tour/*.class
"$tools/aapt2" link -I "$platform" --manifest AndroidManifest.xml -o "$out/test.apk"
(cd "$out" && zip -q test.apk classes.dex)
"$tools/zipalign" -f 4 "$out/test.apk" "$out/aligned.apk"
keytool -genkeypair -keystore "$out/test.jks" -alias test -storepass android -keypass android -keyalg RSA -validity 1 -dname "CN=Device tests" >/dev/null 2>&1
"$tools/apksigner" sign --ks "$out/test.jks" --ks-pass pass:android --out "$out/tests.apk" "$out/aligned.apk"
"$tools/apksigner" verify "$out/tests.apk"
if [ "${1:-}" = "--build-only" ]; then echo "Built and verified composer test APK"; exit 0; fi
export ANDROID_SERIAL="${1:-${ANDROID_SERIAL:-emulator-5580}}"
case "$ANDROID_SERIAL" in emulator-*) ;; *) echo "Use an emulator for isolated composer tests" >&2; exit 1;; esac
adb install "$out/tests.apk"
trap 'adb uninstall dev.bloodnative.tour.composetests >/dev/null; rm -rf "$out"' EXIT
adb shell am instrument -w dev.bloodnative.tour.composetests/dev.bloodnative.tour.ComposeTests | tee "$out/report"
grep -q 'INSTRUMENTATION_CODE: -1' "$out/report"
