# arch-aware

**Architecture awareness for multi-module projects.**

arch-aware is a Claude Code plugin that catches boundary violations, circular dependencies, and architectural drift in real time during coding sessions. It auto-discovers your module graph, validates every file edit against boundary rules, and injects architecture context into every session.

## The Problem

Multi-module projects have architecture rules that live in developers' heads. AI coding agents don't know any of this. They'll create circular dependencies, bypass module boundaries, and modify shared contracts without checking consumers.

arch-aware makes architecture knowledge **active, not passive**.

## Install

```
claude plugin install arch-aware
```

No runtime dependencies. No build step. Pure markdown, JSON, and shell scripts.

For development/testing:
```
claude --plugin-dir ./arch-aware
```

## Quick Start

### 1. Initialize

```
/arch-aware:init
```

Auto-detects your build system, scans modules, asks 1 question (~1 minute). Or instant with `--defaults`.

### 2. Work normally

Architecture awareness is now automatic:
- Every session starts with architecture context injected
- Every file edit is validated against boundary rules
- Session end checks for stale architecture docs

### 3. When violations are caught

```
[WARN] BOUNDARY: api cannot import from batch
  File: src/main/java/com/example/api/ReportService.java:7
  Rule: "API and batch are independent entry points"
  Fix: Remove the import. Extract shared functionality to a shared module.
```

## Supported Build Systems

| Build System | Status |
|---|---|
| Gradle (Groovy & Kotlin DSL) | Supported |
| Maven | Supported |
| npm/pnpm workspaces | Supported |
| Cargo workspaces | Supported |
| Go workspaces | v0.2.0 |
| Docker Compose (services) | Supported |
| Nx/Turbo/Lerna/Bazel | v0.2.0+ |

Mixed build systems (e.g., Gradle backend + npm frontend) are supported.

## Commands

| Command | Purpose |
|---------|---------|
| `/arch-aware:init` | Initialize architecture awareness |
| `/arch-aware:scan` | Re-scan modules and refresh architecture map |

## Skills

| Skill | Purpose | Invocation |
|-------|---------|------------|
| `arch-context` | Architecture context for cross-module work | Auto-invoked |
| `arch-scan` | Comprehensive module and dependency scan | "scan architecture" |
| `arch-guard` | Pre-implementation boundary validation | "check if this change is safe" |
| `arch-drift` | Detect architecture drift | "check for drift" |

## Hooks

| Hook | Event | Purpose |
|------|-------|---------|
| `session-start.sh` | SessionStart | Inject architecture context |
| `post-edit-validate.sh` | PostToolUse (Edit/Write) | Validate boundary rules |
| `stop-check.sh` | Stop | Flag stale architecture docs |

## Override Mechanism

For emergencies or intentional exceptions:

| Level | Method | Scope |
|---|---|---|
| Session | `ARCH_AWARE_SKIP=1` env var | All validation disabled |
| File | `// arch-aware:disable` comment at top | All checks for that file |
| Line | `// arch-aware:allow` on import line | That specific import |
| Config | `exceptions` array in boundary rules | Permanent with reason + expiry |

## Maturity Scaling

arch-aware scales enforcement based on project maturity:

| Level | Boundary Rules | Severity |
|---|---|---|
| POC | Advisory | `[INFO]` |
| Alpha | Advisory | `[WARN]` |
| Beta | Enforced | `[BLOCK]` |
| GA | Strict | `[BLOCK] (strict)` |

If [ADD](https://github.com/MountainUnicorn/add) is installed, maturity is read from `.add/config.json`. Otherwise defaults to alpha.

## ADD Integration

arch-aware is designed as a companion to [ADD (Agent Driven Development)](https://github.com/MountainUnicorn/add), but works standalone too.

When ADD is installed:
- Reads maturity level for enforcement scaling
- Architecture discoveries feed into `.add/learnings.md`
- Quality gate integration at Level 1 (pre-commit) and Level 4 (pre-deploy)
- `arch-drift` skill runs during `/add:retro`
- Knowledge slots into ADD's 3-tier cascade as supplementary Tier 1

## How It Works

### Architecture Detection

Scans build files to discover modules and their dependencies. Generates language-specific import patterns for accurate violation detection:

- **Java/Kotlin**: Package paths from `build.gradle` group + module name
- **TypeScript/JavaScript**: Package names from `package.json`
- **Rust**: Crate names from `Cargo.toml` (with `-` to `_` conversion)
- **Docker Compose**: Service names from `docker-compose.yml`, `depends_on` + env var references for deps
- **Docker Compose services**: HTTP hostnames (`http://service-name:port`) matched anywhere in code

### Hook Lifecycle

```
Session Start
  → session-start.sh: Parse config, build structured context, cache for fast reads

  Developer works normally
    → post-edit-validate.sh (per edit):
        Read cached config → determine module → match imports → check boundaries

Session End
  → stop-check.sh: Check build file timestamps, flag stale docs
```

### Files Generated

After `/arch-aware:init`:
```
.arch-aware/
├── config.json       # Boundary rules, module map, import patterns
├── last-scan.json    # Scan timestamp and stats
└── .cache/           # Session state (gitignored)
docs/
└── architecture.md   # Living architecture map
```

## Design Decisions

1. **POSIX-portable scripts** with perl fallbacks for macOS compatibility
2. **Language-specific import matching** — not naive string grep (~85% detection vs ~15%)
3. **Structured context builder** — boundary rules first, not truncated docs
4. **Override mechanism in MVP** — a tool that blocks valid work gets uninstalled
5. **Text-based severity prefixes** — `[WARN]` not emoji, for accessibility and grep-ability
6. **Standalone-first** — works without ADD, better with it

## License

MIT
