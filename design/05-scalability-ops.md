# Scalability & Operations Analysis: arch-aware Plugin

**Analyst**: Scalability & Operations Engineer
**Date**: 2026-03-19
**Subject**: Comprehensive scalability, operational readiness, and lifecycle analysis
**Plugin version reviewed**: 0.1.0 (pre-release)

---

## 1. Scale Scenarios

### 1.1 Small Project: 3-5 Modules, 1 Developer

**Profile**: Solo developer or small team. Cargo workspace with 4 crates, or npm monorepo with 3 packages. Typical of Persona D (Aisha) from the product analysis.

| Dimension | Expected Behavior |
|-----------|-------------------|
| **Hook latency (PostToolUse)** | 30-50ms per edit. Process spawn (~10ms), two config file reads (~5ms), directory walk 2-3 levels (~5ms), 2-3 grep passes over source file (~10ms). Imperceptible to the user. |
| **Scan time** | Under 1 second. 3-5 modules, each requiring one build file read and one grep for dependencies. JSON output is a few hundred bytes. |
| **Config complexity** | Minimal. 1-3 boundary rules, 0-1 shared modules, 0-1 critical paths. Config.json is under 40 lines. The user can read and hand-edit it comfortably. |
| **Context size** | Architecture document fits well within 80 lines. The `head -80` truncation in `session-start.sh` captures the entire module table, dependency graph, and boundary rules. Context window consumption: approximately 1,500-2,500 characters, less than 1% of Claude's context budget. |
| **Failure modes** | Unlikely to encounter performance issues. Main risk is false negatives from naive import matching (the module name may not appear literally in import statements for Rust `use` or Go import paths). Stale architecture is self-evident because the developer is the sole author. |

**Verdict**: arch-aware is well-suited for this scale. The overhead is negligible and the configuration burden is minimal. The primary risk is not scale but correctness of the grep-based import matching.

### 1.2 Medium Project: 10-20 Modules, 5-10 Developers, Mixed Languages

**Profile**: Platform team with a Gradle monorepo (12 modules) or pnpm workspace (15 packages). Typical of Personas A and B (Marco, Priya).

| Dimension | Expected Behavior |
|-----------|-------------------|
| **Hook latency (PostToolUse)** | 50-150ms per edit. Config.json is larger (100-200 lines), requiring more grep work to extract boundary rules. The forbidden-module iteration loop may run 5-10 times. Directory walk depth averages 4-5 levels. Still acceptable. |
| **Scan time** | 2-5 seconds. Each module requires reading a build file and grepping for dependencies. For 20 modules with 3-5 dependencies each, that is 60-100 grep invocations. The `paste -sd ','` JSON construction handles this volume without issue. |
| **Config complexity** | Moderate. 5-15 boundary rules, 2-3 shared modules, 2-5 critical paths. Config.json reaches 80-150 lines. Still manageable by hand, but errors become more likely (missing commas, typos in module names). No config validation means silent breakage. |
| **Context size** | Architecture document for 15 modules: module table alone is 15+ lines, dependency graph is 20-30 lines, boundary rules 10-20 lines. Total: 60-80 lines before reaching shared contracts and critical paths. The `head -80` truncation is on the boundary -- critical paths and shared contract details may be truncated. Context window consumption: approximately 3,000-5,000 characters, roughly 1-2% of context budget. |
| **Failure modes** | (1) Mixed-language project where Gradle backend and npm frontend coexist: `detect_project_type()` returns only one type, so frontend modules are invisible. (2) Boundary rules accumulate faster than anyone reviews them; stale rules cause false positives. (3) Multiple developers means concurrent sessions; no file locking on config writes during `/scan`. (4) The 80-line truncation starts losing information. |

**Verdict**: Functional but starting to strain. The single-build-system detection and 80-line context limit are the first bottlenecks. Config validation becomes important at this scale because multiple people edit config.json.

### 1.3 Large Project: 50+ Modules, 50+ Developers, Monorepo with Nx/Bazel

**Profile**: Engineering org with a monorepo managed by Nx or Bazel. 50-100 modules across multiple languages. Typical of Persona C (James) scaled up.

| Dimension | Expected Behavior |
|-----------|-------------------|
| **Hook latency (PostToolUse)** | 150-500ms per edit. Config.json is 500+ lines. The `grep -A1` for boundary rules scans the entire file per check. With 30+ boundary rules, the forbidden-module loop runs 30+ iterations, each spawning a grep process against the source file. Directory walk may traverse 6-8 levels in a deeply nested monorepo. This latency is noticeable between edits. |
| **Scan time** | 15-60 seconds. 50+ module build files read and parsed. For Gradle, each module requires reading `build.gradle(.kts)` and grepping for `project(':...')` references. For 80 modules averaging 5 dependencies, that is 400+ grep invocations. The JSON output reaches 10-20KB, and the `sed`-based JSON construction becomes fragile with many entries. |
| **Config complexity** | High. 20-50 boundary rules, 5-10 shared modules, 10+ critical paths. Config.json exceeds 300 lines. Hand-editing is error-prone. The flat `modules[]` array provides no grouping or hierarchy. Boundary rules become hard to reason about because there is no visualization of which rules apply to which modules. |
| **Context size** | Architecture document for 80 modules exceeds 200 lines for the module table alone. The `head -80` truncation captures at most the header and a partial module table. Boundary rules, critical paths, and shared contracts are entirely absent from Claude's context. Claude operates on radically incomplete architecture information. If the full document were injected, it would consume 15,000-25,000 characters -- roughly 5-8% of context budget, which is significant but not prohibitive. |
| **Failure modes** | (1) PostToolUse hook latency of 300-500ms per edit is perceivable and compounds over a refactoring session with 100+ edits (total overhead: 30-50 seconds). (2) Scan takes over a minute, which discourages frequent rescanning and leads to stale state. (3) Config.json becomes effectively unauditable by hand. (4) Nx and Bazel are not supported by `scan-modules.sh` in v0.1.0 -- the scanner outputs a string literal instead of a module array, breaking JSON structure. (5) Multiple teams running concurrent scans produce write conflicts on shared state files. |

**Verdict**: Not viable at this scale without architectural changes. The per-edit cost is too high, the scan is too slow, the context injection is too truncated, and the supported build systems do not include the tools used at this scale (Nx, Bazel). The plugin needs a caching layer, incremental scanning, and structured context summarization to function at 50+ modules.

### 1.4 Extreme: 500+ Modules (Google/Meta-Scale Monorepos)

**Profile**: Monorepo with hundreds of modules, custom build systems, and thousands of developers. Bazel-based with code generation, polyglot sources, and potentially millions of source files.

| Dimension | Expected Behavior |
|-----------|-------------------|
| **Hook latency (PostToolUse)** | 2-10 seconds per edit. Config.json exceeds 2,000 lines. Grep-based boundary rule extraction becomes a full file scan on every edit. The forbidden-module loop with 100+ boundary rules spawns 100+ grep processes per edit. This is catastrophically slow and would make Claude Code unusable. |
| **Scan time** | 10+ minutes. Reading 500+ build files, each requiring multiple grep passes. The bash `while read` loop is single-threaded. JSON construction via string concatenation will produce malformed output at this volume (shell variable size limits, sed buffer limits). |
| **Config complexity** | Unmanageable. A flat list of 500+ modules with hundreds of boundary rules cannot be reviewed, understood, or maintained. The config format provides no hierarchy, grouping, inheritance, or rule composition. |
| **Context size** | Architecture document exceeds 2,000 lines. The 80-line truncation captures less than 4% of the document. Claude has essentially no architecture context. Even injecting the full document would consume 50,000+ characters -- 15-20% of context budget, creating a meaningful reduction in available context for the actual task. |
| **Failure modes** | The plugin is non-functional at this scale. Every mechanism fails: hook latency is unacceptable, scanning is impractical, config is unmanageable, context injection is useless. The `find` command in `scan-modules.sh` line 26 (`find . -maxdepth 3 -name "go.mod"`) alone would take seconds to complete on a large filesystem. |

**Verdict**: Fundamentally incompatible. arch-aware's architecture (per-edit shell process spawn, grep-based config parsing, flat config structure, full-file context injection) cannot scale to this level. Supporting 500+ modules would require a persistent daemon process, an indexed module graph, hierarchical configuration with rule inheritance, and a query-based context system that injects only the rules relevant to the current edit.

### 1.5 Scale Ceiling Summary

| Metric | Comfortable | Strained | Breaking | Broken |
|--------|-------------|----------|----------|--------|
| Module count | 1-10 | 10-30 | 30-80 | 80+ |
| Boundary rules | 1-5 | 5-20 | 20-50 | 50+ |
| PostToolUse latency | <100ms | 100-300ms | 300ms-1s | >1s |
| Scan time | <3s | 3-15s | 15-60s | >60s |
| Config.json lines | <50 | 50-200 | 200-500 | 500+ |
| Context truncation loss | 0% | 0-20% | 20-60% | 60%+ |

The practical ceiling for v0.1.0 is approximately 20-30 modules. Beyond that, multiple subsystems begin to degrade simultaneously.

---

