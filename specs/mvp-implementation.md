# Spec: MVP Implementation — arch-aware Plugin

**Version:** 0.1.0
**Created:** 2026-03-19
**PRD Reference:** docs/prd.md
**Design Reference:** design/FINAL-DESIGN.md
**Blueprint:** idea/ (canonical plugin structure)
**Status:** Draft

## 1. Overview

Implement the complete arch-aware Claude Code plugin MVP. This includes 3 shell-script hooks, 2 slash commands, a module scanner, 2 auto-loaded rules, 4 skills, 1 subagent, knowledge files, templates, and the plugin manifest. The implementation must incorporate all findings from the FINAL-DESIGN.md cross-expert review, specifically: POSIX portability with perl fallbacks, language-specific import resolution, override mechanism, structured context builder, and visible degradation.

The `idea/` directory serves as the canonical blueprint for plugin structure and file organization. The final plugin ships as `arch-aware/` with the Claude Code plugin directory layout.

### User Story

As a developer using Claude Code on a multi-module project, I want architecture boundary rules enforced in real time during my coding session, so that boundary violations are caught in seconds rather than minutes (CI) or hours (code review).

## 2. Acceptance Criteria

### Platform & Infrastructure

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-001 | Plugin manifest (`.claude-plugin/plugin.json`) is valid JSON and registers the plugin with Claude Code | Must |
| AC-002 | `hooks.json` registers all 3 hooks (SessionStart, PostToolUse, Stop) with correct matchers and sync/async flags | Must |
| AC-003 | All shell scripts use POSIX-portable constructs only — no GNU-specific grep -oP, stat -c, date -d, echo -e | Must |
| AC-004 | A shared platform compatibility library (`scripts/compat.sh`) provides `_grep_pcre()`, `_stat_mtime()`, `_date_epoch()`, `_json_escape()` using perl fallbacks | Must |
| AC-005 | All JSON construction uses `python3 -c 'import json; ...'` with a fallback error if python3 is unavailable | Must |
| AC-006 | All scripts exit 0 regardless of internal errors — hooks must never crash Claude Code | Must |
| AC-007 | `.gitignore` within the plugin excludes ephemeral state (`.cache/`, `.last-violation`, `telemetry.jsonl`) | Must |

### Module Scanner (`scripts/scan-modules.sh`)

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-010 | `detect_project_type()` returns a JSON array of detected build systems, not a single string | Must |
| AC-011 | Gradle scanner parses `settings.gradle` and `settings.gradle.kts`, extracting `include` directives and mapping modules to paths | Must |
| AC-012 | Maven scanner parses root `pom.xml` `<modules>` section and resolves inter-module `<dependency>` references by matching `groupId` | Must |
| AC-013 | npm/pnpm scanner handles both `package.json` `workspaces` array and `pnpm-workspace.yaml`, resolving glob patterns to actual directories | Must |
| AC-014 | Cargo scanner parses `[workspace]` `members` list from `Cargo.toml` and detects `path = "../..."` dependencies | Must |
| AC-015 | Scanner generates language-specific import-to-module mappings for each detected module (e.g., Java package path, npm package name, Rust crate name) | Must |
| AC-016 | Scanner output is valid JSON matching the schema: `{"projectTypes": [...], "modules": [{"name", "path", "deps", "importPatterns"}]}` | Must |
| AC-017 | Scanner handles mixed build systems (e.g., Gradle backend + npm frontend in same repo) by scanning each independently and merging | Must |
| AC-018 | Scanner uses `_grep_pcre()` and `_json_escape()` from compat.sh — no direct grep -oP calls | Must |

