# Developer Experience Analysis: arch-aware Plugin

**Analyst**: Developer Experience (DX) Specialist
**Date**: 2026-03-19
**Subject**: Comprehensive DX audit of the arch-aware Claude Code plugin
**Version**: 0.1.0

---

## 1. First-Run Experience

A minute-by-minute walkthrough of what a new user actually encounters, from discovery through first productive session.

### Minute 0:00 -- Discovery and Install

**Action**: `claude plugin install arch-aware`

The install command is one line, zero dependencies, zero build step. This is excellent. The user does not need to configure a registry, authenticate, or resolve version conflicts.

**Rating**: 5/5

**What is delightful**: The "pure markdown + shell scripts" design means install is instant. There is no `npm install` with 400 transitive dependencies. No compilation step. No waiting.

**What is confusing**: Nothing at this stage. The command name `arch-aware` is descriptive and memorable.

**Friction**: None.

### Minute 0:30 -- Post-Install Silence

**Action**: The user returns to their Claude Code session. Nothing happens.

This is the first DX problem. The user installed a plugin and expects feedback. There is no post-install message, no "Getting started" prompt, no indication that anything changed. The SessionStart hook will fire on the *next* session, not the current one. If the user does not start a new session, they will never see any output.

Even when the next session starts, if `/arch-aware:init` has not been run, the only output is a quiet line buried in session context: "No architecture map found. Run `/arch-aware:init` to set up architecture awareness." This appears alongside whatever other context Claude already has, and the user may not notice it.

**Rating**: 2/5

**What is confusing**: The user has to know to (a) start a new session and (b) run a specific command. There is no breadcrumb trail from install to init. Compare this with tools like `prettier` which work immediately after install, or `eslint --init` which is suggested in the install output.

**Friction**: The gap between "installed" and "working" is invisible and unbridged.

### Minute 1:00 -- Running /arch-aware:init

**Action**: `/arch-aware:init`

The init command starts with ADD detection, then project type detection, then a 3-5 question interview. The command description says "~3 minutes."

**What is delightful**: The auto-detection of build systems is genuinely impressive. The user does not have to tell the plugin they use Gradle or npm -- it figures it out. The interview skips questions where answers are obvious from the scan. This respects the user's time.

**What is confusing**: The first thing init does is announce ADD status: "ADD detected (maturity: alpha)" or "Running standalone. Install ADD for full spec-driven integration." For a user who has never heard of ADD, this is bewildering. The very first thing the plugin says references a different tool and suggests installing it. This creates immediate doubt: "Am I using this plugin wrong? Do I need ADD first?"

**Rating**: 3/5

**Friction points**:
1. ADD mention before the user has received any value from arch-aware itself.
2. The estimate "about 3 minutes" is honest but psychologically discouraging for a user who is not yet convinced the tool is worth their time.
3. The questions require architectural knowledge. Question 1 ("Are there modules that should NEVER depend on each other?") is straightforward. But Question 3 ("How would you describe the architecture? layered, hexagonal, ports-and-adapters, microservices, event-driven") assumes familiarity with named architecture patterns. A mid-level developer on a feature team may not know whether their project is "hexagonal" or "layered."
4. The interview is sequential -- one question at a time with no way to go back and revise answers. If the user gives a wrong answer to question 1, they must either restart or manually edit config.json later.

### Minute 4:00 -- Init Output

**Action**: Init completes, generating `docs/architecture.md` and `.arch-aware/config.json`.

**What is delightful**: The summary output ("Modules found: 8, Dependencies mapped: 14, Boundary rules: 3, Critical paths: 2") is concrete and satisfying. The user can see that the tool did real work and discovered real things about their project. The instruction "Run `/arch-aware:scan` anytime to refresh" gives a clear next action.

**What is confusing**: Two new files and a new directory appeared in the project. The user now needs to decide: do I commit these? Do I gitignore them? Should my team see `docs/architecture.md`? What about `.arch-aware/`? There is no guidance on this.

**Rating**: 4/5

### Minute 4:30 -- First Coding Session

**Action**: User starts a new Claude Code session (or the init session continues).

The SessionStart hook fires, injecting architecture context. The user sees a compact summary of their architecture in Claude's context.

**What is delightful**: The session starts with architecture awareness already loaded. The user did not have to do anything -- it just happened. This is the "zero friction daily use" promise fulfilled.

**What is confusing**: The injected context is the first 80 lines of `docs/architecture.md`. For a project with 15+ modules, this will be the module table and maybe the dependency graph -- but the boundary rules and critical paths (the most actionable parts) may be truncated. The user does not know what Claude can and cannot see.

**Rating**: 3/5

### Minute 5:00-10:00 -- First Boundary Violation Caught

**Action**: User (or Claude) adds an import that violates a boundary rule.

This is the magic moment. The PostToolUse hook fires and outputs something like:

```
⚠️ Architecture warnings:
⚠️ BOUNDARY VIOLATION in api: imports from 'batch' (forbidden)
   src/main/java/com/example/api/ReportService.java:7: import com.example.batch.BatchScheduler
```

**What is delightful**: Immediate, contextual, specific. The user sees exactly which file, which line, which rule. The feedback arrives within seconds of the edit, not 30 minutes later in CI. This is the single strongest DX moment in the entire plugin.

**What is confusing**: At Alpha maturity (the default), the message says "Architecture warnings" but does not say what to do. Should the user revert the edit? Is Claude going to fix it? Can the user override it? The message is diagnostic but not prescriptive.

**Rating**: 4/5 (for the moment itself; message quality addressed in Section 4)

### First-Run Experience Summary

| Step | Time | Rating | Primary Friction |
|------|------|--------|-----------------|
| Install | 0:00 | 5/5 | None |
| Post-install gap | 0:30 | 2/5 | No guidance from install to init |
| Init interview | 1:00-4:00 | 3/5 | ADD mention, jargon in questions, no revision |
| Init output | 4:00 | 4/5 | No git/commit guidance |
| First session context | 4:30 | 3/5 | Truncated context, invisible to user |
| First violation caught | 5:00-10:00 | 4/5 | No remediation guidance in message |

**Overall first-run rating**: 3.5/5. The install and magic moment are strong. The gap between install and init, and the gap between init and first value, are the primary weaknesses.

---

## 2. Time-to-Value

### Critical Path

```
install (0s) → new session (variable) → /arch-aware:init (3 min) → coding → first violation (variable)
```

**Total minimum time-to-value**: ~5 minutes, assuming the user runs init immediately and encounters a violation in their first coding task.

**Realistic time-to-value**: ~15-20 minutes. The user will spend time reading the README, wondering about ADD, exploring the generated files, and may not encounter a violation in the first few edits if they are working within a single module.

### Where the Critical Path Can Be Shortened

