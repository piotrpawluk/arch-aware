# arch-aware — Final Design Document

> Synthesized from 6 expert analyses + cross-reviews. Date: 2026-03-19.

## Executive Summary

arch-aware is a Claude Code plugin that provides continuous architecture awareness for multi-module software projects. It solves a specific, painful problem: AI coding agents generate code without understanding module boundaries, dependency rules, or architectural intent. The result is boundary violations, circular dependencies, and architectural drift that developers discover minutes to days after the bad code is written. arch-aware closes this gap by injecting architecture context into every Claude Code session and validating every file edit against declared boundary rules in real time.

The plugin consists of three shell-script hooks (session-start, post-edit-validate, stop-check), two slash commands (/arch-aware:init, /arch-aware:scan), a module scanner, and supporting configuration and documentation templates. It operates with zero runtime dependencies beyond bash and perl, generates a living architecture document from build-system analysis, and scales enforcement from advisory to strict via a four-level maturity dial. The magic moment is the first time a real boundary violation is caught during a coding session -- feedback that arrives in seconds rather than the minutes (CI) or hours (code review) developers currently endure.

Three critical design decisions emerged from cross-expert review. First, all shell scripts must use POSIX-portable constructs with perl fallbacks, because the original GNU-specific commands (grep -oP, stat -c, date -d) fail completely on macOS -- the primary Claude Code development platform. Second, import-to-module matching must use language-specific resolution (mapping module names to package paths, npm package names, or crate names) rather than naive string grep, because the core value proposition is hollow if only 15% of real violations are detected. Third, an override mechanism (environment variable bypass, inline suppression comments, config-level exceptions) must ship in MVP, because a tool that blocks valid work during a production emergency will be uninstalled permanently.

## 1. Product Vision

### Target Users and Personas

arch-aware targets four distinct user types across the multi-module project spectrum:

**Marco (Senior Backend Engineer / Platform Lead)**: Maintains a 12-module Gradle monorepo consumed by 3 feature teams. Spends 4 hours per sprint reviewing PRs for architecture compliance. Wants to codify architecture rules so agents and junior engineers respect boundaries without his constant oversight. Marco represents the "architecture enforcer" who currently does this work manually.

**Priya (Mid-Level Feature Engineer)**: Works across 3-4 modules per sprint in a TypeScript pnpm workspace with 8 packages. Has no architect on her team. Has introduced circular dependencies twice in the past quarter, caught only in code review. Wants immediate feedback when she crosses a boundary. Priya represents the majority of daily users -- engineers who need guardrails, not governance.

**James (Engineering Manager / Part-Time Architect)**: Manages 3 squads with 18 engineers across a 22-module Gradle monorepo. His architecture diagram is 8 months stale. Wants enforceable guardrails across all squads and a measurable architecture health trend. James represents the organizational buyer who needs metrics and governance.

**Aisha (Solo Developer, Growing Codebase)**: Splitting a Rust monolith into 4 Cargo workspace members. Uses Claude Code as a pair programmer. Wants architecture guidance during the split and for Claude to respect the boundaries she is creating. Aisha represents the early-stage adopter who needs a thinking partner, not just an enforcer.

### Magic Moment

The magic moment is: **the first time arch-aware catches a real boundary violation during a coding session that the user would not have caught until CI or code review**.

The user is implementing a feature. Claude adds an import that crosses a module boundary. Within seconds, the post-edit hook fires:

```
BOUNDARY: api cannot import from batch
  File: src/main/java/com/example/api/ReportService.java:7
  Rule: "API and batch are independent entry points"
  Fix: Remove the import. If you need shared functionality, extract it to the shared module.
```

The user realizes: "This plugin just saved me from a 30-minute CI cycle and a PR rejection." Time to magic moment: under 10 minutes (3 minutes for init, then normal coding until the first violation).

### Positioning Statement

arch-aware is the only architecture enforcement tool that operates at the AI coding agent layer -- catching violations in real time during Claude Code sessions, before code is committed. Unlike ArchUnit (JVM-only, build-time), Dependency Cruiser (JS-only, CLI-based), or manual documentation (static, ignored), arch-aware is language-agnostic, zero-dependency, and injects architecture knowledge directly into the AI agent's context. It complements CI-time tools by catching the same class of violations earlier, where the fix is trivial.

### MVP Scope (Revised Based on All Reviews)

The MVP must deliver the magic moment while addressing the three fatal risks identified across expert reviews.

**Must Ship**:

| Component | Type | Purpose |
|-----------|------|---------|
| `session-start.sh` | SessionStart hook | Inject architecture context (structured summary, not head -80) into Claude's session |
| `post-edit-validate.sh` | PostToolUse hook | Validate every source file edit against boundary rules with language-aware import matching |
| `stop-check.sh` | Stop hook (async) | Flag stale architecture docs and suggest re-scan |
| `/arch-aware:init` | Slash command | Onboarding: detect build system, 1-question interview, generate config + docs |
| `/arch-aware:scan` | Slash command | Re-scan modules and regenerate architecture map |
| `scan-modules.sh` | Shell utility | Module detection for Gradle, Maven, npm/pnpm, Cargo; returns list of detected build systems |
| `architecture-compliance` | Auto-loaded rule | Behavioral constraint making Claude proactively check boundaries |
| `architecture.md` template | Template | Structured output for architecture map |
| `config.json` template | Template | Schema for boundary rules, shared modules, critical paths |
| `global.md` | Knowledge | Architecture best practices for Claude's baseline reasoning |
| Platform compat layer | Shared functions | Portable wrappers for grep, stat, date using perl fallbacks |
| Override mechanism | Feature | `ARCH_AWARE_SKIP=1` env var + inline `// arch-aware:allow` comments |
| Import resolution maps | Feature | Module-to-import-path mappings per language, stored in config.json |
| Config caching | Feature | Pre-processed config at session start for <300ms per-edit latency |
| Module existence check | Feature | Compare config.json modules against build files at session start |
| Mixed build system support | Feature | `detect_project_type()` returns a list, not a single type |

