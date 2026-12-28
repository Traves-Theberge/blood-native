#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
blood build layout --release --emit staticlib -o "$work/layout.a"
clang -std=c11 -I. -fsanitize=address,undefined -fno-sanitize-recover=undefined -g adapter.c tests/native.c "$work/layout.a" -lm -o "$work/check"
"$work/check"