**Eliminate the init requirement for basic value.** The plugin could provide value without `/arch-aware:init` by:
1. Auto-detecting the module structure from build files on SessionStart (not just when init is run).
2. Applying default heuristic boundary rules (e.g., "no circular dependencies" requires zero configuration).
3. Flagging shared contract modifications by detecting shared/common module names automatically.

This would give the user partial value from the first session after install, with init as an enhancement rather than a gate. Time-to-value drops from ~5 minutes to ~30 seconds.

**Reduce the init interview to 1 question.** The only question that cannot be auto-detected is "Which modules should NEVER depend on each other?" Everything else (architecture style, shared modules, critical paths) can be deferred to a second pass. A 1-question init takes 30 seconds, not 3 minutes.

**Add a post-install hook or message.** Even a one-line message after install -- "Run `/arch-aware:init` in your project to get started" -- eliminates the dead air gap.

**Auto-trigger a scan on first session in an uninitialized project.** If the plugin detects build files but no `.arch-aware/config.json`, it could run a lightweight scan and show the results, with an invitation to formalize them via `/arch-aware:init`.

### Time-to-Value Budget

| Phase | Current | Achievable | How |
|-------|---------|-----------|-----|
| Install to init awareness | 0-60s (variable) | 0s | Post-install message |
| Init interview | 3 min | 30s | Defer all but 1 question |
| Init to first violation | 0-15 min (variable) | 0s | Auto-detect circular deps, no config needed |
| **Total** | **3-18 min** | **<1 min** | Combined approach |

---

## 3. Configuration Burden

### What Is Auto-Detected vs. Manually Configured

| Aspect | Auto-Detected | Manually Configured | Notes |
|--------|--------------|-------------------|-------|
| Build system type | Yes | No | Excellent -- zero effort |
| Module list | Yes | No | Excellent -- parsed from build files |
| Direct dependencies | Yes | No | Good -- parsed from build files |
| Boundary rules (cannotImport) | No | Yes (interview Q1) | This is the core value-add question |
| Shared modules | No | Yes (interview Q2) | Could be inferred from naming conventions and dependency patterns |
| Architecture style | No | Yes (interview Q3) | Informational only -- does not change enforcement behavior |
| Critical paths | No | Yes (interview Q4) | Cannot be auto-detected; genuine user input required |
| Known debt | No | Yes (interview Q5) | Nice-to-have; not used by enforcement |
| Maturity level | Via ADD | Via ADD config | N/A for standalone users; defaults to alpha |
| Scan exclude paths | Template defaults | Manual edit of config.json | Sensible defaults provided |

### Config:Learn Ratio

The **config:learn ratio** measures how much configuration a user must provide per unit of value they learn about their project. A ratio of 1:1 means every piece of configuration directly produces an insight. A ratio of 5:1 means the user provides 5 pieces of configuration for every 1 insight.

**Current ratio**: approximately 3:1. The user provides 3-5 interview answers, generates 2 files, and gets 1 core capability (boundary enforcement). The architecture style and known debt questions do not contribute to enforcement, making them configuration overhead with no corresponding value.

**Achievable ratio**: 1:2. With auto-detection of boundary violations (circular deps) and shared module heuristics, 1 answer (forbidden dependencies) produces 2 capabilities (boundary enforcement + shared contract awareness).

### Premature Configuration Decisions

Three of the five interview questions ask the user to make decisions they may not be ready for:

1. **Architecture style** (Q3): This is an identity question ("how would you describe your architecture?") rather than a behavior question. A user who answers "layered" when their project is actually "hexagonal" gets a mislabeled architecture document, but enforcement is identical. The field is decorative. It should not be asked during init; it should be inferred or deferred to a later refinement pass.

2. **Critical paths** (Q4): Identifying critical module interaction sequences requires deep domain knowledge. A developer who just installed the plugin likely cannot enumerate these off the top of their head. This question should surface after the user has used the tool for a few sessions and has seen the dependency graph. "Now that you have seen the module graph, which paths through it are most important to protect?" is a better question asked at the right time.

3. **Known debt** (Q5): This is a retrospective question that belongs in a drift report, not in an initialization interview. The user's answer here will be stale within a week. The plugin should discover debt through scanning, not through self-reporting.

---

## 4. Error Messages and Feedback

### Complete Message Inventory

Every user-facing message produced by arch-aware, with analysis and rewrites.

#### PostToolUse Hook Messages

**Message 1: Boundary Violation**

Current:
```
⚠️ BOUNDARY VIOLATION in api: imports from 'batch' (forbidden)
   src/main/java/com/example/api/ReportService.java:7: import com.example.batch.BatchScheduler
```

**Analysis**: The diagnostic is clear -- which module, which file, which line, which import. The word "forbidden" tells the user this is a rule, not a bug. However, the message does not say:
- Which boundary rule was violated (is it a catch-all rule or a specific one?)
- What the user should do instead (remove the import? extract to shared? use an interface?)
- Whether this is advisory or blocking

**Rewrite**:
```
BOUNDARY: api cannot import from batch
  File: src/main/java/com/example/api/ReportService.java:7
  Rule: "API and batch are independent entry points"
  Fix: Remove the import. If you need shared functionality, extract it to the shared module.
```

Changes: added the rule's `reason` field, added an actionable fix suggestion, removed the emoji for accessibility (addressed in Section 12), removed "VIOLATION" language which sounds punitive.

**Message 2: Circular Dependency**

Current:
```
🔴 POTENTIAL CIRCULAR DEPENDENCY: $MODULE imports from $DEP, but $DEP depends on $MODULE
```

**Analysis**: "POTENTIAL" is ambiguous. Is it a circular dependency or not? The message also does not explain why circular dependencies are harmful, which matters for junior developers who may not understand the concern.

**Rewrite**:
```
CIRCULAR DEPENDENCY: api imports from service, but service already depends on api
  This creates a cycle: api -> service -> api
  Fix: Extract the shared concept into the shared module, or use an interface to invert the dependency.
  Ref: knowledge/global.md "Circular Dependency Resolution" for detailed strategies.
```

Changes: removed "POTENTIAL" (the check either found evidence or it did not), spelled out the cycle, provided concrete resolution strategies, referenced existing knowledge for deeper guidance.

**Message 3: Shared Contract Modified**

Current:
```
📋 SHARED CONTRACT MODIFIED: $FILE_PATH in shared module '$MODULE'
   Consumers in other modules may need updating.
```

**Analysis**: "May need updating" is vague. The user needs to know *which* consumers, *how many*, and *whether this is a breaking change*. The current message provides concern without resolution.

**Rewrite**:
```
SHARED CONTRACT CHANGED: src/main/java/com/example/shared/PatientDTO.java
  This file is in the shared module, consumed by: api, prescribing, pharmacy
  If this change removes or renames a field/method, update all 3 consumers.
  If this change only adds new fields with defaults, no consumer updates needed.
  Run /arch-aware:impact shared for the full consumer list.
```

