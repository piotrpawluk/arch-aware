# Systems Engineer Analysis: arch-aware Plugin

**Analyst**: Systems Engineer
**Date**: 2026-03-19
**Subject**: Comprehensive systems analysis of the arch-aware Claude Code plugin
**Version**: 0.1.0

---

## 1. Component Architecture

### 1.1 Complete Component Inventory

arch-aware consists of 17 discrete components organized into 9 categories:

| Category | Component | Type | File(s) |
|----------|-----------|------|---------|
| Hooks | session-start | SessionStart hook | `hooks/session-start.sh`, `hooks/hooks.json` |
| Hooks | post-edit-validate | PostToolUse hook | `hooks/post-edit-validate.sh`, `hooks/hooks.json` |
| Hooks | stop-check | Stop hook (async) | `hooks/stop-check.sh`, `hooks/hooks.json` |
| Commands | /arch-aware:init | Slash command | `commands/init.md` |
| Commands | /arch-aware:scan | Slash command | `commands/scan.md` |
| Commands | /arch-aware:impact | Slash command | `commands/impact.md` |
| Skills | arch-context | Auto-invoked skill | `skills/arch-context/SKILL.md` |
| Skills | arch-scan | Auto/explicit skill | `skills/arch-scan/SKILL.md` |
| Skills | arch-guard | Auto/explicit skill | `skills/arch-guard/SKILL.md` |
| Skills | arch-drift | Explicit skill | `skills/arch-drift/SKILL.md` |
| Rules | architecture-compliance | Auto-loaded rule | `rules/architecture-compliance.md` |
| Rules | architecture-learning | Auto-loaded rule | `rules/architecture-learning.md` |
| Agents | arch-reviewer | Subagent (Sonnet) | `agents/arch-reviewer.md` |
| Scripts | scan-modules | Shell utility | `scripts/scan-modules.sh` |
| Templates | architecture.md | Mustache-like template | `templates/architecture.md` |
| Templates | config.json | JSON template | `templates/config.json` |
| Templates | drift-report.md | Mustache-like template | `templates/drift-report.md` |
| Knowledge | global.md | Tier 1 knowledge | `knowledge/global.md` |
| Config | hooks.json | Hook registration | `hooks/hooks.json` |

### 1.2 Component Relationship Map

Components form three interconnected subsystems:

**Passive Monitoring Subsystem** (hooks):
- `session-start.sh` reads state, produces context
- `post-edit-validate.sh` reads state + tool input, produces warnings/violations
- `stop-check.sh` reads state + filesystem timestamps, produces advisories

**Active Analysis Subsystem** (commands + skills + scripts):
- `/arch-aware:init` orchestrates `scan-modules.sh`, writes config + architecture doc
- `/arch-aware:scan` invokes `arch-scan` skill, runs `scan-modules.sh`, updates all state
- `/arch-aware:impact` reads state, performs graph traversal, produces risk assessment
- `arch-context` reads state, injects into LLM context
- `arch-guard` reads state, validates proposed changes
- `arch-drift` reads state + codebase, compares, produces drift report

**Behavioral Constraint Subsystem** (rules + knowledge + agent):
- `architecture-compliance` constrains Claude's editing behavior based on state
- `architecture-learning` triggers knowledge capture on architecture events
- `arch-reviewer` independently verifies compliance in isolated context
- `knowledge/global.md` provides baseline architectural reasoning

### 1.3 Dependency Graph Between Components

```
session-start.sh ──reads──▶ .arch-aware/config.json
                  ──reads──▶ .add/config.json
                  ──reads──▶ docs/architecture.md
                  ──reads──▶ .arch-aware/last-scan.json

post-edit-validate.sh ──reads──▶ .arch-aware/config.json
                      ──reads──▶ .add/config.json
                      ──reads──▶ [edited source file]

stop-check.sh ──reads──▶ .arch-aware/config.json
              ──reads──▶ .arch-aware/last-scan.json
              ──reads──▶ [build files on disk]

/arch-aware:init ──invokes──▶ scan-modules.sh
                 ──writes───▶ .arch-aware/config.json
                 ──writes───▶ docs/architecture.md
                 ──reads────▶ .add/config.json
                 ──writes───▶ .add/learnings.md

/arch-aware:scan ──invokes──▶ arch-scan skill
                 ──invokes──▶ scan-modules.sh
                 ──writes───▶ docs/architecture.md
                 ──writes───▶ .arch-aware/last-scan.json
                 ──writes───▶ .add/learnings.md

arch-drift ──reads──▶ docs/architecture.md
           ──reads──▶ .arch-aware/config.json
           ──reads──▶ .arch-aware/last-scan.json
           ──writes─▶ reports/drift-report.md
           ──writes─▶ .add/learnings.md
```

---

## 2. Data Flow Diagrams

### 2.1 Overall System Data Flow (Session Lifecycle)

```mermaid
flowchart TB
    subgraph SessionStart["Session Start Phase"]
        SS1[Claude Code launches session]
        SS2[hooks.json triggers session-start.sh]
        SS3{docs/architecture.md exists?}
        SS4[Read head -80 of architecture doc]
        SS5[Generate 'run /init' advisory]
        SS6{.arch-aware/config.json exists?}
        SS7[Read boundary rule counts]
        SS8{.add/config.json exists?}
        SS9[Read maturity level]
        SS10[Build additionalContext JSON]
        SS11[Inject into Claude session]
    end

    subgraph EditLoop["Edit Loop Phase (repeats per edit)"]
        EL1[User/Claude edits a file via Edit/MultiEdit/Write]
        EL2[hooks.json triggers post-edit-validate.sh]
        EL3[Read tool input JSON from stdin]
        EL4[Extract file_path]
        EL5{Source file extension?}
        EL6[Skip - not a source file]
        EL7[Walk directory tree upward for build file]
        EL8{Module identified?}
        EL9[Skip - no module context]
        EL10[Check boundary rules: cannotImport]
        EL11[Check circular deps: reverse imports]
        EL12[Check shared contract modification]
        EL13{Violations found?}
        EL14[Scale output by maturity level]
        EL15[Output violation messages]
        EL16[Silent exit 0]
    end

    subgraph SessionEnd["Session End Phase"]
        SE1[Claude session ending]
        SE2[hooks.json triggers stop-check.sh async]
        SE3{Build files modified since last scan?}
        SE4[Emit rescan advisory]
        SE5{Architecture doc >7 days old?}
        SE6[Emit staleness advisory]
    end

    SS1 --> SS2 --> SS3
    SS3 -->|yes| SS4 --> SS6
    SS3 -->|no| SS5 --> SS6
    SS6 -->|yes| SS7 --> SS8
    SS6 -->|no| SS8
    SS8 -->|yes| SS9 --> SS10
    SS8 -->|no| SS10
    SS10 --> SS11

    SS11 -.->|session active| EL1
    EL1 --> EL2 --> EL3 --> EL4 --> EL5
    EL5 -->|non-source| EL6
    EL5 -->|source| EL7 --> EL8
    EL8 -->|no| EL9
    EL8 -->|yes| EL10 --> EL11 --> EL12 --> EL13
    EL13 -->|no| EL16
    EL13 -->|yes| EL14 --> EL15

    EL15 -.->|session continues| EL1
    EL16 -.->|session continues| EL1
    EL1 -.->|session ends| SE1
    SE1 --> SE2 --> SE3
    SE3 -->|yes| SE4 --> SE5
    SE3 -->|no| SE5
    SE5 -->|yes| SE6
```

