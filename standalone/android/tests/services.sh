#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk="${ANDROID_HOME:?Set ANDROID_HOME}"
tools="$sdk/build-tools/${BUILD_TOOLS:-36.0.0}"
platform="$sdk/platforms/android-36/android.jar"
export PATH="$JAVA_HOME/bin:$sdk/platform-tools:$PATH"
export ANDROID_SERIAL="${1:-${ANDROID_SERIAL:-emulator-5580}}"
case "$ANDROID_SERIAL" in emulator-*) ;; *) echo "Use an emulator for isolated service tests" >&2; exit 1;; esac
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
mkdir "$out/classes"
src=../src/dev/bloodnative/tour
deps="$PWD/../../../.build/android"
../qr.sh "$deps"
javac --release 11 -classpath "$platform:$deps/zxing.jar" "$src/QR.java" "$src/CameraView.java" -d "$out/classes" "$src/Services.java" "$src/Database.java" ServiceTests.java
"$tools/d8" --min-api 28 --lib "$platform" --output "$out" "$deps/zxing.jar" "$out"/classes/dev/bloodnative/tour/*.class
"$tools/aapt2" compile --dir res -o "$out/res.zip"
"$tools/aapt2" link -I "$platform" --manifest AndroidManifest.xml "$out/res.zip" -o "$out/test.apk"
(cd "$out" && zip -q test.apk classes.dex)
"$tools/zipalign" -f 4 "$out/test.apk" "$out/aligned.apk"
keytool -genkeypair -keystore "$out/test.jks" -alias test -storepass android -keypass android -keyalg RSA -validity 1 -dname "CN=Standalone tests" >/dev/null 2>&1
"$tools/apksigner" sign --ks "$out/test.jks" --ks-pass pass:android --out "$out/tests.apk" "$out/aligned.apk"
adb install "$out/tests.apk"
trap 'adb uninstall dev.bloodnative.tour.tests >/dev/null; rm -rf "$out"' EXIT
adb shell am instrument -w dev.bloodnative.tour.tests/dev.bloodnative.tour.ServiceTests | tee "$out/report"
grep -q 'INSTRUMENTATION_CODE: -1' "$out/report"