Changes: named the consuming modules (pulled from config), distinguished breaking from non-breaking changes, provided a concrete next step.

#### SessionStart Hook Messages

**Message 4: Architecture context injected (normal)**

Current:
```
## Architecture Context (auto-injected by arch-aware plugin)

[first 80 lines of architecture.md]

_Last architecture scan: 2026-03-15. Run /arch-aware:scan to refresh._

**Boundary rules active**: 3 | **Critical paths tracked**: 2
**ADD maturity**: alpha — architecture enforcement scaled accordingly.
```

**Analysis**: The "auto-injected" note is helpful for transparency. The boundary/critical path counts are a good pulse check. The ADD maturity line is confusing for standalone users who did not install ADD and do not know what "alpha" means in this context.

**Rewrite for standalone users** (when `.add/config.json` is absent):
```
## Architecture Context

[structured summary, not raw head -80]

Architecture scan: 2026-03-15 (4 days ago). 3 boundary rules active, 2 critical paths tracked.
To refresh: /arch-aware:scan
```

Changes: removed "auto-injected by arch-aware plugin" (Claude knows this, the user does not need the meta-commentary), removed ADD maturity reference for standalone users, added human-readable age ("4 days ago"), consolidated into fewer lines.

**Message 5: No architecture map found**

Current:
```
## Architecture Awareness

No architecture map found. Run `/arch-aware:init` to set up architecture awareness.
```

**Analysis**: Adequate but minimal. The user sees this on every session until they run init, which means it becomes invisible background noise after the second session.

**Rewrite**:
```
arch-aware is installed but not configured for this project.
Run /arch-aware:init to scan your modules and set up boundary rules (~1 min).
```

Changes: reduced to two lines, reduced the time estimate to reflect the shortened interview proposed earlier, clarified what init actually does.

#### Stop Hook Messages

**Message 6: Build files changed**

Current:
```
📋 Build files changed since last architecture scan. Consider running /arch-aware:scan to update the architecture map.
```

**Analysis**: "Consider running" is weak language. If the build files changed, the architecture map is almost certainly wrong. The message should be more direct about the consequence of not rescanning.

**Rewrite**:
```
Build files changed since last scan. The architecture map may be outdated.
Run /arch-aware:scan to update. Boundary checks use the last scanned state.
```

Changes: removed emoji, stated the consequence (boundary checks use stale data), made the call-to-action direct.

**Message 7: Architecture doc stale**

Current:
```
📋 Architecture map is ${DAYS_OLD} days old. Run /arch-aware:scan to refresh.
```

**Analysis**: Adequate. The days-old count is useful context.

**Rewrite**:
```
Architecture map is 12 days old (scanned 2026-03-07). Run /arch-aware:scan to refresh.
```

Changes: added the actual date for reference, removed emoji.

#### Maturity-Scaled Prefixes

Current:
```
POC:   ℹ️ Architecture notes (advisory at POC maturity):
Alpha: ⚠️ Architecture warnings:
Beta:  🔴 Architecture violations detected (enforcement active at $MATURITY maturity):
GA:    🔴 Architecture violations detected (enforcement active at $MATURITY maturity):
       Review and fix before proceeding. Run /arch-aware:impact $FILE_PATH for full analysis.
```

**Analysis**: Beta and GA have identical prefixes, which means the user cannot distinguish between "enforced" and "strict." The phrase "enforcement active at beta maturity" assumes the user knows what maturity levels mean. The POC prefix "advisory at POC maturity" is jargon for standalone users.

**Rewrite**:

```
POC:   [arch-aware] FYI:
Alpha: [arch-aware] Warning:
Beta:  [arch-aware] Blocked:
       These issues must be resolved before proceeding.
GA:    [arch-aware] Blocked (strict):
       These issues must be resolved. Run /arch-aware:impact for full analysis before proceeding.
```

Changes: replaced emoji with text prefix for accessibility, removed maturity-level jargon from user-facing messages, made Beta vs GA distinguishable, made "blocked" unambiguous.

---

## 5. Cognitive Load Analysis

### Concept Tree

Every concept a user must understand to use arch-aware, organized by dependency:

```
Level 0 (prerequisite): Claude Code plugin system
  |
Level 1 (core): Module (a unit of code with its own build file)
  |
  +-- Level 2a: Dependency (module A uses code from module B)
  |     |
  |     +-- Level 3a: Boundary Rule (which dependencies are forbidden)
  |     +-- Level 3b: Circular Dependency (A depends on B depends on A)
  |     +-- Level 3c: Dependency Direction (dependencies should flow one way)
  |
  +-- Level 2b: Shared Module (a module whose types are consumed by others)
  |     |
  |     +-- Level 3d: Shared Contract (a public type in a shared module)
  |     +-- Level 3e: Breaking vs Non-Breaking Change
  |
  +-- Level 2c: Architecture Map (docs/architecture.md -- the living document)
        |
        +-- Level 3f: Staleness (when the map diverges from reality)
        +-- Level 3g: Drift (measured divergence between map and code)

Level X (advanced, deferrable):
  +-- Maturity Level (POC, Alpha, Beta, GA)
  +-- ADD Integration (maturity dial, knowledge cascade, retro)
  +-- Critical Path (a sequence of module interactions to protect)
  +-- Hub Module (a module with many dependents)
  +-- Architecture Style (layered, hexagonal, etc.)
  +-- Knowledge Cascade (Tier 1, 2, 3)
  +-- Blast Radius (transitive impact of a change)
```

### Concept Count

- **Essential concepts** (must understand to use the tool productively): 7 (Levels 0-2)
- **Useful concepts** (improve effectiveness): 5 (Level 3a-3e)
- **Advanced concepts** (power features): 8 (Level X)
- **Total concepts**: 20

### Minimum Mental Model

A user can be productive with arch-aware by understanding exactly three things:

1. **Your project has modules** (directories with their own build files).
2. **Some modules should not depend on others** (boundary rules).
3. **arch-aware will warn you when you cross a boundary** (the hook).

Everything else -- maturity levels, drift detection, critical paths, knowledge cascades, architecture styles, ADD integration -- can be learned later or never. The minimum mental model is three sentences. This is excellent.

### Which Concepts Can Be Deferred

| Concept | When to Introduce | Current Introduction Point |
|---------|------------------|---------------------------|
| Maturity levels | After 2 weeks of use, when user wants stricter enforcement | Init (via ADD detection) |
| ADD integration | Only when user adopts ADD | Init (first thing mentioned) |
| Critical paths | After user has seen the dependency graph for a week | Init interview (Q4) |
| Architecture style | Never (decorative field) | Init interview (Q3) |
| Knowledge cascade | Only for ADD users | README, knowledge/global.md |
| Hub modules | When user modifies a highly-connected module | Architecture doc template |
| Blast radius | Before a large refactor | Never (impact command is deferred to post-MVP) |
| Drift detection | Monthly or quarterly review | README |