## 2. Versioning Strategy

### 2.1 Plugin Version Changes (Self-Versioning)

**Current state**: The `config.json` template includes `"version": "0.1.0"` but no script reads or validates this field. There is no version check at startup, no compatibility gate, and no migration logic.

**What must happen at each release**:

| From | To | Impact | Required Mechanism |
|------|-----|--------|-------------------|
| 0.1.0 | 0.2.0 | New build system support (Go, Nx). New fields in `last-scan.json` (historical violation counts). New `arch-drift` skill reads additional state. | Config.json `version` field must be checked by `session-start.sh`. If the config version is older than the plugin version, emit a one-time advisory: "arch-aware has been updated. Run `/arch-aware:scan` to pick up new features." No automatic migration -- the config is still hand-editable. |
| 0.2.0 | 0.3.0 | Transitive dependency analysis at Beta+. Hub module detection. Shared contract inventory. New fields in config.json (`hubModules`, `transitiveDepth`). | Config.json schema adds optional fields. Existing configs work because new fields default to empty/disabled. The `version` field in config.json should be bumped by `/scan` to reflect the plugin version that generated it. |
| 0.3.0 | 1.0.0 | Override mechanism (`// arch-aware:allow`). Architecture health score. Performance caching (`module-map.json`). Potential schema normalization of boundary rules. | This is the first release where config schema changes may be breaking. The `boundaryRules` format might change (e.g., adding `severity` per rule). A migration script (`scripts/migrate-config.sh`) must be provided. The script reads the old config, transforms it to the new schema, and writes it back. The `version` field gates the migration: if version < 1.0.0, run migration. |

**Recommended versioning protocol**:

1. Every generated file (config.json, last-scan.json, architecture.md) includes a `version` or `generatedBy` field indicating which plugin version produced it.
2. `session-start.sh` compares the config version against the plugin's expected version (hardcoded in the script). If the config is older, it emits an advisory but continues operating in a backwards-compatible mode.
3. `/arch-aware:scan` always writes the current plugin version into config.json and last-scan.json.
4. Breaking schema changes are gated behind a migration script that is invoked explicitly by the user (not automatically during a hook).

### 2.2 config.json Schema Evolution

The config.json schema has three categories of changes:

**Additive (safe)**: New optional fields with sensible defaults. Examples: `hubModules`, `contextBudget`, `overrides`. No migration needed. Hooks that do not recognize the field ignore it (they grep for specific field names, not parse the full object).

**Semantic (risky)**: Changing the meaning of existing fields. Example: changing `cannotImport` from module names to regex patterns. This silently changes enforcement behavior. The config version field must gate the interpretation: "if version < 0.3.0, treat `cannotImport` values as literal strings; if >= 0.3.0, treat as regex."

**Structural (breaking)**: Renaming fields, changing nesting, or removing fields. Example: splitting `boundaryRules` into `denyRules` and `allowRules`. This breaks all existing configs. A migration script is mandatory, and the `version` field must be incremented to a new minor version.

**Schema evolution rules**:

1. Never remove a field in a minor version. Deprecate it and add the replacement alongside it.
2. Never change the type of a field. If `cannotImport` is an array of strings, it stays an array of strings forever. If you need regex, add a new field `cannotImportPatterns`.
3. Always add new fields as optional with documented defaults.
4. The `version` field in config.json is the schema version, not the plugin version. Increment it independently when the schema changes.

### 2.3 architecture.md Format Changes

The architecture document is generated from a Mustache-like template (`templates/architecture.md`). Changes to the template affect:

1. **Session-start context injection**: `head -80` captures whatever is at the top of the file. If the template reorders sections (e.g., moving the module table below the boundary rules), the injected context changes substantially. This is a silent behavioral change that affects Claude's architecture awareness.

2. **Skill and agent parsing**: Skills like `arch-drift` and the `arch-reviewer` agent read `architecture.md` and expect specific section headers (`## Modules`, `## Module Boundaries`, `## Critical Paths`). Changing these headers breaks the skills.

**Recommended approach**: Treat the architecture.md section order as a contract. Define a canonical section order in a comment or metadata block at the top of the template. Document that the first 80 lines must contain: header (5 lines), module table (variable), dependency graph (variable). If the module table exceeds 60 lines (approximately 15+ modules), the template should emit a compact summary table within the first 80 lines and a detailed table below.

### 2.4 Claude Code Plugin API Changes

arch-aware depends on these Claude Code plugin API behaviors:

| API Surface | Current Assumption | Risk of Change |
|-------------|-------------------|----------------|
| `hooks.json` format | JSON with `hooks.SessionStart`, `hooks.PostToolUse`, `hooks.Stop` keys | Medium -- Claude Code may add new hook types or change the registration format |
| SessionStart stdout | `{"additionalContext": "string"}` parsed from stdout | Medium -- the key name or JSON structure could change |
| PostToolUse stdin | JSON with `file_path` or `path` field | High -- tool input format is not formally specified; new tools may use different field names |
| PostToolUse matcher | Regex matching tool names `Edit\|MultiEdit\|Write` | High -- Claude Code may rename tools, add new edit tools, or change matcher syntax |
| `$(dirname "$0")` resolution | Resolves to the directory containing hooks.json | Medium -- path resolution depends on how the plugin loader invokes the command |
| Stop hook async behavior | `"async": true` means fire-and-forget | Low -- async semantics are simple |

**Mitigation strategy**:

1. Pin a minimum Claude Code version in the plugin manifest (when the plugin manifest format supports it).
2. In `session-start.sh`, test the API by checking whether the output format is consumed correctly. If the hook's output is never reflected in Claude's responses, the API may have changed.
3. In `post-edit-validate.sh`, make the file path extraction resilient to multiple field names: the current grep already checks for both `file_path` and `path`, which is good. Extend this to also check `filePath` and `target` as likely alternatives.
4. Document the assumed API contract in a `COMPATIBILITY.md` file within the plugin, so future maintainers know what depends on what.

### 2.5 ADD Version Compatibility

arch-aware reads exactly one field from ADD: the `maturity` field in `.add/config.json`. This is a minimal coupling surface.

**Potential ADD changes and their impact**:

| ADD Change | Impact on arch-aware |
|-----------|---------------------|
| ADD renames `maturity` to `projectMaturity` | arch-aware defaults to `"alpha"` maturity; enforcement is weaker than intended but not broken |
| ADD adds new maturity levels (e.g., `"preview"` between alpha and beta) | arch-aware's `case` statement in `post-edit-validate.sh` falls through to the default (no output for unrecognized maturity). This is a silent failure -- violations are not reported. |
| ADD changes config location from `.add/config.json` to `.add/project.json` | arch-aware cannot find the config; defaults to standalone mode |
| ADD removes `.add/config.json` in favor of a database or API | Same as above |
| ADD changes maturity values from lowercase to capitalized | grep extraction still works (it extracts the raw string), but the `case` statement in `post-edit-validate.sh` does case-sensitive matching. `"Alpha"` would not match `alpha)` and would produce no output. |

**Mitigation**: Normalize the maturity value to lowercase immediately after extraction:
```bash
MATURITY=$(echo "$MATURITY" | tr '[:upper:]' '[:lower:]')
```

For unknown maturity levels, default to `alpha` behavior rather than silent passthrough. Add a warning: "Unknown ADD maturity level '$MATURITY', defaulting to alpha enforcement."

---

## 3. Telemetry & Observability

### 3.1 What to Track

arch-aware must track operational metrics locally. No external services, no network calls, no telemetry servers. All data stays in `.arch-aware/telemetry.jsonl` (append-only, one JSON object per line).

**Performance metrics**:

| Metric | Source | Format | Purpose |
|--------|--------|--------|---------|
| `hook.session_start.duration_ms` | Timed in `session-start.sh` using `$SECONDS` or `date +%s%N` | Integer | Detect context injection slowdowns as architecture docs grow |
| `hook.post_edit.duration_ms` | Timed in `post-edit-validate.sh` | Integer | Detect per-edit overhead exceeding the 200ms budget |
| `hook.post_edit.module_walk_depth` | Counted during directory walk loop | Integer | Identify deeply nested files that slow down module detection |
| `hook.post_edit.grep_count` | Counted per invocation | Integer | Track how many grep processes are spawned per edit (correlates with boundary rule count) |
| `scan.duration_s` | Timed in scan-modules.sh | Float | Track scan time as project grows |
| `scan.module_count` | From scan output | Integer | Track project growth over time |

**Usage metrics**:

| Metric | Source | Purpose |
|--------|--------|---------|
| `session.count` | Incremented on each SessionStart hook | Understand usage frequency |
| `edit.checked_count` | Incremented per PostToolUse invocation that passes the extension filter | Understand how many edits are actually validated |
| `edit.skipped_count` | Incremented per PostToolUse that exits early (no config, wrong extension, no module) | Understand coverage gaps |
| `command.init_count` | Incremented on `/init` | Track adoption |
| `command.scan_count` | Incremented on `/scan` | Track maintenance habits |

**Error metrics**:

