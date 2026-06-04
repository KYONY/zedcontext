---
name: check
description: "Run code quality and security checks on changed files — linting, type checking, formatting, secret detection, debug statement scan. Use when checking code quality, running linters, before committing, or when user says 'check', 'lint', 'run checks', 'security scan'. Not for architecture review (use code-review) or scope detection (use check-scope)."
effort: medium
user_invocable: true
argument-hint: "[--fix] [--strict] [path]"
tier: tool
tools_used: [Bash]
rules_consulted: []
produces: [none]
---

# /check — Code Quality & Security Pipeline

Run a 4-phase quality pipeline on changed files. Fails fast — stops on critical findings.

## Input

`$ARGUMENTS`:
- `--fix` — auto-fix where possible (ruff format, ruff check --fix)
- `--strict` — treat warnings as errors
- `[path]` — specific file or directory (default: changed files vs HEAD)

## Phase 1: Collect targets

```bash
# Changed files (default)
git diff --name-only --diff-filter=ACMR HEAD -- '*.py' | head -30

# If path specified, use that instead
# If no changed files, inform and stop
```

## Phase 2: Lint & Format (parallel)

Run simultaneously:

```bash
# 2a. Ruff lint
uv run ruff check <files>           # or with --fix if --fix flag

# 2b. Ruff format
uv run ruff format --check <files>   # or without --check if --fix flag

# 2c. Pyright type checking
uv run pyright <files>
```

Optional (if available in project):
```bash
# 2d. Pylint (skip if not installed)
uv run pylint <files> 2>/dev/null
```

## Phase 3: Security Scan

Scan changed files for secrets, credentials, and debug artifacts. This phase catches issues that linters miss.

### 3a. Load detection rules (shared config)

Secret/debug/dangerous-file patterns live in a declarative config so the same rules
drive both this skill and the `security-guidance` plugin — a single source of truth.

1. **If `.claude/security-patterns.yaml` exists** → load it. Each rule has `rule_name`,
   `regex` (and/or `substrings`), optional `paths`/`exclude_paths` (globs), and
   `severity` (`critical` | `warning`). For each rule, scan the changed files with its
   `regex`/`substrings`, honoring `paths`/`exclude_paths`. Report matches as
   **`rule_name` (severity)** with file + line. Do NOT print the matched secret value.
2. **If the file is absent** → fall back to the built-in defaults in 3b (kept inline so
   `/check` works standalone in projects without the shared config).

> Shared with the `security-guidance` plugin, which reads the same
> `.claude/security-patterns.yaml`. Edit rules in one place; both consumers pick them up.

### 3b. Built-in fallback patterns

Used **only** when `.claude/security-patterns.yaml` is absent. These mirror the rules in
that file one-for-one.

```bash
# Secrets / credentials → CRITICAL
grep -nE '(api[_-]?key|api[_-]?secret|access[_-]?token|auth[_-]?token)\s*[=:]\s*["\x27][A-Za-z0-9+/=_-]{16,}' <files>
grep -nE '(AKIA[0-9A-Z]{16}|aws[_-]?secret[_-]?access[_-]?key\s*[=:])' <files>
grep -nE '-----BEGIN (RSA |EC |DSA )?PRIVATE KEY-----' <files>
grep -nE '(password|secret|token|credential|private_key)\s*[=:]\s*["\x27][^\s]{8,}' <files>
grep -nE '(mongodb|postgres|mysql|redis)://[^:]+:[^@]+@' <files>

# Debug artifacts / temp markers → WARNING
grep -nE '(breakpoint\(\)|import pdb|pdb\.set_trace|import ipdb|print\(.*debug|console\.log)' <files>
grep -nE '(TODO.*HACK|FIXME.*TEMP|XXX|NOCOMMIT|DO.NOT.COMMIT)' <files>

# Dangerous filenames → CRITICAL
git diff --name-only HEAD | grep -iE '\.(env|pem|p12)$|credentials|_key\.json|secret|password|token'
```

**Reporting:** CRITICAL → secrets / credentials / dangerous files (file, line, `rule_name`);
WARNING → debug artifacts / temp markers. Never show the actual secret value in output.

## Phase 4: Summary

Show results table:

```
| Phase | Tool | Status | Issues |
|-------|------|--------|--------|
| Lint | ruff check | PASS/FAIL | N errors, M warnings |
| Format | ruff format | PASS/FAIL | N files need formatting |
| Types | pyright | PASS/FAIL | N errors |
| Lint | pylint | PASS/SKIP | N errors (or "not installed") |
| Security | secrets | PASS/CRITICAL | N secrets found |
| Security | debug stmts | PASS/WARNING | N debug statements |
| Security | dangerous files | PASS/CRITICAL | N files flagged |
```

### Exit status logic

| Condition | Result |
|-----------|--------|
| Any CRITICAL | **BLOCK** — do not commit until resolved |
| Only WARNINGs | **WARN** — show to user, suggest fixes |
| `--strict` + any WARNING | **BLOCK** |
| All PASS | **CLEAN** |

If BLOCK: list each issue with file:line and suggested fix.
If CLEAN: `All checks passed. Safe to /commit.`

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