### Session Start Hook (`hooks/session-start.sh`)

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-020 | When `.arch-aware/config.json` exists, builds a structured context summary prioritizing boundary rules first, then module graph, then critical paths | Must |
| AC-021 | When `.arch-aware/config.json` does NOT exist, outputs advisory: "arch-aware is installed but not configured. Run /arch-aware:init" | Must |
| AC-022 | Validates config.json at startup — if zero boundary rules parsed, emits visible degradation warning: "[WARN] arch-aware is degraded: config.json appears corrupt" | Must |
| AC-023 | Compares config.json module list against actual build files on disk. If modules exist in config but not on disk (or vice versa), emits staleness warning | Must |
| AC-024 | Reads `.add/config.json` if present to determine maturity level. If ADD not present, defaults to "alpha". Unknown maturity values default to "alpha" with warning | Must |
| AC-025 | Normalizes maturity to lowercase before comparison | Must |
| AC-026 | Caches parsed config to `.arch-aware/.cache/session-config` for fast reads by post-edit hook | Must |
| AC-027 | Output is valid JSON: `{"additionalContext": "<structured markdown>"}` | Must |
| AC-028 | Uses `printf` instead of `echo -e` for all output formatting | Must |
| AC-029 | Checks for config version mismatch against plugin version and emits advisory if different | Should |

### Post-Edit Validate Hook (`hooks/post-edit-validate.sh`)

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-030 | Reads tool invocation JSON from stdin, extracts `file_path` or `path` using `_grep_pcre()` | Must |
| AC-031 | Filters by source file extension: `.java`, `.kt`, `.ts`, `.tsx`, `.js`, `.jsx`, `.rs`, `.go`, `.py` — silently exits for non-source files | Must |
| AC-032 | Checks `ARCH_AWARE_SKIP` environment variable — if set to "1", exits silently | Must |
| AC-033 | Reads cached config from `.arch-aware/.cache/session-config` instead of re-parsing config.json on every edit | Must |
| AC-034 | Determines which module the edited file belongs to using the cached module-to-path map (not by walking directories for build files) | Must |
| AC-035 | Uses language-specific import patterns from the cached import map to match imports against module boundaries | Must |
| AC-036 | Checks for inline `// arch-aware:allow` and `// arch-aware:disable` comments before flagging violations | Must |
| AC-037 | Deduplicates violations using `.arch-aware/.last-violation` state file — same file+rule combination is not repeated within a session | Must |
| AC-038 | Scales output by maturity: POC=`[INFO]` (advisory), Alpha=`[WARN]`, Beta=`[BLOCK]`, GA=`[BLOCK] (strict)` — all using text prefixes, no emoji | Must |
| AC-039 | Every violation message includes: severity prefix, violation type, file:line, rule name/reason, and actionable fix suggestion | Must |
| AC-040 | Uses `grep -F` (fixed string) for module name matching to prevent shell injection via config-derived values | Must |
| AC-041 | Validates that `FILE_PATH` starts with the project root (or is relative within it) to prevent path traversal | Should |
| AC-042 | Detects shared contract modifications (public interface, export type, pub trait, etc.) and flags with consumer list | Must |
| AC-043 | Detects potential circular dependency introduction when importing from a module that depends on the current module | Must |
| AC-044 | Logs violation/skip/error events to `.arch-aware/telemetry.jsonl` (append-only, local-only) | Should |
| AC-045 | Total execution time per invocation < 300ms for projects with up to 30 modules | Must |

### Stop Check Hook (`hooks/stop-check.sh`)

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-050 | Runs asynchronously (non-blocking) as configured in hooks.json | Must |
| AC-051 | Compares build file modification times against `.arch-aware/last-scan.json` timestamp using `_stat_mtime()` | Must |
| AC-052 | If build files changed since last scan, emits advisory to run `/arch-aware:scan` | Must |
| AC-053 | If architecture map is >7 days old, emits staleness warning with escalating urgency (different message than previous sessions) | Should |
| AC-054 | Checks multiple build file types: `settings.gradle`, `settings.gradle.kts`, `pom.xml`, `pnpm-workspace.yaml`, `Cargo.toml`, `go.work`, `package.json` | Must |

