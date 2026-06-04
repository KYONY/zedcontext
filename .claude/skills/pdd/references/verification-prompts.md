# PDD Verification Prompts

> Used by `/pdd` Phase 2d (standard + critical tiers). Referenced from SKILL.md.
> Sub-agents see only their prompt — all context must be embedded literally.

## Division of labor

Two verifiers, complementary focus. A PASS from both means the step diff is **complete** and **scoped**.

| Verifier | Focus | What it catches | Why this model |
|----------|-------|-----------------|---------------|
| **Gemini — Completeness** | What should be there but isn't | Partial implementations, skipped files, missing test runs | Strong at cross-referencing structured spec ↔ large diff |
| **Groq — Scope Discipline** | What shouldn't be there but is | Gold-plating, unasked refactors, extra docstrings, defensive over-handling | Fast, cheap, deterministic scope audits at low temperature |

The two checks are intentionally asymmetric — Gemini looks for omission, Groq looks for commission.

---

## Gemini — Completeness

**Role:** Verify the step was FULLY implemented as described. Strict: partial implementation = REWORK.

**Fallback:** Mistral-large (see `skills/shared/fallback-chains.md`).

**Prompt template** (embed literal text in place of each `{...}` before calling):

```
STEP VERIFICATION — Completeness Check.

STEP FROM PLAN:
{full step text including title, files, instructions}

DIFF OF IMPLEMENTATION:
{git diff HEAD~1..HEAD — clean per-step diff}

PLAN GOAL:
{plan goal from header}

CHECK: Is the step FULLY implemented as described?
- Every instruction in the step text was followed?
- Files mentioned were created/modified as specified?
- Test commands run with expected results?
- Nothing was left partially done?

Return JSON:
{
  "verdict": "PASS" | "REWORK",
  "completeness": "percentage estimate",
  "missing": ["list of things not implemented or partially done"],
  "notes": "any observations"
}

If everything is done → PASS with empty missing list.
Be strict: partial implementation = REWORK.
```

**Invocation:**
```
mcp__gemini__generate_text(prompt=<rendered template above>)
```

---

## Groq — Scope Discipline

**Role:** Detect anything in the diff that was NOT described in the step. Strict: anything extra = violation.

**Fallback:** Cerebras (see `skills/shared/fallback-chains.md`).

**Prompt template** (embed literal text in place of each `{...}` before calling):

```
STEP VERIFICATION — Scope Discipline Check.

STEP FROM PLAN:
{full step text}

DIFF OF IMPLEMENTATION:
{git diff HEAD~1..HEAD — clean per-step diff}

CHECK: Is there ANYTHING in the diff that is NOT described in the step?
Look for:
- Code changes to files not mentioned in the step
- Extra error handling, validation not requested
- Docstrings, comments, type hints not in the step
- Refactoring of existing code beyond what the step requires
- Any 'nice to have' additions

Return JSON:
{
  "verdict": "PASS" | "REWORK",
  "violations": [
    {"file": "...", "description": "what was added beyond step scope", "category": "FEATURE|REFACTOR|DOCSTRING|ERROR_HANDLING|STYLE"}
  ],
  "notes": "any observations"
}

If diff matches step exactly → PASS with empty violations.
Be strict: anything not in the step text = violation.
```

**Invocation:**
```
mcp__groq__chat_completion(
  model="{default_groq}",
  temperature=0.2,
  max_completion_tokens=2000,
  messages=[{role: "user", content: <rendered template above>}]
)
```

---

## Provenance — Source-of-Truth (when the step produces facts/content)

**Role:** Verify that data values, enumerations, and user-facing strings in the diff are supported by an authoritative source — not invented from plausibility. This is the only check that covers spec↔reality; Gemini/Groq cover code↔plan.

**When to run:** the step's diff introduces values/enums/real-state user-facing copy AND the plan has a `## Sources` entry for them.

**How:** fetch the cited source (`Read` / `WebFetch` / `mcp__tavily__tavily_extract` / `mcp__atlassian__*` / `mcp__context7`) and run the **PROVENANCE prompt in `skills/shared/source-of-truth.md`** — it requires the fetched source content verbatim in the prompt (a verifier with no source cannot check provenance). Any `CONTRADICTED`/`ABSENT` claim → REWORK; this means Phase 1.5 GROUND was bypassed or scope drifted.

**Note:** Atlassian MCP is canonical for Confluence/Jira sources. If a source is `human-only` or its MCP is unavailable, do not auto-verify — surface the claims to the user (per `rules/grounded-execution.md`, never silent-pass).

---

## Consensus

Cross-reference both verdicts (see SKILL.md Phase 2d JUDGE table and `skills/shared/multi-model-audit.md`):

| Gemini | Groq | Action |
|--------|------|--------|
| PASS | PASS | ACCEPT |
| PASS | REWORK | Opus reviews Groq findings, decides |
| REWORK | PASS | Opus reviews Gemini findings, decides |
| REWORK | REWORK | REWORK |

**Hard overrides (independent of the table above):** an item the plan's `Scope authority` defers, or a `CONTRADICTED`/`UNSOURCED` fact from the Provenance check, is a REWORK regardless of the Gemini/Groq vote. Only the user can keep an out-of-scope item (by expanding scope) or accept an unsourced fact (by ratifying it). See `rules/grounded-execution.md`.

## Large diffs

If the per-step diff exceeds ~30KB, split by file and send each file-diff as a separate verification request. Aggregate verdicts: any REWORK on any file → step REWORK.
