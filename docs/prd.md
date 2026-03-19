# arch-aware — Product Requirements Document

**Version:** 0.1.0
**Created:** 2026-03-19
**Author:** peterpawluk
**Status:** Draft

## 1. Problem Statement

Multi-module software projects have architecture rules that live in developers' heads — "the API module should never import from batch processing," "shared DTOs live in the shared module," "the prescribing workflow touches these 4 modules in this specific order." AI coding agents don't know any of this. They cheerfully create circular dependencies, bypass module boundaries, and modify shared contracts without checking consumers. CLAUDE.md helps, but it's static and easily ignored.

arch-aware solves this by making architecture knowledge **active, not passive** — injecting module context into every Claude Code session and validating every file edit against declared boundary rules in real time.

## 2. Target Users

| Persona | Role | Pain Point |
|---------|------|------------|
| **Marco** | Senior Backend / Platform Lead | Spends 4 hrs/sprint reviewing PRs for architecture compliance in a 12-module Gradle monorepo |
| **Priya** | Mid-Level Feature Engineer | Introduced circular deps twice last quarter in a TypeScript pnpm workspace, caught only in code review |
| **James** | Engineering Manager | Architecture diagram is 8 months stale across 22-module monorepo |
| **Aisha** | Solo Developer | Splitting a Rust monolith into Cargo workspace members, needs Claude to respect new boundaries |

## 3. Success Metrics

| Metric | Target | Measurement |
|--------|--------|-------------|
| Time to magic moment | < 10 minutes | From `/arch-aware:init` to first real boundary violation caught |
| Per-edit validation latency | < 300ms | Wall-clock time for post-edit hook execution |
| False positive rate on init scan | 0% | Module detection matches actual project structure |
| Boundary violation detection rate | > 80% | Real violations caught vs. total violations in test corpus |

## 4. Scope

### In Scope (MVP)

| Component | Type | Purpose |
|-----------|------|---------|
| `session-start.sh` | SessionStart hook | Inject architecture context into Claude's session |
| `post-edit-validate.sh` | PostToolUse hook | Validate every source file edit against boundary rules with language-aware import matching |
| `stop-check.sh` | Stop hook | Flag stale architecture docs and suggest re-scan |
| `/arch-aware:init` | Slash command | Onboarding: detect build system, interview, generate config + docs |
| `/arch-aware:scan` | Slash command | Re-scan modules and regenerate architecture map |
| `scan-modules.sh` | Shell utility | Module detection for Gradle, Maven, npm/pnpm, Cargo |
| `architecture-compliance` | Auto-loaded rule | Behavioral constraint for boundary awareness |
| `architecture-learning` | Auto-loaded rule | Auto-checkpoint discoveries to ADD knowledge cascade |
| Architecture templates | Templates | Structured output for architecture map and config |
| `global.md` | Knowledge | Architecture best practices for Claude's baseline reasoning |
| Platform compat layer | Shared functions | Portable wrappers using perl fallbacks for macOS |
| Override mechanism | Feature | `ARCH_AWARE_SKIP=1` env var + `// arch-aware:allow` inline comments |
| Import resolution maps | Feature | Module-to-import-path mappings per language in config.json |
| Config caching | Feature | Pre-processed config at session start for <300ms per-edit latency |

### Out of Scope

1. Not a build tool — never modifies build files
2. Not a linter or static analyzer — module-boundary level only
3. Not a CI/CD tool — runs inside Claude Code sessions
4. Not a runtime dependency manager
5. Not a code generator — generates docs and config only
6. Not a migration tool
7. Not a multi-repo tool — single repository only
8. Not a visual diagramming tool (post-MVP)
9. Not a permissions system (no CODEOWNERS integration)
10. Not a security boundary — does not detect dynamic imports, re-exports, path aliases, or runtime DI

## 5. Architecture

### Tech Stack

| Layer | Technology | Version | Notes |
|-------|-----------|---------|-------|
| Scripts | Bash (POSIX) | POSIX-compatible | All hooks and scanner |
| Fallbacks | Perl | 5.x | macOS compatibility for grep -oP, stat -c, date -d |
| Configuration | JSON | — | Plugin manifest, arch config |
| Documentation | Markdown | — | Skills, rules, commands, knowledge, templates |

### Infrastructure

| Component | Choice | Notes |
|-----------|--------|-------|
| Git Host | GitHub | github.com |
| Cloud Provider | None | Plugin runs locally in Claude Code |
| CI/CD | GitHub Actions | ShellCheck linting, BATS tests |
| Containers | None | Pure markdown + shell |
| IaC | None | — |

