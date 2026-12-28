#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../../.."
out="$PWD/.build/standalone"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun --sdk iphonesimulator swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios17.4-simulator \
  -I standalone/layout -I packages/blood-native/ios -import-objc-header standalone/ios/Bridge.h \
  standalone/ios/{Wire,Storage,Modules,Renderer,VectorView,LiquidView}.swift standalone/ios/tests/render/main.swift \
  "$out/adapter.o" "$out/libbloodapp.a" "$out/liblayout.a" -o "$work/render"
cp examples/tour/assets/Anton.ttf "$work/"
xcrun simctl spawn "${1:-booted}" "$work/render"
