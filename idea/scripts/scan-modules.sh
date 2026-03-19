#!/bin/bash
# arch-aware: Module scanner utility
# Detects project type and lists all modules with their dependencies.
# Used by hooks and skills. Output is JSON.
#
# Usage: bash scan-modules.sh [project-root]

set -euo pipefail

ROOT="${1:-.}"
cd "$ROOT"

detect_project_type() {
  if [ -f "settings.gradle" ] || [ -f "settings.gradle.kts" ]; then
    echo "gradle"
  elif [ -f "pom.xml" ] && grep -q "<modules>" pom.xml 2>/dev/null; then
    echo "maven"
  elif [ -f "package.json" ] && grep -q '"workspaces"' package.json 2>/dev/null; then
    echo "npm"
  elif [ -f "pnpm-workspace.yaml" ]; then
    echo "pnpm"
  elif [ -f "Cargo.toml" ] && grep -q '\[workspace\]' Cargo.toml 2>/dev/null; then
    echo "cargo"
  elif [ -f "go.work" ]; then
    echo "go-work"
  elif find . -maxdepth 3 -name "go.mod" 2>/dev/null | head -2 | wc -l | grep -q "^[2-9]"; then
    echo "go-multi"
  elif [ -f "nx.json" ]; then
    echo "nx"
  elif [ -f "turbo.json" ]; then
    echo "turbo"
  elif [ -f "lerna.json" ]; then
    echo "lerna"
  else
    echo "unknown"
  fi
}

scan_gradle() {
  local SETTINGS=""
  if [ -f "settings.gradle.kts" ]; then
    SETTINGS="settings.gradle.kts"
  elif [ -f "settings.gradle" ]; then
    SETTINGS="settings.gradle"
  fi

  # Extract included modules
  grep -oP "include\s*\(?['\"]:\K[^'\"]+|include\s*\(?['\"]:\K[^'\"]+(?=['\"])" "$SETTINGS" 2>/dev/null | \
    sort -u | while read -r MODULE; do
      MODULE_DIR=$(echo "$MODULE" | tr ':' '/')
      if [ -d "$MODULE_DIR" ]; then
        # Find dependencies on sibling modules
        BUILD_FILE=""
        if [ -f "$MODULE_DIR/build.gradle.kts" ]; then
          BUILD_FILE="$MODULE_DIR/build.gradle.kts"
        elif [ -f "$MODULE_DIR/build.gradle" ]; then
          BUILD_FILE="$MODULE_DIR/build.gradle"
        fi

        DEPS=""
        if [ -n "$BUILD_FILE" ]; then
          DEPS=$(grep -oP "project\(['\"]:\K[^'\"]+(?=['\"])" "$BUILD_FILE" 2>/dev/null | \
            sort -u | tr '\n' ',' | sed 's/,$//')
        fi

        echo "{\"name\":\"$MODULE\",\"path\":\"$MODULE_DIR\",\"deps\":[$(echo "$DEPS" | sed 's/[^,]*/"&"/g')]}"
      fi
    done
}

scan_maven() {
  grep -oP '<module>\K[^<]+' pom.xml 2>/dev/null | \
    sort -u | while read -r MODULE; do
      if [ -d "$MODULE" ] && [ -f "$MODULE/pom.xml" ]; then
        GROUP_ID=$(grep -oP '<groupId>\K[^<]+' pom.xml 2>/dev/null | head -1)
        DEPS=$(grep -A3 "<groupId>$GROUP_ID</groupId>" "$MODULE/pom.xml" 2>/dev/null | \
          grep -oP '<artifactId>\K[^<]+' | sort -u | tr '\n' ',' | sed 's/,$//')
        echo "{\"name\":\"$MODULE\",\"path\":\"$MODULE\",\"deps\":[$(echo "$DEPS" | sed 's/[^,]*/"&"/g')]}"
      fi
    done
}

scan_npm() {
  # Use node to parse workspaces if available, fallback to grep
  if command -v node &>/dev/null; then
    node -e "
      const pkg = require('./package.json');
      const ws = pkg.workspaces || [];
      const flat = Array.isArray(ws) ? ws : ws.packages || [];
      flat.forEach(w => console.log(w));
    " 2>/dev/null
  else
    grep -oP '"workspaces"\s*:\s*\[\K[^\]]+' package.json 2>/dev/null | \
      tr ',' '\n' | tr -d '"[] ' 
  fi | while read -r PATTERN; do
    # Resolve globs
    for DIR in $PATTERN; do
      if [ -d "$DIR" ] && [ -f "$DIR/package.json" ]; then
        MODULE=$(basename "$DIR")
        DEPS=$(grep -oP '"@[^"]+/[^"]+"|"[^"@][^"]*"' "$DIR/package.json" 2>/dev/null | head -20 | tr '\n' ',' | sed 's/,$//')
        echo "{\"name\":\"$MODULE\",\"path\":\"$DIR\",\"deps\":[$DEPS]}"
      fi
    done
  done
}

# Main
PROJECT_TYPE=$(detect_project_type)
echo "{\"projectType\":\"$PROJECT_TYPE\",\"modules\":["

case "$PROJECT_TYPE" in
  gradle) scan_gradle ;;
  maven) scan_maven ;;
  npm|pnpm) scan_npm ;;
  *) echo "\"detection not implemented for $PROJECT_TYPE\"" ;;
esac | paste -sd ',' -

echo "]}"
