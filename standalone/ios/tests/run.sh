#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
device="${1:-booted}"
standalone/ios/run.sh "$device"
app=.build/standalone/Tour.app
codesign --verify "$app"
if find "$app" -type f | grep -Ei '\.(js|mjs|jsbundle|hbc|wasm)$'; then
  echo "Unexpected script or bytecode in Tour" >&2
  exit 1
fi
links=$(xcrun otool -L "$app/Tour")
if grep -Ei 'JavaScriptCore|WebKit|React|Hermes|Expo|Yoga' <<<"$links"; then
  echo "Unexpected runtime dependency" >&2
  exit 1
fi
symbols=$(xcrun nm "$app/Tour")
grep -q ' T _bn_step$' <<<"$symbols"
grep -q ' T _bn_wave$' <<<"$symbols"
grep -q ' T _bn_layout$' <<<"$symbols"
if grep -q '_YGNode' <<<"$symbols"; then
  echo "Unexpected Yoga symbols in Tour" >&2
  exit 1
fi
standalone/ios/tests/modules.sh "$device"
standalone/ios/tests/render/run.sh "$device"
