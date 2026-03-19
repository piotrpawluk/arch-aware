---
paths:
  - "**/*.java"
  - "**/*.kt"
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.rs"
  - "**/*.go"
  - "**/build.gradle*"
  - "**/pom.xml"
  - "**/package.json"
  - "**/Cargo.toml"
  - "**/go.mod"
---

# Rule: Architecture Compliance

This rule auto-loads when working with source code or build files in a multi-module project.

## Always

- Before adding a cross-module import, check `docs/architecture.md` for the dependency graph
- Before modifying a shared contract (interface, DTO, type), identify all consumers
- After adding a new module dependency, update `docs/architecture.md` and `.arch-aware/config.json`
- When creating a new module, run `/arch-aware:scan` to update the architecture map

## Never

- Never create circular dependencies between modules
- Never duplicate shared types into individual modules — use the shared layer
- Never bypass module boundaries by reaching into another module's internal packages
- Never add a dependency that flows against the documented direction

## Maturity Scaling

Read `.add/config.json` if present:
- **POC/Alpha**: These rules are advisory — flag violations but proceed
- **Beta**: These rules are enforced — pause and ask before violating
- **GA**: These rules are strict — do not proceed with any violation

## When in Doubt

If unsure whether a change respects the architecture:
1. Read `docs/architecture.md`
2. If still unclear, invoke the `arch-guard` skill
3. If the architecture map is stale, run `/arch-aware:scan` first