| Metric | Source | Purpose |
|--------|--------|---------|
| `error.json_parse_failure` | When grep fails to extract a field from JSON | Detect config corruption or format changes |
| `error.module_not_found` | When directory walk reaches root without finding a build file | Detect files outside the module structure |
| `error.config_missing` | When hooks exit early due to missing config.json | Detect uninitialized state |
| `error.platform_compat` | When `grep -oP`, `stat -c`, or `date -d` fails | Detect macOS/BSD incompatibility |

**Architecture health trends**:

| Metric | Source | Purpose |
|--------|--------|---------|
| `violation.boundary_count` | Per session, from PostToolUse hook | Track whether violations decrease over time (team learning) |
| `violation.circular_count` | Per session | Track circular dependency introduction rate |
| `violation.shared_contract_count` | Per session | Track shared contract churn |
| `scan.boundary_violations` | From scan results | Track architecture health at scan time |
| `scan.drift_items` | From drift reports | Track architecture drift accumulation |

### 3.2 Implementation Without External Dependencies

All telemetry is implemented as append-only JSONL (one JSON line per event) to `.arch-aware/telemetry.jsonl`:

```bash
# Add to each hook script:
log_telemetry() {
  local event="$1"
  local timestamp
  timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u +"%Y-%m-%dT%H:%M:%S" 2>/dev/null || echo "unknown")
  echo "{\"event\":\"$event\",\"ts\":\"$timestamp\"}" >> .arch-aware/telemetry.jsonl 2>/dev/null || true
}
```

The `2>/dev/null || true` ensures telemetry never breaks the hook. If the file cannot be written (permissions, disk full, directory missing), the failure is silently ignored.

**Rotation strategy**: When `telemetry.jsonl` exceeds 1MB (approximately 10,000-20,000 events, or roughly 3-6 months of daily use), the session-start hook renames it to `telemetry.jsonl.1` and starts a new file. Only one backup is kept. Total disk budget: 2MB maximum.

**Querying telemetry**: A `/arch-aware:health` command reads `telemetry.jsonl`, computes summary statistics (average hook latency, violation rate per session, error rate), and outputs a human-readable health report. This is computed on demand, not continuously.

### 3.3 Observability Gaps

Without telemetry, arch-aware today has zero observability:

- There is no way to know if hooks are running.
- There is no way to know if hooks are catching violations.
- There is no way to distinguish "no violations because the architecture is clean" from "no violations because the hook silently failed."
- There is no way to detect performance degradation as the project grows.
- There is no record of how frequently `/scan` is run or how stale the architecture map typically gets.

This is the single most operationally dangerous gap. A plugin that silently degrades to a no-op is worse than no plugin at all, because it creates a false sense of protection.

---

## 4. Graceful Degradation

### 4.1 Missing State Matrix

| Missing Item | Detection | Behavior | User Signal | Recovery |
|-------------|-----------|----------|-------------|----------|
| **No `.arch-aware/config.json`** | `[ ! -f "$ARCH_CONFIG" ]` check in every hook | All hooks exit 0 silently. No boundary enforcement. No context injection of rule counts. No staleness checking. | `session-start.sh` still injects architecture doc summary (if it exists) but omits boundary rule counts. There is no explicit "plugin not initialized" warning in the hook output -- the only signal is the absence of the "Boundary rules active" line. | Run `/arch-aware:init`. No data loss since there was no prior config. |
| **No `docs/architecture.md`** | `[ -f "$ARCH_DOC" ]` check in `session-start.sh` | Session context includes "No architecture map found. Run `/arch-aware:init` to set up architecture awareness." PostToolUse and Stop hooks still function if config.json exists. | Clear advisory message at session start. | Run `/arch-aware:init` or `/arch-aware:scan`. |
| **No `.add/config.json`** | `[ -f "$ADD_CONFIG" ]` check in hooks | Maturity defaults to `"alpha"` in `post-edit-validate.sh`. Maturity is not displayed in session context. All ADD integration features are disabled. Enforcement operates at alpha level (advisory warnings only). | The "ADD maturity" line is absent from session context. No explicit message about ADD not being detected. | Install ADD and create `.add/config.json`, or manually create the file with `{"maturity": "beta"}` to control enforcement level. |
| **Corrupt `.arch-aware/config.json` (invalid JSON)** | Not detected. `grep -oP` will fail to match patterns and return empty strings. | Boundary rules: `FORBIDDEN` variable is empty, so no boundary checks run. Shared modules: `SHARED_MODULES` is empty, so no contract checks run. Dependents: `DEPENDENTS` is empty, so no circular dependency checks run. The plugin silently operates as if there are zero rules. | None. The user sees no warnings, no errors, and no violations. The plugin appears to be working but enforces nothing. This is the most dangerous failure mode. | Delete `.arch-aware/config.json` and run `/arch-aware:init` to regenerate. To detect this proactively, `session-start.sh` should validate that `grep -c '"cannotImport"' config.json` returns a non-zero count (if the user configured rules), and warn if the config appears empty or unparseable. |
| **Corrupt `.arch-aware/last-scan.json`** | `grep -oP` fails to extract timestamp. | `session-start.sh` shows "Last architecture scan: unknown." `stop-check.sh` defaults `SCAN_EPOCH` to `0`, which makes every build file appear newer than the last scan, triggering a spurious "Build files changed" advisory on every session. | Persistent "Build files changed since last architecture scan" message even when nothing changed. Mildly annoying but not harmful. | Run `/arch-aware:scan` to regenerate `last-scan.json`. |
| **Build files in unsupported format** | `detect_project_type()` returns `"unknown"`. | `scan-modules.sh` outputs `{"projectType":"unknown","modules":["detection not implemented for unknown"]}`. This string literal inside the modules array will break any consumer expecting an array of objects. `post-edit-validate.sh` is not affected (it does not call the scanner; it walks the directory tree independently). | The `/scan` command produces a broken architecture document with no modules listed. The session-start hook still works if a previous valid config.json exists. | Manually create config.json with module definitions. The plugin does not require automatic detection -- it works with any valid config.json regardless of how it was created. |
| **Mixed build systems in one repo** | `detect_project_type()` returns the first match (Gradle > Maven > npm > pnpm > Cargo > Go > Nx > Turbo > Lerna). | Only the primary build system's modules are scanned. A repo with `settings.gradle.kts` and `package.json` (workspaces) is classified as "gradle" -- all npm workspace packages are invisible. | Architecture document is missing an entire category of modules. Boundary rules cannot reference the undetected modules. Edits in undetected modules are silently skipped by the PostToolUse hook. | Manually add the missing modules to config.json. This is a known architectural limitation that requires a multi-scanner approach (returning a list of detected build systems instead of a single type). |

### 4.2 Degradation Severity Ranking

From most to least severe:

1. **Corrupt config.json**: Silent total loss of enforcement with no user signal. Severity: critical.
2. **Mixed build systems**: Partial enforcement with no indication that some modules are unprotected. Severity: high.
3. **Missing config.json**: Total loss of enforcement but user can infer it from the absence of context in session start. Severity: medium.
4. **Missing architecture.md**: Context injection is reduced but enforcement still works (boundary rules are in config.json, not the architecture doc). Severity: low-medium.
5. **Missing ADD config**: Enforcement is active but at alpha level. Transparent degradation. Severity: low.
6. **Corrupt last-scan.json**: Spurious staleness warnings. Annoying but harmless. Severity: low.

---

## 5. Multi-Environment Support

### 5.1 macOS vs Linux vs WSL

| Feature | macOS (stock) | macOS (Homebrew) | Linux (Ubuntu/Debian) | WSL2 |
|---------|--------------|-----------------|----------------------|------|
| `grep -oP` | Fails (BSD grep, no PCRE) | Works (`brew install grep` provides ggrep, but scripts call `grep` not `ggrep`) | Works (GNU grep) | Works (GNU grep) |
| `stat -c %Y` | Fails (BSD stat uses `-f %m`) | Works if GNU coreutils installed (`gstat`) | Works | Works |
| `date -d` | Fails (BSD date uses `-j -f`) | Works if GNU coreutils installed (`gdate`) | Works | Works |
| `echo -e` | Works in zsh, varies in bash 3.2 | Works | Works | Works |
| `head -80` | Works | Works | Works | Works |
| `find -maxdepth` | Works | Works | Works | Works |
| `set -euo pipefail` | Works in bash 3.2+ | Works | Works | Works |
| `bash` availability | `/bin/bash` is 3.2 (2007 vintage) | `/opt/homebrew/bin/bash` can be 5.x | `/usr/bin/bash` is 5.x | `/usr/bin/bash` is 5.x |
| Filesystem case sensitivity | HFS+ is case-insensitive by default | Same | ext4 is case-sensitive | ext4 inside WSL is case-sensitive |

**Critical finding**: Three of the four target platforms (macOS stock, macOS Homebrew where GNU tools are installed but not aliased, and bash 3.2 on macOS) have compatibility issues with the current scripts. Only Linux and WSL work out of the box.

**Portable replacement strategy**:

