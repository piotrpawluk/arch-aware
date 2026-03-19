---
name: arch-drift
description: >
  Architecture drift detection. Compares declared architecture against actual
  codebase state to find undocumented dependencies, phantom modules, boundary
  erosion, contract sprawl, and dead modules. Triggered by "check for drift",
  "architecture health", or "drift detection".
allowed-tools:
  - Read
  - Bash
  - Glob
  - Grep
  - Write
---

# arch-drift Skill

Detects divergence between the declared architecture (in `docs/architecture.md` and `.arch-aware/config.json`) and the actual state of the codebase. Produces a drift report with severity ratings and recommended actions.

## Drift Categories

Analyze the codebase for all five categories of drift:

### 1. Undocumented Dependencies

Dependencies that exist in code (import statements, build file references) but are not declared in `.arch-aware/config.json` or `docs/architecture.md`.

**Detection method**:
1. For each module in config, scan source files for import statements using the `importPatterns` from config.
2. Resolve each import to its target module.
3. Compare resolved dependencies against the `deps` array in config.
4. Any dependency found in code but not in config is undocumented.

**Severity**: Medium. These dependencies are real but invisible to the architecture model, meaning boundary rules cannot catch violations involving them.

### 2. Phantom Modules

Modules declared in `.arch-aware/config.json` that no longer exist on disk, or build-file-defined modules that are not in the config.

**Detection method**:
1. For each module in config, verify its `path` exists on disk and contains a build file.
2. Scan for build files (build.gradle, pom.xml, package.json, Cargo.toml, go.mod) not associated with any configured module.
3. Modules in config but not on disk are "removed phantoms."
4. Modules on disk but not in config are "undocumented modules."

**Severity**: High for removed phantoms (config references non-existent code). Medium for undocumented modules (enforcement gaps).

### 3. Boundary Erosion

Boundary rules that are being violated in the current codebase — imports that cross forbidden boundaries without an active exception or inline suppression.

**Detection method**:
1. For each `boundaryRule` in config, scan the source module for imports from `cannotImport` targets.
2. Exclude files with inline `// arch-aware:allow` or `# arch-aware:allow` annotations.
3. Exclude files covered by active (non-expired) config-level exceptions.
4. Remaining matches are boundary erosion.

**Severity**: High. These are active violations that undermine the architecture model.

### 4. Contract Sprawl

Shared modules that are growing beyond their intended scope — accumulating business logic, gaining dependencies on non-shared modules, or exceeding a reasonable type count.

**Detection method**:
1. For each module in `sharedModules`, check:
   - Does it depend on any non-shared module? (Should have zero such dependencies.)
   - Count the number of public types/interfaces. Flag if exceeding ~50 types (candidate for splitting).
   - Search for business logic indicators: service classes, repository patterns, HTTP handlers, database queries.
2. Flag any shared module that violates the "contracts only" discipline.

**Severity**: Medium. Contract sprawl is a leading indicator of future boundary violations.

### 5. Dead Modules

Modules that exist in the project but are not depended upon by any other module and do not appear to be entry points (applications, CLI tools, test suites).

**Detection method**:
1. For each module, check if any other module lists it as a dependency.
2. Exclude modules that are likely entry points: those containing main classes, HTTP servers, CLI entry points, or application configuration.
3. Remaining modules with zero dependents and no entry point indicators are candidates for dead module status.

**Severity**: Low. Dead modules increase cognitive load but do not actively harm architecture.

### 6. Docker Compose Service Drift
Check for services in docker-compose.yml that don't appear in `.arch-aware/config.json`, or modules in config that are no longer in docker-compose.yml:
```
📍 DRIFT: service "new-service" exists in docker-compose.yml but not in config
📍 DRIFT: module "old-service" in config but not found in docker-compose.yml
```

## Drift Score

Calculate an overall drift score from 0 (no drift) to 100 (severe drift):

| Category | Weight | Scoring |
|----------|--------|---------|
| Undocumented dependencies | 25 | 25 * (undocumented / total dependencies) |
| Phantom modules | 25 | 25 * (phantoms / total modules) |
| Boundary erosion | 30 | 30 * (violations / total boundary rules) |
| Contract sprawl | 15 | 15 * (sprawling / total shared modules) |
| Dead modules | 5 | 5 * (dead / total modules) |

Interpretation:
- **0-10**: Healthy. Architecture documentation accurately reflects reality.
- **11-30**: Minor drift. Schedule a review to update documentation.
- **31-60**: Significant drift. Architecture documentation is becoming unreliable. Address before it compounds.
- **61-100**: Severe drift. Architecture documentation does not reflect reality. Full re-scan recommended.

## Output

### 1. `reports/drift-report.md`

Generate using the template at `templates/drift-report.md`. Fill in all findings, severity ratings, and recommended actions.

### 2. `.arch-aware/last-scan.json` (update)

Update the scan metadata with drift detection results:

```json
{
  "lastDriftCheck": "<ISO 8601>",
  "driftScore": 23,
  "driftCategories": {
    "undocumentedDeps": 2,
    "phantomModules": 0,
    "boundaryErosion": 1,
    "contractSprawl": 0,
    "deadModules": 1
  }
}
```

### 3. `.add/learnings.md` (append)

Append a checkpoint summarizing drift findings:

```markdown
### [ARCH] Drift detection — score <score>/100

- **Context**: Drift detection triggered by user or retro phase.
- **Discovery**: <summary of findings — e.g., "2 undocumented dependencies, 1 boundary erosion in module-api">
- **Resolution**: Drift report generated at reports/drift-report.md. Review recommended actions.
- **Rule**: Run drift detection periodically (monthly or at each retro) to prevent silent architectural decay.
```

## ADD Retro Integration

When the project uses ADD and a retro phase is active:

1. Run drift detection as part of the retro workflow.
2. Present the drift report alongside other retro findings.
3. For each drift finding, ask whether it should be:
   - **Accepted**: Update the architecture documentation to reflect reality.
   - **Rejected**: Create a task to fix the violation and restore the intended architecture.
   - **Deferred**: Acknowledge the drift and set a deadline for resolution.
4. Capture the retro decisions as checkpoints in `.add/learnings.md` with the `[ARCH-RETRO]` tag.
