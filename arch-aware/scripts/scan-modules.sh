#!/bin/bash
# arch-aware: Module scanner utility
# Detects project build systems and lists all modules with dependencies
# and language-specific import patterns.
#
# Usage: bash scan-modules.sh [project-root]
# Output: JSON on stdout
#
# Addresses: AC-010 through AC-018, R03 (import matching), R10 (mixed build systems)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/compat.sh"

ROOT="${1:-.}"
cd "$ROOT" || exit 0

# --- Build system detection (returns JSON array) ---
# AC-010: Returns list, not single string
detect_project_types() {
  local types=""

  if [ -f "settings.gradle" ] || [ -f "settings.gradle.kts" ]; then
    types="${types:+$types,}\"gradle\""
  fi

  if [ -f "pom.xml" ] && grep -q "<modules>" pom.xml 2>/dev/null; then
    types="${types:+$types,}\"maven\""
  fi

  if [ -f "pnpm-workspace.yaml" ]; then
    types="${types:+$types,}\"pnpm\""
  elif [ -f "package.json" ] && grep -q '"workspaces"' package.json 2>/dev/null; then
    types="${types:+$types,}\"npm\""
  fi

  if [ -f "Cargo.toml" ] && grep -q '\[workspace\]' Cargo.toml 2>/dev/null; then
    types="${types:+$types,}\"cargo\""
  fi

  # AC-001: Docker Compose detection
  if [ -f "docker-compose.yml" ] || [ -f "docker-compose.yaml" ] || [ -f "compose.yml" ]; then
    types="${types:+$types,}\"docker-compose\""
  fi

  printf '[%s]' "${types}"
}

# --- Gradle scanner ---
# AC-011: Parse settings.gradle(.kts), extract includes, resolve deps and import patterns
scan_gradle() {
  local settings_file=""
  if [ -f "settings.gradle.kts" ]; then
    settings_file="settings.gradle.kts"
  elif [ -f "settings.gradle" ]; then
    settings_file="settings.gradle"
  else
    return
  fi

  # Extract root group from build.gradle if available
  local root_group=""
  if [ -f "build.gradle.kts" ]; then
    root_group=$(_grep_pcre '"group"\s*=\s*"([^"]+)"' "build.gradle.kts" | head -1)
    [ -z "$root_group" ] && root_group=$(_grep_pcre 'group\s*=\s*"([^"]+)"' "build.gradle.kts" | head -1)
  elif [ -f "build.gradle" ]; then
    root_group=$(_grep_pcre "group\s*=\s*['\"]([^'\"]+)['\"]" "build.gradle" | head -1)
  fi

  # Extract included modules — handles both include("name") and include 'name'
  local modules_list
  modules_list=$(_grep_pcre "include\s*\(?['\"]:([\w:.-]+)['\"]" "$settings_file")

  if [ -z "$modules_list" ]; then
    return
  fi

  local first=true
  while IFS= read -r module_name; do
    [ -z "$module_name" ] && continue

    local module_dir
    module_dir=$(printf '%s' "$module_name" | tr ':' '/')

    [ -d "$module_dir" ] || continue

    # Find build file
    local build_file=""
    if [ -f "$module_dir/build.gradle.kts" ]; then
      build_file="$module_dir/build.gradle.kts"
    elif [ -f "$module_dir/build.gradle" ]; then
      build_file="$module_dir/build.gradle"
    fi

    # Extract dependencies on sibling modules
    local deps_json="[]"
    if [ -n "$build_file" ]; then
      local deps_list
      deps_list=$(_grep_pcre "project\(['\"]:([\w:.-]+)['\"]" "$build_file")
      if [ -n "$deps_list" ]; then
        local deps_arr=""
        while IFS= read -r dep; do
          [ -z "$dep" ] && continue
          deps_arr="${deps_arr:+$deps_arr,}\"$dep\""
        done <<< "$deps_list"
        deps_json="[${deps_arr}]"
      fi
    fi

    # Build import patterns (AC-015)
    local import_patterns="{}"
    if [ -n "$root_group" ]; then
      local pkg_path
      pkg_path=$(printf '%s.%s' "$root_group" "$module_name" | tr ':' '.' | tr '-' '.')
      import_patterns="{\"java\":\"${pkg_path}\",\"kotlin\":\"${pkg_path}\"}"
    else
      # Scan for actual package declarations
      local pkg
      pkg=$(find "$module_dir" -name "*.java" -o -name "*.kt" 2>/dev/null | head -1 | xargs grep -m1 "^package " 2>/dev/null | sed 's/package //;s/;.*//' || true)
      if [ -n "$pkg" ]; then
        import_patterns="{\"java\":\"${pkg}\",\"kotlin\":\"${pkg}\"}"
      fi
    fi

    if [ "$first" = true ]; then
      first=false
    else
      printf ','
    fi

    printf '{"name":"%s","path":"%s","deps":%s,"importPatterns":%s}' \
      "$module_name" "$module_dir" "$deps_json" "$import_patterns"

  done <<< "$modules_list"
}