| GNU command | Portable alternative | Availability |
|-------------|---------------------|--------------|
| `grep -oP 'pattern'` | `perl -nle 'print $1 if /pattern/'` | Perl is installed on macOS, all Linux distros, and WSL |
| `stat -c %Y file` | `perl -e 'print((stat(shift))[9])' file` | Same |
| `date -d "$str" +%s` | `perl -e 'use POSIX qw(mktime); ...'` or `python3 -c 'from datetime import ...'` | Python3 is on macOS 12.3+, all modern Linux |
| `echo -e` | `printf '%b\n'` | POSIX-standard, works everywhere |

The recommended approach is to detect the platform once at the top of each script and define wrapper functions:

```bash
_grep_pcre() {
  if grep -P '' /dev/null 2>/dev/null; then
    grep -oP "$@"
  else
    # Perl fallback
    local pattern="$1"; shift
    perl -nle "print \$1 if /$pattern/" "$@"
  fi
}
```

This adds approximately 10 lines of setup per script but eliminates all portability issues.

### 5.2 Shell Version Differences

**Bash 3.2 (macOS default)** vs **Bash 5.x (Linux)**:

| Feature | Bash 3.2 | Bash 5.x | arch-aware Usage |
|---------|----------|----------|-----------------|
| `set -o pipefail` | Supported | Supported | Used in all scripts -- safe |
| `[[ ]]` conditionals | Supported | Supported | Not used (scripts use `[ ]`) -- safe |
| Associative arrays | Not supported | Supported | Not used -- safe |
| `readarray` / `mapfile` | Not supported | Supported | Not used -- safe |
| Process substitution `<()` | Supported | Supported | Not used -- safe |
| `${var,,}` lowercase | Not supported | Supported | Not used, but would be useful for maturity normalization. Use `tr '[:upper:]' '[:lower:]'` instead. |

**Conclusion**: The scripts do not use any bash 5.x-only features. They are compatible with bash 3.2. The compatibility issues are all in external commands (`grep`, `stat`, `date`), not shell syntax.

### 5.3 Tool Availability Matrix

| Tool | macOS | Linux | WSL | CI (Alpine) | Docker (minimal) |
|------|-------|-------|-----|-------------|-----------------|
| `bash` | Yes (3.2) | Yes (5.x) | Yes | `apk add bash` needed | Often missing; must be in Dockerfile |
| `grep` (with PCRE) | No | Yes | Yes | `apk add grep` (no PCRE by default) | Depends on base image |
| `sed` | Yes (BSD) | Yes (GNU) | Yes (GNU) | Yes | Usually present |
| `stat` | Yes (BSD syntax) | Yes (GNU syntax) | Yes (GNU) | Yes (BusyBox, different syntax) | Varies |
| `date` | Yes (BSD syntax) | Yes (GNU syntax) | Yes (GNU) | Yes (BusyBox, limited) | Varies |
| `find` | Yes | Yes | Yes | Yes | Usually present |
| `head` | Yes | Yes | Yes | Yes | Usually present |
| `basename`/`dirname` | Yes | Yes | Yes | Yes | Usually present |
| `paste` | Yes | Yes | Yes | Yes | Usually present |
| `perl` | Yes | Usually yes | Yes | `apk add perl` needed | Often missing |
| `python3` | Yes (12.3+) | Yes | Yes | `apk add python3` | Often missing |
| `jq` | No (must install) | No (must install) | No (must install) | No (must install) | No (must install) |
| `node` | If installed | If installed | If installed | If installed | If installed |

### 5.4 CI Environments (Headless, No Claude Code)

arch-aware is designed to run inside Claude Code sessions. It does not function as a CI tool. However, two components have CI-adjacent value:

1. **`scan-modules.sh`**: A standalone script that outputs JSON. It can be invoked in CI to detect module changes: `bash scan-modules.sh | diff - .arch-aware/last-scan.json`. This provides drift detection without Claude Code.

2. **`config.json` + boundary rules**: A CI script could read config.json and validate imports using the same boundary rules, implemented in a language-appropriate linter (ArchUnit for Java, eslint-plugin-import for TypeScript).

**Recommendation**: Do not try to run arch-aware hooks in CI. Instead, provide a `scripts/ci-validate.sh` that reads config.json and performs boundary checks using language-native tools. This keeps CI validation precise and fast, while arch-aware provides the interactive design-time experience.

### 5.5 Docker / Devcontainer Environments

Docker-based development (VS Code devcontainers, Codespaces) presents specific challenges:

| Issue | Impact | Mitigation |
|-------|--------|------------|
| Minimal base images may lack `bash` | Scripts fail to execute | Require `bash` in the devcontainer Dockerfile or use `/bin/sh`-compatible syntax |
| Alpine Linux uses BusyBox tools | `grep -P`, `stat -c`, `date -d` all behave differently or are absent | The portable perl-based replacements work on Alpine with `apk add perl` |
| File modification times may be reset on container rebuild | `stop-check.sh` mtime comparison is unreliable | Use `last-scan.json` timestamp only, not filesystem mtime |
| `.arch-aware/` may not be in a volume mount | State is lost on container recreation | Ensure `.arch-aware/` is inside the mounted project directory (it is, by default) |
| Claude Code plugin installation may not persist | Plugin must be reinstalled on each container start | Include plugin installation in the devcontainer setup script |

---

## 6. Migration & Upgrade Paths

### 6.1 Version Upgrade Matrix

| Upgrade Path | Config Changes | Migration Steps | Rollback Steps |
|-------------|----------------|-----------------|----------------|
| **v0.1.0 to v0.2.0** | New optional fields in `last-scan.json` (`cycles`, `violations`). No config.json schema changes. New build system support (Go, Nx) adds new valid `projectType` values. | (1) Update plugin files (hooks, scripts, skills). (2) Run `/arch-aware:scan` to regenerate `last-scan.json` with new fields. (3) If project uses Go or Nx, scan will now detect those modules. No config migration needed. | (1) Replace plugin files with v0.1.0 versions. (2) Run `/arch-aware:scan` to regenerate state. `last-scan.json` will lose the new fields, which is safe (hooks handle missing fields). |
| **v0.2.0 to v0.3.0** | `config.json` adds optional `hubModules` array (auto-populated by scan). `last-scan.json` adds `historyHash` for delta comparison. Shared contract inventory stored in architecture.md. | (1) Update plugin files. (2) Run `/arch-aware:scan` to populate new fields. (3) Existing config.json works without changes -- new fields default to empty. | (1) Replace plugin files. (2) Run `/arch-aware:scan`. Extra fields in config.json are ignored by older scripts (they grep for specific field names). |
| **v0.3.0 to v1.0.0** | `config.json` adds `overrides` section for `// arch-aware:allow` suppressions. `scanOptions` adds `cacheEnabled` boolean. `boundaryRules` items may add optional `severity` field. `module-map.json` cache file added. Architecture.md adds health score section. | (1) Update plugin files. (2) Run `bash scripts/migrate-config.sh` to add default values for new required fields. (3) Run `/arch-aware:scan` to regenerate all state with new format. (4) Delete `.arch-aware/module-map.json` if it exists from a previous scan (format changed). | (1) Replace plugin files. (2) Delete `.arch-aware/module-map.json` (not recognized by older versions). (3) Run `/arch-aware:scan`. The `overrides` section in config.json is ignored by older hooks. |

### 6.2 Config Migration Implementation

Migration scripts live in `scripts/migrate-config.sh` and follow this pattern:

```bash
#!/bin/bash
set -euo pipefail

CONFIG=".arch-aware/config.json"
BACKUP=".arch-aware/config.json.backup.$(date +%s)"

# Read current version
CURRENT_VERSION=$(grep -oP '"version"\s*:\s*"\K[^"]+' "$CONFIG" 2>/dev/null || echo "0.0.0")

# Backup before any changes
cp "$CONFIG" "$BACKUP"
echo "Backed up config to $BACKUP"

# Apply migrations in order
# v0.1.0 -> v0.2.0: no schema changes needed
# v0.2.0 -> v0.3.0: add hubModules if missing
# v0.3.0 -> v1.0.0: add overrides section if missing

echo "Migration complete. Verify config and run /arch-aware:scan."
```

Key rules:
- Always create a timestamped backup before modifying config.json.
- Migrations are idempotent -- running the same migration twice produces the same result.
- Migrations never delete data. They only add new fields or restructure existing ones.
- The backup file name includes a Unix timestamp to prevent overwriting previous backups.

### 6.3 Handling Breaking Changes

A breaking change is defined as any change that causes an existing, working config.json to produce incorrect behavior with the new plugin version.

**Protocol for breaking changes**:

1. The new plugin version detects the old config version in `session-start.sh` and emits a blocking warning: "arch-aware config.json is version X but this plugin requires version Y. Run `bash .arch-aware/../scripts/migrate-config.sh` to upgrade. Architecture enforcement is disabled until migration is complete."
2. The migration script is included in the plugin distribution and documented in the changelog.
3. The migration script validates the old config, transforms it, and writes the new version.
4. The migration script outputs a diff showing what changed.
5. The migration does not run automatically -- the user must invoke it explicitly. This prevents unexpected state changes during a coding session.

### 6.4 Rollback Procedure

If a plugin update breaks things:

