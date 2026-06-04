---
name: skill-auditor
description: "Audit and improve Claude Code skills — analyzes SKILL.md against best practices, researches improvements, scores quality, applies fixes. Use when reviewing a skill, improving an existing skill's quality, checking if a skill follows best practices, or optimizing a skill's description and structure."
effort: high
user_invocable: true
argument-hint: "<skill-path-or-name> [--with-critic] [--critic=gemini,groq] [--benchmark]"
tier: workflow
tools_used: [Task, Read, Write, Edit, Bash, Grep, Glob, mcp__gemini, mcp__groq]
rules_consulted: [phase-orchestration, no-placeholders-in-prompts, mcp-health-check, graceful-degradation]
produces: [code-edit]
---

# Skill Auditor

Analyze a skill against best practices, research improvements, score quality, and apply fixes with verification.

## Input

`$ARGUMENTS` — path to the skill directory or SKILL.md file. If just a name is given, search in `.claude/skills/`, `skills/`, and `~/.claude/skills/`.

Options:
  --with-critic           Enable all cross-model critics (Phase 3c + 3d)
  --critic=<ids>          Enable specific critics: gemini, groq (comma-separated)
  --benchmark             Run quantitative benchmark after audit (Phase 7, expensive)

---

## Context Protection — Batching & Multi-Agent

Large skills (300+ lines SKILL.md, multiple reference files, many bundled resources) can overflow the orchestrator's context and cause 502 errors. Prevent this:

**Rule:** The orchestrator reads only SKILL.md frontmatter + first 50 lines for overview. All deep analysis goes to sub-agents.

### When to batch

- SKILL.md > 200 lines → split analysis by sections, delegate each to a sub-agent
- Bundled resources > 3 files → delegate resource analysis to a separate sub-agent
- Total skill content > 500 lines → mandatory multi-agent mode

### How to batch

1. **Section-based splitting:** Divide SKILL.md into logical sections (e.g., lines 1-100, 101-200, 201+). Each sub-agent analyzes its section against the 7 dimensions and returns a concise JSON summary (max 200 words per section).

2. **Resource analysis delegation:**
   ```
   Task(
     subagent_type="scope-auditor",
     description="Audit skill resources",
     prompt="""Read and analyze these bundled resources for the skill "{name}":
   Files: {list of paths}

   For each file check:
   - Does it belong in scripts/ vs references/ vs assets/?
   - Is it duplicating SKILL.md content?
   - Is it too large (>300 lines without TOC)?
   - Is it referenced from SKILL.md with clear "when to read" guidance?

   Return: concise JSON array of findings, max 50 words per file."""
   )
   ```

3. **Aggregation:** Orchestrator collects sub-agent summaries (small JSON) and composes the final report — never loads full file contents into its own context.

### For web research

If research returns large results, the researcher sub-agent must summarize to max 300 words before returning. Never pass raw web content back to the orchestrator.

---

## Phase 1: READ — Collect skill data (parallel)

Run simultaneously:

1. **Read the skill** — SKILL.md + list all bundled resources (scripts/, references/, assets/)
2. **Read reference skills** — scan 2-3 other skills in the project for pattern comparison
3. **Load best practices** — read the global skill-creator SKILL.md (`~/.claude/skills/skill-creator/SKILL.md`) for the "Skill Writing Guide" section

If the skill has bundled resources, list them but don't read contents yet — read on demand during analysis.

---

## Phase 2: ANALYZE — Score on 7 dimensions

Evaluate the skill and assign a score (1-5) for each dimension. Be honest — a skill that's "fine" is a 3, not a 5.

### 2.1 Description Quality (weight: high)

The description is the primary triggering mechanism. Check:
- Does it explain both WHAT the skill does AND WHEN to trigger?
- Is it "pushy" enough? (covers edge cases, synonyms, adjacent phrases)
- Does it avoid being too broad (would trigger on unrelated queries)?
- Is it under 1024 characters?
- Does it follow the formula: `[What it does] + [When to use it] + [Key capabilities]`? All three parts must be present.
- Does it include negative triggers ("Do NOT use for...", "Not for...") to prevent false positives? Especially important when 20+ skills are loaded simultaneously.

**Score guide:**
- 5: All three formula parts, negative triggers for disambiguation, covers synonyms
- 3: Covers main use case but misses formula parts, no negative triggers
- 1: Vague, too generic, missing trigger contexts, no disambiguation