### Cognitive Load Rating

**Initial cognitive load**: MEDIUM. The init interview introduces concepts (architecture style, critical paths, ADD maturity) before the user has context to understand them. Reducing the interview and deferring advanced concepts would bring this to LOW.

**Ongoing cognitive load**: LOW. After init, the tool is invisible until it has something to say. The user does not need to remember commands, check dashboards, or maintain mental state. This is the plugin's strongest DX property.

---

## 6. CLI Design Review

### Command: /arch-aware:init

**Discoverability**: GOOD. The name "init" is a universal convention (git init, npm init, eslint --init). Users know what it means.

**Arguments**: None. This is correct -- the command is interactive.

**Issues**:
1. No `--yes` or `--defaults` flag to skip the interview and accept all auto-detected values. Power users who want a fast start must answer questions they do not care about.
2. No `--force` flag to re-initialize when `.arch-aware/config.json` already exists. The current behavior on re-init is unspecified -- does it overwrite? Merge? Fail?
3. No progress indication during module scanning. If scanning takes 5 seconds on a large project, the user sees nothing.

**Proposed improvements**:
- Add `--defaults` to skip the interview and use auto-detected values plus default boundary rules (no circular deps allowed, shared modules detected by naming convention).
- Add `--force` to re-initialize from scratch, or specify that init is idempotent and merges new modules with existing config.
- Show scanning progress: "Scanning modules... found 8 modules in settings.gradle.kts"

### Command: /arch-aware:scan

**Discoverability**: GOOD. "Scan" clearly communicates "re-analyze my project."

**Arguments**: None. This is acceptable for a full re-scan, but there is no way to scan a specific module.

**Issues**:
1. No way to scan a subset of modules. After adding a single module, the user must re-scan all 22 modules.
2. No output format control. The scan always regenerates `docs/architecture.md`. There is no `--dry-run` to preview changes or `--diff` to show what changed since the last scan.
3. Naming overlap with the `arch-scan` skill. The user must learn that `/arch-aware:scan` (command) and the `arch-scan` (skill) are related but different invocation paths.

**Proposed improvements**:
- Add optional module argument: `/arch-aware:scan api` to re-scan only the api module.
- Add `--diff` to show what changed since the last scan without regenerating files.
- Rename the skill to avoid confusion, or document clearly that the command invokes the skill.

### Command: /arch-aware:impact

**Discoverability**: MODERATE. "Impact" is less intuitive than "blast radius" or "what-if." A user searching for "what does this change affect" might not think to type "impact."

**Arguments**: A file path or module name. This is intuitive once the user knows the command exists.

**Issues**:
1. The command is deferred to post-MVP, but it is documented in the README as a current feature. Users who read the README will try it and fail.
2. No tab completion or validation of the argument. Typing a misspelled module name produces an unhelpful error.
3. The output format (a structured markdown report) is appropriate for pasting into a PR but verbose for quick checks.

**Proposed improvements**:
- Add a `--brief` flag for a one-line summary: "HIGH risk: 4 modules affected, 2 critical paths involved."
- Validate the argument against the known module list and suggest corrections: "Module 'aip' not found. Did you mean 'api'?"

### What Is Missing

1. **`/arch-aware:status`**: A command that reports the current state -- is the plugin initialized? How old is the last scan? How many boundary rules are active? Which maturity level? This is the first thing a user will want after onboarding a teammate: "Is this thing working?"

2. **`/arch-aware:disable`** and **`/arch-aware:enable`**: Per-session override. When the user is doing exploratory work and does not want enforcement noise, they should be able to silence the hooks temporarily without uninstalling the plugin.

3. **`/arch-aware:explain <rule>`**: Given a boundary rule identifier or a violation message, explain why the rule exists, when it was created, and how to resolve violations. This connects the enforcement to the reasoning.

---

## 7. Progressive Disclosure

### Current Disclosure Model

arch-aware has a mostly flat disclosure model. The init interview asks about advanced concepts (architecture style, critical paths, known debt) at the same time as basic concepts (which modules cannot depend on each other). The README covers commands, skills, rules, hooks, agents, templates, knowledge tiers, ADD integration, and maturity levels all in one document.

### Disclosure Layer Map

**Layer 1: Install and Forget (automatic)**
What the user sees: Session context injection, post-edit warnings for boundary violations, session-end staleness nudges.
Concepts required: Module, boundary rule, warning.
Trigger: Automatic after init.

**Layer 2: On-Demand Analysis (explicit commands)**
What the user sees: `/arch-aware:scan` output, `/arch-aware:impact` output.
Concepts required: Dependency graph, shared contracts, blast radius.
Trigger: User runs a command when they want deeper analysis.

**Layer 3: Enforcement Scaling (configuration)**
What the user sees: Warnings escalate to blocks as maturity increases.
Concepts required: Maturity levels, enforcement modes.
Trigger: User edits `.add/config.json` or `.arch-aware/config.json` maturity field.

**Layer 4: Methodology Integration (ADD coupling)**
What the user sees: Architecture context wired into spec, plan, TDD, verify, retro phases. Knowledge cascade. Retro-phase drift detection.
Concepts required: ADD workflow, knowledge tiers, quality gates.
Trigger: User adopts ADD and scales to Beta+ maturity.

### Does arch-aware Reveal Complexity Gradually?

**Partially.** The hook-based daily use (Layer 1) is genuinely progressive -- it only speaks when it has something to say. The user is not confronted with the full system on day one of normal use.

However, the init interview (the first real interaction) dumps Layer 1, 2, and 3 concepts simultaneously. The README dumps all four layers in a single document. The config.json template contains fields for all layers.

### Specific Improvements

1. **Split the init interview into phases**. Phase 1 (immediate): auto-detect everything, ask only about forbidden dependencies. Phase 2 (after 1 week of use): "You have been using arch-aware for a week. Would you like to define critical paths?" Phase 3 (after 1 month): "You have 5 boundary violations in the drift report. Would you like to escalate enforcement?"

2. **Layer the README**. The first screen of the README should cover install, init (1 question), and what happens automatically. Everything else should be in linked sections: "Advanced Configuration," "ADD Integration," "Full Command Reference."

3. **Hide advanced config fields until needed.** The generated `config.json` should contain only the fields the user configured. `criticalPaths`, `architectureStyle`, and `scanOptions` should be added to the file only when the user provides them, not pre-populated as empty arrays.

---

## 8. Interruption Cost

### The Core Problem

`post-edit-validate.sh` fires on every `Edit`, `MultiEdit`, and `Write` to a source file. In a typical session with 50 edits, the hook fires 50 times. Most of those edits will not violate any boundary rule. The question is: what is the cost of the 49 silent invocations, and what happens when the 1 real violation fires at the wrong time?

### Signal-to-Noise Ratio

