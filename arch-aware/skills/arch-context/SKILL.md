---
name: arch-context
description: >
  Loads architecture context for cross-module work. Auto-invoked when crossing
  module boundaries, editing shared contracts, or modifying build files
  (build.gradle, pom.xml, package.json, Cargo.toml, go.mod).
allowed-tools:
  - Read
  - Grep
  - Glob
---

# arch-context Skill

Provides architecture awareness for any task that touches multiple modules or shared infrastructure.

## Load Sequence

When this skill is invoked, load context in this exact order:

1. **`docs/architecture.md`** — Read the full architecture map: module inventory, dependency graph, boundary rules, shared contracts, and critical paths.
2. **`.arch-aware/config.json` → `boundaryRules`** — Read all boundary rules including `from`, `cannotImport`, `canImport`, `reason`, and any `exceptions` with expiry dates.
3. **`.arch-aware/config.json` → `criticalPaths`** — Read all critical paths with their module chains and verification notes.
4. **`.add/learnings.md`** — Read recent `[ARCH]` checkpoints to understand recently discovered constraints and patterns.

If any file is missing, proceed with what is available. Note the absence so it can be flagged to the user.

## Import Validation Rules

When evaluating an import or dependency:

1. Determine the source module (the file being edited) and the target module (the module being imported) using the `modules` array and `importPatterns` in `.arch-aware/config.json`.
2. Check `boundaryRules` for any rule where `from` matches the source module:
   - If the target module is in `cannotImport`, the import is a **boundary violation** unless an exception applies.
   - If `canImport` is defined and the target module is not in it, the import is a **boundary violation** (allowlist mode).
3. Check for exceptions: if an exception exists for the specific file, and its `expires` date has not passed, the import is allowed.
4. Check for inline suppression: `// arch-aware:allow` or `# arch-aware:allow` on the import line exempts it.

## Contract Preservation Rules

When a shared contract is being modified:

1. Identify all consumers by reading the `sharedContracts` section of `docs/architecture.md` or by searching for usages with Grep.
2. **Additive changes** (new fields with defaults, new methods): Safe. No consumer updates needed.
3. **Breaking changes** (field removal, type changes, method signature changes): All consumers must be updated in the same change set.
4. **Shared module discipline**: Shared modules contain contracts only — zero business logic, zero dependencies on non-shared modules. If business logic is creeping in, flag it.

## Critical Path Awareness

For each critical path defined in config:

1. Changes to modules on a critical path require extra care — verify that integration tests exist and cover the path.
2. Error handling at module boundaries on critical paths must be explicit (no silent swallowing of exceptions).
3. Data flow through critical paths should be traceable: if a change alters how data moves through the path, document it.

## Dependency Direction

Enforce dependency direction based on the project's architecture style:

- **Layered**: Dependencies flow downward only (presentation -> business -> data). Never upward.
- **Hexagonal**: Domain core has zero outward dependencies. Adapters depend on ports. Infrastructure depends on domain, never the reverse.
- **Feature-sliced**: Features are independent. Shared infrastructure is a leaf dependency. Features never depend on other features.

If the architecture style is not declared, infer direction from the dependency graph and flag any bidirectional dependencies as potential issues.

## ADD Integration

When the project uses ADD (Architecture-Driven Development), integrate architecture awareness into the TDD cycle:

- **Spec phase**: Verify the proposed feature does not violate boundary rules before writing specs.
- **Plan phase**: Include architecture impact in the implementation plan — which modules are touched, which boundaries are crossed.
- **TDD phase**: After each test-code cycle, check that new imports comply with boundary rules.
- **Verify phase**: Run `arch-guard` to validate the completed implementation against all architecture constraints.
- **Retro phase**: Capture any architectural discoveries as checkpoints in `.add/learnings.md`.
