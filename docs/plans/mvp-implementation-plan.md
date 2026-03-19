# Implementation Plan: arch-aware MVP

**Spec Version:** 0.1.0 (specs/mvp-implementation.md)
**Design Reference:** design/FINAL-DESIGN.md
**Blueprint:** idea/ (canonical structure)
**Created:** 2026-03-19
**Team Size:** Solo (1 developer + Claude autonomous)
**Estimated Duration:** 8-11 days

## Overview

Implement the complete arch-aware Claude Code plugin MVP: 3 hooks, 2 commands, 1 module scanner, 2 rules, 4 skills, 1 agent, knowledge files, templates, and plugin manifest. The `idea/` directory serves as the blueprint — each file is rewritten to incorporate all findings from the 6-expert FINAL-DESIGN.md review.

## Objectives

- Deliver the magic moment: first boundary violation caught in <10 minutes
- All shell scripts POSIX-portable with perl fallbacks (macOS-first)
- Language-specific import resolution (not naive grep)
- Override mechanism at all 4 levels
- Visible degradation, never silent failure

## Success Criteria

- [ ] All 46 "Must" acceptance criteria pass
- [ ] All 13 test cases verifiable manually
- [ ] All 3 hooks fire correctly in a Claude Code session
- [ ] Module detection works for Gradle, Maven, npm/pnpm, Cargo
- [ ] Boundary violation caught within 10 minutes of init
- [ ] <300ms per-edit validation on 30-module project
- [ ] Override mechanism prevents false-positive blocking
- [ ] macOS stock (BSD tools) works without errors
- [ ] ShellCheck passes on all .sh files

---

## Phase 0: Plugin Scaffold & Platform Layer

Foundation work. Everything else depends on this.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-001 | Create `arch-aware/.claude-plugin/plugin.json` manifest | AC-001 | 30min | — |
| TASK-002 | Create `arch-aware/hooks/hooks.json` with 3 hook registrations | AC-002 | 30min | — |
| TASK-003 | Create `arch-aware/scripts/compat.sh` — platform compatibility layer with `_grep_pcre()`, `_stat_mtime()`, `_date_epoch()`, `_json_escape()`, `_json_build()` using perl fallbacks | AC-003, AC-004, AC-005, AC-028 | 3h | — |
| TASK-004 | Create `arch-aware/.gitignore` for ephemeral state | AC-007 | 15min | — |
| TASK-005 | Scaffold full directory structure matching idea/ blueprint | — | 30min | — |

**Phase Duration:** ~4.5 hours (1 day)
**Blockers:** None
**Critical Path:** TASK-003 (compat.sh) — all hooks and scanner depend on it

### TASK-003 Detail: `scripts/compat.sh`

This is the most important foundation piece. Per FINAL-DESIGN.md Section 6:

```bash
# Functions to implement:
_grep_pcre()     # grep -oP replacement using perl -nle
_stat_mtime()    # stat -c %Y replacement using perl
_date_epoch()    # date -d replacement using perl Time::Local
_json_escape()   # Escape string for JSON embedding
_json_build()    # Build JSON objects using python3 -c 'import json; ...'
_log_telemetry() # Append JSONL to telemetry file
_read_json_field() # Extract field from JSON without jq
```

All scripts source this file: `source "$(dirname "$0")/compat.sh"` or `source "${PLUGIN_ROOT}/scripts/compat.sh"`.

Test on macOS stock (BSD grep, BSD stat, BSD date) — this is a **MVP gate** per R01.

---

## Phase 1: Module Scanner

The scanner is the data source for everything else.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-010 | Rewrite `scan-modules.sh` — multi-type detection returning JSON array | AC-010, AC-016, AC-017, AC-018 | 2h | TASK-003 |
| TASK-011 | Gradle scanner — parse settings.gradle(.kts) includes + build.gradle project deps + import pattern generation | AC-011, AC-015 | 2h | TASK-010 |
| TASK-012 | Maven scanner — parse pom.xml modules + inter-module deps by groupId + import pattern generation | AC-012, AC-015 | 2h | TASK-010 |
| TASK-013 | npm/pnpm scanner — parse workspaces array + pnpm-workspace.yaml + resolve globs + import pattern generation | AC-013, AC-015 | 2h | TASK-010 |
| TASK-014 | Cargo scanner — parse workspace members + path deps + import pattern generation (crate names) | AC-014, AC-015 | 1.5h | TASK-010 |