### 2.2 Token Efficiency (weight: high)

Every line should justify its context window cost. Check:
- Is SKILL.md under 500 lines?
- Is SKILL.md under 5000 words? If over — content MUST be moved to references/
- Are there redundant explanations or paragraphs that don't add value?
- Could large sections be moved to references/?
- Are there things Claude already knows being over-explained?

**Score guide:**
- 5: Lean, every paragraph earns its place, properly uses progressive disclosure
- 3: Some bloat but mostly useful content
- 1: Significant redundancy, over-explaining obvious things, no progressive disclosure, or over 5000 words without references/

### 2.3 Structure & Organization (weight: medium)

Check skill anatomy:
- Proper frontmatter (name, description, optional fields where needed)
- Logical section flow
- Bundled resources organized correctly (scripts/ vs references/ vs assets/)
- Large reference files have table of contents
- Reference files clearly pointed to from SKILL.md with "when to read" guidance

### 2.4 Instruction Clarity (weight: medium)

How well does the skill communicate intent to Claude:
- Uses imperative form?
- Explains "why" behind instructions (not just rigid MUSTs)?
- Clear output format defined?
- Examples included where helpful?
- Edge cases addressed?
- Are critical instructions near the top of SKILL.md (not buried after examples or verbose explanations)? Uses `## Important` / `## Critical` headers for must-follow rules?
- Includes performance encouragement for complex tasks? ("Take your time", "Quality over speed", "Do not skip validation steps") — prevents model rushing.

**Score guide:**
- 5: Clear imperative style, critical info at top, performance nudges for complex tasks, good examples
- 3: Reasonable clarity but important instructions buried or no performance cues
- 1: Unclear intent, critical rules hidden, no output format, no examples

### 2.5 Degrees of Freedom (weight: medium)

Is instruction specificity matched to task fragility:
- High freedom for creative/contextual tasks?
- Low freedom (exact scripts) for fragile/deterministic tasks?
- Not over-constraining where flexibility is better?

### 2.6 Error Handling & Edge Cases (weight: low)

- Does the skill handle missing input gracefully?
- Are failure modes addressed?
- Does it degrade gracefully when tools/MCP are unavailable?

### 2.7 Anti-Patterns (weight: low)

Check for known anti-patterns:
- Windows paths (backslashes)
- Time-sensitive info without version context
- Too many options without a clear default
- Over-explaining what Claude already knows
- Magic constants without justification
- Nested references >1 level deep
- README/CHANGELOG/setup docs included in the skill

---

## Phase 3: RESEARCH — Find improvements (parallel)

Run simultaneously:

### 3a. Web research (sub-agent)

```
Task(
  subagent_type="researcher",
  description="Research skill patterns",
  prompt="""Search for best practices in AI prompt engineering and skill/plugin design:

1. Search: "Claude Code skill best practices 2025 2026"
2. Search: "AI agent instruction design patterns"
3. Search: "{skill-topic-specific query}" (based on what the skill does)

Return:
- 3-5 actionable improvement patterns found
- Source URLs for each
- How each pattern applies to this specific skill

Target: concise findings, max 300 words."""
)
```

### 3b. Similar skills comparison (inline)

Compare the audited skill with 2-3 other skills in the project:
- What patterns do better-scoring skills use that this one doesn't?
- What structural choices differ?
- Is the description style consistent with other well-triggering skills?

### 3c-3d. Cross-Model Critics — only when `--with-critic` or `--critic=<ids>`

Skip this phase entirely if neither flag was passed.

Read `references/critic-protocol.md` for: critic registry, shared prompt template, dispatch instructions (Gemini + Groq), graceful degradation, analysis & ranking workflow, and source tag conventions.

---

## Phase 4: REPORT — Present findings

Generate a structured report. Present it to the user before applying changes.