1. The user's config.json backup (created by the migration script) is in `.arch-aware/config.json.backup.<timestamp>`.
2. Restore: `cp .arch-aware/config.json.backup.<timestamp> .arch-aware/config.json`
3. Replace plugin files with the previous version (from git history or a saved copy).
4. Run `/arch-aware:scan` to regenerate `last-scan.json` and `architecture.md` with the old plugin version.
5. Verify with a test edit that triggers a known boundary rule.

**Weakness**: There is no plugin version pinning mechanism in Claude Code's plugin system. If the plugin auto-updates, the user cannot pin to a specific version. The mitigation is to commit the plugin's hook scripts and scan script to the project repository (in `.arch-aware/plugin/` or similar), so the project always uses a known version regardless of what is installed globally.

---

## 7. Operational Runbook

### 7.1 "Hooks aren't firing"

**Symptoms**: No architecture context in session start messages. No violation warnings on edits that should trigger them. No staleness warnings on session end.

**Diagnostic steps**:

1. **Verify plugin is loaded**: Check that the plugin directory is recognized by Claude Code. Run `/plugins` or equivalent to list active plugins. If arch-aware is not listed, the plugin directory path is wrong or the manifest is invalid.

2. **Verify hooks.json is valid JSON**: Run `python3 -c "import json; json.load(open('.arch-aware/../hooks/hooks.json'))"` (adjust path to the actual plugin directory). A syntax error here prevents all hooks from registering.

3. **Verify hook scripts are executable**: Run `ls -la` on `hooks/session-start.sh`, `hooks/post-edit-validate.sh`, `hooks/stop-check.sh`. They need read permission (execute is not required -- they are invoked via `bash script.sh`, not `./script.sh`).

4. **Test session-start.sh manually**: Run `bash hooks/session-start.sh` from the project root. Expected output: a JSON object with `additionalContext`. If it outputs nothing, check that `docs/architecture.md` or `.arch-aware/config.json` exists.

5. **Test post-edit-validate.sh manually**: Run `echo '{"file_path": "src/main/java/com/example/api/Test.java"}' | bash hooks/post-edit-validate.sh` from the project root. If the file exists and is in a module with boundary rules, you should see violations or silent exit.

6. **Check for platform incompatibility**: Run `grep -oP '"test"' <<< '{"key":"test"}'`. If this fails with "invalid option -- P", you are on macOS with BSD grep and all hooks are silently failing.

7. **Check the `$(dirname "$0")` resolution**: The hook commands in `hooks.json` use `$(dirname "$0")/../hooks/session-start.sh`. If Claude Code's plugin loader does not set `$0` to the hooks.json file path, all hook scripts will be "file not found." Test by running the exact command string from hooks.json.

**Resolution**:
- If the plugin is not loaded: reinstall or verify the plugin directory path.
- If hooks.json is invalid: fix the JSON syntax.
- If platform incompatibility is detected: install GNU tools or apply the portable replacement patches.
- If `$0` resolution is wrong: replace the relative paths with absolute paths based on the plugin's installed location.

### 7.2 "Scan is taking too long"

**Symptoms**: `/arch-aware:scan` takes more than 15 seconds. The user cancels before completion.

**Diagnostic steps**:

1. **Count modules**: Run `bash scripts/scan-modules.sh | python3 -c "import json,sys; d=json.load(sys.stdin); print(len(d.get('modules',[])))"`. If there are more than 30 modules, scan time above 10 seconds is expected with the current architecture.

2. **Identify the bottleneck build system**: Run the scanner with timing: `time bash scripts/scan-modules.sh`. For Gradle projects, the bottleneck is per-module `build.gradle` grepping. For npm, the bottleneck may be workspace glob resolution.

3. **Check for deep directory trees**: If `scanOptions.maxDepth` is set high (or not set, defaulting to 5), the scanner traverses deeply. For Go multi-module detection, the `find . -maxdepth 3 -name "go.mod"` at line 26 scans the entire project tree.

4. **Check for large build files**: Gradle build files with many dependencies or Maven POMs with extensive plugin configuration increase grep time per module.

**Resolution**:
- For 30+ modules: Accept that the scan takes 15-30 seconds, or reduce `scanOptions.maxDepth`.
- For 80+ modules: The current scanner is inadequate. Consider adding an incremental scan mode that only re-scans modules whose build files changed since the last scan (compare mtimes against `last-scan.json` timestamp).
- For slow glob resolution in npm: Ensure workspace patterns are simple (e.g., `packages/*` rather than `packages/**/*`).
- Exclude unnecessary paths: Add `node_modules`, `build`, `target`, `.git` to `scanOptions.excludePaths`.

### 7.3 "Architecture doc is wrong"

**Symptoms**: The generated `docs/architecture.md` lists modules that no longer exist, is missing newly added modules, or shows incorrect dependencies.

**Diagnostic steps**:

1. **Check last scan time**: Read `.arch-aware/last-scan.json` for the `timestamp` field. If the scan is older than the most recent build file change, the doc is stale.

2. **Verify build file parsability**: Run `bash scripts/scan-modules.sh` and compare its output to reality. If the scanner misses modules, the build file format may be unsupported (dynamic includes, Kotlin DSL computed includes, `includeBuild` for composites).

3. **Check for mixed build systems**: If the project has both `settings.gradle.kts` and `package.json` with workspaces, only Gradle modules appear (see Section 4 on graceful degradation).

4. **Verify the template**: Read `templates/architecture.md` to confirm the template includes the sections expected in the output.

**Resolution**:
- Run `/arch-aware:scan` to regenerate.
- If the scanner does not detect your modules, manually add them to `.arch-aware/config.json` in the `modules` array and add corresponding entries in `boundaryRules`.
- If the project uses dynamic build file includes, the scanner cannot parse them. Manual config is the only option until a language-native parser is integrated.
- If the architecture doc is repeatedly wrong after scanning, the scanner has a bug. Compare `bash scripts/scan-modules.sh` output with the expected module list and file an issue with the diff.

### 7.4 "False positives everywhere"

**Symptoms**: The PostToolUse hook reports boundary violations on code that is architecturally correct. Users start ignoring all warnings.

**Diagnostic steps**:

1. **Identify the false positive pattern**: Is the violation a BOUNDARY VIOLATION, CIRCULAR DEPENDENCY, or SHARED CONTRACT warning?

2. **For BOUNDARY VIOLATION false positives**: The grep `import.*${BANNED_MODULE}` matches any line containing "import" and the module name as a substring. False positives occur when:
   - The module name is a common word (e.g., `core`, `common`, `utils`) that appears in unrelated import paths.
   - The import uses a path alias or barrel export that does not contain the module name.
   - The import is a type-only import (`import type`) that does not create a runtime dependency.

3. **For CIRCULAR DEPENDENCY false positives**: The check finds any import from a module that depends on the current module. This is overly broad -- it does not distinguish between direct and transitive dependencies, and it does not recognize that interface/abstraction-based dependencies are not circular.

4. **For SHARED CONTRACT false positives**: The regex `public\s+interface|export\s+type|pub\s+trait` matches private/internal interfaces in shared modules, not just public contracts.

**Resolution**:
- For substring matches on common module names: Rename the `cannotImport` entry to use a more specific string, or add a `importPattern` field to the boundary rule that specifies the exact import path prefix (e.g., `com.example.batch` instead of `batch`).
- For type-only imports: Until the hook supports language-specific import parsing, add type-only imports to a whitelist or change the grep to exclude lines matching `import type`.
- For circular dependency false positives: Review the dependency graph in config.json. If bidirectional dependencies through interfaces are intentional, remove the reverse dependency from the config so the check does not flag it.
- For shared contract false positives: Use a more specific regex that requires the `export` keyword (for TypeScript) or `public` visibility (for Java/Kotlin). Internal helpers in shared modules should not trigger the warning.
- If false positives are pervasive: Temporarily lower the maturity level to `poc` (all warnings become informational notes) while tuning the boundary rules. Raise the maturity level once the rules are accurate.

### 7.5 "Plugin doesn't detect my build system"

**Symptoms**: `/arch-aware:scan` produces an architecture document with zero modules or a "detection not implemented" message.

**Diagnostic steps**:

1. **Check the project type detection**: Run `bash scripts/scan-modules.sh` and look at the `projectType` field in the output.

2. **Verify the detection conditions**: The detection logic checks for specific files in this order:
   - `settings.gradle` or `settings.gradle.kts` (Gradle)
   - `pom.xml` with `<modules>` tag (Maven)
   - `package.json` with `"workspaces"` key (npm)
   - `pnpm-workspace.yaml` (pnpm)
   - `Cargo.toml` with `[workspace]` section (Cargo)
   - `go.work` (Go workspaces)
   - Multiple `go.mod` files within depth 3 (Go multi-module)
   - `nx.json` (Nx)
   - `turbo.json` (Turborepo)
   - `lerna.json` (Lerna)

3. **If your build system is not listed**: The scanner does not support it. arch-aware v0.1.0 only has scanner implementations for Gradle, Maven, and npm/pnpm. Go, Nx, Turbo, and Lerna are detected but not scanned (they output a "not implemented" string).