### Init Command (`commands/init.md`)

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-060 | Detects ADD integration by checking for `.add/config.json` and reads maturity level | Must |
| AC-061 | Runs `scan-modules.sh` to auto-detect all build systems and modules | Must |
| AC-062 | Conducts a 1-question interview: "Which modules should NEVER depend on each other?" | Must |
| AC-063 | Supports `--defaults` flag for zero-question setup with heuristic rules (no circular deps, shared modules by naming convention) | Must |
| AC-064 | Generates `.arch-aware/config.json` with: version, projectTypes, modules (with import patterns), boundaryRules, sharedModules, criticalPaths, scanOptions | Must |
| AC-065 | Generates `docs/architecture.md` from template with populated module inventory, dependency graph, boundary rules | Must |
| AC-066 | Generates `.arch-aware/last-scan.json` with timestamp and stats | Must |
| AC-067 | Creates `.arch-aware/.cache/` directory for session state | Must |
| AC-068 | If ADD present, appends architecture summary to `.add/learnings.md` and updates CLAUDE.md to reference `docs/architecture.md` | Should |
| AC-069 | Output includes commit guidance: "Consider committing .arch-aware/ and docs/architecture.md to git" | Must |
| AC-070 | Init output includes summary: modules found, dependencies mapped, boundary rules, time to complete | Must |

### Scan Command (`commands/scan.md`)

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-075 | Re-runs `scan-modules.sh` and regenerates `docs/architecture.md` | Must |
| AC-076 | Preserves manually-added boundary rules in `.arch-aware/config.json` while updating module list | Must |
| AC-077 | Updates `.arch-aware/last-scan.json` with new timestamp and stats | Must |
| AC-078 | Scales analysis depth by maturity: POC=modules+deps, Alpha=+shared contracts, Beta=+cycle detection+transitive, GA=+full impact graph | Should |
| AC-079 | Detects and flags circular dependencies with resolution suggestions | Must |
| AC-080 | If ADD present, appends scan summary to `.add/learnings.md` with delta from previous scan | Should |

### Rules (auto-loaded by Claude Code)

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-085 | `rules/architecture-compliance.md` has correct `paths` frontmatter matching source files and build files | Must |
| AC-086 | `rules/architecture-compliance.md` instructs Claude to check `docs/architecture.md` before adding cross-module imports | Must |
| AC-087 | `rules/architecture-compliance.md` includes maturity-scaled enforcement (advisory at POC/Alpha, enforced at Beta, strict at GA) | Must |
| AC-088 | `rules/architecture-learning.md` has correct `paths` frontmatter matching learnings, architecture docs, and config | Must |
| AC-089 | `rules/architecture-learning.md` defines auto-checkpoint triggers and format for `.add/learnings.md` | Must |

### Skills

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-090 | `skills/arch-context/SKILL.md` auto-invokes for cross-module work, loads architecture map + boundary rules + critical paths | Must |
| AC-091 | `skills/arch-scan/SKILL.md` performs comprehensive architecture scan with cycle detection | Must |
| AC-092 | `skills/arch-guard/SKILL.md` validates proposed changes against boundary rules before implementation | Must |
| AC-093 | `skills/arch-drift/SKILL.md` detects undocumented deps, phantom modules, boundary erosion, contract sprawl, dead modules | Should |
| AC-094 | All skills reference the correct paths for config, architecture doc, and ADD integration files | Must |

### Agent

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-095 | `agents/arch-reviewer.md` operates as an independent reviewer with Sonnet model | Should |
| AC-096 | Agent uses trust-but-verify pattern: reads architecture map and boundary rules, reviews changed files, reports findings without modifying code | Should |

### Knowledge & Templates

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-100 | `knowledge/global.md` covers: dependency direction, shared module discipline, circular dependency resolution, module boundaries, critical paths, architecture-as-code | Must |
| AC-101 | `knowledge/global.md` includes ADD integration notes for spec/plan/TDD/verify/retro phases | Must |
| AC-102 | `templates/architecture.md` uses mustache-style placeholders for all dynamic sections | Must |
| AC-103 | `templates/config.json` provides a complete schema example with boundary rules, shared modules, critical paths, import maps, scan options | Must |
| AC-104 | `templates/drift-report.md` structures drift findings with categories, severity, and ADD retro integration | Should |