**MVP Build System Support**:

| Build System | MVP | Post-MVP |
|---|---|---|
| Gradle | Yes | -- |
| Maven | Yes | -- |
| npm/pnpm workspaces | Yes | -- |
| Cargo workspaces | Yes | -- |
| Go workspaces | No | v0.2.0 |
| Nx/Turbo/Lerna/Bazel | No | v0.2.0+ |

**MVP Delivery Estimate**: 8-11 days (extended from original 5-7 to accommodate language-specific import matching, macOS portability, and override mechanism).

### Anti-Scope

1. **Not a build tool**: Never modifies build files (Gradle, Maven, package.json, Cargo.toml).
2. **Not a linter or static analyzer**: Operates at module-boundary level only. Use ESLint, Detekt, Clippy for code-level quality.
3. **Not a CI/CD tool**: Runs inside Claude Code sessions. Use ArchUnit or Dependency Cruiser for CI pipeline enforcement.
4. **Not a runtime dependency manager**: Tracks inter-module dependencies only, not transitive external dependencies.
5. **Not a code generator**: Generates documentation and configuration, never source code.
6. **Not a migration tool**: Provides awareness and analysis; refactoring is the developer's job.
7. **Not a multi-repo tool**: Operates within a single repository only.
8. **Not a visual diagramming tool**: Generates text-based and Mermaid graphs, not interactive UI.
9. **Not a permissions system**: Does not integrate with CODEOWNERS or branch protection.
10. **Not a security boundary**: Does not detect dynamic imports, re-exports, path aliases, or runtime dependency injection. This limitation must be stated explicitly in documentation.

## 2. System Architecture

### Component Inventory

arch-aware consists of components organized into interconnected subsystems:

**Passive Monitoring Subsystem (hooks)**:
- `session-start.sh`: Reads state, produces structured context summary for Claude
- `post-edit-validate.sh`: Reads state + tool input, validates imports against boundary rules
- `stop-check.sh`: Reads state + filesystem timestamps, produces staleness advisories

**Active Analysis Subsystem (commands + scripts)**:
- `/arch-aware:init`: Orchestrates scan-modules.sh, conducts interview, writes config + architecture doc
- `/arch-aware:scan`: Invokes scan-modules.sh, regenerates architecture doc, updates scan metadata
- `scan-modules.sh`: Detects project types (plural), parses build files, outputs module JSON

**Behavioral Constraint Subsystem (rules + knowledge)**:
- `architecture-compliance`: Auto-loaded rule constraining Claude's editing behavior
- `knowledge/global.md`: Baseline architectural reasoning loaded as Tier 1 knowledge

**Configuration & State**:
- `.arch-aware/config.json`: Boundary rules, shared modules, critical paths, import mappings
- `.arch-aware/last-scan.json`: Scan metadata and timestamp
- `.arch-aware/.cache/session-config`: Pre-processed config for fast per-edit reads
- `docs/architecture.md`: Auto-generated architecture document

### Data Flow

```mermaid
flowchart TB
    subgraph SessionStart["Session Start Phase"]
        SS1[Claude Code launches session]
        SS2[hooks.json triggers session-start.sh]
        SS3{config.json exists?}
        SS4[Parse config + build structured summary]
        SS5[Generate 'run /init' advisory]
        SS6[Compare config modules vs actual build files]
        SS7{Discrepancies found?}
        SS8[Emit staleness warning]
        SS9[Cache parsed config to .cache/session-config]
        SS10[Build prioritized context: boundary rules first, then module graph, then critical paths]
        SS11[Output JSON with additionalContext]
    end

    SS1 --> SS2 --> SS3
    SS3 -->|yes| SS4 --> SS6
    SS3 -->|no| SS5
    SS6 --> SS7
    SS7 -->|yes| SS8 --> SS9
    SS7 -->|no| SS9
    SS9 --> SS10 --> SS11
```

```mermaid
sequenceDiagram
    participant CC as Claude Code Runtime
    participant HJ as hooks.json
    participant SS as session-start.sh
    participant PEV as post-edit-validate.sh
    participant SC as stop-check.sh
    participant FS as Filesystem
    participant CTX as Claude Context

    Note over CC,CTX: Phase 1: Session Initialization
    CC->>HJ: Session starts, read hook config
    HJ->>SS: Execute (sync, blocking)
    SS->>FS: Read .arch-aware/config.json
    SS->>FS: Read docs/architecture.md
    SS->>FS: Read .add/config.json (optional)
    SS->>FS: Compare config modules vs build files on disk
    SS->>FS: Write .arch-aware/.cache/session-config
    SS-->>CC: JSON {additionalContext: "structured summary"}
    CC->>CTX: Inject architecture context

    Note over CC,CTX: Phase 2: Edit Validation (per edit)
    CC->>HJ: PostToolUse fires (Edit|MultiEdit|Write)
    HJ->>PEV: Execute with tool input on stdin
    PEV->>PEV: Check ARCH_AWARE_SKIP env var
    PEV->>FS: Read .arch-aware/.cache/session-config
    PEV->>PEV: Extract file_path, filter by extension
    PEV->>PEV: Lookup module from cached module-map
    PEV->>FS: Read source file for import analysis
    PEV->>PEV: Match imports using language-specific patterns from import map
    PEV->>PEV: Check for inline arch-aware:allow comments
    PEV->>PEV: Deduplicate against .arch-aware/.last-violation
    PEV-->>CC: Violation messages (scaled by maturity) or silent exit

    Note over CC,CTX: Phase 3: Session Teardown
    CC->>HJ: Session ends
    HJ->>SC: Execute (async, non-blocking)
    SC->>FS: Check build file mtimes vs last-scan.json
    SC-->>CC: Advisory messages or silent exit
```

