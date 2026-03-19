# Red Team Analysis: arch-aware Plugin

**Date**: 2026-03-19
**Scope**: Adversarial review of the arch-aware Claude Code plugin concept and implementation
**Verdict**: The concept is sound but the implementation carries significant portability, reliability, and user-experience risks that will surface immediately in real-world use.

---

## 1. Assumption Audit

### A1: Users will run `/arch-aware:init` before benefiting from the plugin

- **Confidence**: LOW
- **Impact if wrong**: HIGH -- Every hook and rule depends on `.arch-aware/config.json` existing. Without initialization, the plugin is invisible. Users who install the plugin expecting automatic value will see nothing happen, conclude it is broken, and uninstall.
- **Reality**: Most developers install tools and expect them to work immediately. A mandatory interactive interview (3-5 questions) is a gate that filters out the majority of casual adopters.

### A2: `docs/architecture.md` can be meaningfully summarized in 80 lines

- **Confidence**: LOW
- **Impact if wrong**: HIGH -- `session-start.sh` runs `head -80` to inject context. For a project with 15+ modules, the module inventory alone exceeds 80 lines. The dependency graph, boundary rules, critical paths, and shared contracts -- the parts Claude actually needs to make decisions -- will be truncated. Claude will operate on partial architecture information while believing it has the full picture.
- **Reality**: 80 lines is roughly 2KB. A real architecture document for a project complex enough to need this plugin will be 200-500 lines minimum.

### A3: `grep -oP` (Perl-compatible regex) is available everywhere

- **Confidence**: LOW
- **Impact if wrong**: CRITICAL -- Every shell script uses `grep -oP` extensively. macOS ships with BSD grep, which does not support `-P`. This means **the plugin is completely non-functional on macOS out of the box**. Given that a large share of Claude Code users run macOS, this is a showstopper.
- **Reality**: GNU grep with PCRE support is the exception, not the norm, on developer machines. Even some Linux distributions ship grep without PCRE compiled in.

### A4: `stat -c %Y` and `date -d` are portable

- **Confidence**: LOW
- **Impact if wrong**: HIGH -- `stop-check.sh` uses `stat -c %Y` (GNU syntax) and `date -d` (GNU syntax). macOS uses `stat -f %m` and `date -j -f`. The stop hook will crash on every macOS session.
- **Reality**: These are among the most common portability traps in shell scripting. Any production shell tool must handle both GNU and BSD variants.

### A5: Build files follow standard patterns parseable by grep/sed

- **Confidence**: MEDIUM
- **Impact if wrong**: HIGH -- `scan_gradle()` parses `settings.gradle(.kts)` with grep for `include` directives. Real Gradle settings files use multi-line includes, variable interpolation, conditional includes, `includeBuild` for composite builds, and Kotlin DSL string templates. A grep for `include.*':\K` will miss most of these.
- **Reality**: Build files are programming languages, not configuration files. A regex-based parser will work for the simplest 40% of projects and silently produce wrong results for the rest.

### A6: Module names in import statements match module directory names

- **Confidence**: LOW
- **Impact if wrong**: HIGH -- The boundary check in `post-edit-validate.sh` does `grep -n "import.*${BANNED_MODULE}"` in source files. This assumes the string "module-name" appears literally in import statements. In Java, the import is a package path (`com.company.modulename.service`), not the Gradle module name (`module-name`). In TypeScript, the import might be `@scope/package-name` or a path alias. In Go, it is a full module path. The grep will match almost nothing in practice.
- **Reality**: There is no universal mapping from build-system module names to import paths. Each language and build system has its own conventions. This check will produce near-zero true positives.

### A7: Claude Code's plugin API is stable and works as described

- **Confidence**: MEDIUM
- **Impact if wrong**: HIGH -- The plugin relies on specific hook behaviors: `additionalContext` JSON output from SessionStart, stdin JSON with tool input for PostToolUse, specific tool name matching (`Edit|MultiEdit|Write`). If Claude Code changes its plugin API, hook input format, or tool naming, the plugin breaks silently.
- **Reality**: Claude Code is pre-1.0 and the plugin system is new. API changes are expected. The plugin has no version pinning or compatibility checks.

### A8: Users maintain `docs/architecture.md` as a living document

- **Confidence**: LOW
- **Impact if wrong**: MEDIUM -- The entire system assumes the architecture document is the source of truth. If users generate it once and never update it, the plugin will enforce stale rules. The stop hook flags staleness after 7 days, but this is advisory -- users will ignore it after seeing it three times.
- **Reality**: Documentation maintenance is one of the hardest habits to sustain. This plugin does not auto-update the architecture document; it only nags.

### A9: ADD methodology will gain significant adoption

- **Confidence**: LOW
- **Impact if wrong**: MEDIUM -- The plugin is described as "designed as a companion to ADD." The maturity dial, knowledge cascade integration, retro-phase drift detection, and agent team integration all assume ADD adoption. If ADD remains niche, these features are dead code that adds complexity for standalone users.
- **Reality**: ADD is a new methodology from a single author. The development methodology space is crowded and fragmented.

### A10: PostToolUse hooks can run after every edit without degrading the user experience