### Override Mechanism

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-110 | `ARCH_AWARE_SKIP=1` environment variable bypasses all post-edit validation for the session | Must |
| AC-111 | Per-line suppression: `// arch-aware:allow` comment on the import line suppresses that specific violation | Must |
| AC-112 | Per-file suppression: `// arch-aware:disable` comment at the top of a file disables all checks for that file | Must |
| AC-113 | Config-level exceptions: `boundaryRules[].exceptions[]` with `file`, `reason`, and optional `expires` date | Should |
| AC-114 | All bypasses are logged to `.arch-aware/telemetry.jsonl` for later review | Should |

### Error Messages

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-120 | Boundary violation format: `[SEVERITY] BOUNDARY: {from} cannot import from {to}\n  File: {path}:{line}\n  Rule: "{reason}"\n  Fix: {suggestion}` | Must |
| AC-121 | Circular dependency format: `[SEVERITY] CIRCULAR: {module-a} imports from {module-b}, but {module-b} depends on {module-a}\n  Cycle: {path}\n  Fix: {suggestion}` | Must |
| AC-122 | Shared contract format: `[INFO] SHARED CONTRACT CHANGED: {file}\n  Consumed by: {consumers}\n  {guidance}` | Must |
| AC-123 | Degraded operation format: `[WARN] arch-aware is degraded: {reason}\n  {remediation}` | Must |
| AC-124 | All messages use text-based severity prefixes (`[INFO]`, `[WARN]`, `[BLOCK]`) — no emoji | Must |

## 3. User Test Cases

### TC-001: First-Run Magic Moment (Gradle)

**Precondition:** A Gradle multi-module project with 3+ modules and no `.arch-aware/` directory
**Steps:**
1. Install the plugin: `claude --plugin-dir ./arch-aware`
2. Start a new Claude Code session — observe session-start output
3. Run `/arch-aware:init`
4. Answer the boundary question (e.g., "api and batch should never depend on each other")
5. Ask Claude to add an import from batch module into api module
6. Observe the post-edit-validate hook output
**Expected Result:** Boundary violation caught within 10 minutes of init. Message includes `[WARN] BOUNDARY:`, file location, rule reason, and fix suggestion.
**Maps to:** TBD

### TC-002: First-Run Magic Moment (npm workspaces)

**Precondition:** An npm/pnpm workspace project with 3+ packages
**Steps:**
1. Install and init as above
2. Define boundary rules
3. Edit a file to import from a forbidden package
**Expected Result:** Violation caught with npm-specific import pattern matching (e.g., `import { X } from '@scope/forbidden-package'`)
**Maps to:** TBD

### TC-003: Override — Environment Variable

**Precondition:** Plugin initialized with boundary rules active
**Steps:**
1. Set `ARCH_AWARE_SKIP=1` environment variable
2. Edit a file adding a forbidden import
**Expected Result:** No violation output. Silent exit.
**Maps to:** TBD

### TC-004: Override — Inline Comment

**Precondition:** Plugin initialized with boundary rules active
**Steps:**
1. Add an import with `// arch-aware:allow` on the same line
**Expected Result:** That specific import is not flagged, but other violations in the same file are.
**Maps to:** TBD

### TC-005: Graceful Degradation — No Config

**Precondition:** Plugin installed, but `.arch-aware/config.json` does not exist
**Steps:**
1. Start a new session
**Expected Result:** Session-start outputs: "arch-aware is installed but not configured. Run /arch-aware:init"
**Maps to:** TBD

### TC-006: Graceful Degradation — Corrupt Config