### Hook Lifecycle

```mermaid
flowchart LR
    subgraph Install["Plugin Install"]
        P1[claude plugin install arch-aware]
        P2[hooks.json registered with Claude Code]
    end

    subgraph Init["/arch-aware:init"]
        I1[Detect all build systems in repo]
        I2[Run scan-modules.sh per build system]
        I3[Interview: 1 essential question]
        I4[Generate import-to-module mappings per language]
        I5[Write config.json + architecture.md]
    end

    subgraph Session["Every Session"]
        S1[session-start.sh: parse config, build summary, cache]
        S2[Coding: edits trigger post-edit-validate.sh]
        S3[stop-check.sh: staleness advisory]
    end

    subgraph Maintain["Periodic Maintenance"]
        M1[/arch-aware:scan to refresh]
        M2[Edit config.json for rule changes]
    end

    P1 --> P2
    P2 --> Init
    Init --> Session
    Session --> Maintain
    Maintain --> Session
```

### Interface Contracts

**session-start.sh**:
- Trigger: SessionStart, no matcher, sync
- Input: None
- Output: `{"additionalContext": "<structured markdown>"}` on stdout
- Exit code: Always 0
- Reads: config.json, architecture.md, .add/config.json, last-scan.json, build files on disk
- Writes: .arch-aware/.cache/session-config

**post-edit-validate.sh**:
- Trigger: PostToolUse, matcher `Edit|MultiEdit|Write`, sync
- Input: Tool invocation JSON on stdin (contains file_path or path)
- Output: Violation messages on stdout or empty
- Exit code: Always 0
- Reads: .arch-aware/.cache/session-config, source file, .arch-aware/.last-violation
- Writes: .arch-aware/.last-violation (deduplication state)

**stop-check.sh**:
- Trigger: Stop, no matcher, async
- Input: None
- Output: Advisory messages or empty
- Exit code: Always 0
- Reads: last-scan.json, build file mtimes

**scan-modules.sh**:
- Invocation: `bash scan-modules.sh [project-root]`
- Output: JSON on stdout with schema:
```json
{
  "projectTypes": ["gradle", "npm"],
  "modules": [
    {
      "name": "string",
      "path": "string",
      "deps": ["string"],
      "importPatterns": {
        "java": "com.example.modulename",
        "kotlin": "com.example.modulename"
      }
    }
  ]
}
```

### State Management

| State | Location | Written By | Read By | Lifecycle |
|-------|----------|-----------|---------|-----------|
| Project config | `.arch-aware/config.json` | /init, /scan, manual | All hooks, skills | Persistent, committed to git |
| Scan metadata | `.arch-aware/last-scan.json` | /scan | session-start, stop-check | Persistent, committed to git |
| Architecture doc | `docs/architecture.md` | /init, /scan | session-start, skills | Persistent, committed to git |
| Session cache | `.arch-aware/.cache/session-config` | session-start.sh | post-edit-validate.sh | Per-session, gitignored |
| Dedup state | `.arch-aware/.last-violation` | post-edit-validate.sh | post-edit-validate.sh | Per-session, gitignored |
| Telemetry | `.arch-aware/telemetry.jsonl` | All hooks | /arch-aware:health | Append-only, gitignored |

### Configuration Architecture

arch-aware uses a four-layer configuration model:

```
Layer 1: Plugin Defaults (hardcoded fallbacks: maturity=alpha, etc.)
    |
Layer 2: Project Config (.arch-aware/config.json: modules, boundary rules, import maps)
    |
Layer 3: ADD Integration (.add/config.json: maturity override, read-only)
    |
Layer 4: Runtime Override (ARCH_AWARE_SKIP=1 env var, inline // arch-aware:allow comments)
```

Precedence: Layer 4 overrides Layer 3 overrides Layer 2 overrides Layer 1. The override mechanism (Layer 4) is new, added to prevent the "blocked under deadline" scenario.

## 3. Developer Experience

### First-Run Experience (Revised)

| Step | Time | Target Rating | Design |
|------|------|---------------|--------|
| Install | 0:00 | 5/5 | `claude plugin install arch-aware` -- instant, zero dependencies |
| Post-install signal | 0:01 | 4/5 | Next session-start detects "installed but not initialized" and emits prominent message: "arch-aware is installed. Run /arch-aware:init to scan your modules (~1 min)." |
| Init interview | 0:30-1:30 | 4/5 | Auto-detect build systems, scan modules, ask ONE question: "Which modules should NEVER depend on each other?" Everything else deferred. |
| Init output | 1:30 | 4/5 | "Found 8 modules, 14 dependencies, 3 boundary rules. Consider committing .arch-aware/ and docs/architecture.md to git." |
| First session | 2:00 | 4/5 | Structured context summary injected: boundary rules, module graph, critical paths -- prioritized by actionability, not truncated at 80 lines. |
| First violation caught | 2:00-10:00 | 5/5 | The magic moment. Clear, actionable message with rule name, reason, and fix suggestion. |

