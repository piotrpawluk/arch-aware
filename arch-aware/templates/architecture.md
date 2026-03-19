# Architecture Map

> This document is generated and maintained by the arch-aware plugin.
> Last updated: {{lastUpdated}}

## Module Inventory

| Module | Description | Dependencies | Dependents |
|--------|-------------|--------------|------------|
{{#modules}}
| {{name}} | {{description}} | {{dependencies}} | {{dependents}} |
{{/modules}}

## Dependency Graph

```
{{dependencyGraph}}
```

{{#hasCircularDependencies}}
## Circular Dependencies

The following circular dependencies have been detected. These should be resolved to maintain module independence.

{{#circularDependencies}}
- {{cycle}}
{{/circularDependencies}}

Resolution strategies:
1. Extract the shared concern into a shared module.
2. Invert the dependency using an interface.
3. Replace direct calls with events or messages.
4. Merge the tightly coupled modules if separation is not justified.
{{/hasCircularDependencies}}

## Module Boundaries

### Allowed Dependencies

{{#allowedDependencies}}
- **{{from}}** may import from: {{targets}}
  - Reason: {{reason}}
{{/allowedDependencies}}

### Forbidden Dependencies

{{#forbiddenDependencies}}
- **{{from}}** must not import from: {{targets}}
  - Reason: {{reason}}
{{/forbiddenDependencies}}

## Shared Contracts Inventory

| Type | Kind | Module | Consumers |
|------|------|--------|-----------|
{{#sharedContracts}}
| {{type}} | {{kind}} | {{module}} | {{consumers}} |
{{/sharedContracts}}

## Critical Paths

{{#criticalPaths}}
### {{name}}

- **Module chain**: {{moduleChain}}
- **Verification**: {{verificationNotes}}
{{/criticalPaths}}

## Architecture Style

**Style**: {{architectureStyle}}

**Key constraint**: {{keyConstraint}}

{{#hasHubModules}}
## Hub Modules

The following modules have more than 3 dependents and serve as architectural hubs. Changes to these modules have outsized impact and should be reviewed carefully.

| Module | Dependent Count | Dependents |
|--------|----------------|------------|
{{#hubModules}}
| {{name}} | {{dependentCount}} | {{dependents}} |
{{/hubModules}}
{{/hasHubModules}}

---
*This file is maintained by the arch-aware plugin. Manual edits to generated sections will be overwritten on the next scan. Add custom notes in a separate section below this line.*