**Precondition:** `.arch-aware/config.json` exists but contains invalid JSON or zero boundary rules
**Steps:**
1. Start a new session
**Expected Result:** `[WARN] arch-aware is degraded: config.json appears corrupt (0 boundary rules parsed).`
**Maps to:** TBD

### TC-007: Stale Architecture Warning

**Precondition:** `settings.gradle` modified after last scan timestamp in `last-scan.json`
**Steps:**
1. Modify `settings.gradle` to add a new module include
2. End the session (trigger stop hook)
**Expected Result:** Advisory: "Build files changed since last architecture scan. Run /arch-aware:scan"
**Maps to:** TBD

### TC-008: Mixed Build Systems

**Precondition:** Project with both `settings.gradle.kts` and `package.json` workspaces
**Steps:**
1. Run `/arch-aware:init`
**Expected Result:** Scanner detects both build systems: `"projectTypes": ["gradle", "npm"]`. Modules from both systems appear in config.
**Maps to:** TBD

### TC-009: Deduplication

**Precondition:** Boundary violation already flagged for file X, rule Y in current session
**Steps:**
1. Edit file X again, still containing the same violation
**Expected Result:** Violation is NOT re-emitted. `.last-violation` state prevents duplicate.
**Maps to:** TBD

### TC-010: macOS Compatibility

**Precondition:** Running on stock macOS (BSD grep, BSD stat, BSD date)
**Steps:**
1. Run `scan-modules.sh` on a Gradle project
2. Start a session (session-start.sh)
3. Edit a file (post-edit-validate.sh)
4. End session (stop-check.sh)
**Expected Result:** All operations complete without errors. Perl fallbacks used transparently.
**Maps to:** TBD

### TC-011: Maturity Scaling

**Precondition:** Plugin initialized, `.add/config.json` exists with `"level": "beta"`
**Steps:**
1. Edit a file adding a forbidden import
**Expected Result:** Output uses `[BLOCK]` prefix instead of `[WARN]`. Message says enforcement is active at beta maturity.
**Maps to:** TBD

### TC-012: Init with --defaults

**Precondition:** Gradle multi-module project, no `.arch-aware/`
**Steps:**
1. Run `/arch-aware:init --defaults`
**Expected Result:** Zero questions asked. Heuristic boundary rules applied (no circular deps, shared modules detected by naming convention). Config and architecture doc generated.
**Maps to:** TBD

### TC-013: Shared Contract Modification Detection

**Precondition:** Plugin initialized, file is in a shared module
**Steps:**
1. Edit a shared module file to add a new `public interface`
**Expected Result:** `[INFO] SHARED CONTRACT CHANGED: {file} in shared module '{module}'. Consumed by: {list of consumer modules}.`
**Maps to:** TBD

## 4. Data Model

### `.arch-aware/config.json` (Project Config)

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| version | string | Yes | Plugin version that generated this config |
| projectTypes | string[] | Yes | Detected build systems (e.g., ["gradle", "npm"]) |
| modules | Module[] | Yes | Array of detected modules |
| boundaryRules | BoundaryRule[] | Yes | Forbidden and allowed dependency rules |
| sharedModules | string[] | Yes | Module names that serve as shared/common layers |
| criticalPaths | CriticalPath[] | No | Named sequences of module interactions to protect |
| architectureStyle | string | No | e.g., "layered", "hexagonal", "feature-sliced" |
| addIntegration | boolean | Yes | Whether ADD is detected and integrated |
| scanOptions | ScanOptions | Yes | Paths to exclude, max depth, etc. |
| importMaps | ImportMap | Yes | Language-specific module-to-import-path mappings |

### Module

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| name | string | Yes | Module identifier |
| path | string | Yes | Relative path from project root |
| deps | string[] | Yes | Direct dependencies on sibling modules |
| importPatterns | object | Yes | Language -> import path (e.g., `{"java": "com.example.api", "kotlin": "com.example.api"}`) |