### Time-to-Value Optimization

The init interview is reduced from 3-5 questions to 1 essential question. Architecture style, critical paths, and known debt are deferred to progressive disclosure over the first two weeks:

- **Week 1**: After 5+ sessions, prompt: "You have been using arch-aware for a week. Would you like to define critical paths?"
- **Week 2**: After drift is detected, prompt: "You have 3 undocumented dependencies. Would you like to review them?"
- **Month 1**: If false positive rate is low, suggest maturity escalation.

The `--defaults` flag on init allows zero-question setup that auto-detects everything and applies default heuristic rules (no circular dependencies, shared modules by naming convention).

### Error Message Design

All messages follow a consistent format: context line, file location, rule reference, and actionable fix. No emoji -- text-based severity prefixes for accessibility and terminal compatibility.

**Boundary violation**:
```
[WARN] BOUNDARY: api cannot import from batch
  File: src/main/java/com/example/api/ReportService.java:7
  Rule: "API and batch are independent entry points"
  Fix: Remove the import. Extract shared functionality to the shared module.
```

**Circular dependency**:
```
[WARN] CIRCULAR: api imports from service, but service depends on api
  Cycle: api -> service -> api
  Fix: Extract the shared concept into a shared module, or use an interface to invert the dependency.
```

**Shared contract changed**:
```
[INFO] SHARED CONTRACT CHANGED: src/shared/PatientDTO.java
  Consumed by: api, prescribing, pharmacy (3 modules)
  If removing/renaming fields, update all consumers. If adding with defaults, no action needed.
```

**Degraded operation**:
```
[WARN] arch-aware is degraded: config.json appears corrupt (0 boundary rules parsed).
  Run /arch-aware:init to regenerate, or restore from git.
```

Maturity-scaled prefixes:
- POC: `[INFO]` -- purely informational
- Alpha: `[WARN]` -- advisory warnings
- Beta: `[BLOCK]` -- must resolve before proceeding
- GA: `[BLOCK] (strict)` -- must resolve; run /arch-aware:impact for full analysis

**Decision**: GA maturity produces stern warnings requiring explicit user confirmation, not hard blocks. No automated tool should have veto power over a developer's actions during a production incident.

### Progressive Disclosure

The plugin reveals complexity in layers:

**Layer 1 (automatic, from day 1)**: Session context injection, post-edit boundary warnings, session-end staleness nudges. Concepts needed: module, boundary rule, warning.

**Layer 2 (on-demand, week 1+)**: /arch-aware:scan, /arch-aware:impact. Concepts needed: dependency graph, shared contracts, blast radius.

**Layer 3 (configuration, month 1+)**: Maturity escalation, enforcement mode tuning. Concepts needed: maturity levels, enforcement modes.

**Layer 4 (methodology, optional)**: ADD integration, knowledge cascade, retro-phase drift detection. Concepts needed: ADD workflow, knowledge tiers.

### Escape Hatches

**Per-line suppression**:
```java
import com.example.batch.BatchScheduler; // arch-aware:allow boundary(batch)
```

**Per-file suppression**:
```java
// arch-aware:disable
// Reason: Emergency hotfix for PROD-1234. Will be refactored in ARCH-567.
```

**Per-session suppression**:
```
ARCH_AWARE_SKIP=1
```
Or: `/arch-aware:disable` command within a session.

**Config-level exception**:
```json
{
  "boundaryRules": [{
    "from": "api",
    "cannotImport": ["batch"],
    "exceptions": [{
      "file": "src/main/java/api/ReportService.java",
      "reason": "Temporary bridge during batch migration. Tracked in ARCH-567.",
      "expires": "2026-06-01"
    }]
  }]
}
```

All bypasses are logged to `.arch-aware/telemetry.jsonl` for later review.

## 4. Risk Register