**Expected violation rate**: Based on the Product Architect analysis target of 0.3-0.8 violations caught per session, and an average of 30 edits per session, the violation rate is approximately 1-3%.

**Noise sources**:
1. **Shared contract false positives**: Any edit to a file in a shared module that contains a `public interface` or `export type` keyword triggers a warning, even if the edit was to a private helper method in the same file. The regex `public\s+interface|export\s+type` is too broad.
2. **Stale boundary rules**: After adding a new legitimate dependency, every edit to files that use it will trigger a violation until the user runs `/arch-aware:scan` and updates the boundary rules. This creates a burst of identical warnings.
3. **Repeated warnings on the same violation**: If the user edits the violating file multiple times (adding more code to it), each edit re-triggers the boundary violation message. The user sees the same warning 5 times in a row.

### When Does It Become Annoying?

| Scenario | Edits | Violations | Noise | Assessment |
|----------|-------|-----------|-------|------------|
| Normal feature work, single module | 20 | 0 | 0 | Silent -- excellent |
| Cross-module feature, all rules respected | 30 | 0-1 | 0 | Silent or single useful alert -- excellent |
| Cross-module feature, 1 boundary violation | 30 | 5 (repeated) | 4 | Annoying -- same warning repeated |
| Shared module refactor | 40 | 10-15 | 10+ | Very annoying -- every shared file edit triggers a warning |
| Working with stale config | 30 | 8 (all false) | 8 | Destructive -- user loses trust |
| Large refactor at GA maturity | 100 | 20+ | 10+ | Blocking -- user cannot work |

### When the Hook Should Stay Silent

The hook currently stays silent for:
- Non-source files (correct)
- Files not in a detected module (correct)
- Projects without `.arch-aware/config.json` (correct)
- Edits that do not introduce forbidden imports (correct)

The hook should additionally stay silent for:
- **Repeated violations**: If the same file + same violation was reported in the previous hook invocation, suppress it. "I already told you about this -- I will not repeat it."
- **Edits to the same file within 30 seconds**: If the user is actively editing a file, batch the checks and report once when editing pauses.
- **Deletions**: If the edit removes lines (including removing a violating import), there is no need to re-check. The violation is being fixed.
- **Test files**: Edits to test files should be checked with lower priority or different rules. A test that imports across boundaries to set up integration testing is not a violation.

### Proposed Deduplication

Add a state file (`.arch-aware/.last-violation`) that tracks:
```json
{
  "file": "src/main/java/api/ReportService.java",
  "violation": "boundary:api:batch",
  "timestamp": 1710846000
}
```

If the next hook invocation finds the same violation for the same file, suppress it. Clear the state when a new file is edited or when the violation is resolved.

---

## 9. Escape Hatches

### Current State: No Escape Hatches

As of v0.1.0, there is no mechanism to override, suppress, or disable arch-aware enforcement on a per-edit, per-file, per-session, or per-rule basis. The only options are:

1. **Edit `.arch-aware/config.json`** to remove the boundary rule. This is a permanent change that affects all team members and requires understanding the config schema.
2. **Delete `.arch-aware/config.json`** to disable all enforcement. This is nuclear.
3. **Uninstall the plugin**. This is the most common response when a tool blocks valid work.

### What Should Exist

**Per-line suppression** (inline comment):
```java
import com.example.batch.BatchScheduler; // arch-aware:allow boundary(batch)
```
The hook should recognize this comment and skip the boundary check for this specific import. The comment documents the intentional exception for future readers.

**Per-file suppression** (file-level comment):
```java
// arch-aware:disable
// Reason: Emergency hotfix for PROD-1234. Will be refactored in ARCH-567.
```
The hook should skip the entire file when this comment is present.

**Per-session suppression** (runtime toggle):
```
/arch-aware:disable
```
Disables all hooks for the current session. Useful for exploratory work, spikes, or emergencies. The next session starts with enforcement re-enabled.

**Per-rule exception** (config-level):
```json
{
  "boundaryRules": [
    {
      "from": "api",
      "cannotImport": ["batch"],
      "exceptions": [
        {
          "file": "src/main/java/api/ReportService.java",
          "reason": "Temporary bridge during batch migration. Tracked in ARCH-567.",
          "expires": "2026-06-01"
        }
      ]
    }
  ]
}
```
This allows a specific file to violate a specific rule with a documented reason and optional expiration date.

### What Happens When the Architecture Doc Is Incorrect

Currently: nothing good. The hooks enforce whatever is in `config.json`, regardless of whether it matches reality. If the boundary rules are wrong, the user gets false positives. If the module list is wrong, some files are silently unprotected.

The correct behavior: when the user encounters a false positive, the resolution path should be obvious and fast.

1. The violation message should include: "If this rule is incorrect, edit `.arch-aware/config.json` to update it, or run `/arch-aware:scan` to re-detect."
2. Running `/arch-aware:scan` should detect the discrepancy between documented and actual dependencies and offer to update the rules.
3. The `arch-drift` skill should be runnable as a quick check -- "is my config accurate?" -- not just as a quarterly audit.

---

## 10. Onboarding Journey

### Stage 1: Individual Discovery (Day 1)

**Touchpoint**: A blog post, tweet, or colleague mentions "arch-aware catches boundary violations in real time during Claude Code sessions."

**Documentation needed**: A 30-second demo GIF showing: install, init (fast mode), a boundary violation being caught in real time. No text needed -- the GIF sells the concept.

**Action**: `claude plugin install arch-aware`

**Follow-up prompt (shown by plugin on first session)**: "arch-aware is ready. Run `/arch-aware:init` to analyze your project's module structure. Takes about 1 minute."

### Stage 2: Individual Setup (Day 1, minute 5)

**Action**: `/arch-aware:init --defaults` for instant setup, or `/arch-aware:init` for guided interview.

**Documentation needed**: Zero. The init command is self-guiding. The one essential document is the README's "Quick Start" section (3 lines: install, init, "work normally").

**First magic moment**: The first boundary violation caught during normal coding. This should happen within the first session for any project with 3+ modules and at least 1 boundary rule.

### Stage 3: Individual Refinement (Week 1-2)

**Touchpoint**: The user has been using arch-aware for a week. They have seen 3-5 violations caught. They want to customize.

**Actions**:
- Edit `.arch-aware/config.json` to add or refine boundary rules.
- Run `/arch-aware:scan` after adding a new module.
- Run `/arch-aware:impact` before a cross-module refactor.

**Documentation needed**: A "Configuration Guide" covering the config.json schema, with examples for common scenarios: "How to allow a temporary exception," "How to define a critical path," "How to mark a module as shared."

### Stage 4: Team Introduction (Week 2-4)

**Touchpoint**: The individual user commits `.arch-aware/config.json` and `docs/architecture.md` to the repository. Teammates see the new files in a PR.

