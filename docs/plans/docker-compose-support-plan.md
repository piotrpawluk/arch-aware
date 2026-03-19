# Implementation Plan: Docker-Compose Microservices Support

**Spec Version:** 0.1.0 (specs/docker-compose-support.md)
**Created:** 2026-03-19
**Team Size:** Solo (autonomous)
**Estimated Duration:** 3-4 days

## Overview

Add docker-compose microservices support to arch-aware: compose scanner, HTTP-hostname boundary matching, multi-repo awareness, env-var dependency extraction, context truncation, and documentation updates. All changes are additive — existing Gradle/Maven/npm/Cargo support is unchanged.

## Objectives

- Docker-compose projects detected and scanned automatically
- Service boundaries enforced via HTTP-hostname matching (not import statements)
- Sibling repos (`../feed-ui`, `../cms`) resolved as modules
- All 28 acceptance criteria from the spec satisfied
- Validated against peerson-test/infra (16-service real-world project)

## Success Criteria

- [ ] Scanner outputs correct JSON for peerson-test/infra (9 internal + 7 external services)
- [ ] HTTP-hostname boundary violation caught in real time
- [ ] Existing Gradle/Maven/npm/Cargo projects unaffected
- [ ] ShellCheck passes on all modified scripts
- [ ] All 11 test cases from spec verifiable

---

## Phase 1: Docker-Compose Scanner

The foundation — everything else depends on this.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-001 | Add docker-compose detection to `detect_project_types()` — check for `docker-compose.yml`, `docker-compose.yaml`, `compose.yml` | AC-001 | 15min | — |
| TASK-002 | Write `scan_docker_compose()` function — PyYAML primary parser using `python3 -c "import yaml"`. Extract services, build contexts, depends_on | AC-002, AC-003, AC-005, AC-010 | 3h | TASK-001 |
| TASK-003 | Add regex fallback parser for when PyYAML is unavailable — extract service names, build contexts, depends_on from YAML line-by-line | AC-010, AC-011 | 1.5h | TASK-002 |
| TASK-004 | External service detection — services without `build:` get `"external": true` | AC-004 | 30min | TASK-002 |
| TASK-005 | Environment variable dependency extraction — scan `environment:` values for other service hostnames (`http://service-name:`) | AC-006 | 1h | TASK-002 |
| TASK-006 | Import pattern generation — `{"http": "http://service-name:", "hostname": "service-name"}` for each internal service | AC-007 | 30min | TASK-002 |
| TASK-007 | Sibling repo path resolution — build contexts starting with `../` get `"source": "sibling-repo"` | AC-009 | 30min | TASK-002 |
| TASK-008 | Commented-out service exclusion — skip lines starting with `#` | AC-012 | 15min | TASK-002 |
| TASK-009 | Wire `scan_docker_compose()` into main dispatch block | AC-008 | 15min | TASK-002 |
| TASK-010 | Optional `sync_repos.sh` parsing — discover additional sibling repos | AC-013 | 30min | TASK-002 |

**Phase Duration:** ~8 hours (1.5 days)
**Critical Path:** TASK-001 → TASK-002 → TASK-003 (sequential core), then TASK-004-010 (parallel additions)

### scan_docker_compose() Design

**File:** `arch-aware/scripts/scan-modules.sh`
**Insert after:** `scan_cargo()` function (line ~290)

**PyYAML strategy** (primary):
```python
python3 -c "
import yaml, json, os, sys
compose_file = 'docker-compose.yml'  # or detected file
with open(compose_file) as f:
    data = yaml.safe_load(f)
services = data.get('services', {})
all_names = set(services.keys())
modules = []
for name, svc in services.items():
    build = svc.get('build')
    if build is None:
        # External service
        deps = [d if isinstance(d,str) else d for d in (svc.get('depends_on') or [])]
        if isinstance(svc.get('depends_on'), dict):
            deps = list(svc['depends_on'].keys())
        modules.append({'name':name,'path':'','deps':deps,'importPatterns':{},'external':True})
        continue
    # Internal service
    path = build if isinstance(build, str) else build.get('context','.')
    depends = svc.get('depends_on', [])
    if isinstance(depends, dict): depends = list(depends.keys())
    # Env var implicit deps
    env = svc.get('environment', {})
    if isinstance(env, list):
        env = dict(e.split('=',1) for e in env if '=' in e)
    for val in env.values():
        for other in all_names:
            if other != name and other in str(val):
                if other not in depends: depends.append(other)
    source = 'sibling-repo' if path.startswith('..') else None
    mod = {'name':name,'path':path,'deps':deps,
           'importPatterns':{'http':'http://'+name+':','hostname':name}}
    if source: mod['source'] = source
    modules.append(mod)
for m in modules:
    print(json.dumps(m))
"
```

