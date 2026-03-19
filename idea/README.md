# arch-aware — Architecture Awareness for Multi-Module Projects

**Know your architecture with every code change.**

arch-aware is a Claude Code plugin that provides continuous architecture awareness for multi-module projects. It auto-discovers module graphs, validates cross-module contracts on every edit, detects architectural drift, and feeds architecture context into every coding session.

Designed as a **companion to [ADD (Agent Driven Development)](https://github.com/MountainUnicorn/add)** — but works standalone too.

[Install](#install) · [Quick Start](#quick-start) · [ADD Integration](#add-integration) · [Commands](#commands) · [Skills](#skills) · [How It Works](#how-it-works)

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](#)
[![Version](https://img.shields.io/badge/version-0.1.0-brightgreen.svg)](#)
[![Claude Code Plugin](https://img.shields.io/badge/Claude_Code-plugin-blueviolet.svg)](#)

---

## The Problem

Multi-module projects have architecture rules that live in developers' heads:
- "The API module should never import from batch processing"
- "Shared DTOs live in the `shared` module, not duplicated in feature modules"
- "The prescribing workflow touches these 4 modules in this specific order"

AI coding agents don't know any of this. They'll cheerfully create circular dependencies, bypass module boundaries, and modify shared contracts without checking consumers. CLAUDE.md helps, but it's static and easily ignored.

## The Solution

arch-aware makes architecture knowledge **active, not passive**:

| Layer | What it does | When it fires |
|-------|-------------|---------------|
| **SessionStart hook** | Injects module graph + boundary rules into Claude's context | Every session start |
| **PostToolUse hook** | Validates cross-module imports after every file edit | Every code change |
| **Stop hook** | Flags stale architecture docs, syncs to ADD learnings | Session end |
| **Rules** | Auto-loaded behavioral constraints for source files | When editing code |
| **Skills** | On-demand deep analysis (scan, guard, drift detection) | Explicitly or auto-invoked |
| **Subagent** | Independent architecture reviewer (trust-but-verify) | Part of ADD TDD cycle |

---

## Install

```
claude plugin install arch-aware
```

No runtime dependencies. No build step. Pure markdown, JSON, and shell scripts.

For development/testing:
```
claude --plugin-dir ./arch-aware
```

---

## Quick Start

### 1. Initialize architecture awareness

```
/arch-aware:init
```

Interviews you about your project (~3 minutes), scans modules, and generates:
- `docs/architecture.md` — the living architecture map
- `.arch-aware/config.json` — boundary rules and critical paths

If ADD is installed, it auto-integrates with your ADD workflow.

### 2. Work normally

Architecture awareness is now **automatic**:
- Every session starts with architecture context injected
- Every file edit is validated against boundary rules
- Cross-module changes trigger architecture skill auto-invocation

### 3. Deep analysis when needed

```
/arch-aware:scan          # Refresh the full architecture map
/arch-aware:impact <path> # Blast radius analysis before a change
```

---

## ADD Integration

arch-aware is built to complement ADD's methodology at every phase:

### Spec Phase (`/add:spec`)
The `arch-context` skill auto-invokes when specs reference multiple modules, ensuring specs account for architectural constraints.

### Plan Phase (`/add:plan`)
`/arch-aware:impact` feeds module impact analysis into implementation plans, helping ADD's planner assign work to the right modules in the right order.

### TDD Phase (`/add:tdd-cycle`)
- **RED**: Architecture context ensures cross-module integration tests are included
- **GREEN**: The `architecture-compliance` rule prevents boundary violations during implementation
- **VERIFY**: The `arch-reviewer` subagent acts as an independent architecture verifier in ADD's trust-but-verify pattern

### Verify Phase (`/add:verify`)
Architecture compliance is wired into ADD's quality gates:
- **Level 1 (Pre-commit)**: Import boundary check via PostToolUse hook
- **Level 4 (Pre-deploy)**: Full scan + drift detection via skills

### Retro Phase (`/add:retro`)
The `arch-drift` skill runs during retrospectives, and architecture discoveries auto-checkpoint to `.add/learnings.md` (Tier 3). Recurring patterns promote to `~/.claude/add/library.md` (Tier 2) during retro.

### Maturity Dial

arch-aware reads ADD's maturity level from `.add/config.json` and scales enforcement:

| Level | Boundary Rules | Circular Deps | Contract Validation | Drift Detection |
|-------|---------------|---------------|--------------------|-----------------| 
| **POC** | Advisory | Advisory | Skipped | Manual only |
| **Alpha** | Advisory | Enforced | Advisory | Manual only |
| **Beta** | Enforced | Enforced | Enforced | During retro |
| **GA** | Strict | Strict | Strict + all consumers | Every cycle |

### Knowledge Cascade

arch-aware slots into ADD's 3-tier knowledge system:

| Tier | What arch-aware provides |
|------|-------------------------|
| **Tier 1 (Plugin-Global)** | `knowledge/global.md` — universal multi-module architecture best practices |
| **Tier 2 (User-Local)** | Architecture patterns promoted during `/add:retro` to `~/.claude/add/library.md` |
| **Tier 3 (Project-Specific)** | Architecture discoveries appended to `.add/learnings.md` |

### Standalone Mode

If ADD is not installed, arch-aware works independently:
- All hooks, skills, and rules function normally
- Maturity defaults to "alpha" (moderate enforcement)
- Learnings are stored in `.arch-aware/learnings.md` instead of `.add/learnings.md`
- Architecture map is generated in `docs/architecture.md`

---

## Commands

| Command | Purpose | Output |
|---------|---------|--------|
| `/arch-aware:init` | Bootstrap architecture awareness via interview | `docs/architecture.md`, `.arch-aware/config.json` |
| `/arch-aware:scan` | Re-scan all modules and regenerate architecture map | Updated `docs/architecture.md` |
| `/arch-aware:impact` | Blast radius analysis for a file or module | Risk assessment + affected modules |

## Skills

| Skill | Purpose | Invocation |
|-------|---------|------------|
| `arch-context` | Inject architecture context for cross-module work | Auto-invoked when crossing module boundaries |
| `arch-scan` | Comprehensive module and dependency scan | Auto or explicit: "scan architecture" |
| `arch-guard` | Pre-implementation validation against boundary rules | Auto or explicit: "check if this change is safe" |
| `arch-drift` | Detect discrepancies between docs and code | Explicit: "check for drift", during `/add:retro` |

## Rules (Auto-loaded)

| Rule | What it enforces |
|------|-----------------|
| `architecture-compliance` | Module boundaries, dependency direction, shared contract discipline |
| `architecture-learning` | Auto-checkpoint discoveries to ADD knowledge cascade |

## Agent

| Agent | Purpose | Context |
|-------|---------|---------|
| `arch-reviewer` | Independent architecture compliance review | Isolated subagent, Sonnet model |

---

## How It Works

### Architecture Detection

arch-aware auto-detects your build system and module structure:

| Build System | Detection | Module Discovery |
|-------------|-----------|-----------------|
| Gradle | `settings.gradle(.kts)` | `include` directives |
| Maven | Root `pom.xml` | `<modules>` section |
| npm/yarn/pnpm | `package.json` workspaces | Workspace patterns |
| Cargo | `Cargo.toml` workspace | `members` list |
| Go | `go.work` / multiple `go.mod` | `use` directives / directory scan |
| Nx/Turbo/Lerna | Config files | Project configuration |

### Hook Lifecycle

```
Session Start
  │
  ├─▶ session-start.sh → Inject architecture context into Claude
  │
  │  ┌─ Developer works normally ─┐
  │  │                             │
  │  │  Edit/Write file            │
  │  │    │                        │
  │  │    └─▶ post-edit-validate.sh│
  │  │        ├─ Check imports     │
  │  │        ├─ Check boundaries  │
  │  │        └─ Flag violations   │
  │  │                             │
  │  └─────────────────────────────┘
  │
  └─▶ stop-check.sh → Flag stale docs, sync learnings
```

### Project Structure (after `/arch-aware:init`)

```
your-project/
├── .arch-aware/
│   ├── config.json      # Boundary rules, critical paths, project type
│   └── last-scan.json   # Timestamp and stats from last scan
├── docs/
│   └── architecture.md  # Living architecture map
├── .add/                # (if ADD is installed)
│   ├── config.json      # ADD reads maturity for enforcement scaling
│   └── learnings.md     # Architecture discoveries append here
└── CLAUDE.md            # References docs/architecture.md
```

---

## Supported Stacks

Tested with:
- **Java/Kotlin**: Gradle multi-module, Maven multi-module (Spring Boot, Quarkus)
- **TypeScript/JavaScript**: npm/yarn/pnpm workspaces (React, Next.js, NestJS)
- **Rust**: Cargo workspaces
- **Go**: Go workspaces, multi-module repos
- **Monorepo tools**: Nx, Turborepo, Lerna, Bazel

The import validation in PostToolUse hooks uses language-aware patterns. For unsupported languages, boundary checking falls back to file path analysis.

---

## Roadmap

| Version | Status | Focus |
|---------|--------|-------|
| **v0.1.0** | Current | Core: 3 commands, 4 skills, 2 rules, 1 agent, 3 hooks |
| **v0.2.0** | Next | Mermaid diagram generation, ArchUnit integration, build-system enforcement |
| **v1.0.0** | Planned | Visual architecture explorer, multi-repo support, CI hook for PR checks |

---

## License

MIT

---

**Know your architecture with every code change.**

Built as a companion to [ADD](https://github.com/MountainUnicorn/add). Works standalone too.
