---
name: research
description: "Automated research pipeline - collect, analyze, write, verify. Use when user asks to research a topic, investigate something, write a research report, do a deep dive, compare options, analyze a market, survey alternatives, benchmark tools, or says 'look into', 'find out about', 'what do we know about', 'pros and cons', 'what are the best', 'explore options'. Triggers on any research-oriented request. Not for quick single-source lookups (use WebSearch directly) or Tavily-specific citations (use tavily-research)."
argument-hint: "[topic]"
context: fork
model: opus
effort: xhigh
requires:
  - factcheck
tier: workflow
tools_used: [Task, Read, Write, Edit, Bash, WebSearch, AskUserQuestion, mcp__tavily, mcp__gemini, mcp__groq, mcp__mistral, mcp__vector-memory, mcp__serena, mcp__sequential-thinking]
rules_consulted: [memory-rules, serena-delegation, mcp-health-check, entity-page-schema, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
inherits_consultations_from: [factcheck]
produces: [research-report, memory-write]
---

# /research — Research Pipeline

> v1.10.0 | Defaults: Deep + Full + Ukrainian. No interactive prompts — flags only.

## Input

```
/research <topic> [options]

Defaults (when no flags are passed):
  Depth         = deep
  Verification  = full
  Language      = uk (Ukrainian)

Options (each overrides one default):
  --quick             Quick mode (2 queries, no factcheck) — overrides --deep
  --standard          Standard mode (3-4 queries + Tavily + Gemini) — overrides --deep
  --deep              Deep mode (explicit; this is the default)
  --no-verify         Skip Phase 5 (factcheck)
  --light-verify      Quick verification (inline, without calling /factcheck)
  --english           Report in English — overrides Ukrainian default
  --ukrainian         Report in Ukrainian (explicit; this is the default)
  --update            Update existing research (automatic if previous found)
  --ingest-dry-run    Phase 5.5: preview entity-page diffs, don't write
  --ingest-anyway     Phase 5.5: run ingest even when factcheck was skipped
  --ingest-top-n=N    Phase 5.5: max entities to update per report (default 10)
  --no-ingest         Skip Phase 5.5 entirely
```

`$ARGUMENTS` contains the topic and options. The pipeline never prompts for depth/verification/language — it uses the defaults above unless overridden by a flag.

---

## Pipeline Overview

The pipeline consists of 8 phases.

**Reference files** (read when executing the pipeline):
- `phases.md` — detailed phase instructions, sub-agent prompts, guardrail values. **Read per-phase as needed** (use the TOC to jump to the current phase section; avoid loading the entire file upfront).
- `report-template.md` — markdown template for Phase 4 report generation. **Read when entering Phase 4.**

| Phase | Name | Description |
|-------|------|-------------|
| 0 | **CONFIGURE** | Apply defaults (deep / full / uk) and override from CLI flags only — no prompts |
| 0.5 | **CAPABILITY CHECK** | Verify tool availability (Tavily, Gemini, VM), adjust pipeline |
| 1 | **CONTEXT** | Pre-search: vm_search + serena memories + decision (NEW/UPDATE/SHOW) |
| 2 | **COLLECT** | Parallel sub-agents: adaptive queries → WebSearch + Tavily + Gemini Search + Groq Compound → aggregate → dedup |
| 3 | **ANALYZE** | Gemini + Mistral pre-analysis → Sonnet sub-agent + Sequential Thinking: structure → compare → findings |
| 4 | **WRITE** | Sonnet sub-agent: adaptive template → markdown report |
| 4.5 | **VISUALIZE** | (optional) Domain-specific visualizations via `project.md` hooks |
| 5 | **VERIFY** | Sonnet factcheck + Gemini + Mistral cross-model verification (skip if config.verify=skip) |
| 5.5 | **INGEST** | Extract named entities from report → append-only update of `entity-*.md` pages in Serena (Karpathy compound wiki) |
| 6 | **REMEMBER** | 2 parallel Haiku agents: Vector Memory + Serena Memory |
| 7 | **README** | Haiku agent: generate entry → user approval → insert |

---

## Output

**IMPORTANT:** Show the summary ONLY after Phase 7 completes (or is skipped). Never print it earlier — the PIPE counter must show 7/7 when "Research Complete" appears.

Between phases, print a short progress line so the user sees the pipeline is alive:

```
✓ Phase 1: Context gathered (3 memories found, mode: NEW)
✓ Phase 2: Data collected (4/4 agents complete, 12 facts)
✓ Phase 3: Analysis done (8 key findings, 2 gaps)
✓ Phase 4: Report written (1847 words → local-llm-pentesting/)
✓ Phase 4.5: Charts: not applicable
✓ Phase 5: Verified (Quality: 8/10, 2 fixes applied)
✓ Phase 5.5: Ingested (2 entity pages created, 3 updated, 0 skipped)
✓ Phase 6: Memory saved (1 episode, 2 facts, 1 lesson)
✓ Phase 7: README updated
```

Each line is printed immediately after `TaskUpdate(status="completed")` for that phase.

After all phases complete, show summary:

```
Research Complete: [topic]
  Report: [path to report]
  Factcheck: [path to factcheck report OR "light verify" OR "skipped"]
  Quality: [X/10 OR "not verified"]
  New findings: [count]
  Charts: [N generated / skipped / not applicable]
  Entity pages: [N created, M updated / skipped / dry-run]
  Memory: [what was saved]
  README: [updated / skipped / user declined]
  Mode: [NEW/UPDATE]
  Language: [uk/en]
  Cost: [haiku agents: N, sonnet agents: M, gemini calls: K, opus: orchestrator only]
```

---

## Error Handling

The pipeline degrades gracefully — each tool/service is optional except minimum 1 search agent returning data. Detailed recovery strategies are in `phases.md` (per-phase graceful degradation tables).

**Phase 0.5 — Capability Check:** Before starting Phase 1, verify availability of key tools (WebSearch, Tavily, Gemini, Vector Memory). Log unavailable tools and adjust pipeline accordingly — skip phases that depend on missing tools rather than failing mid-pipeline.

---

## Self-Improvement

The pipeline improves with each run through two types of lessons:

### Factcheck lessons (accuracy)
- Phase 5 finds factual errors → Phase 6 saves as lessons
- Next run Phase 1 → retrieves lessons → avoids the same mistakes

### Process lessons (efficiency)
- Phase 6 reflects on the process: which queries/sources/templates worked
- Next run Phase 2.1 → adaptive queries account for experience from similar topics
- Next run Phase 4.2 → template is chosen considering previous research

The prompt doesn't change. The context does.

---

## Sub-Agent Guardrails

All sub-agents in this pipeline have guardrails (details: `ORCHESTRATOR-GUARDRAILS.md`):
- **Hard limit:** `max_turns` on each Task() call
- **Soft limit:** prompt instruction "aim to complete in X turns"
- **Status reporting:** each agent returns Status: COMPLETE | PARTIAL
- **PARTIAL handling:** orchestrator decides — continue, retry, or accept partial results

Calibrated max_turns values are in `phases.md`.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
