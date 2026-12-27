#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun --sdk iphonesimulator swiftc -target arm64-apple-ios17.4-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  ../../{Storage,Modules,DeviceServices}.swift main.swift -o "$work/device"
xcrun simctl spawn "${1:-booted}" "$work/device"
