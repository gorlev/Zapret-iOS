#!/bin/sh
# Checks that a problem report holds no site names, addresses, or Wi-Fi names.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -o "$OUT/report-checks" \
    "$ROOT/App/Report/ReportRedactor.swift" \
    "$ROOT/App/Report/ProblemReport.swift" \
    "$ROOT/tools/report-checks/main.swift"
"$OUT/report-checks" "$@"
