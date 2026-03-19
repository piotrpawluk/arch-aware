#!/bin/bash
# arch-aware: PostToolUse hook (matcher: Edit|MultiEdit|Write)
# Validates every source file edit against architecture boundary rules.
# Uses cached config for <300ms execution.
#
# Input: Tool invocation JSON on stdin
# Output: Violation messages on stdout (or empty)
# Exit code: Always 0 (hooks must never crash Claude Code)
#
# Addresses: AC-030 through AC-049, D07 (text prefixes), R03/R11/R12/R14

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "${PLUGIN_ROOT}/scripts/compat.sh"

SESSION_CONFIG=".arch-aware/.cache/session-config"
LAST_VIOLATION=".arch-aware/.last-violation"

# Ensure we always exit 0 (AC-006)
trap 'exit 0' ERR

# --- Check ARCH_AWARE_SKIP (AC-032) ---
if [ "${ARCH_AWARE_SKIP:-0}" = "1" ]; then
  _log_telemetry "post-edit" "skip" '{"reason":"ARCH_AWARE_SKIP"}'
  exit 0
fi

# --- Read stdin (AC-030) ---
INPUT=$(cat)

# Extract file path from tool input
FILE_PATH=$(_grep_pcre '"(?:file_path|path)"\s*:\s*"([^"]+)"' <<< "$INPUT" | head -1)

if [ -z "$FILE_PATH" ]; then
  exit 0
fi

# --- Extension filter (AC-031, AC-020) ---
case "$FILE_PATH" in
  *.java|*.kt|*.ts|*.tsx|*.js|*.jsx|*.rs|*.go|*.py) ;;
  *.lua|*.conf|*.yaml|*.yml) ;;  # AC-020: API gateway and config files
  *) exit 0 ;;
esac

# --- Check config exists ---
if [ ! -f "$SESSION_CONFIG" ]; then
  exit 0
fi

