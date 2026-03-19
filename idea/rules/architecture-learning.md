---
paths:
  - ".add/learnings.md"
  - "docs/architecture.md"
  - ".arch-aware/config.json"
---

# Rule: Architecture Learning

This rule ensures architecture discoveries propagate through ADD's knowledge cascade.

## Auto-Checkpoint Triggers

Append to `.add/learnings.md` (Tier 3) after:
- Discovering a new cross-module dependency during implementation
- Finding and fixing a boundary violation
- Resolving a circular dependency
- Adding a new module to the project
- Modifying a shared contract that required consumer updates
- Any architecture decision that future agents should know about

## Checkpoint Format

```markdown
### Architecture Discovery — {date}
**Context**: {what was being implemented}
**Discovery**: {what was found}
**Resolution**: {how it was handled}
**Rule**: {any new boundary rule or pattern to remember}
```

## Retro Promotion

During `/add:retro`, review architecture checkpoints and suggest promoting recurring patterns to `~/.claude/add/library.md` (Tier 2):
- "This boundary pattern has appeared in 3 cycles — promote to cross-project library?"
- "This shared contract approach worked well — promote?"

## Never

- Never overwrite existing learnings — always append
- Never remove architecture decisions from learnings without explicit human approval
- Never skip checkpointing just because the discovery seems minor — minor discoveries compound
