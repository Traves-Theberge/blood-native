#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out="$PWD/.build/standalone"
app="$out/Tour.app"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
target=arm64-apple-ios17.4-simulator
mkdir -p "$out"
rm -rf "$app"
mkdir "$app"
yoga="$out/yoga"
if [ ! -d "$yoga" ]; then
  git clone --quiet --depth 1 --branch v3.2.1 https://github.com/facebook/yoga.git "$yoga"
fi
test "$(git -C "$yoga" rev-parse HEAD)" = 042f5013152eb81c1552dec945b88f7b95ca350f
if [ ! -f "$out/libyoga.a" ]; then
  (
    cd "$out"
    export sdk target yoga
    find "$yoga/yoga" -name '*.cpp' -print0 | xargs -0 -P 5 -n1 bash -c 'xcrun --sdk iphonesimulator clang++ -std=c++20 -target "$target" -isysroot "$sdk" -I"$yoga" -O2 -c "$1" -o "$(basename "$1").o"' _
    xcrun libtool -static -o libyoga.a ./*.cpp.o
  )
fi
work="$out/project"
mkdir -p "$work/.blood-native"
rm -rf "$work/src" "$work/.blood-native/native" "$work/.blood-native/host"
cp -R examples/tour/src "$work/"
cp -R blood/native standalone/ios/host "$work/.blood-native/"
echo 'Workspace { members: ["src", ".blood-native/native", ".blood-native/host"], toolchain: "0.0.23" }' > "$work/workspace.blood"
(cd "$work" && blood build bn_host --release --emit staticlib --target ios-sim-arm64 -o "$out/libbloodapp.a")
cp examples/tour/assets/{*.ttf,*.mp4,*.png,Anton-OFL.txt} "$app/"
cp "$yoga/LICENSE" "$app/Yoga-LICENSE.txt"
cp standalone/ios/Info.plist "$app/"
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$target" -I "$yoga" -I packages/blood-native/ios -import-objc-header standalone/ios/Bridge.h standalone/ios/*.swift "$out/libbloodapp.a" "$out/libyoga.a" -lc++ -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker standalone/ios/identifier.plist -o "$app/Tour"
codesign --force --sign - "$app"
device="${1:-booted}"
xcrun simctl install "$device" "$app"
xcrun simctl launch --terminate-running-process "$device" dev.bloodnative.tour.standalone
