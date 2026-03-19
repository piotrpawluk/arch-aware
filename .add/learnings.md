# Project Learnings — arch-aware

> **Tier 3: Project-Specific Knowledge**
>
> This file is maintained automatically by ADD agents. Entries are added at checkpoints
> (after verify, TDD cycles, deployments, away sessions) and reviewed during retrospectives.
>
> This is one of three knowledge tiers agents read before starting work:
> 1. **Tier 1: Plugin-Global** (`knowledge/global.md`) — universal ADD best practices
> 2. **Tier 2: User-Local** (`~/.claude/add/library.md`) — your cross-project wisdom
> 3. **Tier 3: Project-Specific** (this file) — discoveries specific to this project
>
> **Agents:** Read ALL three tiers before starting any task.
> **Humans:** Review with `/add:retro --agent-summary` or during full `/add:retro`.

## Technical Discoveries
<!-- Things learned about the tech stack, libraries, APIs, infrastructure -->
<!-- Format: - {date}: {discovery}. Source: {how we learned this}. -->

- 2026-03-19: All shell scripts must use POSIX-portable constructs with perl fallbacks. GNU-specific commands (grep -oP, stat -c, date -d) fail on macOS — the primary Claude Code platform. Source: FINAL-DESIGN.md cross-expert review.
- 2026-03-19: Import-to-module matching must use language-specific resolution (mapping module names to package paths, npm package names, or crate names) rather than naive string grep, because naive matching catches only ~15% of real violations. Source: FINAL-DESIGN.md developer ergonomics review.

## Architecture Decisions
<!-- Decisions made and their rationale -->
<!-- Format: - {date}: Chose {X} over {Y} because {reason}. -->

- 2026-03-19: Chose pure markdown + shell over TypeScript/Python because zero runtime dependencies is a hard requirement for Claude Code plugins. The plugin must work on any machine with bash and perl.
- 2026-03-19: Chose override mechanism (env var + inline comments) in MVP over strict-only enforcement because a tool that blocks valid work during production emergencies gets uninstalled permanently.

## What Worked
<!-- Patterns, approaches, tools that proved effective -->

## What Didn't Work
<!-- Patterns, approaches, tools that caused problems -->

## Agent Checkpoints
<!-- Automatic entries from verification, TDD cycles, deploys, away sessions -->
<!-- These are processed and archived during /add:retro -->

## Profile Update Candidates
<!-- Cross-project patterns flagged for promotion to ~/.claude/add/profile.md -->
<!-- Only promoted during /add:retro with human confirmation -->
