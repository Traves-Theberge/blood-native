#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="${PLASMA_BUILD_ROOT:-$PWD/../../.build/layout-tests}"
bin="${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME}"/toolchains/llvm/prebuilt
work=$(mktemp -d)
remote="/data/local/tmp/plasma-$(basename "$work")"
adb=(adb -s "${2:?Pass the iOS simulator ID and Android serial}")
trap 'rm -rf "$work"' EXIT
yoga="$out/standalone/yoga"
if [ ! -d "$yoga" ]; then
  mkdir -p "$out/standalone"
  git clone --quiet --depth 1 --branch v3.2.1 https://github.com/facebook/yoga.git "$yoga"
fi
test "$(git -C "$yoga" rev-parse HEAD)" = 042f5013152eb81c1552dec945b88f7b95ca350f
sources=()
while IFS= read -r path; do
  sources+=("$yoga/$path")
done < <(git -C "$yoga" ls-files 'yoga/*.cpp')
ios=("${sources[@]}")
android=("${sources[@]}")
if [ -f "$out/standalone/libyoga.a" ]; then ios=("$out/standalone/libyoga.a"); fi
if [ -f "$out/android/libyoga.a" ]; then android=("$out/android/libyoga.a"); fi
flags=(-std=c++20 -O2 -I"$yoga" tests/parity.cpp)
blood build layout --release --emit staticlib --target ios-sim-arm64 -o "$work/liblayout.a"
xcrun --sdk iphonesimulator clang -target arm64-apple-ios17.4-simulator -O2 -c adapter.c -o "$work/ios.o"
xcrun --sdk iphonesimulator clang++ -target arm64-apple-ios17.4-simulator "${flags[@]}" \
  "$work/ios.o" "$work/liblayout.a" "${ios[@]}" -o "$work/ios"
status=0
xcrun simctl spawn "$1" "$work/ios" || status=1
blood build layout --release --emit cdylib --target android-arm64 -o "$work/liblayout.so"
"$bin"/*/bin/clang --target=aarch64-linux-android28 -O2 -c adapter.c -o "$work/android.o"
"$bin"/*/bin/clang++ --target=aarch64-linux-android28 -static-libstdc++ "${flags[@]}" \
  "$work/android.o" "${android[@]}" -L"$work" -llayout -llog -o "$work/android"
"${adb[@]}" shell mkdir "$remote"
trap '"${adb[@]}" shell rm -rf "$remote"; rm -rf "$work"' EXIT
"${adb[@]}" push "$work/android" "$work/liblayout.so" "$remote/"
"${adb[@]}" shell "cd $remote && LD_LIBRARY_PATH=. ./android" || status=1
exit "$status"
