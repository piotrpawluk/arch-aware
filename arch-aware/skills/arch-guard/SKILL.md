---
name: arch-guard
description: >
  Pre-implementation architecture validation. Triggered by "check if this change
  is safe", "validate architecture", or "can I add this dependency". Validates
  proposed changes against boundary rules, dependency direction, contract
  discipline, and critical path constraints.
allowed-tools:
  - Read
  - Grep
  - Glob
---

# arch-guard Skill

Validates a proposed change against the project's architecture constraints before implementation begins. Returns a structured verdict: PASS, WARNING, or BLOCKED.

## Validation Protocol

Perform all four checks in sequence. Each check produces an independent verdict. The overall verdict is the most severe individual verdict.

### 1. Boundary Check

Determine whether the proposed change introduces a cross-module dependency that violates boundary rules.

1. Identify the source module (where the change will be made).
2. Identify the target module(s) (what will be imported or depended upon).
3. Read `boundaryRules` from `.arch-aware/config.json`.
4. For each new dependency:
   - If the target is in the source's `cannotImport` list: **BLOCKED** (unless an active exception exists).
   - If the source has a `canImport` allowlist and the target is not on it: **BLOCKED**.
   - If no rule applies: **PASS**.
5. Check for config-level exceptions with valid (non-expired) dates.

**Microservice projects (Docker Compose):** Boundary crossings are detected via HTTP hostname references (`http://service-name:port`) in source code, configuration files, and environment variables — not via source-level import statements.

### 2. Direction Check

Determine whether the proposed dependency respects the project's dependency direction rules.

1. Read `architectureStyle` from `.arch-aware/config.json`.
2. Apply direction rules based on style:
   - **Layered**: Higher layers may depend on lower layers, never the reverse. Typical ordering: presentation > business/service > data/persistence > shared/common.
   - **Hexagonal**: Domain core must have zero outward dependencies. Adapters depend on ports. Infrastructure depends on domain.
   - **Feature-sliced**: Features are independent siblings. No feature may depend on another feature. All features may depend on shared infrastructure.
3. If the dependency violates direction: **WARNING** at POC/Alpha, **BLOCKED** at Beta/GA.
4. If no architecture style is declared, skip this check and note that direction validation is unavailable.

### 3. Contract Check

Determine whether the proposed change modifies a shared contract and, if so, whether all consumers are accounted for.

1. Check if the file being modified belongs to a module listed in `sharedModules` in `.arch-aware/config.json`.
2. If yes, determine the nature of the modification:
   - **Additive** (new field with default, new method): **PASS** with advisory note.
   - **Breaking** (field removal, type change, method signature change): **WARNING** — list all consuming modules that must be updated.
3. If the shared module contains business logic (non-contract code), flag as **WARNING**: "Shared module discipline violation — shared modules should contain contracts only."

### 4. Critical Path Check

Determine whether the proposed change affects a critical path.

1. Read `criticalPaths` from `.arch-aware/config.json`.
2. If the source module is on a critical path:
   - Verify that integration tests exist for the critical path.
   - Flag if the change alters data flow through the path.
   - Flag if error handling at the module boundary is affected.
3. If the change could break a critical path: **WARNING** with the path name and verification notes.

## Maturity-Scaled Response

The overall verdict interpretation scales with project maturity (per D03 — GA warns-and-confirms rather than hard-blocks):

### POC (advisory)
- All verdicts are informational. Report findings as `[INFO]` messages.
- Never block. The goal is awareness.

### Alpha (enforced)
- **Circular dependencies**: BLOCKED — do not proceed without resolution.
- **Boundary violations**: WARNING — flag and ask user before proceeding.
- **Direction violations**: WARNING.
- **Contract issues**: WARNING.

### Beta (enforced)
- **Circular dependencies**: BLOCKED.
- **Boundary violations**: BLOCKED — do not proceed without explicit user override.
- **Direction violations**: BLOCKED.
- **Contract breaking changes without consumer updates**: BLOCKED.

### GA (strict)
- All violation types: BLOCKED.
- Require impact analysis before proceeding.
- User must provide explicit confirmation with rationale to override.
- All overrides are logged for later review.

## Structured Output

Present the validation result in this format:

```
arch-guard validation
=====================

Proposed change: <description of what was checked>
Maturity level:  <poc|alpha|beta|ga>
Overall verdict: <PASS|WARNING|BLOCKED>

Boundary check:    <PASS|WARNING|BLOCKED> — <detail>
Direction check:   <PASS|WARNING|BLOCKED> — <detail>
Contract check:    <PASS|WARNING|BLOCKED> — <detail>
Critical path:     <PASS|WARNING|BLOCKED> — <detail>
```

If any check is BLOCKED, add a suggestion section:

```
Suggested alternatives:
  1. <alternative approach that avoids the violation>
  2. <another option if applicable>
  3. Add a config exception if this is an intentional, temporary deviation:
     boundaryRules[].exceptions[] with file, reason, and expires fields.
```

## If BLOCKED

When the overall verdict is BLOCKED:

1. Do not proceed with the proposed change.
2. Present the structured output with all findings.
3. Suggest alternative approaches that would satisfy the architecture constraints.
4. If the user insists, direct them to the override mechanisms:
   - Add a config-level exception with an expiry date and rationale.
   - Use inline `// arch-aware:allow` for a specific import.
   - Set `ARCH_AWARE_SKIP=1` for the session (last resort).
5. If an override is used, recommend creating a learning checkpoint in `.add/learnings.md` documenting the exception and the plan to resolve it.