**Resolution**:
- For unsupported build systems: Manually create `.arch-aware/config.json` with the module list, boundary rules, and shared modules. The plugin does not require automatic detection -- all hooks work from config.json regardless of how it was populated.
- For supported build systems that fail detection: Ensure the sentinel file is at the project root (`settings.gradle`, `pom.xml`, `package.json`). If your build file is in a subdirectory, the scanner will not find it.
- For Gradle composite builds (`includeBuild`): Not supported by the grep-based parser. Manually add the included builds to config.json.
- For projects with custom or proprietary build systems: Write a custom scanner script that outputs the same JSON format as `scan-modules.sh` and replace the script reference in the scan command.

---

## 8. Resource Consumption

### 8.1 File I/O Per Session

**SessionStart hook** (runs once per session):

| Operation | Files Read | Bytes Read (typical) |
|-----------|-----------|---------------------|
| `head -80 docs/architecture.md` | 1 | 2,000-4,000 bytes |
| `cat .arch-aware/last-scan.json` | 1 | 200-500 bytes |
| `grep .arch-aware/config.json` | 1 | Full file, 500-5,000 bytes |
| `grep .add/config.json` | 1 | Full file, 100-500 bytes |
| **Total** | **4 reads, 0 writes** | **3,000-10,000 bytes** |

**PostToolUse hook** (runs per edit, estimated 10-50 times per session):

| Operation | Files Read | Bytes Read (typical) |
|-----------|-----------|---------------------|
| `cat` stdin (tool input JSON) | stdin | 200-2,000 bytes |
| `stat` for build files during directory walk | 3-8 stat calls | Metadata only |
| `grep .arch-aware/config.json` (multiple times) | 1 file, 3-4 grep passes | Full file, 500-5,000 bytes per pass |
| `grep .add/config.json` | 1 | Full file, 100-500 bytes |
| `grep` the edited source file (2-4 passes) | 1 | Full file per pass, 1,000-50,000 bytes |
| **Total per edit** | **3 file reads + 3-8 stats** | **5,000-60,000 bytes** |
| **Total per session (30 edits)** | **~100 file reads, ~150 stats** | **150KB-1.8MB** |

**Stop hook** (runs once per response, or once per session if truly session-end only):

| Operation | Files Read | Bytes Read (typical) |
|-----------|-----------|---------------------|
| `stat` on 6 build files | 6 stat calls | Metadata only |
| `grep .arch-aware/last-scan.json` | 1 | Full file, 200-500 bytes |
| **Total** | **1 read + 6 stats** | **200-500 bytes** |

**Full session I/O budget** (30 edits, 10 responses):

| Category | Operations | Total Bytes |
|----------|-----------|-------------|
| File reads | 110-160 | 200KB-2MB |
| Stat calls | 200-400 | Metadata only |
| File writes | 0 (hooks are read-only) | 0 |
| Process spawns (bash) | 40-60 | N/A |

This is light I/O by any standard. On SSD with filesystem cache, the total overhead is 1-3 seconds cumulative across the entire session. On NFS or network-mounted filesystems, it could be 10-30 seconds cumulative due to stat call latency.

### 8.2 Context Window Consumption

Claude's context window is the scarcest resource. arch-aware consumes context in two places:

**SessionStart injection** (`additionalContext` field):

| Project Size | Injected Characters | % of 200K Token Context | % of Effective Working Context (~50K tokens) |
|-------------|--------------------|-----------------------|---------------------------------------------|
| 5 modules | 1,500-2,500 chars (~400-600 tokens) | 0.2-0.3% | 0.8-1.2% |
| 15 modules | 3,000-5,000 chars (~750-1,250 tokens) | 0.4-0.6% | 1.5-2.5% |
| 30 modules | 5,000-8,000 chars (~1,250-2,000 tokens) | 0.6-1.0% | 2.5-4.0% |
| 50+ modules | Truncated to ~4,000 chars by head -80 | ~0.5% | ~2.0% |

The 80-line truncation acts as a natural ceiling, keeping context consumption below approximately 2,000 tokens regardless of project size. However, this ceiling also means that large projects get less useful context (critical information is truncated).

**PostToolUse violation output**:

Each violation message is approximately 100-300 characters (25-75 tokens). In a session with 5 violations, that adds 125-375 tokens to context. This is negligible.

**Total context budget**: arch-aware consumes approximately 500-2,500 tokens of context window per session, which is 1-5% of typical effective working context. This is a reasonable cost for the value provided, but it should be configurable for power users who need every token.

### 8.3 Disk Space

| File | Typical Size | Maximum Size | Growth Rate |
|------|-------------|-------------|-------------|
| `.arch-aware/config.json` | 0.5-5KB | 50KB (500+ modules) | Grows with modules and boundary rules |
| `.arch-aware/last-scan.json` | 0.2-0.5KB | 2KB | Fixed per scan (overwritten) |
| `docs/architecture.md` | 2-20KB | 100KB (500+ modules) | Grows with modules |
| `.arch-aware/telemetry.jsonl` (proposed) | 0-1MB | 2MB (with rotation) | ~100 bytes per event, ~1000 events/month |
| `.arch-aware/module-map.json` (proposed cache) | 0.5-5KB | 50KB | Regenerated on scan |
| `reports/drift-report.md` | 1-5KB | 20KB | One per drift run, accumulates |
| **Total** | **5-30KB** | **225KB** | Negligible |

Disk space is not a concern. The entire `.arch-aware/` directory is smaller than a single node_modules dependency.

### 8.4 Process Forking

Every hook invocation spawns a new bash process. Each grep, stat, dirname, basename, head, and sed within that process is a fork+exec.

**Process count per edit** (PostToolUse hook):

| Operation | Processes Spawned |
|-----------|------------------|
| `bash post-edit-validate.sh` | 1 (the shell itself) |
| `cat` (stdin read) | 0 (bash builtin) -- actually 1, `cat` is external on most systems |
| `echo` + `grep -oP` (file path extraction) | 2 (echo + grep) |
| `grep -oP` (maturity extraction) | 1 |
| `dirname` (per directory walk level, avg 5) | 5 |
| `basename` (module name) | 1 |
| `grep -A1` (boundary rules) | 1 |
| `grep -oP` (cannotImport extraction) | 1 |
| `tr` (3 pipes in cannotImport parsing) | 3 |
| `grep -n` per forbidden module (avg 3) | 3 |
| `grep -B1` (dependents) | 1 |
| `grep -oP` (from extraction) | 1 |
| `grep -l` per dependent (avg 2) | 2 |
| `grep -oP` (shared modules) | 1 |
| `grep -qP` (contract pattern) | 1 |
| **Total per edit** | **~25 processes** |

For 30 edits in a session: approximately 750 process forks. On Linux, fork+exec takes approximately 2-5ms per process. Total: 1.5-3.75 seconds of cumulative process creation overhead across the session.

On macOS (where fork is slower due to the absence of vfork optimization in some configurations): 3-5ms per fork, total: 2.25-5.6 seconds cumulative.

This is acceptable but represents the single largest optimization opportunity. Replacing the multiple grep invocations with a single `perl` or `python3` script that does all config parsing and validation in one process would reduce process forking by 80%.

---

## 9. Backup & Recovery

### 9.1 Can `docs/architecture.md` Be Regenerated from Scratch?

**Yes, fully.** The architecture document is a derived artifact generated from the build system files and `config.json`. Running `/arch-aware:scan` regenerates it completely. No user input is required beyond what is already in config.json.

**Caveat**: If the user has manually edited the architecture document (adding prose descriptions, annotations, or custom sections), those edits are lost on regeneration. The template footer says "Manual edits are preserved on re-scan but may be overwritten in generated sections," but the current implementation has no merge logic -- it overwrites the file entirely.

**Recommendation**: If users are expected to add manual content to the architecture document, provide a `docs/architecture-notes.md` file that is not overwritten by scans. The generated sections go in the main document; the manual annotations go in the notes file.

### 9.2 Can `.arch-aware/config.json` Be Recovered Without User Input?

**Partially.** The module list and dependency graph can be regenerated by running `scan-modules.sh`. The `projectType`, `modules`, and basic structure are recoverable.

**What cannot be automatically recovered**:
- `boundaryRules` -- these are user-defined based on architectural intent that does not exist in the build files. A layered architecture's "UI cannot import from database" rule is a human decision.
- `sharedModules` -- which modules are designated as shared contracts is a human decision.
- `criticalPaths` -- which module sequences are business-critical is a human decision.
- `architectureStyle` -- the name of the architecture pattern is a human decision.
- `scanOptions.excludePaths` -- custom exclusion patterns are a human decision.

**Recovery strategy**:
1. Run `/arch-aware:init` to re-scaffold the config with auto-detected modules.
2. The init interview re-asks the boundary and shared-module questions.
3. If the user committed config.json to git (recommended), recover from git history: `git checkout HEAD -- .arch-aware/config.json`.

**Recommendation**: The `session-start.sh` hook should check if config.json is committed to git. If it is not, emit a one-time advisory: "Consider committing .arch-aware/config.json to version control for backup and team sharing."