# --- Path validation (AC-041) ---
case "$FILE_PATH" in
  ../*|*/../*) exit 0 ;;
esac

# --- Check python3 availability ---
if ! command -v python3 >/dev/null 2>&1; then
  if [ ! -f "$LAST_VIOLATION" ]; then
    printf '[WARN] arch-aware: python3 not available. Import validation disabled.\n'
    printf '  Install python3 for full boundary enforcement.\n'
    touch "$LAST_VIOLATION" 2>/dev/null || true
  fi
  exit 0
fi

# --- Export variables for python3 subprocess ---
export _AA_FILE_PATH="$FILE_PATH"
export _AA_LAST_VIOLATION="$LAST_VIOLATION"
export _AA_SESSION_CONFIG="$SESSION_CONFIG"

# --- All validation in a single python3 invocation for performance ---
RESULT=$(python3 << 'PYTHON_VALIDATE'
import json, sys, os, re

file_path = os.environ.get("_AA_FILE_PATH", "")
last_violation_file = os.environ.get("_AA_LAST_VIOLATION", "")
session_config_file = os.environ.get("_AA_SESSION_CONFIG", "")

if not file_path or not session_config_file:
    sys.exit(0)

try:
    with open(session_config_file) as f:
        config = json.load(f)
except (FileNotFoundError, json.JSONDecodeError):
    sys.exit(0)

maturity = config.get("maturity", "alpha")
module_map = config.get("moduleMap", {})
path_to_module = config.get("pathToModule", {})
import_map = config.get("importMap", {})
boundary_rules = config.get("boundaryRules", [])
shared_modules = config.get("sharedModules", [])

# Severity prefix by maturity (AC-038, D07 — text only, no emoji)
severity = {"poc": "[INFO]", "alpha": "[WARN]", "beta": "[BLOCK]",
            "ga": "[BLOCK] (strict)"}.get(maturity, "[WARN]")

# Determine module from path (AC-034 — longest prefix match)
current_module = None
for pfx, mod in sorted(path_to_module.items(), key=lambda x: -len(x[0])):
    if file_path.startswith(pfx):
        current_module = mod
        break
if not current_module:
    sys.exit(0)

# Read file
try:
    with open(file_path, "r", errors="replace") as f:
        lines = f.readlines()
except FileNotFoundError:
    sys.exit(0)

# Per-file disable (AC-112)
for line in lines[:10]:
    if "arch-aware:disable" in line:
        sys.exit(0)

# Dedup state (AC-037)
seen = set()
if os.path.exists(last_violation_file):
    try:
        with open(last_violation_file) as f:
            seen = {ln.strip() for ln in f if ln.strip()}
    except Exception:
        pass

# Language detection
ext = os.path.splitext(file_path)[1].lower()
file_lang = {
    ".java": "java", ".kt": "kotlin",
    ".ts": "typescript", ".tsx": "typescript",
    ".js": "javascript", ".jsx": "javascript",
    ".rs": "rust", ".go": "go", ".py": "python",
    ".lua": "lua", ".conf": "conf", ".yaml": "yaml", ".yml": "yaml"
}.get(ext, "")

violations = []
new_keys = []

def is_import_line(s):
    """Check if a line is an import/require/use statement."""
    return (s.startswith("import ") or s.startswith("from ") or
            "require(" in s or s.startswith("use ") or "extern crate" in s)

# --- Check 1: Boundary violations (AC-035, AC-040) ---
for rule in boundary_rules:
    rule_from = rule.get("from", "")
    cannot_import = rule.get("cannotImport", [])
    reason = rule.get("reason", "boundary rule")
    exceptions = rule.get("exceptions", [])

    if rule_from != "*" and rule_from != current_module:
        continue

    for banned in cannot_import:
        # Language-specific import pattern (AC-035, R03)
        patterns = import_map.get(banned, {})

        # AC-021: Detect matching mode — HTTP-hostname vs source-level import
        http_pattern = patterns.get("http", "") or patterns.get("hostname", "")
        is_microservice = bool(http_pattern)

        if is_microservice:
            # AC-022, AC-023: HTTP-hostname matching for docker-compose services
            match_targets = [t for t in [patterns.get("http", ""), patterns.get("hostname", "")] if t]
        else:
            # Source-level import matching (existing behavior, AC-024)
            import_pat = patterns.get(file_lang, "") or banned
            match_targets = [import_pat]

        for ln_num, ln in enumerate(lines, 1):
            if "arch-aware:allow" in ln:  # AC-111, AC-025
                continue

            # Check if any match target is in the line
            matched = any(t in ln for t in match_targets)
            if not matched:
                continue

            # AC-021: In microservice mode, match anywhere (HTTP calls, proxy_pass, env refs)
            # In import mode, require import statement
            if not is_microservice and not is_import_line(ln.strip()):
                continue

            # Config-level exceptions (AC-113)
            if any(e.get("file") == file_path for e in exceptions):
                continue
            dk = f"{file_path}:{banned}:{rule_from}"
            if dk in seen:  # AC-026
                continue
            new_keys.append(dk)

            fix_msg = ("Remove the HTTP reference. Route through the API gateway or an authorized intermediary."
                       if is_microservice else
                       "Remove the import. Extract shared functionality to a shared module.")

            violations.append(
                f"{severity} BOUNDARY: {current_module} cannot import from {banned}\n"
                f"  File: {file_path}:{ln_num}\n"
                f"  Rule: \"{reason}\"\n"
                f"  Fix: {fix_msg}"
            )
            break  # One per banned module per file

# --- Check 2: Shared contract modification (AC-042) ---
if current_module in shared_modules:
    contract_pats = [
        r"public\s+interface\b", r"public\s+abstract\s+class\b",
        r"public\s+record\b", r"export\s+interface\b",
        r"export\s+type\b", r"pub\s+trait\b", r"pub\s+struct\b",
    ]
    for ln_num, ln in enumerate(lines, 1):
        matched = any(re.search(p, ln) for p in contract_pats)
        if matched:
            consumers = [m for m in module_map if m != current_module]
            cs = ", ".join(consumers[:5])
            if len(consumers) > 5:
                cs += f" (+{len(consumers)-5} more)"
            dk = f"{file_path}:shared-contract"
            if dk not in seen:
                new_keys.append(dk)
                violations.append(
                    f"[INFO] SHARED CONTRACT CHANGED: {file_path}\n"
                    f"  Module: {current_module} (shared)\n"
                    f"  Consumed by: {cs}\n"
                    f"  If removing/renaming, update all consumers. Adding with defaults is safe."
                )
            break

# Output (AC-039)
for v in violations:
    print(v)
    print()

# Update dedup state (AC-037)
if new_keys:
    try:
        with open(last_violation_file, "a") as f:
            for k in new_keys:
                f.write(k + "\n")
    except Exception:
        pass

PYTHON_VALIDATE
) 2>/dev/null || true

if [ -n "$RESULT" ]; then
  printf '%s\n' "$RESULT"
  _log_telemetry "post-edit" "violation" "{\"file\":\"$FILE_PATH\"}" 2>/dev/null || true
fi

exit 0