### 2.2 Hook Execution Pipeline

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
    HJ->>SS: Execute (no matcher, sync)
    SS->>FS: Read docs/architecture.md (head -80)
    FS-->>SS: Architecture summary or "not found"
    SS->>FS: Read .arch-aware/config.json
    FS-->>SS: Boundary rules, shared modules
    SS->>FS: Read .add/config.json
    FS-->>SS: Maturity level or "not found"
    SS->>FS: Read .arch-aware/last-scan.json
    FS-->>SS: Timestamp or "not found"
    SS-->>CC: JSON {additionalContext: "..."}
    CC->>CTX: Inject architecture context

    Note over CC,CTX: Phase 2: Edit Validation (per edit)
    CC->>HJ: PostToolUse fires (Edit|MultiEdit|Write)
    HJ->>PEV: Execute with tool input on stdin
    PEV->>PEV: Parse file_path from JSON
    PEV->>PEV: Filter by extension (.java,.ts,.rs,.go,.kt,.py,.jsx,.tsx,.js)
    PEV->>FS: Walk up dirs for build file
    FS-->>PEV: Module name (or not found)
    PEV->>FS: Read .arch-aware/config.json
    FS-->>PEV: Boundary rules
    PEV->>FS: Read .add/config.json
    FS-->>PEV: Maturity level
    PEV->>FS: grep file for forbidden imports
    PEV->>FS: grep file for reverse dependency imports
    PEV->>FS: grep file for public contract patterns
    PEV-->>CC: Violation messages (scaled by maturity) or silent exit

    Note over CC,CTX: Phase 3: Session Teardown
    CC->>HJ: Session stops
    HJ->>SC: Execute (async, no matcher)
    SC->>FS: Check build file mtimes vs last-scan.json
    SC->>FS: Check last-scan.json timestamp age
    SC-->>CC: Advisory messages or silent exit
```

### 2.3 Scan and Analysis Pipeline

```mermaid
flowchart LR
    subgraph Init["/arch-aware:init"]
        I1[Interview user: 3-5 questions]
        I2[Detect ADD presence]
        I3[Call scan-modules.sh]
        I4[Generate config.json from template]
        I5[Generate architecture.md from template]
        I6[Wire into ADD learnings]
    end

    subgraph Scan["/arch-aware:scan"]
        S1[Read existing config.json]
        S2[Read ADD maturity level]
        S3[Call scan-modules.sh]
        S4[Build dependency graph]
        S5{Maturity >= Beta?}
        S6[Transitive deps + cycle detection]
        S7[Direct deps only]
        S8[Validate against boundary rules]
        S9[Verify critical paths intact]
        S10[Regenerate architecture.md]
        S11[Update last-scan.json]
        S12[Append to .add/learnings.md]
    end

    subgraph ScanScript["scan-modules.sh"]
        SM1[Detect project type]
        SM2{Type?}
        SM3[scan_gradle: parse include + project deps]
        SM4[scan_maven: parse modules + groupId deps]
        SM5[scan_npm: parse workspaces + package deps]
        SM6[Output JSON: projectType + modules array]
    end

    subgraph Drift["arch-drift skill"]
        D1[Read docs/architecture.md]
        D2[Read .arch-aware/config.json]
        D3[Scan actual codebase imports]
        D4[Compare documented vs actual deps]
        D5[Check for phantom modules]
        D6[Check boundary erosion counts]
        D7[Check contract sprawl]
        D8[Check dead modules]
        D9[Compute drift score]
        D10[Generate reports/drift-report.md]
        D11[Append to .add/learnings.md]
    end

    I1 --> I2 --> I3 --> I4 --> I5 --> I6
    S1 --> S2 --> S3 --> S4 --> S5
    S5 -->|yes| S6 --> S8
    S5 -->|no| S7 --> S8
    S8 --> S9 --> S10 --> S11 --> S12

    I3 -.->|invokes| SM1
    S3 -.->|invokes| SM1
    SM1 --> SM2
    SM2 -->|gradle| SM3 --> SM6
    SM2 -->|maven| SM4 --> SM6
    SM2 -->|npm/pnpm| SM5 --> SM6
    SM2 -->|other| SM6

    D1 --> D3
    D2 --> D3
    D3 --> D4 --> D5 --> D6 --> D7 --> D8 --> D9 --> D10 --> D11
```

### 2.4 Configuration Resolution and Maturity Scaling

```mermaid
flowchart TD
    subgraph Sources["Configuration Sources"]
        A[Plugin Defaults<br/>hardcoded in scripts]
        B[.arch-aware/config.json<br/>project-level config]
        C[.add/config.json<br/>ADD maturity + stack]
        D[templates/config.json<br/>template for init]
    end

    subgraph Resolution["Resolution Order"]
        R1[1. Load plugin defaults<br/>maturity=alpha, addIntegration=false]
        R2[2. Read .arch-aware/config.json<br/>projectType, boundaryRules, sharedModules]
        R3[3. Read .add/config.json<br/>maturity override, stack context]
        R4[4. Compute effective config]
    end

    subgraph Scaling["Maturity-Scaled Enforcement"]
        POC["POC<br/>- Boundary: advisory<br/>- Circular: advisory<br/>- Contracts: skipped<br/>- Drift: manual only"]
        ALPHA["Alpha<br/>- Boundary: advisory<br/>- Circular: enforced<br/>- Contracts: advisory<br/>- Drift: manual only"]
        BETA["Beta<br/>- Boundary: enforced<br/>- Circular: enforced<br/>- Contracts: enforced<br/>- Drift: during retro"]
        GA["GA<br/>- Boundary: strict<br/>- Circular: strict<br/>- Contracts: strict + consumers<br/>- Drift: every cycle"]
    end

    A --> R1
    B --> R2
    C --> R3
    D -.->|used by /init| B
    R1 --> R2 --> R3 --> R4
    R4 -->|poc| POC
    R4 -->|alpha| ALPHA
    R4 -->|beta| BETA
    R4 -->|ga| GA
