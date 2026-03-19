# Product Architect Analysis: arch-aware

> Claude Code plugin for continuous architecture awareness in multi-module projects.
> Analysis date: 2026-03-19

---

## 1. User Personas

### Persona A: "Marco" — Senior Backend Engineer, Platform Team

- **Role**: Senior engineer / tech lead on a platform team responsible for shared libraries and cross-cutting concerns in a Java/Kotlin monorepo.
- **Team size**: 8-person platform team within a 40-person engineering org. 3 other feature teams consume his modules.
- **Tech stack**: Kotlin, Gradle multi-module (12 modules), Spring Boot, PostgreSQL. Uses ADD at Alpha maturity.
- **Pain points**:
  - Feature teams routinely bypass the shared module and duplicate DTOs into their own modules, creating contract sprawl he discovers weeks later.
  - Claude Code sessions are context-blind: agents happily add `project(':batch')` dependencies from the API module, violating the separation he spent months establishing.
  - Architecture decisions live in his head and a stale Confluence page nobody reads. Onboarding a new team member means a 2-hour walkthrough.
  - He spends ~4 hours per sprint reviewing PRs purely for architectural compliance — time he would rather spend on design work.
- **Goals**: Codify architecture rules so agents and junior engineers respect them without his constant oversight. Reduce architecture review time by 75%. Make the architecture document self-maintaining.

### Persona B: "Priya" — Full-Stack Engineer, Feature Team

- **Role**: Mid-level engineer on a feature team. Works across 3-4 modules per sprint (frontend, BFF, service, shared).
- **Team size**: 5-person feature squad. No dedicated architect on the team.
- **Tech stack**: TypeScript, pnpm workspaces (8 packages), Next.js frontend, NestJS backend, shared types package. Uses Claude Code daily but not ADD.
- **Pain points**:
  - She does not know the full dependency graph. When she changes a shared type, she manually greps for consumers and usually misses one, causing CI failures 20 minutes later.
  - Cross-module features require her to hold the entire architecture in working memory. By the third module, she has lost track of which imports are "safe" and which are forbidden.
  - She has introduced circular dependencies twice in the past quarter. Both times, the issue was caught in code review after she had already built on top of the bad dependency.
  - The team has no architecture documentation. Tribal knowledge from the tech lead who left 6 months ago.
- **Goals**: Get immediate feedback when a code change breaks an architecture rule. Stop being surprised by downstream breakage. Build confidence when working cross-module.

### Persona C: "James" — Engineering Manager / Part-Time Architect

- **Role**: Engineering manager for 3 squads. Acts as the de facto architect because nobody else will. Codes ~30% of his time.
- **Team size**: 18 engineers across 3 squads, plus 2 contractors. Monorepo with 22 Gradle modules.
- **Tech stack**: Java 21, Gradle, Spring Boot microservices in a monorepo. Evaluating ADD for the team. Currently at what would be "Alpha" maturity.
- **Pain points**:
  - He drew an architecture diagram 8 months ago. It is now wrong in at least 5 places but he does not have time to update it, and nobody else knows what it should look like.
  - Two squads independently created utility modules that overlap by 60%. He wants to merge them but cannot assess the blast radius.
  - New contractors routinely create dependencies that break the layered architecture because there is no enforcement mechanism — only a wiki page with "guidelines."
  - He needs to justify architecture investment to leadership but has no metrics on architecture health.
- **Goals**: Establish enforceable architecture guardrails across all 3 squads without becoming a bottleneck. Get a measurable "architecture health score" he can trend over time. Reduce architecture-related bugs that escape to production.

### Persona D: "Aisha" — Solo Developer / Indie, Growing Codebase

- **Role**: Solo developer building a SaaS product. Started as a single module, now splitting into 4 Cargo workspace members as complexity grows.
- **Team size**: 1 (herself). Occasionally brings in a contractor for frontend work.
- **Tech stack**: Rust (Cargo workspace), 4 crates (api, core, db, shared). Uses Claude Code extensively as a "pair programmer." No ADD.
- **Pain points**:
  - She is splitting a monolith into modules for the first time and is unsure if her boundaries are correct.
  - Claude Code keeps suggesting imports that cross boundaries she is trying to establish, because it has no awareness of her intended architecture.
  - She does not have a team to review her architecture decisions. She wants a second opinion from tooling.
  - Her architecture doc is a text file she updates sporadically. It is already drifting from reality.
- **Goals**: Get architecture guidance during the monolith-to-modules transition. Have Claude Code respect the module boundaries she is creating. Keep the architecture document automatically in sync with the code.

