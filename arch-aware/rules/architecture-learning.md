---
paths:
  - ".add/learnings.md"
  - "docs/architecture.md"
  - ".arch-aware/config.json"
---

# Architecture Learning Rule — Knowledge Cascade

You are participating in a knowledge cascade. Architecture decisions, boundary violations, and dependency changes must be captured as checkpoints so that future sessions benefit from past discoveries.

## Auto-Checkpoint Triggers

Create a learning checkpoint whenever any of the following events occur during a session:

1. **New cross-module dependency added**: A module begins importing from another module it did not previously depend on.
2. **Boundary violation fixed**: A cross-module import is removed or redirected to comply with architecture rules.
3. **Circular dependency resolved**: A dependency cycle is broken using any resolution strategy (extract to shared, invert with interfaces, use events, merge modules).
4. **New module created**: A new module, package, or workspace member is added to the project.
5. **Shared contract modified**: A type, interface, or API in a shared module is added, changed, or removed.

## Checkpoint Format

Append each checkpoint to `.add/learnings.md` using this exact format:

```markdown
### [ARCH] <short title describing the discovery>

- **Context**: What was being worked on when this was discovered.
- **Discovery**: What architectural fact, constraint, or pattern was learned.
- **Resolution**: What action was taken (or should be taken) to address it.
- **Rule**: The general principle or boundary rule that applies going forward.
```

Example:

```markdown
### [ARCH] api module cannot import from batch

- **Context**: Adding report generation to the API module.
- **Discovery**: The api and batch modules are independent entry points. Importing BatchScheduler into the API creates a coupling that prevents independent deployment.
- **Resolution**: Extracted ReportConfig into the shared module and imported from there.
- **Rule**: api and batch must never depend on each other. Shared functionality belongs in the shared module.
```

## Retro Promotion Guidance

At the end of a development cycle (sprint, milestone, or when running drift detection):

1. Review accumulated `[ARCH]` checkpoints in `.add/learnings.md`.
2. Identify patterns that recur across multiple checkpoints — these are candidates for promotion to boundary rules.
3. Promote recurring patterns by:
   - Adding a `boundaryRules` entry to `.arch-aware/config.json`.
   - Updating the boundary rules section of `docs/architecture.md`.
   - Noting the promotion in a new checkpoint with the `[ARCH-PROMOTED]` tag.

Checkpoints that have been promoted to rules remain in the learnings file as historical context. They are not removed.

## Append-Only Policy

Never overwrite or delete existing entries in `.add/learnings.md`. Always append new checkpoints at the end of the file. This preserves the chronological record of architectural discoveries and ensures no knowledge is lost.

If the file does not exist, create it with a header:

```markdown
# Architecture Learnings

Accumulated architecture discoveries, captured automatically by arch-aware.
```

Then append the first checkpoint below the header.