### 9.3 What Data Is Lost If `.arch-aware/` Is Deleted?

| File | Recoverable? | Recovery Method | Permanent Loss |
|------|-------------|-----------------|----------------|
| `config.json` | Partial | `/arch-aware:init` regenerates modules; boundary rules require user input | Custom boundary rules, shared module designations, critical paths, scan options |
| `last-scan.json` | Full | `/arch-aware:scan` regenerates it | None (it is a derived timestamp) |
| `telemetry.jsonl` (proposed) | No | Historical telemetry cannot be reconstructed | All operational metrics history |
| `module-map.json` (proposed) | Full | `/arch-aware:scan` regenerates it | None (it is a cache) |

**Recovery priority**:
1. **config.json** is the critical file. It contains all user-defined architectural decisions. Its loss requires the user to re-articulate their boundary rules. This is the strongest argument for committing it to version control.
2. All other files are derived or ephemeral and can be regenerated.

### 9.4 Recommended Backup Strategy

1. **Commit to git**: `.arch-aware/config.json` and `docs/architecture.md` should be committed. Add `.arch-aware/telemetry.jsonl` and `.arch-aware/module-map.json` to `.gitignore` (derived/ephemeral data).
2. **Migration backups**: The migration script (Section 6.2) creates timestamped backups before modifying config.json. These accumulate in `.arch-aware/` and should be cleaned up periodically (keep the 3 most recent).
3. **Pre-scan backup**: Before `/arch-aware:scan` overwrites `docs/architecture.md`, back up the current version to `docs/architecture.md.prev`. This allows the user to diff the old and new versions and recover manual edits.

---

## 10. Operational Maturity Model

This model describes the operational maturity of the arch-aware plugin itself -- not the user's project. It defines four levels of operational capability and the monitoring, alerts, and automation that exist at each.

### Level 0: Unobserved (Current State, v0.1.0)

**Description**: The plugin operates without any internal observability. It either works or silently fails. There are no logs, no metrics, no alerts, and no diagnostics.

| Dimension | State |
|-----------|-------|
| **Monitoring** | None. No way to tell if hooks are firing or producing correct results. |
| **Alerting** | None. The only user-visible signal is the presence or absence of violation messages. Absence of messages is ambiguous (could mean "no violations" or "plugin is broken"). |
| **Diagnostics** | Manual. The user must run hook scripts by hand and inspect output to diagnose failures. No health check command. |
| **Error recovery** | Implicit. Hooks exit 0 on every error. No error is surfaced. No recovery action is suggested. |
| **Performance tracking** | None. No way to know if hooks are getting slower as the project grows. |
| **Upgrade safety** | None. No version checking. No compatibility validation. No migration tooling. |

**Risks at this level**: Silent degradation to no-op. False sense of architectural protection. Undetectable platform incompatibility. No data to inform optimization decisions.

### Level 1: Observed (Target for v0.2.0)

**Description**: The plugin tracks its own behavior and can report on its operational health. Failures are detected and surfaced.

| Dimension | State |
|-----------|-------|
| **Monitoring** | Telemetry file (`.arch-aware/telemetry.jsonl`) records hook invocations, durations, error counts, and violation counts. Each event is a single JSON line with timestamp, event type, and relevant data. |
| **Alerting** | `session-start.sh` emits warnings for: config.json validation failures (unparseable JSON, references to non-existent modules), platform incompatibility (grep -oP failure), version mismatch (config version vs plugin version). These appear in Claude's context at the start of every session. |
| **Diagnostics** | `/arch-aware:health` command reads telemetry and config, outputs: platform compatibility status, config validity, staleness metrics, average hook latency (from telemetry), violation rate and false positive estimate, coverage (% of source files in validated modules). |
| **Error recovery** | Config validation at session start detects corruption and advises: "config.json appears corrupt (0 boundary rules found, expected N based on previous sessions). Run /arch-aware:init to regenerate or restore from git." |
| **Performance tracking** | Telemetry records per-hook duration. The health command reports p50/p95 latency. If p95 exceeds 500ms, the health report suggests reducing boundary rules or enabling caching. |
| **Upgrade safety** | Version field checked at session start. Migration script provided for breaking changes. Pre-migration backup automatic. |

**Implementation cost**: Approximately 100 lines of shell added across hooks and one new command. No new dependencies.

### Level 2: Self-Diagnosing (Target for v0.3.0)

**Description**: The plugin can identify specific operational problems and suggest targeted fixes. It distinguishes between "working correctly" and "working incorrectly."

| Dimension | State |
|-----------|-------|
| **Monitoring** | Level 1 telemetry plus: per-module violation tracking (which modules produce the most violations), false positive signal tracking (violations followed by no code change suggest false positive), scan delta tracking (which modules changed between scans). |
| **Alerting** | Proactive warnings when: hook latency exceeds 300ms average (suggests caching), false positive rate exceeds 20% (suggests rule tuning), a module has zero violations over 30+ edits (suggests the module may not be in the config), config.json has not been committed to git. |
| **Diagnostics** | Health check includes: "boundary rule effectiveness" score (violations that led to code changes vs those ignored), per-build-system scanner accuracy (compare scanned modules to actual directories), import pattern match rate (how often the grep pattern actually finds imports in the checked language). |
| **Error recovery** | Automatic: if config.json is corrupt and a git-committed version exists, suggest `git checkout -- .arch-aware/config.json`. If architecture.md is missing, auto-trigger a scan on the next session start (with user confirmation). |
| **Performance tracking** | Trend analysis: "Hook latency has increased 40% over the past 30 days. The project grew from 12 to 18 modules in that period. Consider enabling the module-map cache." |
| **Upgrade safety** | Dry-run migration: `bash scripts/migrate-config.sh --dry-run` shows what would change without modifying files. Rollback instructions included in migration output. |

**Implementation cost**: Approximately 200 lines of additional shell and one enhanced health command. Requires the telemetry file from Level 1.

### Level 3: Self-Optimizing (Target for v1.0.0)

**Description**: The plugin automatically adjusts its behavior to maintain performance and accuracy targets. It reduces operational burden to near zero.

| Dimension | State |
|-----------|-------|
| **Monitoring** | Level 2 telemetry plus: session-level summaries (aggregated at session end), architecture health score trending (computed per scan, stored in last-scan.json history). |
| **Alerting** | Alerts are actionable and specific: "Module 'payments' was added to Gradle settings.gradle 3 days ago but is not in config.json. Run /arch-aware:scan to add it." "Boundary rule 'api cannotImport batch' has not triggered in 60 days across 45 sessions. It may be obsolete -- review and remove if no longer needed." |
| **Diagnostics** | Fully automated health report generated at session start (cached, refreshed daily). Includes all Level 2 diagnostics plus: recommended config changes (based on observed patterns), suggested new boundary rules (based on detected but unconfigured dependencies), stale rule identification. |
| **Error recovery** | Automatic remediation with user confirmation: "config.json references module 'legacy-auth' which no longer exists. Remove it from config? [y/n]". Auto-regeneration of architecture.md when staleness exceeds 14 days and the user starts a coding session. |
| **Performance tracking** | Automatic optimization: module-map cache is enabled automatically when hook latency exceeds 200ms. Scan results are cached and only modules with changed build files are rescanned. Boundary rules are pre-compiled into a single grep pattern at session start to reduce per-edit process spawning. |
| **Upgrade safety** | Automatic migration on plugin update with backup and one-line rollback command in the session start message. Version compatibility matrix checked against Claude Code version. |

**Implementation cost**: Significant. Requires a session-start preprocessing step that compiles config into an optimized runtime format (cache files, precompiled patterns). Requires approximately 500 lines of additional logic. This level is what justifies a rewrite of the core hooks from bash to a single Python or Perl script.

### Maturity Model Summary

| Capability | Level 0 | Level 1 | Level 2 | Level 3 |
|-----------|---------|---------|---------|---------|
| Know if hooks are running | No | Yes | Yes | Yes |
| Know if hooks are correct | No | Partial | Yes | Yes |
| Know hook performance | No | Aggregate | Trend | Optimized |
| Detect config problems | No | Syntax | Semantic | Proactive |
| Self-diagnose failures | No | No | Yes | Yes |
| Self-optimize | No | No | No | Yes |
| Upgrade safely | No | Manual | Dry-run | Automatic |
| Operational effort (monthly) | Unknown | 10 min review | 5 min review | Near zero |

---

## Appendix A: Scale Planning Reference

For teams evaluating arch-aware, use this table to estimate whether the current version meets their needs:

