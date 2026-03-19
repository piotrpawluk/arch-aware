#!/bin/bash
# arch-aware: Platform compatibility layer
# Provides POSIX-portable wrappers for GNU-specific commands.
# All hooks and scripts source this file.
#
# Addresses: R01 (macOS incompat), R02 (JSON fragility), R14 (shell injection)

# --- PCRE grep replacement ---
# Usage: _grep_pcre 'pattern' file [file...]
# Replaces: grep -oP 'pattern' file
_grep_pcre() {
  local pattern="$1"
  shift
  if grep -P '' /dev/null 2>/dev/null; then
    grep -oP "$pattern" "$@" 2>/dev/null || true
  else
    perl -nle "print \$1 if /$pattern/" "$@" 2>/dev/null || true
  fi
}

# --- File modification time (epoch seconds) ---
# Usage: _stat_mtime file
# Replaces: stat -c %Y file (GNU) / stat -f %m file (BSD)
_stat_mtime() {
  local file="$1"
  if stat -c %Y "$file" 2>/dev/null; then
    return 0
  elif stat -f %m "$file" 2>/dev/null; then
    return 0
  else
    perl -e 'print((stat(shift))[9])' "$file" 2>/dev/null || printf '0'
  fi
}

# --- Current epoch seconds ---
# Usage: _now_epoch
_now_epoch() {
  date +%s 2>/dev/null || perl -e 'print time' 2>/dev/null || printf '0'
}

# --- ISO date to epoch ---
# Usage: _date_epoch "2026-03-19T10:00:00Z"
# Replaces: date -d "$str" +%s
_date_epoch() {
  local datestr="$1"
  if date -d "$datestr" +%s 2>/dev/null; then
    return 0
  else
    perl -e '
      use POSIX qw(mktime);
      my $s = shift;
      if ($s =~ /(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}):(\d{2}))?/) {
        my $t = mktime($6||0, $5||0, $4||0, $3, $2-1, $1-1900);
        print $t if defined $t;
      } else {
        print "0";
      }
    ' "$datestr" 2>/dev/null || printf '0'
  fi
}

# --- JSON string escaping ---
# Usage: _json_escape "string with \"quotes\" and newlines"
_json_escape() {
  local str="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c "import json,sys; print(json.dumps(sys.argv[1]))" "$str" 2>/dev/null
  else
    # Fallback: basic escaping via printf + sed
    printf '%s' "$str" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/\\t/g' | tr '\n' ' '
    printf '\n'
  fi
}

# --- Build JSON object from key-value pairs ---
# Usage: _json_build key1 val1 key2 val2 ...
# Values are treated as raw JSON (wrap strings in quotes yourself)
_json_build() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c "
import json, sys
args = sys.argv[1:]
obj = {}
i = 0
while i < len(args) - 1:
    key = args[i]
    val = args[i+1]
    try:
        obj[key] = json.loads(val)
    except (json.JSONDecodeError, ValueError):
        obj[key] = val
    i += 2
print(json.dumps(obj))
" "$@" 2>/dev/null
  else
    # Fallback: manual construction
    local result="{"
    local first=true
    while [ $# -ge 2 ]; do
      if [ "$first" = true ]; then
        first=false
      else
        result+=","
      fi
      result+="\"$1\":$2"
      shift 2
    done
    result+="}"
    printf '%s\n' "$result"
  fi
}

# --- Read a field from a JSON file ---
# Usage: _read_json_field file "fieldname"
# Returns the value of a top-level string field. Simple — not a full parser.
_read_json_field() {
  local file="$1"
  local field="$2"
  _grep_pcre "\"${field}\"\\s*:\\s*\"([^\"]+)\"" "$file" | head -1
}

# --- Read a nested field from JSON ---
# Usage: _read_json_nested file "parent" "child"
# Returns the value of a nested string field.
_read_json_nested() {
  local file="$1"
  local parent="$2"
  local child="$3"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c "
import json, sys
try:
    with open(sys.argv[1]) as f:
        data = json.load(f)
    val = data
    for key in sys.argv[2:]:
        val = val[key]
    if isinstance(val, str):
        print(val)
    else:
        print(json.dumps(val))
except (KeyError, TypeError, FileNotFoundError, json.JSONDecodeError):
    pass
" "$file" "$parent" "$child" 2>/dev/null
  else
    # No python3 — skip nested reads gracefully
    return 1
  fi
}

# --- Append to telemetry log ---
# Usage: _log_telemetry "hook_name" "event_type" "detail_json"
# Writes to .arch-aware/telemetry.jsonl (append-only, local-only)
_log_telemetry() {
  local hook="$1"
  local event="$2"
  local detail="${3:-{}}"
  local telemetry_file=".arch-aware/telemetry.jsonl"

  # Skip if no .arch-aware directory
  [ -d ".arch-aware" ] || return 0

  local ts
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date +"%Y-%m-%dT%H:%M:%S" 2>/dev/null || printf "unknown")

  if command -v python3 >/dev/null 2>&1; then
    python3 -c "
import json, sys
entry = {'ts': sys.argv[1], 'hook': sys.argv[2], 'event': sys.argv[3]}
try:
    entry['detail'] = json.loads(sys.argv[4])
except (json.JSONDecodeError, ValueError):
    entry['detail'] = {'raw': sys.argv[4]}
print(json.dumps(entry))
" "$ts" "$hook" "$event" "$detail" >> "$telemetry_file" 2>/dev/null
  else
    printf '{"ts":"%s","hook":"%s","event":"%s"}\n' "$ts" "$hook" "$event" >> "$telemetry_file" 2>/dev/null
  fi

  # Rotate if >1MB
  local size
  size=$(wc -c < "$telemetry_file" 2>/dev/null || printf '0')
  if [ "${size:-0}" -gt 1048576 ]; then
    mv "$telemetry_file" "${telemetry_file}.1" 2>/dev/null || true
  fi
}

# --- Resolve PLUGIN_ROOT ---
# Usage: source at top of each script after sourcing compat.sh
# Sets PLUGIN_ROOT to the arch-aware plugin directory
_resolve_plugin_root() {
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[1]:-$0}")" && pwd)"
  # Scripts are in hooks/ or scripts/ — plugin root is one level up
  export PLUGIN_ROOT
  PLUGIN_ROOT="$(cd "$script_dir/.." && pwd)"
}