### Environment Strategy

| Environment | Purpose | Deploy Trigger |
|-------------|---------|----------------|
| Local | Development & testing | `claude --plugin-dir ./arch-aware` |
| Published | Plugin registry / npm | Manual publish with approval |

**Environment Tier:** 2 (local + publish)

## 6. Milestones & Roadmap

### Current Maturity: POC

### Roadmap

| Milestone | Goal | Target Maturity | Status | Success Criteria |
|-----------|------|-----------------|--------|------------------|
| M1: MVP | Core plugin with hooks, commands, scanner | Alpha | NOW | 3 hooks + 2 commands + scanner working on 4 build systems |
| M2: Polish | Mermaid diagrams, ArchUnit integration, build-system enforcement | Beta | NEXT | Visual architecture map, CI integration |
| M3: Platform | Visual explorer, multi-repo support, CI PR checks | GA | LATER | Production-grade for enterprise teams |

### Milestone Detail

#### M1: MVP [NOW]
**Goal:** Deliver the magic moment — first boundary violation caught in <10 min
**Appetite:** 8-11 days
**Target maturity:** Alpha
**Features:**
- session-start hook — inject architecture context
- post-edit-validate hook — real-time boundary checking with language-aware imports
- stop-check hook — stale doc flagging
- /arch-aware:init — onboarding interview + scaffold
- /arch-aware:scan — re-scan and regenerate architecture map
- scan-modules.sh — Gradle, Maven, npm/pnpm, Cargo detection
- Override mechanism — env var + inline comments
- Platform compatibility — POSIX with perl fallbacks
**Success criteria:**
- [ ] All 3 hooks fire correctly in Claude Code session
- [ ] Module detection works for Gradle, Maven, npm, Cargo
- [ ] Boundary violation caught within 10 minutes of init
- [ ] <300ms per-edit validation
- [ ] Override mechanism prevents false-positive blocking

### Maturity Promotion Path

| From | To | Requirements |
|------|-----|-------------|
| poc -> alpha | Feature specs for all MVP components, test coverage >20%, CI pipeline |
| alpha -> beta | 50%+ test coverage, PR workflow, 2+ environments tested, spec-driven evidence |
| beta -> ga | 90%+ test coverage, all quality gates blocking, multi-stack testing, release tags |

## 7. Key Features

### Feature 1: Architecture Context Injection (SessionStart Hook)
Injects a structured summary of the module graph, boundary rules, and critical paths into Claude's context at the start of every session. This ensures Claude always knows the architecture before writing code.

### Feature 2: Real-Time Boundary Validation (PostToolUse Hook)
After every file edit, validates imports against declared boundary rules using language-specific import resolution. Catches violations in seconds rather than minutes (CI) or hours (code review).

### Feature 3: Module Scanner
Auto-detects build systems (Gradle, Maven, npm/pnpm, Cargo) and discovers module structure. Generates a living `docs/architecture.md` document and `.arch-aware/config.json` with boundary rules.

### Feature 4: Override Mechanism
`ARCH_AWARE_SKIP=1` env var for emergency bypass, `// arch-aware:allow` inline comments for intentional exceptions. Prevents the tool from blocking valid work during emergencies.

### Feature 5: ADD Integration
Reads maturity level from `.add/config.json` to scale enforcement. Architecture discoveries feed into `.add/learnings.md`. Integrates with ADD quality gates at Level 1 (pre-commit) and Level 4 (pre-deploy).

## 8. Non-Functional Requirements

- **Performance:** <300ms per-edit validation. Config cached at session start.
- **Portability:** All scripts POSIX-compatible with perl fallbacks. Must work on macOS (primary Claude Code platform) and Linux.
- **Reliability:** Zero false positives on module detection. Clear error messages when detection fails.
- **Extensibility:** New build systems can be added by implementing a detection function in scan-modules.sh.

## 9. Open Questions

- Should `/arch-aware:impact` (blast radius analysis) be MVP or v0.2.0?
- What's the best approach for testing shell hooks in CI? BATS framework?
- Should the plugin support a `.arch-aware/overrides.json` for persistent rule exceptions?

## 10. Revision History

| Date | Version | Author | Changes |
|------|---------|--------|---------|
| 2026-03-19 | 0.1.0 | peterpawluk | Initial draft from /add:init interview |
