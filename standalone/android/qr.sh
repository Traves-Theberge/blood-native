#!/bin/bash
set -euo pipefail
mkdir -p "$1"
jar="$1/zxing.jar"
if [ ! -f "$jar" ]; then
    tmp=$(mktemp "$1/zxing.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    curl -fsSL --retry 2 https://repo.maven.apache.org/maven2/com/google/zxing/core/3.5.3/core-3.5.3.jar -o "$tmp"
    mv "$tmp" "$jar"
fi
echo "8d8064c1636fdaef7189dd9055c7d59950a8940a12f2293956446ec3c109fd82  $jar" | shasum -a 256 -c -