---

## 2. User Workflows

### Marco (Platform Lead) — Daily Workflow

1. **Morning**: Opens Claude Code on the monorepo. `session-start.sh` fires, injecting the module graph, 6 boundary rules, and "Alpha maturity" into context. Marco sees the summary and knows the architecture map was last scanned 2 days ago.
2. **Feature work**: Implements a new shared DTO in the `shared` module. The `post-edit-validate.sh` hook fires and reports: "SHARED CONTRACT MODIFIED: shared/PatientAddress.kt. Consumers in other modules may need updating." Marco proactively updates the 2 consuming modules.
3. **PR review**: A feature team PR adds `project(':batch')` to the API module. Marco asks Claude to run `/arch-aware:impact api` and gets a structured risk assessment showing this violates a boundary rule. He pastes the output into the PR comment instead of writing a manual explanation.
4. **Weekly scan**: Runs `/arch-aware:scan` to regenerate the architecture map. Notices a new undocumented dependency from `prescribing` to `notifications`. Updates boundary rules to either allow or forbid it.

### Priya (Feature Engineer) — Cross-Module Feature

1. **Spec phase**: Priya starts a feature that touches `frontend`, `bff`, and `shared-types`. At session start, arch-aware injects the module graph. She sees that `shared-types` has 5 consumers.
2. **Pre-implementation**: She runs `/arch-aware:impact shared-types` to understand the blast radius before touching the shared package. The output shows 3 other packages consume the type she needs to change.
3. **Implementation**: She adds a new optional field to a shared interface. The `post-edit-validate.sh` hook fires and notes the contract modification but does not block (additive change). She proceeds.
4. **Mistake caught**: She accidentally imports a utility from `admin-dashboard` into `frontend`. The hook fires immediately: "BOUNDARY VIOLATION: frontend imports from admin-dashboard (forbidden)." She removes the import and extracts the shared utility to `shared-types` instead.
5. **Session end**: `stop-check.sh` notes that `package.json` was modified. It suggests running `/arch-aware:scan`.

### James (Manager/Architect) — Architecture Health Review

1. **Quarterly review**: James runs `/arch-aware:init` for the first time on the 22-module monorepo. The 3-minute interview captures boundary rules and critical paths from his head into `.arch-aware/config.json`.
2. **Drift detection**: After 2 months, he runs the `arch-drift` skill. Gets a report showing 4 undocumented dependencies, 1 phantom module (deleted but still in docs), and 2 boundary violations that crept in.
3. **Metrics reporting**: He uses the drift report counts (violations per module, drift items per category) to build a slide showing architecture health trend for the engineering all-hands.
4. **Enforcement escalation**: After 3 months of advisory-mode (Alpha), he bumps maturity to Beta. Boundary violations now block agents from proceeding. Architecture compliance improves measurably.

### Aisha (Solo Developer) — Monolith Split

1. **Initialization**: Aisha runs `/arch-aware:init` on her newly-created Cargo workspace. The scan finds 4 crates and maps their dependencies. The interview (2 questions — boundaries and shared modules) takes 90 seconds.
2. **Guided splitting**: She asks Claude to help move authentication logic from `core` to a new `auth` crate. Claude reads the architecture context, identifies that `api` and `db` both depend on `core`, and suggests the extraction path that avoids circular dependencies.
3. **Boundary reinforcement**: Two days later, Claude suggests adding a `use db::connection` in the `api` crate. The hook fires: "BOUNDARY VIOLATION: api imports from db (forbidden). API should go through core." Aisha realizes her intended layered architecture is being respected.
4. **Doc sync**: After a week of refactoring, she runs `/arch-aware:scan`. The architecture document auto-regenerates, reflecting the new `auth` crate and updated dependency graph. She did not have to manually update anything.

---

## 3. Magic Moment

The magic moment is: **the first time arch-aware catches a real boundary violation during a coding session that the user would not have caught until CI or code review**.

Specifically, the user is in the middle of implementing a feature. Claude (or the user) adds an import that crosses a module boundary. Within seconds, `post-edit-validate.sh` fires and prints a clear, specific warning:

```
BOUNDARY VIOLATION in api: imports from 'batch' (forbidden)
   src/main/java/com/example/api/ReportService.java:7: import com.example.batch.BatchScheduler
```

The user realizes: "This plugin just saved me from a 30-minute CI cycle and a PR rejection." That is the hook. Everything else — drift detection, impact analysis, ADD integration — is valuable but secondary to this one moment of immediate, contextual correction.

