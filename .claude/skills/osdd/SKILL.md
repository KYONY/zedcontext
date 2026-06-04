---
name: osdd
description: "OpenSpec-Driven Development — self-contained pipeline from feature request to verified implementation with completion report."
user_invocable: true
argument-hint: "[feature description | execute <plan> | verify | status]"
model: opus
effort: xhigh
tier: workflow
tools_used: [Bash, Read, Write, Edit, Task, AskUserQuestion, mcp__atlassian, mcp__cerebras, mcp__context7, mcp__gemini, mcp__groq, mcp__memory, mcp__mistral, mcp__sequential-thinking, mcp__tavily, mcp__vector-memory]
rules_consulted: [grounded-execution, memory-rules, mcp-health-check, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
produces: [spec-artifact, sources-manifest, code-edit, commit, memory-write]
---

# /osdd — OpenSpec-Driven Development

> v2.2.0 | Self-contained pipeline | No sub-skill delegation | State machine resume | Completion report | Runtime-gate (SMOKE) + 3rd-party guards | Grounded-execution (GROUND gate)

**Pre-flight model resolution:** follow `skills/shared/preflight-resolution.md`

From vague feature request to verified, archived implementation — with a full report.

**Core principle:** Specify before building. Reflect after each step. Verify against the spec. Report what happened.

## INVARIANT — Grounded execution (inviolable)

> Enforces `rules/grounded-execution.md`. This block overrides any later instruction that would relax it. It cannot be skipped, voted away, or "necessitated" by a sub-agent.

Closed-loop verification (code ↔ spec) cannot detect a false premise. Fantasy enters at the spec, gets laundered into an "approved decision," and every downstream verifier honestly passes it. Therefore:

1. **FACT ≠ DECISION.** A claim about external reality (semantics, enumerations, values, real-state user-facing copy, scope boundaries) is a **FACT** and MUST cite a resolvable source. A choice ("use a cache", "name it `status`") is a **DECISION** and needs no source. The agent makes decisions; it does **not** invent facts.
2. **Scope = narrowest authority.** What gets built is the `scope_authority`'s in-scope set — never the union of everything visible in a wider data source. "It was in the full table" is not authorization.
3. **AI-generated content is PROVISIONAL** until verified against a source or ratified by the user. "Approved" does not launder a fabricated fact into truth.
4. **The user is the only escape valve.** Only the user expands scope or ratifies an unsourced fact. No model, sub-agent, or verifier vote may do either.
5. **Never silent-pass.** Phase 2.5 GROUND blocks the pipeline on unsourced facts, contradicted claims, and out-of-scope items until a human resolves them.

**Announce at start:** "OSDD v2 — self-contained pipeline from discovery to report."

## Pipeline

```
INIT → DISCOVERY → SPEC → GROUND → PLAN → EXECUTE → REFLECT → DE-SLOP → VERIFY → REPORT
  0        1         2      2.5      3        4         5         6         7        8
```

GROUND (2.5) is a hard source-of-truth gate — see the INVARIANT above and `skills/shared/source-of-truth.md`.

## Subcommands

```
/osdd <description>         FULL — run entire pipeline
/osdd execute [plan]        EXEC — skip discovery+spec, start from Phase 4
/osdd ground               GROUND — run source-of-truth gate only (Phase 2.5)
/osdd verify                VERIFY — run multi-model verification only (Phase 7)
/osdd status                STATUS — show current pipeline state
```

Parsing `$ARGUMENTS`:
- Empty or feature text → FULL (Phase 0)
- Starts with `execute` → Phase 4 (optional plan file path)
- `ground` → Phase 2.5
- `verify` → Phase 7
- `status` → show progress from session.md

---

## Session State Machine

OSDD tracks state in `.claude/osdd/session.md` (YAML frontmatter + markdown body).

**On every phase transition:**
1. Update `current_phase`, `next_phase`, `updated` in frontmatter
2. Append phase summary to body
3. If interrupted (user stops, /compact, context limit) → resume from `next_phase`

**Resume logic (Phase 0):**
- If `.claude/osdd/session.md` exists with `status: in-progress` → read `next_phase`, offer to resume
- User confirms → skip to that phase with existing artifacts
- User declines → archive old session, start fresh

Template: `references/session-template.md`

---

## Phase 0: INIT

1. **Parse input:** extract feature description from `$ARGUMENTS`
2. **Check for existing session:** read `.claude/osdd/session.md` if exists
   - `status: in-progress` → offer resume from `next_phase`
   - `status: completed` → start fresh (archive old)
3. **Search memory (parallel):**
   - VM: related past work, lessons, patterns
   - Serena: project structure, architecture
   - KG: component relationships
4. **Create session:** copy `references/session-template.md` → `.claude/osdd/session.md`, fill in feature name, timestamps
5. **Record base commit:** `git rev-parse HEAD` → save to session frontmatter `base_commit`
6. **Update session:** `current_phase: 0, next_phase: 1`

---

## Phase 1: DISCOVERY

Interactive dialogue to understand what the user wants.

### 1a. GATHER — Context Collection

Ask meta-questions to close knowledge gaps:

- **Goal** — what should this feature achieve?
- **Users** — who will use it?
- **Constraints** — tech stack, dependencies, performance
- **Success criteria** — how will we know it works?
- **Non-goals** — what is explicitly out of scope?
- **Prior art** — has something similar been tried?
- **Sources of truth** — where do the *facts* live (API contracts, data tables, Confluence pages, Jira tickets, library docs)? Capture how to resolve each (file path / URL / `atlassian:page/<id>` / `context7:<lib>`). Any factual claim later must trace to one of these.
- **Scope authority** — is there a document that defines what's IN this iteration vs deferred (iteration tracker, MVP cut, ticket list)? If yes, name it — it, not any wider source, defines scope. If a wider superset source exists (e.g. a full status table), flag it explicitly as **not** the scope boundary.

**Also pull context automatically (parallel):**
- Serena: project structure, conventions
- VM: past lessons related to the feature
- KG: component dependencies

**Library source inspection (mandatory when applicable).** If the feature depends on nuanced 3rd-party library behavior — state persistence (localStorage/cookies/IndexedDB), reactive/async ordering, observability rendering (Phoenix/Grafana/Sentry views), framework lifecycle hooks — grep/read the relevant library source (not just docs). Note any quirks discovered as input to Failure Modes (Phase 2). Trigger examples: `gr.BrowserState`, Svelte `$:` reactives, OpenTelemetry span semantics, LangChain callback ordering. 5 minutes here can save a post-revert RCA. Lesson behind this: VM memory id 89.

**"Dump" mode:** Accept unstructured input (notes, file refs). Summarize, identify gaps, ask follow-ups.

**Exit criterion:** You can articulate edge cases and trade-offs back to the user, INCLUDING any 3rd-party-library quirks discovered.

### 1a-bis. ANALYZE — Deep Problem Analysis

**Trigger:** Always-on. Runs after 1a GATHER completes, before 1b REFINE starts. No conditional skip.

**Inputs:**
- Full 1a GATHER output (meta-question answers + Serena/VM/KG summaries)
- Feature description from session.md

**Mechanism — sequential thinking chain (10–12 thoughts):**

```
mcp__sequential-thinking__sequentialthinking(
  thought="""Ти аналізуєш фічу перед тим, як команда почне її проектувати.
Твоя задача — копнути глибоко до коренів проблеми, а не ковзати по симптомах.
Відповідай українською мовою.

КОНТЕКСТ З 1a GATHER:
{gather_output}

ФІЧА: {feature_description}

Пройди 10–12 кроків думки, обов'язково покривши ВСІ шість вимірів:
  1. Корені проблеми — пошук через "чому" хоча б на 3 рівні вглиб, без симптомів
  2. Скриті припущення — що ми беремо як данність, що може не триматись
  3. Альтернативні формулювання задачі — чи можна сформулювати інакше з іншим очевидним рішенням
  4. Контр-приклади — випадки, де припущене рішення провалиться
  5. Граничні випадки — edge cases та вироджені входи
  6. Формування конечного переліку пропозицій — консолідація у замкнутий список

На фінальному кроці згенеруй артефакт у фіксованому форматі (див. нижче).""",
  thoughtNumber=1,
  totalThoughts=11,
  nextThoughtNeeded=True
)
```

Продовжуй викликати з інкрементованим `thoughtNumber`, поки модель не закриє ланцюг з `nextThoughtNeeded=False`. Бюджет: 10–12 кроків.

**Thinking checklist (must cover):**

1. **Корені проблеми** — не симптоми. Питай "чому" хоча б на 3 рівні вглиб.
2. **Скриті припущення** — що береться як данність.
3. **Альтернативні формулювання задачі** — інший фрейминг → інше очевидне рішення.
4. **Контр-приклади** — кейси, де припущене рішення не працює.
5. **Граничні випадки** — edge cases та degenerate inputs.
6. **Формування конечного переліку пропозицій** — замкнутий, не "more to come".

**Output artifact: `.claude/osdd/discovery-analysis.md`**

Мова: **українська**. Проста, без жаргону де можна уникнути.

Фіксована структура (ВСІ секції обов'язкові, у заданому порядку):

```markdown
# Аналіз проблеми: {feature name}

## Короткий опис контексту

{1–2 абзаци простою мовою — що відбувається і чому ми про це говоримо.
Без технічних деталей, достатньо щоб читач зрозумів рамку.}

## Перелік пропозицій

### 1. {Коротка назва пропозиції}

**Проблема.** {Що зараз не працює або працює погано, і чому саме це є
коренем проблеми, а не симптомом. Конкретно, без води.}

**Пропозиція.** {Що саме пропонується змінити — одним-двома реченнями,
зрозумілою мовою, без жаргону де його можна уникнути.}

**Прогнозований результат.** {Що це нам дозволить зробити / від чого
звільнить / який ефект очікуємо. Обов'язкові форми: "це дозволить …",
"це прибере …", "це зробить можливим …".}

### 2. {наступна пропозиція}
...
```

**Hard invariants** (ENFORCE при написанні та перевірці артефакту):

1. **Мова: українська.** Не англійська, не російська. Промпт явно вказує: "Відповідай українською мовою."
2. **Конечний перелік.** Без "more to come", без "…and others". Модель зобов'язана замкнути список.
3. **Триада у кожному пункті.** **Проблема → Пропозиція → Прогнозований результат** у саме такому порядку. Пункт без однієї з частин — невалідний.
4. **Зрозуміла мова.** Без копіювання технічних шматків з design-документів. Перефразовувати у plain language.

**User interaction (micro-ALIGN):**

1. Роздрукуй вміст `discovery-analysis.md` у діалог.
2. Запитай користувача: _"Чи все вірно сформульовано? Додай/прибери/відкоригуй пункти, або скажи `GO` для переходу у 1b REFINE."_
3. На фідбек користувача — редагуй файл inline і перепоказуй; цикл триває до `GO`.
4. Максимум 3 раунди правок; на вичерпанні — збережи поточну версію, іди далі з поміткою у session log.

**Minimal example** (тон і формат-anchor для моделі):

```markdown
# Аналіз проблеми: кешування результатів API

## Короткий опис контексту

Команда скаржиться, що dashboard повільно відкривається, коли багато
користувачів одночасно запитують один і той самий звіт. Сирий API
кожен раз виконує важкі SQL-запити, хоча дані змінюються раз на годину.

## Перелік пропозицій

### 1. Додати in-memory кеш на рівні API-endpoint

**Проблема.** Однакові запити від різних користувачів у межах години
йдуть у базу повторно. Це не питання повільної бази — це відсутність
шару, який би пам'ятав результати між викликами.

**Пропозиція.** Додати кеш на рівні endpoint'а з TTL 15 хвилин —
ключем виступає хеш запиту, значенням — серіалізована відповідь.

**Прогнозований результат.** Це дозволить віддавати повторні запити
за мілісекунди замість секунд, прибере навантаження на базу у пікові
моменти, зробить можливим масштабування без додавання реплік БД.
```

**Fallback — sequential-thinking MCP unavailable:** Use Opus self-prompted analysis with the same 6-dimension checklist (same Ukrainian prompt, same output schema, same invariants). Log `fallback: opus_self` in session metadata so the report surfaces the degradation.

**Update session:** append 1a-bis outcome to Phase Outputs; `current_phase` remains 1.

### 1b. REFINE — Section-by-Section

Break the feature into logical sections. For each:

1. Brainstorm 5-10 options
2. User curates (keep/remove/combine)
3. Gap check — "anything missing?"
4. Draft the section
5. Iterate until "looks good"

Start with sections that have the **most unknowns**.

### 1c. VALIDATE — Fresh Eyes

Dispatch a sub-agent that has NOT seen the discovery dialogue. Embed the full discovery summary (literal text, not a placeholder) and require strict JSON output matching the schema below.

```
Agent(
  subagent_type="general-purpose",
  model="opus",
  description="OSDD: fresh-eyes validation",
  prompt=f"""Review this feature spec for clarity and completeness.
You have NOT seen the design conversation.

<spec>
{discovery_summary_text}
</spec>

Evaluate: clarity, completeness, assumptions, contradictions, actionability.

ALSO flag (grounded-execution checks — treat as high-severity blockers):
- Any FACT about external reality (semantics, codes/enums, data values, real-state user-facing copy, scope boundaries) presented WITHOUT a cited source.
- Any decision that sanctions inventing facts ("source = AI draft", "generate the copy", "infer the mapping") — the content it produces is provisional and unverified.
- Any scope item that looks pulled from a wider source than the stated scope authority.

<output_schema>
{{
  "verdict": "CLEAR | NEEDS_REVISION",
  "blockers": [
    {{"issue": "string", "severity": "high | medium | low", "location": "section or phrase", "recommendation": "string"}}
  ],
  "risks": [
    {{"concern": "string", "severity": "high | medium | low", "mitigation": "string"}}
  ],
  "suggestions": [
    {{"improvement": "string", "optional": true}}
  ]
}}
</output_schema>

<output_example>
{{"verdict":"NEEDS_REVISION","blockers":[{{"issue":"Success criteria not measurable","severity":"high","location":"§Success","recommendation":"Replace 'fast' with concrete threshold, e.g. p95 < 200ms"}}],"risks":[{{"concern":"Depends on external API without fallback","severity":"medium","mitigation":"Cache last-known response + degrade"}}],"suggestions":[]}}
</output_example>

Reply with the JSON object ONLY. No preamble. No markdown fences around the JSON.
"""
)
```

Present findings (parse `blockers`, then `risks`, then `suggestions`). Fix, acknowledge, or dismiss each. Max 2 rounds.

### 1d. ALIGN

Explicit user confirmation: **"GO"** on scope, approach, key decisions.

Save output to `.claude/osdd/discovery.md`.

**Record the source manifest:** write `.claude/osdd/sources.md` (format in `skills/shared/source-of-truth.md`) listing every source of truth gathered in 1a, with a concrete resolver per source, and mark exactly one row as `scope_authority`. Save `scope_authority` to session frontmatter. If the user could not name any source for a domain fact, that fact is an `[ASSUMPTION]` — not yet a FACT.

**Update session:** `current_phase: 1, next_phase: 2`

---

## Phase 2: SPEC

Generate design artifacts from discovery output.

### 2a. Pre-search

- **Read `.claude/osdd/discovery-analysis.md`** as direct input — the numbered problem/proposal/result triad drives proposal.md and design.md
- VM: decisions, patterns related to this feature
- KG: related component entities and dependencies

### 2b. Generate artifacts

Create in `.claude/osdd/`:

```
.claude/osdd/
├── session.md
├── discovery.md
├── discovery-analysis.md  ← Ukrainian problem analysis from 1a-bis
├── sources.md       ← source manifest + scope_authority (from 1d)
├── proposal.md      ← what and why
├── design.md        ← how (architecture, data flow, interfaces)
└── tasks.md         ← implementation tasks (ordered, with dependencies)
```

**FACT/DECISION tagging (per `rules/grounded-execution.md`):** in proposal.md and design.md, tag each claim. A claim about external reality (semantics, codes/enums, data values, real-state user-facing copy, scope items) is `[FACT: <source-ref>]` and the `<source-ref>` MUST resolve to a row in `sources.md`. A choice is `[DECISION]`. An unverified guess is `[ASSUMPTION: needs-verification]`. **No bare claim about external reality, no `[FACT]` without a source.** These tags drive Phase 2.5 GROUND.

**proposal.md** — problem statement, solution overview, success criteria, **failure modes**, non-goals (from discovery). **Traceability:** every problem statement MUST map back to a numbered item in `discovery-analysis.md` (e.g., "addresses Пропозиція #2").

**Acceptance criteria must be observable, not implementable.** Wrong: "add OTel span", "persist checkbox state", "wire up the new endpoint". Right: "Phoenix UI shows root span as `kind=chain` with JSON input/output", "uncheck → reload → checkbox is OFF (verified via `_restore_debug` log shows enabled=False)", "GET /api/foo returns 200 with `bar` field set". Reviewer must be able to verify each criterion by RUNNING the feature, not by READING the diff.

**Failure Modes section (REQUIRED in proposal.md).** Answer: "What could silently break in production that static multi-model audit would miss?" Especially for: 3rd-party library quirks (cite source/version if known from Phase 1), runtime ordering issues, observability rendering, state persistence across sessions, fallback paths exercised only under load, env-driven divergence between local/dev/stage/prod. Each failure mode should have a corresponding Plan step assertion or SMOKE check, OR an explicit "won't fix here, document in docs/X.md instead".

**design.md** — architecture, components, data flow, interfaces, error handling, constraints. **Traceability:** each design decision MUST reference the specific `discovery-analysis.md` proposal number it implements. Any enumerations, field names, or values that mirror an external system MUST be `[FACT]` with a source — do not infer them from plausibility.

**tasks.md** — ordered implementation tasks. Each task:
```markdown
### Task N: {title}
- **Files:** {list of files to create/modify}
- **Dependencies:** {task numbers this depends on}
- **Description:** {what to implement}
- **Acceptance:** {how to verify it works — observable, see "observable not implementable" rule above}
- **Smoke:** {optional — manual or scripted runtime check; required if step is auto-bumped to elevated per Phase 3 heuristics}
```

### 2c. User review

Show generated artifacts. User approves, adjusts, or requests changes.

### 2d. Save to memory (parallel)

- VM: episode (what was specified), key decisions as facts
- KG: Feature + Component entities with relations (if applicable)

**Update session:** `current_phase: 2, next_phase: 2.5`

---

## Phase 2.5: GROUND — Source-of-Truth Gate (hard gate)

> Enforces the INVARIANT and `rules/grounded-execution.md`. Full methodology: `skills/shared/source-of-truth.md`. This phase has a **stop-gate** — the pipeline does not advance to PLAN while anything is blocked. Also runnable standalone via `/osdd ground`.

**Why here:** this is the highest-leverage point — it catches fabricated facts and fantasy scope *before* they are laundered into a plan and code. Verifiers downstream check code↔spec; only GROUND checks spec↔reality.

### 2.5a. Extract

From `proposal.md` + `design.md` + `tasks.md`, collect:
- Every `[FACT: ...]` claim, plus any data value / enumeration item / user-facing string representing a real system state.
- Every `[ASSUMPTION: ...]` (these are pending blockers).
- Every item the spec will implement (codes, endpoints, features) for the scope check.

### 2.5b. Scope set-diff (deterministic — no LLM)

If `scope_authority` is set in the session:
1. Resolve it (per `sources.md` resolver — `Read`, `WebFetch`/Tavily, `mcp__atlassian__*`, `mcp__context7`).
2. Parse its in-scope set.
3. `implemented_items − in_scope_set` = **fantasy scope**. Compute with a literal set comparison (Bash/python), not a model. Each extra item is a HARD violation.

### 2.5c. Provenance check

For each fact, by source type (`skills/shared/source-of-truth.md` → Resolvers):
- **Resolvable** → fetch the source, run the PROVENANCE prompt (claim + fetched source verbatim). `CONTRADICTED` or `ABSENT` → BLOCK.
- **`human-only`** (incl. Atlassian unavailable) → cannot auto-verify → human checkpoint.
- **No source** → BLOCK as UNSOURCED.

Atlassian MCP (`mcp__atlassian__*`) is canonical for Confluence/Jira sources. If unavailable, degrade that source to `human-only` — never guess.

### 2.5d. Verdict + gate

| Condition | Action |
|-----------|--------|
| All facts SUPPORTED, no fantasy scope, nothing pending | **GROUNDED** → proceed to PLAN |
| Any CONTRADICTED | **BLOCK** — fix the spec artifact from the source, re-run 2.5 |
| Any ABSENT / UNSOURCED | **BLOCK** — attach a source, OR user ratifies it as `[ASSUMPTION]` |
| Any fantasy-scope item | **BLOCK** — remove it from spec, OR user explicitly expands scope |
| Any `human-only` source | **HUMAN CHECKPOINT** — present claims, require explicit user confirmation |

**Never silent-pass.** Only the user resolves a block by attaching a source, ratifying an assumption, or expanding scope (per the INVARIANT). Record the gate outcome (and any degradation) in session Phase Outputs — it feeds the Phase 8 report.

**Update session:** `current_phase: 2.5, next_phase: 3`

---

## Phase 3: PLAN

Convert tasks.md → executable plan with verification tiers.

### 3a. Generate plan

Read tasks.md. For each task, create a plan step:

```markdown
## Step N: {title}
- Status: pending
- Files: {file list}
- Tier: {light | standard | elevated}

### Instructions
{Detailed implementation instructions from task + design.md context}

### Assertions
{Optional hard gates — see assertion types below}

### Verification
- Verifier 1: pending
- Verifier 2: pending
- Reworks: 0
```

**Tier assignment:**

| Tier | When | Verification |
|------|------|-------------|
| `light` | Config, renames, docs, <20 LOC | Self-review only |
| `standard` | Typical code, tests | 2-model parallel (Gemini + Groq) |
| `elevated` | Architecture, security, cross-cutting | 4-model parallel + mandatory SMOKE (4h) |

**Auto-bump heuristics** — add +1 tier if step touches any of these categories (rationale: static multi-model audit cannot see library-internal quirks or rendered UI, so higher tier forces a SMOKE step):

- **External-state persistence** — localStorage, cookies, IndexedDB, LangGraph checkpoints, server sessions
- **Third-party subtle behavior** — Svelte/React reactives, async ordering, framework lifecycle hooks, library quirks discovered in Phase 1
- **Observability rendering** — Phoenix/Grafana/Sentry view, span semantic conventions, dashboard panels
- **Cross-process state** — env-vars consumed at multiple boundaries, feature flags, config that diverges per environment

Lesson behind this: VM memory id 89 (debug-api-mode regressions slipped past 4-model audit because behavior was correct per docs but wrong per library source / Phoenix UI).

Explicit override: add `[light]` or `[elevated]` to step title.

**Assertion types** (optional, per step):
- `file_exists: path` — file must exist after step
- `file_contains: path, pattern` — file must contain pattern
- `command_succeeds: cmd` — command must exit 0

### 3b. User review

Show plan. User approves, reorders, adjusts tiers, or requests changes.

Save to `.claude/plans/YYYY-MM-DD-{feature-slug}.md`. Record path in session frontmatter.

**Update session:** `current_phase: 3, next_phase: 4`

---

## Phase 4: EXECUTE

Step-by-step execution with per-step verification. **This phase has no exit points** — after all steps complete, it proceeds directly to Phase 5.

### Execution loop

For each step in plan (status: pending):

#### 4a. IMPLEMENT

Dispatch sub-agent:

```
Agent(
  subagent_type="general-purpose",
  model="sonnet",
  description="OSDD step N: {title}",
  prompt="Implement this step. Context:

  SPEC: {design.md relevant section}
  STEP: {step instructions}
  FILES: {file list}

  Rules:
  - Modify ONLY the listed files. If the step genuinely cannot be completed
    without touching a file not listed, STOP and report it — do NOT improvise
    or expand scope on your own judgment.
  - Implement only what the step + spec describe. Do NOT invent facts, values,
    enumerations, or user-facing copy. If a needed value is not in the spec or
    a cited source, STOP and report — do not fill in a plausible guess.
  - Follow existing code patterns
  - No unnecessary comments or abstractions
  - Run tests if applicable

  ---
  Status: COMPLETE | BLOCKED
  If BLOCKED: state exactly what is missing (out-of-scope file needed, or a
  value/fact with no source) so the orchestrator can escalate to the user."
)
```

If a sub-agent returns **BLOCKED**, do not work around it — surface the blocker to the user (out-of-scope changes and unsourced values are theirs to authorize, per the INVARIANT).

#### 4b. COMMIT & DIFF

```bash
git add {changed files}
git commit -m "wip(osdd): step N — {title}"
```

Get isolated diff: `git diff HEAD~1..HEAD`

#### 4c. ASSERT (hard gate)

If step has assertions:

1. **Syntax validation** — check .py (compile), .json (parse), .yaml (parse) files
2. **User assertions** — run each assertion from step definition
3. **Any failure → skip verification, go to REWORK (4f)**

#### 4d. VERIFY (tier-based)

**Light tier:** Opus self-reviews the diff against step instructions. ACCEPT if complete and correct.

**Standard tier:** Launch 2 models in parallel:

- **Gemini** → completeness: was everything in the step implemented?
  ```
  mcp__gemini__generate_text(prompt="VERIFY — Completeness.
    STEP: {title + instructions}
    DIFF: {git diff}
    Was everything implemented? Any gaps?
    Return JSON: {verdict: PASS|REWORK, findings: [...], instructions: '...'}")
  ```

- **Groq** → scope: anything beyond the step?
  ```
  mcp__groq__chat_completion(model="{default_groq}",
    messages=[{role: "user", content: "VERIFY — Scope.
    STEP: {title + instructions}
    DIFF: {git diff}
    Anything added that's not in the step? Over-engineering?
    Return JSON: {verdict: PASS|REWORK, findings: [...], instructions: '...'}"}])
  ```

**Elevated tier:** Launch 4 models in parallel — add:

- **Cerebras** → spec fidelity: does code match design.md literally?
- **Mistral** → pattern consistency: does code follow codebase conventions?

Use models from registry via pre-flight resolution: `{default_groq}`, `{default_cerebras}`, `{default_gemini}`, `{default_mistral}`.

**PROVENANCE dimension (any tier, when the step produces facts/content):** if the diff introduces data values, enumerations, or user-facing strings that represent real system state, run the provenance check from `skills/shared/source-of-truth.md` against the relevant `sources.md` source — fetch the source and feed it to the verifier verbatim. A `CONTRADICTED` or `ABSENT` claim is a REWORK that GROUND (2.5) should have caught; flag it loudly as a gate escape. Code↔spec PASS does NOT cover spec↔reality — only this dimension does.

**Large diffs (>30KB):** Split by file, verify each chunk, aggregate verdicts.

#### 4e. JUDGE

Cross-reference verdicts:

| Standard (2-model) | Action |
|---------------------|--------|
| PASS + PASS | ACCEPT |
| PASS + REWORK | Review — Opus decides |
| REWORK + REWORK | REWORK |

| Elevated (4-model) | Action |
|---------------------|--------|
| 4/4 PASS | ACCEPT |
| 3/4 PASS | ACCEPT, log dissent |
| 2/4 split | Opus reviews, decides |
| 3/4+ REWORK | REWORK |

See `skills/shared/multi-model-audit.md` for full synthesis rules.

**Hard overrides (the vote cannot accept these):**
- An item the `scope_authority` defers (fantasy scope) → **REWORK to remove**, no matter the vote. Opus may NOT keep it; only the user can expand scope.
- A `CONTRADICTED` or `UNSOURCED` fact from the PROVENANCE dimension → **REWORK**, no matter the vote.

Opus adjudication of a *scope* dissent (Groq flags an in-spec, in-authority edit as creep) stays as-is — the Groq scope verifier has a known false-positive rate on bookkeeping/coherence edits, so a flagged change that IS traceable to the step + within the scope authority may be accepted with logged dissent. The hard override applies only to items the scope authority actually excludes.

#### 4f. REWORK (if needed)

```
Agent(
  subagent_type="general-purpose",
  model="sonnet",
  description="OSDD rework step N",
  prompt="Fix ONLY these issues:
  {combined revision instructions from verifiers}

  STEP: {title + instructions}
  Current code: {files}
  Do not change anything else."
)
```

After fix: amend WIP commit, re-run verify (4d→4e). **Max 3 rework cycles.**

On exhaustion → show remaining issues to user, ask: accept or fix manually.

#### 4g. UPDATE

1. Finalize commit: `git commit --amend -m "feat(osdd): step N — {title}"`
2. Update plan step: `Status: done`, verification results, rework count
3. Update session metrics: `steps_completed += 1`, `steps_first_pass` if no rework

**Log to JSONL** (`~/.claude/logs/pdd-verify.jsonl`):
```json
{"ts":"...","project":"...","plan":"...","step":N,"step_title":"...","tier":"standard","gemini_verdict":"PASS","groq_verdict":"PASS","final_verdict":"ACCEPT","rework_cycle":0,"diff_lines":42,"files_changed":2}
```

#### 4h. SMOKE (runtime gate)

**Trigger:** step has a `Smoke:` field in tasks.md/plan, OR step is `elevated` (explicit or auto-bumped per Phase 3 heuristics).

**Goal:** verify the step's acceptance criterion is observable in the running system — not just inferred from the diff. Closes the gap that static multi-model audit cannot see: library quirks, rendered UI, dashboard panels, end-to-end behavior.

**Forms (pick what fits the change):**
- **Backend / API step:** `curl` the endpoint; parse response; assert observable fields.
- **UI / state-persistence step:** restart the relevant container (volume-mount auto-reloads); ask user to perform 3–5 click steps in the browser; tail logs filtered for the new diagnostic log lines added in the step.
- **Tracing / observability step:** trigger the code path; open Phoenix/Grafana/Sentry view; verify the visible artifact (span kind, panel value, error grouping). Screenshot or paste the visible state into session.md.
- **3rd-party library step:** open the relevant library source file (the one inspected in Phase 1); confirm the workaround still applies for the installed version; add/update version-assert if the workaround is version-pinned.

**If SMOKE fails:** goto 4f REWORK with revision instructions = "smoke check failed: <observation>". Static verifier verdicts (4d) do not override SMOKE.

**Record:** append observed result to session.md `Phase Outputs` for the step (one line: "SMOKE: <what was checked> → <what was seen>"). This becomes input to the Phase 8 report.

### After all steps

Print: `All {N} steps executed. Proceeding to Phase 5 (Reflect).`

**Update session:** `current_phase: 4, next_phase: 5`

**⚠️ DO NOT** suggest committing, archiving, or reporting here. The pipeline continues.

---

## Phase 5: REFLECT

Post-execution analysis of the **complete changeset** (not per-step).

### 5a. Gather

```bash
git diff {base_commit}..HEAD --stat
git diff {base_commit}..HEAD
```

Load: proposal.md, design.md (the spec this was built against).

### 5b. Multi-model reflection

Launch all available models in parallel. Each evaluates the full diff against the spec:

**Groq** — Scope discipline + test coverage:
- Anything beyond spec? Gold-plating? Missing tests?

**Cerebras** — Spec compliance:
- Does implementation match spec literally? Missing pieces? Contradictions?

**Gemini** — Architecture fit + **Runtime risk**:
- Integration with existing code? Scalability? Error handling?
- Runtime risk: if this ships to prod, what silently breaks that static review cannot see? Specifically: 3rd-party library quirks (read library source if cited in Phase 1), observability rendering, state persistence edge cases, env-driven divergence. Output one section of dimensions["runtime_risk"] in addition to architecture findings.

**Mistral** — Code coherence:
- Pattern consistency? Readability? Abstraction level?

Each returns JSON: `{verdict, dimensions: {name: "PASS|FAIL: reason"}, revision_instructions}`

### 5c. Synthesize

Cross-reference using consensus rules from `skills/shared/multi-model-audit.md`.

**Dimension ownership** — weight each model on its focus area:

| Dimension | Primary | Secondary |
|-----------|---------|-----------|
| Scope discipline | Groq | Cerebras |
| Test coverage | Groq | Mistral |
| Spec compliance | Cerebras | Groq |
| Architecture fit | Gemini | Mistral |
| Pattern consistency | Mistral | Gemini |

### 5d. Act on findings

- All ACCEPT → proceed to Phase 6
- Issues found → fix them (inline, not subagent for small fixes), commit as `fix(osdd): address reflect findings`. Fixes address spec-compliance/scope/coherence findings only — they MUST NOT introduce new scope or unsourced facts/values/copy. A fix that would need an out-of-scope change or an unsourced value is a STOP-and-ask, not an inline edit.
- Max 2 reflection cycles on the full changeset
- Exhausted → show to user, ask: accept or fix

**Update session:** `current_phase: 5, next_phase: 6`

---

## Phase 6: DE-SLOP + GUARD

Single cleanup pass over the full diff — removes AI slop AND adds anti-regression guards for any 3rd-party workaround introduced.

```bash
git diff {base_commit}..HEAD
```

### 6a. DE-SLOP (remove)

**Remove AI artifacts:**
- Premature abstractions (helper class for one-time use)
- Defensive over-handling (try/catch around infallible calls)
- Unnecessary configurability
- Verbose comments on obvious code
- Gold-plating (fancy error messages nobody asked for)

**Rules:**
- Only REMOVES code, never adds
- Re-run tests after cleanup — must still pass
- Skip if reflect (Phase 5) found no issues on first pass

### 6b. GUARD (add for workarounds)

If the implementation introduced a workaround for a 3rd-party library quirk (BrowserState bug, Svelte reactive, OTel attribute keys, etc.) — REQUIRE all of:

1. **Version pin** in the dependency manifest (`pyproject.toml`, `package.json`, etc.) — exact version, not range.
2. **Runtime version-assert** — at process startup, compare installed version to tested version; emit `logger.warning` with reference to the docs file (see #3) if mismatched.
3. **Doc file** in `docs/` — explain the bug (link to library source), the workaround, manual repro steps, upgrade checklist ("what to check before bumping the dep").
4. **Inline code comment** at the workaround site — one line, references the docs file.

Without these four guards, the workaround can silently break on next dependency bump. Lesson behind this: VM memory id 89.

### 6c. Commit

`refactor(osdd): de-sloppify {feature}` (or two commits if both DE-SLOP and GUARD touched files: `refactor` + `chore(deps): pin + guard {dep}`)

**Update session:** `current_phase: 6, next_phase: 7`

---

## Phase 7: VERIFY

Final multi-model verification of the complete implementation against the spec.

### 7a. Gather

- Load all spec artifacts (proposal.md, design.md, tasks.md)
- Full diff: `git diff {base_commit}..HEAD`
- List of all files changed

### 7b. Parallel audit

Launch 4 models, each with the full spec + full diff:

- **Gemini** — Completeness: all tasks implemented? Gaps between design and code?
- **Groq** — Scope: anything not traceable to spec?
- **Cerebras** — Fidelity: field names, types, behaviors match spec?
- **Mistral** — Coherence: artifacts consistent with each other?

**Plus — final provenance + scope re-check (defense in depth):**
- Re-run the Phase 2.5 GROUND scope set-diff against `scope_authority` on the *shipped* changeset. Any out-of-scope item is a REWORK — it means the gate was bypassed or scope drifted during execution.
- For shipped facts/data/user-facing strings with a resolvable source, re-run the PROVENANCE check (`skills/shared/source-of-truth.md`). Any `CONTRADICTED`/`ABSENT` is a REWORK.
- If sources are `human-only`, surface the shipped facts to the user for final confirmation — do not auto-pass.

### 7c. Judge

| Agreement | Action |
|-----------|--------|
| 4/4 PASS | ACCEPT |
| 3/4 PASS | ACCEPT, note dissent |
| 2/4 split | Opus reviews, decides |
| 3/4+ REWORK | Show findings, ask user |

**Hard override:** a 7b out-of-scope item or a `CONTRADICTED`/`UNSOURCED` fact forces REWORK regardless of the agreement row — the vote cannot accept fantasy scope or an unsourced fact.

### 7d. Finalize

- ACCEPT → proceed to Phase 8
- REWORK → fix issues, re-verify (max 2 cycles)

**Update session:** `current_phase: 7, next_phase: 8`

---

## Phase 8: REPORT + ARCHIVE

### 8a. Collect metrics

```bash
# Files changed
git diff {base_commit}..HEAD --stat

# API usage — aggregate from logs for this session timeframe
python3 -c "
import json, os
from datetime import datetime

logs = os.path.expanduser('~/.claude/logs')
# Read session start time from session.md
# Filter groq.jsonl, cerebras.jsonl, gemini.jsonl, mistral.jsonl
# by timestamp >= session_start and project == current project
# Sum calls, input_tokens, output_tokens per provider
"
```

Read from session.md: steps_total, steps_completed, steps_first_pass, reworks, reflect_cycles, phase_times.

### 8b. Generate report

Using `references/report-template.md`, fill in:

1. **Summary** — what was built, key decisions
2. **Phases** — status + duration per phase
3. **Quality metrics** — first-pass rate, rework count, verdicts
4. **Grounding** — GROUND (2.5) outcome: facts verified vs source, scope set-diff result, any items the user ratified (assumptions accepted, scope expanded), and any source degraded to `human-only`. A run with unratified assumptions or degraded sources is **reduced-confidence** — say so explicitly.
5. **Resource utilization** — model calls by provider from logs
6. **Files changed** — git diff stat
7. **Key decisions** — from session.md decisions log
8. **Improvement suggestions** — based on rework patterns:
   - Steps that needed 2+ reworks → spec was unclear or step was too large
   - Model disagreements → ambiguous requirements
   - De-slop removals → prompts need tightening

Save report to `.claude/osdd/report.md`. **Show to user.**

### 8c. Archive

1. Update session.md: `status: completed`, final timestamps
2. Archive plan: `mv .claude/plans/{plan}.md .claude/plans/archive/`
3. Save to memory (parallel):
   - VM: completion episode + key lessons
   - KG: update Feature entity status if applicable
4. Move OSDD artifacts:
   ```bash
   mkdir -p .claude/osdd/archive/{feature-slug}
   mv .claude/osdd/{proposal,design,tasks,discovery,discovery-analysis,sources,report,session}.md .claude/osdd/archive/{feature-slug}/
   ```
5. **Untrack from git index** (transition from "visible to git via `add -fN`" → "fully gitignored again"):
   ```bash
   # Anything force-added during the session is still tracked. Clean it up.
   git rm --cached -r --ignore-unmatch \
       .claude/osdd \
       .claude/plans/{plan-name}.md 2>/dev/null || true
   git rm --cached -r --ignore-unmatch .claude/plans/archive/{plan-name}.md 2>/dev/null || true
   ```
   This is the proactive cleanup. The pre-commit `block-osdd-artifacts` hook is the safety net for accidental re-additions. Both together guarantee OSDD planning files never reach a remote.

### 8d. Final output

Show the report summary table, then suggest:

```
Pipeline complete. Suggest: /commit then /actualize
```

**DO NOT** commit or actualize automatically.

---

## Status — `/osdd status`

Read `.claude/osdd/session.md` and show:

```
## OSDD Status: {feature}

Pipeline: INIT → DISCOVERY → SPEC → GROUND → PLAN → EXECUTE → REFLECT → DE-SLOP → VERIFY → REPORT
                                                      ^^^^ current

Plan: {plan file} — {N}/{total} steps done
Reworks: {N} total
Scope authority: {source or "none declared"}
GROUND: {grounded | blocked: N items | not yet run}
Last phase completed: {name}
```

---

## Model Failure Handling

Before any multi-model phase (2.5c provenance, 4d elevated, 5b, 7b), check model availability via pre-flight health status. For GROUND (2.5), an unavailable source MCP degrades to a `human-only` checkpoint — never a guess (see `skills/shared/source-of-truth.md`).

| Situation | Action |
|-----------|--------|
| All 4 available | Full audit |
| 3 available | Proceed with 3, note missing |
| 2 available | Proceed with 2, warn user |
| 1 available | Solo check + Opus cross-review |
| 0 available | Opus self-assessment, warn user |

Use fallback models from `~/.claude/model-registry.md` (Fallback Model column).

Fallback chains: `skills/shared/fallback-chains.md`

---

## Error Handling

| Situation | Behavior |
|-----------|----------|
| Existing session found | Offer resume from next_phase |
| User wants to skip discovery | `/osdd execute` starts from Phase 4 — but if the plan declares any `[FACT]`/data/content or a `scope_authority`, run Phase 2.5 GROUND on it FIRST; GROUND is not skippable for content artifacts (INVARIANT) |
| GROUND blocks (unsourced/contradicted/out-of-scope) | Halt — surface to user; only the user attaches a source, ratifies an assumption, or expands scope |
| `scope_authority` source unreachable | Cannot validate scope → human checkpoint; do not assume the wider source defines scope |
| Atlassian/source MCP unavailable | Degrade that source to `human-only` → human checkpoint; never guess the source content |
| Tests fail after de-slop | Revert de-slop, proceed to verify |
| 3 rework cycles exhausted | Show issues, user decides |
| Verification fails twice | Show findings, user decides |
| Context near limit | Save session, suggest /compact, user resumes |

---

## Quick Reference

```
/osdd <feature>          — full pipeline
/osdd execute [plan]     — execution + reflect + verify + report (runs GROUND first if plan has facts/scope)
/osdd ground             — source-of-truth gate only
/osdd verify             — multi-model verification only
/osdd status             — show pipeline progress

Phases:
  0   INIT      — parse input, check session, search memory
  1   DISCOVERY — gather (+ library source inspection) → analyze → refine → validate → align (+ sources.md, scope_authority)
  2   SPEC      — proposal.md (+ Failure Modes) + design.md + tasks.md (observable acceptance, FACT/DECISION tagged)
  2.5 GROUND    — source-of-truth gate: facts↔source, scope↔authority (HARD GATE, no silent-pass)
  3   PLAN      — steps with tiers + assertions; auto-bump for state/3rd-party/observability
  4   EXECUTE   — implement → verify → rework → SMOKE (runtime gate for elevated) (NO exit; STOP-and-report on blockers)
  5   REFLECT   — full-changeset multi-model analysis (incl. Runtime risk dimension)
  6   DE-SLOP + GUARD — remove AI artifacts; add pin/assert/docs for 3rd-party workarounds
  7   VERIFY    — final multi-model audit vs spec + provenance/scope re-check
  8   REPORT    — metrics, archive, completion summary
```

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions.
