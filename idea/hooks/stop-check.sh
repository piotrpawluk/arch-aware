#!/bin/bash
# arch-aware: Stop hook
# Runs when Claude finishes responding. Checks if architecture docs need updating
# and syncs any architecture discoveries to ADD learnings.

set -euo pipefail

ARCH_DOC="docs/architecture.md"
ARCH_CONFIG=".arch-aware/config.json"
ADD_LEARNINGS=".add/learnings.md"
LAST_SCAN=".arch-aware/last-scan.json"

# Skip if plugin not initialized
if [ ! -f "$ARCH_CONFIG" ]; then
  exit 0
fi

# Check if any build files were modified in this session (indicates potential module changes)
BUILD_FILES_CHANGED=false
for BUILD_FILE in settings.gradle settings.gradle.kts pom.xml pnpm-workspace.yaml Cargo.toml go.work; do
  if [ -f "$BUILD_FILE" ]; then
    # Check if modified more recently than last scan
    if [ -f "$LAST_SCAN" ]; then
      SCAN_EPOCH=$(date -d "$(grep -oP '"timestamp"\s*:\s*"\K[^"]+' "$LAST_SCAN" 2>/dev/null || echo "2000-01-01")" +%s 2>/dev/null || echo "0")
      FILE_EPOCH=$(stat -c %Y "$BUILD_FILE" 2>/dev/null || echo "0")
      if [ "$FILE_EPOCH" -gt "$SCAN_EPOCH" ]; then
        BUILD_FILES_CHANGED=true
        break
      fi
    fi
  fi
done

if [ "$BUILD_FILES_CHANGED" = true ]; then
  echo "📋 Build files changed since last architecture scan. Consider running /arch-aware:scan to update the architecture map."
fi

# Check if architecture doc is stale (>7 days since last scan)
if [ -f "$LAST_SCAN" ]; then
  SCAN_TIME=$(grep -oP '"timestamp"\s*:\s*"\K[^"]+' "$LAST_SCAN" 2>/dev/null || echo "")
  if [ -n "$SCAN_TIME" ]; then
    SCAN_EPOCH=$(date -d "$SCAN_TIME" +%s 2>/dev/null || echo "0")
    NOW_EPOCH=$(date +%s)
    DAYS_OLD=$(( (NOW_EPOCH - SCAN_EPOCH) / 86400 ))
    if [ "$DAYS_OLD" -gt 7 ]; then
      echo "📋 Architecture map is ${DAYS_OLD} days old. Run /arch-aware:scan to refresh."
    fi
  fi
fi

exit 0