| ID | Risk | Likelihood | Impact | Mitigation | Owner | Status |
|----|------|-----------|--------|------------|-------|--------|
| R01 | **macOS incompatibility**: grep -oP, stat -c, date -d fail on BSD | CERTAIN | CRITICAL | Platform compatibility layer using perl fallbacks; test on macOS before release | Systems Engineer | MVP gate |
| R02 | **JSON construction fragility**: echo/sed/grep produce malformed JSON | HIGH | HIGH | Use python3 -c 'import json;...' for all JSON construction; fallback error if python3 unavailable | Systems Engineer | MVP gate |
| R03 | **Import matching false negatives**: grep "import.*module" misses most real imports | HIGH | HIGH | Language-specific import-to-module mappings generated during scan, stored in config.json | Systems Engineer | MVP gate |
| R04 | **No escape hatch blocks valid work under deadline** | HIGH | HIGH | ARCH_AWARE_SKIP=1 env var, inline // arch-aware:allow, config exceptions with expiry | Product/DX | MVP gate |
| R05 | **Stale architecture enforced as truth**: outdated config leads Claude to wrong decisions | MEDIUM | HIGH | Module existence check at session start; warn on discrepancies; 7-day staleness nudge with escalation | Product | MVP |
| R06 | **Config corruption silently disables all enforcement** | MEDIUM | HIGH | Config validation at session start; emit visible degradation warning if zero rules parsed | Systems Engineer | MVP |
| R07 | **head -80 truncation removes boundary rules from context** | HIGH | HIGH | Replace with structured context builder prioritizing boundary rules and critical paths over module inventory | DX | MVP |
| R08 | **False positive fatigue from shared contract warnings** | MEDIUM | MEDIUM | Only flag modifications to exported/public types consumed by other modules, not all interfaces | Product | v0.2.0 |
| R09 | **PostToolUse hook latency exceeds 300ms on 30+ module projects** | MEDIUM | MEDIUM | Cache parsed config at session start; pre-compile boundary patterns; eliminate per-edit config reads | Systems Engineer | MVP |
| R10 | **Mixed build systems detected as single type** | HIGH | MEDIUM | detect_project_type() returns list; scan each build system independently; merge results | Systems Engineer | MVP |
| R11 | **set -e with grep zero-match causes silent script crash** | HIGH | MEDIUM | Audit every grep call; add `\|\| true` guards where zero matches is valid | Systems Engineer | MVP |
| R12 | **Repeated identical warnings train users to ignore all warnings** | MEDIUM | MEDIUM | Deduplication via .last-violation state file; suppress same file+rule repeats within session | DX | MVP |
| R13 | **ADD coupling in docs limits addressable market** | LOW | MEDIUM | Lead README with standalone value; move ADD integration to dedicated section | Product | MVP |
| R14 | **Shell injection via config-derived values in grep patterns** | MEDIUM | LOW | Use grep -F (fixed string) for module name matching; validate config values against alphanumeric whitelist | Security | MVP |
| R15 | **Concurrent /scan from multiple sessions produces write conflicts** | LOW | LOW | File-level advisory ("scan already in progress"); last writer wins is acceptable for this use case | Systems Engineer | v0.2.0 |

## 5. Decision Log

| ID | Decision | Alternatives Considered | Rationale | Dissenting View |
|----|----------|------------------------|-----------|-----------------|
| D01 | **Use perl fallbacks for portability instead of requiring jq/python3** | (a) Require jq as dependency, (b) Require python3, (c) Use perl for all PCRE/stat/date operations | Perl is installed on every macOS and Linux system. jq requires installation. python3 is nearly universal but adds 50ms startup latency per invocation. Perl is the sweet spot of portability and performance. | Red Team argued for consolidating all hook logic into a single Python script; deferred to v1.0 as the long-term path but perl is sufficient for MVP. |
| D02 | **Reduce init interview from 3-5 questions to 1** | (a) Keep full interview, (b) Zero questions with --defaults, (c) 1 essential question + progressive disclosure | The only question that cannot be auto-detected is forbidden dependencies. Architecture style is decorative. Critical paths require experience the user doesn't have on day 1. | Product Architect originally designed 3-5 questions; DX Specialist's analysis of premature configuration decisions was persuasive. |
| D03 | **GA maturity warns-and-confirms rather than hard-blocks** | (a) Hard block at GA, (b) Warn-and-confirm at GA, (c) Never block at any maturity | The 2AM production incident scenario from Red Team is compelling: no automated tool should have absolute veto power. Warn-and-confirm preserves the signal without creating an obstacle. | Systems Engineer noted this reduces enforcement strength; mitigated by logging all confirmations for later review. |
| D04 | **Replace head -80 with structured context builder** | (a) Keep head -80, (b) Inject full document, (c) Build prioritized summary from parsed config | 80-line truncation drops boundary rules for projects with 15+ modules. Full injection wastes context budget. Structured builder injects the actionable parts (rules, critical paths) in a compact format. | No dissent; all experts agreed this was necessary. |
| D05 | **Ship override mechanism in MVP, not post-MVP** | (a) Defer to v0.2.0, (b) Ship in MVP | Product Architect and DX Specialist both independently escalated this after Red Team's "blocked under deadline" scenario. A tool without escape hatches gets uninstalled during the first emergency. | Original product spec deferred this; cross-review consensus overrode. |
| D06 | **Support mixed build systems in MVP** | (a) Single-type detection, (b) List-based detection | Red Team identified that Gradle backend + npm frontend is the most common monorepo pattern. Single-type detection makes the frontend invisible. The fix is small (return a list from detect_project_type). | No dissent. |
| D07 | **Use text-based severity prefixes instead of emoji** | (a) Emoji only, (b) Text prefixes only, (c) Text + optional emoji | Screen readers announce emoji as Unicode names ("large red circle"), not severity. Monochrome terminals lose all color differentiation. Text prefixes ([WARN], [BLOCK]) are universally understood and greppable. | Product Architect's original design used emoji; DX Specialist's accessibility analysis was conclusive. |
| D08 | **Standalone-first positioning, ADD integration as optional enhancement** | (a) Lead with ADD integration, (b) Lead with standalone value | ADD is a new methodology with uncertain adoption. Coupling the messaging limits addressable market. The plugin works standalone today -- the fix is documentation restructuring, not code changes. | Prior Art analyst flagged this as LOW severity cosmetic issue; Product Architect agreed. |

## 6. Scalability & Operations

### Scale Ceiling and Mitigation