**Phase Duration:** ~9.5 hours (1.5 days)
**Blockers:** TASK-003 must be complete
**Critical Path:** TASK-010 (framework) → TASK-011-014 (scanners can be written in parallel but tested sequentially)

### Scanner Output Schema (per AC-016)

```json
{
  "projectTypes": ["gradle", "npm"],
  "modules": [
    {
      "name": "api",
      "path": "api",
      "deps": ["shared", "domain"],
      "importPatterns": {
        "java": "com.example.api",
        "kotlin": "com.example.api"
      }
    }
  ]
}
```

### Import Pattern Generation (per AC-015, R03)

This is the critical differentiator from the idea/ prototype (which used naive `grep "import.*${MODULE_NAME}"`):

| Build System | Import Pattern Strategy |
|---|---|
| **Gradle** | Read `group` from build.gradle → `{group}.{module-name}` (Java/Kotlin package) |
| **Maven** | Read `<groupId>` + `<artifactId>` → `{groupId}.{artifactId}` |
| **npm/pnpm** | Read `name` from package.json → exact package name (e.g., `@scope/pkg`) |
| **Cargo** | Module directory name as crate name (with `-` → `_` conversion) |

---

## Phase 2: Init Command

The onboarding experience — must deliver time-to-value in <10 minutes.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-020 | Rewrite `commands/init.md` — ADD detection, scan invocation, 1-question interview, --defaults flag | AC-060, AC-061, AC-062, AC-063 | 3h | TASK-010 |
| TASK-021 | Config generation — `.arch-aware/config.json` with modules, import maps, boundary rules, scan options | AC-064 | 2h | TASK-020 |
| TASK-022 | Architecture doc generation — `docs/architecture.md` from template with populated data | AC-065 | 1.5h | TASK-020 |
| TASK-023 | Last-scan metadata — `.arch-aware/last-scan.json` + `.arch-aware/.cache/` directory creation | AC-066, AC-067 | 30min | TASK-020 |
| TASK-024 | ADD integration in init — append to learnings, update CLAUDE.md reference | AC-068 | 1h | TASK-020 |
| TASK-025 | Init output — summary with module count, deps, rules, commit guidance | AC-069, AC-070 | 30min | TASK-021, TASK-022 |

**Phase Duration:** ~8.5 hours (1.5 days)
**Blockers:** Scanner (Phase 1) must be complete
**Key Decision (D02):** Only 1 interview question: "Which modules should NEVER depend on each other?" Everything else is auto-detected or deferred to progressive disclosure.

### Config Template (per AC-064)

The generated config must include these sections (evolved from `idea/templates/config.json`):

```json
{
  "version": "0.1.0",
  "projectTypes": ["gradle"],
  "modules": [/* from scanner output */],
  "boundaryRules": [/* from interview + heuristics */],
  "sharedModules": [/* auto-detected by naming: shared, common, core */],
  "criticalPaths": [],
  "architectureStyle": null,
  "addIntegration": true,
  "importMaps": {/* from scanner import pattern generation */},
  "scanOptions": {
    "excludePaths": ["**/test/**", "**/build/**", "**/target/**", "**/node_modules/**"],
    "maxDepth": 5,
    "includeTestModules": false
  }
}
```

---

## Phase 3: Session-Start Hook

