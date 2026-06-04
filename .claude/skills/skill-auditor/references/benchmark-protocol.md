# Benchmark Protocol

Quantitative evaluation framework for measuring skill execution quality. Runs after audit phases complete (Phase 7). Produces reproducible metrics with multi-model grading.

## Prerequisites

- Skill must be `user_invocable: true` (can be triggered directly)
- At least one MCP model available for grading (Gemini or Groq)
- Skill-creator scripts are optional (fallback logic included)

---

## Step 1: Pre-flight Check

Scan SKILL.md for tool dependencies before running benchmarks:

1. **Extract tool references:** search for `mcp__*` patterns, `claude -p`, specific Bash commands, file format requirements
2. **Check availability:** verify each tool is accessible in current environment
3. **If critical tools missing:** warn user with specific list and offer:
   - Skip benchmark entirely
   - Run with degraded coverage (only phases that don't need missing tools)
   - Proceed anyway (failures become data points)

---

## Step 2: Eval Generation

### Using existing evals

If `{skill-path}/evals/evals.json` exists (skill-creator format):

```json
{
  "skill_name": "example-skill",
  "evals": [
    {
      "id": 1,
      "prompt": "User's task prompt",
      "expected_output": "Description of expected result",
      "assertions": [
        {"text": "Output contains X", "type": "structural"}
      ],
      "files": []
    }
  ]
}
```

Load, validate, present summary to user.

### Auto-generating evals

When no evals exist, generate 3-5 test prompts from Phase 2 analysis:

1. **Extract workflow phases** from SKILL.md headings
2. **Identify core capability** from description + analysis data
3. **Generate diverse prompts:**
   - Happy path — standard use case
   - Edge case — unusual input, boundary condition
   - Complex case — exercises multiple phases
   - Error path — triggers error handling (if applicable)
   - Scope boundary — near-miss that should still work

### Skill type detection

Use Phase 2's Degrees of Freedom score to determine grading strategy:

| DoF Score | Skill Type | Assertion Strategy |
|-----------|-----------|-------------------|
| 1-2 | Deterministic (code gen, formatting) | Strict pass/fail on output content |
| 3 | Mixed | Structural strict + qualitative rubric |
| 4-5 | Creative (research, analysis, writing) | Rubric-based scoring (1-5) |

### Auto-generated expectations per eval

**Structural (always generated):**
- "The skill was triggered (SKILL.md was read)"
- "The skill completed without fatal errors"
- "Output was produced"

**Behavioral (from SKILL.md analysis):**
- "Phase N was executed" (for each major phase found in SKILL.md)
- "Tool X was used" (for skills with specific tool requirements)
- "Output follows format Y" (if output format defined in SKILL.md)

**Qualitative (for DoF >= 3):**
- Relevance — output addresses the prompt
- Completeness — all aspects of the request addressed
- Coherence — well-structured, no hallucinations

Present generated evals to user:
> "Generated {N} benchmark prompts. Review and approve? [yes / edit / skip]"

---

## Step 3: Execution

### Sub-agent dispatch template

For each eval prompt:

```
Task(
  subagent_type="general-purpose",
  description="Benchmark: eval {N}",
  prompt="""Execute this task. You have access to a skill at {skill-path}.

Task: {eval_prompt}

{file_setup_instructions if eval has files}

After completion:
1. Save all output files to /tmp/skill-benchmark-{name}/eval-{N}/outputs/
2. Write a brief transcript of your actions to /tmp/skill-benchmark-{name}/eval-{N}/transcript.md
   (list tool calls made, phases executed, key decisions — max 200 words)
3. Write metrics to /tmp/skill-benchmark-{name}/eval-{N}/metrics.json:
   {"tool_calls_count": N, "errors_encountered": N, "output_files": N}

Focus on completing the task naturally. Do not optimize for benchmarks."""
)
```

### Timing capture

When each sub-agent completes, the task notification includes `total_tokens` and `duration_ms`. Save immediately to `/tmp/skill-benchmark-{name}/eval-{N}/timing.json`:

```json
{
  "total_tokens": 84852,
  "duration_ms": 23332,
  "total_duration_seconds": 23.3
}
```

This is the only opportunity to capture timing — process each notification as it arrives.

### Parallel execution

- Independent evals (no shared state): launch up to 3 in parallel
- Evals sharing files or state: run sequentially
- Default: assume independent unless evals explicitly reference shared resources

---

## Step 4: Multi-Model Grading

### Shared grading prompt template

All graders (Claude, Gemini, Groq) receive the same prompt:

```
You are grading the output of a Claude Code skill execution.

## Task that was executed
{eval_prompt}

## Expectations to verify
{expectations_list_with_types}

## Transcript of execution
{transcript_content}

## Output produced
{output_summary_or_content}

## Instructions

For each expectation, determine PASS or FAIL with brief evidence.

For qualitative expectations (type: "qualitative"), also score 1-5:
- 5: Excellent — exceeds expectations
- 4: Good — fully addresses the task
- 3: Acceptable — core request addressed, minor gaps
- 2: Poor — significant gaps or errors
- 1: Fail — doesn't address the task

Return JSON:
{
  "expectations": [
    {"text": "...", "passed": true, "evidence": "triggered on line 3 of transcript", "score": null}
  ],
  "qualitative_scores": {"relevance": 4, "completeness": 3, "coherence": 5},
  "overall_quality": 4.0,
  "notes": "brief observation about strengths/weaknesses"
}

Max 300 words total. Be specific and evidence-based.
```

### Grader dispatch (parallel)

**Claude (always runs, inline):**
Grade using the same prompt directly in orchestrator context.

**Gemini** (fallback: Mistral-large per `skills/shared/fallback-chains.md`):
```
Task(
  subagent_type="gemini-analyzer",
  description="Benchmark grade: gemini eval-{N}",
  prompt="""[Grading prompt with content filled in]

Use mcp__gemini__generate_text to evaluate and return the JSON result.
If the call fails, try mcp__mistral__chat_completion with equivalent prompt.
If both fail, return: {"error": "<message>"}"""
)
```

**Groq** (fallback: Cerebras per `skills/shared/fallback-chains.md`):
```
Task(
  subagent_type="general-purpose",
  description="Benchmark grade: groq eval-{N}",
  prompt="""Send grading prompt to Groq via MCP.

[Grading prompt with content filled in]

Call mcp__groq__chat_completion with:
- model: "meta-llama/llama-4-scout-17b-16e-instruct"
- temperature: 0.2
- max_completion_tokens: 2000
- messages: [{role: "user", content: "<grading prompt>"}]

If Groq fails, try mcp__cerebras__chat_completion with same messages.
If both fail, return: {"error": "<message>"}"""
)
```

### Graceful degradation

Each grader fails independently:
- All 3 available: full consensus grading (best quality)
- 2 available: dual grading (still reliable)
- Only Claude: solo grading (note limitation in report)
- Per-eval failure: log warning, continue with remaining graders

### Consensus logic

**Pass/fail assertions:** majority vote
- 3/3 agree → high confidence
- 2/3 agree → accept majority
- 1 grader only → accept with caveat

**Qualitative scores:** average across available graders

**Source tags:** `[claude]`, `[gemini]`, `[groq]`, composite `[claude+gemini]` etc. for agreement

---

## Step 5: Aggregation & Report

### Using skill-creator's aggregate_benchmark.py (if available)

Check for the script at known locations:
1. `~/.claude/plugins/marketplaces/claude-plugins-official/plugins/skill-creator/skills/skill-creator/scripts/aggregate_benchmark.py`
2. `~/.claude/skills/skill-creator/scripts/aggregate_benchmark.py`

If found, structure results in expected directory layout and run:
```bash
python {aggregate_benchmark_path} /tmp/skill-benchmark-{name}/ --skill-name {name}
```

### Fallback: inline aggregation

If `aggregate_benchmark.py` unavailable, compute manually:

```python
# For each metric across all evals:
mean = sum(values) / len(values)
stddev = sqrt(sum((v - mean)^2 for v in values) / len(values))
```

Metrics to aggregate:
- `pass_rate` — fraction of assertions passed (per eval and overall)
- `time_seconds` — from timing.json
- `tokens` — from timing.json
- `quality_score` — average of qualitative scores across graders

### Report format

```markdown
## Benchmark: {skill-name}

**Evals:** {N} prompts | **Graders:** {list of available graders}
**Skill type:** {deterministic/mixed/creative} (DoF: {score}/5)
**Source:** {auto-generated / evals.json}

### Metrics

| Metric | Mean | StdDev | Min | Max |
|--------|------|--------|-----|-----|
| Pass Rate | 80% | 10% | 70% | 90% |
| Time | 45s | 12s | 32s | 58s |
| Tokens | 3800 | 400 | 3200 | 4100 |
| Quality (rubric) | 4.0/5 | 0.3 | 3.5 | 4.5 |

### Grader Agreement

| Grader | Avg Pass Rate | Avg Quality | Notes |
|--------|--------------|-------------|-------|
| Claude | 85% | 4.2/5 | — |
| Gemini | 80% | 3.8/5 | Stricter on completeness |
| Groq | 75% | 3.5/5 | — |

### Per-Eval Results

| Eval | Prompt (truncated) | Pass Rate | Time | Quality | Consensus |
|------|-------------------|-----------|------|---------|-----------|
| 1 | "Analyze the code..." | 100% | 32s | 4.5/5 | 3/3 |
| 2 | "Handle edge case..." | 67% | 58s | 3.5/5 | 2/3 |

### Observations
- {auto-generated: patterns, variance hotspots, weak phases, grader disagreements}
```

### Optional: HTML viewer

If skill-creator's `generate_review.py` is available:
```
> "Benchmark complete. Open interactive HTML viewer for detailed drill-down? [yes/no]"
```

If yes:
```bash
python {generate_review_path} /tmp/skill-benchmark-{name}/ --skill-name {name} --static /tmp/skill-benchmark-{name}/review.html
```

---

## Context Protection

Benchmark runs generate large outputs. Protect the orchestrator:

- Sub-agents handle ALL execution and grading — orchestrator never reads full outputs
- Each grader sub-agent returns max 500 words (the JSON result)
- Transcripts and full outputs stay on disk at `/tmp/skill-benchmark-{name}/`
- Orchestrator only works with aggregated summary data
- If any single eval output exceeds 10KB, the grader sub-agent summarizes before returning