| Module Count | Status | PostToolUse Latency | Mitigation |
|---|---|---|---|
| 1-10 | Comfortable | <100ms | None needed |
| 10-30 | Functional | 100-300ms | Config caching at session start |
| 30-80 | Strained | 300ms-1s | Module-map cache, pre-compiled boundary patterns, incremental scan (v0.2.0) |
| 80+ | Not viable without architectural changes | >1s | Persistent daemon or single Python script replacing shell hooks (v1.0.0+) |

The practical ceiling for v0.1.0 is 20-30 modules. Beyond that, multiple subsystems degrade: per-edit latency becomes perceptible, config.json becomes hard to audit by hand, and the context builder must increasingly compress information.

### Platform Compatibility Plan

| GNU Command | Portable Replacement | Availability |
|---|---|---|
| `grep -oP 'pattern'` | `perl -nle 'print $1 if /pattern/'` | Perl on all macOS + Linux |
| `stat -c %Y file` | `perl -e 'print((stat(shift))[9])' file` | Same |
| `date -d "$str" +%s` | `perl -e 'use Time::Local; ...'` or `python3 -c` | Same |
| `echo -e` | `printf '%b\n'` | POSIX standard |

Each script defines wrapper functions at the top:

```bash
_grep_pcre() {
  if grep -P '' /dev/null 2>/dev/null; then
    grep -oP "$@"
  else
    local pattern="$1"; shift
    perl -nle "print \$1 if /$pattern/" "$@"
  fi
}
```

### Versioning Strategy

Generated files include a `version` field. Session-start.sh compares config version against plugin version and emits advisory if mismatched. Schema evolution rules:

1. Never remove a field in a minor version -- deprecate and add replacement.
2. Never change the type of a field -- add a new field if semantics change.
3. New fields are always optional with documented defaults.
4. Breaking schema changes require an explicit migration script with timestamped backup.

### Graceful Degradation Matrix

| Missing Item | Behavior | User Signal |
|---|---|---|
| No config.json | All hooks skip | "arch-aware is installed but not configured. Run /arch-aware:init." |
| Corrupt config.json | Enforcement disabled | "[WARN] arch-aware is degraded: config.json appears corrupt." |
| No architecture.md | Hooks still work from config.json | "No architecture map found." at session start |
| No .add/config.json | Maturity defaults to alpha | No ADD-related output shown |
| Corrupt last-scan.json | Spurious staleness warning | "Build files changed" on every session (annoying but harmless) |
| Mixed build systems | Only primary scanned | Emit coverage metric: "12 of 15 directories with build files are in the module map." |
| Platform incompatibility | Hooks output degradation warning | "[WARN] arch-aware cannot validate: grep PCRE not available. Run /arch-aware:health." |

**Key principle change**: "Never block, always degrade" becomes "Degrade visibly, never silently." Every degradation emits a structured warning so users know enforcement is not active.

### Telemetry Design

All telemetry is local-only, append-only JSONL in `.arch-aware/telemetry.jsonl`. No external services or network calls.

**Tracked metrics**:
- Hook invocation counts and durations (ms)
- Violation counts per type (boundary, circular, shared contract)
- Skip counts (extension filter, no module, no config)
- Error counts (json parse failure, platform compat, module not found)
- Bypass counts (ARCH_AWARE_SKIP, inline allow, config exception)

**Rotation**: When file exceeds 1MB (~10K events, ~3-6 months), session-start.sh renames to `.jsonl.1`. Total disk budget: 2MB.

**Query**: `/arch-aware:health` reads telemetry and reports average hook latency, violation rate, error rate, and bypass rate.

## 7. Competitive Positioning

### Unique Differentiators

1. **AI-session integration**: The only architecture tool designed for AI coding agents. Context injection prevents violations before code is generated; post-edit hooks catch what slips through.
2. **Real-time edit-time enforcement**: Feedback in seconds, not minutes (CI) or hours (code review). Faster than anything except Nx ESLint (which requires Nx and is JS-only).
3. **Maturity-scaled enforcement**: Four-level progression from advisory to strict. No competitor offers graduated enforcement tied to project lifecycle.
4. **Cross-language, cross-build-system**: Works across Gradle, Maven, npm, Cargo in one installation. Every competitor is single-language or single-build-system.
5. **Architecture documentation generation + enforcement**: The only tool that generates the doc and enforces it from the same scan, closing the docs-enforcement gap.

### Features to Borrow from Competitors

| Feature | Source | Priority | Target Version |
|---|---|---|---|
| Violation freezing (baseline known violations) | ArchUnit | HIGH | v0.2.0 |
| Auto-derive rules from scanned reality | Dependency Cruiser --init | MEDIUM | v0.2.0 |
| Tag-based boundary rules | Nx module boundaries | MEDIUM | v0.3.0 |
| Transitive dependency analysis (reaches/isReachable) | Dependency Cruiser | MEDIUM | v0.3.0 |
| JSON schema for config IDE auto-completion | Structurizr DSL ethos | LOW | v0.2.0 |

### Synthesis Comparison Matrix

| Dimension | ArchUnit | Dep Cruiser | Nx Boundaries | Cursor Rules | arch-aware |
|---|---|---|---|---|---|
| When catches violations | Build (min) | CI (min) | Save (sec, JS only) | Never (passive) | Edit (sec, any lang) |
| Dependency precision | Bytecode (exact) | AST (exact) | Project graph (exact) | None | Import map (good, not exact) |
| Language support | JVM | JS/TS | JS/TS primary | Any | Java/Kotlin/TS/JS/Rust/Go/Python |
| Config effort | Write Java tests | 200-line JS config | Tag projects | Write markdown | 1-minute interview |
| AI awareness | None | None | None | Native (passive) | Native (active) |
| Maturity scaling | Binary | error/warn/info | error/warn | None | 4-level dial |
| Architecture docs | None | Graphs only | None | Rules are docs | Auto-generated + enforced |