- **Confidence**: MEDIUM
- **Impact if wrong**: HIGH -- The hook reads stdin, parses JSON, walks the directory tree, reads and parses config files, and greps source files on every single edit. If this takes more than 200ms, users will feel the latency. If it takes more than 1 second, it becomes actively annoying.
- **Reality**: Shell script startup, file I/O, and multiple grep invocations will regularly exceed 200ms, especially on large projects or network-mounted filesystems.

### A11: `set -euo pipefail` combined with liberal use of grep will not cause spurious exits

- **Confidence**: LOW
- **Impact if wrong**: HIGH -- `grep` returns exit code 1 when it finds no matches. With `set -e`, any grep that finds nothing will crash the script unless wrapped in `|| true` or similar. The scripts do this inconsistently. For example, in `post-edit-validate.sh`, the `FORBIDDEN` extraction pipeline has no `|| true` guard, so if a module has no boundary rules, grep returns 1 and the script exits before reaching subsequent checks.
- **Reality**: `set -e` with grep is one of the most common sources of subtle bugs in bash scripts. The scripts will crash silently on projects that do not perfectly match expected patterns.

### A12: JSON can be reliably constructed and parsed with echo/sed/grep

- **Confidence**: LOW
- **Impact if wrong**: HIGH -- `session-start.sh` constructs JSON by escaping double quotes with sed and replacing newlines. If the architecture document contains backslashes, single quotes, dollar signs, backticks, or any character that is special in shell or JSON, the output will be malformed JSON. Claude Code will either reject it or misinterpret it.
- **Reality**: Constructing valid JSON in bash without jq is a well-known minefield. The current approach will break on any non-trivial architecture document content.

---

## 2. Failure Modes

### FM-01: Complete failure on macOS due to GNU-specific flags

- **Likelihood**: CERTAIN (on macOS)
- **Severity**: CRITICAL
- **Detection**: Immediate -- hooks crash on first run
- **Mitigation**: Detect platform and use appropriate flags, or switch to portable alternatives (`perl -e` for regex, `python3 -c` for dates)

### FM-02: Malformed JSON output from session-start.sh

- **Likelihood**: HIGH
- **Severity**: HIGH -- Claude receives garbled context or no context at all
- **Detection**: Difficult -- the user sees no error, Claude just operates without architecture context
- **Mitigation**: Use a proper JSON construction method. If no jq, use `python3 -c 'import json; ...'` which is available on virtually all developer machines.

### FM-03: Silent false negatives in boundary checking

- **Likelihood**: HIGH
- **Severity**: HIGH -- Users believe boundaries are being enforced when they are not
- **Detection**: Only discovered when an architectural violation ships to production
- **Mitigation**: The import-to-module matching logic needs language-specific resolvers, not a naive string grep.

### FM-04: Script crash due to unguarded grep in set -e context

- **Likelihood**: HIGH
- **Severity**: MEDIUM -- Hook fails silently (exit 0 not reached, but exit 1 may be swallowed by Claude Code)
- **Detection**: Intermittent failures that depend on project structure; hard to reproduce
- **Mitigation**: Audit every grep call and ensure `|| true` or `|| echo ""` is appended where zero matches is a valid state.

### FM-05: scan-modules.sh produces invalid JSON

- **Likelihood**: HIGH
- **Severity**: HIGH -- Corrupts `.arch-aware/config.json`, cascading failures in all hooks
- **Detection**: Subsequent hook runs may crash or produce wrong results
- **Mitigation**: The `sed 's/[^,]*/"&"/g'` approach to quoting array elements will produce `""` for empty strings and `""""` for strings already containing quotes. Use a real JSON emitter.

### FM-06: False positives on shared contract modification

- **Likelihood**: MEDIUM
- **Severity**: MEDIUM -- Alert fatigue leads users to ignore all warnings
- **Detection**: Users report excessive warnings on routine edits
- **Mitigation**: The regex `public\s+interface|export\s+type` is too broad. A private helper interface in a shared module will trigger the warning. Check visibility modifiers more carefully, or compare against a baseline.

### FM-07: Module detection fails for nested or unusual directory structures

- **Likelihood**: MEDIUM
- **Severity**: MEDIUM -- File edits in undetected modules are silently skipped
- **Detection**: Users notice that some modules never trigger validation
- **Mitigation**: The directory-walk strategy assumes the nearest build file determines the module. This fails for projects with build files at non-standard depths or with multiple build systems.

### FM-08: head -80 truncation removes critical architecture information

- **Likelihood**: HIGH
- **Severity**: HIGH -- Claude makes decisions based on incomplete architecture context
- **Detection**: Claude produces architecturally incorrect code while appearing to be architecture-aware
- **Mitigation**: Use a structured summary format that fits in 80 lines, or dynamically determine the right amount of context based on document structure.

### FM-09: Circular dependency detection produces false positives

- **Likelihood**: MEDIUM
- **Severity**: HIGH -- Blocks correct work at beta/GA maturity
- **Detection**: Users escalate when they cannot make a valid edit
- **Mitigation**: The check looks for "imports from modules that depend on this module" but the dependency graph in config.json may be stale or incomplete. A module can legitimately have bidirectional relationships through interfaces/abstractions.

### FM-10: Config.json becomes corrupted or inconsistent with actual project structure

- **Likelihood**: MEDIUM
- **Severity**: HIGH -- All enforcement is based on wrong data
- **Detection**: Drift detection would catch this, but drift detection is manual in POC/Alpha maturity
- **Mitigation**: Add a config validation step to session-start.sh that checks basic consistency (do listed modules still exist as directories?).

