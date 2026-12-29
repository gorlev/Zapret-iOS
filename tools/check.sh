#!/bin/sh
# Runs every tools/check-*.sh at the same time and fails if one of them fails.
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
for script in tools/check-*.sh; do
    name="$(basename "$script" .sh)"
    ( "$script" > "$OUT/$name.log" 2>&1 || touch "$OUT/$name.failed" ) &
done
wait
cat "$OUT"/*.log
! ls "$OUT"/*.failed 2>/dev/null