**PR description template**:
```
## Added arch-aware architecture guardrails

This PR adds automated architecture awareness to our project:
- `docs/architecture.md`: Auto-generated architecture map (8 modules, 14 dependencies)
- `.arch-aware/config.json`: Boundary rules (API cannot import from batch, etc.)

For full enforcement, teammates should install the arch-aware plugin:
  claude plugin install arch-aware

Without the plugin, the architecture doc still serves as documentation.
```

**Documentation needed**: A "Team Adoption" section in the README covering:
- What teammates see with and without the plugin installed.
- How to resolve disagreements about boundary rules.
- How to propose changes to the architecture config.

### Stage 5: Team Calibration (Month 1-2)

**Touchpoint**: The team has been using arch-aware for a month. Some violations are false positives. Some real violations are missed.

**Actions**:
- Review the false positive rate. Adjust boundary rules that are too aggressive.
- Add boundary rules for violations that were missed.
- Run `arch-drift` for the first time to assess architecture health.
- Consider escalating from Alpha (advisory) to Beta (enforced) maturity.

**Documentation needed**: A "Tuning Guide" covering: how to interpret the drift report, how to adjust false positive rates, when to escalate maturity, how to define exceptions.

### Stage 6: Team Standardization (Month 2-3)

**Touchpoint**: The team agrees to enforce architecture rules. Maturity is set to Beta.

**Actions**:
- All team members install the plugin.
- Boundary violations now block (with escape hatches for exceptions).
- `/arch-aware:scan` is run as part of the CI-adjacent workflow (not in CI itself, but as a regular team practice).
- Critical paths are defined based on team experience.

**Documentation needed**: A "Governance" section covering: who can change boundary rules? How are exceptions reviewed? How often should the architecture map be refreshed?

### Stage 7: Organizational Spread (Month 3-6)

**Touchpoint**: Other teams in the org hear about the improvement in architecture compliance. They want to adopt.

**Documentation needed**: A "Case Study" document from the pilot team: what problems it solved, how long adoption took, what metrics improved. This is the most effective documentation for organizational adoption -- not a feature list, but a story.

---

## 11. DX Anti-Patterns

### Anti-Pattern 1: The Silent Install

**Description**: After `claude plugin install arch-aware`, the plugin produces no output, no confirmation, and no next-step guidance until the user independently discovers they need to run `/arch-aware:init` in a new session.

**Why it is harmful**: The most critical moment in a tool's lifecycle is the 60 seconds after installation. If the user does not know what to do next, momentum dies. They will context-switch to their original task and forget about the plugin.

**Fix**: Implement a post-install message or a first-session prompt: "arch-aware installed. Run `/arch-aware:init` in your project directory to get started." If the Claude Code plugin system does not support post-install hooks, the SessionStart hook should detect "installed but not initialized" and emit a prominent message, not a buried context line.

### Anti-Pattern 2: Jargon Before Value

**Description**: The first interaction with the plugin (the init command) mentions ADD, maturity levels, and asks about "architecture style (layered, hexagonal, ports-and-adapters, microservices, event-driven)." These are expert concepts presented before the user has experienced any value.

**Why it is harmful**: Jargon creates a competence barrier. A mid-level developer who does not know the difference between "hexagonal" and "layered" will feel stupid, not empowered. They may give a random answer or abandon the interview. Every piece of jargon that precedes the first magic moment is a potential abandonment trigger.

**Fix**: Defer all expert concepts until after the user has experienced the core value (a caught boundary violation). The init interview should use plain language: "Are there modules that should never depend on each other?" is good. "How would you describe the architecture?" is bad. Replace with: skip the question entirely, or ask "Does your project have layers where lower modules should not import from upper modules? (y/n)"

### Anti-Pattern 3: Enforcement Without Escape

**Description**: At Beta and GA maturity, boundary violations are described as "enforced" and "strict," with messages telling the user to "Review and fix before proceeding." There is no way to override a false positive, suppress a known exception, or disable enforcement temporarily.

**Why it is harmful**: Every enforcement tool eventually encounters a legitimate exception. If the tool cannot accommodate exceptions, it forces the user into one of three bad outcomes: (a) lie to the tool by removing the rule, (b) fight the tool by working around it, or (c) remove the tool. All three destroy trust. The 2 AM production incident scenario described in the Red Team analysis is the extreme case, but even routine work encounters cases where a "temporary, documented exception" is the correct engineering choice.

**Fix**: Implement inline suppression (`// arch-aware:allow`), session-level disable (`/arch-aware:disable`), and config-level exceptions with reasons and expiration dates. Log all exceptions so they can be reviewed.

### Anti-Pattern 4: Repeated Identical Warnings

**Description**: The PostToolUse hook fires on every edit. If a file contains a boundary violation, every subsequent edit to that file re-triggers the same violation message. During a multi-edit session on a violating file, the user may see the same warning 5-10 times.

**Why it is harmful**: Repeated identical messages train the user to ignore all messages. This is the "car alarm effect" -- when every car alarm is a false alarm, nobody calls the police. After seeing the same boundary violation for the fifth time, the user will stop reading hook output entirely, including when a genuinely new and important violation appears.

**Fix**: Deduplicate within a session. If the same file + same rule produced a violation on the previous invocation, suppress it. Optionally show a count: "boundary:api:batch (suppressed 4 repeats)" at session end.

### Anti-Pattern 5: Invisible Degradation

**Description**: When the plugin cannot function (config missing, grep fails, module not detected, macOS incompatibility), it silently exits 0. The user believes enforcement is active when it is not. This is the "security theater" anti-pattern: the presence of the tool creates a false sense of protection.

**Why it is harmful**: A tool that does nothing is neutral. A tool that appears to work but does nothing is actively harmful, because it replaces the human vigilance that would otherwise exist. If a developer believes "arch-aware is checking my imports," they will be less careful about cross-module dependencies. When they discover the tool was not actually checking, trust is destroyed not just in the tool but in the category of tools.

**Fix**: Implement a health check. On session start, if the plugin detects that it cannot function (no config, platform incompatibility, parse failures), emit a clear warning: "arch-aware is unable to validate this session: [reason]. Run `/arch-aware:status` for details." Never silently pretend to work.

### Anti-Pattern 6: All-or-Nothing Output

**Description**: The session-start hook injects the first 80 lines of the architecture document. For large projects, this captures the module table but truncates boundary rules and critical paths. For small projects, 80 lines may include everything. There is no way to control what gets injected, and the user does not know what was truncated.

**Why it is harmful**: Claude makes architectural decisions based on the injected context. If the boundary rules are truncated, Claude will not know about them. The user assumes Claude has full architecture awareness ("I ran init, the hook fires every session"), but Claude is operating on partial information. Worse, the truncation point is invisible -- neither the user nor Claude knows what is missing.