Context injection — Claude sees architecture before the first message.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-030 | Rewrite `hooks/session-start.sh` — structured context builder (not head -80) | AC-020, AC-027, AC-028 | 3h | TASK-003, TASK-021 |
| TASK-031 | "Not configured" advisory when no config.json | AC-021 | 30min | TASK-030 |
| TASK-032 | Config validation — detect zero boundary rules, emit degradation warning | AC-022, AC-023 | 1h | TASK-030 |
| TASK-033 | Maturity detection — read .add/config.json, normalize to lowercase, default to alpha, warn on unknown | AC-024, AC-025 | 1h | TASK-030 |
| TASK-034 | Config caching — write `.arch-aware/.cache/session-config` with module map, path-to-module, import map, boundary rules, maturity | AC-026 | 2h | TASK-030 |
| TASK-035 | Version check — compare config version vs plugin version, emit advisory if mismatch | AC-029 | 30min | TASK-030 |

**Phase Duration:** ~8 hours (1.5 days)
**Blockers:** compat.sh (TASK-003) and config format (TASK-021) must be complete

### Context Builder Design (per D04)

Replace `head -80` from idea/ prototype with structured priority output:

```
## Architecture Context (auto-injected by arch-aware)

### Boundary Rules (N active)
- api CANNOT import from: batch — "independent entry points"
- prescribing CANNOT import from: pharmacy — "separate bounded contexts"

### Critical Paths
- prescribing-workflow: api → prescribing → pharmacy → shared

### Module Graph (N modules, M dependencies)
api → [shared, domain]
service → [shared, domain, api]
batch → [shared, domain]
shared → []

### Status
Maturity: alpha | Last scan: 2026-03-19 | Boundary rules: 3 | Modules: 5
```

**Key:** Boundary rules FIRST (most actionable), module graph LAST (reference). This ensures boundary rules survive context compression.

### Session Config Cache Schema (per AC-026)

```json
{
  "moduleMap": {"api": "api/", "shared": "shared/"},
  "pathToModule": {"api/": "api", "shared/": "shared"},
  "importMap": {"api": {"java": "com.example.api"}, "shared": {"java": "com.example.shared"}},
  "boundaryRules": [{"from": "api", "cannotImport": ["batch"], "reason": "..."}],
  "sharedModules": ["shared"],
  "maturity": "alpha",
  "pluginVersion": "0.1.0"
}
```

---

## Phase 4: Post-Edit Validate Hook

The magic moment — real-time boundary enforcement.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-040 | Rewrite `hooks/post-edit-validate.sh` — stdin parsing, extension filter, skip check | AC-030, AC-031, AC-032, AC-006 | 2h | TASK-003, TASK-034 |
| TASK-041 | Module resolution from cached config — path-to-module lookup instead of directory walking | AC-033, AC-034 | 1.5h | TASK-040, TASK-034 |
| TASK-042 | Language-specific import matching — use import patterns from cache, grep -F for safety | AC-035, AC-040 | 3h | TASK-041 |
| TASK-043 | Override recognition — ARCH_AWARE_SKIP env var, inline `// arch-aware:allow`, `// arch-aware:disable` | AC-032, AC-036, AC-110, AC-111, AC-112 | 2h | TASK-040 |
| TASK-044 | Deduplication — .last-violation state file, suppress same file+rule repeats | AC-037 | 1h | TASK-042 |
| TASK-045 | Maturity-scaled output — text prefixes [INFO]/[WARN]/[BLOCK], no emoji, actionable messages | AC-038, AC-039, AC-120, AC-121, AC-122, AC-123, AC-124 | 2h | TASK-042 |
| TASK-046 | Shared contract detection — identify public interface/export type/pub trait modifications | AC-042 | 1.5h | TASK-041 |
| TASK-047 | Circular dependency detection — check if importing from a module that depends on current module | AC-043 | 1h | TASK-041 |
| TASK-048 | Path validation — verify FILE_PATH is within project root | AC-041 | 30min | TASK-040 |
| TASK-049 | Telemetry logging — append violation/skip/error events to telemetry.jsonl | AC-044, AC-114 | 1h | TASK-040 |

**Phase Duration:** ~15.5 hours (2.5 days)
**Blockers:** Session-start hook (Phase 3) must be complete for cache format
**Critical Path:** TASK-040 → TASK-041 → TASK-042 → TASK-044/TASK-045 (sequential core logic)

