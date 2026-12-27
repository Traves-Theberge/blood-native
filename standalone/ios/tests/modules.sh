#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/test.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>application-identifier</key><string>dev.bloodnative.test.modules</string></dict></plist>
PLIST
xcrun --sdk iphonesimulator swiftc -target arm64-apple-ios17.0-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$work/test.plist" \
    ../Modules.swift ../Audio.swift ../Biometrics.swift ../Storage.swift ../Services.swift ../Database.swift main.swift -o "$work/modules"
xcrun simctl spawn "${1:-booted}" "$work/modules"