# --- Maven scanner ---
# AC-012: Parse pom.xml modules, resolve inter-module deps by groupId
scan_maven() {
  [ -f "pom.xml" ] || return

  local group_id
  group_id=$(grep -m1 '<groupId>' pom.xml 2>/dev/null | sed 's/.*<groupId>//;s/<\/groupId>.*//' | tr -d ' ' || true)

  local modules_list
  modules_list=$(grep '<module>' pom.xml 2>/dev/null | sed 's/.*<module>//;s/<\/module>.*//' | tr -d ' ' || true)

  [ -z "$modules_list" ] && return

  local first=true
  while IFS= read -r module_name; do
    [ -z "$module_name" ] && continue
    [ -d "$module_name" ] || continue
    [ -f "$module_name/pom.xml" ] || continue

    # Find inter-module dependencies (same groupId)
    local deps_json="[]"
    if [ -n "$group_id" ]; then
      local deps_list
      deps_list=$(perl -0777 -ne '
        while (/<dependency>(.*?)<\/dependency>/sg) {
          my $dep = $1;
          if ($dep =~ /<groupId>\s*'"$group_id"'\s*<\/groupId>/ &&
              $dep =~ /<artifactId>\s*(\S+?)\s*<\/artifactId>/) {
            print "$1\n";
          }
        }
      ' "$module_name/pom.xml" 2>/dev/null || true)

      if [ -n "$deps_list" ]; then
        local deps_arr=""
        while IFS= read -r dep; do
          [ -z "$dep" ] && continue
          deps_arr="${deps_arr:+$deps_arr,}\"$dep\""
        done <<< "$deps_list"
        deps_json="[${deps_arr}]"
      fi
    fi

    # Import patterns for Maven
    local import_patterns="{}"
    if [ -n "$group_id" ]; then
      import_patterns="{\"java\":\"${group_id}.${module_name}\",\"kotlin\":\"${group_id}.${module_name}\"}"
    fi

    if [ "$first" = true ]; then
      first=false
    else
      printf ','
    fi

    printf '{"name":"%s","path":"%s","deps":%s,"importPatterns":%s}' \
      "$module_name" "$module_name" "$deps_json" "$import_patterns"

  done <<< "$modules_list"
}

# --- npm/pnpm scanner ---
# AC-013: Handle both package.json workspaces and pnpm-workspace.yaml
scan_npm() {
  local workspace_dirs=""

  if [ -f "pnpm-workspace.yaml" ]; then
    # Parse pnpm-workspace.yaml for packages patterns
    workspace_dirs=$(_grep_pcre "^\s*-\s*['\"]?([^'\"#]+)['\"]?" "pnpm-workspace.yaml" | tr -d ' ')
  elif [ -f "package.json" ]; then
    # Parse workspaces from package.json
    if command -v node >/dev/null 2>&1; then
      workspace_dirs=$(node -e "
        const pkg = require('./package.json');
        const ws = pkg.workspaces || [];
        const flat = Array.isArray(ws) ? ws : ws.packages || [];
        flat.forEach(w => console.log(w));
      " 2>/dev/null || true)
    else
      workspace_dirs=$(_grep_pcre '"workspaces"\s*:\s*\[([^\]]+)\]' "package.json" | tr ',' '\n' | tr -d '"[] ')
    fi
  fi

  [ -z "$workspace_dirs" ] && return

  local first=true
  while IFS= read -r pattern; do
    [ -z "$pattern" ] && continue
    pattern=$(printf '%s' "$pattern" | tr -d ' ')

    # Resolve globs
    for dir in $pattern; do
      [ -d "$dir" ] || continue
      [ -f "$dir/package.json" ] || continue

      local pkg_name
      pkg_name=$(_grep_pcre '"name"\s*:\s*"([^"]+)"' "$dir/package.json" | head -1)
      [ -z "$pkg_name" ] && pkg_name=$(basename "$dir")

      # Find workspace dependencies
      local deps_json="[]"

      # Import pattern for npm: the package name itself
      local import_patterns
      import_patterns="{\"typescript\":\"${pkg_name}\",\"javascript\":\"${pkg_name}\"}"

      if [ "$first" = true ]; then
        first=false
      else
        printf ','
      fi

      printf '{"name":"%s","path":"%s","deps":%s,"importPatterns":%s}' \
        "$pkg_name" "$dir" "$deps_json" "$import_patterns"

    done
  done <<< "$workspace_dirs"
}

# --- Cargo scanner ---
# AC-014: Parse workspace members, detect path dependencies
scan_cargo() {
  [ -f "Cargo.toml" ] || return

  # Extract workspace members
  local members_list
  members_list=$(perl -0777 -ne '
    if (/\[workspace\].*?members\s*=\s*\[(.*?)\]/s) {
      my $m = $1;
      while ($m =~ /"([^"]+)"/g) {
        print "$1\n";
      }
    }
  ' Cargo.toml 2>/dev/null || true)

  [ -z "$members_list" ] && return

  local first=true
  while IFS= read -r member_pattern; do
    [ -z "$member_pattern" ] && continue

    # Resolve globs in member pattern
    for member_dir in $member_pattern; do
      [ -d "$member_dir" ] || continue
      [ -f "$member_dir/Cargo.toml" ] || continue

      local crate_name
      crate_name=$(_grep_pcre '^\s*name\s*=\s*"([^"]+)"' "$member_dir/Cargo.toml" | head -1)
      [ -z "$crate_name" ] && crate_name=$(basename "$member_dir")

      # Find path dependencies (sibling crates)
      local deps_json="[]"
      local deps_list
      deps_list=$(_grep_pcre 'path\s*=\s*"\.\./([^"]+)"' "$member_dir/Cargo.toml")
      if [ -n "$deps_list" ]; then
        local deps_arr=""
        while IFS= read -r dep_path; do
          [ -z "$dep_path" ] && continue
          local dep_name
          dep_name=$(basename "$dep_path")
          deps_arr="${deps_arr:+$deps_arr,}\"$dep_name\""
        done <<< "$deps_list"
        deps_json="[${deps_arr}]"
      fi

      # Import pattern: Rust crate name (- becomes _)
      local rust_name
      rust_name=$(printf '%s' "$crate_name" | tr '-' '_')
      local import_patterns="{\"rust\":\"${rust_name}\"}"

      if [ "$first" = true ]; then
        first=false
      else
        printf ','
      fi

      printf '{"name":"%s","path":"%s","deps":%s,"importPatterns":%s}' \
        "$crate_name" "$member_dir" "$deps_json" "$import_patterns"

    done
  done <<< "$members_list"
}

# --- Docker Compose scanner ---
# AC-001 through AC-013: Parse docker-compose services as modules
scan_docker_compose() {
  # Verify compose file exists (detection already confirmed in detect_project_types)
  if [ ! -f "docker-compose.yml" ] && [ ! -f "docker-compose.yaml" ] && [ ! -f "compose.yml" ]; then
    return
  fi

  if ! command -v python3 >/dev/null 2>&1; then
    printf '{"name":"_error","path":"","deps":[],"importPatterns":{},"external":true}' >&2
    return
  fi

  # Use python3 for reliable YAML parsing
  # AC-010: Try PyYAML first, fall back to regex
  python3 << 'COMPOSE_PARSER'
import json, sys, os, re

compose_file = None
for f in ["docker-compose.yml", "docker-compose.yaml", "compose.yml"]:
    if os.path.isfile(f):
        compose_file = f
        break

if not compose_file:
    sys.exit(0)

data = None

# --- Strategy 1: PyYAML (AC-010 primary) ---
try:
    import yaml
    with open(compose_file) as fh:
        data = yaml.safe_load(fh)
except ImportError:
    # PyYAML not available — use fallback
    print("[WARN] PyYAML not available, using fallback parser. Install PyYAML for full YAML support.", file=sys.stderr)
except Exception as e:
    print(f"[WARN] Failed to parse {compose_file} with PyYAML: {e}", file=sys.stderr)

# --- Strategy 2: Regex fallback (AC-010 fallback, AC-011) ---
if data is None:
    try:
        with open(compose_file) as fh:
            content = fh.read()

        data = {"services": {}}
        lines = content.split("\n")
        current_service = None
        in_services = False
        in_depends = False
        in_environment = False
        in_build = False
        indent_level = 0

        for line in lines:
            stripped = line.lstrip()

            # AC-012: Skip commented-out services
            if stripped.startswith("#"):
                continue

            # Detect services: block
            if line == "services:" or stripped == "services:":
                in_services = True
                continue

            if not in_services:
                continue

            # Detect top-level keys that end services block
            if line and not line[0].isspace() and line[0] != "#":
                in_services = False
                continue

            # Detect service name (2-space indent under services)
            indent = len(line) - len(line.lstrip())
            if indent == 2 and stripped.endswith(":") and not stripped.startswith("-") and not stripped.startswith("#"):
                svc_name = stripped.rstrip(":")
                current_service = svc_name
                data["services"][svc_name] = {}
                in_depends = False
                in_environment = False
                in_build = False
                indent_level = 2
                continue

            if current_service is None:
                continue

            svc = data["services"][current_service]

            # Parse build context
            if indent == 4 and stripped.startswith("build:"):
                rest = stripped[len("build:"):].strip()
                if rest:
                    svc["build"] = rest
                else:
                    in_build = True
                    svc["build"] = {}
                in_depends = False
                in_environment = False
                continue

            if in_build and indent == 6:
                if stripped.startswith("context:"):
                    ctx = stripped[len("context:"):].strip()
                    if isinstance(svc.get("build"), dict):
                        svc["build"]["context"] = ctx
                    else:
                        svc["build"] = {"context": ctx}
                continue

            # Parse depends_on
            if indent == 4 and stripped.startswith("depends_on:"):
                in_depends = True
                in_environment = False
                in_build = False
                svc.setdefault("depends_on", [])
                continue

            if in_depends and indent >= 6:
                if stripped.startswith("- "):
                    dep = stripped[2:].strip()
                    svc.setdefault("depends_on", []).append(dep)
                elif stripped.endswith(":") and not stripped.startswith("-"):
                    # Map form: service_name:
                    dep = stripped.rstrip(":")
                    svc.setdefault("depends_on", []).append(dep)
                continue

            # Parse environment
            if indent == 4 and stripped.startswith("environment:"):
                in_environment = True
                in_depends = False
                in_build = False
                svc.setdefault("environment", [])
                continue

            if in_environment and indent >= 6:
                if stripped.startswith("- "):
                    svc.setdefault("environment", []).append(stripped[2:].strip())
                elif ":" in stripped and not stripped.startswith("-"):
                    key_val = stripped.strip()
                    svc.setdefault("environment", []).append(key_val.replace(": ", "=", 1))
                continue

            # Reset sub-block state on new 4-indent key
            if indent == 4 and stripped.endswith(":"):
                in_depends = False
                in_environment = False
                in_build = False

    except Exception as e:
        print(f"[WARN] Fallback parser failed: {e}", file=sys.stderr)
        sys.exit(0)

# --- Process parsed data ---
services = data.get("services", {})
if not services:
    sys.exit(0)

all_names = set(services.keys())
modules = []

for name, svc in services.items():
    build = svc.get("build")

    # Resolve build context path (AC-003)
    path = ""
    if build is not None:
        if isinstance(build, str):
            path = build
        elif isinstance(build, dict):
            path = build.get("context", ".")
        else:
            path = "."

    # Extract depends_on (AC-005, AC-011)
    depends = svc.get("depends_on", [])
    if isinstance(depends, dict):
        depends = list(depends.keys())
    elif isinstance(depends, list):
        # Could be list of strings or list of dicts
        clean_deps = []
        for d in depends:
            if isinstance(d, str):
                clean_deps.append(d)
            elif isinstance(d, dict):
                clean_deps.extend(d.keys())
        depends = clean_deps

    # AC-006: Environment variable dependency extraction
    env = svc.get("environment", {})
    if isinstance(env, list):
        env_dict = {}
        for e in env:
            if isinstance(e, str) and "=" in e:
                k, v = e.split("=", 1)
                env_dict[k] = v
        env = env_dict
    elif not isinstance(env, dict):
        env = {}

    for val in env.values():
        val_str = str(val)
        for other in all_names:
            if other != name and other in val_str:
                if other not in depends:
                    depends.append(other)

    # AC-004: External service detection
    if build is None:
        mod = {
            "name": name,
            "path": "",
            "deps": depends,
            "importPatterns": {},
            "external": True
        }
        modules.append(mod)
        continue

    # AC-007: Import patterns for microservices (HTTP hostname)
    import_patterns = {
        "http": f"http://{name}:",
        "hostname": name
    }

    mod = {
        "name": name,
        "path": path,
        "deps": depends,
        "importPatterns": import_patterns
    }

    # AC-009: Sibling repo detection
    if path.startswith(".."):
        mod["source"] = "sibling-repo"

    modules.append(mod)

# Output JSON fragments (one per line, comma-separated by caller)
first = True
for m in modules:
    if not first:
        print(",", end="")
    print(json.dumps(m, separators=(",", ":")), end="")
    first = False

COMPOSE_PARSER
}

# --- Sync repos discovery (AC-013) ---
scan_sync_repos() {
  [ -f "sync_repos.sh" ] || return

  # Parse repo paths from sync_repos.sh
  local repos
  repos=$(_grep_pcre '"(\.\./[^"]+)"' "sync_repos.sh")
  [ -z "$repos" ] && return

  # Output any repos not already discovered by docker-compose scanner
  # This is supplementary — just records their existence
  while IFS= read -r repo_path; do
    [ -z "$repo_path" ] && continue
    [ -d "$repo_path" ] || continue
    # The compose scanner already picks these up via build contexts
    # This function exists for future use (discovering repos not in compose)
  done <<< "$repos"
}

# --- Main ---
PROJECT_TYPES=$(detect_project_types)

# Start JSON output
printf '{"projectTypes":%s,"modules":[' "$PROJECT_TYPES"

FIRST_MODULE=true

# Scan each detected build system (AC-017: mixed build systems)
if printf '%s' "$PROJECT_TYPES" | grep -q '"gradle"'; then
  if [ "$FIRST_MODULE" = false ]; then printf ','; fi
  scan_gradle && FIRST_MODULE=false
fi

if printf '%s' "$PROJECT_TYPES" | grep -q '"maven"'; then
  if [ "$FIRST_MODULE" = false ]; then printf ','; fi
  scan_maven && FIRST_MODULE=false
fi

if printf '%s' "$PROJECT_TYPES" | grep -q '"npm"\|"pnpm"'; then
  if [ "$FIRST_MODULE" = false ]; then printf ','; fi
  scan_npm && FIRST_MODULE=false
fi

if printf '%s' "$PROJECT_TYPES" | grep -q '"cargo"'; then
  if [ "$FIRST_MODULE" = false ]; then printf ','; fi
  scan_cargo && FIRST_MODULE=false
fi

# AC-001, AC-008: Docker Compose scanning (mixed build systems supported)
if printf '%s' "$PROJECT_TYPES" | grep -q '"docker-compose"'; then
  if [ "$FIRST_MODULE" = false ]; then printf ','; fi
  scan_docker_compose && FIRST_MODULE=false
fi

printf ']}\n'
