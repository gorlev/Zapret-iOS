#!/bin/sh
# Checks which strategy a network gets, when the tunnel restarts, and Wi-Fi names.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -o "$OUT/network-checks" "$ROOT/Shared/NetworkRules.swift" "$ROOT/tools/network-checks/main.swift"
"$OUT/network-checks"
