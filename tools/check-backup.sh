#!/bin/sh
# Checks the backup file's format and what an import accepts, on the Mac.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -o "$OUT/backup-checks" \
    "$ROOT/App/Backup/BackupFile.swift" \
    "$ROOT/App/Lists/SiteListSubscription.swift" \
    "$ROOT/Shared/Domains.swift" \
    "$ROOT/Shared/IPRanges.swift" \
    "$ROOT/Shared/NetworkShare.swift" \
    "$ROOT/Shared/Presets.swift" \
    "$ROOT/Shared/SharedPrefs.swift" \
    "$ROOT/Shared/SigningInfo.swift" \
    "$ROOT/Shared/StrategyCheck.swift" \
    "$ROOT/Shared/StrategyOptions.swift" \
    "$ROOT/Shared/StrategyProfiles.swift" \
    "$ROOT/Shared/TunnelConfig.swift" \
    "$ROOT/Shared/TunnelLists.swift" \
    "$ROOT/tools/backup-checks/main.swift"
"$OUT/backup-checks" "$ROOT/tools/backup-checks/mac-backup.json"
