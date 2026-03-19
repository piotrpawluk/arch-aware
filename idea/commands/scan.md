---
description: Refresh the architecture map by re-scanning all modules, dependencies, and contracts. Use after adding/removing modules, changing build files, or when architecture feels stale. Can also be triggered as part of ADD cycle planning.
---

# Architecture Scan

Re-scan the project and regenerate `docs/architecture.md`.

## Prerequisites

Read `.arch-aware/config.json` for project type and existing boundary rules.
Read `.add/config.json` if present — scale analysis depth to maturity level:
- **POC**: Module list + direct dependencies only
- **Alpha**: + shared contract inventory
- **Beta**: + transitive dependency analysis + cycle detection
- **GA**: + full impact graph + ArchUnit-style rule validation

## Scan Protocol

### 1. Module Discovery

Run the appropriate scanner for the project type:
- **Gradle**: Parse `settings.gradle(.kts)` for `include` directives, check each module's `build.gradle(.kts)` for `project(':...')` dependencies
- **Maven**: Parse root `pom.xml` `<modules>`, check each module's `pom.xml` for `<dependency>` with same `groupId`
- **npm workspaces**: Parse `package.json` workspaces, check each package's `dependencies`/`devDependencies` for workspace references
- **Cargo**: Parse `Cargo.toml` `[workspace] members`, check `[dependencies]` for `path = "../..."`
- **Go**: Find all `go.mod` files, check for relative `replace` directives

### 2. Dependency Analysis

Build the dependency graph. For Beta+ maturity:
- Detect **circular dependencies** — these are always flagged
- Compute **transitive dependencies** — module A depends on B depends on C means A transitively depends on C
- Identify **hub modules** — modules with >3 dependents are architectural chokepoints

### 3. Shared Contract Inventory

For each module identified as "shared" in config:
- List all public interfaces, abstract classes, DTOs
- For Java: scan for `public interface`, `public abstract class`, `record` types
- For TypeScript: scan for `export interface`, `export type`, barrel exports
- For Rust: scan for `pub trait`, `pub struct` in lib.rs
- For Go: scan for exported types in package-level files

### 4. Boundary Validation

Check every module's imports against the boundary rules in `.arch-aware/config.json`:
- Flag violations as `⚠️ BOUNDARY VIOLATION: {module-a} imports from {module-b} (forbidden by rule)`
- Count clean passes as `✅ {module}: {N} dependencies, all within bounds`

### 5. Critical Path Verification

For each critical path in config:
- Verify all listed modules still exist
- Verify the dependency chain is intact (each module can reach the next)
- Flag if a new module has been inserted into the path

### 6. Output

Regenerate `docs/architecture.md` from the template.
Update `.arch-aware/last-scan.json` with timestamp and summary stats.

If ADD is present, append scan results to `.add/learnings.md`:
```
### Architecture Scan — {date}
- Modules: {N} ({+added, -removed} since last scan)
- Violations: {N}
- New dependencies: {list}
```

Print summary to user.
