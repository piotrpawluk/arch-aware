---
description: Initialize architecture awareness for your project. Scans modules, maps dependencies, and generates the architecture document. Use at project start or when architecture has changed significantly.
---

# Architecture Aware — Initialize

You are initializing architecture awareness for this project. Follow this protocol:

## Step 1: Detect ADD Integration

Check if ADD is installed by looking for:
- `.add/config.json` — read maturity level, stack, environment tier
- `docs/prd.md` — read product context
- `.add/learnings.md` — check for existing architecture notes

If ADD is present, announce: "ADD detected (maturity: {level}). Architecture awareness will integrate with your ADD workflow."

If ADD is NOT present, proceed standalone: "Running standalone. Install ADD (`claude plugin install add`) for full spec-driven integration."

## Step 2: Detect Project Type

Scan the project root to determine the build system and module structure:

1. **Gradle multi-module**: Look for `settings.gradle` or `settings.gradle.kts` — parse `include` statements
2. **Maven multi-module**: Look for root `pom.xml` with `<modules>` section
3. **npm/yarn/pnpm workspaces**: Look for `workspaces` in `package.json` or `pnpm-workspace.yaml`
4. **Cargo workspace**: Look for `[workspace]` in `Cargo.toml`
5. **Go workspace**: Look for `go.work` or multiple `go.mod` files
6. **Monorepo tools**: Detect Nx (`nx.json`), Turborepo (`turbo.json`), Lerna (`lerna.json`), Bazel (`BUILD`, `WORKSPACE`)

Report what you found. If ambiguous, ask ONE clarifying question.

## Step 3: Interview (3-5 questions, ~3 minutes)

Conduct a brief structured interview. Estimate time upfront: "I have {N} questions, about 3 minutes."

Ask ONE question at a time. Priority order:

1. **Module boundaries**: "Are there modules that should NEVER depend on each other? (e.g., 'the API module should never import from the batch-processing module')"
2. **Shared contracts**: "Which module(s) contain shared types, DTOs, or interfaces that other modules consume?"
3. **Architecture style**: "How would you describe the architecture? (e.g., layered, hexagonal/ports-and-adapters, microservices in a monorepo, event-driven)"
4. **Critical paths**: "Which module interactions are most critical to protect? (e.g., 'the prescribing workflow touches modules X, Y, Z in sequence')"
5. **Known debt**: "Any known architectural violations or technical debt to track?"

Skip questions where the answer is obvious from the scan.

## Step 4: Generate Architecture Map

Create `docs/architecture.md` using the template at `${CLAUDE_SKILL_DIR}/../templates/architecture.md`.

The document MUST include:
- Module inventory with descriptions
- Dependency graph (text-based, Mermaid if the project uses it)
- Boundary rules (which modules can/cannot depend on each other)
- Shared contract inventory
- Critical paths

## Step 5: Generate Config

Create or update `.arch-aware/config.json`:

```json
{
  "version": "0.1.0",
  "projectType": "gradle|maven|npm|cargo|go|monorepo-tool",
  "modules": ["list", "of", "detected", "modules"],
  "boundaryRules": [
    {"from": "module-a", "cannotImport": ["module-b"]},
    {"from": "*", "canImport": ["shared"]}
  ],
  "sharedModules": ["shared", "common"],
  "criticalPaths": [
    {"name": "prescribing-workflow", "modules": ["api", "prescribing", "pharmacy", "shared"]}
  ],
  "addIntegration": true
}
```

## Step 6: Wire into ADD (if present)

If ADD is installed:
1. Append architecture summary to `.add/learnings.md` under a `## Architecture` heading
2. Update the project's `CLAUDE.md` to reference `docs/architecture.md`
3. Log: "Architecture map saved. ADD agents will read this before any code changes."

## Step 7: Summary

Print a concise summary:
- Modules found: {count}
- Dependencies mapped: {count}
- Boundary rules: {count}
- Critical paths: {count}
- "Run `/arch-aware:scan` anytime to refresh. Architecture is validated on every edit via hooks."
