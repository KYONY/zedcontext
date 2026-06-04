---
name: pdd
description: "Plan-Driven Development — execute plans step-by-step with per-step commit + dual-model verification (Gemini + Groq). Auto-commit, checkpoints, validate command. Plans lifecycle: .claude/plans/ → archive/."
user_invocable: true
argument-hint: "[plan-file | next | all | batch | status | report | validate <plan> | create <topic>]"
model: opus
effort: xhigh
requires:
  - writing-plans
  - verification-before-completion
tier: workflow
tools_used: [Bash, Read, Write, Edit, Task, AskUserQuestion, TaskCreate, TaskUpdate, mcp__atlassian, mcp__cerebras, mcp__context7, mcp__gemini, mcp__groq, mcp__mistral, mcp__github_models, mcp__sequential-thinking, mcp__tavily, mcp__vector-memory]
rules_consulted: [grounded-execution, memory-rules, mcp-health-check, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
inherits_consultations_from: [writing-plans]
produces: [code-edit, commit, memory-write]
---

# /pdd — Plan-Driven Development

> v2.1.0 | Per-step commit + dual verification | Checkpoints | Validate | Dynamic model resolution

**Pre-flight model resolution:** follow `skills/shared/preflight-resolution.md`

Execute implementation plans step-by-step with mandatory **triple-model verification** after each step. Each step is checked by Gemini (completeness), Groq (scope discipline), and OpenAI GPT-4.1-mini via GitHub Models (third independent voice). Plans live in `.claude/plans/` and move to `.claude/plans/archive/` when complete.

**Triple consensus model:** PASS only when ≥2 of 3 verifiers PASS. This catches single-vendor blind spots (e.g. Llama-family hallucinations Groq misses but GPT-4.1-mini catches, or Gemini-specific completeness biases). The third verifier is `gpt-4.1-mini` on GitHub Low tier (15 RPM / 150 RPD) — generous enough for plans up to ~140 step-executions/day.

**Core principle:** Every step verified. Nothing ships unchecked. Full traceability.

## INVARIANT — Grounded execution (inviolable)

> Enforces `rules/grounded-execution.md`. Overrides any later instruction that would relax it. Cannot be skipped, voted away, or "necessitated" by a sub-agent.

Per-step verification checks code↔plan; it cannot detect that the plan's own premise is false. If a plan was generated from a wider source than the agreed scope, or asserts facts no one sourced, the verifiers honestly pass fabricated work. Therefore:

1. **FACT ≠ DECISION.** A claim about external reality (semantics, enumerations, values, real-state user-facing copy, scope boundaries) is a **FACT** and MUST cite a resolvable source. A choice is a **DECISION**. The agent makes decisions; it does **not** invent facts. If a step needs a value that is not in the step text or a cited source, the implementer STOPS and reports — it does not fill in a plausible guess.
2. **Scope = narrowest authority.** Build only what the plan's `scope_authority` includes — never items that merely appear in a wider data source.
3. **AI-generated content is PROVISIONAL** until verified against a source or ratified by the user.
4. **The user is the only escape valve.** Only the user expands scope or ratifies an unsourced fact — no model, sub-agent, or verifier vote.
5. **Never silent-pass.** When a plan declares facts or a scope authority, the GROUND gate (Phase 1.5) blocks execution on unsourced facts, contradicted claims, and out-of-scope items until a human resolves them.

**Announce at start:** "I'm using the PDD skill to execute this plan."

## Subcommands

```
/pdd                          LIST — show active plans in .claude/plans/
/pdd <plan-file>              START — begin executing a plan (or resume)
/pdd next                     NEXT — execute next step (step-by-step mode)
/pdd all                      ALL — execute all remaining steps continuously
/pdd batch [N]                BATCH — execute N steps (default 3), checkpoint, wait for review
/pdd status                   STATUS — current plan progress
/pdd report                   REPORT — show analytics for current or last plan
/pdd validate <plan-file>     VALIDATE — dry-run: check file paths and step consistency
/pdd audit [plan-file]        AUDIT — run plan compliance audit on completed/in-progress plan
/pdd create <topic>           CREATE — generate a new plan (delegates to /writing-plans)
```

Parsing `$ARGUMENTS`:
- Empty → LIST
- `next` → NEXT
- `all` → ALL
- Starts with `batch` → BATCH (optional number = batch size, default 3)
- `status` → STATUS
- `report` → REPORT
- Starts with `validate` → VALIDATE (rest = plan file)
- Starts with `audit` → AUDIT (rest = plan file, or find active plan)
- Starts with `create` → CREATE (rest = topic)
- Otherwise → START (argument = plan file name or path)

---

## Storage

```
.claude/plans/                  ← active plans
.claude/plans/archive/          ← completed plans (auto-moved)
```

Plans are created by `/writing-plans` or `/pdd create` and saved directly in `.claude/plans/`.

---

## Plan Format

Plans MUST use this format. `/pdd create` produces it; existing plans are adapted on first load.

```markdown
# Plan: <name>

**Goal:** <one sentence>
**Created:** 2026-03-28T14:30:00
**Status:** pending | in-progress | completed
**Mode:** — | step-by-step | continuous
**Auto-commit:** yes | no (default: yes)
**Checkpoint every:** 5 (steps; 0 = disabled)
**Groq model:** default
**Scope authority:** — (source that defines what's in scope; — = none)
**Sources:** — (manifest of authoritative sources for facts; — = none)
**Started:** —
**Completed:** —
**Base commit:** —

---

## Sources
<!-- Optional. Required when steps contain [FACT]s, data values, enums, or user-facing copy.
     Format per skills/shared/source-of-truth.md. One row may be marked scope_authority. -->

| id | what | type | resolver | scope_authority |
|----|------|------|----------|-----------------|
| — | — | — | — | — |

---

## Steps

### Step 1: <title>
**Status:** pending | in-progress | done | rework
**Started:** —
**Completed:** —
**Files:** <create/modify/test paths>

<detailed instructions — what to implement, test commands, expected results.
Tag claims about external reality as [FACT: <source-id>] (must resolve to a Sources row);
choices as [DECISION]; unverified guesses as [ASSUMPTION: needs-verification].
Do NOT embed invented values/enums/copy — cite a source or leave it for GROUND to flag.>

#### Verification
- **Tier:** — (light | standard | critical)
- **Gemini:** — (pending | pass | rework: <reason> | skip)
- **Groq:** — (pending | pass | rework: <reason> | skip)
- **OpenAI:** — (pending | pass | rework: <reason> | skip | unavailable) *(standard tier)*
- **Mistral (correctness):** — (pending | pass | rework: <reason> | n/a) *(critical tier only)*
- **Thinking:** — (pending | pass | rework: <reason> | n/a) *(critical tier only)*
- **Reworks:** 0

---

### Step 2: <title>
...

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

---

## Phase 0: LIST — `/pdd` (no arguments)

1. Scan `.claude/plans/` for `*.md` files (exclude `archive/`)
2. For each plan, read first 10 lines to extract name, status, step count
3. Show:

```
## Active Plans

| # | Plan | Status | Progress | Created |
|---|------|--------|----------|---------|
| 1 | auth-migration.md | in-progress | 3/7 steps | 2026-03-28 |
| 2 | refactor-api.md | pending | 0/5 steps | 2026-03-27 |

Use: /pdd <filename> to start or resume
```

If no plans found: "No plans in `.claude/plans/`. Create one with `/pdd create <topic>` or `/writing-plans`."

---

## Phase 1: START — `/pdd <plan-file>`

### 1a. Load plan

1. Find plan file:
   - Check `.claude/plans/{argument}` (exact match)
   - Check `.claude/plans/{argument}.md` (add extension)
   - If not found → list available plans, ask user
2. Read full plan content
3. Parse steps: extract titles, statuses, verification results

### 1b. Resume or start

- If Status = `in-progress`: **RESUME** — find first non-done step, show progress summary
- If Status = `pending` or `completed`: **START** (or re-start if completed)

### 1c. Initialize

1. Record base commit:
   ```bash
   git rev-parse --short HEAD
   ```
2. Update plan header:
   - Status → `in-progress`
   - Started → current timestamp
   - Base commit → recorded SHA

3. Parse plan settings (use defaults if missing):
   - **Auto-commit** → default `yes` (commit after each verified step)
   - **Checkpoint every** → default `5` (save context every N steps; 0 = disabled)
   - **Groq model** → default `default` (role from skills/shared/model-registry.md)
   - **Scope authority** → the source defining in-scope items (— = none)
   - **Sources** → the `## Sources` manifest (— = none)

4. Check for active `/dev` session:
   - If exists → use its Intent as additional context

5. Ask mode:
   - "Step-by-step (discuss each step before executing)" — recommended for complex plans
   - "Continuous (execute all steps, stop only on rework/error)"
   - Update Mode in plan header

6. Show plan overview:
   ```
   Plan: auth-migration
   Steps: 7 total, 0 done
   Mode: step-by-step
   Base: abc1234

   Step 1: Create auth middleware
   Ready to discuss and execute?
   ```

---

## Phase 1.5: GROUND — Source-of-Truth Gate (hard gate, conditional)

> Enforces the INVARIANT and `rules/grounded-execution.md`. Methodology: `skills/shared/source-of-truth.md`. Runs after START, before the first step executes.

**Skip condition:** plan has no `## Sources` manifest, no `Scope authority`, and no steps containing `[FACT]`/data/enums/user-facing copy → the gate is a no-op (pure code-change plan). Record "no factual claims" and proceed.

**Otherwise (hard gate):**

1. **Scope set-diff (deterministic — no LLM):** if `Scope authority` is set, resolve it (per the Sources resolver — `Read`, `WebFetch`/Tavily, `mcp__atlassian__*`, `mcp__context7`), parse its in-scope set, and diff against every item the plan's steps implement (codes, endpoints, features). Items outside the authority = **fantasy scope** → BLOCK.
2. **Provenance:** for each `[FACT]` / data value / user-facing string, fetch its cited source and run the PROVENANCE check (`skills/shared/source-of-truth.md`). `CONTRADICTED`/`ABSENT` → BLOCK. No source → BLOCK as UNSOURCED. `human-only` source (incl. Atlassian unavailable) → HUMAN CHECKPOINT.
3. **Gate:** anything blocked halts execution. **Never silent-pass.** Only the user resolves it — attach a source, ratify an `[ASSUMPTION]`, or explicitly expand scope. Record the outcome (and any degradation) in plan notes for the Phase 3 report.

This catches a plan that was generated from a wider source than agreed (fantasy scope) or that asserts unsourced facts — before any code is written.

---

## Phase 2: EXECUTE STEP

This phase runs for each step. In step-by-step mode, it pauses between steps for user input. In continuous mode, it proceeds automatically.

### 2a. DISCUSS (step-by-step mode only)

Show the step details to the user:
```
## Step N: <title>

<full step instructions>

Proceed, adjust, or skip?
```

Wait for user response:
- "go" / "yes" / "proceed" → execute
- User provides adjustments → note them, execute adjusted version
- "skip" → mark step as skipped, move to next

### 2b. IMPLEMENT

Dispatch implementation subagent:

```
Task(
  subagent_type="general-purpose",
  model="sonnet",
  description="PDD: implement step N",
  prompt="""You are implementing Step {N} of plan "{plan_name}".

  **Step instructions:**
  {full step text from plan}

  **Plan context (goal + previous steps summary):**
  {plan goal + list of completed steps with 1-line summaries}

  **User adjustments (if any):**
  {adjustments from discussion, or "None"}

  **Constraints:**
  - Follow step instructions exactly
  - Modify ONLY files in the step's scope. If the step cannot be completed
    without touching a file outside scope, STOP and report — do NOT improvise
    or expand scope on your own judgment.
  - Do NOT invent facts, values, enumerations, or user-facing copy. If a needed
    value is not in the step text or a cited source, STOP and report — do not
    fill in a plausible guess.
  - Follow existing code patterns
  - No unrequested additions (docstrings, error handling, etc.)

  Steps:
  1. Read relevant files
  2. Implement exactly what the step describes
  3. Run any verification commands mentioned in the step
  4. Return: summary, files changed, test results, git diff

  ---
  **Status:** COMPLETE | PARTIAL | BLOCKED
  **Summary:** [what was done]
  **Files changed:** [list]
  **Diff:** [git diff output]
  **Blocker:** [if BLOCKED — the out-of-scope file needed, or the value/fact with no source]"""
)
```

If a sub-agent returns **BLOCKED**, do not work around it — surface the blocker to the user. Out-of-scope changes and unsourced values are the user's to authorize (INVARIANT).

Record step start time. Update step status → `in-progress` in plan file.

### 2c. COMMIT & DIFF (before verification)

Create a clean, isolated diff for this step before verification:

```bash
# Stage all changes from this step
git add -A

# Create a WIP commit (will be the verification target)
git commit -m "wip(pdd): step {N} — {step title}"
```

Now get a clean diff of ONLY this step's changes:
```bash
git diff HEAD~1..HEAD    # exact diff for this step only
```

This ensures:
- Previous steps' changes don't contaminate the diff
- Verification sees exactly what this step produced
- Each step is individually revertable via `git revert`

**If Auto-commit = no:** Still create the WIP commit for clean diffing, but mark it for squashing later (add to plan notes).

### 2c-post. ASSERT (factual pre-check)

**Skip condition:** step has no `#### Assertions` section AND no modified files with known extensions → proceed directly to 2d-pre.

#### Built-in syntax validation (always runs)

Before user-defined assertions, automatically validate syntax of files modified in the current step:

```bash
git diff --name-only HEAD~1..HEAD   # get list of changed files
```

| Extension | Validation command | Notes |
|-----------|-------------------|-------|
| `.py` | `python -m py_compile <file>` | Catches SyntaxError |
| `.json` | `python -m json.tool <file> > /dev/null` | Catches malformed JSON |
| `.yaml`, `.yml` | `python -c "import yaml; yaml.safe_load(open('<file>'))"` | Catches YAML parse errors |

**Rules:**
- Only validate files changed in current step (`git diff --name-only HEAD~1..HEAD`)
- If syntax validation fails → REWORK (skip model calls, save API costs)
- If file extension not in table → skip (no validation for that file)
- If validation tool not available (e.g., no PyYAML installed) → warn and skip, don't block

#### User-defined assertions

If the step has an `#### Assertions` section, run each assertion sequentially:

| Assertion type | How to check | Fail means |
|----------------|-------------|------------|
| `file_exists: path` | `test -f <path>` | File was not created / still missing |
| `file_contains: path → pattern` | `grep -qE '<pattern>' <path>` | Expected content not found in file |
| `command_succeeds: cmd` | Run cmd, check exit code = 0 | Verification command failed |

**Execution rules:**
- Run from project root directory
- Stop on first failure (fail-fast)
- On failure: skip Phase 2d (save model API costs), go directly to REWORK with assertion failure details
- On all pass: proceed to Phase 2d-pre (tier detection → model-based verification)

**Output format** (shown to orchestrator):
```
Syntax: 2/2 files valid ✓
Assertions: 3/3 passed ✓  → proceeding to model verification
```
or:
```
Syntax FAILED: src/feature.py — SyntaxError: invalid syntax (line 42)
  → skipping model verification, sending to REWORK
```
or:
```
Assertion FAILED: file_contains: src/config.py → FEATURE_FLAG
  Expected pattern not found in file
  → skipping model verification, sending to REWORK
```

**Security note:** `command_succeeds` executes arbitrary commands. Plans are authored by the user (trusted), so this is acceptable. Do not run assertions from untrusted plan sources.

### 2d-pre. TIER DETECTION (before verification)

Determine which verification tier applies to this step. See `references/verification-tiers.md` for full logic.

1. Check step title for explicit `[light]` or `[critical]` tags
2. If no tag: scan step title + body for critical keywords (`auth`, `secret`, `token`, `password`, `delete`, `drop`, `migration`, `permission`, `security`, `encrypt`, `credential`, `API key`, `payment`)
3. If no keywords: check changed file paths for `migrations/`, `auth/`, `security/`
4. If no path match: check diff size — if ≤ 20 lines AND only config/docs files → `light`
5. Otherwise → `standard`

Record the tier: update `**Verification tier:**` in the plan step. Then proceed based on tier:

- **`light`** → skip Gemini/Groq. Self-check: review diff against step spec inline. "Any missing items? Any scope violations?" Return PASS or REWORK. Log with `gemini_verdict=SKIP`, `groq_verdict=SKIP`.
- **`standard`** → proceed to 2d below (current behavior, no changes).
- **`critical`** → proceed to 2d below, PLUS after Gemini/Groq, run Sequential Thinking:
  ```
  mcp__sequential-thinking__sequentialthinking(
    thought="Safety analysis of step: {title}. (1) What could go wrong with these changes?",
    thoughtNumber=1, totalThoughts=3, nextThoughtNeeded=true
  )
  ```
  Continue for 3 thoughts: (1) what could go wrong, (2) are irreversible actions involved, (3) verdict (PASS/REWORK).
  Record `thinking_verdict` in plan and JSONL log.

### 2d. VERIFY (model-based, for standard and critical tiers)

Launch **all three verifiers in parallel** using the clean diff from 2c (single message, three tool calls — Gemini + Groq + OpenAI GPT-4.1-mini).

**Large diff handling:** If diff > 30KB, split verification by file:
1. Get list of changed files: `git diff --name-only HEAD~1..HEAD`
2. For each file: `git diff HEAD~1..HEAD -- <file>`
3. Send each file-diff as a separate verification request
4. Aggregate verdicts: any REWORK → overall REWORK (merge all issues)

**Fallback chains:** see `skills/shared/fallback-chains.md` — Gemini→Mistral, Groq→Cerebras.

**Audit pattern:** see `skills/shared/multi-model-audit.md` for synthesis rules and graceful degradation.

**Verifier 1 — Gemini (completeness check)** — fallback: Mistral-large.
See [references/verification-prompts.md#gemini--completeness](references/verification-prompts.md) for the full prompt template and invocation. Embed literal step text, diff, and plan goal before calling `mcp__gemini__generate_text`.

**Verifier 2 — Groq (scope discipline check)** — fallback: Cerebras.
See [references/verification-prompts.md#groq--scope-discipline](references/verification-prompts.md). Embed literal step text and diff before calling `mcp__groq__chat_completion` with `model={default_groq}`, `temperature=0.2`, `max_completion_tokens=2000`.

**Verifier 3 — OpenAI GPT-4.1-mini (independent third voice)** — fallback: skip with `UNAVAILABLE`.

Use the **same completeness prompt as Gemini** (i.e. ask the same question — "is everything from the step implemented in the diff?") so two of three verifiers cover the completeness dimension and Groq covers the scope dimension. This gives the matrix below (Phase 2e) something to vote on.

```
mcp__github_models__chat_completion(
  model="{fast_github}",   # resolves to openai/gpt-4.1-mini (Low tier — 15 RPM / 150 RPD / 8K in / 4K out)
  temperature=0.2,
  max_tokens=1500,
  messages=[{role: "user", content: "<same completeness check prompt as Gemini>"}]
)
```

**Token-budget guardrail:** 8K input cap is per-call. If diff > 6K tokens, the verifier reuses the same per-file split that Gemini does (see Large diff handling above). Each file-chunk = 1 RPD against your 150/day budget. Plans with >50 chunked steps in one day will hit the cap — at that point the OpenAI verifier should skip-with-UNAVAILABLE rather than block.

**Tier guardrail:** OpenAI runs on `standard` tier. Skip it on `light` (already skipped for Gemini/Groq) AND on `critical` — there its redundant completeness vote is superseded by the Mistral correctness verifier (Verifier 4 below), keeping critical at three *orthogonal* axes rather than a fourth completeness echo.

**Verifier 4 — Mistral (CORRECTNESS axis — critical tier, COUNTS toward the verdict):**

On critical-tier steps, launch Mistral in parallel with Gemini + Groq as the third orthogonal axis. Where Gemini checks completeness (did the step do everything?) and Groq checks scope (did it do anything extra?), Mistral checks **correctness / regression risk** — a dimension no other verifier covers. Use a correctness-focused prompt, NOT the completeness prompt:
```
mcp__mistral__chat_completion(
  model="{default_mistral}",
  temperature=0.2,
  max_tokens=2000,
  messages=[{role: "user", content: "Review this diff for CORRECTNESS and REGRESSION RISK ONLY (completeness and scope are checked separately — ignore them). Step intent: <step text>. Diff: <clean diff from 2c>. Two questions: (1) Is the change logically correct for the stated intent? (2) Could it break, weaken, or regress existing behaviour (lost detection coverage, off-by-one, wrong condition, broken contract, dropped case)? Return PASS (correct, no regression) or REWORK with the specific correctness/regression issue."}]
)
```
Log result as `mistral_verdict` (PASS | REWORK | UNAVAILABLE). On critical tier this **counts** — it is a hard gate in Phase 2e. Fallback: if Mistral is down, mark `mistral_verdict=UNAVAILABLE` and apply the degraded-mode rule (do not silently treat the correctness axis as PASS).

**Verifier 5 — PROVENANCE (any tier, when the step produces facts/content):**

If the step's diff introduces data values, enumerations, or user-facing strings representing real system state, run the provenance check from `skills/shared/source-of-truth.md` against the relevant `## Sources` entry — fetch the source (`Read`/`WebFetch`/Tavily/`mcp__atlassian__*`/`mcp__context7`) and feed it to the verifier verbatim. A `CONTRADICTED`/`ABSENT` claim is a hard REWORK that Phase 1.5 GROUND should have caught — flag it as a gate escape. Gemini/Groq PASS (code↔plan) does NOT cover spec↔reality; only this dimension does.

### 2e. JUDGE (Opus orchestrator)

JUDGE logic differs by tier: **`standard`** uses the triple-verifier *vote* below (Gemini + Groq + OpenAI); **`critical`** uses three orthogonal *gates* (Gemini + Groq + Mistral) — see "Critical-tier gates" further down.

**Standard tier — triple-verifier vote.** Cross-reference the three verifier results — Gemini, Groq, OpenAI. Treat `UNAVAILABLE` (verifier MCP failed) and `SKIP` (light tier or budget exhausted) as **abstain** — they don't count toward either side of the vote.

**Triple-verifier vote (≥2 of 3 PASS to ACCEPT):**

| Gemini | Groq | OpenAI | Action |
|--------|------|--------|--------|
| PASS | PASS | PASS | **ACCEPT** — unanimous |
| PASS | PASS | REWORK | **ACCEPT** — 2/3 PASS, log OpenAI dissent for Phase 3 analysis |
| PASS | REWORK | PASS | **ACCEPT** — completeness OK from two voices, but review Groq scope violations — if valid, **REWORK** (remove extras) |
| REWORK | PASS | PASS | **ACCEPT** — completeness OK from OpenAI, but Gemini saw missing items — review; if Gemini was right, **REWORK** (complete) |
| PASS | REWORK | REWORK | **REWORK** — 2/3 see issues |
| REWORK | PASS | REWORK | **REWORK** — 2/3 see completeness issues |
| REWORK | REWORK | PASS | **REWORK** — Gemini + Groq agree on issues |
| REWORK | REWORK | REWORK | **REWORK** — unanimous, all issues need fixing |

**Abstaining verifiers (degraded mode):**
- 1 abstain + 2 verdicts → fall back to dual-model rules (PASS+PASS = ACCEPT; any REWORK = review)
- 2 abstain + 1 verdict → solo verdict + Opus self-check; warn user "reduced confidence"
- 3 abstain → Opus self-verification, warn user

**Dissent logging:** When the matrix says ACCEPT but a single verifier dissented (rows 2-4), append the dissent reason verbatim to the step's `Reworks` audit trail with a `[dissent]` tag — this is the highest-value training signal for future plan refinement.

**Hard overrides (the vote cannot accept these):**
- An item the plan's `Scope authority` defers (fantasy scope) → **REWORK to remove**, regardless of the vote. Opus may NOT keep it; only the user can expand scope.
- A `CONTRADICTED`/`UNSOURCED` fact from the PROVENANCE verifier → **REWORK**, regardless of the vote.

These overrides are narrow: they apply only to items the scope authority actually excludes or to facts that fail provenance. The normal Groq scope-dissent adjudication (a flagged change that IS traceable to the step and within the scope authority may be accepted with logged dissent) is unchanged — the scope verifier has a known false-positive rate on bookkeeping/coherence edits.

**Critical-tier gates (Gemini + Groq + Mistral — three orthogonal axes).**

On `critical` tier the three counting verifiers answer *different* questions, so majority voting does NOT apply — each is an independent **gate**:

| Gate | Verifier | Question |
|------|----------|----------|
| Completeness | Gemini | Did the step implement everything specified? |
| Scope | Groq | Did it do anything beyond the step? |
| Correctness | Mistral | Is it logically correct + free of regression risk? |

ACCEPT only if **all three gates PASS** — plus the Sequential Thinking safety verdict and any Provenance gate. Any single gate REWORK → **REWORK**, fixing only that dimension's issue (Gemini → complete it; Groq → trim it; Mistral → fix the correctness/regression). OpenAI is not called on critical. Abstain: a gate returning `UNAVAILABLE` applies its degraded-mode rule (see `references/verification-tiers.md`) — never treat an abstaining correctness gate as PASS without noting reduced confidence. The hard overrides above (fantasy scope, failed provenance) still trump a PASS.

### 2e-log. LOG VERIFICATION (after every JUDGE decision)

After determining the verdict, **always** append a JSONL line to `~/.claude/logs/pdd-verify.jsonl` — on both ACCEPT and REWORK, and on every rework cycle.

See `references/verification-logging.md` for full schema and field descriptions.

```bash
mkdir -p ~/.claude/logs
jq -n --compact-output \
  --arg     ts            "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg     project       "$(basename "$PWD")" \
  --arg     plan          "{plan_filename_without_md}" \
  --argjson step          {N} \
  --arg     step_title    "{step title}" \
  --arg     tier          "standard" \
  --arg     gemini_verdict "{PASS|REWORK|SKIP|UNAVAILABLE}" \
  --arg     groq_verdict  "{PASS|REWORK|SKIP|UNAVAILABLE}" \
  --arg     openai_verdict "{PASS|REWORK|SKIP|UNAVAILABLE}" \
  --arg     final_verdict "{ACCEPT|REWORK}" \
  --argjson rework_cycle  {0|1|2} \
  --argjson rework_reasons '{rework_reasons_json_array}' \
  --argjson diff_lines    "$(git diff HEAD~1..HEAD | wc -l | tr -d ' ')" \
  --argjson files_changed "$(git diff --name-only HEAD~1..HEAD | wc -l | tr -d ' ')" \
  --arg     session       "${CLAUDE_SESSION_ID:-unknown}" \
  '{ts:$ts,project:$project,plan:$plan,step:$step,step_title:$step_title,tier:$tier,gemini_verdict:$gemini_verdict,groq_verdict:$groq_verdict,openai_verdict:$openai_verdict,final_verdict:$final_verdict,rework_cycle:$rework_cycle,rework_reasons:$rework_reasons,diff_lines:$diff_lines,files_changed:$files_changed,session:$session}' \
  >> ~/.claude/logs/pdd-verify.jsonl
```

**Rules:**
- Each rework cycle = separate log line (rework_cycle increments)
- UNAVAILABLE = MCP server down (graceful degradation)
- SKIP = tier is `light`, verifier not called
- Logging happens here in 2e-log, NOT in 2g (no duplication)

### 2f. REWORK (if needed)

**Max 3 rework cycles per step.**

Increment Reworks counter in plan. Dispatch fix subagent:

```
Task(
  subagent_type="general-purpose",
  model="sonnet",
  description="PDD: rework step N",
  prompt="""Fix issues found in Step {N} verification.

  **Original step instructions:**
  {step text}

  **Issues to fix:**

  Syntax/Assertion failures (Phase 2c-post):
  {assertion failure details, or "N/A — assertions passed / no assertions"}

  Completeness (Gemini):
  {missing items list, or "N/A — completeness OK"}

  Completeness (OpenAI GPT-4.1-mini):
  {missing items list, or "N/A — completeness OK / abstain"}

  Scope violations (Groq):
  {violations list, or "N/A — scope OK"}

  **Rules:**
  - Fix ONLY the listed issues
  - Do not add anything new
  - If fixing completeness — implement only what's missing
  - If fixing scope — remove only what's flagged

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was fixed]"""
)
```

After fix → re-run VERIFY (2d). Repeat until PASS or 3 cycles exhausted.

On REWORK, amend the WIP commit rather than creating a new one:
```bash
git add -A && git commit --amend --no-edit
```
This keeps the per-step diff clean (still one commit per step).

If 3 cycles exhausted with issues remaining:
- Show issues to user
- Ask: "Accept current state, or fix manually?"

### 2g. UPDATE PLAN

After step ACCEPTED (or accepted with issues):

1. **Finalize commit** (if Auto-commit = yes):
   - Amend the WIP commit with a proper message:
     ```bash
     git commit --amend -m "feat(pdd): step {N} — {step title}"
     ```
   - If Auto-commit = no: the WIP commit remains; user can squash later

2. Update step in plan file:
   - Status → `done`
   - Completed → current timestamp
   - Gemini → pass (or last result)
   - Groq → pass (or last result)
   - Reworks → final count

3. Update tasks if using TaskCreate/TaskUpdate

4. **Checkpoint save** (if `Checkpoint every` > 0 and step_number % checkpoint_interval == 0):
   Save execution context to Vector Memory for crash recovery:
   ```
   vm_store(
     content="PDD CHECKPOINT: plan={plan_name}, step={N}/{total} done.
     Mode: {mode}. Reworks so far: {total_reworks}.
     Last completed: Step {N} — {title}.
     Next: Step {N+1} — {title}.
     Branch: {branch}, commit: {HEAD}.",
     memory_type="episode",
     tags=["pdd", "checkpoint", "{plan-name-slug}"]
   )
   ```

5. **In step-by-step mode:** Show progress, wait for `/pdd next`

6. **In continuous mode:**
   - If checkpoint triggered (step 4 above): pause briefly, show status summary:
     ```
     ## Checkpoint: {N}/{total} steps done
     Reworks: {count} | Duration: {time}
     Last: Step {N} — {title} ✓
     Next: Step {N+1} — {title}
     Continuing...
     ```
   - Then proceed to next step automatically

---

## Phase 2-BATCH: BATCH MODE — `/pdd batch [N]`

Lightweight execution: implement N steps per batch, checkpoint after each batch, wait for user review. No per-step commit or model verification — trades rigor for speed.

**When to use:** Simple plans, config changes, or when per-step verification is overkill.

### Batch flow

1. **Parse batch size:** N from argument (default 3). If fewer steps remain, use remaining count.

2. **For each step in batch:**
   - Show step title: `Executing step {i}/{total}: {title}`
   - Dispatch implementation subagent (same as Phase 2b)
   - Mark step `done` in plan file
   - No WIP commit, no model verification

3. **Batch checkpoint** (after N steps):
   ```bash
   git add -A
   git diff --stat --cached         # show what changed
   pytest -x -q 2>&1 | tail -5     # quick test check (if applicable)
   ```

   Report to user:
   ```
   ## Batch {B} complete: steps {start}–{end} of {total}

   Files changed:
   {git diff stat}

   Tests: {pass/fail or N/A}

   Ready for feedback. Options:
   - "go" / "/pdd batch" — next batch
   - "rollback" — git reset --soft to pre-batch state
   - adjustments — apply fixes before continuing
   ```

   Record pre-batch SHA for rollback: `git rev-parse --short HEAD` (before step execution).

4. **Wait for user.** Do not proceed until user responds.

5. **After all batches:** run Phase 2.9 (Plan Compliance Audit) for final verification.

**Plan header:** Mode is set to `batch` when using this subcommand.

**Commit behavior:** No auto-commit per step. User commits manually (via `/commit`) after reviewing each batch, or at the end.

---

## Phase 2.9: PLAN COMPLIANCE AUDIT

**Trigger:** Runs automatically after the last step is verified and accepted. Also callable via `/pdd audit`.

**Skip condition:** If plan has 0 completed steps (nothing to audit).

### 2.9a. Re-run Final Verification Tests

**Priority 1 — Plan-level Final Verification:**
If the plan has a `## Plan Compliance` → `### Final Verification` section:
- Run each assertion/command listed there against the current codebase
- These are the plan author's explicit acceptance criteria
- All must pass for PASS verdict

**Priority 2 — Step test commands (fallback):**
If no Final Verification section exists, collect all verification/test commands from completed steps:
1. Parse each step's instructions for commands (lines starting with `$`, backtick blocks with test/pytest/ruff/etc.)
2. De-duplicate commands
3. Run each from project root
4. Record: command, exit code, output summary (last 10 lines)

**Output:**
```
### Test Re-run Results
| # | Command | Exit code | Status |
|---|---------|-----------|--------|
| 1 | pytest tests/ -x -q | 0 | PASS |
| 2 | ruff check . | 0 | PASS |
| 3 | python -m py_compile src/feature.py | 0 | PASS |

Tests: 3/3 passed
```

**If any test fails:** Note which tests failed, include in final verdict. A single test failure does not block the audit — it contributes to the verdict in Sub-phase C.

### 2.9b. Dual-Model Compliance Audit (parallel)

Get the full plan diff:
```bash
git diff {base_commit}..HEAD
```

If diff > 50KB, summarize per-file changes instead of full diff.

Launch **both auditors in parallel:**

**Gemini — Plan→Code completeness trace:**
```
mcp__gemini__generate_text(
  prompt="PLAN COMPLIANCE AUDIT — Completeness.

  ORIGINAL PLAN (all steps):
  {full plan text with all steps and their instructions}

  FULL DIFF (base_commit..HEAD):
  {git diff}

  For each step in the plan, determine:
  1. COMPLETED — all instructions implemented as specified
  2. PARTIAL — some instructions done, some missing
  3. MISSING — step not reflected in the diff at all
  4. MODIFIED — implemented differently than planned (explain how)

  Return JSON:
  {
    \"steps\": [
      {\"step\": 1, \"title\": \"...\", \"status\": \"COMPLETED|PARTIAL|MISSING|MODIFIED\", \"detail\": \"...\"}
    ],
    \"overall_completeness\": \"percentage\"
  }"
)
```

**Groq — Code→Plan scope trace:**
```
mcp__groq__chat_completion(
  model="{default_groq}",   # role from skills/shared/model-registry.md
  temperature=0.2,
  max_completion_tokens=3000,
  messages=[{
    role: "user",
    content: "PLAN COMPLIANCE AUDIT — Scope.

    ORIGINAL PLAN (all steps):
    {full plan text}

    FULL DIFF (base_commit..HEAD):
    {git diff}

    Check for UNAUTHORIZED additions — changes in the diff NOT traceable to any plan step:
    - Files modified/created that no step mentions
    - Extra code, error handling, docstrings beyond step scope
    - Refactoring not described in any step

    Return JSON:
    {
      \"unauthorized\": [
        {\"file\": \"...\", \"description\": \"...\", \"category\": \"FEATURE|REFACTOR|DOCSTRING|ERROR_HANDLING|STYLE\"}
      ],
      \"unauthorized_count\": N,
      \"scope_compliance\": \"percentage\"
    }"
  }]
)
```

**Fallback chains:** see `skills/shared/fallback-chains.md` — Gemini→Mistral, Groq→Cerebras.

**Audit pattern:** see `skills/shared/multi-model-audit.md` for synthesis rules and graceful degradation.

**Graceful degradation:** If one model unavailable → solo audit with available model checking both dimensions. If both unavailable → Opus self-audit against the diff.

### 2.9c. Cross-Reference and Verdict

Merge results from 2.9a (tests) and 2.9b (model audits):

| Tests (2.9a) | Gemini completeness | Groq scope | Verdict |
|--------------|--------------------|-----------|---------|
| All pass | All COMPLETED | No unauthorized | **PASS** |
| All pass | Has PARTIAL | No unauthorized | **NEEDS WORK** — incomplete implementation |
| Some fail | — | — | **NEEDS WORK** — test failures |
| — | Has MISSING | — | **FAIL** — steps not implemented |
| — | — | Any unauthorized | **NEEDS WORK** — scope creep (zero tolerance) |
| Some fail | Has MISSING | Has unauthorized | **FAIL** — multiple issues |

**Zero tolerance for unauthorized changes:** ANY change not traceable to a plan step is scope creep — there is no "acceptable few." Each must be removed (rework) or explicitly authorized by the user (per the INVARIANT). The vote/verdict cannot absorb unauthorized changes.

**Scope-authority + provenance re-check (when the plan declares them):**
- Re-run the Phase 1.5 GROUND scope set-diff against `Scope authority` on the full plan diff. Any out-of-scope item → at least **NEEDS WORK** (it means scope drifted or GROUND was bypassed).
- For shipped facts/data/user-facing strings with a resolvable source, re-run the PROVENANCE check (`skills/shared/source-of-truth.md`). Any `CONTRADICTED`/`ABSENT` → **NEEDS WORK**. `human-only` sources → surface the shipped facts to the user for confirmation; do not auto-pass.

**Present compliance report:**

```markdown
## Plan Compliance Audit

### Test Re-run
{table from 2.9a}

### Completeness (Gemini)
| Step | Status | Detail |
|------|--------|--------|
| 1 | COMPLETED | All instructions implemented |
| 2 | PARTIAL | Missing: test for edge case |

### Scope (Groq)
| # | File | Category | Description |
|---|------|----------|-------------|
| 1 | src/utils.py | REFACTOR | Renamed function not in plan |

### Summary
| Metric | Value |
|--------|-------|
| Steps completed | {N}/{total} |
| Compliance rate | {%} |
| Tests passed | {N}/{total} |
| Unauthorized changes | {N} |

### Verdict: {PASS | NEEDS WORK | FAIL}
```

**On NEEDS WORK or FAIL:**
Ask user: "Plan compliance audit found issues. Fix now, or accept current state?"
- Fix → address issues, re-run audit
- Accept → note in plan, proceed to Phase 3 (REPORT)

**Update plan file:** Write audit results into `## Plan Compliance` → `### Audit Results` section (create the section if it doesn't exist).

---

## Phase 3: REPORT — Analytics

Triggered automatically when all steps are done, or manually with `/pdd report`.

### 3a. Collect data

From the plan file, gather:
- Total steps, completed count
- Per-step: reworks count, violation categories, duration
- Overall duration (Started → Completed)

### 3b. Generate analytics

```
mcp__gemini__generate_text(
  prompt="Analyze this plan execution data and generate insights.

  PLAN: {plan name}
  GOAL: {plan goal}

  STEP DATA:
  {for each step: name, duration, reworks, gemini results, groq results, violation categories}

  Generate:
  1. Execution summary (what was built)
  2. Quality metrics (rework rate, scope violation rate)
  3. Patterns (which types of steps needed rework, common violation categories)
  4. Recommendations for improving:
     a) Future plans (better step descriptions?)
     b) Implementation (recurring issues?)
     c) The PDD process itself

  Format as markdown. Be specific and actionable."
)
```

### 3c. Present report

```markdown
## PDD Report: {plan name}

### Execution Summary
- **Goal:** {goal}
- **Duration:** {total time}
- **Steps:** {N} total, {completed} done, {skipped} skipped

### Quality Metrics

| Metric | Value |
|--------|-------|
| Steps completed first try | {N} ({%}) |
| Steps requiring rework | {N} ({%}) |
| Total rework cycles | {N} |
| Scope violations caught | {N} |
| Completeness issues caught | {N} |

### Step Breakdown

| # | Step | Duration | Reworks | Gemini | Groq |
|---|------|----------|---------|--------|------|
| 1 | {title} | {time} | 0 | pass | pass |
| 2 | {title} | {time} | 1 | pass | rework→pass |
| ... |

### Violation Categories

| Category | Count | Steps |
|----------|-------|-------|
| FEATURE | 2 | Steps 3, 5 |
| DOCSTRING | 1 | Step 4 |

### Insights
{AI-generated insights from Gemini analysis}

### Recommendations
{AI-generated recommendations}
```

### 3d. Save to Vector Memory

```
vm_store(
  content="PDD COMPLETE: {plan name}. Goal: {goal}. Steps: {N}. Rework rate: {%}. Scope violations: {N} ({categories}). Duration: {time}. Key insight: {top recommendation}.",
  memory_type="episode",
  tags=["pdd", "plan-execution", "{plan-name-slug}"]
)
```

If recurring patterns found:
```
vm_store(
  content="PDD PATTERN: {description of recurring issue}. Seen in steps: {list}. Fix: {recommendation}.",
  memory_type="pattern",
  tags=["pdd", "quality", "{category}"]
)
```

---

## Phase 4: ARCHIVE

After report generation (or when user confirms completion):

1. Update plan header:
   - Status → `completed`
   - Completed → current timestamp

2. Fill in Analytics section in plan file with final metrics

3. Move plan to archive:
   ```bash
   mv .claude/plans/{plan-file}.md .claude/plans/archive/{plan-file}.md
   ```

4. Confirm:
   ```
   Plan archived: .claude/plans/archive/{plan-file}.md
   ```

---

## CREATE — `/pdd create <topic>`

Generate a new plan in PDD format:

1. Read `references/plan-template.md` (relative to this SKILL.md) — this is the canonical PDD format
2. Delegate to `/writing-plans` methodology for plan content, instructing it to output in PDD format per the template
3. Save to `.claude/plans/YYYY-MM-DD-{topic-slug}.md`
4. Ensure all PDD-specific fields are present: Status, Mode, Auto-commit, Checkpoint every, Groq model, Verification sections per step
5. Run `/pdd validate` on the created plan to catch issues early
6. Show: "Plan created and validated. Start with `/pdd {filename}`"

---

## VALIDATE — `/pdd validate <plan-file>`

Dry-run check: verify plan is well-formed and executable without actually implementing anything.

1. **Load plan** (same as Phase 1a — find and parse)

2. **Check plan structure:**
   - Has Goal, Status, Steps section
   - Each step has Status, Files, instructions, Verification subsection
   - No duplicate step numbers

3. **Check file paths** (for each step):
   - **Modify** paths → file MUST exist: `test -f <path>`
   - **Create** paths → parent directory MUST exist: `test -d $(dirname <path>)`
   - **Test** paths → parent directory MUST exist
   - Report: `✓ exists` / `✗ NOT FOUND` for each path

4. **Check inter-step consistency:**
   - If Step N creates a file and Step M modifies it → M must come after N
   - If Step N and Step M both modify the same file → flag potential conflict
   - If a step references a file not mentioned in any step's Files → warn

5. **Check step quality** (heuristic):
   - Steps with no Files listed → warn "step has no file targets"
   - Steps with no verification commands in instructions → warn "no test commands"
   - Steps with very long instructions (>50 lines) → suggest splitting

6. **Check grounding** (dry-run, per `rules/grounded-execution.md`):
   - Steps containing `[FACT: <id>]` → the `<id>` MUST exist in the `## Sources` manifest. Unknown source id → ERROR.
   - `## Sources` rows → each `resolver` is checked for resolvability (file exists / URL well-formed / `atlassian:`/`context7:` form valid). Unresolvable → warn (becomes a `human-only` checkpoint at GROUND).
   - Steps that introduce values/enums/user-facing copy but cite NO source and carry NO `[ASSUMPTION]` tag → warn "unsourced factual content — GROUND will block".
   - If a `Scope authority` is declared → note that GROUND (1.5) will set-diff implemented items against it.

6. **Show report:**

```
## Validation: {plan name}

### Structure: ✓ OK
Steps: {N} | Format: valid

### File Paths
| Step | Action | Path | Status |
|------|--------|------|--------|
| 1 | Modify | src/auth.py | ✓ exists |
| 1 | Create | tests/test_auth.py | ✓ parent exists |
| 2 | Modify | src/nonexistent.py | ✗ NOT FOUND |

### Inter-Step Consistency
- ✓ Step 2 modifies file created in Step 1 (correct order)
- ⚠ Steps 3 and 5 both modify src/config.py (potential conflict)

### Warnings
- ⚠ Step 4: no test commands in instructions
- ⚠ Step 6: no files listed

### Verdict: {READY | HAS WARNINGS | HAS ERRORS}
```

**READY** = no errors, at most minor warnings → safe to execute
**HAS WARNINGS** = warnings only → can execute, but review warnings first
**HAS ERRORS** = missing files or structural issues → fix before executing

---

## AUDIT — `/pdd audit [plan-file]`

Run plan compliance audit manually on any plan (completed or in-progress).

1. **Find plan:** Same resolution as Phase 1a (exact match, add .md, or find active plan)
2. **Validate state:** Plan must have at least 1 completed step and a `base_commit`
   - No completed steps → error: "Nothing to audit — no steps completed yet."
   - No base_commit → error: "No base commit recorded. Cannot compute plan diff."
3. **Run Phase 2.9** (all three sub-phases: test re-run → dual-model audit → verdict)
4. **Present report** (same format as Phase 2.9c)
5. **Update plan file** with audit results

Use cases:
- After completing a plan: `/pdd audit` to verify before archiving
- During execution: `/pdd audit` to check cumulative progress
- On archived plans: `/pdd audit archive/old-plan.md` to re-audit

---

## STATUS — `/pdd status`

1. Find active plan (Status = `in-progress` in `.claude/plans/`)
2. Show:

```
## PDD Status: {plan name}

Mode: step-by-step
Progress: 3/7 steps (43%)
Current step: Step 4 — {title}
Reworks so far: 1 (Step 2)
Duration: 25 min

| # | Step | Status | Reworks |
|---|------|--------|---------|
| 1 | {title} | done | 0 |
| 2 | {title} | done | 1 |
| 3 | {title} | done | 0 |
| 4 | {title} | in-progress | — |
| 5 | {title} | pending | — |
| 6 | {title} | pending | — |
| 7 | {title} | pending | — |
```

---

## Error Handling

| Situation | Behavior |
|-----------|----------|
| Plan file not found | List available plans, ask user |
| Plan has no steps | "Plan has no steps. Add steps or use `/pdd create`." |
| Gemini MCP unavailable | Try Mistral fallback → if also down, mark `gemini_verdict=UNAVAILABLE` and degrade (Phase 2e dual-mode) |
| Groq MCP unavailable | Try Cerebras fallback → if also down, mark `groq_verdict=UNAVAILABLE` and degrade |
| OpenAI MCP unavailable / 403 / rate-limited | Mark `openai_verdict=UNAVAILABLE` (no auto-fallback — point of OpenAI is the unique vendor lens; substituting another model defeats it) |
| All external MCPs unavailable | Opus self-verification (warn user, reduced quality) |
| Implementation subagent fails | Retry with fresh subagent + error context |
| Step blocked (missing dependency, unclear) | Stop, show issue, ask user |
| 3 rework cycles exhausted | Show remaining issues, ask user to decide |
| Diff too large (>30KB for single step) | Handled in Phase 2d — split by file, verify each, aggregate |
| Auto-commit fails (merge conflict, hook) | Show error, ask user to resolve, retry |
| Checkpoint VM save fails | Log warning, continue execution (non-blocking) |
| No `.claude/plans/` directory | Create it automatically |
| GROUND (1.5) blocks (unsourced/contradicted/out-of-scope) | Halt before execution — surface to user; only the user attaches a source, ratifies an assumption, or expands scope |
| `Scope authority` source unreachable | Cannot validate scope → human checkpoint; do not treat a wider source as the scope boundary |
| Atlassian/source MCP unavailable | Degrade that source to `human-only` → human checkpoint; never guess source content |
| Plan compliance audit fails (tests) | Show failures, ask user to fix or accept |
| Plan compliance audit fails (model unavailable) | Degrade: solo model or Opus self-audit |
| Assertions fail at step level | Skip model verification, go to REWORK with failure details |
| Syntax validation tool missing (e.g., no PyYAML) | Warn and skip that file type, don't block |
| `/pdd audit` on plan with no base_commit | Error: "No base commit recorded. Cannot compute plan diff." |

---

## Graceful Degradation

Verification varies by both **tier** and **model availability**:

| Verification Tier | Models Available | Behavior |
|-------------------|-----------------|----------|
| `light` | Any | Opus self-check only (no external models called) |
| `standard` | Gemini + Groq + OpenAI | Triple-verifier vote — ≥2 of 3 PASS to ACCEPT (best) |
| `standard` | Two of Gemini/Groq/OpenAI | Dual-model rules apply (good — see Phase 2e dual-mode fallback) |
| `standard` | One verifier only | Solo verdict + Opus self-check (acceptable, reduced confidence) |
| `standard` | None | Opus self-verification (warn user) |
| `critical` | Gemini + Groq + Mistral + Thinking | All three orthogonal gates + safety (best) |
| `critical` | Three gates, no Thinking | Completeness + scope + correctness gates (good) |
| `critical` | Two of three gates + Thinking | One axis abstains — accept only if present gates PASS, note reduced confidence |
| `critical` | One gate + Thinking | Single axis + safety (acceptable, warn user) |
| `critical` | Neither | Opus self-verification + warn user (reduced quality) |
| **Phase 2.9** | Gemini + Groq | Full dual-model compliance audit (best) |
| **Phase 2.9** | One model available | Solo audit, one model checks both dimensions |
| **Phase 2.9** | Neither available | Opus self-audit against full diff + test re-run |

Always note degradation in step verification results, compliance audit, and final report.

---

## Integration

| Skill | How it integrates |
|-------|-------------------|
| `/writing-plans` | Creates plans that PDD executes. `/pdd create` delegates to it |
| `/dev start` | Can be used before PDD to set up session tracking |
| `/dev done` | Can be used after PDD for final commit if not committed per-step |
| `/check-scope` | PDD's Groq verifier covers scope; `/check-scope` available for final full-diff audit |
| `/test-driven-development` | Steps in plans can follow TDD structure |
| `/verification-before-completion` | Applied to each step's verification |
| `/actualize` | Run after PDD to sync session state to memory systems |
| `/commit` | Used for per-step commits if plan specifies them |
| `/audit2plan` | Upstream — generates plans that PDD executes; `--execute` flag can chain directly |

---

## Quick Reference

```
/pdd                     — list active plans
/pdd <file>              — start or resume plan execution
/pdd next                — execute next step (step-by-step mode)
/pdd all                 — switch to continuous, execute remaining
/pdd batch [N]           — execute N steps (default 3), checkpoint, review
/pdd status              — show progress
/pdd report              — show analytics
/pdd validate <file>     — dry-run: check paths and consistency
/pdd audit [file]        — run plan compliance audit manually
/pdd create <topic>      — create new plan in PDD format

Storage:
  .claude/plans/           ← active plans
  .claude/plans/archive/   ← completed plans

Pre-execution gate:
  GROUND (Phase 1.5) → facts↔source + scope↔authority (hard gate when plan
  declares Sources/Scope authority; no-op for pure code plans). No silent-pass.

Per-step flow:
  Implement → WIP commit → clean diff → Syntax check → Assert → Verify (×3 +prov) → Finalize commit
  Syntax  → auto-validate .py/.json/.yaml files (hard gate)
  Assert  → run user-defined assertions from plan (hard gate)
  Gemini  → completeness (is everything from the step implemented?)
  Groq    → scope discipline (is there anything NOT in the step?)
  OpenAI  → completeness, second voice (gpt-4.1-mini, Low tier — 150 RPD)
  Provenance → facts/values/copy traceable to a source? (when step produces content)
  Vote    → ≥2 of 3 PASS = ACCEPT; UNAVAILABLE/SKIP abstain
  Hard override → out-of-scope item or unsourced fact = REWORK regardless of vote
  Max 3 rework cycles per step

Plan settings (in header):
  Auto-commit: yes|no     — commit after each verified step (default: yes)
  Checkpoint every: N     — save context every N steps (default: 5, 0=off)
  Groq model: <role>       — role from skills/shared/model-registry.md (default: default)

Post-execution:
  All steps done → PLAN COMPLIANCE AUDIT (tests + dual-model) → REPORT → ARCHIVE

Modes:
  step-by-step  — discuss each step, execute on "go", pause between
  continuous    — execute all, checkpoint pause every N steps
  batch         — execute N steps, checkpoint, wait for review (lightweight)
```

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