**Fix**: Replace `head -80` with a structured summary builder that prioritizes boundary rules and critical paths (the actionable parts) over the module inventory (which Claude can look up). The summary should be a compact, purpose-built context string, not a naive truncation of the full document. Include a note at the end: "Full architecture map: docs/architecture.md" so Claude knows to read the full document when needed.

### Anti-Pattern 7: Documentation-Architecture Mismatch

**Description**: The README and init command present the full vision (commands, skills, rules, hooks, agents, ADD integration, maturity scaling) regardless of what is actually implemented in the current version. The MVP explicitly defers `/arch-aware:impact`, 3 of 4 skills, the subagent, and one of the two rules, but the README documents them all as current features.

**Why it is harmful**: Users who try to use documented-but-unimplemented features will conclude the tool is broken. "I read the README, it says I can run `/arch-aware:impact`, but nothing happens" is a fast path to uninstall. Features that are planned but not shipped should not appear in the primary documentation.

**Fix**: The README should document only what ships in the current version. Unimplemented features belong in a "Roadmap" section clearly marked as upcoming. Each command, skill, and hook listed in the README should correspond to a working implementation.

---

## 12. Accessibility

### Emoji Usage

arch-aware uses emoji in all user-facing messages:
- `⚠️` for warnings
- `🔴` for errors/blocks
- `ℹ️` for informational notes
- `📋` for advisories
- `📍` for drift items
- `✅` for passing checks

**Problems with emoji-based severity indicators**:

1. **Screen readers**: Most screen readers will read emoji as their Unicode name. `⚠️ BOUNDARY VIOLATION` is read as "warning sign BOUNDARY VIOLATION," which is verbose but acceptable. `🔴` is read as "large red circle," which conveys no semantic meaning. A user relying on a screen reader will hear "large red circle POTENTIAL CIRCULAR DEPENDENCY" and not understand the severity.

2. **Terminal rendering**: Not all terminals render emoji consistently. In some terminal configurations, emoji are rendered as blank squares, double-width characters that misalign columnar output, or with incorrect colors. On a dark terminal theme, `🔴` (red circle) is visible, but `📋` (clipboard) is hard to distinguish from `📍` (pin). On a light theme, the contrast is different.

3. **Monochrome terminals and log files**: When hook output is captured to a log file or viewed in a monochrome terminal, all emoji lose their color differentiation. `⚠️`, `🔴`, and `📋` become indistinguishable at a glance.

4. **Cognitive load**: Using different emoji for different severity levels requires the user to maintain a mental mapping (red circle = blocking, warning sign = advisory, clipboard = suggestion). This mapping is not documented anywhere.

**Fix**: Use text-based severity prefixes as the primary indicator, with optional emoji as decoration:

```
[ERROR] BOUNDARY: api cannot import from batch
[WARN]  SHARED CONTRACT CHANGED: shared/PatientDTO.java
[INFO]  Architecture map is 12 days old.
```

This pattern is universally understood, works on all terminals, is screen-reader friendly, is greppable, and requires no mental mapping. If emoji are desired for visual appeal, append them after the text prefix: `[ERROR] BOUNDARY: api cannot import from batch [!]`

### Information Density

The PostToolUse hook messages are appropriately dense -- they include the module, the violation type, the file, and the line. This is the right level of detail for a developer in the middle of coding.

The SessionStart hook injection is too dense. Injecting 80 lines of architecture documentation at the start of every session consumes visual space (if displayed) and context budget. For sessions that do not involve cross-module work, this context is noise.

The scan output is appropriately structured -- a summary with counts, followed by details in the generated files.

The drift report template is well-structured with a summary table followed by categorized findings.

### Color and Contrast

The plugin does not use ANSI color codes in its output, which means it relies entirely on emoji for visual differentiation. This is a missed opportunity. Adding ANSI codes (with a fallback for non-color terminals) would improve scanability:

- Red text for blocking violations
- Yellow text for warnings
- Dim text for informational messages
- Bold for the file path and line number

Since the plugin targets shell output in Claude Code's terminal, ANSI codes are safe to use. The fallback for non-color environments is the text-prefix approach described above.

### Terminal Width

No message in the current plugin exceeds a standard 80-column terminal width, which is good. The violation messages include file paths that could be long, but they are on separate lines, avoiding horizontal overflow.

---

## Summary of Recommendations

The following table ranks all recommendations by impact and implementation effort:

| Priority | Recommendation | Impact | Effort | Section |
|----------|---------------|--------|--------|---------|
| 1 | Provide value without requiring /init (auto-detect circular deps) | Critical | Medium | 2, 7 |
| 2 | Add escape hatches (inline suppress, session disable, config exceptions) | Critical | Medium | 9, 11 |
| 3 | Deduplicate repeated violation messages within a session | High | Low | 8, 11 |
| 4 | Rewrite all messages to include actionable fix suggestions | High | Low | 4 |
| 5 | Add /arch-aware:status health check command | High | Low | 6, 11 |
| 6 | Emit visible warning when plugin cannot function instead of silent exit 0 | High | Low | 11 |
| 7 | Replace head -80 with structured context summary | High | Medium | 4, 11 |
| 8 | Reduce init interview to 1 essential question, defer rest | Medium | Low | 3, 7 |
| 9 | Remove ADD mention from first interaction, defer to advanced config | Medium | Low | 5, 11 |
| 10 | Replace emoji severity indicators with text prefixes | Medium | Low | 12 |
| 11 | Add post-install or first-session onboarding prompt | Medium | Low | 1, 11 |
| 12 | Add /arch-aware:disable for per-session suppression | Medium | Low | 6, 9 |
| 13 | Document git/commit guidance for generated files | Low | Low | 1 |
| 14 | Add --defaults flag to init for zero-question setup | Low | Low | 6 |
| 15 | Only document currently-implemented features in README | Low | Low | 11 |

The plugin's core DX insight is strong: automatic enforcement that fires during the developer's natural workflow, not as a separate activity. The magic moment -- catching a real boundary violation mid-session -- is genuinely compelling. The primary DX risks are the gap between install and first value, the lack of escape hatches, and the silent degradation when the plugin cannot function. Addressing priorities 1-6 would transform arch-aware from a tool that impresses on first demo to one that survives daily use.

---

## Cross-Review: DX Specialist Reviews Product Architect

### Do the User Personas Match the DX Pain Points Identified?

The four personas are well-constructed and collectively cover the adoption spectrum. Marco (platform lead), Priya (feature engineer), James (manager-architect), and Aisha (solo dev) map cleanly to the DX pain points I identified, but with uneven coverage.

Priya is the persona most vulnerable to the DX problems in my analysis. She does not use ADD, she has no architect on her team, and she works across 3-4 modules per sprint. She is exactly the user who will encounter the jargon barrier during init (Anti-Pattern 2 in my analysis): when the interview asks about "hexagonal vs. layered" architecture, Priya -- working from tribal knowledge left by a departed tech lead -- will not have an answer. The Product Architect's User Story 2 acknowledges this ("ask only questions I can answer without researching"), but the current init design contradicts the story. The interview asks questions that require architectural vocabulary Priya may not have. The persona is correct; the implementation does not serve it.

