# Spec: Docker-Compose Microservices Support

**Version:** 0.1.0
**Created:** 2026-03-19
**PRD Reference:** docs/prd.md
**Analysis Reference:** Plan file (joyful-jumping-dahl.md) + peerson-test/infra analysis
**Status:** Draft

## 1. Overview

Add first-class support for docker-compose microservices architectures to the arch-aware plugin. Currently the plugin only detects Gradle, Maven, npm/pnpm, and Cargo build systems. Docker-compose projects — where services ARE the modules and boundaries are enforced via HTTP calls rather than source-level imports — are completely invisible. This feature adds a docker-compose scanner, HTTP-hostname boundary matching, multi-repo awareness, environment variable dependency extraction, and supporting changes across hooks, commands, skills, and documentation.

Validated against a real-world target: peerson-test/infra — a 16-service medical AI platform with 9 separate git repos, 5 languages (Java, TypeScript, Python, Lua, SQL), and service boundaries defined by docker-compose hostnames and API gateway routing.

### User Story

As a developer working on a docker-compose microservices project, I want arch-aware to detect my services as modules and catch cross-service boundary violations in real time, so that I don't introduce unauthorized service dependencies that bypass the intended architecture.

## 2. Acceptance Criteria

### Docker-Compose Scanner

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-001 | `detect_project_types()` in scan-modules.sh detects `docker-compose.yml`, `docker-compose.yaml`, and `compose.yml` and adds `"docker-compose"` to the project types array | Must |
| AC-002 | New `scan_docker_compose()` function parses compose file and outputs modules in the same JSON schema as other scanners: `{"name", "path", "deps", "importPatterns"}` | Must |
| AC-003 | Services with a `build:` section are treated as internal modules. The `name` is the service name, `path` is the build context directory (resolved relative to project root) | Must |
| AC-004 | Services WITHOUT a `build:` section (postgres, elasticsearch, redis) are marked as external: included in dependency graph but excluded from boundary enforcement. Use a new `"external": true` field in the module object | Must |
| AC-005 | `depends_on` relationships (both list and map-with-condition forms) are extracted as the `deps` array | Must |
| AC-006 | Environment variable values are scanned for references to other service hostnames (e.g., `RECOMMENDATION_API_URL=http://recommendation-service:8080`). These produce additional implicit dependencies in the `deps` array | Must |
| AC-007 | Import patterns for docker-compose services use HTTP hostname format: `{"http": "http://service-name:", "hostname": "service-name"}` instead of source-level package patterns | Must |
| AC-008 | Mixed build systems are supported: a project with both `docker-compose.yml` AND `settings.gradle.kts` outputs both `"docker-compose"` and `"gradle"` in projectTypes, with modules from both | Must |
| AC-009 | Build context paths that start with `../` (sibling repos) are supported. The module path is resolved relative to the project root. Modules are marked with `"source": "sibling-repo"` | Must |
| AC-010 | YAML parsing uses `python3 -c "import yaml"` as primary strategy. If PyYAML is not available, falls back to regex line-by-line extraction that handles: service names, build context paths, depends_on lists | Must |
| AC-011 | The regex fallback correctly parses both `depends_on:` as a list and as a map with conditions (`condition: service_healthy`) | Should |
| AC-012 | Commented-out services (lines starting with `#`) are excluded from the scan | Must |
| AC-013 | If `sync_repos.sh` exists in the project root, parse it for repo paths to discover additional sibling repos not in docker-compose | Should |

### HTTP-Hostname Boundary Matching

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-020 | `post-edit-validate.sh` extension filter accepts `.lua`, `.conf`, `.yaml`, `.yml` in addition to existing source file extensions | Must |
| AC-021 | When a module's `importPatterns` contains an `"http"` or `"hostname"` key, the validator switches to HTTP-hostname matching mode instead of import-statement matching | Must |
| AC-022 | In HTTP-hostname mode, the validator matches the hostname string anywhere in the line — not just on import/require/use statements. This catches `http://service:port` in HTTP client calls, `proxy_pass` in nginx configs, env var references, and string literals | Must |
| AC-023 | In HTTP-hostname mode, the service name itself (without `http://` prefix) is also matched to catch patterns like `proxy_pass recommendation-service:8080` and env var names containing the service name | Must |
| AC-024 | Import-statement mode (existing behavior for Gradle/Maven/npm/Cargo) is unchanged. Mode selection is automatic based on importPatterns keys | Must |
| AC-025 | Override mechanism (`arch-aware:allow`, `arch-aware:disable`, `ARCH_AWARE_SKIP`) works identically in both matching modes | Must |
| AC-026 | Deduplication works in HTTP-hostname mode (same file + same banned service not re-reported within session) | Must |

### Stop Check & Staleness

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-030 | `stop-check.sh` includes `docker-compose.yml`, `docker-compose.yaml`, and `compose.yml` in its build file watchlist | Must |

