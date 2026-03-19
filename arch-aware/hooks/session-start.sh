#!/bin/bash
# arch-aware: SessionStart hook
# Injects architecture context into Claude's session at startup.
# Builds a structured, prioritized summary — NOT head -80.
#
# Output: JSON {"additionalContext": "..."} on stdout
# Exit code: Always 0 (hooks must never crash Claude Code)
#
# Addresses: AC-020 through AC-029, D04 (structured context), R05/R06 (validation)

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "${PLUGIN_ROOT}/scripts/compat.sh"

ARCH_CONFIG=".arch-aware/config.json"
ADD_CONFIG=".add/config.json"
LAST_SCAN=".arch-aware/last-scan.json"
CACHE_DIR=".arch-aware/.cache"
SESSION_CONFIG="${CACHE_DIR}/session-config"
PLUGIN_VERSION="0.1.0"

# Ensure we always exit 0 (AC-006)
trap 'exit 0' ERR

CONTEXT=""

# --- Case 1: Not configured (AC-021) ---
if [ ! -f "$ARCH_CONFIG" ]; then
  CONTEXT="## Architecture Awareness\n\n"
  CONTEXT+="arch-aware is installed but not configured. Run \`/arch-aware:init\` to scan your modules and set up architecture awareness (~1 min).\n"

  # Build JSON output (AC-027)
  ESCAPED=$(printf '%b' "$CONTEXT" | sed 's/"/\\"/g' | tr '\n' ' ')
  printf '{"additionalContext": "%s"}\n' "$ESCAPED"
  exit 0
fi

# --- Config validation (AC-022) ---
BOUNDARY_COUNT=0
if command -v python3 >/dev/null 2>&1; then
  BOUNDARY_COUNT=$(python3 -c "
import json, sys
try:
    with open('$ARCH_CONFIG') as f:
        data = json.load(f)
    rules = data.get('boundaryRules', [])
    print(sum(1 for r in rules if 'cannotImport' in r))
except:
    print(0)
" 2>/dev/null || printf '0')
else
  BOUNDARY_COUNT=$(grep -c '"cannotImport"' "$ARCH_CONFIG" 2>/dev/null || printf '0')
fi

if [ "${BOUNDARY_COUNT:-0}" -eq 0 ]; then
  CONTEXT+="[WARN] arch-aware is degraded: config.json appears corrupt (0 boundary rules parsed).\n"
  CONTEXT+="  Run /arch-aware:init to regenerate, or restore from git.\n\n"
fi

# --- Version check (AC-029) ---
CONFIG_VERSION=$(_read_json_field "$ARCH_CONFIG" "version")
if [ -n "$CONFIG_VERSION" ] && [ "$CONFIG_VERSION" != "$PLUGIN_VERSION" ]; then
  CONTEXT+="[INFO] arch-aware config version ($CONFIG_VERSION) differs from plugin version ($PLUGIN_VERSION).\n"
  CONTEXT+="  Run /arch-aware:scan to regenerate with the current plugin.\n\n"
fi

# --- Maturity detection (AC-024, AC-025) ---
MATURITY="alpha"
if [ -f "$ADD_CONFIG" ]; then
  RAW_MATURITY=$(_read_json_nested "$ADD_CONFIG" "maturity" "level" 2>/dev/null)
  if [ -z "$RAW_MATURITY" ]; then
    RAW_MATURITY=$(_read_json_field "$ADD_CONFIG" "level" 2>/dev/null)
  fi
  if [ -n "$RAW_MATURITY" ]; then
    # Normalize to lowercase (AC-025)
    MATURITY=$(printf '%s' "$RAW_MATURITY" | tr '[:upper:]' '[:lower:]')
    # Validate known values
    case "$MATURITY" in
      poc|alpha|beta|ga) ;;
      *)
        CONTEXT+="[WARN] Unknown maturity level '$MATURITY' in .add/config.json, defaulting to alpha.\n\n"
        MATURITY="alpha"
        ;;
    esac
  fi
fi

