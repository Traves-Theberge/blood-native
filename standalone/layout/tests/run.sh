#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="${PLASMA_BUILD_ROOT:-$PWD/../../.build}"
bin="${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME}"/toolchains/llvm/prebuilt
work=$(mktemp -d)
remote="/data/local/tmp/plasma-$(basename "$work")"
adb=(adb -s "${2:?Pass the iOS simulator ID and Android serial}")
trap 'rm -rf "$work"' EXIT
flags=(-std=c++20 -O2 -I"$out/standalone/yoga" tests/parity.cpp)
blood build layout --release --emit staticlib --target ios-sim-arm64 -o "$work/libline.a"
xcrun --sdk iphonesimulator clang++ -target arm64-apple-ios17.4-simulator "${flags[@]}" \
  "$work/libline.a" "$out/standalone/libyoga.a" -o "$work/ios"
xcrun simctl spawn "$1" "$work/ios"
blood build layout --release --emit cdylib --target android-arm64 -o "$work/libline.so"
"$bin"/*/bin/clang++ --target=aarch64-linux-android28 -static-libstdc++ "${flags[@]}" \
  "$out/android/libyoga.a" -L"$work" -lline -llog -o "$work/android"
"${adb[@]}" shell mkdir "$remote"
trap '"${adb[@]}" shell rm -rf "$remote"; rm -rf "$work"' EXIT
"${adb[@]}" push "$work/android" "$work/libline.so" "$remote/"
"${adb[@]}" shell "cd $remote && LD_LIBRARY_PATH=. ./android"
