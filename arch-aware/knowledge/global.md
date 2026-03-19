# Architecture Best Practices — Tier 1 Knowledge

This document provides baseline architecture reasoning for multi-module software projects. It is loaded as Tier 1 knowledge to inform decisions about module boundaries, dependency management, and architecture governance.

## Dependency Direction Patterns

Every multi-module project should have a clear dependency direction. Dependencies should flow in one direction only — never bidirectionally between modules.

### Layered Architecture

Dependencies flow downward through layers. Upper layers depend on lower layers, never the reverse.

```
Presentation (UI, API, CLI)
    |
    v
Business Logic (Services, Use Cases)
    |
    v
Data Access (Repositories, DAOs)
    |
    v
Shared / Common (DTOs, Utilities, Constants)
```

Rules:
- Presentation may depend on Business Logic and Shared.
- Business Logic may depend on Data Access and Shared.
- Data Access may depend on Shared only.
- Shared has zero internal dependencies.
- No layer may depend on a layer above it.

### Hexagonal (Ports and Adapters)

The domain core is the center. It has zero outward dependencies. All dependencies point inward.

```
Infrastructure (DB, HTTP, Messaging)
    |
    v
Adapters (Controllers, Repositories)
    |
    v
Ports (Interfaces defined by domain)
    |
    v
Domain Core (Entities, Value Objects, Domain Services)
```

Rules:
- Domain Core defines ports (interfaces) and depends on nothing external.
- Adapters implement ports and depend on the domain.
- Infrastructure provides concrete implementations and depends on adapters or ports.
- External frameworks are confined to the outermost ring.

### Feature-Sliced Architecture

The codebase is organized by feature. Each feature is an independent vertical slice.

```
Feature A    Feature B    Feature C
    |            |            |
    v            v            v
    Shared Infrastructure
```

Rules:
- Features are independent. Feature A must never depend on Feature B.
- All features may depend on shared infrastructure.
- Shared infrastructure has zero dependencies on any feature.
- Cross-feature communication happens through events, message buses, or shared contracts — never direct imports.

## Shared Module Discipline

Shared modules are the most coupled components in any project. They require strict discipline to prevent them from becoming dumping grounds.

### Contracts Only

Shared modules should contain only:
- Data transfer objects (DTOs)
- Interface definitions / trait declarations
- Constants and enums
- Type aliases and value objects

Shared modules must never contain:
- Business logic or service implementations
- Database queries or repository implementations
- HTTP handlers or API endpoints
- State management or caching logic

### Zero Dependencies

Shared modules should have zero dependencies on other internal modules. They are leaf nodes in the dependency graph. If a shared module needs functionality from another module, that functionality should be extracted into the shared module or accessed via an interface.

### Split at ~50 Types

When a shared module exceeds approximately 50 public types (classes, interfaces, structs), it becomes difficult to reason about and tends to accumulate unrelated concerns. At this point, consider splitting it into domain-specific shared modules:

- `shared-auth` — Authentication and authorization contracts
- `shared-patient` — Patient-related DTOs and interfaces
- `shared-events` — Event definitions for cross-module communication

## Circular Dependency Resolution

Circular dependencies are the most common and most damaging architecture violation. They make modules non-independent, complicate testing, and often cause build failures.

### Strategy 1: Extract to Shared Module

If two modules both need the same type or interface, extract it to a shared module that both can depend on.

```
Before: A -> B -> A (cycle via shared type)
After:  A -> Shared <- B (shared type lives in Shared)
```

Best for: Shared data types, common interfaces, utility functions.

### Strategy 2: Invert with Interfaces

If module A calls functionality in module B, define an interface in A and implement it in B. Dependency direction is inverted.

```
Before: A -> B (A calls B's implementation)
After:  A defines Interface <- B implements Interface
        A depends on nothing new; B depends on A's interface
```

Best for: Service-to-service calls, plugin architectures, dependency injection scenarios.

### Strategy 3: Use Events / Messages

Replace direct calls with asynchronous events. Module A publishes an event; module B subscribes to it. Neither depends on the other.

```
Before: A -> B -> A (bidirectional calls)
After:  A -> EventBus <- B (both depend on event infrastructure, not each other)
```

Best for: Side effects, notifications, cross-cutting concerns, eventual consistency scenarios.

### Strategy 4: Merge Modules

If two modules are so tightly coupled that separating them creates constant friction, they may belong together. Merging is not a failure — it is an acknowledgment that the boundary was drawn in the wrong place.

```
Before: A <-> B (constant bidirectional traffic)
After:  AB (single module with clear internal structure)
```

Best for: Modules that were split prematurely, modules that share the same lifecycle and deployment unit.

