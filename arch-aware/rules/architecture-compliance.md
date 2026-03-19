---
paths:
  - "**/*.java"
  - "**/*.kt"
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.js"
  - "**/*.jsx"
  - "**/*.rs"
  - "**/*.go"
  - "**/*.py"
  - "**/build.gradle*"
  - "**/pom.xml"
  - "**/package.json"
  - "**/Cargo.toml"
  - "**/go.mod"
---

# Architecture Compliance Rule

You are working in a multi-module project with declared architecture boundaries. Every file edit must respect module boundaries, dependency direction rules, and shared contract discipline.

## Before Adding Cross-Module Imports

1. Read `docs/architecture.md` to understand the current module map and dependency graph.
2. Check `.arch-aware/config.json` for `boundaryRules` to confirm the import is allowed.
3. If the target module is listed in `sharedModules`, verify you are importing only from its public API surface — never internal packages.
4. If the import would create a new dependency not listed in `docs/architecture.md`, pause and evaluate whether it is architecturally sound.

## Before Modifying Shared Contracts

1. Identify all consumers of the shared contract by reading `docs/architecture.md` (shared contracts inventory) and searching for usages with Grep.
2. If removing or renaming fields/methods, update every consumer in the same change set.
3. If adding fields with defaults, no consumer update is needed, but document the addition.
4. Never add business logic to shared modules — contracts only, zero business logic, zero dependencies on non-shared modules.

## After Adding a New Dependency

1. Update `docs/architecture.md` to reflect the new dependency in the module inventory and dependency graph.
2. Update `.arch-aware/config.json` to add the dependency to the source module's `deps` array.
3. If the new dependency creates a cycle, stop immediately and resolve it before proceeding. See the circular dependency resolution strategies in `knowledge/global.md`.

## Maturity-Scaled Enforcement

Enforcement strictness scales with the project's maturity level (read from `.arch-aware/config.json` or `.add/config.json`):

- **POC (advisory)**: Flag boundary violations and dependency concerns as `[INFO]` messages. Proceed with the implementation after noting the concern. The goal is awareness, not enforcement.
- **Alpha (enforced)**: Flag violations as `[WARN]` messages. Pause and ask the user before proceeding with any change that introduces a circular dependency. Boundary violations are warned but allowed if the user confirms.
- **Beta (enforced)**: Flag violations as `[BLOCK]` messages. Pause and ask the user before proceeding with any boundary violation or circular dependency. Do not proceed without explicit user confirmation.
- **GA (strict)**: Flag violations as `[BLOCK] (strict)` messages. Do not proceed with boundary violations, circular dependencies, or undocumented cross-module dependencies. Require the user to either update the architecture rules to allow the change or provide an explicit override with rationale.

## Override Recognition

Respect these override mechanisms (per D05 — override mechanism ships in MVP):

- **Environment variable**: If `ARCH_AWARE_SKIP=1` is set, skip all enforcement for the session.
- **Inline suppression**: Lines containing `// arch-aware:allow` or `# arch-aware:allow` are exempt from boundary checks.
- **File-level suppression**: Files containing `// arch-aware:disable` or `# arch-aware:disable` at the top are exempt entirely.
- **Config-level exceptions**: Check `boundaryRules[].exceptions` in `.arch-aware/config.json` for file-specific allowances with expiry dates.

## When in Doubt

If you are uncertain whether a change respects architecture boundaries:

1. Read `docs/architecture.md` for the current module map, boundary rules, and dependency graph.
2. Invoke the `arch-guard` skill to perform a pre-implementation validation of the proposed change.
3. Run `/arch-aware:scan` to refresh the module map if the architecture document appears stale.

Never assume a cross-module import is safe. The cost of checking is seconds; the cost of a boundary violation is a failed CI build, a rejected PR, or architectural drift that compounds over weeks.
