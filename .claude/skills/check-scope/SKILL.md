---
name: check-scope
description: "Scope creep detector — finds and optionally removes out-of-scope changes added by AI. Dual-model audit (Gemini + Sonnet) with targeted revert. Use when checking if AI added unwanted changes, verifying scope after implementation, or before committing. Not for full code review (use code-review) or linting (use check)."
user_invocable: true
argument-hint: "[--fix] [task description]"
model: opus
effort: medium
tier: workflow
tools_used: [Read, Edit, Bash, Task, mcp__gemini, mcp__groq, mcp__cerebras, mcp__vector-memory]
rules_consulted: [memory-rules, mcp-health-check, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
produces: [code-edit]
---

# /check-scope — Scope Creep Detector

> v1.2.0 | Dual-model audit: Gemini + Sonnet | Auto-reads /dev sessions | Dynamic model resolution

**Pre-flight model resolution:** follow `skills/shared/preflight-resolution.md`

Checks the diff for changes that were not requested in the task — unnecessary docstrings, unsolicited refactoring, premature abstractions, over-engineering.

## Input

```
/check-scope [options] [task description]

Options:
  --fix       After the report — fix (remove extras) with user confirmation
  --staged    Check only staged changes (git diff --cached)
  --last      Check the last commit (git diff HEAD~1)

Task description:
  Optional description of what was requested. If not provided — the audit works
  on the diff only, looking for typical over-engineering patterns without task context.
```

The `$ARGUMENTS` argument contains options and task description.

---

## Phase 1: COLLECT — Gather diff and context

Orchestrator (Opus) collects input data:

1. **Determine diff mode:**
   - `--staged` → `git diff --cached`
   - `--last` → `git diff HEAD~1`
   - default → `git diff` (unstaged + staged combined: `git diff HEAD`)

2. **Automatic dev session reading (PRIORITY):**
   ```bash
   branch=$(git branch --show-current)
   sanitized=$(echo "$branch" | tr '/' '-')
   ```
   - Check `.claude/dev-sessions/{sanitized}.md`
   - If the file exists and Status = IN_PROGRESS:
     - Extract **Intent** → task description
     - Extract **Base commit** → use for diff: `git diff {base_commit}..HEAD`
     - Extract **Previous Experience** → pass to audit as context
   - This overrides the default diff mode (uses base commit instead of HEAD)

3. **Get diff:**
   ```bash
   # If dev session with base commit exists:
   git diff {base_commit}..HEAD
   # Plus unstaged changes:
   git diff

   # If no dev session:
   git diff HEAD  # or the appropriate variant from flags
   ```

4. **Check if there are changes:**
   - If diff is empty — report "No changes to check" and stop

5. **Determine task description** (in priority order):
   1. `$ARGUMENTS` argument (if explicitly provided, with flags removed)
   2. Dev session Intent (from `.claude/dev-sessions/{branch}.md`)
   3. `compact-context.md` (if exists — try to extract the current task)
   4. Not provided — audit works on diff patterns only

6. **Search for scope creep patterns from Vector Memory:**
   ```
   vm_search(query="scope creep patterns", memory_type="lesson", top_k=3)
   ```
   Pass found lessons to the audit prompt as additional context.

---

## Phase 2: AUDIT — Triple-model audit

Run three auditors — Gemini + Groq in parallel, then Sonnet judges all results.
**Fallback chains:** see `skills/shared/fallback-chains.md` — Gemini→Mistral, Groq→Cerebras.

### 2a. Gemini Auditor (via MCP) (fallback: Mistral-large)

Use `mcp__gemini__gemini_analyze` with the prompt:

```
You are a code review auditor focused on SCOPE CREEP detection.

TASK (what was requested):
{task_description OR "Not specified — analyze diff for typical over-engineering patterns"}

DIFF:
{git_diff}

Find ALL changes that appear to be OUT OF SCOPE — things the developer added "from themselves"
that were NOT part of the task. Look for these categories:

1. DOCSTRING — Added/modified docstrings or comments to code not related to the task
2. REFACTOR — Renamed variables, restructured code, moved functions — outside task scope
3. ERROR_HANDLING — Added try/catch, validation, fallbacks that weren't requested
4. ABSTRACTION — Created helpers, utilities, base classes for one-time operations
5. TYPE_HINTS — Added type annotations to code not being changed for the task
6. STYLE — Formatting changes, import reordering in files not related to the task
7. FEATURE — Added unrequested features, flags, configuration options
8. COMPAT — Backwards-compatibility shims, re-exports, deprecated aliases

For EACH finding, provide:
- category (one of above)
- file path
- line range (from diff)
- description (what was added and why it's out of scope)
- confidence: HIGH (clearly unnecessary) | MEDIUM (likely unnecessary) | LOW (borderline)

If the task description is provided, be strict: anything not directly needed for the task is a finding.
If NO task description, only flag clear over-engineering patterns (confidence HIGH/MEDIUM only).

Return JSON array:
[{"category": "...", "file": "...", "lines": "...", "description": "...", "confidence": "HIGH|MEDIUM|LOW"}]

If no findings — return empty array [].
```

### 2b. Groq/Llama Auditor (via MCP, parallel with Gemini) (fallback: Cerebras)

Use `mcp__groq__chat_completion` with the same scope creep detection prompt:

```
mcp__groq__chat_completion(
  model="{default_groq}",
  temperature=0.3,
  max_completion_tokens=2000,
  messages=[{
    role: "user",
    content: "<same auditor prompt as Gemini 2a — substitute task_description and git_diff>"
  }]
)
```

Returns the same JSON format as Gemini: `[{"category": "...", "file": "...", "lines": "...", "description": "...", "confidence": "HIGH|MEDIUM|LOW"}]`

**Graceful degradation:** If `mcp__groq__chat_completion` fails — try `mcp__cerebras__chat_completion` with same messages. If both fail — continue with Gemini + Sonnet only. Note "Groq+Cerebras unavailable" in report.

### 2c. Sonnet Auditor + Judge (sub-agent)

```
Task(
  subagent_type="general-purpose",
  model="sonnet",
  max_turns=15,
  description="Scope audit + judge",
  prompt="""
You are a senior code reviewer. Your job is to detect SCOPE CREEP in a diff.

## Your Task

1. AUDIT the diff below — find changes that were NOT requested in the task
2. RECEIVE audit results from Gemini AND Groq/Llama (provided below)
3. JUDGE — cross-reference your findings with both auditors:
   - Finding flagged by 3/3 auditors → CONFIRMED (very high confidence)
   - Finding flagged by 2/3 auditors → HIGH confidence
   - Finding flagged by 1/3 only → LOW confidence (borderline, user decides)
   - Remove false positives (changes that ARE necessary for the task even if not explicitly requested)

## Important Rules

- Changes that are NECESSARY side-effects of the task are NOT scope creep
  (e.g., updating imports after moving a function IS necessary)
- Fixing a bug you noticed while working IS scope creep (unless the task is "fix bugs")
- Adding error handling for the NEW code you wrote is OK; adding it to EXISTING unrelated code is scope creep
- Renaming variables in code you're modifying for the task is borderline; renaming in unrelated code is scope creep

## Task Description
{task_description OR "Not specified — analyze for typical over-engineering patterns"}

## Git Diff
```diff
{git_diff}
```

## Gemini Audit Results
```json
{gemini_audit_json}
```

## Groq/Llama Audit Results
```json
{groq_audit_json OR "Groq unavailable — judge with Gemini results only"}
```

## Output Format

Return EXACTLY this format:

### Scope Check Findings

VERDICT: CLEAN | FOUND_ISSUES

| # | File | Lines | Category | Confidence | Description |
|---|------|-------|----------|------------|-------------|
(table of confirmed findings, sorted by confidence DESC)

### Summary
- Total findings: N
- HIGH confidence: N (clearly out of scope)
- MEDIUM confidence: N (likely out of scope)
- LOW confidence: N (borderline, user should decide)

### Recommendations
(For each HIGH/MEDIUM finding — specific instruction what to revert/remove.
Include the exact code to remove or the original code to restore from diff context.)

---
GUARDRAILS: Aim to complete in 10-12 turns. Cross-reference both audits carefully.

---
**Status:** COMPLETE | PARTIAL
**Summary:** [what was done]
**If PARTIAL — Next Steps:** [what's missing]
"""
)
```

**Recommended flow:**
1. Gemini audit + Groq audit → run in parallel (single message, two tool calls) → get two JSON arrays
2. Sonnet audit+judge → get final report (with both Gemini and Groq input)

If Groq is unavailable → Sonnet judges with Gemini results only (dual-model fallback).

---

## Phase 3: REPORT — Show Results

Orchestrator shows the user the report from the Sonnet judge.

Output format:

```
## Scope Check Report

### Verdict: {CLEAN ✅ | FOUND ISSUES ⚠️}

| # | File | Lines | Category | Confidence | Description |
|---|------|-------|----------|------------|-------------|
| 1 | path/to/file | 45-52 | DOCSTRING | HIGH | Added JSDoc to untouched function |
| ... |

### Summary
- Checked: N files, M lines changed
- Findings: X total (H high, M medium, L low)

### Recommendations
1. [specific revert instructions]
...
```

If **CLEAN** — output only: `Scope Check: ✅ CLEAN — no out-of-scope changes detected`

---

## Phase 4: FIX (only with --fix)

If `--fix` is specified AND there are findings with HIGH/MEDIUM confidence:

1. **Show report** (Phase 3)
2. **Ask for confirmation** via AskUserQuestion:
   - "Remove N found out-of-scope changes? (HIGH: X, MEDIUM: Y)"
   - Options: "Fix all HIGH+MEDIUM", "Fix only HIGH", "Skip"
3. **If confirmed** — run Sonnet fixer sub-agent:

```
Task(
  subagent_type="general-purpose",
  model="sonnet",
  max_turns=15,
  description="Scope fix: revert OOS",
  prompt="""
You are a precise code editor. Your job is to REVERT specific out-of-scope changes.

## Rules
- ONLY remove/revert the changes listed below
- Do NOT modify anything else
- Use the diff context to understand what the original code looked like
- If removing a change would break the code — flag it and skip, don't break things
- After each fix, verify the file is still syntactically valid

## Changes to Revert
{list of findings to fix with file paths, line numbers, and specific instructions}

## Original Diff (for reference)
```diff
{git_diff}
```

For each fix:
1. Read the file
2. Apply the targeted revert using Edit tool
3. Confirm the fix

---
GUARDRAILS: Aim to complete in 10-12 turns. Be surgical — only touch what's listed.

---
**Status:** COMPLETE | PARTIAL
**Summary:** [what was reverted]
**If PARTIAL — Next Steps:** [what couldn't be reverted and why]
"""
)
```

4. **Show result:**
```
### Fix Applied
- Reverted: N changes
- Skipped: M (would break code)
- Run `git diff` to review
```

---

## Error Handling

- If diff is too large (>50KB) — warn the user, suggest `--staged` or `--last`
- If Gemini MCP is unavailable — Sonnet performs solo audit (without cross-validation), note in report
- If Groq MCP is unavailable — dual audit continues (Gemini + Sonnet), note in report
- If Sonnet sub-agent returned PARTIAL — show partial results, notify
- If `--fix` fails on a file — skip that file, continue with the rest

---

## Categories Reference

| Category | What to look for | Examples |
|----------|------------------|----------|
| DOCSTRING | Docstrings/comments to code that wasn't touched | JSDoc, Python docstring, `// comment` in untouched functions |
| REFACTOR | Renaming, restructuring outside scope | Renamed variables in unrelated code, moved functions |
| ERROR_HANDLING | Unnecessary error handling | try/catch around safe code, validation for impossible scenarios |
| ABSTRACTION | Premature abstractions | Helper for a one-time operation, base class for a single child |
| TYPE_HINTS | Added type annotations | Type hints in existing code that wasn't modified |
| STYLE | Formatting, imports | Import reordering, whitespace changes in untouched files |
| FEATURE | Unsolicited features | Feature flags, extra config options, unrequested functionality |
| COMPAT | Backwards-compat shims | Re-exports, deprecated aliases, unused `_old` variables |

---

## Sub-Agent Guardrails

All sub-agents have guardrails (details: `ORCHESTRATOR-GUARDRAILS.md`):
- **Hard limit:** `max_turns` on each Task() call
- **Soft limit:** prompt instruction "aim to complete in X turns"
- **Status reporting:** each agent returns Status: COMPLETE | PARTIAL

| Agent | Model | max_turns | Soft limit |
|-------|-------|-----------|------------|
| Gemini auditor | gemini (MCP) | N/A | single call |
| Sonnet auditor+judge | sonnet | 15 | 10-12 |
| Sonnet fixer | sonnet | 15 | 10-12 |

---


> **Verification pattern:** This skill uses the multi-model audit pattern from `skills/shared/multi-model-audit.md`.

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
