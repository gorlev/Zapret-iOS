#!/bin/sh
# Checks that the tunnel's counters are read the right way round.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -o "$OUT/traffic-checks" "$ROOT/App/Pages/Traffic.swift" "$ROOT/tools/traffic-checks/main.swift"
"$OUT/traffic-checks"