### Import Matching Strategy (per R03, AC-035)

The idea/ prototype used `grep -n "import.*${BANNED_MODULE}"` — this catches ~15% of real violations. The rewrite uses cached import patterns:

```bash
# For Java/Kotlin (module "api" with pattern "com.example.api"):
# Match: import com.example.api.SomeClass
# Match: import com.example.api.*
grep -F "com.example.api" "$FILE_PATH"

# For TypeScript/JavaScript (module "@myapp/billing"):
# Match: import { X } from '@myapp/billing'
# Match: import * as billing from "@myapp/billing"
# Match: require('@myapp/billing')
grep -F "@myapp/billing" "$FILE_PATH"

# For Rust (crate "billing"):
# Match: use billing::SomeType
# Match: extern crate billing
grep -F "billing::" "$FILE_PATH"
```

**grep -F** (fixed string) prevents shell injection from config-derived values (R14).

### Performance Target (per AC-045)

<300ms per invocation. Achieved by:
1. Reading cached config from `.cache/session-config` (not re-parsing config.json)
2. Path-to-module lookup table (not walking directories for build files)
3. grep -F for fast fixed-string matching
4. Early exits: extension filter, ARCH_AWARE_SKIP, no-config, no-module

---

## Phase 5: Stop Check Hook

Lightweight — staleness advisories at session end.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-050 | Rewrite `hooks/stop-check.sh` — build file mtime check using `_stat_mtime()`, 7-day staleness | AC-050, AC-051, AC-052, AC-053, AC-054 | 2h | TASK-003 |

**Phase Duration:** ~2 hours
**Blockers:** compat.sh only (TASK-003). Can run in parallel with Phase 3/4.

### Build Files to Check (per AC-054)

```bash
BUILD_FILES=(
  "settings.gradle" "settings.gradle.kts"
  "pom.xml"
  "pnpm-workspace.yaml" "package.json"
  "Cargo.toml"
  "go.work"
)
```

---

## Phase 6: Scan Command

Re-scan and regenerate — the refresh workflow.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-060 | Rewrite `commands/scan.md` — re-invoke scanner, regenerate architecture.md, preserve manual rules | AC-075, AC-076, AC-077 | 2h | TASK-010, TASK-022 |
| TASK-061 | Maturity-scaled analysis depth — POC=basic, Alpha=+shared, Beta=+cycles, GA=+full impact | AC-078 | 1h | TASK-060 |
| TASK-062 | Circular dependency detection and reporting with resolution suggestions | AC-079 | 1.5h | TASK-060 |
| TASK-063 | ADD integration — append scan delta to learnings.md | AC-080 | 30min | TASK-060 |

**Phase Duration:** ~5 hours (1 day)
**Blockers:** Scanner (Phase 1) and architecture doc template (TASK-022)

---

## Phase 7: Rules, Knowledge, Templates

Supporting files that shape Claude's behavior.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-070 | Rewrite `rules/architecture-compliance.md` — correct paths frontmatter, maturity scaling, cross-module import check | AC-085, AC-086, AC-087 | 1h | — |
| TASK-071 | Rewrite `rules/architecture-learning.md` — correct paths frontmatter, auto-checkpoint triggers, format | AC-088, AC-089 | 1h | — |
| TASK-072 | Rewrite `knowledge/global.md` — full coverage of architecture principles + ADD integration notes | AC-100, AC-101 | 1.5h | — |
| TASK-073 | Update `templates/architecture.md` — mustache-style placeholders for all sections | AC-102 | 1h | — |
| TASK-074 | Update `templates/config.json` — complete schema example with import maps, exceptions, scan options | AC-103 | 1h | — |
| TASK-075 | Update `templates/drift-report.md` — categories, severity, ADD retro integration | AC-104 | 30min | — |

**Phase Duration:** ~6 hours (1 day)
**Blockers:** None — can run in parallel with Phase 3-6
**Note:** These are markdown rewrites incorporating FINAL-DESIGN.md findings. The idea/ versions are the starting point but need significant updates.