Aisha's persona reveals a gap I did not fully address: the solo developer who has no team to validate her architecture decisions. My DX analysis focused on team-scale friction (repeated warnings annoying colleagues, team onboarding stages), but Aisha needs something different -- she needs the tool to be a thinking partner, not just an enforcer. The Product Architect's workflow for Aisha (guided splitting, boundary reinforcement during monolith decomposition) is compelling, but the current DX does not support it. When Aisha gets a boundary violation, my proposed rewrite says "Remove the import." But Aisha might not know if the boundary itself is correct. She needs a message more like: "This import crosses the boundary you defined between api and db. Is this boundary still what you want?" The escape hatch problem is doubled for solo developers who have nobody else to consult.

James is underserved by the current DX. His workflow involves quarterly drift reviews and metrics reporting -- activities that depend on the deferred `arch-drift` skill and the deferred architecture health score. In the MVP, James gets init and scan but no drift detection, no trending, and no metrics for his leadership slides. The Product Architect correctly defers these to v0.2.0 and v1.0, but from a DX perspective, James will not reach his magic moment until v0.3.0 at the earliest. His persona is valid but his time-to-value is measured in months, not minutes.

### Does the MVP Scope Deliver the Expected Time-to-Value?

The Product Architect estimates the magic moment at under 10 minutes: 3 minutes for init, then coding until a violation is caught. My analysis estimated a realistic time-to-value of 15-20 minutes, accounting for the post-install silence, README exploration, and the possibility that the first session involves single-module work with no boundary crossings.

The MVP scope is correctly focused on the magic moment. The three hooks, two commands, and one rule are exactly the minimum surface area needed. I agree with the decision to defer `/arch-aware:impact`, the skills, and the subagent. However, the MVP as specified still requires the full 3-5 question interview before any value is delivered. My recommendation to provide auto-detected value without init (circular dependency detection, heuristic shared module detection) would make the MVP time-to-value approach 30 seconds rather than 5-15 minutes. The Product Architect's scope delivers the magic moment but gates it behind an avoidable configuration ceremony.

The Product Architect's cross-review of the Red Team analysis added critical MVP requirements: language-specific import matching, macOS portability, config caching, and an override mechanism. These additions are correct and I fully support them. They also extend the MVP timeline from 5-7 days to 8-11 days. From a DX perspective, every one of those additions is worth the delay. Shipping a tool that silently fails on macOS or matches 15% of imports would be a trust-destroying first experience.

### Are the User Stories Realistic from a DX Perspective?

Most are realistic. Stories 1-9 (initialization and daily use) describe workflows that the current plugin architecture can support. Story 7 (Priya wants actionable error messages) is realistic as a desire but not yet delivered -- my message audit in Section 4 shows that current messages are diagnostic but not prescriptive. The story's acceptance criteria should require a "Fix:" line in every violation message.

Stories 10-12 (impact analysis) are realistic goals but depend on the deferred `/arch-aware:impact` command. Listing them alongside MVP stories without marking them as post-MVP creates a documentation-reality mismatch (Anti-Pattern 7 in my analysis).

Story 21 (Marco wants to override a boundary rule for a specific file) is the most DX-critical story in the entire list, and the Product Architect's cross-review correctly escalated it to an MVP requirement. From my analysis, the absence of escape hatches is tied for the highest-priority DX recommendation. I am glad to see alignment here.

Story 22 (James wants no noticeable slowdown on 22 modules) is realistic but needs a concrete DX metric. "No noticeable slowdown" is subjective. My recommendation: the PostToolUse hook should complete in under 500ms wall-clock time. Anything above 500ms creates a perceptible pause in the editing flow that users will attribute to the plugin.

### Which Adoption Funnel Stages Have the Biggest DX Gaps?

Stage 3 (Initialization) has the largest gap. The Product Architect identifies it as the highest drop-off risk, and my analysis confirms this from multiple angles: jargon before value, premature configuration decisions, no revision mechanism, and a 3-minute time commitment before any return. The mitigations proposed (auto-detection, defaults, partial save on early exit) are good but do not go far enough. The structural fix is to make init optional for basic value, not just faster.

Stage 4 (First Session / Activation) has a subtle but important gap. The Product Architect's mitigation is a visible session-start summary ("Architecture awareness active: 8 modules, 3 boundary rules"). My analysis found that the injected context -- the first 80 lines of architecture.md -- may truncate the most actionable content (boundary rules, critical paths) in favor of the least actionable (module inventory table). The user and Claude both believe architecture awareness is fully active, but the enforcement rules may not be in context. This is the invisible degradation problem applied to the context window rather than to the shell scripts.

Stage 6 (Habitual Use) has an underappreciated gap: the staleness treadmill. The Product Architect's mitigation is a 7-day staleness nudge from the stop hook. But my interruption cost analysis (Section 8) shows that repeated identical nudges train users to ignore them. After the third session ending with "Architecture map is 9 days old," the user will mentally filter it out. The nudge needs to escalate or vary: first mention is informational, second adds a count of likely-stale modules, third warns that boundary checking may be inaccurate.

### What Product Decisions Would Most Improve Developer Experience?

Five product decisions, in priority order, would have the greatest DX impact.

First, make boundary enforcement work without running init. Auto-detect modules from build files on session start, apply default heuristic rules (no circular dependencies), and flag shared module modifications by naming convention. This single decision collapses the time-to-value from minutes to seconds and eliminates the highest drop-off stage in the funnel.

Second, ship the override mechanism in MVP, exactly as the Product Architect decided after the Red Team review. The `ARCH_AWARE_SKIP=1` environment variable, inline `// arch-aware:allow` comments, and the revised maturity model (warn-and-confirm rather than hard-block) are essential for surviving daily use. Tools that cannot accommodate exceptions get uninstalled during the first emergency.

Third, replace the naive `head -80` context injection with a structured summary that prioritizes boundary rules and critical paths. This is a product decision, not just an implementation detail, because it determines what Claude knows during the session. If Claude does not have the boundary rules in context, the entire enforcement model degrades silently.

Fourth, reduce the init interview to one question on first run ("Which modules should never depend on each other?") and surface the remaining questions progressively over the first two weeks of use. This respects the user's time and knowledge level at each stage. The architecture style question should be removed entirely -- it is decorative and introduces jargon.

Fifth, implement message deduplication so the same violation is reported once per session, not once per edit. This protects the signal-to-noise ratio that makes the magic moment compelling. A user who sees the same boundary warning five times in ten minutes will start ignoring all warnings, including new ones. The deduplication mechanism I proposed (`.arch-aware/.last-violation` state file) is lightweight and preserves the tool's credibility as a signal source rather than a noise generator.
