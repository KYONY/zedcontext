---
name: actualize
description: "Sync project state - update Serena memories, index conversations, reflect on session (lessons, patterns, instincts), save session context. Use when wrapping up a session, saving progress, before /compact or /clear, when user says 'actualize', 'sync state', 'save session', 'update memories', 'wrap up', 'reflect on session', 'what did I learn', 'extract lessons', or 'end of session'. Not for committing code (use /commit), not for saving individual files, not for running tests."
user_invocable: true
model: opus
effort: medium
requires:
  - memory-health
tier: workflow
tools_used: [Read, Write, Bash, Task, mcp__serena, mcp__vector-memory, mcp__memory, mcp__sequential-thinking]
rules_consulted: [memory-rules, serena-delegation, entity-page-schema, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
inherits_consultations_from: [memory-health, reflect, serena-memory]
produces: [memory-write]
---

# Actualize

Actualize the project in 4 phases. Maximize parallelism, delegate routine work to sub-agents.

Git commit/push is NOT part of actualize — use `/commit` separately.

**Phases:** [Pre-flight](#pre-flight-mcp--context-check) → [1. Collect State](#phase-1--collect-state-opus-parallel) → [2. Parallel Updates](#phase-2--parallel-updates) (Serena, Episodic, KG) → [2.5. Memory Health](#phase-25--memory-health-check) → [3. Reflect and Learn](#phase-3--reflect-and-learn-opus) (VM consolidation, Reflection, Instinct extraction, Instinct maintenance, Evolution) → [3.5. Ingest Entity Pages](#phase-35--ingest-touched-entity-pages) → [4. Session Context](#phase-4--session-context-opus-not-delegated) (VM store, compact-context, pending-notes, summary)

**Flags:** `--skip-entities` disables Phase 3.5 for this run.

---

## Pre-flight: MCP & Context Check

Before starting, verify tool availability:

1. **Check MCP servers** — if any of these are unavailable, note it and skip their phases:
   - Serena (`mcp__serena__*`) → needed for Phase 2a. If missing → skip 2a.
   - Vector Memory (`mcp__vector-memory__*`) → needed for Phase 3, 4a. If missing → skip 3, use only compact-context in 4.
   - Knowledge Graph (`mcp__memory__*`) → needed for Phase 2c. If missing → skip 2c.
2. **Context budget** — if the conversation is very long (near context limit), skip Phase 3 (reflection) and defer to next session. Phase 3 synthesizes dense content and can cause truncation/hallucination at high context usage.

Proceed with whatever phases are available. Never fail completely — partial sync is better than no sync.

---

## Phase 1 — Collect State (Opus, parallel)

Run in parallel:
- `git status --short`
- `git diff --stat` + `git diff --name-only`
- `git log --oneline -5`
- `git branch --show-current`

Save the result as `$STATE` — it **must be explicitly passed** to all subsequent phases and sub-agents.

---

## Phase 2 — Parallel Updates

Run **simultaneously** (one message, multiple tool calls):

### 2a. Serena memories → sub-agent

**Sub-agent sees ONLY this prompt — no parent conversation, no tool results.** Embed the literal `$STATE` output inline. Do not use placeholders like `{INSERT HERE}` — build the prompt as an f-string with the actual git output substituted in before calling Task.

Assemble the prompt like this (concrete example — replace the `...` with your real values):

```
git_state_text = """M .claude/skills/foo.md
 M scripts/bar.py
?? new-file.md
---DIFF-STAT---
 .claude/skills/foo.md | 12 ++++++++----
 scripts/bar.py        |  3 +++
---LOG---
abc1234 feat(skills): previous commit
def5678 chore: earlier work
---BRANCH---
main"""  # ← literal output of the Phase 1 git commands

Task(
  subagent_type="general-purpose",
  description="Serena: update memories",
  prompt=f"""Using Serena MCP (mcp__serena__*):
1. mcp__serena__list_memories — review available memories
2. Determine which memories need updating based on these changes:
   <git-state>
   {git_state_text}
   </git-state>
3. Update relevant memories via mcp__serena__write_memory or mcp__serena__edit_memory
4. Confirm what was updated

Change context: {session_summary}"""  # ← 1-2 literal sentences about the session
)
```

The sub-agent must receive a fully-rendered prompt with git output and session summary already substituted. Any `{...}` that survives to the Task call is a bug.

### 2b. Episodic memory → Bash

The `index-conversations.py` script is bundled with this skill (same directory as SKILL.md).

```bash
uv run .claude/skills/actualize/index-conversations.py sync
```

If the script is not found at the skill path, fall back to `scripts/index-conversations.py`.

**If the script fails:** log the error, report FAIL in Phase 4c summary, and continue. Do not retry — the script handles its own state and retrying may cause duplicates.

### 2c. Knowledge Graph update (conditional)

Run **only if** the session introduced named entities with relationships. Use these criteria to decide:
- New people, services, components, features, or specs were discussed **by name**
- Relationships between existing entities changed (e.g., "component X now depends on Y")
- A key decision was made that links entities (e.g., "chose library Z for feature W")

If none of the above — skip 2c.

```
Task(
  subagent_type="memory-saver",
  description="KG: save session entities",
  prompt="""Save these entities and relations to Knowledge Graph (mcp__memory__*):

Session summary: {1-2 sentences}
Entities: {list named things with types}
Relations: {list relationships between them}

Use create_entities and create_relations. Skip Vector Memory — only KG for this task."""
)
```

**Retry:** If Serena write fails (Phase 2a) → retry once. If fails → continue, note in summary.

---

## Phase 2.5 — Memory Health Check

Run the `/memory-health` skill in **diagnostic-only mode** (no `--fix`). This checks all four memory systems for issues: VM tag sprawl, KG duplicates/casing conflicts, Serena staleness, MEMORY.md integrity. Memory-health also invokes `tier-validator` and surfaces skill ↔ rule frontmatter drift.

The skill delegates its data collection to sub-agents (Phase 1 of memory-health), so it does not bloat the orchestrator's context.

**Integration:**
- Include the health report summary in Phase 4c's results table
- If any **ERROR**-level findings: add a note suggesting `/memory-health --fix` after actualize
- If all systems are healthy: report `🟢 OK` and move on

**Skip if:** Memory MCP servers are unavailable (detected in Pre-flight).

### Phase 2.5b — Tier Validator Monitoring (per skill-tier-architecture)

After memory-health surfaces tier-validator findings, evaluate accumulated signals across recent runs (last ~1 month) using the trigger table:

| Signal | Threshold | Proposed action |
|---|---|---|
| Distinct skills with body-level rule contradictions (manual reviews flagged across audits) | ≥3 over ~1 month | Propose follow-up change to extend validator with heuristic pattern-grep (variant 2) against rule keywords |
| Same rule appears as `cross-cutting candidate` for the second audit cycle | 1 occurrence | Propose follow-up to split or refine the rule |
| `prose-only` rules with no consumers | any | Mark for deprecation review |
| Inheritance graph cycles or repeated broken-link errors | any | Surface immediately (don't wait for monthly review) |

**Procedure:**
1. Read `~/.claude/projects/<project>/memory/project_tier_validator_monitoring.md` if exists (defines per-project trigger config)
2. Compare current validator output (from Phase 2.5) against thresholds
3. If a threshold is met, surface in Phase 4c summary as: `Suggested follow-up: /openspec propose <change-id>` — do NOT auto-create the change
4. The user runs `/openspec propose` or `/schedule` an agent to act on the suggestion

**Do NOT:** auto-open follow-up changes, auto-promote validator scope, or modify rule files. The trigger only surfaces; the user decides.

**Skip if:** tier-validator is not installed in the toolkit (no `scripts/tier-validator.py`).

---

## Phase 3 — Reflect and Learn (Opus)

**Skip this phase** if context budget is tight (see Pre-flight check).

Five sub-steps: consolidate VM episodes → analyze session → extract instincts → maintain existing instincts (decay + contradictions) → check evolution.

Phase 3 requires careful analysis — prioritize quality over speed, especially for instinct extraction. A well-formulated instinct pays off across many future sessions.

### 3a. VM Consolidation

Consolidate accumulated episodes using VM's built-in reflection tools.

Pick the most relevant tag for this session's work and check for reflection candidates:

```
vm_reflect_candidates(tag="<session-tag>", threshold=5)
```

Also check the general `session-context` tag:

```
vm_reflect_candidates(tag="session-context", threshold=5)
```

If **no group meets threshold** → proceed to 3b (consolidation and reflection are independent).

For each qualifying group returned by `vm_reflect_candidates`:

1. Read all candidate memory contents from the response
2. Synthesize a dense reflection:
   - Extract recurring patterns, trend changes, key decisions
   - Remove outdated details (old values, resolved issues)
   - Keep date range context and most important facts
   - Target: 1-2 paragraphs, dense and complete
3. Atomic commit — store reflection + delete sources in one call:
   ```
   vm_reflect_complete(
     consolidated_content="<tag> Reflection (<date range>): <synthesized text>",
     source_ids=["<id1>", "<id2>", ...],
     tags=["<same tags as sources>"]
   )
   ```
4. Report: "Reflected N episodes → 1 reflection for tag X"

### 3b. Analytical Reflection

Analyze the session to extract lessons and patterns. This requires full conversation context.

**Data collection** — fetch additional context (Phase 1 `$STATE` already has git data):

```
vm_search(query="recent session lessons", limit=5)
```

**Analysis** — use `mcp__sequential-thinking__sequentialthinking` with **4 steps**:

| Step | Goal |
|------|------|
| 1 | **Successes** — What went well, which approaches worked effectively |
| 2 | **Problems** — What went wrong, where were delays, errors, or friction |
| 3 | **Patterns** — Recurring behaviors noticed (good and bad) |
| 4 | **Lessons + Actions** — Specific takeaways for future sessions, what to do differently |

**Save results** to Vector Memory:

For each lesson:
```
vm_store(
  content="Lesson: [specific, actionable lesson]",
  memory_type="lesson",
  tags=["reflection", "session"]
)
```

For each pattern (non-instinct, general observations):
```
vm_store(
  content="Pattern: [pattern description and when to apply it]",
  memory_type="pattern",
  tags=["reflection"]
)
```

**Skip 3b** if the session was trivial (< 3 meaningful actions, only reading/exploration).

### 3c. Instinct Extraction

Extract atomic **trigger → action** patterns from the session. Instincts are small, reusable behavioral rules with confidence scoring and lifecycle management.

**What qualifies as an instinct:**
- A specific, repeatable situation (trigger) paired with a proven response (action)
- Must be actionable in future sessions, not a one-off observation
- Must be non-obvious — skip things that are standard practice

**Instinct format:**
```
Instinct: WHEN [trigger] THEN [action]
Domain: [inferred from context]
Confidence: 0.4
Created: [YYYY-MM-DD]
```

**Domains** — inferred dynamically from session context, not limited to a fixed list. Examples:
| Domain | Examples |
|--------|----------|
| `code-style` | Naming conventions, formatting preferences, import ordering |
| `testing` | Test strategies, mocking approaches, coverage patterns |
| `git` | Branching, commit message style, PR workflow |
| `architecture` | Design patterns, file organization, module boundaries |
| `workflow` | Tool usage, process optimizations, delegation patterns |
| `research` | Source quality, factcheck patterns, report structure |
| `crypto` | Analysis patterns, data sources, correlation checks |
| `book-writing` | Chapter structure, AI detection, editing passes |

Use whatever domain best describes the instinct. Prefer existing domains when applicable.

**Storage:** Instincts are stored in `.claude/instincts.json` (git-tracked, portable across machines).

**File format:**
```json
{
  "version": 1,
  "last_actualize": "2026-03-26",
  "instincts": [
    {
      "id": "inst-<8char-hash>",
      "trigger": "WHEN [situation]",
      "action": "THEN [response]",
      "domain": "<dynamic-domain>",
      "confidence": 0.4,
      "created": "2026-03-26",
      "updated": "2026-03-26",
      "reinforcements": 0,
      "contradictions": 0
    }
  ]
}
```

Generate `id` as `inst-` + first 8 chars of SHA256 hash of `trigger + action`.

**Before saving**, read `.claude/instincts.json` and check for existing instincts with similar trigger+action.

**Confidence lifecycle:**

| Event | Change | Example |
|-------|--------|---------|
| New instinct | **0.4** (initial) | First observation of a pattern |
| Confirming observation | **+0.1** (cap 1.0) | Same pattern seen again, worked well |
| Contradicting observation | **-0.1** (floor 0.1) | Pattern didn't hold or caused problems |
| Weekly decay | **-0.02/week** | Instincts lose relevance over time |
| Qualitative eval: Drop | **delete** | Evaluated and found not useful |

Apply **weekly decay** during actualize: for each existing instinct, calculate weeks since `updated` and subtract `0.02 × weeks_since_last_actualize`. Delete instincts that drop below 0.1.

**Saving logic:**

- **If a matching instinct exists** (same trigger + action): bump `confidence` by +0.1 (cap 1.0), increment `reinforcements`, update `updated` date.
- **If a matching instinct is contradicted** by this session's evidence: decrease `confidence` by -0.1 (floor 0.1), increment `contradictions`, update `updated` date.
- **If no match**: append new instinct with confidence 0.4.
- Write the updated JSON back to `.claude/instincts.json`.

**Qualitative evaluation (4-point)** — for each candidate instinct, assess:

| Verdict | Action |
|---------|--------|
| **Save** | Store as-is — clear trigger, proven action, non-obvious |
| **Improve** | Reword for clarity/specificity, then save |
| **Absorb** | Merge into an existing instinct (update wording + bump confidence) |
| **Drop** | Not useful, too obvious, or one-off — discard |

Only instincts that pass with **Save** or **Improve** are stored.

**Skip 3c** if:
- Session was trivial (no meaningful patterns)
- No instinct-worthy patterns emerged from 3b analysis
- Context budget is tight

**Typical yield:** 0-3 instincts per session. Do not force extraction — quality over quantity.

### 3d. Instinct Maintenance

Before evolution check, maintain existing instincts in `.claude/instincts.json`:

**Decay pass:**
1. Read `.claude/instincts.json`
2. Calculate `weeks_elapsed` since `last_actualize` (from JSON root field)
3. For each instinct: `confidence -= 0.02 × weeks_elapsed`
4. If confidence drops below **0.1** → remove from array
5. Update `last_actualize` to today's date

**Contradiction check:**
Review session events against existing instincts. If an instinct's trigger occurred but its action was wrong or unhelpful → apply -0.1 to `confidence`, increment `contradictions`, update `updated` date.

**Write** the updated JSON back to `.claude/instincts.json`.

Report: `Decay: N instincts updated, M deleted (below threshold)`

### 3e. Evolution Check

After maintenance, check if any domain has accumulated enough mature instincts to evolve into a skill.

Read `.claude/instincts.json` and group by `domain`. For each domain with **≥ 5 instincts** and **avg confidence ≥ 0.7**:

1. **Propose** to the user:
   ```
   Domain "workflow" has 6 mature instincts (avg confidence: 0.82).
   Evolve into a learned skill? (yes/no)
   ```

2. **If yes** — generate a skill from the cluster:
   ```bash
   mkdir -p .claude/skills/learned
   ```
   Write `.claude/skills/learned/{domain}-patterns.md`:
   ```markdown
   ---
   name: {domain}-patterns
   description: "Learned {domain} patterns extracted from session instincts."
   ---
   # {Domain} Patterns (auto-evolved)

   {For each instinct in the cluster:}
   - **WHEN** {trigger} **THEN** {action} (confidence: {conf})
   {End for}

   > Evolved from {N} instincts on {date}. Source instincts archived in VM.
   ```
   Then remove evolved instincts from `.claude/instincts.json` (they now live as a skill).

3. **If no** — skip. Will check again on next `/actualize`.

**Skip 3e** if no instincts exist or no new instincts were saved this session.

**First run:** If `.claude/instincts.json` doesn't exist, create it:
```json
{
  "version": 1,
  "last_actualize": "<today>",
  "instincts": []
}
```

---

## Phase 3.5 — Ingest touched entity pages

Goal: after reflection has surfaced what the session actually decided/learned, update narrative entity pages in Serena (`entity-*.md`) so knowledge compounds. Implements the Karpathy "Ingest" operation for session-level updates (research pipeline does this per-report).

Schema reference: `.claude/rules/entity-page-schema.md`. Validator lives in `serena-memory` skill (delegated writes go through it).

### Skip conditions

- `--skip-entities` CLI flag set → skip entirely
- Reflection phase (3b) produced no meaningful output (trivial session) → skip
- `.serena/` directory absent → skip with note

### 3.5a. Identify touched entities

Scan two sources for named entities:

1. **Reflection output** (Phase 3b/3c findings — lessons, patterns, instincts): entity names that appear as subjects or objects in those outputs
2. **Conversation transcript**: proper-noun frequency over the session (reuse the regex pass from research Phase 5.5.1)

For each candidate name, check if `.serena/memories/entity-<slug>.md` already exists (or matches an `aliases:` entry of an existing page). Only proceed for entities that **already have pages** — this phase does NOT create new entity pages (that is research Phase 5.5's job; actualize works on what already exists).

**Threshold to include:**
- ≥1 mention in reflection output, OR
- ≥2 mentions in transcript proper-noun pass

This keeps the phase focused on entities the session genuinely engaged with, not every name in passing.

### 3.5b. Append session summary to each touched entity

For each touched entity, prepare a dated append to `## Current state`:

```markdown
{today}: Session outcome — {1-2 sentences: what changed / what was decided / what was learned}. See session context [[.claude/compact-context.md]].
```

Also append relevant `## Decisions` or `## Open questions` if the reflection surfaced any tied to this entity:

```markdown
### In ## Decisions:
- {today}: {decision text} — see [[.claude/compact-context.md]]

### In ## Open questions:
- {today}: {question surfaced} — from session
```

Update `updated:` frontmatter to today. **Never rewrite existing paragraphs** — append-only invariant holds.

Delegate each write to `serena-memory` skill so schema validation runs.

### 3.5c. Report

Output summary line for Phase 4c table:

```
| Entity ingest | OK/SKIP | N entities touched, M updated, K skipped (reason) |
```

On failure of individual entity writes, continue with others (graceful degradation). On complete failure (Serena unavailable), report SKIP with reason and move to Phase 4.

---

## Phase 4 — Session context (Opus, not delegated)

This step requires full conversation context — only the orchestrator can do it.

### 4a. Vector Memory

```
vm_store(
  content="Session [date]: [what was done]. Decisions: [key ones]. State: [current]. Next: [next steps]",
  memory_type="episode",
  tags=["session-context"]
)
```

**Verify:** after storing, run `vm_search(query="session [today's date]")` to confirm the episode was saved. If not found — retry once.

### 4b. Compact context

Create (overwrite) `.claude/compact-context.md` using the template from [references/compact-context-template.md](references/compact-context-template.md).

**Rules for compact-context.md:**
- Maximum 50 lines
- DO NOT duplicate CLAUDE.md, MEMORY.md, or Serena memories — they survive compaction automatically
- Only include session-specific state: in-progress work, ephemeral decisions, temp file locations
- Specific file names, symbols, decisions — not abstractions

### 4c — Pending-notes update (silent, always)

Write a dated entry to `.serena/memories/pending-notes.md` summarizing this session for cross-session continuity. This is read back by `/resume`.

**1. Infer track-slug** (precedence — use first that resolves):

   a. Read `.claude/dev.json` if exists → extract `active_task.description` → slugify first 3-5 words (lowercase, kebab-case, regex `^[a-z0-9][a-z0-9-]*[a-z0-9]$`)
   b. Else: get current git branch via `git rev-parse --abbrev-ref HEAD` → strip prefixes (`feat/`, `wip/`, `fix/`, `chore/`) → slugify
   c. Else: if `.claude/osdd/session.md` exists with `status: in-progress` → extract `feature:` field → slugify
   d. Fallback: use `manual-<YYYY-MM-DD>` (today's date)

**2. Read existing `pending-notes.md`** via raw `Read` tool on `.serena/memories/pending-notes.md`. If file does not exist, proceed to step 4 (lazy creation).

**3. Check for today's entry with same track** — scan for exact header `### <today> [track: <slug>] <!-- by: actualize -->`.

   - If found: **amend** — update the Did/Pending/Next fields in place with fresh session summary
   - If not found: proceed to prepend (step 4)

**4. Compose entry:**

   ```markdown
   ### <today-ISO-date> [track: <slug>] <!-- by: actualize -->

   **Did:** <1-2 sentences summarizing this session's accomplishments. Sources in priority order: (a) `.claude/osdd/session.md` Phase Outputs if OSDD active; (b) last 5 commit messages via `git log --oneline -5`; (c) active task context>

   **Pending:** <open questions / unresolved decisions — omit this field entirely if none>

   **Next:** <concrete next step — omit this field entirely if none>
   ```

   Rules: omit unused fields entirely (no empty placeholders). At least one body field required. Writer marker `<!-- by: actualize -->` MUST be on the same line as `### <date> [track: ...]`.

**5. Write file:**

   - **Lazy creation:** if file missing, create with header:
     ```markdown
     # Pending Notes

     > Newest-first. Append via `/actualize` (always) or `/reflect` (carry-forward).
     > Schema: prepend-only. Distinct from entity-*.md schema (which appends at bottom).

     ```
     Then add the new entry.
   - **Prepend:** if file exists, insert new entry immediately after the header block (before any existing entries).
   - **Amend:** if amending, replace the existing entry with updated content preserving the header line.

**6. Silent operation:** do NOT emit any status line to the user about this step. If the write fails for any reason (permission, disk, etc.) — WARN to stderr and continue (do not abort `/actualize`).

**Reference:** see `skills/own/resume/references/pending-notes-schema.md` for schema details.

---

### 4d. Summary

Show a results table:

| Phase | Status | Details |
|-------|--------|---------|
| Serena memories | OK/FAIL/SKIP | what was updated (or why skipped) |
| Episodic indexing | OK/FAIL | sync result |
| KG entities | OK/SKIP | N entities + M relations (or "no entities this session") |
| Memory health | 🟢/🟡/🔴 | N issues found (or "all healthy") — `/memory-health --fix` if errors |
| VM consolidation | OK/SKIP | N episodes → M reflections (or "no candidates") |
| Reflection | OK/SKIP | N lessons, M patterns (or "skipped: context budget" / "trivial session") |
| Entity ingest | OK/SKIP | N entities touched, M updated (or "skipped: no touched entities" / "skipped: --skip-entities") |
| Instincts | OK/SKIP | list each: `[domain] WHEN x THEN y (0.4)` / `reinforced (0.5→0.6)` / `contradicted (0.7→0.6)` |
| Instinct maintenance | OK/SKIP | `decay: N updated, M deleted` / `contradictions: K found` |
| Evolution | OK/SKIP | `evolved {domain} (N instincts → skill)` or `no mature clusters` or `skipped` |
| PDD quality | OK/SKIP | N steps, X% first-pass, Yσ — reworks: light L, standard S, critical C |
| Agent audit | OK/SKIP | N agents, Xs total, M errors — top: type1(K), type2(J) |
| API & MCP usage | OK/SKIP | Gemini: N calls (E errors), Groq: N, Tavily: N, MCP errors: E |
| MCP health | OK/WARN | server1: N errors, server2: M errors — or "all healthy (no errors in 24h)" |
| Skill usage | OK/SKIP | N active, M unused/stale out of K tracked — run `toolkit skill-usage` for details |
| Session context | OK | vm_store + compact-context.md + pending-notes.md |

**Agent audit** — read `~/.claude/logs/agents-YYYY-MM.jsonl`, filter by today's date + current project (`basename $PWD`). Aggregate:
- Total agent count
- Total duration (sum `duration_ms`)
- Error count (status != "ok")
- Top agent types by count

If no log file or no entries for today — report SKIP.

```bash
# Example aggregation (for reference, run inline not via script):
jq -r --arg today "$(date -u +%Y-%m-%d)" --arg proj "$(basename $PWD)" \
  'select(.ts | startswith($today)) | select(.project == $proj)' \
  ~/.claude/logs/agents-$(date +%Y-%m).jsonl
```

**API & MCP usage** — aggregate from `~/.claude/logs/` JSONL files, filtered by today's date and current project. Run inline:

```bash
python3 -c "
import json, sys, os, glob
from collections import defaultdict
from datetime import datetime

today = datetime.now(datetime.now().astimezone().tzinfo).strftime('%Y-%m-%d')
proj = os.path.basename(os.getcwd())
logs_dir = os.path.expanduser('~/.claude/logs')

stats = {}
for name, filename, proj_field in [
    ('Gemini', 'gemini.jsonl', 'project'),
    ('Groq', 'groq.jsonl', 'project'),
    ('Cerebras', 'cerebras.jsonl', 'project'),
    ('Mistral', 'mistral.jsonl', 'project'),
    ('Tavily', 'tavily.jsonl', 'project'),
]:
    path = os.path.join(logs_dir, filename)
    total = errors = 0
    if os.path.isfile(path):
        with open(path) as f:
            for line in f:
                try:
                    e = json.loads(line.strip())
                except: continue
                ts = e.get('ts', '')
                if ts[:10] != today: continue
                p = e.get(proj_field, '')
                if p and p != proj and p != 'unknown': continue
                total += 1
                s = e.get('status', 'ok')
                if (isinstance(s, int) and s >= 400) or (isinstance(s, str) and s != 'ok'):
                    errors += 1
    stats[name] = (total, errors)

# MCP errors: read from monthly-rotated files (mcp-errors-YYYY-MM.jsonl)
mcp_total = 0
for path in sorted(glob.glob(os.path.join(logs_dir, 'mcp-errors-*.jsonl'))):
    with open(path) as f:
        for line in f:
            try:
                e = json.loads(line.strip())
            except: continue
            ts = e.get('ts', '')
            if ts[:10] != today: continue
            p = e.get('project', '')
            if p and p != proj and p != 'unknown': continue
            mcp_total += 1
# Backward compat: also check old undated file
old_path = os.path.join(logs_dir, 'mcp-errors.jsonl')
if os.path.isfile(old_path):
    with open(old_path) as f:
        for line in f:
            try:
                e = json.loads(line.strip())
            except: continue
            if e.get('ts', '')[:10] != today: continue
            p = e.get('project', '')
            if p and p != proj and p != 'unknown': continue
            mcp_total += 1
stats['MCP errors'] = (mcp_total, 0)

parts = []
for name in ['Gemini', 'Groq', 'Cerebras', 'Mistral', 'Tavily', 'MCP errors']:
    t, e = stats[name]
    if t > 0:
        parts.append(f'{name}: {t} calls' + (f' ({e} errors)' if e else ''))
    else:
        parts.append(f'{name}: 0')
print(', '.join(parts))
"
```

If no log files exist — report SKIP.

**Skill usage** — run `toolkit skill-usage` (or read `.claude/skill-usage.jsonl` directly). Report:
- Total tracked skills (excluding practices)
- Active (used within 30 days)
- Unused (never used) or stale (>30 days)
- If unused/stale > 0: suggest `toolkit skill-usage --cleanup` after actualize

If `.claude/skill-usage.jsonl` doesn't exist or toolkit command not available — report SKIP.

**PDD quality** — aggregate from `~/.claude/logs/pdd-verify.jsonl`, filtered by current project. Run inline:

```bash
python3 -c "
import json, os, sys
from collections import defaultdict

proj = os.path.basename(os.getcwd())
path = os.path.expanduser('~/.claude/logs/pdd-verify.jsonl')
if not os.path.isfile(path):
    print('SKIP'); sys.exit(0)

records = []
with open(path) as f:
    for line in f:
        try:
            e = json.loads(line.strip())
        except: continue
        if e.get('project') != proj: continue
        records.append(e)

if not records:
    print('SKIP'); sys.exit(0)

# Deduplicate to final verdict per (plan, step) — highest rework_cycle
final = {}
for r in records:
    key = (r['plan'], r['step'])
    if key not in final or r.get('rework_cycle', 0) > final[key].get('rework_cycle', 0):
        final[key] = r

steps = list(final.values())
total = len(steps)
first_pass = sum(1 for s in steps if s.get('rework_cycle', 0) == 0 and s.get('final_verdict') == 'ACCEPT')
rework_by_tier = defaultdict(int)
total_by_tier = defaultdict(int)
for s in steps:
    tier = s.get('tier', 'standard')
    total_by_tier[tier] += 1
    if any(r.get('final_verdict') == 'REWORK' for r in records
           if (r['plan'], r['step']) == (s['plan'], s['step']) and r.get('rework_cycle', 0) == 0):
        rework_by_tier[tier] += 1

defect_rate = 1 - (first_pass / total) if total else 0
dpmo = defect_rate * 1_000_000
pairs = [(6, 3.4), (5, 233), (4, 6210), (3, 66807), (2, 308538), (1, 691462)]
sigma = '<1'
for s, t in pairs:
    if dpmo <= t: sigma = str(s); break

tier_parts = []
for t in ['light', 'standard', 'critical']:
    if total_by_tier[t] > 0:
        tier_parts.append(f'{t} {rework_by_tier[t]}')

pct = first_pass / total * 100 if total else 0
print(f'{total} steps, {pct:.0f}% first-pass, {sigma}σ — reworks: {", ".join(tier_parts) if tier_parts else \"none\"}')
"
```

If no log file or no entries for this project — report SKIP.

**MCP health** — analyze `~/.claude/logs/mcp-errors-*.jsonl` for the last 24 hours, filtered by current project:

```bash
python3 -c "
import json, os, glob
from collections import defaultdict
from datetime import datetime, timedelta, timezone

logs_dir = os.path.expanduser('~/.claude/logs')
proj = os.path.basename(os.getcwd())
cutoff = (datetime.now(timezone.utc) - timedelta(hours=24)).strftime('%Y-%m-%dT%H:%M:%SZ')

server_errors = defaultdict(list)
for path in sorted(glob.glob(os.path.join(logs_dir, 'mcp-errors-*.jsonl'))):
    with open(path) as f:
        for line in f:
            try: e = json.loads(line.strip())
            except: continue
            if e.get('ts', '') < cutoff: continue
            p = e.get('project', '')
            if p and p != proj and p != 'unknown': continue
            server_errors[e.get('server', 'unknown')].append(e.get('error', '')[:60])

if not server_errors:
    print('All healthy (no errors in 24h)')
else:
    parts = []
    for srv, errs in sorted(server_errors.items(), key=lambda x: -len(x[1])):
        parts.append(f'{srv}: {len(errs)} errors')
    print(', '.join(parts))
"
```

- If any server has >3 errors in 24h: report WARN
- If no errors: report OK
- If no log files exist — report SKIP

Suggest: `Now run: /commit then /compact or /clear`

**DO NOT run /commit, /compact or /clear automatically** — the user does it themselves.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
