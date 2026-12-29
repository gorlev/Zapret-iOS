#!/bin/sh
# Checks how versions compare and how GitHub's answer about a new release is read.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -o "$OUT/update-checks" "$ROOT/App/Updates/UpdateCheck.swift" "$ROOT/tools/update-checks/main.swift"
"$OUT/update-checks"