```markdown
# Skill Audit: {skill-name}

## Overall Score: {X}/5 ({rating})

| Dimension | Score | Key Issue |
|-----------|-------|-----------|
| Description Quality | X/5 | {one-line summary} |
| Token Efficiency | X/5 | {one-line summary} |
| Structure | X/5 | {one-line summary} |
| Instruction Clarity | X/5 | {one-line summary} |
| Degrees of Freedom | X/5 | {one-line summary} |
| Error Handling | X/5 | {one-line summary} |
| Anti-Patterns | X/5 | {one-line summary} |

## Improvements

### Critical (must fix)
| # | Source | What | Why | Expected Impact |
|---|--------|------|-----|-----------------|
| 1 | [auditor] | {specific change} | {best practice reference} | {what improves} |

### Recommended
| # | Source | What | Why | Expected Impact |
|---|--------|------|-----|-----------------|

### Nice to have
| # | Source | What | Why | Expected Impact |
|---|--------|------|-----|-----------------|

Source tags: `[auditor]` = Claude, `[research]` = web, `[gemini]` = Gemini Pro, `[groq]` = Llama 3.3 70B, `[X+Y]` = multiple sources agree (higher confidence)

## Research Findings
- {pattern from web research and how it applies}

## Cross-Model Critic Insights (only when critics enabled)

| # | Critic | Category | Proposal | Status | Reason |
|---|--------|----------|----------|--------|--------|
| 1 | Gemini | Critique | {specific issue} | Accepted / Filtered | {why} |
| 2 | Groq | Counter-proposal | {alternative approach} | Accepted / Filtered | {why} |
| 3 | Gemini | Blind spot | {what Claude missed} | Accepted / Filtered | {why} |

Accepted proposals are merged into the Improvements tables above with critic-specific tags (e.g., `[gemini]`, `[auditor+groq]`).

## Description Analysis
- Current: "{current description}"
- Trigger coverage: {what it catches} | Gaps: {what it misses}
- Suggested: "{improved description}"
```

**Rating scale:**
- 5: Excellent — minimal improvements possible
- 4: Good — minor tweaks only
- 3: Adequate — several improvements available
- 2: Needs work — significant improvements needed
- 1: Major rewrite recommended

---

## Phase 5: APPLY — Implement improvements (with confirmation)

After presenting the report, ask the user:

> "Apply improvements? Options: all / critical only / pick specific numbers / skip"

### 5a. Snapshot before changes

Before applying anything, capture the original state for before/after comparison:
- Save the original SKILL.md content (keep in memory or temp file)
- Record: total line count, description character count, number of top-level sections

### 5b. Apply changes

Based on user choice:

1. Apply selected improvements to the SKILL.md (and bundled resources if needed)
2. If description was changed — note old vs new
3. After applying, show a diff summary:

```markdown
## Changes Applied

| Metric | Before | After | Delta |
|--------|--------|-------|-------|
| Lines | 120 | 105 | -15 |
| Description length | 180 chars | 220 chars | +40 |
| Sections | 8 | 9 | +1 |
```

---

## Phase 6: VERIFY — Re-score and check triggers

After applying improvements:

### 6a. Re-score

Run the same 7-dimension scoring on the updated skill. Show before/after comparison:

```markdown
## Verification

| Dimension | Before | After | Delta |
|-----------|--------|-------|-------|
| Description Quality | 3/5 | 5/5 | +2 |
| Token Efficiency | 2/5 | 4/5 | +2 |
| ... | | | |
| **Overall** | **2.8/5** | **4.2/5** | **+1.4** |
```

### 6b. Real trigger verification

Test whether the updated description actually triggers correctly using real `claude -p` invocations.

1. Generate 6 trigger queries — 3 should-trigger, 3 should-not-trigger. Queries must be realistic and substantive (2-3 sentences with concrete details), not simple one-liners. For should-not-trigger, use near-misses that share keywords but need a different skill.

2. Save as temp JSON file:
```bash
cat > /tmp/skill-audit-triggers-{name}.json << 'EOF'
[
  {"query": "realistic user query with details", "should_trigger": true},
  {"query": "near-miss query from adjacent domain", "should_trigger": false}
]
EOF
```

3. Run real evaluation using skill-creator's eval script:
```bash
python ~/.claude/skills/skill-creator/scripts/run_eval.py \
  --eval-set /tmp/skill-audit-triggers-{name}.json \
  --skill-path {skill-path} \
  --runs-per-query 1 \
  --timeout 30 \
  --num-workers 6
```

4. Parse JSON output and present results:

```markdown
## Trigger Check (real)

| Query | Should Trigger | Trigger Rate | Status |
|-------|---------------|--------------|--------|
| "{query snippet...}" | Yes | 1.0 | PASS |
| "{query snippet...}" | No | 0.0 | PASS |

Result: 6/6 passed
```