### Microservice Architecture (Docker Compose)
In microservice architectures orchestrated by Docker Compose, modules are services and boundaries are enforced at the network level:
- **Service = Module**: Each docker-compose service with a `build:` context is an architectural module
- **HTTP = Import**: Cross-service communication happens via HTTP calls using docker-compose hostnames (`http://service-name:port`), not source-level imports
- **depends_on = Dependency graph**: The `depends_on` field in docker-compose.yml declares the dependency graph
- **Environment variables encode architecture**: URLs like `RECOMMENDATION_API_URL=http://recommendation-service:8080` are implicit architectural dependencies
- **External services**: Services without `build:` (databases, caches, message queues) are infrastructure, not architectural modules — they should be in the dependency graph but not subject to boundary enforcement
- **API Gateway = Boundary enforcer**: The API gateway (nginx, Envoy, etc.) defines which services can be accessed from outside — this IS the architecture

## Module Boundary Enforcement

### Public API Surface

Every module should have a clear public API — the set of types, functions, and interfaces that other modules are allowed to use. Everything else is internal.

Language-specific patterns:
- **Java/Kotlin**: Use package naming conventions (`com.example.module.api` is public, `com.example.module.internal` is private). Enforce with module-info.java (JPMS) where available.
- **TypeScript/JavaScript**: Use barrel exports (`index.ts` re-exports public API). Internal files are not re-exported.
- **Rust**: Use `pub` visibility modifiers. Only items in `lib.rs` or re-exported through `pub mod` are public.
- **Go**: Exported identifiers (capitalized) in the package's root are public. Internal packages (`internal/`) are enforced by the Go compiler.
- **Python**: Use `__all__` in `__init__.py` to declare public API. Prefix private modules with underscore.

### Internal Packages

Use language-level or convention-level mechanisms to mark code as internal:
- Java: `internal` package that is not exported via module-info.java.
- TypeScript: Files not re-exported from the package's index.ts.
- Go: The `internal/` directory convention, enforced by the compiler.
- Rust: Items not marked `pub` or not re-exported.

### Build-Level Enforcement

Where the build system supports it, enforce boundaries at the build level:
- **Gradle**: Use `api` vs `implementation` dependency configurations.
- **Maven**: Use module-info.java or separate API/implementation modules.
- **npm**: Workspace packages declare their own dependencies explicitly.
- **Cargo**: Use `pub` restrictions and feature flags.

## Critical Path Awareness

Critical paths are sequences of modules that must work together for essential functionality. Changes to any module on a critical path have outsized impact.

### Integration Tests

Every critical path should have integration tests that verify the end-to-end flow across module boundaries. Unit tests within individual modules are necessary but not sufficient.

### Data Flow

Changes that alter how data flows through a critical path (field additions, type changes, format changes) must be traced through every module on the path.

### Error Handling at Boundaries

Module boundaries on critical paths must have explicit error handling. Errors must not be silently swallowed at a boundary — they should be caught, wrapped with context, and propagated or handled. Silent error swallowing at boundaries is one of the most common sources of production incidents.

## Architecture Documentation as Code

### Update in the Same Commit

Architecture documentation should be updated in the same commit as the code change it describes. Deferring documentation updates to "later" means they never happen.

When adding a new dependency, update `docs/architecture.md` and `.arch-aware/config.json` in the same commit.

### Code Is Truth

When documentation conflicts with code, code is truth. Documentation should be updated to reflect reality, not the other way around. This is why living architecture documents (generated from scans) are more reliable than hand-maintained diagrams.

Never enforce outdated documentation against valid code changes. Instead, update the documentation and, if needed, create a new boundary rule to prevent future violations.

## ADD Integration Notes

When the project uses Architecture-Driven Development (ADD), architecture awareness integrates into each phase:

### Spec Phase
- Before writing specifications, read `docs/architecture.md` to understand which modules exist and how they interact.
- Identify which modules the proposed feature will touch.
- Flag if the feature requires a new cross-module dependency.

### Plan Phase
- Include architecture impact in the implementation plan: which modules are modified, which boundaries are crossed, which shared contracts are affected.
- If the plan introduces a new dependency, validate it against `boundaryRules` before proceeding.

### TDD Phase
- After each red-green-refactor cycle, verify that new imports comply with boundary rules.
- If a test requires cross-module imports, consider whether the test is testing at the right level (unit vs integration).

### Verify Phase
- Run `arch-guard` to validate the completed implementation against all architecture constraints.
- Review the `arch-reviewer` agent's report if available.
- Confirm that `docs/architecture.md` is current with the implementation.

### Retro Phase
- Run `arch-drift` to detect any drift introduced during the development cycle.
- Review accumulated `[ARCH]` checkpoints in `.add/learnings.md`.
- Promote recurring patterns to boundary rules.
- Update maturity level if the project has reached a new stage of architecture health.