### Strategic Recommendations

arch-aware should position as the **AI-session architecture layer** that complements language-specific CI tools. The tagline: "ArchUnit for your CI pipeline, arch-aware for your coding session."

- Explicitly recommend pairing with ArchUnit (Java), Dependency Cruiser (JS/TS), or cargo-deny (Rust) for CI-time enforcement.
- Never claim to replace these tools -- claim to catch the same violations earlier, where the fix is trivial.
- For projects that use Nx, detect nx.json and import the Nx project graph rather than running a separate scan.
- Provide a `scripts/ci-validate.sh` that reads config.json and performs boundary checks using language-native tools, extending arch-aware's value beyond Claude Code sessions.

## 8. Implementation Roadmap

### v0.1.0 (MVP) -- Target: 8-11 days

**Deliverables**:

1. **Platform compatibility layer** (Day 1-2):
   - Shared function library sourced by all hooks
   - Perl-based wrappers for grep PCRE, stat, date
   - printf instead of echo -e
   - Validation test on macOS + Linux

2. **scan-modules.sh with import maps** (Day 2-4):
   - Multi-build-system detection (returns list)
   - Gradle, Maven, npm/pnpm, Cargo scanners
   - Language-specific import-to-module mapping generation
   - JSON output via python3 -c for correctness

3. **/arch-aware:init** (Day 3-5):
   - 1-question interview ("Which modules should NEVER depend on each other?")
   - --defaults flag for zero-question setup
   - Generates config.json with import maps, architecture.md, .arch-aware directory
   - Git commit guidance in output

4. **session-start.sh** (Day 4-6):
   - Structured context builder (boundary rules first, not head -80)
   - Config validation with visible degradation warnings
   - Module existence check against build files
   - Config caching to .cache/session-config

5. **post-edit-validate.sh** (Day 5-8):
   - Language-aware import matching using cached import maps
   - Deduplication via .last-violation state file
   - Override recognition (ARCH_AWARE_SKIP, inline comments)
   - Maturity-scaled output with text prefixes
   - Actionable fix suggestions in every message

6. **stop-check.sh** (Day 6-7):
   - Build file mtime comparison with portable stat
   - Staleness advisory with escalating urgency

7. **Supporting files** (Day 7-9):
   - architecture-compliance rule
   - knowledge/global.md
   - Templates for architecture.md and config.json
   - hooks.json registration

8. **Testing** (Day 9-11):
   - Test on Gradle, Maven, npm, and Cargo projects
   - Test on macOS (stock) and Linux
   - Verify magic moment: install -> init -> boundary violation caught
   - Verify override mechanism works at all maturity levels
   - Verify degradation warnings fire on corrupt config

**Must deliver the magic moment**: A boundary violation caught in real time during a coding session within 10 minutes of first use.

**Must address fatal risks**: macOS compatibility (R01), JSON construction (R02), import matching (R03), override mechanism (R04).

### v0.2.0 -- Depth (2 weeks after MVP)

- `/arch-aware:impact` command with blast radius analysis
- `arch-drift` skill for detecting undocumented dependencies, phantom modules, boundary erosion
- Violation freezing (`frozen-violations.json`) for adoption on existing codebases
- Go workspace and multi-go.mod support
- Nx, Turborepo, Lerna detection and scanning
- `/arch-aware:health` command with telemetry-based diagnostics
- Mermaid diagram generation in architecture.md
- JSON schema file for config.json IDE auto-completion
- Incremental scan (only re-analyze modules with changed build files)

### v1.0.0 -- Polish and Scale (8 weeks after MVP)

- `arch-reviewer` subagent for independent compliance verification
- Tag-based boundary rules for 20+ module projects
- Transitive dependency analysis at Beta+ maturity
- Architecture health score (0-100) with trending
- Hub module detection (modules with >3 dependents)
- Bazel support
- Python (Poetry, uv workspaces) support
- Full ADD integration with quality gates
- Performance: single Python/Perl script replacing shell hooks for <100ms at 50 modules
- Config migration tooling with backup and rollback
- Pre-commit framework integration

### Post-v1.0 -- Future Possibilities

- Predictive architecture guidance (proactive coaching based on historical violations)
- Cross-session violation memory (chronic problem area detection)
- Structurizr DSL export for teams using C4
- ArchUnit test stub generation from boundary rules
- Dependency Cruiser config import/export
- "Lite mode" generating .cursor/rules/architecture.md for non-Claude-Code users
- Ambient architecture awareness with incremental, always-on analysis

## 9. Validation Checklist

- [x] Every section filled (no TODOs/placeholders)
- [x] Every decision has rationale (Decision Log, 8 entries)
- [x] Risk register has 10+ entries (15 entries)
- [x] MVP delivers magic moment (boundary violation caught in <10 min)
- [x] 3+ Mermaid diagrams (data flow, hook sequence, hook lifecycle)
- [x] No two experts reached identical conclusions -- Product Architect focused on user stories and adoption funnel; Systems Engineer on component architecture and data flow; Red Team on failure modes and adversarial scenarios; DX Specialist on first-run experience and message design; Scalability on scale ceilings and operational maturity; Prior Art on competitive positioning and adoption patterns
- [x] Architecture supports all user stories -- Marco's PR review (impact command v0.2.0), Priya's cross-module work (boundary enforcement MVP), James's quarterly review (drift detection v0.2.0), Aisha's monolith split (boundary reinforcement MVP)
- [x] Error messages cover top failure modes -- boundary violation, circular dependency, shared contract change, degraded operation, corrupt config, platform incompatibility
- [x] macOS compatibility addressed -- perl fallback layer, testing on stock macOS as MVP gate
- [x] Import matching accuracy addressed -- language-specific import-to-module mappings generated during scan

