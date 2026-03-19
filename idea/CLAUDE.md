# Architecture Aware — Claude Code Plugin

Companion plugin to [ADD (Agent Driven Development)](https://github.com/MountainUnicorn/add).
Provides continuous architecture awareness for multi-module projects.

## Design Principles

1. **ADD-first** — integrates with ADD's spec-driven workflow, maturity dial, knowledge cascade, and quality gates
2. **Zero config for common stacks** — auto-detects Gradle, Maven, npm workspaces, Cargo workspaces, Go modules
3. **Maturity-scaled** — heavier analysis at Beta/GA, lightweight at POC/Alpha (reads `.add/config.json`)
4. **Learning-compatible** — architecture discoveries feed into `.add/learnings.md` (Tier 3) and can promote to `~/.claude/add/library.md` (Tier 2)
5. **Pure markdown + shell** — no runtime dependencies, runs entirely within Claude Code's plugin system

## Structure

```
arch-aware/
├── .claude-plugin/plugin.json    # Manifest (clean JSON, no extra fields)
├── commands/                     # Slash commands (/arch-aware:*)
├── skills/                       # Agent skills (auto-invoked + explicit)
├── agents/                       # Subagents for isolated analysis
├── hooks/                        # SessionStart, PostToolUse, Stop
├── knowledge/                    # Tier 1 plugin-global architecture knowledge
├── rules/                        # Auto-loaded behavioral rules
├── templates/                    # Architecture doc templates
├── reports/                      # Report output templates
├── scripts/                      # Shell scripts for module scanning
└── .add/                         # ADD state for the plugin itself
```

## Integration Points with ADD

- `/arch-aware:scan` produces `docs/architecture.md` which ADD specs can reference
- Rules auto-load alongside ADD's 10 rules — no conflicts
- Knowledge slots into ADD's 3-tier cascade as supplementary Tier 1
- Quality gate integration: arch compliance check wires into ADD's Level 4 gate
- Learning: arch discoveries auto-checkpoint to `.add/learnings.md`

## Build & Test

No build step. Test with: `claude --plugin-dir ./arch-aware`
Reload after changes: `/reload-plugins`
