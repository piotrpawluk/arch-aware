# arch-aware — Claude Code Plugin

A Claude Code plugin that provides continuous architecture awareness for multi-module projects. Catches boundary violations, circular dependencies, and architectural drift in real time during coding sessions. Companion to ADD, works standalone too.

## Methodology

This project follows **Agent Driven Development (ADD)** — specs drive agents, humans architect and decide, trust-but-verify ensures quality.

- **PRD:** docs/prd.md
- **Specs:** specs/
- **Plans:** docs/plans/
- **Config:** .add/config.json

Document hierarchy: PRD -> Spec -> Plan -> User Test Cases -> Automated Tests -> Implementation

## Tech Stack

| Layer | Technology | Version |
|-------|-----------|---------|
| Scripts | Bash (POSIX) | POSIX-compatible |
| Fallbacks | Perl | 5.x (macOS compat) |
| Config | JSON | — |
| Docs | Markdown | — |

## Commands

### Development
```
claude --plugin-dir ./arch-aware       # Test the plugin locally
shellcheck scripts/*.sh hooks/*.sh     # Lint shell scripts
bats tests/unit/                       # Run unit tests
bats tests/integration/                # Run integration tests
```

### ADD Workflow
```
/add:init                            # Initialize ADD (already done)
/add:spec {feature}                  # Create feature specification
/add:plan specs/{feature}.md         # Create implementation plan
/add:tdd-cycle specs/{feature}.md    # Execute TDD cycle
/add:verify                          # Run quality gates
/add:deploy                          # Commit and deploy
```

## Architecture

### Key Directories
```
arch-aware/                          # Plugin root (idea/ directory is the blueprint)
├── .claude-plugin/plugin.json       # Plugin manifest
├── commands/                        # Slash commands (/arch-aware:init, /arch-aware:scan)
├── skills/                          # Agent skills (arch-context, arch-scan, arch-guard, arch-drift)
├── agents/                          # Subagents (arch-reviewer)
├── hooks/                           # Shell hooks (session-start, post-edit-validate, stop-check)
├── knowledge/                       # Tier 1 plugin-global architecture knowledge
├── rules/                           # Auto-loaded behavioral rules
├── templates/                       # Architecture doc templates
├── reports/                         # Report output templates
├── scripts/                         # Shell scripts (scan-modules.sh)
├── design/                          # Expert analysis documents + FINAL-DESIGN.md
├── idea/                            # Prototype/blueprint (canonical structure reference)
├── specs/                           # Feature specifications
├── docs/plans/                      # Implementation plans
├── tests/                           # BATS test suites
└── .add/                            # ADD state
```

### Design Documents
- `design/FINAL-DESIGN.md` — synthesized final design from 6 expert analyses
- `design/01-product-architect.md` through `design/06-prior-art.md` — individual expert reviews

### Build Systems Supported (MVP)
- Gradle (settings.gradle/.kts)
- Maven (pom.xml)
- npm/pnpm workspaces (package.json)
- Cargo workspaces (Cargo.toml)

## Quality Gates

- **Mode:** Standard
- **Coverage threshold:** 80%
- **Type checking:** N/A (shell scripts)
- **E2E required:** No
- **Linting:** ShellCheck for all .sh files
- **Testing:** BATS framework

All gates defined in `.add/config.json`. Run `/add:verify` to check.

## Source Control

- **Git host:** GitHub
- **Branching:** Feature branches off `main`
- **Commits:** Conventional commits (feat:, fix:, test:, refactor:, docs:)
- **CI/CD:** GitHub Actions

## Collaboration

- **Autonomy level:** Autonomous
- **Review gates:** PR level only
- **Deploy approval:** Required for publish

## Key Design Decisions (from FINAL-DESIGN.md)

1. **POSIX-portable scripts** with perl fallbacks — GNU grep -oP, stat -c, date -d fail on macOS
2. **Language-specific import resolution** — naive string grep catches only ~15% of real violations
3. **Override mechanism in MVP** — a tool that blocks valid work during emergencies gets uninstalled
