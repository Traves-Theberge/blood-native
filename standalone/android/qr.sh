#!/bin/bash
set -euo pipefail
mkdir -p "$1"
jar="$1/zxing.jar"
verify() {
    echo "8d8064c1636fdaef7189dd9055c7d59950a8940a12f2293956446ec3c109fd82  $1" | shasum -a 256 -c -
}
if [ -f "$jar" ] && verify "$jar"; then exit 0; fi
tmp=$(mktemp "$1/zxing.XXXXXX")
trap 'if [ -f "$tmp" ]; then unlink "$tmp"; fi' EXIT
curl -q --proto '=https' -fsS --retry 2 https://repo.maven.apache.org/maven2/com/google/zxing/core/3.5.3/core-3.5.3.jar -o "$tmp"
verify "$tmp"
mv "$tmp" "$jar"
