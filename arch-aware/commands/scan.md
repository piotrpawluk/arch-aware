---
description: "Re-scan the project's module structure, dependencies, and shared contracts. Regenerates docs/architecture.md and updates .arch-aware/last-scan.json."
---

# /arch-aware:scan

Re-scans the project to refresh the architecture map, dependency graph, and shared contract inventory.

## Prerequisites

Before scanning, read the following files if they exist:

1. **`.arch-aware/config.json`** — Read current configuration including `scanOptions` (excludePaths, maxDepth, includeTestModules), existing `modules`, `boundaryRules`, and `importMaps`. The scan should preserve manually configured boundary rules and import maps while updating module and dependency data.
2. **`.add/config.json`** — If present, read the project maturity level. Maturity affects the depth of analysis performed during the scan.

## Maturity-Scaled Analysis Depth

The scan performs different levels of analysis based on the project's maturity level:

| Maturity | Analysis Scope |
|----------|---------------|
| **POC** | Module discovery and direct dependencies only. Identify modules and their immediate deps from build files. |
| **Alpha** | Modules, dependencies, and shared contract inventory. Identify shared modules and catalog their public types. |
| **Beta** | Modules, dependencies, shared contracts, transitive dependency analysis, and cycle detection. Flag circular dependencies and compute transitive closure. |
| **GA** | Full analysis: modules, dependencies, shared contracts, transitive deps, cycles, hub module detection (modules with >3 dependents), critical path verification, and full impact assessment of any changes since last scan. |

## Scan Protocol

Execute these steps in order:

### 1. Module Discovery

Scan for build files to detect all modules in the project. Check for multiple build systems (per D06 — mixed build system support):

- **Gradle**: `settings.gradle(.kts)` for `include` directives; `build.gradle(.kts)` files for subprojects.
- **Maven**: Root `pom.xml` with `<modules>` section; child `pom.xml` files.
- **npm/pnpm**: Root `package.json` with `workspaces`; `pnpm-workspace.yaml`; workspace member `package.json` files.
- **Cargo**: Root `Cargo.toml` with `[workspace]` members; member `Cargo.toml` files.
- **Go**: `go.work` file or multiple `go.mod` files.
- **Docker Compose**: Parse `docker-compose.yml` for services with `build:` sections. Extract `depends_on` and environment variable references for dependencies. Services without `build:` (postgres, redis) tracked as external.
- **Nx/Turbo/Lerna**: `nx.json`, `turbo.json`, or `lerna.json`. If Nx, prefer reading the project graph.

Respect `scanOptions.excludePaths` and `scanOptions.maxDepth` from config. If `scanOptions.includeTestModules` is false, exclude modules that appear to be test-only (e.g., modules named `*-test`, `*-tests`, `test-*`).

### 2. Dependency Analysis

For each discovered module:

1. Parse its build file to extract dependencies on other modules in the project.
2. Generate language-specific import-to-module mappings (per R03 — import matching accuracy).
3. Record: module name, relative path, direct dependencies list, and import patterns.

At Beta+ maturity, also compute:
- Transitive dependency closure for each module.
- Dependency depth (longest path from a leaf module).

### 3. Shared Contract Inventory

Identify shared modules by name convention (`shared`, `common`, `core`, `contracts`, `api`, `types`, `models`) and by having multiple dependents.

For each shared module:
1. Catalog public types, interfaces, and exported symbols.
2. List all consuming modules.
3. Check for contract sprawl: flag if type count exceeds ~50 or if business logic is present.

### 4. Boundary Validation

Compare discovered dependencies against `boundaryRules` in config:

1. Flag any dependency that violates a `cannotImport` rule.
2. Flag any dependency not in a `canImport` allowlist (if allowlist mode is used).
3. Report active violations as part of the scan output.

### 5. Critical Path Verification (Beta+ only)

For each critical path defined in config:

1. Verify all modules in the path still exist.
2. Check that integration tests referenced in `verificationNotes` still exist on disk.
3. Flag any critical path with missing modules or missing tests.

## Output

### 1. Regenerate `docs/architecture.md`

Use the template at `templates/architecture.md`. Fill in all module data, dependency graph, boundary rules, shared contracts, and critical paths from the scan results. Preserve any manually added sections below the generated content marker.

### 2. Update `.arch-aware/last-scan.json`

Write scan metadata:

```json
{
  "timestamp": "<ISO 8601>",
  "pluginVersion": "0.1.0",
  "projectTypes": ["<detected types>"],
  "moduleCount": <count>,
  "dependencyCount": <count>,
  "circularDependencies": ["<cycle descriptions>"],
  "sharedModules": ["<names>"],
  "scanDurationMs": <duration>
}
```

### 3. Append to `.add/learnings.md`

If the scan reveals changes compared to the previous scan (new modules, removed modules, new dependencies, resolved or new cycles), append a learning checkpoint:

```markdown
### [ARCH] Scan update — <summary>

- **Context**: Architecture scan triggered by /arch-aware:scan command.
- **Discovery**: <what changed since last scan>
- **Resolution**: Architecture document and scan metadata updated.
- **Rule**: Keep the architecture map current by scanning after structural changes.
```

## User Summary

After completing the scan, print a summary:

```
Scan complete.
  Project types:  <list>
  Modules found:  <count>
  Dependencies:   <count>
  Circular deps:  <count or "none">
  Shared modules: <list or "none detected">
  Boundary violations: <count or "none">
  Updated: docs/architecture.md, .arch-aware/last-scan.json
```
