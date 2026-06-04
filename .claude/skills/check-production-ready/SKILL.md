---
name: check-production-ready
description: "Production readiness audit — fault tolerance, observability, security, resource management. Evaluates how resilient code is under real production conditions: error handling gaps, missing retries, unprotected external calls, absent health checks, logging blind spots, resource leaks. Use when deploying to production, before release, reviewing critical services, when user says 'production ready', 'prod check', 'resilience check', 'is this ready for prod', 'fault tolerance', or wants to know if code will survive in production. Also trigger when user asks about error handling completeness, graceful degradation, or operational readiness of a service."
effort: high
tier: workflow
tools_used: [Read, Bash, Glob, Grep, mcp__gemini, mcp__groq, mcp__mistral, mcp__cerebras]
rules_consulted: [mcp-health-check, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
produces: [none]
---

# Production Readiness Audit

**Pre-flight model resolution:** follow `skills/shared/preflight-resolution.md`

Evaluate code resilience and operational readiness for production deployment. The goal is to answer one question: **"Will this code survive in production?"** — not whether it's clean or well-architected (that's what `code-review` is for), but whether it handles failures gracefully, is observable when things go wrong, and doesn't leak resources under load.

## Flags

| Flag | Effect |
|------|--------|
| `--full` | Audit entire project/module (default: changed files only) |
| `--no-gemini` | Disable Gemini (enabled by default if available) |
| `--no-groq` | Disable Groq (enabled by default if available) |
| `--claude-only` | Solo audit — no external models |

## Execution Flow

### Phase 1: COLLECT

Gather the code to audit.

**Default mode (diff):**
```
1. Check for active dev session: .claude/dev-sessions/{branch}.md
   - If found: use Base Commit for diff range
   - If not: use git diff HEAD (staged + unstaged)
2. Collect changed Python files
3. For each file: read full content (need surrounding context, not just diff lines)
```

**Full mode (`--full`):**
```
1. Find all Python files: **/*.py (exclude tests/, migrations/, __pycache__)
2. Prioritize: entry points (main.py, app.py, wsgi.py, asgi.py) → API routes → services → utils
3. If project is large (>50 files): ask user which modules to focus on
```

Also collect project context:
- Check for `requirements.txt` / `pyproject.toml` — note resilience-related deps (tenacity, circuitbreaker, structlog, sentry-sdk, prometheus-client)
- Check for `Dockerfile`, `docker-compose.yml` — deployment context
- Check for health check endpoints, readiness probes

### Phase 2: AUDIT (triple-model by default)

By default, all three auditors run **in parallel** on the collected code. Each auditor independently evaluates all 6 dimensions — this gives diverse perspectives and higher confidence through consensus.

**Auto-detection:** Before starting, check if Gemini and Groq are available. If unavailable, try fallback (Gemini→Mistral, Groq→Cerebras per `skills/shared/fallback-chains.md`). If fallback also fails, silently reduce auditors — no error. Use `--no-gemini`, `--no-groq`, or `--claude-only` to skip models explicitly.

**Launch all auditors in parallel (single message, multiple tool calls):**

1. **Claude (you)** — analyze the code directly using the dimension tables below
2. **Gemini** — `mcp__gemini__gemini_analyze` with the code + audit prompt (see Phase 2a)
3. **Groq** — `mcp__groq__chat_completion` with the code + audit prompt (see Phase 2a)

All three use the same 6-dimension framework and return findings in the same JSON format.

#### Phase 2a: External auditor prompts

