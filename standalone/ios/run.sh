#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source standalone/identity.sh
out="$PWD/.build/standalone"
yoga="$out/yoga"
platform="${PLASMA_IOS_PLATFORM:-iphonesimulator}"
case "$platform" in
  iphoneos)
    out="$out/device"
    target=arm64-apple-ios17.4
    blood_target=ios-arm64
    ;;
  iphonesimulator)
    target=arm64-apple-ios17.4-simulator
    blood_target=ios-sim-arm64
    ;;
  *) exit 2 ;;
esac
sdk="$(xcrun --sdk "$platform" --show-sdk-path)"
app="$out/Tour.app"
mkdir -p "$out"
rm -rf "$app"
mkdir "$app"
work="$out/project"
standalone/prepare.sh "$work"
if [ ! -f "$out/libyoga.a" ]; then
  (
    cd "$out"
    export sdk target yoga platform
    find "$yoga/yoga" -name '*.cpp' -print0 | xargs -0 -P 5 -n1 bash -c 'xcrun --sdk "$platform" clang++ -std=c++20 -target "$target" -isysroot "$sdk" -I"$yoga" -O2 -c "$1" -o "$(basename "$1").o"' _
    xcrun libtool -static -o libyoga.a ./*.cpp.o
  )
fi
(cd "$work" && blood build bn_host --release --emit staticlib --target "$blood_target" -o "$out/libbloodapp.a")
cp examples/tour/assets/{*.ttf,*.mp4,*.png,Anton-OFL.txt} "$app/"
cp "$yoga/LICENSE" "$app/Yoga-LICENSE.txt"
cp standalone/ios/Info.plist "$app/"
cp standalone/ios/identifier.plist "$out/identifier.plist"
plutil -replace application-identifier -string "$ios_id" "$out/identifier.plist"
if [ -n "$slug" ]; then
  plutil -replace CFBundleIdentifier -string "$ios_id" "$app/Info.plist"
  plutil -replace CFBundleName -string "$slug" "$app/Info.plist"
  plutil -replace CFBundleURLTypes.0.CFBundleURLSchemes.0 -string "$scheme" "$app/Info.plist"
fi
link=()
if [ "$platform" = iphonesimulator ]; then
  link=(-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$out/identifier.plist")
else
  plutil -insert CFBundleSupportedPlatforms -json '["iPhoneOS"]' "$app/Info.plist"
  plutil -insert UIDeviceFamily -json '[1]' "$app/Info.plist"
fi
xcrun --sdk "$platform" swiftc -sdk "$sdk" -target "$target" -I "$yoga" -I packages/blood-native/ios -import-objc-header standalone/ios/Bridge.h standalone/ios/*.swift "$out/libbloodapp.a" "$out/libyoga.a" -lc++ ${link[@]+"${link[@]}"} -o "$app/Tour"
if [ "$platform" = iphoneos ]; then
  xcrun vtool -show-build "$app/Tour" | grep -E 'platform IOS$'
  echo "Device build without provisioning or distribution signing: $app"
  exit 0
fi
codesign --force --sign - "$app"
if [ "${BLOOD_BUILD_ONLY:-0}" = 1 ]; then echo "$app"; exit 0; fi
device="${1:-booted}"
xcrun simctl install "$device" "$app"
xcrun simctl launch --terminate-running-process "$device" "$ios_id"
