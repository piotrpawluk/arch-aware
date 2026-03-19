---
description: Analyze the blast radius of a planned change before implementation. Use before any cross-module refactor, when planning an ADD spec that touches multiple modules, or when ADD's /add:plan needs architecture context. Argument is a file path or module name.
---

# Architecture Impact Analysis

Analyze what will be affected by a change to `$ARGUMENTS`.

## Protocol

### 1. Identify the Target

Parse `$ARGUMENTS`:
- If it's a file path → determine which module it belongs to
- If it's a module name → use directly
- If it's a spec file path (e.g., `specs/...`) → extract referenced modules from the spec

### 2. Direct Impact

List all modules that directly depend on the target module.
For file-level analysis: find all files in other modules that import from the changed file's package.

### 3. Transitive Impact

Walk the dependency graph outward from the target:
- Level 1: Direct dependents
- Level 2: Dependents of dependents
- Mark the blast radius boundary

### 4. Contract Impact

If the target contains or modifies shared contracts (interfaces, DTOs, types):
- List every consumer of that contract across all modules
- Flag breaking vs non-breaking changes (additive = non-breaking, removal/rename = breaking)

### 5. Critical Path Impact

Check if the target module participates in any critical paths from `.arch-aware/config.json`.
If yes, flag: "⚠️ This module is on the critical path: {path-name}. Changes require extra verification."

### 6. Risk Assessment

Output a risk level:
- **LOW**: Change is module-internal, no cross-module contracts affected
- **MEDIUM**: Change affects shared contracts but is additive (non-breaking)
- **HIGH**: Change affects shared contracts with breaking changes, or touches a critical path module
- **CRITICAL**: Change affects a hub module (>3 dependents) with breaking contract changes

### 7. ADD Integration

If ADD is present and an implementation plan exists:
- Suggest which ADD quality gates should be enforced
- If maturity is Beta+, recommend parallel agent assignment per affected module
- Output in a format that `/add:plan` can consume

### 8. Output

```
## Impact Analysis: {target}

**Risk Level**: {LOW|MEDIUM|HIGH|CRITICAL}
**Direct dependents**: {list}
**Transitive reach**: {N} modules
**Critical paths affected**: {list or "none"}

### Files to review
{list of specific files in other modules that consume the changed contracts}

### Recommended verification
{list of test suites / modules to run}
```
