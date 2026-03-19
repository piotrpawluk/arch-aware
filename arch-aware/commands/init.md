---
description: Initialize architecture awareness for your project. Auto-detects build systems, scans modules, and generates boundary rules. Takes ~1 minute with 1 question, or instant with --defaults.
---

# arch-aware: Initialize

You are initializing architecture awareness for this project. Follow this protocol exactly.

## Step 1: Detect ADD Integration

Check if ADD is installed:
- Read `.add/config.json` — extract maturity level
- Read `docs/prd.md` — extract product context
- Read `.add/learnings.md` — check for existing architecture notes

If ADD is present: "ADD detected (maturity: {level}). Architecture awareness will integrate with your ADD workflow."
If ADD is NOT present: "Running standalone. Architecture enforcement defaults to alpha maturity."

## Step 2: Run Module Scanner

Execute the scanner to auto-detect build systems and modules:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/scan-modules.sh" "."
```

Parse the JSON output. Report what was found:

```
Detected build systems: {projectTypes}
Modules found: {count}
  - {module1} ({path1}) -> depends on: [{deps}]
  - {module2} ({path2}) -> depends on: [{deps}]
  ...
```

If `projectTypes` is empty: "No multi-module project detected. arch-aware works best with multi-module projects. You can still configure boundary rules manually."

If docker-compose is detected: "Docker Compose detected. Services with build contexts will be tracked as modules. Service dependencies from depends_on and environment variables will be mapped."

If multiple build systems detected: "Mixed build system detected ({types}). Modules from all systems will be tracked together."

## Step 3: Generate Import Maps

For each detected module, the scanner outputs `importPatterns`. Verify these are populated. If any module is missing import patterns, attempt to detect them:

**Java/Kotlin**: Scan for `package` declarations in source files
**TypeScript/JavaScript**: Read `name` from `package.json`
**Rust**: Use crate name from `Cargo.toml` (replace `-` with `_`)

## Step 4: Interview (1 question)

Per design decision D02, ask exactly ONE essential question. This is the only thing that cannot be auto-detected.

Check if `$ARGUMENTS` contains `--defaults`. If so, skip the interview entirely and apply heuristic rules:
- No circular dependencies (all module pairs)
- Modules named "shared", "common", "core", "lib" are shared modules
- No boundary rules beyond circular deps (user can add later)

If NOT --defaults, ask:

```
I have 1 question (~30 seconds):

Which modules should NEVER depend on each other? For example:
"api and batch should never import from each other"
"frontend packages should not import from backend"

(Type "none" or "skip" if you don't have specific rules yet — you can add them later in .arch-aware/config.json)
```

Parse the response into boundary rules. Common patterns:
- "A and B" → bidirectional rule: A cannot import B, B cannot import A
- "A should not import B" → unidirectional: A cannot import B
- "none" / "skip" → no explicit boundary rules (only heuristic anti-circular)

## Step 5: Auto-Detect Shared Modules

Identify shared modules by naming convention:
- Modules named `shared`, `common`, `core`, `lib`, `utils`, `types` → mark as shared
- Ask for confirmation: "I identified {names} as shared modules (imported by everyone). Correct?"

## Step 6: Generate Config

Create `.arch-aware/config.json`:

```json
{
  "version": "0.1.0",
  "projectTypes": [/* from scanner */],
  "modules": [/* from scanner, with importPatterns */],
  "boundaryRules": [/* from interview + heuristics */],
  "sharedModules": [/* from auto-detection */],
  "criticalPaths": [],
  "architectureStyle": null,
  "addIntegration": true/false,
  "scanOptions": {
    "excludePaths": ["**/test/**", "**/build/**", "**/target/**", "**/node_modules/**", "**/dist/**"],
    "maxDepth": 5,
    "includeTestModules": false
  }
}
```

Write using the Write tool.

## Step 7: Generate Architecture Document

Create `docs/architecture.md` using the template at `${CLAUDE_PLUGIN_ROOT}/templates/architecture.md`.

Fill in ALL sections with real data from the scan:
- Module inventory table with names, paths, dependencies, dependents
- Text dependency graph
- Boundary rules (allowed and forbidden)
- Shared module contracts (scan for public interfaces/exports)
- Critical paths (empty for now)
- Hub modules (any module with >3 dependents)

## Step 8: Generate Last-Scan Metadata

Create `.arch-aware/last-scan.json`:

```json
{
  "timestamp": "ISO-8601-now",
  "moduleCount": N,
  "dependencyCount": N,
  "violations": 0,
  "cycles": [],
  "projectTypes": [...]
}
```

## Step 9: Create Cache Directory

```bash
mkdir -p .arch-aware/.cache
```

## Step 10: ADD Integration (if present)

If `.add/learnings.md` exists:
- Append an architecture discovery checkpoint:
  ```
  ## Architecture Discovery — {date}
  **Context**: /arch-aware:init — initial project scan
  **Discovery**: {N} modules detected across {build systems}. {boundary rule count} boundary rules configured.
  **Resolution**: Architecture map generated at docs/architecture.md
  **Rule**: Check docs/architecture.md before adding cross-module imports
  ```

If `CLAUDE.md` exists and doesn't reference `docs/architecture.md`:
- Suggest appending: "Consider adding a reference to `docs/architecture.md` in your CLAUDE.md"

## Step 11: Summary

Print a concise, actionable summary:

```
arch-aware initialized successfully.

  Modules found: {count}
  Dependencies mapped: {count}
  Boundary rules: {count}
  Shared modules: {list}
  Build systems: {list}
  ADD integration: {yes/no}
  Time: {elapsed}

  Files created:
    .arch-aware/config.json      — boundary rules and module config
    .arch-aware/last-scan.json   — scan metadata
    docs/architecture.md         — living architecture map

  Consider committing .arch-aware/ and docs/architecture.md to git.

  Architecture is now validated on every file edit via hooks.
  Run /arch-aware:scan anytime to refresh the module map.
```