---

## Phase 8: Skills & Agent

Claude's on-demand analysis capabilities.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-080 | Rewrite `skills/arch-context/SKILL.md` — correct file references, enforcement rules, ADD integration | AC-090, AC-094 | 1.5h | — |
| TASK-081 | Rewrite `skills/arch-scan/SKILL.md` — comprehensive scan with cycle detection, correct tool list | AC-091, AC-094 | 1.5h | — |
| TASK-082 | Rewrite `skills/arch-guard/SKILL.md` — pre-implementation validation, maturity-scaled response | AC-092, AC-094 | 1.5h | — |
| TASK-083 | Rewrite `skills/arch-drift/SKILL.md` — 5 drift categories, report generation, retro integration | AC-093, AC-094 | 1.5h | — |
| TASK-084 | Rewrite `agents/arch-reviewer.md` — trust-but-verify, Sonnet model, structured report | AC-095, AC-096 | 1h | — |

**Phase Duration:** ~7 hours (1 day)
**Blockers:** None — can run in parallel with Phase 3-6
**Note:** Skills and agent are markdown files. They reference the config/architecture doc paths that are finalized in earlier phases, but the content itself is independent.

---

## Phase 9: README & Documentation

Public-facing documentation.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-090 | Write final `README.md` — standalone-first positioning (D08), install, quick start, ADD integration, commands, skills, how it works | — | 2h | All phases |
| TASK-091 | Write `reports/README.md` | — | 15min | — |

**Phase Duration:** ~2.25 hours
**Blockers:** TASK-090 should be last (needs full picture)

---

## Phase 10: Testing & Validation

Verify the magic moment end-to-end.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-100 | ShellCheck all .sh files — fix any warnings | — | 1h | All .sh tasks |
| TASK-101 | macOS compatibility test — run all hooks on stock macOS, verify perl fallbacks | TC-010 | 2h | All .sh tasks |
| TASK-102 | Gradle end-to-end test — init → session → edit with violation → override | TC-001, TC-003, TC-004 | 2h | All phases |
| TASK-103 | npm workspace end-to-end test — init → edit with violation | TC-002 | 1h | All phases |
| TASK-104 | Mixed build system test — Gradle + npm in same repo | TC-008 | 1h | All phases |
| TASK-105 | Graceful degradation tests — no config, corrupt config, stale docs | TC-005, TC-006, TC-007 | 1.5h | All phases |
| TASK-106 | Deduplication test — same violation not re-emitted | TC-009 | 30min | TASK-044 |
| TASK-107 | Maturity scaling test — verify [WARN] vs [BLOCK] based on maturity | TC-011 | 30min | TASK-045 |
| TASK-108 | Init --defaults test — zero questions, heuristic rules | TC-012 | 30min | TASK-020 |
| TASK-109 | Shared contract detection test — modify shared module file | TC-013 | 30min | TASK-046 |

**Phase Duration:** ~9.5 hours (1.5 days)
**Blockers:** All implementation phases must be complete

---

## Effort Summary

| Phase | Description | Hours | Days (solo) |
|-------|-------------|-------|-------------|
| Phase 0 | Plugin scaffold & platform layer | 4.5 | 0.75 |
| Phase 1 | Module scanner | 9.5 | 1.5 |
| Phase 2 | Init command | 8.5 | 1.5 |
| Phase 3 | Session-start hook | 8 | 1.25 |
| Phase 4 | Post-edit validate hook | 15.5 | 2.5 |
| Phase 5 | Stop check hook | 2 | 0.25 |
| Phase 6 | Scan command | 5 | 0.75 |
| Phase 7 | Rules, knowledge, templates | 6 | 1 |
| Phase 8 | Skills & agent | 7 | 1 |
| Phase 9 | README & documentation | 2.25 | 0.25 |
| Phase 10 | Testing & validation | 9.5 | 1.5 |
| **Total** | | **77.75** | **~12 days** |
| **With contingency (15%)** | | **~89** | **~14 days** |

