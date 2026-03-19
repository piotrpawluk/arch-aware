#!/bin/bash
# arch-aware: PostToolUse hook (matcher: Edit|MultiEdit|Write)
# Runs after every file edit to check for architecture violations.
# Reads tool input from stdin as JSON.

set -euo pipefail

INPUT=$(cat)

# Extract file path from tool input (handles both Edit and Write tool schemas)
FILE_PATH=$(echo "$INPUT" | grep -oP '"(?:file_path|path)"\s*:\s*"\K[^"]+' | head -1)

if [ -z "$FILE_PATH" ]; then
  exit 0  # No file path found, skip silently
fi

# Only check source files, not configs or docs
case "$FILE_PATH" in
  *.java|*.kt|*.ts|*.tsx|*.js|*.jsx|*.rs|*.go|*.py)
    ;;
  *)
    exit 0  # Not a source file, skip
    ;;
esac

ARCH_CONFIG=".arch-aware/config.json"
ADD_CONFIG=".add/config.json"

# If no arch config, skip (plugin not initialized)
if [ ! -f "$ARCH_CONFIG" ]; then
  exit 0
fi

# Determine maturity level for enforcement scaling
MATURITY="alpha"
if [ -f "$ADD_CONFIG" ]; then
  MATURITY=$(grep -oP '"maturity"\s*:\s*"\K[^"]+' "$ADD_CONFIG" 2>/dev/null || echo "alpha")
fi

# Detect which module the edited file belongs to
# Strategy: find the nearest build file walking up from the file
MODULE=""
DIR=$(dirname "$FILE_PATH")
while [ "$DIR" != "." ] && [ "$DIR" != "/" ]; do
  if [ -f "$DIR/build.gradle" ] || [ -f "$DIR/build.gradle.kts" ] || \
     [ -f "$DIR/pom.xml" ] || [ -f "$DIR/package.json" ] || \
     [ -f "$DIR/Cargo.toml" ] || [ -f "$DIR/go.mod" ]; then
    MODULE=$(basename "$DIR")
    break
  fi
  DIR=$(dirname "$DIR")
done

if [ -z "$MODULE" ]; then
  exit 0  # Could not determine module, skip
fi

VIOLATIONS=""

# Check 1: Cross-module imports against boundary rules
# Extract boundary rules for this module
FORBIDDEN=$(grep -A1 "\"from\".*\"$MODULE\"" "$ARCH_CONFIG" 2>/dev/null | \
  grep -oP '"cannotImport"\s*:\s*\[\K[^\]]+' | tr -d '"' | tr ',' '\n' | tr -d ' ')

if [ -n "$FORBIDDEN" ]; then
  for BANNED_MODULE in $FORBIDDEN; do
    # Check for imports from the banned module (language-agnostic grep)
    FOUND=$(grep -n "import.*${BANNED_MODULE}" "$FILE_PATH" 2>/dev/null | head -3)
    if [ -n "$FOUND" ]; then
      VIOLATIONS+="⚠️ BOUNDARY VIOLATION in $MODULE: imports from '$BANNED_MODULE' (forbidden)\n"
      VIOLATIONS+="   $FOUND\n"
    fi
  done
fi

# Check 2: Detect potential circular dependency introduction
# Look for imports from modules that depend on this module
DEPENDENTS=$(grep -B1 "\"$MODULE\"" "$ARCH_CONFIG" 2>/dev/null | \
  grep -oP '"from"\s*:\s*"\K[^"]+' || true)

if [ -n "$DEPENDENTS" ]; then
  for DEP in $DEPENDENTS; do
    REVERSE_IMPORT=$(grep -l "import.*${DEP}" "$FILE_PATH" 2>/dev/null || true)
    if [ -n "$REVERSE_IMPORT" ]; then
      VIOLATIONS+="🔴 POTENTIAL CIRCULAR DEPENDENCY: $MODULE imports from $DEP, but $DEP depends on $MODULE\n"
    fi
  done
fi

# Check 3: Shared contract modification detection
SHARED_MODULES=$(grep -oP '"sharedModules"\s*:\s*\[\K[^\]]+' "$ARCH_CONFIG" 2>/dev/null | tr -d '"' | tr ',' '\n' | tr -d ' ')
for SHARED in $SHARED_MODULES; do
  if [ "$MODULE" = "$SHARED" ]; then
    # This file is in a shared module — flag if it modifies a public contract
    if grep -qP '(public\s+interface|public\s+abstract\s+class|public\s+record|export\s+interface|export\s+type|pub\s+trait|pub\s+struct)' "$FILE_PATH" 2>/dev/null; then
      VIOLATIONS+="📋 SHARED CONTRACT MODIFIED: $FILE_PATH in shared module '$MODULE'\n"
      VIOLATIONS+="   Consumers in other modules may need updating.\n"
    fi
  fi
done

# Output violations based on maturity
if [ -n "$VIOLATIONS" ]; then
  case "$MATURITY" in
    poc)
      echo -e "ℹ️ Architecture notes (advisory at POC maturity):\n$VIOLATIONS"
      ;;
    alpha)
      echo -e "⚠️ Architecture warnings:\n$VIOLATIONS"
      ;;
    beta|ga)
      echo -e "🔴 Architecture violations detected (enforcement active at $MATURITY maturity):\n$VIOLATIONS"
      echo "Review and fix before proceeding. Run /arch-aware:impact $FILE_PATH for full analysis."
      ;;
  esac
fi

exit 0
