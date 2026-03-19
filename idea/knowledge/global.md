# Architecture Awareness — Global Knowledge (Tier 1)

This knowledge is read by all arch-aware agents before starting any architecture-related task.
It slots into ADD's 3-tier knowledge cascade as supplementary Tier 1 (plugin-global) knowledge.

## Multi-Module Architecture Principles

### Dependency Direction
Dependencies should flow in ONE direction. The most common healthy patterns:
- **Layered**: presentation → service → domain → infrastructure
- **Hexagonal**: adapters → ports → domain (domain has zero outward dependencies)
- **Feature-sliced**: features → shared kernel (features never depend on each other)

If you find a dependency flowing against the documented direction, it's almost always a design problem, not a convenience to accept.

### Shared Module Discipline
The shared/common module is the most dangerous module in any multi-module project:
- It should contain ONLY contracts (interfaces, DTOs, types, constants)
- It should have ZERO business logic
- It should have ZERO dependencies on other project modules
- When it grows beyond ~50 types, it's time to split into domain-specific shared modules

### Circular Dependency Resolution
When you discover a circular dependency (A → B → A), the fix is always one of:
1. **Extract to shared**: Move the shared concept to a module both can depend on
2. **Invert with interfaces**: A depends on an interface in shared, B implements it
3. **Use events**: A publishes an event, B subscribes — no compile-time dependency
4. **Merge modules**: If they're truly inseparable, they should be one module

Never "fix" a circular dependency by combining both directions into one module unless the modules genuinely belong together.

### Module Boundaries in Practice
A module boundary is not just a directory — it's a contract:
- **Public API**: Only the types/functions explicitly exported should be consumed
- **Internal packages**: Treat `internal/`, `impl/`, `_internal` as private — never import across boundaries
- **Build enforcement**: Use build-system features (Gradle `api` vs `implementation`, Maven `<scope>`, TypeScript path aliases) to enforce boundaries at compile time

### Critical Paths
A critical path is a sequence of module interactions that must work correctly for a core feature to function. When modifying any module on a critical path:
- Run the full integration test suite for that path, not just unit tests
- Consider the entire data flow: request → processing → response
- Check error handling at each boundary crossing

### Architecture Documentation as Code
The architecture document (`docs/architecture.md`) is a living artifact:
- Update it in the SAME commit as the code change it reflects
- If the architecture doc and the code disagree, the code is right — update the doc
- Never let the doc drift more than one cycle behind reality

## ADD Integration Notes

### Spec Phase
When creating an ADD spec (`/add:spec`), the spec interview should ask about:
- Which modules will this feature touch?
- Are new cross-module dependencies needed?
- Does this affect any shared contracts?

### Plan Phase
When creating an ADD plan (`/add:plan`), the plan should include:
- Module impact map (which modules change, which are affected transitively)
- Order of implementation (shared contracts first, then consumers)
- Which boundary rules apply

### TDD Phase
During ADD's TDD cycle (`/add:tdd-cycle`):
- **RED**: Include cross-module integration tests, not just unit tests
- **GREEN**: Implement shared contract changes FIRST, then module-specific code
- **REFACTOR**: Check for boundary violations introduced during GREEN
- **VERIFY**: Run the arch-reviewer agent as an independent verifier

### Verify Phase
Architecture compliance should be part of ADD's quality gates:
- **Level 1 (Pre-commit)**: Import boundary check (fast, via hooks)
- **Level 4 (Pre-deploy)**: Full architecture scan + drift detection

### Retro Phase
During `/add:retro`, architecture drift detection (`arch-drift` skill) should be part of the retrospective. Recurring drift patterns should be promoted to Tier 2 (cross-project library).