Send to both Gemini and Groq (adapt for each tool's API):

```
You are a production readiness auditor for Python services. Analyze the code below across these 6 dimensions:
1. Error Handling & Fault Tolerance
2. Observability
3. Security
4. Data Safety
5. Resource Management
6. Configuration & Deployment

For each finding, provide:
- dimension (which of the 6)
- check (what was checked)
- status: PASS or FAIL
- severity: CRITICAL / HIGH / MEDIUM / LOW (only for FAIL)
- file and line number
- description (concrete, not generic — what exactly is wrong and what happens in production)
- recommendation (specific fix, not "consider adding")

Context matters: adjust severity based on deployment context (microservice vs CLI vs script). Don't flag test code. Focus on real production failure scenarios.

Respond in JSON:
{
  "findings": [
    {"dimension": "...", "check": "...", "status": "FAIL", "severity": "HIGH", "file": "...", "line": N, "description": "...", "recommendation": "..."},
    {"dimension": "...", "check": "...", "status": "PASS", "file": "...", "line": null, "description": "...", "recommendation": null}
  ]
}

Code:
{collected_code}

Project context (if available):
- Dependencies: {deps}
- Deployment: {dockerfile_info}
```

For Gemini: use `mcp__gemini__gemini_analyze(prompt=<above>, content=<code>, model="pro")`
For Groq: use `mcp__groq__chat_completion(messages=[{"role": "system", "content": "You are a production readiness auditor..."}, {"role": "user", "content": "<code + instructions>"}], model="{critic_groq}", temperature=0.1)`

#### Phase 2b: Claude's own audit

While Gemini and Groq are running, perform your own audit using the dimension tables below. Look at actual code patterns, not just surface-level checks.

#### Dimension 1: Error Handling & Fault Tolerance

Look for these concrete patterns:

| Check | What to find | Severity if missing |
|-------|-------------|-------------------|
| Bare `except:` or `except Exception` without re-raise | Swallowed errors hide production failures | HIGH |
| External API/HTTP calls without timeout | Hanging requests cascade into full outage | CRITICAL |
| No retry logic on transient failures (network, DB reconnect) | Single failure = user-facing error | HIGH |
| Missing circuit breaker on critical dependencies | Cascading failure across services | MEDIUM |
| No fallback/default for degraded dependencies | Entire feature dies instead of degrading | MEDIUM |
| `exit()` / `sys.exit()` in library code | Kills the process instead of raising | HIGH |
| Async tasks without error handling | Silent failures in background jobs | HIGH |
| Missing `finally` blocks for cleanup | Resource leaks on exception paths | MEDIUM |

#### Dimension 2: Observability

| Check | What to find | Severity if missing |
|-------|-------------|-------------------|
| No structured logging (using `print()` or basic `logging`) | Can't search/filter logs in production | MEDIUM |
| Missing request ID / correlation ID propagation | Can't trace requests across services | MEDIUM |
| No health check endpoint (`/health`, `/ready`, `/live`) | Orchestrator can't detect unhealthy instances | HIGH |
| Error responses without log context | Errors happen but nobody knows why | HIGH |
| No metrics exposure (latency, error rate, throughput) | Flying blind on service health | MEDIUM |
| Sensitive data in logs (passwords, tokens, PII) | Compliance violation + security risk | CRITICAL |
| No log level differentiation (everything at INFO) | Can't increase verbosity during incidents | LOW |

#### Dimension 3: Security

| Check | What to find | Severity if missing |
|-------|-------------|-------------------|
| Hardcoded secrets, API keys, passwords | Credential leak in version control | CRITICAL |
| SQL queries built with string formatting | SQL injection vulnerability | CRITICAL |
| User input used without validation/sanitization | Injection attacks, data corruption | HIGH |
| Missing authentication on endpoints | Unauthorized access to data/actions | CRITICAL |
| CORS configured as `*` in production config | Cross-origin attacks possible | HIGH |
| No rate limiting on public endpoints | DoS / abuse vector | MEDIUM |
| Pickle / eval / exec on untrusted data | Remote code execution | CRITICAL |
| Missing HTTPS enforcement | Man-in-the-middle attacks | HIGH |

#### Dimension 4: Data Safety

| Check | What to find | Severity if missing |
|-------|-------------|-------------------|
| DB writes without transactions where needed | Partial writes corrupt data | HIGH |
| Non-idempotent POST/PUT handlers | Retry = duplicate data | HIGH |
| Missing data validation at boundaries (API input, DB output) | Garbage in, garbage out | MEDIUM |
| Race conditions on shared state (no locks, no atomic ops) | Data corruption under concurrency | HIGH |
| No backup/rollback strategy for destructive operations | Data loss is permanent | MEDIUM |
| Missing cascade delete protection | Orphaned or accidentally deleted records | MEDIUM |

#### Dimension 5: Resource Management

| Check | What to find | Severity if missing |
|-------|-------------|-------------------|
| DB connections opened without pool / not closed | Connection exhaustion under load | HIGH |
| File handles opened without context manager (`with`) | File descriptor leak | MEDIUM |
| Unbounded in-memory collections (lists/dicts growing forever) | OOM kill in production | HIGH |
| Async resources not properly awaited/closed | Event loop resource leak | HIGH |
| No connection pool size limits | DB/Redis connection exhaustion | MEDIUM |
| Large file processing without streaming | Memory spike on big payloads | MEDIUM |
| Missing graceful shutdown handler (SIGTERM) | Dropped requests during deploy | HIGH |

#### Dimension 6: Configuration & Deployment

| Check | What to find | Severity if missing |
|-------|-------------|-------------------|
| Hardcoded config values (URLs, ports, thresholds) | Can't change without redeploy | MEDIUM |
| Missing environment-specific config (dev vs prod) | Dev settings in production | HIGH |
| No database migration strategy | Schema drift between environments | MEDIUM |
| Missing startup validation (check required env vars) | Cryptic runtime errors | MEDIUM |
| No graceful shutdown (drain connections, finish requests) | Data loss during deploy | HIGH |
| Debug mode / verbose errors enabled by default | Information leak in production | HIGH |

**How to evaluate:** For each check, look at the actual code. Cite specific `file:line` locations. Don't flag patterns that are genuinely unnecessary for the project's context (a CLI tool doesn't need health checks, a script doesn't need graceful shutdown).

### Phase 3: CRITIC PASS (cross-validation)

After all auditors complete, run a critic pass — each external model reviews the **combined** findings from all auditors to catch false positives and fill gaps.

**This phase runs automatically** when Gemini/Groq were available in Phase 2. Skip only if `--claude-only` was used or both external models failed in Phase 2.

**Send combined findings to Gemini and Groq in parallel:**

```
You already audited this code independently. Now review the COMBINED findings from all auditors (Claude + Gemini + Groq).

Your job as critic:
1. CONFIRM findings you agree with — especially ones multiple auditors found independently
2. FLAG false positives — findings that aren't real risks in this project's context
3. IDENTIFY gaps — risks that ALL auditors missed
4. RESOLVE severity disagreements — when auditors gave different severity for the same issue, argue for the correct level

Combined findings from all auditors:
{merged_findings_json}

Original code (for reference):
{collected_code}

Respond in JSON:
{
  "confirmed": [{"finding_id": N, "agreed_severity": "...", "auditors_who_found": ["claude", "gemini"]}],
  "false_positives": [{"finding_id": N, "reason": "..."}],
  "missed": [{"dimension": "...", "check": "...", "file": "...", "line": N, "severity": "...", "description": "...", "recommendation": "..."}],
  "severity_overrides": [{"finding_id": N, "original": "HIGH", "corrected": "CRITICAL", "reason": "..."}]
}
```

**Consensus logic (merging all results):**

After the critic pass, assign confidence to each finding:

| Auditors who found it | Confidence |
|----------------------|------------|
| 3/3 (Claude + Gemini + Groq) | CONFIRMED |
| 2/3 | HIGH |
| 1/3 but confirmed by critic | HIGH |
| 1/3 and not confirmed by critic | LOW |
| Flagged as false positive by critic | REMOVED (with note in report) |

- **CONFIRMED** findings: use the highest severity any auditor assigned
- **HIGH confidence** findings: use majority severity
- **LOW confidence** findings: include in report but mark as "(low confidence — single auditor)"
- **Critic-only findings** (missed by all auditors): add with note "(found during critic pass)"

**Graceful degradation:**
- Both Gemini and Groq available: full triple-audit + dual-critic (best quality)
- Only one external model available: dual-audit + single-critic (still valuable)
- Neither available: Claude solo audit (still produces full report, just without consensus)
- External model fails mid-audit: note in report, continue with available results
- Critic pass fails: skip consensus, present raw findings from auditors with note

### Phase 4: REPORT

Generate the final production readiness report.

**Verdict logic:**
- **READY** — 0 CRITICAL, 0 HIGH findings
- **READY WITH WARNINGS** — 0 CRITICAL, 1+ HIGH findings
- **NOT READY** — 1+ CRITICAL findings

**Report template:**

```markdown
## Production Readiness: [project/module] — [VERDICT]

### Summary
- Files audited: N
- Mode: diff / full
- Auditors: Claude + Gemini + Groq / Claude + Gemini / Claude + Groq / Claude only
- Critic pass: yes (dual) / yes (single) / skipped

### Checklist

| # | Dimension | Check | Status | Confidence | Location | Note |
|---|-----------|-------|--------|-----------|----------|------|
| 1 | Error Handling | Bare except blocks | FAIL | CONFIRMED (3/3) | api/views.py:42 | Swallows ConnectionError |
| 2 | Observability | Health endpoint | PASS | CONFIRMED (3/3) | — | /health returns 200 |
| 3 | Security | Hardcoded secrets | FAIL | HIGH (2/3) | config.py:15 | API key in source |
| ... | ... | ... | ... | ... | ... | ... |

### Risks

| Severity | Risk | Impact | File | Recommendation |
|----------|------|--------|------|----------------|
| CRITICAL | No timeout on payment API call | Hanging request → thread exhaustion → full outage | payments/client.py:89 | Add `timeout=10` to requests.post(), wrap in retry with backoff |
| HIGH | DB writes without transaction | Partial order creation → inconsistent state | orders/service.py:45-67 | Wrap in `with db.begin():` or use `@atomic` decorator |
| MEDIUM | No rate limiting on /api/login | Brute force attacks possible | auth/routes.py:12 | Add slowapi or custom rate limiter |
| ... | ... | ... | ... | ... |

### Risk Summary
| Severity | Count |
|----------|-------|
| CRITICAL | N |
| HIGH | N |
| MEDIUM | N |
| LOW | N |

### Audit Consensus
> Auditors: Claude + Gemini + Groq
> Agreement rate: 80% (12/15 findings confirmed by all three)
> False positives removed: 2 (flagged by Gemini critic)
> Findings added by critics: 1 HIGH (missed by all auditors, caught in critic pass)
> Severity overrides: 1 (MEDIUM → HIGH, Groq argued blast radius is larger than initially assessed)

### Top 3 Recommendations
1. **[Most impactful fix]** — description and approach
2. **[Second most impactful]** — description and approach
3. **[Third most impactful]** — description and approach
```

**Sorting rules:**
- Checklist: group by dimension, FAIL items first within each group
- Risks: sort by severity (CRITICAL → HIGH → MEDIUM → LOW), then by dimension
- Recommendations: ordered by risk reduction impact (CRITICAL fixes first)

## Important Guidelines

- **Be specific, not generic.** Every finding must reference a concrete `file:line`. "Consider adding error handling" is useless — "payments/client.py:89 — `requests.post()` call has no timeout, will hang indefinitely if payment provider is down" is actionable.

- **Context matters.** A missing health check is CRITICAL for a K8s-deployed microservice but irrelevant for a CLI script. Adjust severity based on what the code actually is. Look at Dockerfile, deployment configs, and project structure to understand the deployment context.

- **Don't flag test code.** Tests are allowed to have bare asserts, skip error handling, and mock things. Focus on production code paths.

- **Prioritize blast radius.** A missing timeout on a payment endpoint (affects all users) is more severe than a missing timeout on an admin-only debug endpoint. Consider how many users/requests each risk affects.

- **Distinguish "nice to have" from "will page you at 3am".** LOW severity should be genuinely low — things that would improve operations but won't cause incidents. CRITICAL should be things that will cause outages or data loss. Don't inflate severity to make the report look scarier.

> **Verification pattern:** This skill uses the multi-model audit pattern from `skills/shared/multi-model-audit.md`.