## Appendix A: Expert Consensus & Disagreements

### Areas of Strong Consensus

**macOS is a showstopper**: All 6 experts agreed that GNU-specific shell commands make the plugin non-functional on macOS. Systems Engineer identified the specific commands, Red Team rated it CERTAIN/CRITICAL, DX Specialist flagged it as trust-destroying, Scalability documented the full platform compatibility matrix, and Prior Art noted it mirrors the "It Works on My Machine" failure pattern.

**Import matching must be language-aware**: Product Architect, Red Team, DX Specialist, and Prior Art all independently flagged that grep-based module-name matching in import statements catches approximately 15% of real violations. The consensus is that language-specific import resolution is non-negotiable for MVP.

**Override mechanism is essential**: Product Architect initially deferred this to post-MVP but reversed course after Red Team's "blocked under deadline" scenario. DX Specialist rated escape hatches as tied-for-highest-priority DX recommendation. All experts agreed it must ship in MVP.

**Silent degradation is worse than loud failure**: Systems Engineer documented the "never block, always degrade" philosophy. Red Team called it "the attacker's best friend." DX Specialist named it Anti-Pattern 5. Scalability noted it creates zero observability. Consensus: replace with "degrade visibly."

### Areas of Disagreement and Resolution

**Whether to rewrite hooks in Python now or keep shell+perl**: Red Team and Scalability both recommended consolidating all hook logic into a single Python script. Systems Engineer and Product Architect preferred shell scripts for zero-dependency simplicity. **Resolution**: Keep shell scripts with perl fallbacks for MVP (D01). Plan Python consolidation for v1.0.0 when scale demands it. The perl compatibility layer eliminates the portability arguments against shell.

**Severity of ADD coupling**: Red Team rated ADD coupling as a significant adoption risk. Product Architect rated it LOW (cosmetic documentation issue). **Resolution**: Agreed it is LOW severity but HIGH priority for messaging -- lead with standalone value in all documentation (D08).

**Whether arch-guard skill should ship in MVP**: Systems Engineer's component inventory included it. Product Architect explicitly deferred it. **Resolution**: Deferred. The PostToolUse hook covers real-time validation; the skill adds pre-implementation analysis that is valuable but not required for the magic moment.

**GA maturity enforcement model**: Original design had GA as hard-block. Red Team's Scenario 2 showed this drives abandonment. DX Specialist agreed. **Resolution**: GA becomes warn-and-confirm with logged acknowledgment (D03).

## Appendix B: Cross-Review Impact Summary

### Changes from Product Architect x Red Team Cross-Review
- MVP timeline extended from 5-7 to 8-11 days
- Language-specific import matching added as MVP requirement
- Config caching at session start added as MVP requirement
- Module existence check at session start added
- Override mechanism (env var + inline comments) elevated to MVP
- Maturity model revised: GA warns-and-confirms, never hard-blocks
- Mixed build system support elevated to MVP
- Anti-scope addition: "not a security boundary" with explicit limitations

### Changes from Systems Engineer x DX Specialist Cross-Review
- head -80 replaced with structured context builder
- Auto-detection without /init identified as architecturally significant (requires cached module map)
- Violation deduplication requires session-local state (.last-violation file)
- Platform compatibility layer identified as prerequisite for all DX improvements
- "Degrade visibly" philosophy endorsed as replacement for "degrade silently"
- Test file exclusion recommended via configurable test path patterns
- Session state directory (.arch-aware/.session/) proposed for transient state

### Changes from Red Team x Systems Engineer Cross-Review
- Silent degradation reclassified from "reasonable tradeoff" to "most dangerous architectural decision"
- ADD maturity override identified as trust boundary violation (external system dictates enforcement level)
- Maturity normalization to lowercase required (case-sensitive match would silently fail)
- Unknown maturity levels default to alpha with warning, not silent passthrough
- Path validation strengthened: FILE_PATH must start with project root

### Changes from Scalability x Prior Art Cross-Review
- Nx-style cached module map prioritized for v0.2.0 (not v1.0.0)
- Tag-based boundary rules added to v0.3.0 scope (scales better than per-module rules)
- Violation freezing (from ArchUnit) added to v0.2.0 scope
- Level 2 operational maturity set as realistic open-source target; Level 3 deferred
- Coverage metric added to degradation matrix ("12 of 15 directories in module map")
- Self-diagnostic capabilities (health command) prioritized earlier (v0.2.0)

### Changes from DX Specialist x Product Architect Cross-Review
- Init interview reduced to 1 question with progressive disclosure for the rest
- Architecture style question removed entirely (decorative, introduces jargon)
- Priya persona identified as most vulnerable to jargon barrier -- init rewording required
- Aisha persona needs "thinking partner" messaging in violation output, not just enforcement
- Staleness nudges should escalate or vary (not identical message every session)
- Violation message must include fix suggestion and rule reason
