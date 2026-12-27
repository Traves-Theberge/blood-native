#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="${1:?Supply the target workspace path}"
src="${BLOOD_APP:-examples/tour}/src"
test -f "$src/package.blood" || { echo "Missing $src/package.blood" >&2; exit 1; }
case "$work" in
  "$PWD/.build/android/project"|"$PWD/.build/standalone/project"|"$PWD/.build/standalone/device/project") ;;
  *) echo "Expected a standalone build directory" >&2; exit 1 ;;
esac
yoga="$PWD/.build/standalone/yoga"
mkdir -p "$work/.blood-native" "$(dirname "$yoga")"
if [ ! -d "$yoga" ]; then
  git clone --quiet --depth 1 --branch v3.2.1 https://github.com/facebook/yoga.git "$yoga"
fi
test "$(git -C "$yoga" rev-parse HEAD)" = 042f5013152eb81c1552dec945b88f7b95ca350f
rm -rf "$work/src" "$work/.blood-native/native" "$work/.blood-native/host"
cp -R "$src" "$work/src"
cp -R blood/native standalone/host "$work/.blood-native/"
echo 'Workspace { members: ["src", ".blood-native/native", ".blood-native/host"], toolchain: "0.0.23" }' > "$work/workspace.blood"