If any FAIL — suggest description adjustment and ask the user.

**Fallback:** If `run_eval.py` is unavailable (skill-creator not installed) or fails, fall back to static analysis — generate the same 6 queries and evaluate whether the description would trigger based on keyword/intent matching. Note in the report that this is a static estimate, not a real test.

### 6c. Smoke test (optional)

Run one realistic prompt through the improved skill to verify it works end-to-end.

```
Task(
  subagent_type="general-purpose",
  description="Smoke test: {skill-name}",
  prompt="""You have access to a skill at {skill-path}.
Execute this task, which should trigger that skill:

{realistic prompt that exercises the skill's core workflow}

After completion, report:
1. Did the skill trigger? (yes/no)
2. Did it complete without errors? (yes/no)
3. Brief summary of what happened (2-3 sentences)

Return: PASS or FAIL with explanation."""
)
```

Present result:

```markdown
## Smoke Test

| Test | Result | Details |
|------|--------|---------|
| Core workflow | PASS | Skill triggered, completed Phase 1-3 without errors |
```

If FAIL — warn the user that improvements may have introduced issues. Ask whether to revert or investigate.

**Skip conditions:** Skip the smoke test if:
- The skill is not `user_invocable` (can't be triggered directly)
- The user explicitly asks to skip verification
- The improvements were description-only (no workflow changes)

---

## Scoring Formula

Overall score = weighted average:
- Description Quality: 25%
- Token Efficiency: 25%
- Structure: 15%
- Instruction Clarity: 15%
- Degrees of Freedom: 10%
- Error Handling: 5%
- Anti-Patterns: 5%

---

## Phase 7: BENCHMARK — Quantitative evaluation (opt-in)

**Only runs when `--benchmark` flag is passed.** Skip entirely otherwise.

Read `references/benchmark-protocol.md` for the full protocol. Summary:

### 7a. Generate or load evals

If `{skill-path}/evals/evals.json` exists, use it (skill-creator format). Otherwise, auto-generate 3-5 test prompts from the skill's workflow analysis (Phase 2 data). Use the Degrees of Freedom score to detect skill type:
- DoF 1-2 (deterministic) → strict pass/fail assertions
- DoF 3 (mixed) → structural strict + qualitative rubric
- DoF 4-5 (creative) → rubric-based grading (1-5 scale)

Present generated prompts to user for approval before running.

### 7b. Execute evals via sub-agents

For each eval prompt, dispatch a sub-agent that exercises the skill end-to-end. Run up to 3 in parallel. Capture: output files, timing (duration_ms, total_tokens from task notification), tool usage.

Save all artifacts to `/tmp/skill-benchmark-{name}/eval-{N}/`.

### 7c. Grade outputs (multi-model)

Grade each eval run using Claude + Gemini + Groq in parallel. Same graceful degradation as critic protocol — each grader fails independently. Grading covers:
- **Structural:** skill triggered, phases completed, output produced
- **Behavioral:** correct tools used, workflow order followed
- **Qualitative:** rubric scores (relevance, completeness, coherence) — 1-5 scale

Consensus: majority vote for pass/fail assertions, average scores for rubric. Source tags: `[claude]`, `[gemini]`, `[groq]`.

### 7d. Aggregate and report

If skill-creator's `aggregate_benchmark.py` is available, use it. Otherwise, compute inline.

```markdown
## Benchmark: {skill-name}

| Metric | Mean | StdDev | Min | Max |
|--------|------|--------|-----|-----|
| Pass Rate | 80% | 10% | 70% | 90% |
| Time | 45s | 12s | 32s | 58s |
| Tokens | 3800 | 400 | 3200 | 4100 |
| Quality | 4.0/5 | 0.3 | 3.5 | 4.5 |

| Grader | Avg Pass Rate | Avg Quality |
|--------|--------------|-------------|
| Claude | 85% | 4.2/5 |
| Gemini | 80% | 3.8/5 |
| Groq | 75% | 3.5/5 |
```

If skill-creator's `generate_review.py` is available, offer to open interactive HTML viewer.

**Context protection:** Sub-agents handle all execution and grading. Only summary JSON returns to orchestrator. Full outputs stay on disk.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