**Why this is the right magic moment**:
- It happens during the user's natural workflow, not as a separate activity.
- The feedback is instant (PostToolUse hook, not a separate command to run).
- The value is concrete and personal: the user avoided a mistake they were about to make.
- It requires almost no learning curve: the output is self-explanatory.
- It happens early: boundary violations are common enough that most users will trigger one within their first or second session after `/arch-aware:init`.

**Time to magic moment**: Under 10 minutes. 3 minutes for `/arch-aware:init`, then normal coding until the first boundary violation is caught. For a multi-module project with established boundary rules, this typically happens within the first session.

---

## 4. User Stories

### Initialization

1. As Marco (platform lead), I want to run a single command that scans my Gradle monorepo and generates an architecture map, so that I do not have to manually document 12 modules and their dependencies.

2. As Priya (feature engineer), I want the init interview to take less than 5 minutes and ask only questions I can answer without researching, so that I actually complete the setup instead of abandoning it.

3. As James (manager), I want arch-aware to auto-detect my build system without me specifying it, so that setup works for teams using different stacks without per-team configuration.

4. As Aisha (solo dev), I want arch-aware to work without ADD installed, defaulting to sensible enforcement levels, so that I do not have to adopt a full methodology just to get architecture guardrails.

### Daily Use

5. As Priya, I want every Claude Code session to start with my project's module graph and boundary rules already in context, so that Claude never suggests imports that violate our architecture.

6. As Marco, I want every file edit to be checked against boundary rules in real time, so that violations are caught before I finish implementing — not after I push.

7. As Priya, I want clear, actionable error messages when a boundary is violated (which rule, which file, which line), so that I can fix the violation immediately without investigating.

8. As Aisha, I want arch-aware to detect when I modify a shared contract and list all consumers, so that I update every consumer in the same session instead of discovering breakage later.

9. As Marco, I want arch-aware to detect potential circular dependencies as they are introduced, so that my team never merges a circular dependency that takes hours to untangle.

### Impact Analysis

10. As James, I want to run a blast radius analysis on any module before approving a cross-cutting refactor, so that I can allocate testing resources proportionally to the risk.

11. As Priya, I want impact analysis to tell me the specific files in other modules that consume a shared type I am changing, so that I can update them all in one PR instead of causing downstream breakage.

12. As Marco, I want impact analysis to flag when a change touches a critical path (like the prescribing workflow), so that I can require additional integration testing.

### Drift Detection

13. As James, I want a drift report that quantifies how far the codebase has drifted from the documented architecture, so that I can trend architecture health over time and present it to leadership.

14. As Marco, I want to detect when DTOs have been duplicated from the shared module into feature modules, so that I can eliminate contract sprawl before it becomes entrenched.

15. As Aisha, I want arch-aware to flag modules in the architecture doc that no longer exist in the code, so that my documentation stays honest.

### ADD Integration

16. As Marco (ADD user at Alpha maturity), I want architecture boundary enforcement to scale with my ADD maturity level, so that early-stage projects get guidance without blocking and mature projects get strict enforcement.

17. As James, I want architecture discoveries from coding sessions to auto-checkpoint into `.add/learnings.md`, so that knowledge accumulates without manual effort.

18. As Marco, I want the arch-reviewer subagent to independently verify architecture compliance during ADD's verify phase, so that I have a trust-but-verify check that does not depend on the implementing agent's self-assessment.

### Edge Cases and Resilience

19. As Priya, I want arch-aware to gracefully skip validation when it cannot determine which module a file belongs to, so that I am never blocked by a false positive on files outside the module structure (scripts, config, top-level files).

20. As Aisha, I want arch-aware to work on a project that is partway through a monolith-to-modules split, where some code is not yet in any module, so that I get value immediately without waiting for a clean architecture.

21. As Marco, I want to override a boundary rule for a specific file or PR when a deliberate exception is needed, so that the tool does not become an obstacle for intentional architecture evolution.

22. As James, I want arch-aware to handle a 22-module project without noticeably slowing down Claude Code sessions, so that the overhead of architecture awareness is imperceptible to my team.

---

## 5. MVP Scope (v0.1.0)

The MVP must deliver the magic moment: catching a real boundary violation during a coding session. Everything else is either a path to that moment or a natural consequence of it.

### Must Ship

