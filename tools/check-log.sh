#!/bin/sh
# Checks that cutting tpws's log keeps whole lines and the connection count.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -o "$OUT/log-checks" "$ROOT/Shared/TPWSLogFile.swift" "$ROOT/tools/log-checks/main.swift"
"$OUT/log-checks"