### FM-11: Race condition when multiple Claude sessions edit the same project

- **Likelihood**: LOW
- **Severity**: MEDIUM -- Concurrent sessions may overwrite each other's learnings or produce conflicting validation results
- **Detection**: Corrupted learnings.md or config.json
- **Mitigation**: Use file locking or append-only writes for shared state files.

### FM-12: npm workspace glob resolution fails in shell

- **Likelihood**: HIGH
- **Severity**: MEDIUM -- npm/pnpm projects get incomplete module scans
- **Detection**: Missing modules in architecture map
- **Mitigation**: `scan_npm()` uses `for DIR in $PATTERN` to resolve globs, which relies on bash glob expansion. Patterns like `packages/*` will work, but `packages/**` or `@scope/*` will not. The node fallback only prints patterns, it does not resolve them to directories.

### FM-13: Stop hook runs on every Claude response, not just session end

- **Likelihood**: MEDIUM (depends on Claude Code's hook semantics)
- **Severity**: LOW -- Unnecessary file stat operations on every response
- **Detection**: Performance profiling
- **Mitigation**: Clarify the Stop hook contract. If it fires per-response, add a debounce mechanism.

### FM-14: Architecture document template is too generic to be useful

- **Likelihood**: MEDIUM
- **Severity**: MEDIUM -- Users get a boilerplate document that does not capture their actual architecture
- **Detection**: Users manually rewrite the generated document, negating the tool's value
- **Mitigation**: Make the interview phase more thorough and the template more adaptive to project type.

### FM-15: Plugin silently does nothing when config files have syntax errors

- **Likelihood**: MEDIUM
- **Severity**: MEDIUM -- A hand-edited config.json with a missing comma disables all validation
- **Detection**: Users do not realize validation stopped
- **Mitigation**: Add config validation with clear error messages on session start.

### FM-16: `BANNED_MODULE` variable used unquoted in grep pattern

- **Likelihood**: MEDIUM
- **Severity**: HIGH -- If a module name contains regex metacharacters (e.g., `core+utils`, `module.v2`), the grep pattern breaks or matches unintended strings
- **Detection**: Incorrect boundary violations or script crashes
- **Mitigation**: Quote and escape the variable, or use `grep -F` for fixed-string matching.

---

## 3. Security Analysis

### 3.1 Shell Injection via Config Values

The plugin reads values from JSON config files using `grep -oP` and interpolates them directly into subsequent shell commands and grep patterns. This is a textbook shell injection vector.

**Attack path**: A malicious or carelessly edited `.arch-aware/config.json` containing a module name like `shared"; rm -rf /; echo "` would be interpolated into:
```bash
grep -n "import.*shared"; rm -rf /; echo "" "$FILE_PATH"
```

This is not just theoretical. The `BANNED_MODULE` loop in `post-edit-validate.sh` iterates over values extracted from config JSON and passes them unsanitized to grep. Similarly, `DEPENDENTS` values are used in grep patterns.

**Severity**: HIGH. While the config file is typically self-generated, it is also hand-editable, and the plugin encourages users to customize boundary rules.

**Mitigation**: All config-derived values must be sanitized before use in shell commands. Use `grep -F` (fixed string) instead of regex matching where possible. Validate config values against a whitelist pattern (alphanumeric, hyphens, underscores only).

### 3.2 Stdin JSON Parsing Without Validation

`post-edit-validate.sh` reads tool input from stdin with `INPUT=$(cat)` and extracts file paths with `grep -oP`. There is no validation that the input is well-formed JSON or that the extracted file path is within the project directory.

**Attack path**: If a tool provides a file path like `/etc/passwd` or `../../sensitive-repo/secrets.yaml`, the hook will happily grep through it, potentially leaking content into Claude's context through violation messages.

**Severity**: MEDIUM. The file path comes from Claude Code's own tool output, which limits the practical attack surface. However, path traversal should still be guarded.

**Mitigation**: Validate that `FILE_PATH` is relative and within the project root. Reject absolute paths and paths containing `..`.

### 3.3 Information Leakage into Claude's Context

The session-start hook injects architecture information into every Claude session. This includes:
- Module names and their relationships
- Boundary rules (which reveal architectural constraints and, implicitly, security boundaries)
- Critical paths (which reveal the most sensitive parts of the system)
- Shared contract locations (which reveal where the highest-value targets are)

If Claude's context is ever logged, cached, or accessible to third parties, this constitutes a map of the application's attack surface.

**Severity**: LOW-MEDIUM. Claude Code sessions are typically private, but the plugin should document what information it injects and allow users to control the level of detail.

**Mitigation**: Allow users to configure what is injected (module names only vs. full boundary rules). Add a `contextLevel: minimal | standard | full` setting.

### 3.4 Arbitrary File Read via Post-Edit Hook

The hook reads the content of any source file matched by the file extension filter. If a user edits a file outside the project (possible with absolute paths), the hook will read and grep through it. The violation output, which includes file content snippets (`$FOUND` includes matched lines), is returned to Claude.

**Severity**: LOW. The extension filter limits the scope, and Claude Code typically operates within the project directory. But the lack of path validation means the hook trusts its input completely.

### 3.5 Supply Chain: Plugin Installation and Updates

The plugin is installed via `claude plugin install arch-aware`. There is no:
- Signature verification
- Integrity checking
- Version pinning
- Changelog review before update

A compromised plugin registry or a typosquatted plugin name could deliver malicious hooks that execute shell commands on every file edit.

**Severity**: MEDIUM. This is a Claude Code platform concern, not specific to arch-aware, but arch-aware's use of shell hooks with `cat` on stdin and arbitrary file reads amplifies the impact of a supply chain compromise.

**Mitigation**: Document the plugin's expected behavior. Encourage users to review hook scripts before installation. Support `--plugin-dir` for local-only installation.

### 3.6 No Sandboxing of Hook Scripts

Hook scripts run with the full permissions of the user running Claude Code. There is no capability restriction. A PostToolUse hook that fires on every edit has persistent, unsandboxed access to the entire filesystem with the user's permissions.

**Severity**: MEDIUM. This is inherent to the plugin model, but arch-aware's hooks are more active than most (they read files, parse configs, and produce output on every edit). A bug or compromise in these scripts has a large blast radius.

---

## 4. Performance Traps

### 4.1 PostToolUse Hook Latency Budget

The post-edit-validate hook performs the following I/O operations on every file edit:
1. Read stdin (`cat`)
2. Check file extension (string match -- fast)
3. `stat` on `.arch-aware/config.json`
4. `grep -oP` on `.add/config.json` to read maturity
5. Directory walk loop: multiple `stat` calls checking for build files at each level
6. `grep -A1` on config.json for boundary rules
7. `grep -oP` to extract forbidden modules
8. For each forbidden module: `grep -n` on the edited source file
9. `grep -B1` on config.json for dependents
10. For each dependent: `grep -l` on the edited source file
11. `grep -oP` for shared modules list
12. `grep -qP` on the source file for contract patterns

That is a minimum of 8-10 process spawns (grep, stat, dirname) per edit, and potentially 20+ for projects with many boundary rules. On a warm filesystem cache, this takes 100-300ms. On a cold cache or network filesystem, 500ms-2s.

**At scale**: A project with 50 modules and 30 boundary rules could require 60+ grep invocations per edit. This will take 1-3 seconds, which is noticeable and irritating.

**Mitigation**: Cache the config parse results in a temporary file at session start. Reduce per-edit work to a single grep of the source file against a pre-compiled pattern file.

### 4.2 scan-modules.sh on Large Monorepos

The scanner spawns subprocesses for each module to detect dependencies. For Gradle, it reads each module's `build.gradle(.kts)` separately. For npm, it resolves globs and reads each `package.json`.

**At scale**: A monorepo with 200 modules will require 200+ file reads and grep invocations. The JSON construction via `paste -sd ','` and sed will become fragile with large output.

**Expected time**: 5-15 seconds for 200 modules. Acceptable for an explicit scan command, but the scan must never be triggered implicitly during a session-start hook.

### 4.3 Session Start Context Injection

`session-start.sh` reads up to 4 files and constructs a JSON string. This is fast (under 100ms), but the output size matters. If the architecture document is large, even 80 lines of context consumes Claude's context window budget on every session. For users who start many short sessions, this is wasted context.

**Mitigation**: Make the context injection adaptive. For short sessions (quick questions), inject minimal context. For coding sessions, inject full context.

### 4.4 Stop Hook on Every Response

If the Stop hook fires per-response rather than per-session, it performs file stat operations and date calculations repeatedly. This is low-cost individually but adds up over a long session with many responses.

### 4.5 Grep Through Source Files Without Index

Every boundary check greps through the actual source file. There is no index, no cache, no incremental analysis. If the file is large (10K+ lines), the grep takes measurably longer. If boundary rules reference many modules, the file is re-read for each check.

**Mitigation**: Read the file once into a variable, then use bash string matching or a single grep with alternation pattern.

---

## 5. Edge Cases

### EC-01: Gradle composite builds (`includeBuild`)

Gradle composite builds use `includeBuild` instead of `include`. The scanner only looks for `include` directives. Composite builds -- which are increasingly common for separating build logic or sharing between projects -- will produce an empty module list.

### EC-02: Maven multi-module with parent POM in subdirectory

The scanner assumes `pom.xml` is in the project root. Projects that use a `parent/pom.xml` or a non-root aggregator POM will not be detected as Maven projects at all.

### EC-03: Symlinked module directories

The directory walk in `post-edit-validate.sh` uses `dirname` to walk up. If the file path goes through a symlink, the walk may exit the project root or find a build file in an unexpected location. The `basename` used for module detection will return the symlink name, not the target directory name, which may not match the module name in config.json.

### EC-04: Git submodules with their own build systems

A project with git submodules will have build files at multiple levels. The module scanner may detect the submodule's internal modules as part of the parent project. The boundary rules will reference modules that exist in a different repository's namespace.

### EC-05: Mixed build systems (Gradle root with npm frontend)

`detect_project_type()` returns a single type. A project with `settings.gradle.kts` at the root and a `packages/frontend/package.json` with npm workspaces will be classified as "gradle" only. The frontend modules will be invisible to the scanner.

### EC-06: Module names containing special characters

Module names like `@scope/package-name`, `module.v2`, `core+extensions`, or modules with spaces in directory names will break the grep-based matching and the unquoted variable interpolation throughout the scripts.

### EC-07: Monorepo with no root build file

Some monorepos (especially with Nx or Turbo) have individual project build files but no root-level settings file. The scanner falls back to "nx" or "turbo" detection but has no scanner implementation for these types, outputting only `"detection not implemented for nx"`.

### EC-08: Windows paths (backslashes, drive letters)

If Claude Code ever runs on Windows (via WSL or native), file paths will use backslashes or mixed separators. Every path operation in the scripts assumes Unix forward slashes. The extension matching `case` statement will fail on `C:\project\file.java`.

### EC-09: File paths with spaces or unicode characters

The scripts use unquoted variables in many places (`$FILE_PATH`, `$DIR`, `$MODULE_DIR`). A file path containing spaces will be split by the shell into multiple arguments, breaking every command that uses it.

### EC-10: Empty or newly created project

Running `/arch-aware:init` on a new project with zero modules produces an empty module list. The generated config.json will have `"modules": []` and no boundary rules. All subsequent hooks will skip silently, providing no value. The user sees an empty architecture document and concludes the tool is broken.

### EC-11: Build file uses dynamic module inclusion

Gradle settings files often compute module lists programmatically:
```kotlin
rootDir.listFiles()?.filter { it.isDirectory && File(it, "build.gradle.kts").exists() }?.forEach { include(":${it.name}") }
```
No amount of grep will parse this. The scanner will find zero modules.

### EC-12: Polyglot project with multiple source languages

The file extension filter in `post-edit-validate.sh` covers common languages, but a project mixing Scala (`.scala`), Clojure (`.clj`), C++ (`.cpp`, `.hpp`), or Swift (`.swift`) will have those files silently excluded from validation.

---

## 6. Adoption Risks

### AR-01: Configuration Fatigue

The initialization requires an interactive interview (3-5 questions), produces two new files and a new directory, and expects the user to maintain the architecture document going forward. This is a significant upfront cost for uncertain benefit. Users who are already overloaded with configuration (`.eslintrc`, `tsconfig.json`, `docker-compose.yml`, CI configs) will resist adding another layer.

### AR-02: False Positive Rate Will Drive Abandonment

Based on the analysis in FM-03, FM-06, and FM-09, the plugin will produce a mix of:
- False positives (flagging correct code as violations)
- False negatives (missing real violations)
- Irrelevant warnings (shared contract warnings on internal interfaces)

Any false positive rate above 10% will cause users to ignore all warnings. The grep-based import matching virtually guarantees a high false positive rate for non-trivial projects.

### AR-03: "Works on my machine" as Default State

The macOS incompatibility (A3, A4) means the plugin literally does not work on a major platform. Even after fixing that, differences in grep versions, shell behavior, and filesystem semantics will produce different results on different machines. A team where some members get warnings and others do not will lose trust in the tool.

### AR-04: No Escape Hatch for Power Users

When the plugin blocks a valid change at beta/GA maturity, there is no way to override it for a single edit. There is no `--skip-arch-check` flag, no inline `// arch-aware:ignore` comment, no per-file or per-rule disable. Users will uninstall the plugin entirely rather than be blocked.

### AR-05: Competing with Language-Native Tools

Java projects already have ArchUnit. TypeScript projects have ESLint with import rules. Go has `go vet` and linting. Rust has module visibility built into the language. These tools are precise, fast, integrated into CI, and understood by the team. arch-aware offers a less precise version of what these tools already do, plus the overhead of maintaining an architecture document.

### AR-06: ADD Coupling Limits the Addressable Market

The plugin's README, CLAUDE.md, and documentation lead with ADD integration. Users who do not use ADD must read past the ADD-specific content to understand what the tool does standalone. The maturity dial, knowledge cascade, and retro-phase integration are meaningless to standalone users. This framing makes the standalone experience feel like a second-class citizen.

### AR-07: No Metrics or Feedback Loop

There is no way to measure whether the plugin is providing value. No count of violations caught, no false positive tracking, no user satisfaction signal. Without data, the plugin cannot improve and users cannot justify keeping it installed.

### AR-08: Silent Degradation is Worse Than Loud Failure

The scripts exit 0 on almost every error path. If the config is missing, exit 0. If the module cannot be determined, exit 0. If grep fails, exit 0. The user never learns that validation is not actually running. They believe they have architecture enforcement when they have an empty shell.

---

## 7. The Worst Day

### Scenario 1: Bad Advice Leads to Architectural Damage

A team uses arch-aware on a Spring Boot project with 12 Gradle modules. The architecture document was generated three months ago. Since then, the team extracted a `notifications` module from `core` and updated the Gradle settings, but nobody ran `/arch-aware:scan`.

A developer asks Claude to add email notification support to the order-processing workflow. The session-start hook injects the stale architecture context, which shows `notifications` as part of `core`. Claude, following the injected architecture, imports notification classes from `core` instead of the new `notifications` module. The PostToolUse hook does not flag this because the boundary rules in config.json are also stale -- they still list `core` as a valid dependency for `order-processing`.

The code compiles (the classes still exist in `core` as deprecated wrappers). It ships. Three sprints later, when the team finally removes the deprecated wrappers from `core`, the order-processing module breaks in production. The team traces the bad import back to the AI-assisted change and discovers that arch-aware was actively steering Claude toward the wrong module. Trust in both Claude and arch-aware is destroyed.

**Root cause**: The plugin enforces stale state as truth. The 7-day staleness warning in the stop hook is advisory and easily dismissed. There is no mechanism to detect that the architecture document contradicts the actual build configuration.

### Scenario 2: Blocking Correct Work Under Deadline

A senior developer is working under a production incident at 2 AM. The fix requires adding a temporary direct dependency from the `api` module to the `batch` module -- a boundary violation, but the correct emergency fix. The project is at GA maturity.

The PostToolUse hook fires and outputs: "Architecture violations detected (enforcement active at ga maturity): BOUNDARY VIOLATION in api: imports from 'batch' (forbidden). Review and fix before proceeding."

Claude, following the `architecture-compliance` rule at GA maturity, refuses to proceed with the violation. The developer does not know how to bypass the rule. There is no override mechanism. They try editing the config.json to remove the boundary rule, but the config format is undocumented and they introduce a JSON syntax error, which silently disables all validation (FM-15) -- but also breaks the session-start hook, so Claude now has no architecture context at all.

The developer spends 20 minutes fighting the tool instead of fixing the production incident. They uninstall the plugin, fix the incident, and never reinstall it. They also tell their team not to use it.

**Root cause**: No escape hatch. No graduated override mechanism. GA maturity is all-or-nothing. The plugin optimizes for preventing architectural drift in normal development but has no concept of emergency overrides.

### Scenario 3: False Sense of Security Masks Real Violations

A team adopts arch-aware for their TypeScript monorepo with 8 npm workspace packages. The plugin initializes correctly and the architecture document looks good. The team moves to Beta maturity, believing architecture violations will now be caught.

Over the next month, developers make several changes that introduce architectural violations:
- They use dynamic `import()` expressions that the grep-based checker cannot detect
- They add barrel re-exports in `index.ts` files that create transitive dependencies invisible to the string matcher
- They import types using `import type` which the plugin flags as boundary violations (false positives), leading the team to mentally downgrade all warnings
- A developer adds a path alias in `tsconfig.json` that maps `@shared/*` to the shared package; imports via this alias are invisible to the grep checking for the package name

The team believes they have architectural guardrails. In reality, the plugin catches approximately 15% of actual violations (the ones that happen to use literal package names in import paths) while generating noise on type imports. At the quarterly architecture review, the team discovers 23 undocumented cross-package dependencies that were introduced under arch-aware's watch.

**Root cause**: Grep-based import analysis is fundamentally inadequate for modern JavaScript/TypeScript projects. The plugin provides a security theater that is worse than having no tool, because it displaces the manual vigilance that would otherwise catch these issues.

---

## 8. Recommended Mitigations

Ranked by priority (impact multiplied by feasibility).

### M-01: Fix macOS Compatibility (CRITICAL, Priority 1)

Replace all GNU-specific constructs immediately:
- Replace `grep -oP 'pattern'` with a portable alternative. Options:
  - `perl -nle 'print $1 if /pattern/'` (Perl is available on macOS and all Linux distributions)
  - `sed -n 's/.*pattern.*/\1/p'` (where the pattern is simple enough)
- Replace `stat -c %Y` with a function that detects the platform: `stat -f %m` on macOS, `stat -c %Y` on Linux.
- Replace `date -d "$string"` with `date -j -f "%Y-%m-%d" "$string"` on macOS, or use `perl -e` / `python3 -c` for portable date parsing.

This is the single highest-priority fix. Without it, the plugin does not function for a large segment of the target audience.

### M-02: Use a Real JSON Parser (CRITICAL, Priority 2)

Replace all `grep -oP` JSON parsing with one of:
- `python3 -c 'import json, sys; ...'` -- available on virtually every developer machine
- `jq` with a graceful fallback if not installed
- A bundled lightweight JSON parser script (e.g., a 50-line Python script in `scripts/json-get.py`)

Constructing JSON output with `echo` and `sed` must also be replaced. Use `python3 -c 'import json; print(json.dumps({"additionalContext": open("file").read()[:4000]}))'` or similar.

### M-03: Add an Override / Escape Hatch (HIGH, Priority 3)

Implement a bypass mechanism for when the plugin blocks valid work:
- Support `// arch-aware:ignore` comments in source files to suppress specific checks on specific lines
- Add a `--no-arch-check` flag or environment variable (`ARCH_AWARE_SKIP=1`) for emergency situations
- Add a `suppressions` section in config.json for known, accepted violations with a reason field
- Log all bypasses so they can be reviewed later

### M-04: Fix Import-to-Module Matching (HIGH, Priority 4)

The current `grep "import.*${BANNED_MODULE}"` approach is nearly useless. Replace with language-specific matchers:
- **Java/Kotlin**: Map module names to package prefixes using the actual package structure or a config mapping
- **TypeScript/JavaScript**: Map module names to package names in `package.json` and check for those package names in import statements
- **Go**: Map module names to Go module paths from `go.mod`
- **Rust**: Map module names to crate names from `Cargo.toml`

Store these mappings in config.json during the scan phase. Even an imperfect language-specific matcher is orders of magnitude better than a string grep.

### M-05: Make Context Injection Smarter (HIGH, Priority 5)

Replace `head -80` with a structured extraction:
- Parse the architecture document for sections: module inventory, dependency graph, boundary rules, critical paths
- Inject a compact summary that always fits in a budget (e.g., 2000 characters)
- If the document is too large, prioritize boundary rules and critical paths (the actionable parts) over descriptive prose
- Allow configuration of the context budget in config.json

### M-06: Add Config Validation (MEDIUM, Priority 6)

At session start and before any enforcement:
- Validate that config.json is well-formed JSON
- Validate that listed modules still exist as directories
- Validate that boundary rules reference modules that exist in the modules list
- If validation fails, emit a clear warning and fall back to advisory mode

### M-07: Add a Health Check Command (MEDIUM, Priority 7)

Add `/arch-aware:health` that reports:
- Platform compatibility (are all shell commands available?)
- Config validity (is config.json well-formed? are modules still present?)
- Staleness (how old is the architecture document? how many modules have changed?)
- Coverage (how many source files are in validated modules vs. undetected locations?)
- False positive estimate (how many warnings were generated vs. suppressed in recent sessions?)

### M-08: Handle Mixed Build Systems (MEDIUM, Priority 8)

Change `detect_project_type()` to return a list of build systems, not a single one. Scan each build system independently and merge the results. A project with Gradle backend and npm frontend should have all modules in the architecture map.

### M-09: Add Telemetry for False Positive Tracking (LOW, Priority 9)

Track (locally, never transmitted) a count of:
- Violations flagged
- Violations that were followed by an edit reverting the flagged code (true positive signal)
- Violations that were followed by continued edits in the same file (possible false positive signal)

Use this data in `/arch-aware:health` to estimate the false positive rate and suggest config adjustments.

### M-10: Decouple from ADD in Documentation and Defaults (LOW, Priority 10)

Restructure the README to lead with standalone value. Move ADD integration to a dedicated section. Ensure that:
- The default maturity without ADD is clearly documented
- No ADD-specific terminology appears in standalone mode output
- The plugin never references `.add/` files unless ADD is actually detected

This widens the addressable market without removing ADD integration for those who want it.

---

## Summary

The arch-aware concept addresses a real problem: AI coding agents lack architectural context. The hook-based approach of injecting context at session start and validating on every edit is architecturally sound.

However, the implementation has three fatal flaws that must be fixed before any release:

1. **It does not work on macOS** due to GNU-specific shell commands.
2. **It constructs and parses JSON with grep/sed/echo**, which will produce malformed output on any non-trivial input.
3. **Its core value proposition -- boundary enforcement -- relies on grep matching module names in import statements**, which does not work for any real programming language's import syntax.

Beyond these, the plugin has a significant risk of creating a false sense of security. Users who install it and see it producing output will believe their architecture is being enforced, when in reality the checks are too shallow to catch most violations. This is worse than having no tool at all, because it displaces the human vigilance that would otherwise exist.

The mitigations are tractable. Fixing macOS compatibility and JSON handling are straightforward engineering work. Fixing import matching requires more effort but has well-known solutions per language. The plugin should not ship until at least M-01 through M-04 are addressed.

---

## Cross-Review: Red Team Reviews Systems Engineer

### System Design Decisions That Create the Biggest Attack Surface

The Systems Engineer's analysis documents the architecture clearly but underestimates how certain design choices compound into exploitable surface area. Three decisions stand out as especially dangerous.

First, the "never block, always degrade" error philosophy (Section 8.1) is the single most dangerous architectural decision in the entire system. The Systems Engineer correctly identifies it but frames it as a reasonable tradeoff. From an adversarial perspective, silent degradation is the attacker's best friend. Every `exit 0` on failure is a place where the system lies to the user. When post-edit-validate.sh encounters a parse error and exits 0, the user believes enforcement is active. The Systems Engineer's own graceful degradation table (Section 8.3) shows that removing config.json causes "all hooks skip silently" -- meaning a single file deletion disables the entire security posture without any visible indication. An attacker who gains write access to `.arch-aware/` can neutralize all enforcement by corrupting one JSON file, and no human will notice.

Second, the four-layer configuration model (Section 5.1) with implicit precedence creates a priority inversion attack. The Systems Engineer documents that `.add/config.json` overrides the hardcoded maturity default. Since `.add/` is a separate system's directory, a compromise of the ADD toolchain can downgrade maturity from GA to POC, silently reducing all enforcement from "strict" to "informational." The Systems Engineer notes this dependency but does not flag it as a trust boundary violation -- arch-aware trusts an external system to dictate its enforcement level.

Third, the hook path resolution using `$(dirname "$0")` (Section 7.2) is a fragile mechanism that the Systems Engineer correctly flags as dependent on Claude Code's loader behavior. What the analysis misses is that this is also a symlink attack vector: if an attacker can control where the plugin directory symlinks resolve to, they can substitute malicious hook scripts that execute with full user permissions on every edit.

### Gaps in Error Handling Robustness

The Systems Engineer's error handling tables (Section 8.2) are thorough in cataloging what happens when files are missing, but they overlook three critical gaps.

The `set -euo pipefail` interaction with grep pipelines is acknowledged in Section 8.2 under scan-modules.sh but not systematically analyzed across all hooks. The Systems Engineer notes that "grep | sort | while read pipelines may fail if grep finds nothing" but does not trace this through post-edit-validate.sh, where the same pattern occurs in the boundary rule extraction. My analysis (A11) found this to be a pervasive issue, and the Systems Engineer's per-component tables mark several grep failures as "silent skip -- correct" when they are actually "silent skip -- masking a bug."

The JSON escaping analysis (Section 10.2) identifies that `sed 's/"/\\"/g'` is incomplete but stops at listing the unhandled characters. The real gap is that `echo -e` is used before the sed, which means the architecture document content is interpreted for escape sequences before it is escaped for JSON. This is not just an escaping gap -- it is a data corruption pipeline where `\t`, `\n`, `\r`, and `\0` in the source document are silently transformed into control characters.

The error handling tables also miss the case where config.json is syntactically valid JSON but semantically invalid -- for example, a boundaryRules array where a "from" field references a module not in the "modules" list. The hooks will silently produce no matches for the nonexistent module, and the user gets zero enforcement for rules they believe are active.

### Security Model Coverage Against Identified Threats

The Systems Engineer's security model (Section 10) addresses injection risks at a surface level but misses the systemic threats I identified. The analysis correctly identifies shell injection via BANNED_MODULE and template injection via module names, but rates both as "Low" risk because they require filesystem write access. This risk assessment is flawed: in a multi-developer team (the primary use case for architectural enforcement), every team member has filesystem write access. A disgruntled developer can name a Gradle module to inject prompt instructions into every colleague's Claude session -- this is not a theoretical attack requiring privilege escalation, it is a social engineering attack within the normal trust model.

The security model entirely omits supply chain risk. There is no discussion of plugin integrity verification, update authentication, or typosquatting defense. The Systems Engineer documents that hooks run with full user permissions (Section 10.1) but does not connect this to the supply chain threat: a compromised plugin update delivers malicious hooks that execute on every file edit with no sandboxing.

The path traversal issue is documented (Section 10.3) but the mitigation -- "stop ascending when reaching .git/" -- is insufficient. The directory walk bounds check should validate that FILE_PATH starts with the project root, not just that the walk stops at some ancestor. A crafted file path of `../sibling-project/src/Main.java` would pass the .git boundary check if sibling-project also has a .git directory.

### Performance Considerations That Underestimate Real-World Load

The Systems Engineer's latency profiles (Section 9.1) are optimistic in two ways. The "~30-80ms typical" estimate for post-edit-validate.sh assumes warm filesystem cache and SSD storage. In practice, developers working on Docker-mounted volumes (common for containerized development environments), network filesystems, or encrypted drives will see 3-5x these numbers. The 200ms budget becomes 400-1000ms per edit, which is the threshold where users perceive the tool as "slow."

The scan-modules.sh scaling table (Section 9.2) estimates 10-30 seconds for 100+ modules. This ignores the reality that monorepo builds often have complex dependency graphs where the grep-based dependency extraction produces incorrect results that cascade into longer processing times (retries, malformed JSON construction, sed operating on unexpected input). The "Likely unusable" note for 500+ modules is correct but should be the headline finding, not a footnote -- many of the organizations that most need architectural enforcement operate at this scale.

The cumulative overhead analysis (Section 9.3) calculates 5 seconds for 100 edits but does not account for the bash process spawn overhead on macOS, which is measurably slower than Linux due to code signing verification. On macOS (the primary development platform), each bash spawn costs 15-25ms rather than the assumed 10ms, pushing cumulative overhead toward 8-10 seconds for heavy refactoring sessions.

### Five System Changes to Eliminate Top Risks

To eliminate the five most critical risks from my analysis, I recommend these system-level changes, mapped to the Systems Engineer's architecture.

**Risk 1 (macOS incompatibility)**: Replace the entire shell scripting layer with a single Python script that handles all hook logic. Python 3 is present on every macOS and Linux developer machine. This eliminates grep -oP, stat -c, date -d, and JSON-via-sed in one change. The Systems Engineer's component architecture (Section 1.1) shows 3 hook scripts and 1 utility script -- consolidating to one Python entry point with subcommands simplifies the dependency graph dramatically.

**Risk 2 (false sense of security from grep-based import matching)**: Add a language-aware import resolver as a required component in the Active Analysis Subsystem. The Systems Engineer's scan pipeline (Section 2.3) already has the right structure -- scan-modules.sh just needs to also emit a module-to-import-path mapping. Store this mapping in config.json and use it in post-edit-validate.sh instead of raw module name matching.

**Risk 3 (silent degradation masking failures)**: Replace the "never block, always degrade" philosophy with "degrade visibly." Every hook should emit a health status line in its output: either "arch-aware: active, N rules enforced" or "arch-aware: degraded, reason: [config missing | parse error | platform unsupported]." This single change converts every silent failure into a visible one without blocking the user's workflow.

**Risk 4 (stale state enforced as truth)**: Add a lightweight consistency check to session-start.sh that compares the module list in config.json against actual directories on disk. If more than 20% of modules are missing or new directories with build files exist, emit a prominent warning and downgrade enforcement to advisory mode regardless of maturity level. This prevents the "bad advice leads to architectural damage" worst-day scenario.

**Risk 5 (no escape hatch)**: Add an `ARCH_AWARE_BYPASS=reason` environment variable that disables enforcement for a single session, logged to `.arch-aware/bypass-log.json` with timestamp and reason. The Systems Engineer's configuration architecture (Section 5) has no override layer -- this adds one without changing the existing precedence model. The bypass log ensures accountability while preventing the "blocked under deadline" worst-day scenario.
