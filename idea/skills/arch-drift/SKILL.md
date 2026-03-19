---
name: arch-drift
description: >
  Detects architectural drift — discrepancies between the documented architecture
  and the actual code. Use during ADD retrospectives (/add:retro), before
  milestone reviews, or when the codebase feels inconsistent. Trigger with
  "check for drift", "architecture health", "are we following our architecture",
  or "drift detection".
allowed-tools: Read, Bash(find:*), Bash(grep:*), Glob, Grep, Write
---

# Architecture Drift Detector

Compare the documented architecture (`docs/architecture.md` + `.arch-aware/config.json`) against the actual codebase to find drift.

## Drift Categories

### 1. Undocumented Dependencies
Scan actual imports/dependencies across all modules. Compare against the documented dependency graph.
Flag any dependency that exists in code but NOT in the architecture document:
```
📍 DRIFT: module-api imports from module-batch (not in architecture map)
   File: src/main/java/com/example/api/BatchHelper.java:3
   Added approximately: {git blame date if available}
```

### 2. Phantom Modules
Check for modules that exist in the build file but aren't documented, or documented but no longer exist:
```
📍 DRIFT: module-legacy exists in settings.gradle but not in docs/architecture.md
📍 DRIFT: module-analytics documented but directory not found
```

### 3. Boundary Erosion
Count violations per boundary rule. If violations have increased since last scan:
```
📍 DRIFT: Boundary "api cannot import batch" has 3 violations (was 0 at last scan)
```

### 4. Contract Sprawl
Check if types that should be in the shared module have been duplicated into other modules:
```
📍 DRIFT: PatientDTO found in both shared/ and prescribing/ (should only be in shared)
```

### 5. Dead Modules
Find modules with no dependents AND no recent commits (>90 days):
```
📍 DRIFT: module-legacy has 0 dependents and no commits in 120 days — candidate for removal
```

## ADD Retro Integration

When invoked during `/add:retro`, format findings as retrospective items:

```markdown
### Architecture Drift Report

**What drifted**: {summary}
**Why it matters**: {impact on maintainability, testing, deployment}
**Suggested action**: {fix or accept and update docs}
**Promote to library?**: {yes if this is a recurring pattern across projects}
```

Append findings to `.add/learnings.md` under `## Architecture Drift — {date}`.

## Output

Generate `reports/drift-report.md` with all findings.
Update `.arch-aware/last-scan.json` with drift metrics.
Print summary with counts per category.