### BoundaryRule

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| from | string | Yes | Source module name (or "*" for all) |
| cannotImport | string[] | No | Modules this source cannot import from |
| canImport | string[] | No | Modules this source CAN import from (whitelist) |
| reason | string | No | Human-readable explanation of the rule |
| exceptions | Exception[] | No | Per-file exceptions with reason and optional expiry |

### Exception

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| file | string | Yes | Relative file path |
| reason | string | Yes | Why this exception exists |
| expires | string | No | ISO date after which this exception should be reviewed |

### CriticalPath

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| name | string | Yes | Human-readable path name |
| modules | string[] | Yes | Ordered list of modules in the path |
| verificationNotes | string | No | How to verify this path is intact |

### `.arch-aware/last-scan.json`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| timestamp | string | Yes | ISO-8601 timestamp of last scan |
| moduleCount | number | Yes | Number of modules detected |
| dependencyCount | number | Yes | Number of inter-module dependencies |
| violations | number | Yes | Boundary violations found during scan |
| cycles | string[][] | Yes | List of circular dependency chains |
| projectTypes | string[] | Yes | Build systems detected |

### `.arch-aware/.cache/session-config`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| moduleMap | object | Yes | Module name -> path mapping for fast lookup |
| pathToModule | object | Yes | Path prefix -> module name reverse mapping |
| importMap | object | Yes | Module name -> {language: import_pattern} |
| boundaryRules | object[] | Yes | Pre-parsed boundary rules |
| sharedModules | string[] | Yes | Shared module names |
| maturity | string | Yes | Resolved maturity level (lowercase) |
| pluginVersion | string | Yes | Version of the plugin that wrote the cache |

### `.arch-aware/telemetry.jsonl`

Each line is a JSON object:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| ts | string | Yes | ISO-8601 timestamp |
| hook | string | Yes | Which hook (session-start, post-edit, stop) |
| event | string | Yes | Event type (violation, skip, error, bypass, invoke) |
| detail | object | No | Event-specific data (module, rule, file, latency_ms) |

## 5. Plugin File Structure

No API — this is a Claude Code plugin. The "contract" is the file structure:

```
arch-aware/
├── .claude-plugin/
│   └── plugin.json              # Plugin manifest
├── commands/
│   ├── init.md                  # /arch-aware:init
│   └── scan.md                  # /arch-aware:scan
├── skills/
│   ├── arch-context/
│   │   └── SKILL.md             # Auto-invoked for cross-module work
│   ├── arch-scan/
│   │   └── SKILL.md             # Comprehensive architecture scan
│   ├── arch-guard/
│   │   └── SKILL.md             # Pre-implementation validation
│   └── arch-drift/
│       └── SKILL.md             # Drift detection
├── agents/
│   └── arch-reviewer.md         # Independent architecture reviewer
├── hooks/
│   ├── hooks.json               # Hook registration
│   ├── session-start.sh         # SessionStart: context injection
│   ├── post-edit-validate.sh    # PostToolUse: boundary validation
│   └── stop-check.sh           # Stop: staleness check
├── rules/
│   ├── architecture-compliance.md  # Auto-loaded boundary enforcement
│   └── architecture-learning.md    # Auto-loaded knowledge cascade
├── knowledge/
│   └── global.md                # Tier 1 architecture best practices
├── templates/
│   ├── architecture.md          # Architecture doc template
│   ├── config.json              # Config schema/example template
│   └── drift-report.md          # Drift report template
├── scripts/
│   ├── compat.sh                # Platform compatibility layer (NEW)
│   └── scan-modules.sh          # Module scanner
├── reports/
│   └── README.md                # Report output directory
└── README.md                    # Plugin documentation
```

## 6. Edge Cases