**Regex fallback** (when PyYAML unavailable):
- Parse top-level `services:` block
- Find service names by indentation pattern (2-space indent under services)
- Extract `build:` / `context:` values
- Extract `depends_on:` lists
- Emit warning: `"[WARN] PyYAML not available, using fallback parser"`

---

## Phase 2: HTTP-Hostname Boundary Matching

The magic moment for microservices — catching `http://forbidden-service:8080` calls.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-020 | Extend extension filter to accept `.lua`, `.conf`, `.yaml`, `.yml` | AC-020 | 15min | — |
| TASK-021 | Add matching mode detection in Python validation block — check if importPatterns has `"http"` or `"hostname"` key | AC-021, AC-024 | 30min | — |
| TASK-022 | Implement HTTP-hostname matching — match hostname anywhere in line, not just import statements | AC-022, AC-023 | 1.5h | TASK-021 |
| TASK-023 | Verify overrides work in HTTP mode — `arch-aware:allow`, `arch-aware:disable`, `ARCH_AWARE_SKIP` | AC-025 | 30min | TASK-022 |
| TASK-024 | Verify deduplication works in HTTP mode | AC-026 | 15min | TASK-022 |

**Phase Duration:** ~3 hours
**Key Change Location:** `arch-aware/hooks/post-edit-validate.sh` lines 139-179 (Python validation block)

### Matching Mode Logic

```python
# Detect mode from import patterns
http_pattern = patterns.get("http", "") or patterns.get("hostname", "")
is_microservice = bool(http_pattern)

if is_microservice:
    # Match hostname anywhere in line (HTTP calls, proxy_pass, env refs)
    match_target = http_pattern or banned
    if match_target not in ln and banned not in ln:
        continue
    # Skip is_import_line check — any reference counts in microservice mode
else:
    # Existing: source-level import matching
    if import_pat not in ln:
        continue
    if not is_import_line(ln.strip()):
        continue
```

---

## Phase 3: Quick Fixes

Trivial changes with outsized impact.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-030 | Add compose files to stop-check.sh `BUILD_FILES` array | AC-030 | 5min | — |
| TASK-031 | Add context truncation in session-start.sh — skip external services when >10 modules, show count | AC-040, AC-041, AC-042 | 1.5h | — |

**Phase Duration:** ~1.5 hours
**Can run in parallel with Phase 1/2**

### Context Truncation Design

**File:** `arch-aware/hooks/session-start.sh` — Module Graph python3 block (~line 163)

```python
modules = data.get('modules', [])
internal = [m for m in modules if not m.get('external', False)]
external = [m for m in modules if m.get('external', False)]

if len(modules) > 10:
    print(f'### Module Graph ({len(internal)} services, {len(external)} external)')
    for m in internal:
        # print normal module line
    if external:
        print(f'  ... plus {len(external)} external services ({", ".join(e["name"] for e in external)})')
    print(f'  See docs/architecture.md for full graph.')
else:
    # existing: show all
```

---

## Phase 4: Documentation Updates

Markdown file updates — can be done by a subagent in parallel.

| Task ID | Description | ACs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-040 | Update `commands/init.md` — add docker-compose detection messaging | AC-050 | 20min | — |
| TASK-041 | Update `commands/scan.md` — add docker-compose to detection priority | AC-051 | 15min | — |
| TASK-042 | Update `skills/arch-scan/SKILL.md` — add compose scanning instructions | AC-052 | 20min | — |
| TASK-043 | Update `skills/arch-guard/SKILL.md` — note HTTP-hostname matching | AC-053 | 15min | — |
| TASK-044 | Update `skills/arch-drift/SKILL.md` — add compose-specific drift | AC-054 | 15min | — |
| TASK-045 | Update `knowledge/global.md` — add Microservice Architecture section | AC-055 | 30min | — |
| TASK-046 | Update `README.md` — add Docker Compose to supported systems, update How It Works | AC-056 | 30min | — |

**Phase Duration:** ~2.5 hours
**Fully parallelizable** — all files are independent

---

## Phase 5: Validation

Test against peerson-test/infra and verify backward compatibility.

| Task ID | Description | TCs | Effort | Depends On |
|---------|-------------|-----|--------|------------|
| TASK-050 | Run scanner on peerson-test/infra — verify 16 services detected, deps correct | TC-001, TC-002 | 1h | Phase 1 |
| TASK-051 | Test HTTP-hostname boundary violation detection | TC-003, TC-004 | 30min | Phase 2 |
| TASK-052 | Test external service exclusion (postgres not enforced) | TC-005 | 15min | Phase 2 |
| TASK-053 | Test mixed build system (compose + Gradle in same project) | TC-006 | 30min | Phase 1 |
| TASK-054 | Test PyYAML fallback — unset PyYAML, run scanner | TC-007 | 30min | TASK-003 |
| TASK-055 | Test sibling repo path resolution | TC-008 | 15min | Phase 1 |
| TASK-056 | Test context truncation with 16 services | TC-009 | 15min | TASK-031 |
| TASK-057 | Test commented-out services excluded | TC-010 | 10min | TASK-008 |
| TASK-058 | Test stop hook detects compose changes | TC-011 | 10min | TASK-030 |
| TASK-059 | ShellCheck on all modified .sh files | — | 15min | All phases |
| TASK-060 | Run scanner on a Gradle project — verify unchanged behavior | — | 15min | Phase 1 |