### Critical Path (sequential, cannot parallelize)

```
TASK-003 (compat.sh, 3h)
  → TASK-010 (scanner framework, 2h)
    → TASK-011-014 (language scanners, ~9.5h total)
      → TASK-020-025 (init command, ~8.5h)
        → TASK-030-035 (session-start hook, ~8h)
          → TASK-040-049 (post-edit hook, ~15.5h)
            → TASK-100-109 (testing, ~9.5h)
```

**Critical path total: ~56 hours (~9 days)**

### Parallelizable Work

These phases have NO dependency on the critical path and can be done in parallel:

| Parallel Track | Tasks | Hours | Can start after |
|---|---|---|---|
| Stop hook | TASK-050 | 2h | TASK-003 (Phase 0) |
| Rules + Knowledge | TASK-070-075 | 6h | Immediately |
| Skills + Agent | TASK-080-084 | 7h | Immediately |
| Scan command | TASK-060-063 | 5h | TASK-010 (Phase 1) |

**Parallel savings: ~2-3 days** if using subagents or interleaving

### Optimized Solo Schedule

```
Day 1:   TASK-001-005 (scaffold) + TASK-003 (compat.sh) + TASK-070-071 (rules)
Day 2:   TASK-010-014 (scanner)
Day 3:   TASK-020-025 (init command) + TASK-072-075 (knowledge, templates)
Day 4:   TASK-030-035 (session-start hook)
Day 5:   TASK-040-043 (post-edit core) + TASK-050 (stop hook)
Day 6:   TASK-044-049 (post-edit completion)
Day 7:   TASK-060-063 (scan command) + TASK-080-084 (skills, agent)
Day 8:   TASK-090-091 (README) + TASK-100-101 (ShellCheck, macOS test)
Day 9:   TASK-102-109 (end-to-end testing, bug fixes)
Day 10:  Buffer for fixes discovered in testing
```

---

## Dependencies

### External Dependencies
- **perl 5.x** — available on all macOS + Linux (verified)
- **python3** — for JSON construction (nearly universal, fallback planned)
- **Claude Code runtime** — plugin host

### Internal Dependencies (task ordering)
```
compat.sh → scanner → init → session-start → post-edit → testing
                                  ↑
                           (config format)
```

### No Upstream Blockers
- No external APIs to wait for
- No approvals needed (solo project)
- All design decisions already made in FINAL-DESIGN.md

---

## Risk Assessment

| Risk | Prob | Impact | Mitigation | Phase |
|------|------|--------|------------|-------|
| **macOS grep -P unavailable** | CERTAIN | CRITICAL | compat.sh with perl fallbacks — test on stock macOS as MVP gate (R01) | 0 |
| **JSON construction fragility** | HIGH | HIGH | python3 -c for all JSON; explicit fallback error (R02) | 0 |
| **Import matching false negatives** | HIGH | HIGH | Language-specific import maps, not naive string grep (R03) | 1, 4 |
| **No override blocks valid work** | HIGH | HIGH | 4-level override mechanism: env var, inline, per-file, config exceptions (R04) | 4 |
| **Stale config enforced as truth** | MEDIUM | HIGH | Module existence check at session start (R05) | 3 |
| **Corrupt config silently disables** | MEDIUM | HIGH | Config validation with visible degradation warning (R06) | 3 |
| **head -80 drops boundary rules** | HIGH | HIGH | Structured context builder with priority ordering (D04) | 3 |
| **set -e with grep zero-match** | HIGH | MEDIUM | `\|\| true` guards on every grep where zero matches is valid (R11) | All .sh |
| **Duplicate warnings cause fatigue** | MEDIUM | MEDIUM | .last-violation dedup state file (R12) | 4 |
| **Shell injection via config values** | MEDIUM | LOW | grep -F for all module matching (R14) | 4 |
| **Scanner can't parse programmatic includes** | LOW | MEDIUM | Warn with count: "Could not parse all includes" | 1 |
| **settings.gradle uses `include(...)` not `include '...'`** | MEDIUM | MEDIUM | Support both Groovy and Kotlin DSL syntax | 1 |

