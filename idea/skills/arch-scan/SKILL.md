---
name: arch-scan
description: >
  Performs a comprehensive architecture scan of the project's module structure.
  Use when starting a major refactor, before ADD cycle planning, when modules
  have been added or removed, or when the architecture map feels stale.
  Trigger with "scan architecture", "refresh module map", "check dependencies",
  or "architecture overview".
allowed-tools: Read, Bash(find:*), Bash(grep:*), Bash(cat:*), Bash(./gradlew:*), Bash(./mvnw:*), Bash(npx:*), Glob, Grep, Write
---

# Architecture Scanner Skill

Perform a full architecture scan and generate/update `docs/architecture.md`.

## Detection Priority

Try build systems in this order:
1. `settings.gradle` / `settings.gradle.kts` → Gradle multi-module
2. Root `pom.xml` with `<modules>` → Maven multi-module
3. `package.json` with `workspaces` / `pnpm-workspace.yaml` → Node workspaces
4. `Cargo.toml` with `[workspace]` → Rust workspace
5. `go.work` or multiple `go.mod` → Go multi-module
6. `nx.json` / `turbo.json` / `lerna.json` → Monorepo tooling

## For Each Module

1. **Name and path**
2. **Direct dependencies** on sibling modules
3. **Public API surface**: exported types, interfaces, controllers/handlers
4. **Test presence**: does this module have tests? what framework?

## Dependency Graph

Build a text representation:
```
module-a → [shared, module-b]
module-b → [shared]
module-c → [shared, module-a]  ⚠️ cycle: module-a → module-c → module-a
shared   → []  (leaf)
```

## Cycle Detection

If any circular dependency is found, flag it prominently:
```
🔴 CIRCULAR DEPENDENCY DETECTED:
   module-a → module-c → module-a
   This MUST be resolved before adding features that cross these modules.
```

## Output

Write `docs/architecture.md` with full results.
Write `.arch-aware/last-scan.json` with:
```json
{
  "timestamp": "ISO-8601",
  "moduleCount": N,
  "dependencyCount": N,
  "violations": N,
  "cycles": []
}
```

If `.add/learnings.md` exists, append a brief scan summary.