**Hooks (all 3)**:
- `session-start.sh` — Inject architecture context (module list, boundary rules, maturity level) into Claude's session context. Without this, Claude has no architecture awareness.
- `post-edit-validate.sh` — Validate every source file edit against boundary rules. This IS the magic moment. Must support import-pattern checking for Java, Kotlin, TypeScript, JavaScript, Rust, Go, and Python. Must detect shared contract modifications. Must detect potential circular dependencies.
- `stop-check.sh` — Flag stale architecture docs and suggest re-scan when build files changed. Lightweight; ensures the architecture map does not silently rot.

**Commands (2 of 3)**:
- `/arch-aware:init` — The onboarding path. Must detect Gradle, Maven, npm/pnpm workspaces, and Cargo workspaces. Must conduct a brief interview (3-5 questions). Must generate `docs/architecture.md` and `.arch-aware/config.json`. Without init, users cannot configure boundary rules, and the hooks have nothing to enforce.
- `/arch-aware:scan` — Re-scan modules and regenerate the architecture map. Required for keeping the architecture doc current after the initial setup.

**Rules (1 of 2)**:
- `architecture-compliance` — Auto-loaded rule enforcing boundary awareness when editing source files. This is the behavioral layer that makes Claude proactively check boundaries even without the hook firing.

**Scripts (1)**:
- `scan-modules.sh` — Module detection for Gradle, Maven, npm/pnpm, and Cargo. Go support can wait for v0.2.0 since the detection logic for `go.work` and multi-`go.mod` is more complex.

**Templates (2)**:
- `architecture.md` template — Structured output for the architecture map.
- `config.json` template — Schema for boundary rules, shared modules, critical paths.

**Knowledge (1)**:
- `knowledge/global.md` — Architecture best practices that inform Claude's behavior even before project-specific context is loaded.

### Explicitly Deferred to Post-MVP