### Context Truncation

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-040 | When module count exceeds 10, session-start.sh truncates the module graph to show only internal services (those with `build:` context), omitting external services (postgres, redis, elasticsearch) | Should |
| AC-041 | Truncated graph includes a count: "... and N external services. See docs/architecture.md for full graph." | Should |
| AC-042 | Boundary rules section is NEVER truncated regardless of module count (most actionable content) | Must |

### Commands, Skills, Knowledge, README Updates

| ID | Criterion | Priority |
|----|-----------|----------|
| AC-050 | `commands/init.md` lists docker-compose as a detected build system with appropriate messaging: "Docker Compose detected. Services will be tracked as modules." | Must |
| AC-051 | `commands/scan.md` includes docker-compose in its detection priority list and scan protocol | Must |
| AC-052 | `skills/arch-scan/SKILL.md` includes docker-compose scanning instructions | Must |
| AC-053 | `skills/arch-guard/SKILL.md` notes that boundary checks examine HTTP hostnames for microservice architectures | Should |
| AC-054 | `skills/arch-drift/SKILL.md` includes docker-compose-specific drift detection (services added/removed from compose but not in config) | Should |
| AC-055 | `knowledge/global.md` includes a "Microservice Architecture" section alongside layered/hexagonal/feature-sliced patterns | Should |
| AC-056 | `README.md` adds Docker Compose to the Supported Build Systems table as "Supported" and updates "How It Works" section | Must |

## 3. User Test Cases

### TC-001: Docker-Compose Project Detection (peerson-test/infra)

**Precondition:** A project with `docker-compose.yml` containing 16 services, 9 with `build:` sections pointing to sibling repos
**Steps:**
1. Run `bash arch-aware/scripts/scan-modules.sh /path/to/peerson-test/infra/`
2. Observe JSON output
**Expected Result:** `projectTypes` contains `"docker-compose"`. `modules` array contains entries for all 9 build-context services (feed-ui, cms, recommendation-service, mcp-peerson-kb, mcp-web-search, mcp-s3, mcp-medhx, content-tagging, brainstorm). External services (postgres, elasticsearch, kibana) appear with `"external": true`. Each internal module has `importPatterns` with `"http"` and `"hostname"` keys.
**Maps to:** TBD

### TC-002: Dependency Extraction from depends_on and Environment Variables

**Precondition:** docker-compose.yml where `cms` has `depends_on: [postgres, recommendation-service]` and environment `RECOMMENDATION_API_URL=http://recommendation-service:8080/api/recommendations`
**Steps:**
1. Run scanner on the project
2. Inspect the `cms` module's `deps` array
**Expected Result:** `deps` includes `"postgres"`, `"recommendation-service"`. Also includes `"content-tagging"` (from `CONTENT_TAGGING_API_URL=http://content-tagging:8080`), `"ingestion-service"` (from `UPLOAD_API_URL`), and `"mcp-web-search"` (from `WEB_SEARCH_API_URL`).
**Maps to:** TBD

### TC-003: HTTP-Hostname Boundary Violation

**Precondition:** Plugin initialized on a docker-compose project. Boundary rule: `feed-ui` cannot import from `mcp-peerson-kb` (frontend should not directly call MCP servers — must go through recommendation-service)
**Steps:**
1. Edit a TypeScript file in feed-ui to add `fetch("http://mcp-peerson-kb:8080/api/search")`
2. Observe post-edit-validate hook output
**Expected Result:** `[WARN] BOUNDARY: feed-ui cannot import from mcp-peerson-kb` with file:line, rule reason, and fix suggestion.
**Maps to:** TBD

### TC-004: Lua/Nginx Config Boundary Validation

**Precondition:** Plugin initialized. Boundary rule exists for API gateway routing.
**Steps:**
1. Edit `nginx/conf.d/gateway.conf.template` to add a new `proxy_pass http://content-tagging:8080` route
2. Observe post-edit-validate hook output
**Expected Result:** If content-tagging is in a forbidden boundary for the gateway, a `[WARN]` is emitted. The `.lua` and `.conf` extensions are not filtered out.
**Maps to:** TBD

### TC-005: External Service Excluded from Enforcement

**Precondition:** Plugin initialized with docker-compose scanner. Postgres detected as external.
**Steps:**
1. Edit a Java file that references `jdbc:postgresql://postgres:5432/provider`
2. Observe post-edit-validate hook output
**Expected Result:** No boundary violation. External services are in the dependency graph but NOT enforced as boundary targets.
**Maps to:** TBD

### TC-006: Mixed Build System (Docker-Compose + Gradle)

**Precondition:** Project has both `docker-compose.yml` and `settings.gradle.kts`
**Steps:**
1. Run scanner
**Expected Result:** `projectTypes` contains both `"docker-compose"` and `"gradle"`. Modules from both systems appear in the modules array. Gradle modules use Java package import patterns; compose modules use HTTP hostname patterns.
**Maps to:** TBD