| Case | Expected Behavior |
|------|-------------------|
| Project has no build files (not multi-module) | Scanner returns `{"projectTypes": [], "modules": []}`. Init advises: "No multi-module project detected. arch-aware works best with multi-module projects." |
| Module in config.json no longer exists on disk | Session-start emits: `[WARN] Module '{name}' in config but directory not found. Run /arch-aware:scan.` |
| Module on disk not in config.json | Session-start emits: `[INFO] Directory '{path}' contains build file but is not in arch-aware config.` |
| Edited file is not inside any known module | post-edit-validate exits silently (no module context to validate against) |
| `grep -P` not available (macOS) | `_grep_pcre()` transparently falls back to `perl -nle` |
| `python3` not available | JSON construction falls back to careful printf/heredoc with explicit error |
| Import matches module name but is actually an external dependency | Import maps use full qualified paths (e.g., `com.example.api` not just `api`) to minimize false positives |
| Very large module count (30+) | Session-start compresses context to boundary rules + critical paths only, skipping full module inventory |
| Concurrent /arch-aware:scan from multiple sessions | Last writer wins; no file locking. Acceptable at MVP. |
| `settings.gradle` uses programmatic includes (not literal strings) | Scanner warns: "Could not parse all includes. {N} modules detected. Run /arch-aware:scan for Claude-assisted scan." |
| config.json has uppercase maturity value (e.g., "BETA") | Normalized to lowercase before comparison |
| config.json has unknown maturity value | Defaults to "alpha" with `[WARN] Unknown maturity '{value}', defaulting to alpha` |
| telemetry.jsonl exceeds 1MB | Session-start rotates to `.jsonl.1`. Total budget: 2MB. |
| `set -e` with grep returning no matches | All grep calls guarded with `|| true` where zero matches is valid |

## 7. Dependencies

- **Bash** (POSIX-compatible) — available on all target platforms
- **Perl 5.x** — available on all macOS and Linux systems, used for PCRE fallbacks
- **python3** — used for reliable JSON construction; fallback error if unavailable
- **Claude Code** — plugin host runtime
- **idea/ directory** — blueprint for file structure and initial content

## 8. Implementation Notes

### Critical Design Decisions from FINAL-DESIGN.md

1. **D01**: Use perl fallbacks for portability, not jq/python3 as primary
2. **D02**: Reduce init interview from 3-5 questions to 1 essential question
3. **D03**: GA maturity warns-and-confirms, never hard-blocks
4. **D04**: Replace `head -80` with structured context builder
5. **D05**: Ship override mechanism in MVP
6. **D06**: Support mixed build systems in MVP
7. **D07**: Use text-based severity prefixes, not emoji
8. **D08**: Standalone-first positioning, ADD as optional enhancement

### Risk Mitigations (from FINAL-DESIGN.md Risk Register)

- **R01** (macOS incompat): compat.sh with perl fallbacks — MVP gate
- **R02** (JSON fragility): python3 -c for JSON construction — MVP gate
- **R03** (Import false negatives): Language-specific import maps — MVP gate
- **R04** (No escape hatch): Override mechanism — MVP gate
- **R05** (Stale config): Module existence check at session start
- **R06** (Corrupt config): Config validation with visible degradation
- **R09** (Latency): Config caching at session start
- **R10** (Mixed build systems): detect_project_type returns list
- **R11** (set -e grep crash): `|| true` guards on all grep calls
- **R12** (Duplicate warnings): .last-violation deduplication
- **R14** (Shell injection): grep -F for module matching

### Build Order (from FINAL-DESIGN.md Section 8)

1. Platform compatibility layer (`scripts/compat.sh`)
2. Module scanner (`scripts/scan-modules.sh`)
3. Init command (`commands/init.md`)
4. Session-start hook (`hooks/session-start.sh`)
5. Post-edit-validate hook (`hooks/post-edit-validate.sh`)
6. Stop-check hook (`hooks/stop-check.sh`)
7. Supporting files (rules, knowledge, templates, plugin manifest, hooks.json)
8. Skills and agent
9. Testing

## 9. Revision History

| Date | Version | Author | Changes |
|------|---------|--------|---------|
| 2026-03-19 | 0.1.0 | peterpawluk | Initial spec synthesized from FINAL-DESIGN.md + idea/ blueprint |
