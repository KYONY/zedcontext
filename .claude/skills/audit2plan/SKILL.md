---
name: audit2plan
description: "Autonomous project analysis → PDD-compatible plan. Analyzes architecture, identifies problems/optimization opportunities, proposes solutions, generates executable plan for /pdd. Triggers on: audit2plan, audit and plan, analyze and create plan, deep audit, проанализируй и создай план, найди проблемы и спланируй. Not for quick code review (use code-review), not for production readiness (use check-production-ready), not for ideation without planning (use brainstorming)."
argument-hint: "<topic> [--auto] [--scope path/] [--no-research]"
allowed-tools: "mcp__sequential-thinking__*, mcp__vector-memory__search_memories, mcp__vector-memory__store_memory, mcp__gemini__generate_text, mcp__groq__chat_completion, mcp__serena__find_symbol, mcp__serena__get_symbols_overview, mcp__serena__find_referencing_symbols, mcp__serena__search_for_pattern, mcp__serena__list_dir, mcp__serena__find_file, mcp__serena__read_memory, mcp__serena__list_memories, mcp__tavily__tavily_search, mcp__tavily__tavily_extract, mcp__context7__resolve-library-id, mcp__context7__query-docs, mcp__memory__search_nodes, mcp__memory__create_entities, mcp__memory__create_relations, mcp__memory__add_observations, Agent, AskUserQuestion, Glob, Grep, Read, Write, Bash"
context: fork
effort: xhigh
tier: workflow
tools_used: [Read, Write, Bash, Glob, Grep, Agent, mcp__sequential-thinking, mcp__vector-memory, mcp__gemini, mcp__groq, mcp__serena, mcp__tavily, mcp__context7, mcp__memory]
rules_consulted: [memory-rules, serena-delegation, mcp-health-check, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
produces: [spec-artifact, memory-write, kg-entity]
---

# audit2plan — Autonomous Analysis → Executable Plan

**Pre-flight model resolution:** follow `skills/shared/preflight-resolution.md`

Analyze project architecture, identify problems or optimization opportunities, and generate a PDD-compatible plan for execution via `/pdd`.

**Announce at start:** "I'm using the audit2plan skill to analyze and generate a plan."

## Input

`$ARGUMENTS` — topic or problem to analyze (**required**).

If `$ARGUMENTS` is empty — ask what to analyze.

### Argument Parsing

Parse `$ARGUMENTS` for flags:

| Flag | Effect | Default |
|------|--------|---------|
| `--auto` | Skip co-design checkpoint (Phase 2.5), go fully autonomous | off (checkpoint enabled) |
| `--scope path/` | Restrict analysis to specific directory or files | auto-detect from topic |
| `--no-research` | Skip external research (Tavily/Context7) | off (research enabled) |

Everything not a flag = `<topic>` (free text description of the problem/area to analyze).

Examples:
```
/audit2plan performance bottlenecks in API layer
/audit2plan --auto --scope src/auth/ OAuth2 migration readiness
/audit2plan --no-research error handling inconsistencies
```

---

## Phases

### Phase 1 — SCOPE

Determine what to analyze and gather prior context.

#### 1a. Parse arguments

Extract from `$ARGUMENTS`:
- `topic` — everything that is not a flag (required)
- `auto_mode` — true if `--auto` present
- `scope_path` — value after `--scope` (or null)
- `no_research` — true if `--no-research` present

If `topic` is empty after parsing → `AskUserQuestion("What problem or area should I analyze?")`

#### 1b. Pre-search Vector Memory

Check if this area was already analyzed:
```
mcp__vector-memory__search_memories(query=topic, top_k=5)
```

- **Recent episode found (< 7 days):** Show summary to user. Ask: "Previous analysis found from [date]. Build on it or start fresh?"
  - Build on it → use as additional context in Phase 2
  - Start fresh → proceed without it
- **Older episode found:** Use as background context silently, don't skip analysis
- **Nothing found:** Proceed normally

#### 1c. Determine analysis scope

If `--scope` was provided:
- Validate path exists: `Bash("test -d {scope_path} && echo EXISTS")`
- If not exists → warn user, ask for correction
- Use provided path as scope

If no `--scope`:
- Infer from topic keywords using Serena:
  ```
  mcp__serena__find_file(pattern=<keywords from topic>)
  mcp__serena__list_dir(relative_path=<best guess directory>)
  ```
- Use Glob to estimate scope size:
  ```
  Glob(pattern="{scope_path}/**/*.py")  # or relevant extensions
  ```

#### 1d. Announce scope

Show to user:
```
## Scope

**Topic:** {topic}
**Directory:** {scope_path}
**Files in scope:** {N} files
**Mode:** {"autonomous" if auto_mode else "with co-design checkpoint"}
**External research:** {"disabled" if no_research else "enabled"}

Proceeding to analysis...
```

---

### Phase 2 — ANALYZE

Deep analysis using parallel sub-agents. Each agent operates independently — if one fails, others continue.

Launch **all applicable agents in a single message** (parallel execution):

#### Agent A — Structural Analysis (Serena)

```
Agent(
  subagent_type="general-purpose",
  description="audit2plan: structural analysis",
  prompt="""Analyze the codebase structure for: {topic}
  Scope: {scope_path}

  Using Serena MCP tools:
  1. get_symbols_overview(relative_path="{scope_path}", depth=1) — map all classes/functions
  2. For key symbols related to "{topic}":
     - find_referencing_symbols — identify coupling hotspots
     - find_symbol with include_body=true — understand implementation
  3. search_for_pattern — look for patterns/anti-patterns relevant to "{topic}"
  4. If relevant, read Serena memories: list_memories → read_memory for project conventions

  Analyze and return:
  - **Architecture map:** modules, layers, key abstractions
  - **Coupling hotspots:** symbols with most references (high coupling)
  - **Anti-patterns found:** with file:line references
  - **Dependency flow:** how data/control flows through the scope

  Format: structured markdown with file:line references for every finding.
  Max 500 words. Focus on findings relevant to "{topic}"."""
)
```

#### Agent B — Deep Reasoning (Sequential Thinking)

```
Agent(
  subagent_type="general-purpose",
  description="audit2plan: deep reasoning",
  prompt="""Use Sequential Thinking (mcp__sequential-thinking__sequentialthinking) to analyze: {topic}
  Scope: {scope_path}

  Before thinking, read key files in scope to have concrete evidence.

  Perform 8-12 step analysis:
  1. Problem formulation — define what "{topic}" means in this codebase context
  2. Hypothesis generation — what could be wrong / suboptimal?
  3-6. Evidence gathering — read specific files, check patterns, validate hypotheses
  7-8. Alternative evaluation — compare possible approaches
  9-10. Solution synthesis — propose concrete improvements
  11-12. Risk assessment — what could go wrong with proposed changes?

  Use branchFromThought when exploring competing hypotheses.
  Use isRevision=true when evidence contradicts earlier assumptions.

  Return:
  - **Issues found:** ranked by severity (CRITICAL/HIGH/MEDIUM/LOW)
  - **Root causes:** why each issue exists
  - **Proposed solutions:** concrete, actionable
  - **Risks:** what could go wrong

  Format: structured markdown. Max 600 words."""
)
```

#### Agent C — External Context (conditional)

**Skip if `no_research` is true.** Otherwise:

```
Agent(
  subagent_type="researcher",
  description="audit2plan: external research",
  prompt="""Research best practices and patterns for: {topic}

  1. Search for industry best practices:
     mcp__tavily__tavily_search(query="{topic} best practices architecture patterns")

  2. If the project uses specific libraries/frameworks related to the topic:
     mcp__context7__resolve-library-id → mcp__context7__query-docs
     for relevant library documentation

  3. Search for common pitfalls and anti-patterns related to "{topic}"

  Return:
  - **Best practices:** 3-5 most relevant recommendations from industry
  - **Common pitfalls:** what to avoid
  - **Library-specific guidance:** if applicable
  - **References:** sources used

  Format: structured markdown. Max 400 words. Only include genuinely useful findings."""
)
```

#### Merge Findings

After all agents complete, merge results into a unified findings list:

```markdown
## Analysis Findings

| # | Severity | Source | Finding | Location | Evidence |
|---|----------|--------|---------|----------|----------|
| 1 | CRITICAL | structural | {description} | {file:line} | {brief evidence} |
| 2 | HIGH | reasoning | {description} | {file:line} | {brief evidence} |
| 3 | MEDIUM | external | {description} | — | {source reference} |
| ... |

**Agents completed:** {list which succeeded}
**Agents failed:** {list which failed, if any}
```

Sort by severity (CRITICAL → HIGH → MEDIUM → LOW), then by source confidence (structural > reasoning > external).

Deduplicate: if multiple agents found the same issue, merge into one entry noting agreement (higher confidence).

---

### Phase 2.5 — CO-DESIGN CHECKPOINT

**Skip condition:** if `--auto` flag was passed, skip this phase entirely and proceed to Phase 3.

#### Present findings

Show the merged findings to the user:

```markdown
## Analysis Complete

**{N} findings** across {scope_path} ({X} critical, {Y} high, {Z} medium, {W} low)

| # | Severity | Finding | Location |
|---|----------|---------|----------|
| 1 | CRITICAL | {short description} | {file:line} |
| 2 | HIGH | {short description} | {file:line} |
| ... | (top 10 findings) |

**Що пропонується:** {2-3 речення українською — що саме змінити, навіщо, який очікуваний результат. Писати простою мовою, не технічним жаргоном. Фокус на цінності для проєкту.}

Наприклад:
> Пропоную виправити хибне визначення помилок MCP (85% хибних спрацювань), додати ротацію логів щомісяця, та інтегрувати моніторинг здоров'я серверів в `/actualize`. Це дасть чисті дані для аналітики та видимість проблем інфраструктури.
```

#### Get user feedback

```
AskUserQuestion("Що скажеш? Пріоритети вірні? Щось пропустив?

Опції:
- 'go' / 'ок' / 'looks good' → переходжу до синтезу рішень та генерації плану
- Корекції → скоригую знахідки
- 'expand on #N' → покажу деталі по конкретній знахідці
- 'drop #N' → приберу хибну знахідку
- 'add: ...' → додам контекст або знахідку, яку пропустив")
```

#### Incorporate feedback

Based on user response:

| User says | Action |
|-----------|--------|
| "go" / "looks good" / confirms | Proceed to Phase 3 |
| Adjusts priorities | Re-sort findings by user priority |
| Flags false positive ("drop #N") | Remove finding, note as user-dismissed |
| Adds context ("add: ...") | Add as new finding with source=user, severity per user |
| Asks to expand ("expand on #N") | Show full evidence for that finding, then ask again |
| Redirects focus | Update topic/direction, optionally re-run specific agent |
| "stop" / "cancel" | Save findings to VM as partial episode, exit gracefully |

---

### Phase 3 — SYNTHESIZE

Generate solutions from findings, validate with cross-model critique, rank by impact.

#### 3a. Generate solutions

For each finding (or cluster of related findings), propose a solution:

```markdown
## Proposed Solutions

### Solution 1: {title}
**Addresses:** Finding #{N} ({severity})
**What to change:** {concrete description of the change}
**Files:** {list of files to modify/create}
**Impact:** {what improves — performance, maintainability, security, etc.}
**Effort:** S | M | L
**Dependencies:** {which solutions must come first, or "none"}
```

Group related findings into a single solution where they share root cause. One finding may map to multiple solutions (alternatives), but prefer one clear recommendation per finding.

#### 3b. Cross-model critique (parallel)

Launch Groq and Gemini in parallel to review proposed solutions.
**Fallback:** see `skills/shared/fallback-chains.md` — Groq→Cerebras, Gemini→Mistral.

**Groq** (fallback: Cerebras):
```
mcp__groq__chat_completion(
  model="{default_groq}",
  temperature=0.3,
  max_completion_tokens=2000,
  messages=[{
    role: "user",
    content: "Review these proposed solutions for: {topic}

    FINDINGS:
    {merged findings table}

    PROPOSED SOLUTIONS:
    {all solutions with details}

    For each solution evaluate:
    1. Feasibility (1-5): can this actually be implemented as described?
    2. Risks: what could go wrong?
    3. Missed alternatives: is there a simpler/better approach?

    Return JSON:
    [{
      \"solution_id\": 1,
      \"feasibility\": 4,
      \"risks\": [\"risk description\"],
      \"alternatives\": [\"alternative approach\"],
      \"verdict\": \"approve\" | \"revise\" | \"reject\"
    }]"
  }]
)
```

**Gemini** (fallback: Mistral-large):
```
mcp__gemini__generate_text(
  prompt="You are a senior architect reviewing proposed changes for: {topic}

  FINDINGS:
  {merged findings table}

  PROPOSED SOLUTIONS:
  {all solutions with details}

  For each solution, focus on:
  1. Blind spots — what hasn't been considered?
  2. Unintended consequences — could this break something else?
  3. Simpler alternatives — is there an 80/20 solution?
  4. Implementation order — are dependencies correct?

  Return structured analysis per solution:
  - Verdict: approve / revise / reject
  - Blind spots found
  - Simpler alternative (if any)
  - Recommended adjustments"
)
```

#### 3c. Merge critiques

| Groq | Gemini | Action |
|------|--------|--------|
| approve | approve | **High confidence** — proceed as-is |
| approve | revise | Apply Gemini's adjustments, note as **medium confidence** |
| revise | approve | Apply Groq's adjustments, note as **medium confidence** |
| revise | revise | Merge both adjustments, note **needs attention** |
| reject (either) | — | Remove solution or fundamentally revise, explain why |
| new alternative suggested | — | Add to options, evaluate against original |

**Graceful degradation:** if primary model fails, try fallback (Groq→Cerebras, Gemini→Mistral per `skills/shared/fallback-chains.md`). If both primary and fallback fail, proceed with available critique. If all fail, use Claude's own assessment and note reduced confidence.

#### 3d. Rank and order

Sort final solutions by:
1. Impact (desc) — CRITICAL findings addressed first
2. Effort (asc) — quick wins before large refactors
3. Dependencies — dependent solutions after their prerequisites

Present final ranked list:

```markdown
## Solution Plan

| Priority | Solution | Addresses | Impact | Effort | Confidence |
|----------|----------|-----------|--------|--------|------------|
| 1 | {title} | #1, #3 | CRITICAL fix | S | High |
| 2 | {title} | #2 | Performance +30% | M | Medium |
| 3 | {title} | #4, #5 | Maintainability | L | High |

**Models consulted:** {Groq: yes/no, Gemini: yes/no}
**Cross-model agreement:** {X}% of solutions approved by both
```

---

### Phase 4 — PLAN

Convert approved solutions into a PDD-compatible plan file.

#### 4a. Convert solutions to PDD steps

For each approved solution (in dependency order), create 1-3 PDD steps:

**Rules:**
- Each step = one atomic change (single concern, 2-5 min implementation)
- Step title: verb + object (e.g., "Add retry logic to API client")
- Files section: exact relative paths from repo root with `Create:` / `Modify:` / `Test:` prefixes
- Instructions: detailed enough for a sub-agent with zero prior context
  - What to implement (specific changes, not vague descriptions)
  - What commands to run for verification (test commands, lint, etc.)
  - Expected results
- Include empty Verification section with Gemini/Groq placeholders

**Step count guidance:**
- 3-8 steps: small focused audit (single module)
- 8-15 steps: medium audit (multiple modules)
- 15-20 steps: large audit (cross-cutting concerns)
- \>20 steps: split into multiple plans

#### 4b. Generate plan file

File name: `.claude/plans/YYYY-MM-DD-{topic-slug}.md`

Generate slug from topic: lowercase, replace spaces with hyphens, remove special chars, max 40 chars.

Use **exact PDD template format:**

```markdown
# Plan: {topic}

**Goal:** {one sentence derived from analysis — what this plan achieves}
**Created:** {current ISO 8601 timestamp}
**Status:** pending
**Mode:** —
**Auto-commit:** yes
**Checkpoint every:** 5
**Groq model:** {default_groq} (from model-registry.md)
**Started:** —
**Completed:** —
**Base commit:** —

---

## Steps

### Step 1: {title}
**Status:** pending
**Started:** —
**Completed:** —
**Files:**
- Modify: `{exact/path}`
- Create: `{exact/path}`
- Test: `{tests/exact/path}`

{Detailed instructions:}
1. {What to implement}
2. {Verification commands}
3. {Expected results}

#### Verification
- **Gemini:** —
- **Groq:** —
- **Reworks:** 0

---

### Step 2: {title}
...

---

## Analytics

| Metric | Value |
|--------|-------|
| Total steps | {N} |
| Completed | — |
| Reworks required | — |
| Scope violations caught | — |
| Total duration | — |
| Avg step duration | — |
```

Write the plan using the `Write` tool.

#### 4c. Validate plan

After writing, perform basic validation:

1. **File paths:** for each `Modify:` path, check file exists (`Bash("test -f {path}")`)
2. **Parent dirs:** for each `Create:` path, check parent dir exists
3. **Step order:** verify dependencies are satisfied (no step references a file created in a later step)
4. **Step count:** warn if <3 (too few) or >20 (consider splitting)

If validation finds issues → auto-fix where possible (reorder steps, fix paths), warn user about remaining issues.

#### 4d. Present to user

```markdown
## Plan Generated

**File:** `.claude/plans/{filename}.md`
**Steps:** {N}
**Estimated scope:** {S/M/L effort}

| # | Step | Files | Effort |
|---|------|-------|--------|
| 1 | {title} | {count} files | S |
| 2 | {title} | {count} files | M |
| ... |

**Next:** Run `/pdd {filename}` to execute this plan.
```

#### 4e. Підсумковий звіт

Після представлення плану — вивести на екран стислий звіт українською:

```markdown
## Звіт аудиту

### Що зроблено
- Проаналізовано: {scope_path} ({N} файлів / модулів)
- Знайдено: {N} знахідок ({X} critical, {Y} high, {Z} medium, {W} low)
- Запропоновано: {M} рішень → {K} кроків у плані PDD

### Використані інструменти
| Інструмент | Роль | Результат |
|------------|------|-----------|
| Serena | Структурний аналіз коду | {N} символів / файлів проаналізовано |
| Sequential Thinking | Архітектурний reasoning | {N} кроків аналізу |
| {WebSearch/Tavily} | Зовнішнє дослідження | {N} джерел (або "пропущено --no-research") |
| Groq ({model}) | Критика рішень: feasibility + risks | {verdict summary} |
| Gemini | Критика рішень: blind spots + alternatives | {verdict summary} |
| Cross-model agreement | Консенсус | {X}% рішень підтверджено обома моделями |

### Прогнозовані покращення
{Для кожного рішення — 1 рядок українською: що зміниться і який ефект}

Наприклад:
- **Виправлення false positives в error detection** → чисті дані в mcp-errors.jsonl, достовірна аналітика в actualize
- **Адаптивні тіри верифікації** → економія ~40% API-викликів на простих кроках, посилена перевірка критичних
- **DPMO dashboard** → вимірювана якість PDD процесу, тренди по проєктах

### Наступний крок
`/pdd {filename}`
```

Звіт виводиться на екран як частина відповіді — не зберігається у файл.

---

### Phase 5 — REMEMBER

Store analysis results in memory systems for future reference.

#### 5a. Vector Memory — episode

Always store an episode summarizing the audit:

```
mcp__vector-memory__store_memory(
  content="audit2plan: analyzed '{topic}' in {scope_path}. Found {N} issues ({X} critical, {Y} high). Generated plan: {filename} with {M} steps. Key findings: 1) {top finding}, 2) {second finding}, 3) {third finding}. Solutions proposed: {solution count}. Cross-model agreement: {X}%.",
  memory_type="episode",
  tags=["audit2plan", "analysis", "{topic-slug}"]
)
```

#### 5b. Vector Memory — lessons (conditional)

Store lessons only if the analysis revealed something surprising or non-obvious:

```
mcp__vector-memory__store_memory(
  content="LESSON from audit2plan ({topic}): {description of insight}. Context: {what made this non-obvious}. Implication: {how this should inform future work}.",
  memory_type="lesson",
  tags=["audit2plan", "lesson", "{relevant-domain}"]
)
```

Skip if all findings were expected/routine.

#### 5c. Knowledge Graph — entities (conditional)

Only if the analysis revealed meaningful entity relationships worth tracking:

```
mcp__memory__create_entities(entities=[
  {name: "{component}", entityType: "component", observations: ["{key finding about this component}"]},
  {name: "{module}", entityType: "module", observations: ["{architectural role}"]}
])

mcp__memory__create_relations(relations=[
  {from: "{component_A}", to: "{component_B}", relationType: "depends_on"},
  {from: "{component}", to: "{issue}", relationType: "has_issue"}
])
```

Skip if no meaningful entity relationships were discovered.

#### 5d. Graceful degradation

If any memory system fails (VM, KG), log a warning and continue. Memory storage is supplementary — the plan file is the primary output and is already saved to disk.

---

## Error Handling

| Situation | Behavior |
|-----------|----------|
| MCP server unavailable (Serena) | Skip structural analysis agent, proceed with reasoning + research |
| MCP server unavailable (Groq) | Skip Groq critique, use Gemini only (note reduced confidence) |
| MCP server unavailable (Gemini) | Skip Gemini critique, use Groq only (note reduced confidence) |
| Both Groq + Gemini unavailable | Claude self-assessment for critique (warn user, reduced quality) |
| Sequential Thinking unavailable | Use direct analysis instead of structured reasoning |
| Empty analysis results (no findings) | Report "clean audit", suggest broader scope or different topic |
| Plan generation fails | Save findings as `.claude/docs/{topic}-audit.md` report instead |
| User cancels at co-design checkpoint | Save partial findings to VM as episode, exit gracefully |
| Vector Memory unavailable | Skip REMEMBER phase, warn user |
| Knowledge Graph unavailable | Skip KG storage silently, continue |

**Required tools:** Glob, Grep, Read, Write, Bash (core functionality works without any MCP)
**Recommended:** Serena (structural analysis), Sequential Thinking (deep reasoning)
**Optional:** Groq, Gemini (cross-model critique), Tavily, Context7 (external research), VM, KG (memory)

## Edge Cases

| Situation | Handling |
|-----------|----------|
| Very large scope (>100 files) | Warn user: "Scope contains {N} files. Consider narrowing with `--scope`. Continue anyway?" |
| Very small scope (<3 files) | Proceed normally, but note that findings may be limited |
| Topic too vague (e.g., "improve everything") | Ask user to clarify: "What specific aspect? Performance, security, maintainability, architecture?" |
| No issues found | Report clean audit. Suggest: "Try `/check-production-ready` for deeper resilience check or `/code-review` for quality analysis" |
| Conflicting findings between agents | Note disagreement in findings table, present both perspectives |
| All solutions rejected by critics | Re-examine findings, propose alternatives, or suggest manual review |

## Integration

| Skill | Integration |
|-------|-------------|
| `/pdd` | Primary consumer — execute the generated plan |
| `/backlog` | Alternative output — use for non-executable improvement lists |
| `/code-review` | Complementary — run before audit2plan for quality baseline |
| `/check-production-ready` | Complementary — run for production-specific concerns |
| `/brainstorming` | Upstream — brainstorm solutions for complex findings |
| `/co-design` | Embedded — Phase 2.5 checkpoint uses co-design patterns |
| `/actualize` | Downstream — run after to sync session state |

## Token Budget

Target: complete full audit2plan cycle in <50K tokens.

| Phase | Estimated tokens | Strategy |
|-------|-----------------|----------|
| Phase 1 (SCOPE) | ~2K | Direct tool calls, minimal |
| Phase 2 (ANALYZE) | ~15K | Delegated to sub-agents (doesn't count against main) |
| Phase 2.5 (CO-DESIGN) | ~3K | User interaction, tables |
| Phase 3 (SYNTHESIZE) | ~10K | Solutions + critique calls |
| Phase 4 (PLAN) | ~8K | Plan generation + validation |
| Phase 5 (REMEMBER) | ~2K | Memory store calls |
| **Orchestration overhead** | ~10K | Parsing, decisions, formatting |

Delegate heavy analysis to sub-agents. Keep main context focused on orchestration and user interaction.

---

## Quick Reference

```
/audit2plan <topic>                    — analyze and generate plan
/audit2plan --auto <topic>             — skip co-design, fully autonomous
/audit2plan --scope src/ <topic>       — restrict analysis scope
/audit2plan --no-research <topic>      — skip external research

Pipeline:
  SCOPE → ANALYZE (parallel agents) → CO-DESIGN → SYNTHESIZE (cross-model) → PLAN (PDD) → REMEMBER

Output:  .claude/plans/YYYY-MM-DD-{slug}.md
Execute: /pdd {plan-file}

Agents:
  A — Serena structural analysis (architecture, coupling, patterns)
  B — Sequential Thinking deep reasoning (hypotheses, root causes)
  C — External research (best practices, docs) [optional]

Critics:
  Groq — feasibility, risks, alternatives (JSON)
  Gemini — blind spots, consequences, simpler approaches
```

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
