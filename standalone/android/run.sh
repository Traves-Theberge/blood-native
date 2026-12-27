#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source standalone/identity.sh
root="$PWD"
out="$root/.build/android"
sdk="${ANDROID_HOME:?Set ANDROID_HOME}"
tools="$sdk/build-tools/${BUILD_TOOLS:-36.0.0}"
platform="$sdk/platforms/android-36/android.jar"
ndk="${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME}"
bin="$(echo "$ndk"/toolchains/llvm/prebuilt/*/bin)"
export PATH="$JAVA_HOME/bin:$sdk/platform-tools:$PATH"
lib="$out/apk/lib/arm64-v8a"
work="$out/project"
yoga="$root/.build/standalone/yoga"
mkdir -p "$out/obj" "$lib" "$work/.blood-native" "$out/res/raw" "$out/assets" "$(dirname "$yoga")"
standalone/prepare.sh "$work"
standalone/android/qr.sh "$out"
cp standalone/android/ZXing-LICENSE.txt "$out/assets/"
if [ ! -f "$out/libyoga.a" ]; then
  (
    cd "$out/obj"
    export bin yoga
    find "$yoga/yoga" -name '*.cpp' -print0 | xargs -0 -P 4 -n1 bash -c '"$bin/clang++" --target=aarch64-linux-android28 -std=c++20 -fPIC -I"$yoga" -O2 -c "$1" -o "$(basename "$1").o"' _
    "$bin/llvm-ar" rcs "$out/libyoga.a" ./*.cpp.o
  )
fi
rm -rf "$out/classes"
mkdir "$out/classes"
(cd "$work" && blood build bn_host --release --emit cdylib --target android-arm64 -o "$lib/libbloodapp.so")
"$bin/clang" --target=aarch64-linux-android28 -Ipackages/blood-native/ios -I"$yoga" -O2 -fPIC -shared -Wl,-z,max-page-size=16384 standalone/android/bridge.c "$out/libyoga.a" -L"$lib" -lbloodapp -lc++_static -lc++abi -lm -llog -o "$lib/libbloodnative.so"
cp examples/tour/assets/*.mp4 "$out/res/raw/"
cp examples/tour/assets/{*.ttf,*.png,Anton-OFL.txt} "$out/assets/"
cp "$yoga/LICENSE" "$out/assets/Yoga-LICENSE.txt"
"$tools/aapt2" compile --dir "$out/res" -o "$out/res.zip"
sed -e "s/android:scheme=\"bloodtour\"/android:scheme=\"$scheme\"/" -e "s/android:label=\"Blood Tour\"/android:label=\"${slug:-Blood Tour}\"/" standalone/android/AndroidManifest.xml > "$out/AndroidManifest.xml"
"$tools/aapt2" link -I "$platform" --manifest "$out/AndroidManifest.xml" --rename-manifest-package "$android_id" -A "$out/assets" -R "$out/res.zip" --auto-add-overlay -0 mp4 -o "$out/unsigned.apk"
javac --release 11 -classpath "$platform:$out/zxing.jar" -d "$out/classes" standalone/android/src/dev/bloodnative/tour/*.java
"$tools/d8" --min-api 28 --lib "$platform" --output "$out/apk" "$out/zxing.jar" "$out"/classes/dev/bloodnative/tour/*.class
(cd "$out/apk" && zip -q -r "$out/unsigned.apk" classes.dex lib)
"$tools/zipalign" -f 4 "$out/unsigned.apk" "$out/aligned.apk"
key="$out/debug.keystore"
if [ ! -f "$key" ]; then
  keytool -genkeypair -keystore "$key" -alias tour -storepass android -keypass android -keyalg RSA -validity 3650 -dname "CN=Tour Debug"
fi
"$tools/apksigner" sign --ks "$key" --ks-pass pass:android --out "$out/Tour.apk" "$out/aligned.apk"
"$tools/apksigner" verify "$out/Tour.apk"
if [ "${BLOOD_BUILD_ONLY:-0}" = 1 ]; then echo "$out/Tour.apk"; exit 0; fi
export ANDROID_SERIAL="${1:-${ANDROID_SERIAL:-emulator-5580}}"
adb install --no-incremental -r "$out/Tour.apk"
adb shell am start -W -S -n "$android_id/dev.bloodnative.tour.MainActivity"
