#!/bin/sh
# Checks when the strategy watch looks at the sites and when it speaks up.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -o "$OUT/watch-checks" "$ROOT/Shared/StrategyWatch.swift" "$ROOT/tools/watch-checks/main.swift"
"$OUT/watch-checks"
