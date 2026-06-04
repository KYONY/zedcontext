# PDD Plan Template

Use this template when creating plans with `/pdd create`.

```markdown
# Plan: <name>

**Goal:** <one sentence describing what this builds>
**Created:** <YYYY-MM-DDTHH:MM:SS>
**Status:** pending
**Mode:** —
**Auto-commit:** yes
**Checkpoint every:** 5
**Groq model:** default
**Scope authority:** —
**Sources:** —
**Started:** —
**Completed:** —
**Base commit:** —

---

## Sources
<!-- OPTIONAL. Required when steps contain [FACT]s, data values, enums, or user-facing copy.
     One row may be marked scope_authority. Resolvers: file:<path> | url:<https> |
     atlassian:page/<id> | atlassian:jql/<q> | context7:<lib> | human-only.
     See skills/shared/source-of-truth.md. Omit this section for pure code-change plans. -->

| id | what | type | resolver | scope_authority |
|----|------|------|----------|-----------------|
| — | — | — | — | — |

---

## Steps

### Step 1: <title>
**Status:** pending
**Started:** —
**Completed:** —
**Files:**
- Create: `exact/path/to/file.py`
- Modify: `exact/path/to/existing.py`
- Test: `tests/exact/path/to/test.py`

<Detailed instructions:>
1. What to implement (exact code or precise description)
2. What commands to run for verification
3. Expected results

<!-- Tag claims about external reality as [FACT: <source-id>] (id must be in ## Sources);
     choices as [DECISION]; unverified guesses as [ASSUMPTION: needs-verification].
     Do NOT embed invented values/enums/copy. -->

#### Assertions
- file_exists: `src/new_module.py`
- file_contains: `src/config.py` → `FEATURE_FLAG_NAME`
- command_succeeds: `python -m py_compile src/new_module.py`

#### Verification
- **Gemini:** —
- **Groq:** —
- **Provenance:** — (n/a unless step produces facts/values/copy)
- **Reworks:** 0

---

### Step 2: <title>
**Status:** pending
**Started:** —
**Completed:** —
**Files:**
- ...

<instructions>

#### Assertions
_(optional — omit if no automated checks needed for this step)_

#### Verification
- **Gemini:** —
- **Groq:** —
- **Reworks:** 0

---

## Plan Compliance

### Final Verification
- command_succeeds: `pytest tests/ -x -q`
- command_succeeds: `ruff check .`
- file_exists: `src/feature.py`
- file_contains: `src/__init__.py` → `from .feature import`

### Audit Results
- **Tests re-run:** —
- **Gemini (completeness):** —
- **Groq (scope):** —
- **Compliance rate:** —
- **Verdict:** —

---

## Analytics

| Metric | Value |
|--------|-------|
| Total steps | — |
| Completed | — |
| Reworks required | — |
| Scope violations caught | — |
| Total duration | — |
| Avg step duration | — |
```

## Step Status Values

- `pending` — not started
- `in-progress` — currently being implemented
- `done` — implemented and verified
- `rework` — verification failed, being fixed
- `skipped` — user chose to skip

## Verification Result Values

- `—` — not yet verified
- `pass` — verification passed
- `pass (assertions: N/N)` — passed with all assertions confirmed
- `rework: <reason>` — verification failed with reason
- `rework: assertion failed — <assertion>` — specific assertion did not pass
- `pass (after N reworks)` — passed after rework cycles

## Assertion Types (v1)

| Type | Syntax | Passes when |
|------|--------|-------------|
| `file_exists` | `file_exists: \`path\`` | File exists on disk |
| `file_contains` | `file_contains: \`path\` → \`pattern\`` | File content matches pattern (regex or literal) |
| `command_succeeds` | `command_succeeds: \`cmd\`` | Command exits with code 0 |

Notes:
- `#### Assertions` section is OPTIONAL in every step — plans without it work exactly as before
- `## Plan Compliance` section is OPTIONAL — omit entirely for simple plans
- `symbol_exists` is intentionally excluded from v1 — use `file_contains` with a regex pattern instead

## Examples

### Step without assertions (backward-compatible)

```markdown
### Step 1: Update README
**Status:** done
**Files:**
- Modify: `README.md`

Update the installation section with new uv instructions.

#### Verification
- **Gemini:** pass
- **Groq:** pass
- **Reworks:** 0
```

### Step with assertions

```markdown
### Step 2: Add feature module
**Status:** done
**Files:**
- Create: `src/feature.py`
- Modify: `src/__init__.py`

Implement the Feature class with `.run()` method. Export it from `__init__.py`.

#### Assertions
- file_exists: `src/feature.py`
- file_contains: `src/feature.py` → `class Feature`
- file_contains: `src/__init__.py` → `from .feature import Feature`
- command_succeeds: `python -m py_compile src/feature.py`

#### Verification
- **Gemini:** pass (assertions: 4/4)
- **Groq:** pass
- **Reworks:** 0
```

### Plan without Plan Compliance (simple plan)

```markdown
## Steps

### Step 1: ...

---

## Analytics
```

### Plan with Plan Compliance

```markdown
## Steps

### Step 1: ...

---

## Plan Compliance

### Final Verification
- command_succeeds: `pytest tests/ -x -q`
- command_succeeds: `ruff check .`
- file_exists: `src/feature.py`
- file_contains: `src/__init__.py` → `from .feature import`

### Audit Results
- **Tests re-run:** pass
- **Gemini (completeness):** pass
- **Groq (scope):** pass
- **Compliance rate:** 4/4
- **Verdict:** compliant

---

## Analytics
```

## Naming Convention

Plan files: `YYYY-MM-DD-<topic-slug>.md`

Examples:
- `2026-03-28-auth-migration.md`
- `2026-03-28-api-refactor.md`
- `2026-03-28-add-payments.md`