# --- Module existence check (AC-023) ---
if command -v python3 >/dev/null 2>&1; then
  STALE_WARNINGS=$(python3 -c "
import json, os
try:
    with open('$ARCH_CONFIG') as f:
        data = json.load(f)
    warnings = []
    for mod in data.get('modules', []):
        path = mod.get('path', '')
        name = mod.get('name', '')
        if path and not os.path.isdir(path):
            warnings.append(f'[WARN] Module \"{name}\" in config but directory \"{path}\" not found. Run /arch-aware:scan.')
    for w in warnings:
        print(w)
except:
    pass
" 2>/dev/null || true)

  if [ -n "$STALE_WARNINGS" ]; then
    CONTEXT+="${STALE_WARNINGS}\n\n"
  fi
fi

# --- Build structured context (AC-020, D04) ---
CONTEXT+="## Architecture Context (auto-injected by arch-aware)\n\n"

# Priority 1: Boundary rules (most actionable)
if command -v python3 >/dev/null 2>&1; then
  BOUNDARY_SECTION=$(python3 -c "
import json
try:
    with open('$ARCH_CONFIG') as f:
        data = json.load(f)
    rules = data.get('boundaryRules', [])
    deny_rules = [r for r in rules if 'cannotImport' in r]
    if deny_rules:
        print('### Boundary Rules (%d active)' % len(deny_rules))
        for r in deny_rules:
            fr = r.get('from', '?')
            targets = ', '.join(r.get('cannotImport', []))
            reason = r.get('reason', '')
            line = f'- **{fr}** CANNOT import from: {targets}'
            if reason:
                line += f' — \"{reason}\"'
            print(line)
        print()
except:
    pass
" 2>/dev/null || true)
  CONTEXT+="${BOUNDARY_SECTION}\n"
fi

# Priority 2: Critical paths
if command -v python3 >/dev/null 2>&1; then
  PATHS_SECTION=$(python3 -c "
import json
try:
    with open('$ARCH_CONFIG') as f:
        data = json.load(f)
    paths = data.get('criticalPaths', [])
    if paths:
        print('### Critical Paths')
        for p in paths:
            name = p.get('name', '?')
            mods = ' -> '.join(p.get('modules', []))
            print(f'- **{name}**: {mods}')
        print()
except:
    pass
" 2>/dev/null || true)
  CONTEXT+="${PATHS_SECTION}\n"
fi

# Priority 3: Module graph (compact)
if command -v python3 >/dev/null 2>&1; then
  GRAPH_SECTION=$(python3 -c "
import json
try:
    with open('$ARCH_CONFIG') as f:
        data = json.load(f)
    modules = data.get('modules', [])
    if modules:
        # AC-040/041: Truncate for large service counts (>10 modules)
        internal = [m for m in modules if not m.get('external', False)]
        external = [m for m in modules if m.get('external', False)]
        total = len(modules)
        if total > 10 and external:
            print('### Module Graph (%d services, %d external)' % (len(internal), len(external)))
            for m in internal:
                name = m.get('name', '?')
                deps = m.get('deps', [])
                dep_str = ', '.join(deps) if deps else '(no deps)'
                print(f'- {name} -> [{dep_str}]')
            ext_names = ', '.join(e.get('name','?') for e in external)
            print(f'  ... plus {len(external)} external services ({ext_names})')
            print('  See docs/architecture.md for full graph.')
        else:
            print('### Module Graph (%d modules)' % total)
            for m in modules:
                name = m.get('name', '?')
                deps = m.get('deps', [])
                dep_str = ', '.join(deps) if deps else '(no deps)'
                print(f'- {name} -> [{dep_str}]')
        print()
except:
    pass
" 2>/dev/null || true)
  CONTEXT+="${GRAPH_SECTION}\n"
fi

# Priority 4: Shared modules
if command -v python3 >/dev/null 2>&1; then
  SHARED=$(python3 -c "
import json
try:
    with open('$ARCH_CONFIG') as f:
        data = json.load(f)
    shared = data.get('sharedModules', [])
    if shared:
        print('**Shared modules**: ' + ', '.join(shared))
except:
    pass
" 2>/dev/null || true)
  [ -n "$SHARED" ] && CONTEXT+="${SHARED}\n"
fi

# Status line
SCAN_TIME=""
if [ -f "$LAST_SCAN" ]; then
  SCAN_TIME=$(_read_json_field "$LAST_SCAN" "timestamp")
fi
CONTEXT+="\n**Status**: Maturity: ${MATURITY} | Last scan: ${SCAN_TIME:-never} | Boundary rules: ${BOUNDARY_COUNT}\n"

# Override reminder
CONTEXT+="\n_Override: set ARCH_AWARE_SKIP=1 to disable validation for this session._\n"

# --- Cache parsed config for post-edit hook (AC-026) ---
mkdir -p "$CACHE_DIR" 2>/dev/null || true

if command -v python3 >/dev/null 2>&1; then
  python3 -c "
import json, os

try:
    with open('$ARCH_CONFIG') as f:
        config = json.load(f)

    cache = {
        'moduleMap': {},
        'pathToModule': {},
        'importMap': {},
        'boundaryRules': config.get('boundaryRules', []),
        'sharedModules': config.get('sharedModules', []),
        'maturity': '$MATURITY',
        'pluginVersion': '$PLUGIN_VERSION'
    }

    for mod in config.get('modules', []):
        name = mod.get('name', '')
        path = mod.get('path', '')
        patterns = mod.get('importPatterns', {})
        if name:
            cache['moduleMap'][name] = path
            if path:
                cache['pathToModule'][path] = name
                # Also add path with trailing slash
                cache['pathToModule'][path.rstrip('/') + '/'] = name
            cache['importMap'][name] = patterns

    with open('$SESSION_CONFIG', 'w') as f:
        json.dump(cache, f)
except Exception as e:
    # Cache failure is non-fatal
    pass
" 2>/dev/null || true
fi

# --- Output JSON (AC-027, AC-028) ---
# Use printf instead of echo -e
ESCAPED=$(printf '%b' "$CONTEXT" | sed 's/"/\\"/g' | tr '\n' '\\n' | sed 's/\\n$//')
printf '{"additionalContext": "%s"}\n' "$ESCAPED"

_log_telemetry "session-start" "invoke" "{\"maturity\":\"$MATURITY\",\"boundary_rules\":$BOUNDARY_COUNT}"

exit 0