| Project Characteristic | Supported in v0.1.0 | Workaround | Expected in |
|-----------------------|---------------------|-----------|-------------|
| 1-20 modules | Yes | -- | v0.1.0 |
| 20-50 modules | Strained | Reduce boundary rules to <15; accept 200-500ms per-edit latency | v1.0.0 (with caching) |
| 50+ modules | No | Manual config only; scan is impractical | Post-v1.0 |
| Gradle build system | Yes | -- | v0.1.0 |
| Maven build system | Yes | -- | v0.1.0 |
| npm/pnpm workspaces | Yes | -- | v0.1.0 |
| Cargo workspaces | Partial (detection only, no scanner) | Manual config | v0.1.0 |
| Go workspaces | Detection only | Manual config | v0.2.0 |
| Nx / Turborepo / Lerna | Detection only | Manual config | v0.2.0 |
| Bazel | No | Manual config | v1.0.0 |
| macOS | No (GNU-specific commands) | Install GNU coreutils via Homebrew and alias | v0.1.1 (critical hotfix) |
| Linux | Yes | -- | v0.1.0 |
| WSL2 | Yes | -- | v0.1.0 |
| CI environment | No (requires Claude Code) | Use `scan-modules.sh` standalone; use language-native linters for boundary checks | Post-v1.0 |
| Mixed build systems | No (single type detection) | Manual config for secondary build system | v0.2.0 |

## Appendix B: Operational Checklist for New Deployments

Before declaring arch-aware operational on a project, verify:

1. **Platform compatibility**: Run `grep -oP '"test"' <<< '{"key":"test"}'` in the project's shell. If it fails, apply the portable grep patches before proceeding.
2. **Plugin loaded**: Start a Claude Code session and verify the architecture context appears in the first response.
3. **Config valid**: Run `python3 -c "import json; json.load(open('.arch-aware/config.json'))"` to verify JSON syntax.
4. **Modules detected**: Compare config.json module count against actual module count (count directories with build files).
5. **Boundary rules tested**: Make a deliberate boundary violation (add a forbidden import in a test branch) and verify the PostToolUse hook catches it.
6. **Shared modules verified**: Edit a public interface in a shared module and verify the contract modification warning appears.
7. **Staleness detection working**: Manually set the timestamp in `last-scan.json` to 30 days ago and verify the stop hook warns about staleness.
8. **Config committed to git**: Run `git ls-files .arch-aware/config.json` to verify it is tracked.
9. **Team notified**: Ensure all developers on the project know the plugin is active and how to run `/arch-aware:init` if they have not installed it.
10. **Maturity level set**: Verify `.add/config.json` maturity matches the team's desired enforcement level. If not using ADD, consider creating a minimal `.add/config.json` with just the maturity field.

---

## Cross-Review: Scalability & Ops Reviews Prior Art

Having reviewed the Prior Art analysis against my scalability and operational findings, several concrete opportunities and concerns emerge. The competitive landscape offers tested solutions to problems I identified, but also introduces new operational risks that deserve careful evaluation.

### Competitors' Scaling Approaches Worth Adopting

The Nx module boundaries approach stands out as the most operationally relevant scaling model. Nx precomputes its project graph once and caches it, invalidating only when `project.json` files change. This is precisely the caching strategy I recommended in Section 1.3 for the 50+ module scenario. arch-aware should adopt this pattern directly: compute the module membership map at scan time, persist it in `module-map.json`, and invalidate entries only when build files change (detected via mtime comparison against `last-scan.json`). This would reduce PostToolUse hook latency from O(boundary_rules * grep_passes) to O(1) cached lookup plus a single grep against the edited file. For 50-module projects, this could cut per-edit latency from 300-500ms down to 50-100ms.

Nx's tag-based constraint system also solves a scaling problem I flagged in Section 1.3: config complexity at 50+ boundary rules. Per-module enumeration creates an N-squared rule surface. Tags like `layer:presentation` and `layer:data` with constraints like `presentation cannot depend on data` reduce the rule count from O(N^2) to O(tags^2), which is dramatically more manageable. I recommend supporting tags as an optional alternative to per-module rules starting at v0.3.0, specifically targeting the 20-50 module range where per-module rules start breaking down.

Dependency Cruiser's auto-configuration via `--init` addresses a different scaling concern: onboarding time per project. For teams managing 5-10 repositories, each requiring a 3-minute interview, the cumulative setup cost matters. Scanning the actual dependency graph first and deriving rules from reality (as Dependency Cruiser does) would reduce init time and produce more accurate initial configurations.

### Prior Art Patterns That Solve Identified Scaling Problems

ArchUnit's violation freezing directly addresses the operational challenge I raised about existing codebases at medium-to-large scale. In Section 7.4, I documented how false positives cause teams to ignore all warnings. Freezing solves a related problem: when a team adopts arch-aware on a 20-module project with 30 pre-existing violations, the immediate flood of warnings creates the same "wall of warnings" anti-pattern the Prior Art analysis documents in Section 7.2. A `frozen-violations.json` baseline would let the PostToolUse hook skip known violations and report only new ones, making adoption feasible on existing codebases without a cleanup sprint. From an ops perspective, this adds one more state file to manage but dramatically reduces the noise that causes teams to disable enforcement entirely.

The Bazel visibility model, while requiring a different build system, validates a key point from my analysis: build-system-level enforcement is the only way to achieve zero-bypass guarantees. My Section 5.4 recommendation for a `scripts/ci-validate.sh` that uses language-native linters aligns with this insight. The Prior Art analysis confirms that arch-aware should explicitly position itself as the design-time layer and recommend ArchUnit, Dependency Cruiser, or Bazel visibility as the CI-time enforcement complement.

### Competitive Features That Would Increase Operational Complexity

Several features from the Prior Art analysis would introduce significant operational burden if adopted naively. The jQAssistant graph-database approach (Neo4j-backed analysis) is correctly flagged as something to avoid, and I strongly concur from an ops perspective. Adding a database dependency would transform arch-aware from a stateless, file-based tool into a stateful service requiring process management, data persistence, and failure recovery. This conflicts directly with the "no runtime dependencies" philosophy that keeps arch-aware operationally simple.

The Prior Art recommendation to integrate with Dependency Cruiser and ArchUnit by importing and exporting rules creates a bidirectional synchronization problem. If arch-aware imports rules from `.dependency-cruiser.js` and also maintains its own `config.json`, which is authoritative? Any two-source-of-truth system requires conflict resolution logic, version reconciliation, and clear precedence rules. From an ops standpoint, I would recommend one-way import only: arch-aware reads from Dependency Cruiser or ArchUnit configurations but never writes to them. This avoids circular update loops and keeps the operational model simple.

The Structurizr DSL export feature, while valuable for team communication, adds a generated artifact that must stay in sync with both the config.json and the architecture.md. My Section 9 on backup and recovery already identifies regeneration concerns; adding a third derived artifact increases the surface area for staleness and drift. If implemented, it should be on-demand only (a skill, not an automatic output of scan).

### How Competitors Handle Multi-Environment Challenges

The Prior Art analysis's Section 7.3 failure pattern ("It Works on My Machine") validates my most urgent finding: macOS incompatibility is a deployment-blocking issue. ArchUnit's cross-platform problems with classpath ordering and path separators mirror arch-aware's `grep -oP` and `stat -c` failures. The lesson is clear -- platform divergence erodes trust faster than any other failure mode.

What the Prior Art analysis adds that my analysis missed is the Go and Rust approach of pushing enforcement into the compiler itself, eliminating platform-specific tooling entirely. arch-aware cannot become a compiler, but the principle applies: the fewer external tools arch-aware depends on, the fewer platform-specific failure modes exist. My recommendation for perl-based portable replacements (Section 5.1) is the right direction, but the Prior Art analysis strengthens the case for eventually rewriting the core hooks in a single Python or Node script, which would eliminate all GNU/BSD divergence in one step rather than patching individual commands.

Nx's handling of monorepo environments is also instructive. Nx works inside Docker, CI, and devcontainers because it ships as a Node package with no system-level dependencies. arch-aware's reliance on system-level tools (grep, stat, date, bash) makes it fragile in exactly the minimal container environments I documented in Section 5.5. A single-runtime approach would solve the Docker/Alpine/devcontainer matrix in my tool availability table.

### Operational Lessons Missing from My Analysis

The Prior Art analysis surfaces three operational lessons I did not cover adequately.

First, the "Champion Left" failure pattern (Section 7.1) highlights a bus-factor risk I underestimated. My operational runbook (Section 7) assumes someone can debug shell scripts. The Prior Art evidence shows that when the person who understands the tooling leaves, the team deletes the tool rather than learning it. This argues for investing in self-diagnostic capabilities earlier than I recommended: Level 1 observability (my Section 10) should be a v0.1.1 priority, not a v0.2.0 target, because self-diagnosis reduces the expertise required to operate the tool.

Second, the adoption curve analysis (Prior Art Section 3.4) reveals that Phase 4 (enforcement escalation from warnings to errors) is the critical operational inflection point. My maturity model addresses the technical progression but does not provide operational guidance for when to escalate. A recommendation: the `/arch-aware:health` command should include a "readiness to escalate" indicator based on telemetry data -- if the false positive rate is below 5% and the violation fix rate exceeds 80% over the past 30 sessions, suggest escalating to the next maturity level.

Third, the cross-session violation memory concept (Prior Art Section 10.3) addresses a gap in my telemetry design. My proposed telemetry tracks per-session metrics but does not correlate violations across sessions. Tracking which files repeatedly trigger violations would surface chronic architectural weak points that single-session enforcement misses. This should be added to the telemetry schema as a `violation.file_history` metric that records file paths and violation types across sessions, enabling the health command to identify persistent problem areas.