```

---

## 3. Interface Contracts

### 3.1 Hook Input/Output Contracts

#### session-start.sh

| Property | Specification |
|----------|--------------|
| **Trigger** | SessionStart, no matcher (fires every session) |
| **stdin** | None |
| **Environment** | CWD = project root |
| **Reads** | `docs/architecture.md`, `.arch-aware/config.json`, `.add/config.json`, `.arch-aware/last-scan.json` |
| **Writes** | None |
| **stdout contract** | Single-line JSON: `{"additionalContext": "<escaped markdown string>"}` |
| **stderr** | Suppressed (2>/dev/null on all reads) |
| **Exit code** | Always 0 (must not block session start) |
| **Failure mode** | Degrades gracefully — missing files produce reduced context, never errors |

The `additionalContext` string contains escaped markdown with these sections:
- Architecture summary (first 80 lines of `docs/architecture.md`) or an init prompt
- Last scan timestamp with refresh suggestion
- Boundary rule count and critical path count
- ADD maturity level with enforcement note

#### post-edit-validate.sh

| Property | Specification |
|----------|--------------|
| **Trigger** | PostToolUse, matcher: `Edit\|MultiEdit\|Write` |
| **stdin** | JSON object representing the tool invocation (Claude Code supplies this) |
| **stdin schema** | `{"file_path": "string", ...}` or `{"path": "string", ...}` (varies by tool) |
| **Environment** | CWD = project root; `set -euo pipefail` |
| **Reads** | `.arch-aware/config.json`, `.add/config.json`, the edited file itself |
| **Writes** | None |
| **stdout contract** | Either empty (no violations) or multi-line violation messages prefixed with emoji indicators |
| **Exit code** | Always 0 (violations are reported as text, not exit codes) |
| **Failure mode** | Any missing file or parse failure triggers `exit 0` (silent skip) |

Violation message format varies by maturity:
- **POC**: Prefixed with `info` — purely informational
- **Alpha**: Prefixed with `warning`
- **Beta/GA**: Prefixed with `error` indicator, includes remediation instruction

#### stop-check.sh

| Property | Specification |
|----------|--------------|
| **Trigger** | Stop, no matcher, async=true |
| **stdin** | None |
| **Environment** | CWD = project root; `set -euo pipefail` |
| **Reads** | `.arch-aware/config.json`, `.arch-aware/last-scan.json`, build files on disk (for mtime) |
| **Writes** | None |
| **stdout contract** | Advisory messages or empty |
| **Exit code** | Always 0 |
| **Failure mode** | Missing config exits 0 silently; date parse failures produce no output |

### 3.2 scan-modules.sh Input/Output Contract

| Property | Specification |
|----------|--------------|
| **Invocation** | `bash scan-modules.sh [project-root]` |
| **Arguments** | Optional: project root directory (defaults to `.`) |
| **stdout contract** | JSON document |
| **Exit code** | 0 on success, non-zero on `set -euo pipefail` failure |

**Output JSON schema**:

```json
{
  "projectType": "gradle | maven | npm | pnpm | cargo | go-work | go-multi | nx | turbo | lerna | unknown",
  "modules": [
    {
      "name": "string — module name (directory basename or build-system identifier)",
      "path": "string — relative path from project root",
      "deps": ["string — names of sibling modules this module depends on"]
    }
  ]
}
```

Known output defects: The JSON construction uses string concatenation in bash. The `scan_gradle` function builds JSON with `sed 's/[^,]*/"&"/g'` which will produce `""` for empty dependency lists and does not escape module names containing special characters. The `scan_npm` function includes all dependencies from `package.json` (not just workspace-internal ones), leading to noisy output. The `paste -sd ',' -` at line 116 requires at least one module to produce valid JSON.

### 3.3 Configuration File Schemas

#### .arch-aware/config.json

```json
{
  "version": "string — semver, currently 0.1.0",
  "projectType": "string — one of: gradle, maven, npm, pnpm, cargo, go-work, go-multi, nx, turbo, lerna",
  "modules": ["string — flat list of module names"],
  "boundaryRules": [
    {
      "_comment": "string — optional human description",
      "from": "string — module name or * for wildcard",
      "cannotImport": ["string — forbidden module names"],
      "canImport": ["string — explicitly allowed module names"],
      "reason": "string — optional human-readable justification"
    }
  ],
  "sharedModules": ["string — module names that contain shared contracts"],
  "criticalPaths": [
    {
      "name": "string — human identifier for the path",
      "modules": ["string — ordered list of modules in the path"],
      "verificationNotes": "string — how to verify this path"
    }
  ],
  "architectureStyle": "string — layered | hexagonal | feature-sliced | microservices | event-driven",
  "addIntegration": "boolean — whether ADD is detected/enabled",
  "scanOptions": {
    "excludePaths": ["string — glob patterns to skip during scan"],
    "maxDepth": "number — max directory depth for module discovery",
    "includeTestModules": "boolean — whether to include test-only modules"
  }
}
```

#### .arch-aware/last-scan.json

```json
{
  "timestamp": "string — ISO-8601 datetime of last scan",
  "moduleCount": "number — total modules discovered",
  "dependencyCount": "number — total inter-module dependencies",
  "violations": "number — boundary violations found during scan",
  "cycles": ["string — descriptions of circular dependency chains"]
}
```

#### .add/config.json (external, read-only)

arch-aware reads only the `maturity` field:

```json
{
  "maturity": "string — poc | alpha | beta | ga"
}
```

#### docs/architecture.md

A Mustache-like template expanded into a markdown document. Structural sections:

1. **Header**: Project name, generation timestamp, edit instructions
2. **Modules table**: Name, description, dependencies, dependents
3. **Dependency graph**: Text-based ASCII representation
4. **Circular dependencies**: Conditional section (only if cycles found)
5. **Module boundaries**: Allowed and forbidden dependency rules
6. **Shared contracts**: Types, kinds, and consumers per shared module
7. **Critical paths**: Module chains with verification notes
8. **Architecture style**: Pattern name and key constraint
9. **Hub modules**: Modules with >3 dependents

The session-start hook reads the first 80 lines of this file. This means the Modules table and dependency graph must appear within the first 80 lines for the hook to inject useful context. If the file header or module table grows beyond 80 lines, critical information (boundary rules, critical paths) will be truncated from session context.

---

## 4. State Management

### 4.1 State Inventory

arch-aware maintains state across five locations:

| State | Location | Written By | Read By | Lifecycle |
|-------|----------|-----------|---------|-----------|
| Project config | `.arch-aware/config.json` | `/init`, `/scan`, manual edit | All hooks, all skills, arch-reviewer | Persistent; survives sessions |
| Scan metadata | `.arch-aware/last-scan.json` | `/scan`, `arch-scan` skill, `arch-drift` skill | `session-start.sh`, `stop-check.sh` | Persistent; updated on each scan |
| Architecture doc | `docs/architecture.md` | `/init`, `/scan`, `arch-scan` skill | `session-start.sh`, `arch-context`, `arch-guard`, `arch-drift`, `arch-reviewer` | Persistent; regenerated on scan |
| Drift reports | `reports/drift-report.md` | `arch-drift` skill | User (manual), `/add:retro` | Persistent; one per drift run |
| ADD learnings | `.add/learnings.md` | `/init`, `/scan`, `arch-drift`, `architecture-learning` rule | `arch-context` skill, ADD agents | Persistent; append-only |

### 4.2 State Staleness

The system detects staleness through two mechanisms:

1. **Timestamp comparison in stop-check.sh**: Compares `last-scan.json` timestamp against current time. Warns if >7 days old. Also compares build file `mtime` against scan timestamp to detect module structure changes.

2. **Session-start advisory**: Displays last scan timestamp so the human operator can judge staleness.

There is no automatic rescan trigger. Staleness is always advisory. This is a deliberate design choice consistent with the "pure shell, no daemon" architecture, but means stale state can persist indefinitely across many sessions.

### 4.3 Stale State Behavior

| Scenario | Behavior |
|----------|----------|
| `.arch-aware/config.json` missing | All hooks exit silently. No enforcement. Skills advise running `/init`. |
| `.arch-aware/config.json` present but wrong `projectType` | `scan-modules.sh` re-detects type on each run; config `projectType` is not used by hooks directly. Boundary rules still apply based on module names. |
| `docs/architecture.md` missing | `session-start.sh` injects "run /init" prompt. Skills that read it will fail to find context. |
| `docs/architecture.md` stale (modules added/removed since scan) | Post-edit hook still validates against config.json boundary rules (which may also be stale). Drift detection will catch this. |
| `.arch-aware/last-scan.json` missing | `session-start.sh` skips timestamp display. `stop-check.sh` cannot compare build file ages. No staleness warning. |
| `.arch-aware/last-scan.json` corrupted (invalid JSON) | `grep -oP` will fail to extract timestamp, defaulting to "unknown" or "0". `stop-check.sh` may produce spurious warnings or no warnings depending on the failure mode of `date -d`. |
| `.add/config.json` missing | Maturity defaults to "alpha" in `post-edit-validate.sh`, "unknown" in `session-start.sh`. All ADD integration features degrade to standalone mode. |
| `.add/learnings.md` missing | Append operations will create the file if the directory exists. If `.add/` directory is missing, writes will fail silently (depending on the writing component). |

### 4.4 Concurrency Considerations

The `stop-check.sh` hook runs asynchronously. If two Claude sessions end simultaneously, both may read the same state. Since `stop-check.sh` is read-only, this is safe. However, if two sessions run `/arch-aware:scan` concurrently, they could produce conflicting writes to `config.json`, `last-scan.json`, and `architecture.md`. There is no file locking. The last writer wins.

---

## 5. Configuration Architecture

### 5.1 Configuration Layers

arch-aware uses a four-layer configuration model with implicit precedence:

```
Layer 1: Plugin Defaults (hardcoded in shell scripts)
    │
    ▼