---

## Testing Strategy

### Automated (ShellCheck)
- Run `shellcheck scripts/*.sh hooks/*.sh` — must pass with 0 warnings
- Catches common portability issues, undefined variables, quoting problems

### Manual End-to-End (per test cases)
- TC-001: Gradle magic moment
- TC-002: npm workspace magic moment
- TC-003/TC-004: Override mechanism
- TC-005/TC-006: Graceful degradation
- TC-007: Stale architecture warning
- TC-008: Mixed build systems
- TC-009: Deduplication
- TC-010: macOS compatibility (CRITICAL — MVP gate)
- TC-011: Maturity scaling
- TC-012: Init --defaults
- TC-013: Shared contract detection

### Quality Gates
- ShellCheck passes on all .sh files
- All scripts exit 0 (never crash Claude Code)
- Per-edit validation <300ms on 30-module test project
- No GNU-specific commands in any script

---

## Deliverables

### Shell Scripts (4 files, all POSIX-portable)
- `scripts/compat.sh` — platform compatibility layer (NEW)
- `scripts/scan-modules.sh` — module scanner (REWRITE)
- `hooks/session-start.sh` — context injection (REWRITE)
- `hooks/post-edit-validate.sh` — boundary validation (REWRITE)
- `hooks/stop-check.sh` — staleness check (REWRITE)

### Plugin Infrastructure (3 files)
- `.claude-plugin/plugin.json` — manifest (NEW)
- `hooks/hooks.json` — hook registration (REWRITE)
- `.gitignore` — ephemeral state exclusion (NEW)

### Commands (2 files)
- `commands/init.md` — onboarding (REWRITE)
- `commands/scan.md` — re-scan (REWRITE)

### Rules (2 files)
- `rules/architecture-compliance.md` (REWRITE)
- `rules/architecture-learning.md` (REWRITE)

### Skills (4 directories)
- `skills/arch-context/SKILL.md` (REWRITE)
- `skills/arch-scan/SKILL.md` (REWRITE)
- `skills/arch-guard/SKILL.md` (REWRITE)
- `skills/arch-drift/SKILL.md` (REWRITE)

### Agent (1 file)
- `agents/arch-reviewer.md` (REWRITE)

### Knowledge (1 file)
- `knowledge/global.md` (REWRITE)

### Templates (3 files)
- `templates/architecture.md` (REWRITE)
- `templates/config.json` (REWRITE)
- `templates/drift-report.md` (REWRITE)

### Documentation (2 files)
- `README.md` (REWRITE)
- `reports/README.md` (MINOR UPDATE)

**Total: 26 files** (5 new, 21 rewrites from idea/ prototype)

---

## Key Differences from idea/ Prototype

| Area | idea/ Prototype | MVP Implementation |
|------|-----------------|-------------------|
| Platform compat | GNU-specific (grep -oP, stat -c, date -d, echo -e) | POSIX + perl fallbacks via compat.sh |
| Import matching | `grep "import.*${MODULE}"` (naive) | Language-specific import patterns from scan |
| Context injection | `head -80 architecture.md` | Structured builder: rules → paths → graph |
| JSON construction | `echo "{...}"` / `sed` | `python3 -c 'import json; ...'` |
| Build system detection | Returns single string | Returns JSON array (mixed systems) |
| Override mechanism | Not implemented | 4 levels: env var, inline, per-file, config |
| Error messages | Emoji prefixes | Text prefixes: [INFO], [WARN], [BLOCK] |
| Degradation | Silent (zero output) | Visible warnings for every degraded state |
| Performance | Re-reads config.json per edit | Cached session config for <300ms |
| Deduplication | None (repeat same warning) | .last-violation state file |
| Config validation | None | Zero-rule detection, version check, module existence |
| Init interview | 3-5 questions | 1 question + --defaults flag |

---

## Plan History

- 2026-03-19: Initial plan created from spec + FINAL-DESIGN.md
