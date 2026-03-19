#!/bin/bash
# arch-aware: Stop hook (async, non-blocking)
# Checks if architecture docs need updating after a session.
#
# Output: Advisory messages or empty
# Exit code: Always 0
#
# Addresses: AC-050 through AC-054

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "${PLUGIN_ROOT}/scripts/compat.sh"

ARCH_CONFIG=".arch-aware/config.json"
LAST_SCAN=".arch-aware/last-scan.json"

# Ensure we always exit 0 (AC-006)
trap 'exit 0' ERR

# Skip if plugin not initialized
if [ ! -f "$ARCH_CONFIG" ]; then
  exit 0
fi

# --- Check build file modification times (AC-051, AC-052, AC-054) ---
BUILD_FILES_CHANGED=false

# Get last scan timestamp
SCAN_EPOCH=0
if [ -f "$LAST_SCAN" ]; then
  SCAN_TS=$(_read_json_field "$LAST_SCAN" "timestamp")
  if [ -n "$SCAN_TS" ]; then
    SCAN_EPOCH=$(_date_epoch "$SCAN_TS")
  fi
fi

# Check each known build file type
BUILD_FILES=(
  "settings.gradle" "settings.gradle.kts"
  "pom.xml"
  "pnpm-workspace.yaml" "package.json"
  "Cargo.toml"
  "go.work"
  "docker-compose.yml" "docker-compose.yaml" "compose.yml"
)

for bf in "${BUILD_FILES[@]}"; do
  if [ -f "$bf" ]; then
    FILE_EPOCH=$(_stat_mtime "$bf")
    if [ "${FILE_EPOCH:-0}" -gt "${SCAN_EPOCH:-0}" ]; then
      BUILD_FILES_CHANGED=true
      break
    fi
  fi
done

if [ "$BUILD_FILES_CHANGED" = true ]; then
  printf '[INFO] Build files changed since last architecture scan. Run /arch-aware:scan to update the architecture map.\n'
fi

# --- Check staleness (AC-053) ---
if [ -f "$LAST_SCAN" ] && [ "${SCAN_EPOCH:-0}" -gt 0 ]; then
  NOW_EPOCH=$(_now_epoch)
  DAYS_OLD=$(( (NOW_EPOCH - SCAN_EPOCH) / 86400 ))

  if [ "$DAYS_OLD" -gt 14 ]; then
    printf '[WARN] Architecture map is %d days old. Module boundaries may have shifted. Run /arch-aware:scan to refresh.\n' "$DAYS_OLD"
  elif [ "$DAYS_OLD" -gt 7 ]; then
    printf '[INFO] Architecture map is %d days old. Consider running /arch-aware:scan to keep it current.\n' "$DAYS_OLD"
  fi
fi

# Clean up session-local state
rm -f ".arch-aware/.last-violation" 2>/dev/null || true

_log_telemetry "stop" "invoke" "{}"

exit 0