### TC-007: PyYAML Fallback

**Precondition:** `python3 -c "import yaml"` fails (PyYAML not installed)
**Steps:**
1. Run scanner on a docker-compose project
**Expected Result:** Scanner uses regex fallback. Service names, build contexts, and depends_on lists are correctly extracted. A warning is emitted: "PyYAML not available, using fallback parser. Install PyYAML for full YAML support."
**Maps to:** TBD

### TC-008: Sibling Repo Module Path Resolution

**Precondition:** docker-compose.yml has `build: context: ../recommendation-service`. File at `../recommendation-service/src/main/java/ReportService.java` is edited.
**Steps:**
1. Initialize plugin
2. Edit the file at the sibling repo path
**Expected Result:** Post-edit hook resolves the file to the `recommendation-service` module via `pathToModule` mapping. Boundary rules for `recommendation-service` are evaluated.
**Maps to:** TBD

### TC-009: Context Truncation with 16+ Services

**Precondition:** Plugin initialized on peerson-test/infra (16 services)
**Steps:**
1. Start a new Claude Code session
2. Observe session-start context injection
**Expected Result:** Boundary rules shown in full. Module graph shows only internal services (~9), with "... and 7 external services" note. Total context is compact, not 16+ lines of module listing.
**Maps to:** TBD

### TC-010: Commented-Out Services Excluded

**Precondition:** docker-compose.yml has `ingestion-service` commented out with `#`
**Steps:**
1. Run scanner
**Expected Result:** `ingestion-service` does NOT appear in the modules array.
**Maps to:** TBD

### TC-011: Stop Hook Detects Compose File Changes

**Precondition:** Plugin initialized. `docker-compose.yml` modified after last scan timestamp.
**Steps:**
1. Modify docker-compose.yml (add a new service)
2. End session (trigger stop hook)
**Expected Result:** `[INFO] Build files changed since last architecture scan. Run /arch-aware:scan`
**Maps to:** TBD

## 4. Data Model

### Extended Module Object (docker-compose)

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| name | string | Yes | Docker-compose service name |
| path | string | Yes | Build context path relative to project root (e.g., `../feed-ui` or `./db`) |
| deps | string[] | Yes | Combined: explicit `depends_on` + implicit env-var hostname references |
| importPatterns | object | Yes | `{"http": "http://service-name:", "hostname": "service-name"}` |
| external | boolean | No | `true` for services without `build:` section (postgres, redis, etc.) |
| source | string | No | `"sibling-repo"` if build context starts with `../`, otherwise absent |

### Environment Variable Dependency

Not a stored entity — extracted at scan time by matching service hostnames in environment variable values.

Pattern: `VALUE contains "http://{other-service-name}:"` → implicit dependency from current service to other-service-name.

## 5. API Contract

N/A — Claude Code plugin, no HTTP API.

## 6. UI Behavior

N/A — CLI plugin.

## 7. Edge Cases

| Case | Expected Behavior |
|------|-------------------|
| docker-compose.yml uses YAML anchors (`<<: *base`) | PyYAML handles natively. Regex fallback may miss anchored services — warn user |
| Service name contains dots or hyphens (`my-service.v2`) | Service name used as-is in import pattern. Hostname matching is fixed-string, handles all valid DNS names |
| `build:` is a string instead of object (`build: ./context`) | Both forms parsed: string → path directly, object → `build.context` field |
| `depends_on` mixed formats (list in one service, map in another) | Both formats handled in same compose file |
| Multiple compose files (`docker-compose.override.yml`) | MVP: scan only primary file (`docker-compose.yml`). Document limitation. Future: multi-file merge |
| Build context points to non-existent directory | Module included with a warning: `[WARN] Build context '../missing-repo' not found on disk` |
| Env var contains service hostname in a non-URL context (e.g., `LOG_PREFIX=recommendation-service`) | May produce false dependency. Acceptable — conservative approach. User can override in config |
| Service defined in both compose file AND Gradle settings | Appears twice in modules (once per scanner). Deduplicate by path in session-start cache builder |
| compose.yml (Docker Compose v2 default name) | Detected alongside docker-compose.yml/yaml |
| 50+ services in compose file | Scanner handles without issue. Context truncation keeps session-start compact |
| Env var value contains localhost URL (`http://localhost:8080`) | Not matched as a service dependency (no service named "localhost") |

## 8. Dependencies

- **Existing MVP implementation** — all changes are additive to the current plugin
- **python3** — required for YAML parsing (PyYAML optional but recommended)
- **perl 5.x** — used by compat.sh (unchanged)
- **Real test project** — peerson-test/infra available for validation

## 9. Revision History

| Date | Version | Author | Changes |
|------|---------|--------|---------|
| 2026-03-19 | 0.1.0 | peterpawluk | Initial spec from gap analysis of peerson-test/infra |