**Phase Duration:** ~4 hours (1 day)

---

## Effort Summary

| Phase | Description | Hours | Days (solo) |
|-------|-------------|-------|-------------|
| Phase 1 | Docker-Compose Scanner | 8 | 1.5 |
| Phase 2 | HTTP-Hostname Matching | 3 | 0.5 |
| Phase 3 | Quick Fixes (stop-check, truncation) | 1.5 | 0.25 |
| Phase 4 | Documentation Updates | 2.5 | 0.5 |
| Phase 5 | Validation | 4 | 0.5 |
| **Total** | | **19** | **~3.25 days** |
| **With 15% contingency** | | **~22** | **~4 days** |

### Critical Path

```
TASK-001 (detect) → TASK-002 (scanner core) → TASK-003 (fallback) → TASK-050 (validate)
```
**Critical path: ~6 hours**

### Parallelizable Work

| Track | Tasks | Hours | Can start |
|-------|-------|-------|-----------|
| Quick fixes | TASK-020, TASK-030, TASK-031 | 2h | Immediately |
| Documentation | TASK-040 through TASK-046 | 2.5h | Immediately |
| Env var deps | TASK-005, TASK-006 | 1.5h | After TASK-002 |

### Optimized Solo Schedule

```
Day 1:  TASK-001, TASK-002, TASK-003 (scanner core + fallback)
        TASK-020, TASK-030 (quick fixes, interleaved)
Day 2:  TASK-004-010 (scanner enrichments)
        TASK-021-024 (HTTP matching)
        TASK-031 (context truncation)
Day 3:  TASK-040-046 (all docs, subagent)
        TASK-050-060 (validation against peerson-test/infra)
Day 4:  Buffer for fixes discovered in testing
```

---

## Files Modified

| File | Change Type | Size |
|------|-------------|------|
| `scripts/scan-modules.sh` | Major addition (~120 lines) | +scan_docker_compose(), detect_project_types() update |
| `hooks/post-edit-validate.sh` | Moderate edit (~30 lines) | +HTTP matching mode, +extension filter |
| `hooks/stop-check.sh` | Trivial edit (3 lines) | +compose files in watchlist |
| `hooks/session-start.sh` | Moderate edit (~20 lines) | +context truncation logic |
| `commands/init.md` | Minor edit | +docker-compose messaging |
| `commands/scan.md` | Minor edit | +docker-compose in detection list |
| `skills/arch-scan/SKILL.md` | Minor edit | +compose scanning instructions |
| `skills/arch-guard/SKILL.md` | Minor edit | +HTTP-hostname note |
| `skills/arch-drift/SKILL.md` | Minor edit | +compose drift detection |
| `knowledge/global.md` | Minor addition | +Microservice Architecture section |
| `README.md` | Minor edit | +Docker Compose in supported systems |

**Total: 11 files** (4 shell scripts, 7 markdown)

---

## Risk Assessment

| Risk | Prob | Impact | Mitigation |
|------|------|--------|------------|
| PyYAML not installed on target system | MEDIUM | HIGH | Regex fallback parser handles common patterns. Warn user. |
| HTTP-hostname matching false positives (service name in comments) | MEDIUM | LOW | Advisory severity at POC/Alpha. `arch-aware:allow` suppression works. |
| YAML anchors not parsed by regex fallback | LOW | MEDIUM | Document limitation. Recommend PyYAML install. |
| docker-compose.override.yml services missed | MEDIUM | MEDIUM | MVP scans primary file only. Document. Future: multi-file merge. |
| Sibling repo path `../` not found on disk | LOW | LOW | Warning emitted, module still tracked. |
| Backward compatibility regression | LOW | HIGH | Run scanner on Gradle project as part of validation (TASK-060). |

---

## Deliverables

### Modified Shell Scripts (4)
- `scripts/scan-modules.sh` — new `scan_docker_compose()` + detection update
- `hooks/post-edit-validate.sh` — HTTP-hostname matching mode + extension filter
- `hooks/stop-check.sh` — compose files in watchlist
- `hooks/session-start.sh` — context truncation for large service counts

### Modified Markdown (7)
- `commands/init.md`, `commands/scan.md`
- `skills/arch-scan/SKILL.md`, `skills/arch-guard/SKILL.md`, `skills/arch-drift/SKILL.md`
- `knowledge/global.md`, `README.md`

---

## Plan History

- 2026-03-19: Initial plan from docker-compose support spec