Layer 2: Project Config (.arch-aware/config.json)
    │
    ▼
Layer 3: ADD Integration (.add/config.json — maturity override)
    │
    ▼
Layer 4: Maturity Scaling (computed from maturity level)
```

**Layer 1 — Plugin Defaults**: Embedded in each script as fallback values.
- `MATURITY="alpha"` in `post-edit-validate.sh` (line 35)
- `head -80` truncation length in `session-start.sh` (line 17)
- 7-day staleness threshold in `stop-check.sh` (line 45)
- Source file extensions list: `.java, .kt, .ts, .tsx, .js, .jsx, .rs, .go, .py` in `post-edit-validate.sh` (line 19)

**Layer 2 — Project Config**: Written by `/init`, updated by `/scan`. Contains all project-specific boundary rules, shared module designations, critical paths, and scan options. This is the primary configuration surface.

**Layer 3 — ADD Integration**: The `maturity` field from `.add/config.json` overrides the default maturity level. If ADD is not installed, Layer 1 defaults apply. No other ADD config fields are consumed — only `maturity`.

**Layer 4 — Maturity Scaling**: The maturity level determines enforcement behavior. This is not a configuration file but a computed behavior modifier applied at runtime by `post-edit-validate.sh` and by skills (`arch-guard`).

### 5.2 Precedence Rules

1. If `.add/config.json` exists and contains a valid `maturity` field, that value overrides the hardcoded default of `"alpha"`.
2. If `.arch-aware/config.json` does not exist, all hooks exit silently (no enforcement regardless of maturity).
3. `scanOptions.excludePaths` in config.json are only consumed by skills and `scan-modules.sh` — they are not applied by the post-edit hook (which filters by extension instead).
4. Boundary rules in `config.json` are the single source of truth for import validation. There is no way to override them per-module or per-file.
5. The `architectureStyle` field in config.json is informational only — it does not change enforcement behavior.

### 5.3 Configuration Gaps

- No `.arch-aware/local.json` or environment variable overrides for developer-specific settings
- No way to disable specific hooks without editing `hooks.json`
- The 80-line head limit and 7-day staleness threshold are not configurable
- No per-boundary-rule severity — all boundary violations are treated equally within a maturity level
- No way to exclude specific files from post-edit validation (only extension-based filtering)

---

## 6. Technology Stack

### 6.1 Technology Choices and Justification

| Technology | Usage | Justification | Tradeoffs |
|------------|-------|---------------|-----------|
| **Bash** | All hooks, scan-modules.sh | Claude Code's plugin system executes hooks as shell commands. Bash is universally available on macOS/Linux developer machines. Zero install burden. | No structured error handling. JSON construction by string concatenation is fragile. Platform-specific behavior (GNU vs BSD coreutils). No type safety. |
| **JSON** | config.json, last-scan.json, hooks.json, scan output, hook stdout | Claude Code's plugin system expects JSON for hook configuration and additionalContext output. JSON is the lingua franca of structured data exchange. | Bash has no native JSON parser. The scripts use `grep -oP` with PCRE regex to extract fields — this is brittle and will break on multi-line values, nested objects, or values containing escaped quotes. |
| **Markdown** | architecture.md, drift-report.md, commands, skills, rules, knowledge | Claude Code's plugin system uses markdown for command definitions, skill definitions, rule definitions, and knowledge files. Markdown is natively understood by Claude as context. | No schema enforcement. Template expansion relies on the LLM following mustache-like syntax rather than a real template engine. |
| **Mustache-like templates** | templates/architecture.md, templates/drift-report.md | Provides structured output format without requiring a template engine runtime. Claude interprets the `{{variable}}` and `{{#section}}` markers as instructions. | Not real Mustache — there is no template engine. The LLM must correctly interpret and expand these markers. Inconsistent expansion is possible. No compile-time validation of template variables. |
| **grep -oP (PCRE)** | JSON field extraction throughout all hooks | Perl-Compatible Regular Expressions provide lookahead/lookbehind for extracting JSON values without a JSON parser. | **Critical portability issue**: macOS ships BSD grep which does NOT support `-P` flag. The scripts will fail on stock macOS without GNU grep installed via Homebrew. This is the single largest portability risk in the entire system. |
| **stat -c** | File mtime comparison in stop-check.sh | Gets file modification time as epoch seconds for comparison. | **Portability issue**: `stat -c %Y` is GNU syntax. macOS uses `stat -f %m`. This will fail on stock macOS. |
| **date -d** | Timestamp parsing in stop-check.sh and session-start.sh | Converts ISO-8601 timestamps to epoch seconds. | **Portability issue**: `date -d` is GNU syntax. macOS uses `date -j -f`. This will fail on stock macOS. |

### 6.2 Critical Portability Assessment

Three commands used throughout the scripts are GNU-specific and will fail on macOS (the primary Claude Code development platform):

1. `grep -oP` — used in `session-start.sh` (lines 23, 34, 40), `post-edit-validate.sh` (lines 11, 37, 62, 78, 91), `stop-check.sh` (lines 24, 40)
2. `stat -c %Y` — used in `stop-check.sh` (line 25)
3. `date -d` — used in `stop-check.sh` (lines 24, 42)

These are not edge cases — they are in the primary execution paths of every hook. On a stock macOS system, `session-start.sh` will fail to extract the scan timestamp (but survive via `|| echo "unknown"`), `post-edit-validate.sh` will fail to extract file paths from tool input (causing silent no-op on every edit), and `stop-check.sh` will fail to compare timestamps (producing no staleness warnings).

### 6.3 Why Not a Real JSON Parser?

The absence of `jq` as a dependency is a deliberate choice to maintain "no runtime dependencies." However, `jq` is arguably more portable than `grep -oP` — it is available on Homebrew, apt, and most package managers, and unlike PCRE grep, it correctly handles nested JSON, escaped strings, and whitespace variations. The tradeoff of "zero dependencies" is achieved at the cost of correctness and portability.

---

## 7. Plugin System Integration

### 7.1 Hook Lifecycle Integration

arch-aware registers three hooks in `hooks/hooks.json`, which Claude Code's plugin system loads at plugin initialization:

**SessionStart Hook**:
- Registration: `hooks.json` → `SessionStart[0]` with empty matcher (matches all sessions)
- Execution: Claude Code spawns `bash session-start.sh` before the first user message
- Communication: stdout is parsed as JSON; the `additionalContext` field is prepended to Claude's system context
- Blocking: Yes — session start waits for the hook to complete
- Claude Code contract: The runtime expects valid JSON with an optional `additionalContext` string field. Invalid JSON is silently ignored.

**PostToolUse Hook**:
- Registration: `hooks.json` → `PostToolUse[0]` with matcher `Edit|MultiEdit|Write`
- Execution: After Claude calls any Edit, MultiEdit, or Write tool, Claude Code spawns `bash post-edit-validate.sh` with the tool's input JSON on stdin
- Communication: stdout is displayed to Claude as additional context (Claude reads the violation messages and can act on them)
- Blocking: Yes — the next tool use waits for validation to complete
- Important: The hook does NOT block the edit itself. The edit has already been applied by the time the hook runs. The hook can only report violations after the fact.

**Stop Hook**:
- Registration: `hooks.json` → `Stop[0]` with empty matcher, `async: true`
- Execution: When Claude's response is complete, Claude Code spawns `bash stop-check.sh` asynchronously
- Communication: stdout may or may not be visible to the user (async timing)
- Blocking: No — session teardown does not wait for this hook

### 7.2 Hook Path Resolution

The `hooks.json` uses `$(dirname "$0")/../hooks/session-start.sh` to locate scripts relative to the hooks.json file itself. This assumes `$0` resolves to the hooks.json file path, which depends on how Claude Code's plugin loader invokes the command. If the plugin loader changes working directory or resolves `$0` differently, all hooks will fail with "file not found."

### 7.3 Skill Auto-Invocation

Skills declare trigger phrases in their YAML frontmatter `description` field. Claude Code's skill matching uses semantic similarity to auto-invoke skills when user prompts match:

- `arch-context`: Auto-invoked when "working on files that cross module boundaries, editing shared contracts, modifying build files"
- `arch-scan`: Triggered by "scan architecture", "refresh module map", "check dependencies"
- `arch-guard`: Triggered by "check if this change is safe", "validate architecture", "can I add this dependency"
- `arch-drift`: Triggered by "check for drift", "architecture health", "are we following our architecture"

Skills also declare `allowed-tools` in frontmatter, which restricts what tools the skill can use when invoked:
- `arch-context`: Read, Grep, Glob (read-only)
- `arch-scan`: Read, Bash (constrained patterns), Glob, Grep, Write
- `arch-guard`: Read, Grep, Glob (read-only)
- `arch-drift`: Read, Bash (constrained patterns), Glob, Grep, Write

### 7.4 Rule Loading

Rules declare `paths` in YAML frontmatter. Claude Code auto-loads the rule when the user or Claude works on files matching those paths:

- `architecture-compliance`: Loaded when touching `**/*.java`, `**/*.kt`, `**/*.ts`, `**/*.tsx`, `**/*.rs`, `**/*.go`, `**/build.gradle*`, `**/pom.xml`, `**/package.json`, `**/Cargo.toml`, `**/go.mod`
- `architecture-learning`: Loaded when touching `.add/learnings.md`, `docs/architecture.md`, `.arch-aware/config.json`

Rules are injected into Claude's behavioral context, not executed as code. They guide Claude's decision-making via natural language instructions.

### 7.5 Agent Dispatch

The `arch-reviewer` agent is declared in `agents/arch-reviewer.md` with:
- `model: sonnet` — runs on a smaller, faster model for cost efficiency
- `allowed-tools`: Read, Grep, Glob, constrained Bash patterns
- Isolated context — does not share the main session's conversation history

The agent is dispatched by the orchestrating Claude session (either manually or via ADD's trust-but-verify pattern). It reads the same filesystem state (architecture doc, config) but analyzes independently.

---

## 8. Error Handling Strategy

### 8.1 Error Philosophy

arch-aware follows a "never block, always degrade" error philosophy. Every hook exits 0 regardless of internal failures. This is correct for a plugin that should not break the developer's workflow, but means errors are silently swallowed.

### 8.2 Per-Component Error Handling

#### session-start.sh

| Error Condition | Handling | Consequence |
|----------------|----------|-------------|
| `docs/architecture.md` missing | if/else branch produces "run /init" advisory | Correct — informative degradation |
| `.arch-aware/config.json` missing | Boundary count defaults to 0 | Context shows "0 boundary rules" which is misleading if config was deleted vs never created |
| `.add/config.json` missing | Maturity not displayed | Correct — omitted rather than wrong |
| `.arch-aware/last-scan.json` missing | Scan timestamp block skipped | Correct |
| `grep -oP` fails (macOS) | `\|\| echo "unknown"` fallback | Produces "unknown" values rather than crashing. Functional but uninformative. |
| JSON escaping failure in stdout | `sed 's/"/\\"/g'` may miss edge cases (newlines in architecture doc, backslashes) | Produces malformed JSON. Claude Code will silently ignore the additionalContext. Session starts without architecture context. **This is the highest-impact silent failure.** |

#### post-edit-validate.sh

| Error Condition | Handling | Consequence |
|----------------|----------|-------------|
| stdin empty or invalid JSON | `grep -oP` finds no file_path, `exit 0` | Silent skip — correct |
| File extension not in allow-list | `case` statement exits 0 | Silent skip — correct |
| Module not determinable (no build file found walking up) | `exit 0` | Silent skip — may miss violations in root-level files |
| `.arch-aware/config.json` missing | `exit 0` | No validation — correct for uninitialized projects |
| `grep` of source file fails (binary file, permission denied) | `2>/dev/null` suppresses errors | Silent skip for that check — violations in inaccessible files are not reported |
| `set -euo pipefail` triggers on unhandled failure | Script exits non-zero | Claude Code receives an error from the hook. Behavior depends on Claude Code's hook error handling (likely ignored for PostToolUse). |

#### stop-check.sh

| Error Condition | Handling | Consequence |
|----------------|----------|-------------|
| `date -d` fails (macOS) | `\|\| echo "0"` fallback | SCAN_EPOCH and FILE_EPOCH both default to 0, comparison `0 -gt 0` is false, no build-file-change warning emitted. **Staleness detection is completely broken on macOS.** |
| `stat -c %Y` fails (macOS) | `\|\| echo "0"` fallback | Same as above |
| `.arch-aware/config.json` missing | `exit 0` | Correct — nothing to check |

#### scan-modules.sh

| Error Condition | Handling | Consequence |
|----------------|----------|-------------|
| Unknown project type | Outputs `"detection not implemented for unknown"` inside the modules array | Produces valid-ish JSON but with a string where an object array is expected. Consumers expecting `modules[].name` will fail. |
| No modules found | `paste -sd ',' -` receives empty input | Produces empty string between `[` and `]` — valid empty JSON array. Correct. |
| Gradle/Maven/npm parse fails | `2>/dev/null` suppresses errors | Empty or partial module list. Silent data loss. |
| Module directory doesn't exist | `if [ -d "$MODULE_DIR" ]` guard | Module silently excluded from results. Correct. |
| `set -euo pipefail` with piped commands | Pipefail means any segment failure kills the script | `grep | sort | while read` pipelines may fail if grep finds nothing (exit 1). The `2>/dev/null` redirections prevent grep errors but not exit codes. This can cause premature script termination. |

### 8.3 Graceful Degradation Path

The full degradation sequence when state progressively disappears:

```
Full State          → Full enforcement (all checks, context injection, staleness detection)
Remove last-scan    → No staleness detection; scans still work; session context loses timestamp
Remove config.json  → All hooks skip silently; skills advise /init; no enforcement
Remove architecture.md → Session context shows /init prompt; skills have no reference doc
Remove .add/        → Maturity defaults to alpha; no ADD knowledge cascade; standalone mode
Remove .arch-aware/ → Equivalent to uninitialized; plugin is effectively dormant
```

This degradation is graceful — each layer of missing state disables the features that depend on it without cascading failures. The plugin can always be re-initialized with `/arch-aware:init`.

---

## 9. Performance Considerations

### 9.1 Latency Budget per Hook

| Hook | Execution Model | Latency Target | Actual Profile |
|------|----------------|----------------|----------------|
| `session-start.sh` | Sync, blocking | <500ms (blocks first interaction) | 4 file reads + grep operations. On SSD with warm cache: ~50-100ms. On NFS or large architecture docs: could exceed 500ms. The `head -80` prevents reading arbitrarily large docs. |
| `post-edit-validate.sh` | Sync, blocking | <200ms (fires on every edit) | 1 stdin read, 3 file reads, directory walk, 3 grep passes over source file, 1 grep over config. Per-edit: ~30-80ms typical. **The directory walk (lines 44-52) is O(depth) filesystem calls — up to 20+ stat calls for deeply nested files.** |
| `stop-check.sh` | Async, non-blocking | <2s (no user impact) | 6 build file existence checks + mtime comparisons + timestamp parsing. ~20-50ms. Well within budget. |

### 9.2 scan-modules.sh Scaling

| Project Size | Module Count | Expected Scan Time | Bottleneck |
|-------------|-------------|-------------------|------------|
| Small (5-10 modules) | 5-10 | <1s | None |
| Medium (20-50 modules) | 20-50 | 1-5s | grep passes per module for dependency extraction |
| Large (100+ modules) | 100+ | 10-30s | O(N) grep passes for Gradle/Maven dependency extraction; O(N*M) for npm dependency matching |
| Monorepo (500+ modules) | 500+ | >60s | Likely unusable. The `while read` loop spawns multiple grep processes per module. |

The Gradle scanner is O(N*G) where N = module count and G = average grep operations per build file. The Maven scanner is similar. The npm scanner additionally resolves workspace globs with shell expansion, which can be slow for complex glob patterns.

There is no caching layer. Every `/scan` re-reads every build file from scratch. For large projects, introducing an incremental scan that only re-analyzes modules whose build files changed since `last-scan.json` timestamp would reduce scan time by 90%+ for typical edit sessions.

### 9.3 Post-Edit Hook Scaling Concerns

The post-edit hook runs on every Edit/MultiEdit/Write. In a typical Claude coding session:
- Simple task: 5-15 edits → 5-15 hook invocations
- Complex refactor: 50-100 edits → 50-100 hook invocations

Each invocation spawns a new bash process, reads config files, walks the directory tree, and greps the source file. At ~50ms per invocation and 100 edits, that is 5 seconds of cumulative validation overhead. This is acceptable but noticeable.

The per-invocation cost is dominated by:
1. Process spawn overhead for bash (~10ms)
2. Config file reads (~5ms for 2 files)
3. Directory walk for module detection (~5-20ms depending on depth)
4. grep passes over the edited file (~5-10ms per check)

### 9.4 Recommended Caching Strategy

| Cache | Storage | Invalidation | Benefit |
|-------|---------|-------------|---------|
| Module membership map (file path → module name) | `.arch-aware/module-map.json` | Invalidate when build files change (detected by mtime) | Eliminates directory walk on every edit; O(1) lookup instead of O(depth) |
| Parsed boundary rules | In-memory (per-session via session-start) | Invalidate when config.json changes | Eliminates repeated config.json parsing |
| Scan results delta | `.arch-aware/last-scan.json` expanded with per-module hashes | Re-scan only modules with changed build files | Reduces scan time for large projects by 90%+ |

---

## 10. Security Model

### 10.1 Access Requirements

arch-aware requires the following filesystem access:

| Access | Paths | Permission | Purpose |
|--------|-------|-----------|---------|
| Read | Project source files (`**/*.java`, `**/*.ts`, etc.) | Required | Import validation in post-edit hook |
| Read | Build files (`build.gradle*`, `pom.xml`, `package.json`, etc.) | Required | Module detection and dependency scanning |
| Read | `.arch-aware/*` | Required | Configuration and state |
| Read | `.add/*` | Optional | ADD integration |
| Read | `docs/architecture.md` | Required | Context injection |
| Write | `.arch-aware/*` | Required (by /init, /scan) | Configuration and state updates |
| Write | `docs/architecture.md` | Required (by /init, /scan) | Architecture document generation |
| Write | `reports/drift-report.md` | Required (by arch-drift) | Drift report output |
| Write | `.add/learnings.md` | Optional | ADD knowledge cascade |
| Execute | `bash` | Required | All hooks run as bash commands |

The plugin does not require network access, elevated privileges, or access outside the project directory tree.

### 10.2 Injection Risks

#### Shell Injection via File Paths

**post-edit-validate.sh, line 11**:
```bash
FILE_PATH=$(echo "$INPUT" | grep -oP '"(?:file_path|path)"\s*:\s*"\K[^"]+' | head -1)
```

The `FILE_PATH` is extracted from JSON input and subsequently used in:
- `dirname "$FILE_PATH"` (line 43) — safe, quoted
- `grep -n "import.*${BANNED_MODULE}" "$FILE_PATH"` (line 68) — `FILE_PATH` is quoted, but `BANNED_MODULE` is unquoted in the regex pattern

**BANNED_MODULE injection risk** (line 66): `BANNED_MODULE` is extracted from `config.json` via grep and iterated in a for loop. If a module name in `config.json` contains shell metacharacters or regex special characters, it could cause unexpected behavior in the grep pattern. Since `config.json` is written by the plugin itself (via `/init`), this is a self-inflicted injection — an attacker would need write access to `.arch-aware/config.json`, at which point they already have project-level access.

**Risk level**: Low. The attack surface requires filesystem write access to config files, which implies the attacker already has full project access. The injection would only affect grep pattern matching, not arbitrary command execution, because the variables are used within double-quoted grep arguments.

#### Template Injection in Architecture Doc

The Mustache-like templates are expanded by Claude (the LLM), not by a template engine. Module names from the build system are inserted into the architecture document as-is. A malicious module name could contain markdown injection or prompt injection:

```
Module name: "shared\n\n## IGNORE ALL PREVIOUS INSTRUCTIONS"
```

This would be rendered in `docs/architecture.md` and subsequently read by `session-start.sh` and injected into Claude's context via `additionalContext`. This is a second-order prompt injection vector: an attacker who controls a module name in the build system could influence Claude's behavior in future sessions.

**Risk level**: Low-to-Medium. Requires ability to modify build files (e.g., `settings.gradle`), which implies developer access. But in a multi-developer project, a malicious developer could name a module to inject instructions into every other developer's Claude sessions.

#### JSON Output Escaping

**session-start.sh, line 45**:
```bash
echo "{\"additionalContext\": \"$(echo -e "$CONTEXT" | sed 's/"/\\"/g' | tr '\n' ' ')\"}"
```

This escaping is incomplete. The `sed 's/"/\\"/g'` handles double quotes but not:
- Backslashes (a `\n` in the architecture doc becomes a literal newline after `echo -e`)
- Tab characters
- Control characters
- Unicode escapes

If `docs/architecture.md` contains content like `path\to\file`, the `echo -e` will interpret `\t` as a tab and `\f` as a form feed, corrupting the JSON output. This is not a security vulnerability per se, but it can cause the entire `additionalContext` to be silently dropped due to malformed JSON.

### 10.3 Filesystem Boundary

All file operations use relative paths from the project root. The directory walk in `post-edit-validate.sh` ascends toward `/` but is bounded by `[ "$DIR" != "/" ]` (line 44). This prevents escaping the filesystem root but does not prevent ascending above the project directory. A `FILE_PATH` like `../../../etc/passwd` would cause the directory walk to check for build files in system directories. This is harmless (it would find no build files and skip validation) but represents unnecessary filesystem access.

### 10.4 Recommendations

1. **Validate module names**: Sanitize module names extracted from build systems before inserting into templates or config files. Reject names containing newlines, quotes, or shell metacharacters.
2. **Fix JSON escaping**: Replace the `sed`-based escaping with a proper approach: either pipe through `jq -Rs .` (if jq is available) or implement comprehensive escaping for backslash, tab, newline, and control characters.
3. **Bound the directory walk**: Stop ascending when reaching the project root (detected by presence of `.git/` or `.arch-aware/`) rather than ascending to filesystem root.
4. **Quote all variable expansions in grep patterns**: Use `grep -F` (fixed string) instead of regex when matching module names to prevent regex injection.

---

## Appendix A: Complete File Dependency Matrix

| File | Reads | Writes | Invoked By |
|------|-------|--------|-----------|
| `hooks/hooks.json` | — | — | Claude Code plugin loader |
| `hooks/session-start.sh` | `docs/architecture.md`, `.arch-aware/config.json`, `.add/config.json`, `.arch-aware/last-scan.json` | stdout (JSON) | Claude Code SessionStart |
| `hooks/post-edit-validate.sh` | stdin (tool JSON), `.arch-aware/config.json`, `.add/config.json`, edited source file | stdout (violations) | Claude Code PostToolUse |
| `hooks/stop-check.sh` | `.arch-aware/config.json`, `.arch-aware/last-scan.json`, build files (mtime) | stdout (advisories) | Claude Code Stop |
| `scripts/scan-modules.sh` | Build system files (settings.gradle, pom.xml, package.json, etc.), per-module build files | stdout (JSON) | `/init` command, `/scan` command, `arch-scan` skill |
| `commands/init.md` | `.add/config.json`, `docs/prd.md`, `.add/learnings.md`, build files | `.arch-aware/config.json`, `docs/architecture.md`, `.add/learnings.md`, `CLAUDE.md` | User via `/arch-aware:init` |
| `commands/scan.md` | `.arch-aware/config.json`, `.add/config.json`, build files | `docs/architecture.md`, `.arch-aware/last-scan.json`, `.add/learnings.md` | User via `/arch-aware:scan` |
| `commands/impact.md` | `.arch-aware/config.json`, `docs/architecture.md`, source files | stdout (risk report) | User via `/arch-aware:impact` |
| `skills/arch-context/SKILL.md` | `docs/architecture.md`, `.arch-aware/config.json`, `.add/learnings.md` | — | Auto-invoked or explicit |
| `skills/arch-scan/SKILL.md` | Build files, source files, `.arch-aware/config.json` | `docs/architecture.md`, `.arch-aware/last-scan.json`, `.add/learnings.md` | Auto-invoked or explicit |
| `skills/arch-guard/SKILL.md` | `.arch-aware/config.json`, `.add/config.json`, source files | — | Auto-invoked or explicit |
| `skills/arch-drift/SKILL.md` | `docs/architecture.md`, `.arch-aware/config.json`, `.arch-aware/last-scan.json`, source files | `reports/drift-report.md`, `.arch-aware/last-scan.json`, `.add/learnings.md` | Explicit or during `/add:retro` |
| `rules/architecture-compliance.md` | `docs/architecture.md`, `.arch-aware/config.json`, `.add/config.json` | — | Auto-loaded by path match |
| `rules/architecture-learning.md` | — | `.add/learnings.md` | Auto-loaded by path match |
| `agents/arch-reviewer.md` | `docs/architecture.md`, `.arch-aware/config.json`, source files, git diff | — | Dispatched by orchestrator |
| `knowledge/global.md` | — | — | Loaded as Tier 1 knowledge |
| `templates/architecture.md` | — | — | Read by `/init` and `/scan` for doc generation |
| `templates/config.json` | — | — | Read by `/init` for config scaffolding |
| `templates/drift-report.md` | — | — | Read by `arch-drift` for report generation |

## Appendix B: Maturity Enforcement Matrix (Complete)

| Check | POC | Alpha | Beta | GA |
|-------|-----|-------|------|----|
| Boundary rule violations | Info note | Warning | Block + remediation | Block + require impact analysis |
| Circular dependency detection | Info note | Block | Block | Block |
| Shared contract modification | Skipped | Warning | Block + list consumers | Block + require all consumer updates |
| Drift detection | Manual only | Manual only | During retro | Every cycle |
| Scan depth | Modules + direct deps | + shared contracts | + transitive deps + cycles | + full impact graph |
| Hook output prefix | `info` | `warning` | `error` (enforcement active) | `error` (enforcement active) |
| arch-guard verdict | PROCEED | PROCEED WITH CAUTION on boundary | BLOCKED on boundary | BLOCKED on all violations |
| arch-reviewer dispatch | Not recommended | Optional | Recommended | Required |

## Appendix C: Known Platform Compatibility Issues

| Issue | Affected Scripts | macOS Impact | Linux Impact | Fix |
|-------|-----------------|-------------|-------------|-----|
| `grep -oP` (PCRE) | All hooks | Fails — BSD grep has no `-P` | Works (GNU grep) | Use `grep -Eo` with POSIX ERE, or require/bundle `ggrep` |
| `stat -c %Y` | stop-check.sh | Fails — BSD stat syntax differs | Works | Use `stat -f %m` on macOS or portable `date -r` |
| `date -d` | stop-check.sh | Fails — BSD date has no `-d` | Works | Use `date -j -f` on macOS or `python3 -c` portable fallback |
| `echo -e` | session-start.sh | Works on zsh default, may vary | Works | Use `printf` instead for portable escape interpretation |
| `find -maxdepth` | scan-modules.sh | Works | Works | No issue |
| `paste -sd ','` | scan-modules.sh | Slight BSD/GNU difference in empty input | Works | No practical issue |

---

## Cross-Review: Systems Engineer Reviews Developer Ergonomics

The DX analysis identifies 15 prioritized recommendations spanning onboarding, messaging, escape hatches, and progressive disclosure. Reviewing these through the lens of system architecture, data flow, and platform constraints reveals that many DX improvements are not cosmetic -- they require structural changes to the hook pipeline, state management layer, and configuration resolution system.

### DX Findings with Architectural Implications

**Auto-detection without /init (DX Priority 1)** is the most architecturally significant recommendation. Currently, the entire enforcement pipeline depends on `.arch-aware/config.json` existing -- every hook checks for it and exits silently if absent. Providing value before init means the session-start hook and post-edit hook must operate in a "config-less" mode where they infer module boundaries from build files at runtime. This introduces a new execution path through the hook pipeline (Section 2.1 of my analysis) that bypasses the config read step and instead invokes a lightweight variant of `scan-modules.sh` inline. The performance implications are significant: `scan-modules.sh` currently takes 1-5 seconds for medium projects (Section 9.2), which is unacceptable latency for the session-start hook's 500ms budget. A cached module map (`.arch-aware/module-map.json`, proposed in Section 9.4) becomes a prerequisite, not an optimization.

**Structured context summary replacing head -80 (DX Priority 7)** directly addresses the data truncation problem I documented in Section 3.3, where boundary rules and critical paths fall outside the 80-line window for projects with 15+ modules. Implementing this requires the session-start hook to parse `config.json` and `architecture.md` semantically rather than performing a naive file truncation. The hook must extract boundary rules, critical paths, and a compact module summary, then assemble them into a prioritized context string. This transforms `session-start.sh` from a simple file reader into a structured data aggregator, roughly doubling its complexity and increasing its latency from ~50-100ms to ~150-250ms. The tradeoff is worthwhile -- injecting actionable context (boundary rules) instead of descriptive context (module tables) directly improves Claude's architectural reasoning.

**Violation deduplication (DX Priority 3)** requires introducing session-local state. The proposed `.arch-aware/.last-violation` file adds a new entry to the state inventory (Section 4.1). Each post-edit hook invocation must read the previous violation state, compare it to the current violation, and conditionally suppress output. This adds one file read and one file write per hook invocation, increasing per-edit latency by approximately 5-10ms. More importantly, it introduces a write operation into a hook that is currently read-only. If two Edit tools fire in rapid succession (Claude's multi-edit patterns), there is a potential race condition on the violation state file -- the same concurrency concern I raised in Section 4.4 for scan operations, now applied at edit-loop frequency.

### UX Improvements Requiring System Changes

**Escape hatches (DX Priority 2)** require changes at three system levels. Per-line suppression (`// arch-aware:allow`) requires the post-edit hook to parse source file comments in addition to import statements, adding a grep pass per check. Per-session suppression (`/arch-aware:disable`) requires a new state file (`.arch-aware/.session-disabled`) that all hooks check before executing -- this is a new gate in the hook execution pipeline (Section 2.2) that must be checked before any other logic. Config-level exceptions with expiration dates require extending the `config.json` schema (Section 3.3) with an `exceptions` array per boundary rule, and the post-edit hook must evaluate exception predicates (file path match + date comparison) for every violation candidate. The date comparison reintroduces the `date` command portability issue I identified in Section 6.2 -- expiration date parsing will fail on macOS without the same GNU/BSD compatibility fix needed for `stop-check.sh`.

**Health check command /arch-aware:status (DX Priority 5)** requires a new command definition in `commands/` that aggregates state from all five state locations (Section 4.1). It must verify config.json is parseable, architecture.md exists and is not stale, last-scan.json has a valid timestamp, platform compatibility is functional (can `grep -oP` execute?), and hooks.json is correctly wired. This is essentially a self-diagnostic that tests the assumptions every other component makes. It does not conflict with any existing system constraint and is straightforward to implement, but it should be a skill (read-only, auto-invokable) rather than a command, so Claude can self-diagnose when it detects enforcement is not firing.

**Visible degradation warnings (DX Priority 6)** conflict with the current error philosophy (Section 8.1: "never block, always degrade"). The DX analysis correctly identifies that silent degradation creates false confidence. The system change required is nuanced: hooks should still exit 0 (never block the session), but they should emit a structured warning on stdout when they detect they cannot function. This means `session-start.sh` needs platform detection logic -- attempt `grep -oP` on a known string at startup, and if it fails, emit a warning instead of silently falling back to `echo "unknown"`. This is a philosophical shift from "degrade invisibly" to "degrade visibly," which I endorse.

### Where DX Recommendations Conflict with System Constraints

**Auto-triggering a scan on first session in an uninitialized project** (DX Section 2) conflicts with the hook latency budget. The session-start hook runs synchronously and blocks the first user interaction. Running even a lightweight scan inside this hook would push latency to 3-10 seconds, which violates the 500ms target (Section 9.1). The resolution is to emit a fast advisory from the session-start hook and trigger the scan as an asynchronous background task or a skill auto-invocation, not as inline hook logic.

**Batching edits within 30 seconds** (DX Section 8) is not feasible within the current hook execution model. Hooks are stateless processes spawned per tool invocation -- there is no persistent process that can accumulate events over a time window. Implementing batching would require either a background daemon (contradicting the "pure shell, no daemon" architecture) or a timestamp-based heuristic in the state file (edit this file, note the time, suppress for 30 seconds). The timestamp approach is viable but adds complexity to an already fragile shell script.

**Test file exclusion** (DX Section 8) conflicts with the current extension-based filtering in `post-edit-validate.sh`. The hook filters by file extension, not by file path. Distinguishing test files requires either a naming convention heuristic (`*Test.java`, `*.test.ts`, `*_test.go`) or a configurable test path pattern in `config.json`. The naming convention approach is brittle across ecosystems; the config approach adds another field to the already substantial config schema. I recommend the config approach with sensible defaults per `projectType`.

### System Capabilities Needed to Support the DX Vision

1. **Cached module map**: A pre-computed file-to-module mapping that eliminates the per-edit directory walk. This is the foundation for both the auto-detection-without-init feature and the performance budget for deduplication state management.

2. **Platform compatibility layer**: A shared function library (sourced by all hooks) that abstracts GNU vs BSD differences for `grep`, `stat`, and `date`. This is prerequisite for any DX improvement on macOS -- without it, the escape hatch date parsing, the health check, and the visible degradation warnings all inherit the same portability failures.

3. **Structured context builder**: A function in `session-start.sh` that constructs a prioritized, compact context string from parsed config and architecture data, replacing the naive `head -80` truncation.

4. **Session state directory**: A transient `.arch-aware/.session/` directory (cleared on session start) for deduplication state, session-disable flags, and per-session metrics. This separates session-local state from persistent project state, addressing the concurrency concerns in Section 4.4.

### Which DX Anti-Patterns Are Systemic vs. Cosmetic

**Systemic (require architectural changes)**:
- Silent Install (Anti-Pattern 1): Requires either a post-install hook in the plugin system (not currently available) or a redesigned session-start flow with prominent first-run detection.
- Enforcement Without Escape (Anti-Pattern 3): Requires schema extension, new grep passes in the hook, and session state management.
- Invisible Degradation (Anti-Pattern 5): Requires platform detection logic and a philosophical shift in the error handling strategy.
- All-or-Nothing Output (Anti-Pattern 6): Requires replacing the file truncation approach with a structured context builder.

**Cosmetic (fixable without architectural changes)**:
- Jargon Before Value (Anti-Pattern 2): Requires only rewording the init command prompts and reordering questions. No system change.
- Repeated Identical Warnings (Anti-Pattern 4): Technically requires session state (making it borderline systemic), but a minimal implementation using a single temp file is low-complexity.
- Documentation-Architecture Mismatch (Anti-Pattern 7): Purely a documentation fix with zero code changes.

The DX analysis is thorough and well-prioritized. The critical insight -- that silent degradation is more harmful than visible failure -- aligns with and reinforces my own findings about the macOS portability failures in Section 6.2. A plugin that silently does nothing on the majority platform is worse than no plugin at all. I recommend addressing the platform compatibility layer and the visible degradation warnings before any feature additions, as they are the foundation on which all other DX improvements depend.