- `/arch-aware:impact` command (useful but not required for the magic moment)
- `arch-context` skill (session-start hook covers the basic version of this)
- `arch-scan` skill (the `/scan` command covers this)
- `arch-guard` skill (the PostToolUse hook covers real-time validation; the skill adds pre-implementation analysis)
- `arch-drift` skill (drift detection is valuable but not part of the core loop)
- `arch-reviewer` subagent (requires ADD integration and isolated agent support)
- `architecture-learning` rule (requires ADD's learnings infrastructure)
- Go workspace and multi-module detection
- Nx, Turborepo, Lerna, Bazel support

### MVP Build System Support

| Build System | MVP | Post-MVP |
|---|---|---|
| Gradle | Yes | - |
| Maven | Yes | - |
| npm/pnpm workspaces | Yes | - |
| Cargo workspaces | Yes | - |
| Go workspaces | No | v0.2.0 |
| Nx/Turbo/Lerna/Bazel | No | v0.2.0+ |

### MVP Delivery Estimate

The MVP is small. All components are shell scripts and markdown. No compilation, no dependencies, no runtime. A focused developer using Claude Code with ADD should be able to ship v0.1.0 in 3-5 days of implementation, plus 2 days of testing across Gradle, Maven, npm, and Cargo projects.

---

## 6. v1.0 Scope

v1.0 is the "complete product" — everything needed for arch-aware to be a reliable, daily-use tool for teams of any size on any supported stack.

### v0.2.0 — Depth (post-MVP, ~2 weeks after v0.1.0)

- `/arch-aware:impact` command with full blast radius analysis, risk levels, and specific file lists.
- `arch-guard` skill for pre-implementation validation (check before you code, not just after).
- `arch-drift` skill for detecting undocumented dependencies, phantom modules, boundary erosion, contract sprawl, and dead modules.
- Go workspace and multi-`go.mod` support in `scan-modules.sh`.
- Nx, Turborepo, and Lerna detection and module scanning.
- `architecture-learning` rule for auto-checkpointing discoveries.
- Mermaid diagram generation in `docs/architecture.md` for projects that support it.

### v0.3.0 — Intelligence (~4 weeks after v0.1.0)

- `arch-reviewer` subagent for independent architecture compliance verification.
- `arch-context` skill with full auto-invocation when editing files that cross module boundaries.
- Transitive dependency analysis at Beta+ maturity (module A depends on B depends on C = A transitively depends on C).
- Hub module detection (modules with more than 3 dependents flagged as high-impact).
- Shared contract inventory: automatic enumeration of public interfaces, exported types, and pub traits across all shared modules.
- Drift metrics trending: `.arch-aware/last-scan.json` stores historical violation counts so drift can be compared across scans.

### v1.0.0 — Polish and Scale (~8 weeks after v0.1.0)

- Bazel support for module detection.
- Python (setuptools, Poetry, uv workspaces) support for module detection.
- Full ADD integration: architecture compliance wired into all ADD quality gates (Level 1 through Level 4).
- Retro integration: `arch-drift` auto-runs during `/add:retro`, findings formatted as retrospective items, recurring patterns promoted to Tier 2 library.
- Override mechanism: users can whitelist specific violations with an inline comment (`// arch-aware:allow boundary(batch)`) for intentional exceptions.
- Performance optimization: caching scan results so PostToolUse hooks run in under 200ms even on 30+ module projects.
- Architecture health score: single numeric score (0-100) computed from violation count, drift items, cycle count, and staleness. Trackable over time.
- Multi-language import patterns: robust regex patterns for Java, Kotlin, TypeScript, JavaScript, Rust, Go, Python, C#, and Swift.

---

## 7. Anti-Scope

arch-aware will explicitly NOT do the following:

1. **Not a build tool or build plugin**. arch-aware does not modify Gradle files, Maven POMs, package.json, or Cargo.toml. It reads them for module discovery but never writes to them. Build-level dependency enforcement (Gradle `api` vs `implementation`, Maven `<scope>`) is the build tool's job.

2. **Not a linter or static analysis tool**. arch-aware does not check code style, find bugs, enforce naming conventions, or run type checking. It operates at the module-boundary level only. Tools like ESLint, Detekt, Clippy, and golangci-lint handle code-level quality.

3. **Not a CI/CD pipeline tool**. arch-aware runs inside Claude Code sessions. It does not run in GitHub Actions, Jenkins, or any CI system. If users want architecture checks in CI, they should use ArchUnit, Dependency Cruiser, or cargo-deny in their pipeline. arch-aware is the design-time complement to those build-time tools.

4. **Not a runtime dependency manager**. arch-aware does not resolve transitive external dependencies (e.g., which version of Jackson does module-api pull in via module-service). It only tracks inter-module dependencies within the project. Dependency management is the job of the build system and tools like Dependabot.

5. **Not a code generator**. arch-aware does not generate boilerplate, scaffolding, module templates, or interface stubs. It generates documentation (architecture.md) and configuration (config.json), but never source code. If a user needs a new module scaffold, that is a separate tool or script.

6. **Not a migration tool**. arch-aware does not automate monolith-to-microservices migration, module extraction, or dependency inversion refactoring. It provides awareness and analysis (impact, drift) to inform those decisions, but the actual refactoring is done by the developer or Claude in the coding session.

7. **Not a multi-repo tool**. arch-aware operates within a single repository. It does not track dependencies across repositories, git submodules, or package registries. Cross-repo architecture is a fundamentally different problem that requires registry-level analysis. If a monorepo tool (Nx, Turborepo) manages the boundaries, arch-aware reads that; but it does not span separate git repos.

8. **Not a visual diagramming tool**. arch-aware generates text-based and Mermaid dependency graphs in markdown. It does not produce interactive visualizations, drag-and-drop architecture diagrams, or UML editors. Users who want rich visual tooling should use draw.io, Structurizr, or IcePanel. arch-aware's output is designed to be read by Claude, not displayed in a UI.

9. **Not a permissions or access control system**. arch-aware does not enforce who can modify which modules. It does not integrate with CODEOWNERS, branch protection rules, or file-level permissions. Organizational enforcement is GitHub/GitLab's responsibility.

10. **Not a test runner or test generator**. arch-aware may recommend running specific test suites when a critical path is affected, but it does not execute tests, generate test cases, or verify test coverage. Testing infrastructure is orthogonal to architecture awareness.

---

## 8. Adoption Funnel

### Stage 1: Discovery

**How users find arch-aware**:
- Word of mouth from ADD users who get it as a recommended companion plugin.
- Claude Code plugin directory / registry (when available).
- Blog post or tweet showing a real boundary violation catch with the "aha!" moment screenshot.
- GitHub README linked from ADD's documentation.

**Drop-off risk**: Users who do not work on multi-module projects see no relevance. The README must immediately qualify the audience: "For projects with 2+ modules."

**Mitigation**: The first line of the README states the target audience. The plugin description in the registry includes "multi-module" prominently.

### Stage 2: Install

**Action**: `claude plugin install arch-aware`

**Drop-off risk**: Minimal. Single command, no dependencies, no build step. The only risk is if the plugin registry has friction (authentication, approval delays).

**Mitigation**: Also support `claude --plugin-dir ./arch-aware` for local install from a git clone. Zero friction path.

### Stage 3: Initialization

**Action**: `/arch-aware:init`

**Drop-off risk**: This is the highest-risk stage. The interview takes 3 minutes. Users who do not finish the interview get no value. Users who give poor answers to the boundary rules question get weak enforcement.

**Mitigation**:
- Auto-detect as much as possible (project type, module list, dependencies) so the interview is confirmatory, not exploratory.
- Default boundary rules based on architecture style (e.g., layered = "lower layers cannot import upper layers") so users can accept defaults.
- Show immediate output after each step ("Found 8 modules, 14 dependencies") to sustain engagement.
- If the user exits early, save partial progress and resume on next `/arch-aware:init`.

### Stage 4: First Session (Activation)

**Action**: User starts a normal Claude Code session. `session-start.sh` fires and injects context.

**Drop-off risk**: If the user does not encounter a boundary violation in the first session, the plugin feels invisible. They may forget it exists.

**Mitigation**:
- The session-start message includes a visible summary ("Architecture awareness active: 8 modules, 3 boundary rules, 2 critical paths"). This reminds the user the plugin is working.
- If the architecture map is stale (>7 days), the stop hook nudges the user to re-scan. This creates a natural re-engagement point.

### Stage 5: Magic Moment (First Catch)

**Action**: `post-edit-validate.sh` catches a real boundary violation.

**Drop-off risk**: If the user has very few boundary rules (or none), violations are never caught. If the rules are too aggressive, the user gets false positives and disables the plugin.

**Mitigation**:
- The init interview specifically asks about forbidden dependencies. Even one rule ("API cannot import batch") is enough for the magic moment.
- At POC/Alpha maturity, violations are advisory, not blocking. Users see value without feeling restricted.
- False positives are minimized by only checking language-aware import patterns, not arbitrary string matches.

### Stage 6: Habitual Use

**Action**: User relies on arch-aware as part of their daily workflow. Runs `/arch-aware:scan` periodically. Uses `/arch-aware:impact` before cross-cutting changes.

**Drop-off risk**: The architecture map becomes stale and the user stops trusting it. Or the team changes composition and new members do not know about the plugin.

**Mitigation**:
- Stop hook nudges when the architecture map is older than 7 days.
- Architecture doc includes a header noting it is auto-generated and how to refresh it.
- For teams using ADD: architecture awareness is wired into the ADD workflow (spec, plan, verify phases), so it surfaces automatically even if the user does not think about it.

### Stage 7: Team Spread

**Action**: One team member installs arch-aware and the rest of the team benefits because the architecture doc and config are committed to the repo.

**Drop-off risk**: Other team members do not install the plugin and do not get hook-level enforcement.

**Mitigation**: `.arch-aware/config.json` and `docs/architecture.md` are committed to the repo. Even team members without the plugin installed benefit from the documentation and the `architecture-compliance` rule (if they use Claude Code at all). The plugin is additive: having it gives you hooks; not having it still gives you the docs.

---

## 9. Success Metrics

### Plugin-Level Metrics (measurable from plugin telemetry)

| Metric | Target (6 months post-launch) | How to Measure |
|---|---|---|
| **Installs** | 500+ | Plugin registry download count |
| **Weekly active users** | 200+ (40% retention) | Users with at least 1 session-start hook fire per week |
| **Init completion rate** | >80% | Users who run `/arch-aware:init` and get a generated `config.json` |
| **Time to magic moment** | <10 minutes | Time between first `init` and first boundary violation caught |
| **Violations caught per session** | 0.3-0.8 avg | PostToolUse hook violation output count per session (too low = no value, too high = false positives) |
| **Scan frequency** | 1+ per week per project | `/arch-aware:scan` invocations |
| **Stale architecture rate** | <20% of projects >14 days stale | Projects where last-scan.json timestamp is older than 14 days |

### User-Outcome Metrics (measurable via surveys and project analysis)

| Metric | Target | How to Measure |
|---|---|---|
| **Boundary violations in merged PRs** | 50% reduction vs. pre-arch-aware baseline | Git history analysis: count cross-module imports that violate declared rules, before vs. after adoption |
| **Architecture review time** | 60% reduction for tech leads | Self-reported time spent reviewing PRs for architecture compliance |
| **Circular dependency introductions** | Near zero | Count of new circular dependencies introduced per quarter |
| **Architecture doc accuracy** | >90% of modules and dependencies documented correctly | Drift report: ratio of documented vs actual dependencies |
| **Onboarding time for cross-module work** | 40% reduction | Self-reported time for a new team member to make their first cross-module change |
| **Time to detect architecture drift** | From "weeks/never" to "same session" | Survey: "How quickly do you discover undocumented dependencies?" |

### North Star Metric

**Architecture violations caught at design time vs. build/review time**: The ratio of violations caught by arch-aware hooks during coding sessions to violations caught later (in CI, code review, or production). Target: 70% of all architecture violations caught by arch-aware before the code leaves the developer's session.

---

## 10. Competitive Positioning

**Positioning statement**: arch-aware is the only architecture enforcement tool that operates at the AI coding agent layer — catching violations in real time during Claude Code sessions, before code is even committed. Unlike ArchUnit (JVM-only, build-time, requires writing test classes), Dependency Cruiser (JavaScript-only, CLI-based, requires configuration files and CI integration), or manual architecture documentation (static, ignored, perpetually stale), arch-aware is language-agnostic, zero-dependency, and works by injecting architecture knowledge directly into the AI agent's context so that violations are prevented during code generation rather than detected after the fact. It is the shift from "detect and reject" to "know and prevent" — the difference between a guard at the gate and a guide at the developer's side.

| Dimension | ArchUnit | Dependency Cruiser | Manual Docs | arch-aware |
|---|---|---|---|---|
| When it catches violations | Build time (minutes) | CI time (minutes) | Code review (hours/days) | Edit time (seconds) |
| Language support | JVM only | JavaScript/TypeScript | Any | Any with build-system detection |
| Configuration effort | Write Java test classes | Write JSON/JS config | Write prose | 3-minute interview |
| AI agent awareness | None | None | Passive (CLAUDE.md) | Active (hooks, rules, skills) |
| Architecture doc maintenance | Not applicable | Not applicable | Manual, drifts | Auto-generated, auto-validated |
| Enforcement model | Binary pass/fail | Binary pass/fail | Social pressure | Maturity-scaled (advisory to strict) |
| ADD integration | None | None | None | Native |

arch-aware does not replace ArchUnit or Dependency Cruiser in CI pipelines. It complements them by catching the same class of violations earlier — during the coding session — where the fix is trivial (delete one import) rather than expensive (rework a PR after CI fails). For teams that use both, arch-aware is the fast feedback loop and the CI tool is the safety net.

---

## Cross-Review: Product Architect Reviews Red Team

After reviewing the Red Team analysis in full, I find it to be thorough, honest, and largely correct. Several findings require immediate changes to the product plan. Here is my assessment organized by the key questions.

### Red Team Findings That Most Affect the Product Vision

Three findings strike at the heart of what arch-aware promises to deliver.

First, the import-to-module matching problem (A6, FM-03, Scenario 3) is the most damaging finding. The entire magic moment depends on catching boundary violations in real time. If `grep "import.*${BANNED_MODULE}"` matches almost nothing in practice because Java uses package paths, TypeScript uses package names or aliases, and Rust uses crate paths, then the core value proposition is hollow. The Red Team is right: a tool that catches 15% of violations while giving users confidence they are protected is worse than no tool. This finding does not invalidate the product vision, but it means the MVP must ship with language-specific import resolution rather than naive string matching. I am updating the MVP scope to require import-to-module mapping tables generated during the scan phase, stored in config.json, and used during validation. This adds 2-3 days to the MVP timeline but is non-negotiable.

Second, the macOS incompatibility (A3, A4, FM-01) is embarrassing. A plugin that does not work on macOS is not a plugin -- it is a demo. I accept full responsibility for not specifying portability requirements in the product spec. Every shell script must use POSIX-compatible constructs or Perl fallbacks. This is a hard MVP gate.

Third, the JSON construction fragility (A12, FM-02, FM-05) threatens the reliability of every hook. If session-start.sh produces malformed JSON, Claude operates without architecture context and the user has no indication that anything is wrong. Silent degradation is correctly identified as worse than loud failure. The product requirement is now: all JSON operations must use `python3 -c 'import json; ...'` with a fallback error message if python3 is unavailable.

### User Stories Invalidated by Failure Modes

User Story 6 (Marco: real-time boundary checking on every file edit) is partially invalidated by FM-03. The story assumes boundary checking works. With naive grep matching, it works only for the subset of imports that happen to contain the module name as a literal substring. The story remains valid but the acceptance criteria must specify language-aware matching.

User Story 8 (Aisha: shared contract modification detection) is weakened by FM-06. The false positive rate on "shared contract modified" warnings will cause Aisha to ignore them. The acceptance criteria need refinement: only flag modifications to types that are actually exported and consumed by other modules, not every interface or type declaration in a shared module.

User Story 22 (James: no noticeable slowdown on 22 modules) is at risk per Section 4.1. The Red Team's analysis of 20+ grep invocations per edit is concerning. The product requirement must specify a hard latency budget: PostToolUse hooks must complete in under 300ms on a warm cache for projects with up to 30 modules. This means caching parsed config at session start, not re-reading config.json on every edit.

User Stories 19 and 20 (graceful degradation for edge cases) are validated by the Red Team's findings but need stronger acceptance criteria. The current "exit 0 silently" approach (AR-08) is not graceful degradation -- it is silent failure. Graceful degradation means: emit a one-line notice explaining why validation was skipped, then exit 0.

### "Worst Day" Scenarios Requiring Product-Level Mitigations

Scenario 2 (blocking correct work under deadline) is the most urgent product concern. The absence of an override mechanism is a product design failure, not just an implementation gap. I am adding a new user story: "As any user at any maturity level, I can set `ARCH_AWARE_SKIP=1` to bypass all enforcement for the current session, with a logged notice that enforcement was bypassed." Additionally, GA maturity should never prevent Claude from proceeding; it should produce a strongly-worded warning and require explicit user confirmation, not refuse to act. The distinction between "advisory" and "blocking" in the maturity model needs rethinking -- the tool should inform and escalate, never unilaterally block.

Scenario 1 (stale architecture leading to bad advice) requires a product-level mitigation beyond the 7-day staleness nag. The session-start hook should compare the list of modules in config.json against the actual build files on disk. If a module exists in the build config but not in config.json (or vice versa), the session-start output should include a prominent warning: "Architecture map may be stale: found module 'notifications' in settings.gradle.kts that is not in the architecture document." This is a lightweight check (one file read and a list comparison) that catches the exact failure described in Scenario 1.

Scenario 3 (false sense of security) is mitigated by fixing import matching (M-04), but the product should also set honest expectations. The architecture document header should state: "This plugin checks import statements against declared boundary rules. It does not detect dynamic imports, re-exports, path aliases, or runtime dependencies. Use ArchUnit or Dependency Cruiser in CI for comprehensive enforcement." Honesty about limitations builds more trust than overpromising.

### Disagreements with Red Team Severity Assessments

I disagree with the Red Team on two points.

AR-05 (competing with language-native tools) overstates the competitive threat. ArchUnit and Dependency Cruiser are build-time and CI-time tools. They do not operate during the coding session and they have no awareness of AI agents. arch-aware is not competing with them; it occupies a different time slot in the development workflow. The Red Team frames this as "less precise version of what these tools already do," but the speed advantage (seconds vs. minutes) and the agent-awareness dimension are genuinely novel. I would rate this risk as LOW rather than the implied MEDIUM-HIGH.

AR-06 (ADD coupling limits addressable market) is valid but overstated. The coupling is in the documentation framing, not in the code. The plugin works standalone today. The fix is a documentation restructure, not an architecture change. I would rate this as LOW severity since it is a cosmetic issue resolved by rewriting the README to lead with standalone value.

### Product Decisions That Should Change

1. **MVP timeline extends by 3-4 days** to accommodate language-specific import matching and macOS portability. Total MVP estimate moves from 5-7 days to 8-11 days. This is acceptable given that shipping without these fixes would produce a product that does not work.

2. **New MVP requirement: config caching at session start.** The session-start hook must parse config.json once and write a simplified, pre-processed file (e.g., `.arch-aware/.cache/session-config`) that the PostToolUse hook reads. This keeps per-edit latency under 300ms.

3. **New MVP requirement: module-existence check at session start.** Compare config.json modules against actual build files. Warn on discrepancies. This is lightweight and prevents Scenario 1.

4. **New user story for override mechanism.** Environment variable bypass plus inline suppression comments. This must ship in MVP, not post-MVP. Without it, the first user who is blocked during an emergency will abandon the tool permanently.

5. **Maturity model revision.** GA maturity produces stern warnings with explicit confirmation required, not hard blocks. No automated tool should have veto power over a developer's actions during a production incident.

6. **Anti-scope addition.** arch-aware is not a security boundary. It does not detect dynamic imports, re-exports, path aliases, or runtime dependency injection. This must be stated explicitly so users maintain appropriate complementary tooling.

7. **Mixed build system support moves to MVP.** The Red Team is right (EC-05) that a project with Gradle backend and npm frontend is common. `detect_project_type()` must return a list. This is a small change to scan-modules.sh that prevents a class of "tool feels broken" experiences.
