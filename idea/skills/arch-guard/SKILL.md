---
name: arch-guard
description: >
  Pre-implementation architecture validation. Use before making cross-module
  changes, before ADD's GREEN phase when implementing features that touch
  shared contracts, or when unsure if a change respects module boundaries.
  Trigger with "check if this change is safe", "validate architecture",
  "can I add this dependency", or "architecture guard".
allowed-tools: Read, Grep, Glob
---

# Architecture Guard

Validate a proposed change against the project's architecture rules BEFORE implementation.

## Input

Accept one of:
- A description of the planned change (from user prompt or ADD spec)
- A file path that's about to be modified
- A module name where changes are planned

## Validation Checklist

### 1. Boundary Check
Read `.arch-aware/config.json` → `boundaryRules`.
For the proposed change:
- Will it introduce a new cross-module dependency?
- If yes, is that dependency allowed by boundary rules?
- If not, BLOCK and explain which rule it violates

### 2. Direction Check
- Does the proposed dependency flow WITH the existing dependency direction?
- Would it create a circular dependency?
- If circular, BLOCK and suggest alternatives (extract to shared, use events, use interfaces)

### 3. Contract Check
- Does the change modify a shared contract (interface, DTO, type)?
- If yes, is it additive (safe) or breaking (requires consumer updates)?
- List all consumers that would need updating

### 4. Critical Path Check
- Is the target module on a critical path?
- If yes, flag that additional verification is required

### 5. Maturity-Scaled Response

Read ADD maturity from `.add/config.json`:
- **POC**: Warn but don't block on boundary violations
- **Alpha**: Block on circular dependencies, warn on boundary violations
- **Beta**: Block on boundary violations and circular dependencies
- **GA**: Block on all violations, require impact analysis before proceeding

## Output

```
## Architecture Guard: {target}

✅ Boundary check: PASS | ⚠️ WARNING | 🔴 BLOCKED
✅ Direction check: PASS | ⚠️ WARNING | 🔴 BLOCKED  
✅ Contract check:  PASS | ⚠️ BREAKING CHANGE | 🔴 BLOCKED
✅ Critical path:   NOT ON PATH | ⚠️ ON CRITICAL PATH

Verdict: PROCEED | PROCEED WITH CAUTION | BLOCKED — {reason}
```

If BLOCKED, suggest an alternative approach that respects the architecture.
