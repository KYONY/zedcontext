---
name: wtf
description: "URL triage with a toolkit-fit lens — does what naive WebFetch cannot: classifies (model / MCP / skill / paper / library / docs / blog), cross-references model-registry, MCP servers, skills, memory, agents, scores integration fit 0–6, and auto-triggers brainstorm or panel when there's a real angle. Trigger whenever the user pastes a URL together with ANY question about relevance, integration, or value — even when the surface task looks like a plain fetch-and-summarize. Triggers on /wtf, що це за штука, що про це думаєш, чим це корисно для нас, чи варто додавати, чи дублюється з тим що в нас є, wtf is this, is this useful for us, should we integrate this, should we add to model-registry, is this worth a slot. Not for multi-source research without a URL (use /research), not for ideation without a link (use /brainstorming), not for factchecking a markdown document (use /factcheck)."
argument-hint: "<url> [optional question]"
allowed-tools: "WebFetch, mcp__tavily__tavily_extract, mcp__gemini__generate_text, mcp__groq__chat_completion, mcp__mistral__chat_completion, mcp__cerebras__chat_completion, mcp__github_models__chat_completion, mcp__vector-memory__vm_search, mcp__vector-memory__vm_store, mcp__sequential-thinking__sequentialthinking, mcp__context7__resolve-library-id, mcp__context7__query-docs, Task, AskUserQuestion, Read, Glob"
context: fork
model: opus
effort: medium
---

# /wtf — Link Triage with Toolkit-Fit Lens

> **Pre-flight model resolution:** follow `skills/_shared/preflight-resolution.md`

Take ONE URL → tell the user what it is, the main ideas, and whether it's useful for our toolkit (skills, MCP servers, memory systems, agents, model-registry). Auto-trigger brainstorm or panel only when there's a real integration angle.

## Input

`$ARGUMENTS = <url> [optional question] [--english]`

- **Required:** exactly one URL (the first whitespace-delimited token starting with `http://` or `https://`).
- **Optional:** everything after the URL is the user's specific question — answer it explicitly in Phase 2.
- **Language flag (optional):** `--english` switches output to English. Default is Ukrainian, matching the toolkit's convention (see `/research`). The user's question and the URL content can be in any language; the *output* (headers, prose, recommendations) is Ukrainian unless `--english` is set.

If `$ARGUMENTS` is empty or no URL detected → ask the user for the URL via `AskUserQuestion`.
If multiple URLs are passed → process the first one and tell the user only one URL per invocation; suggest re-running for the others.

---

## Phase 1 — Fetch & Classify

Detect URL type from domain/path first; this picks the right fetcher and the right toolkit lens later.

| Pattern | Type | Fetcher (+ reclassification hint) |
|---|---|---|
| `github.com/<owner>/<repo>` | `repo` | WebFetch `raw.githubusercontent.com/<owner>/<repo>/HEAD/README.md` — if README mentions MCP / `mcp.json` / `modelcontextprotocol` → reclassify as `mcp-server` |
| `huggingface.co/...` | `model` | WebFetch model card → Tavily fallback (HF pages are JS-heavy). Capture: family, params, license, context size |
| `arxiv.org/abs/...`, paper-style `*.pdf` | `paper` | WebFetch abstract; full PDF via `mcp__gemini__generate_text` long-context model |
| `docs.*`, `*.io/docs`, `*.dev/docs` | `docs` | WebFetch; consider `mcp__context7__query-docs` for canonical version |
| `pypi.org`, `npmjs.com`, `crates.io`, `pkg.go.dev` | `library` | WebFetch package page |
| `*.substack.com`, `medium.com`, blog / news domains | `blog` | WebFetch |
| Non-text binary (image `.png/.jpg/.webp`, video `.mp4/.webm`, non-paper PDF) | `media` | `mcp__gemini__analyze_media` — extract subject + key points. If gemini media unavailable → tell user "non-text URL, unsupported" and stop. |
| Anything else | `unknown` | WebFetch → Tavily fallback |

**Size handling:** if fetched content exceeds ~15k chars, pre-summarize via `mcp__gemini__generate_text` (long-context default model) before downstream phases. The threshold keeps Opus's context window lean for Phase 3 cross-referencing and avoids hitting provider rate limits on subsequent Phase 5 model calls — raise it only if downstream phases consistently need more raw detail.

**Failure handling:**
1. WebFetch fails / paywall / 403 → check `~/.claude/.mcp-health.json` for Tavily status before falling back.
2. Tavily `status: "error"` or `TAVILY_API_KEY` env missing → skip Tavily, tell user "primary fetch failed, Tavily unavailable" and stop (don't loop on the same error).
3. Tavily healthy → `mcp__tavily__tavily_extract`. If that also fails → name the URL that didn't fetch and stop.

---

## Phase 2 — Extract Main Ideas

Produce a tight signal block — 4–6 bullets, no filler:

- **What it is** — one sentence.
- **2–3 core claims / findings / unique angle** — what the source actually argues, not what it "discusses".
- **Direct answer** — if the user appended a question, answer it here, even in one line.
- **Concrete data worth remembering** — version numbers, model IDs, prices, RPM limits, API endpoints, context sizes, license.

If the content is fluff (marketing page, thin blog post) → say so explicitly and stop adding bullets.

---

## Phase 3 — Toolkit Fit (the yolk)

This is the whole point of `/wtf`. Cross-reference the resource with our toolkit.

**Pre-search prior knowledge:**
```
vm_search(query="<resource topic 5-10 words>", top_k=5)
```
If we've already researched this → say so, link the prior episode, and adjust novelty score accordingly.

**Inventory to check (depending on type):**

| Type | What to cross-reference | Concrete files |
|---|---|---|
| `model` | model-registry slot, fallback chains, role assignment, RPM/cost vs incumbent | `~/.claude/model-registry.md`, `skills/_shared/fallback-chains.md` |
| `mcp-server` | duplicates existing MCP? new tools we lack? auth model? | `.mcp.json` or `~/.claude/.mcp.json`, `.claude/.mcp-health.json` |
| `skill` (someone else's prompt/skill) | technique we could borrow into which of our skills? | `Glob: .claude/skills/*/SKILL.md` |
| `library` / `tool` | callable from a skill/script? wrap as MCP? replaces something? | `.claude/skills/`, `scripts/` |
| `paper` | which methodology slot — memory, agents, multi-model, retrieval, planning? | `.claude/rules/`, relevant skill(s) |
| `docs` / `blog` | best-practice we missed → rule or skill update | `.claude/rules/`, target skill |

Output a **"Useful for us"** block: 2–4 concrete integration points (or "no clear fit — informational only"). Reference exact files and line numbers when proposing an edit. Avoid hand-wavy "could be integrated somewhere" — name the slot.

---

## Phase 4 — Auto-Gate (brainstorm? panel? just summary?)

Score the toolkit-fit on three dimensions (0/1/2 each):

```
relevance     0 no toolkit angle  | 1 adjacent (general inspiration) | 2 direct hit (model/skill/MCP/agent/memory)
novelty       0 we already use it | 1 incremental over what we have  | 2 new angle / capability we lack
actionability 0 pure info         | 1 could integrate with effort    | 2 clear integration path (concrete files)

fit_score = relevance + novelty + actionability   (0–6)
```

**Decision table:**

| fit_score | Action |
|---|---|
| ≥ 5 | High-fit. If multiple plausible integration paths exist (≥2) → **auto-trigger Phase 5a — Brainstorm**. If only one path but it's risky or contested (replaces an incumbent, big migration cost, divisive choice) → **auto-trigger Phase 5b — Panel** (debate). |
| 3–4 | Inline summary + 1–2 concrete proposals. No brainstorm / panel. |
| < 3 | Terse summary, mark `informational, no toolkit angle`. |

**Disambiguation examples for fit_score ≥ 5:**
- *Brainstorm* — paper on a new memory-retrieval technique: applicable to VM ranking, Serena search, KG traversal — 3 distinct paths to explore. Or an MCP server that could either replace `groq`, be added alongside, or be wrapped by a script — multiple integration shapes.
- *Panel* — new model release that would replace the incumbent in `model-registry.md` (single decision: swap vs keep). Or a library that overlaps with a skill we already use (single decision: migrate vs stay). The choice is binary, the cost of being wrong is real → contested → panelists.

Always show the `fit_score` line in the output so the user can override (`re-run with --brainstorm` / `--panel` / `--quick`).

**Manual overrides (parse from `$ARGUMENTS` after the URL):**
- `--quick` → force terse summary, skip Phase 5 even if score ≥ 5.
- `--brainstorm` → force Phase 5a regardless of score.
- `--panel` → force Phase 5b regardless of score.

---

## Phase 5a — Brainstorm (auto when triggered)

Run inline (do NOT shell out to `/brainstorming` — that would re-fork). Apply brainstorming methodology:

1. `mcp__sequential-thinking__sequentialthinking` — 6–8 steps framed around: *"How to integrate `<resource>` into our toolkit?"*
2. Generate 3–5 integration ideas; for each: feasibility (1–5), value (1–5), effort (5 = low).
3. Score = (feasibility + value + effort) / 3.
4. Pick top 2, write a concrete next step for each (file paths, exact change).

Skip Phase 2.5 cross-model critique unless the user explicitly asks — `/wtf` aims for medium effort, not high.

---

## Phase 5b — Panel (auto when triggered)

Run inline. Reuse panel methodology in **debate** mode with 3 panelists (cheap, fast):
- Gemini Pro (thoroughness, edge cases)
- Mistral Large (logical coherence)
- Groq Llama (fatal flaws, reasons to reject)

**Pre-flight:** read `~/.claude/.mcp-health.json`; substitute any panelist whose provider is `error` or `warning` with the next from `[Cerebras Qwen, OpenAI GPT-4.1 via github_models, Cohere R+ via github_models]`.

**Neutral prompt:** *"Is integrating `<resource>` into our toolkit worth it? Strongest objections? Confidence (0–1)."* — JSON response per panel skill.

Output: attribution table → 1–3 sentence synthesis → optional `**Final: integrate / skip / pilot**` line.

---

## Phase 6 — Output & Save

### Inline output (mandatory shape)

**Default — Ukrainian:**

```markdown
## /wtf <url>
**Тип:** <type> · **Toolkit-fit:** <relevance>+<novelty>+<actionability> = <score>/6

### Коротко
<одне речення>

### Головні ідеї
- ...
- ...

### Пряма відповідь
<якщо користувач поставив питання; інакше пропустити цю секцію>

### Чим корисно для нас
- <інтеграційний пункт 1 — назви файл / слот>
- <інтеграційний пункт 2>

### <Брейнсторм | Панель | —>
<вихід Phase 5 якщо тригерився, інакше пропустити>

### Наступні кроки
- [ ] <конкретна дія 1>
- [ ] <конкретна дія 2>
```

**With `--english` flag** — same shape, English headers (`TL;DR`, `Main ideas`, `Direct answer`, `Useful for us`, `Next steps`).

### Save (always)

```
vm_store(
  content="WTF: <url>. Type: <type>. Fit: <score>/6. Key: <one sentence>. Action: <top next step>.",
  memory_type="episode",
  tags=["wtf", "<type-tag>"]
)
```

If a panel triggered and the panel diverged on a discrete recommendation (e.g. integrate vs skip) → also save a `lesson` tagged `["model-bias", "<provider>"]` per the panel skill's Phase 7.

### Project hooks

**Read `project.md` alongside this SKILL.md before finalizing output.** The `project.md` decides:
- Where the report is saved (e.g. research project's index file)
- Whether to update KG / Serena entity pages for named artifacts (models, MCP servers, libraries)
- Any project-specific post-processing (charts, tagging conventions, README backlinks)

If no `project.md` exists → inline output + VM episode only, nothing on disk.

---

## Anti-patterns

- ❌ Don't auto-trigger brainstorm/panel for `fit_score < 5` — wastes tokens, trains user to ignore the signal.
- ❌ Don't paraphrase the URL when the user asked a direct question — answer it first.
- ❌ Don't propose integrations in vague terms ("could be used somewhere") — name the file, the function, the registry slot.
- ❌ Don't write to KG / Serena without `project.md` guidance — keep memory clean.
- ❌ Don't shell out to `/research`, `/brainstorming`, or `/panel` — run their methodology inline; this skill is the lighter path.
- ❌ Don't fabricate model IDs, RPM numbers, or version strings — if the page didn't say it, mark it as "not stated".

---

## Examples

```
/wtf https://github.com/some-org/awesome-mcp-server
→ Тип: mcp-server · Fit: 2+2+1=5/6
→ auto-brainstorm: 3 шляхи інтеграції (замінити X, доповнити Y, ігнор)
→ наступний крок: додати в .mcp.json під <key>, аудит перекриття з існуючим <mcp> сервером
```

```
/wtf https://arxiv.org/abs/2501.12345 чи це можна застосувати до memory?
→ Тип: paper · Fit: 2+1+1=4/6
→ пряма відповідь: так, retrieval-техніка лягає на ранжування vector_memory.search_memories
→ наступні кроки: прототип rerank-стадії; бенчмарк на існуючому VM corpus
```

```
/wtf https://huggingface.co/qwen/Qwen3-Coder-30B
→ Тип: model · Fit: 2+2+2=6/6
→ auto-panel: debate (Gemini / Mistral / Groq Llama)
→ Фінал: pilot — додати як кандидата на роль `code` у model-registry, лишити поточний default на 2 тижні
```

```
/wtf https://example.com/marketing-blog-post --quick
→ Тип: blog · Fit: 1+0+0=1/6
→ informational, no toolkit angle. Збережено як episode для повноти.
```

```
/wtf https://anthropic.com/news/some-release --english
→ Type: blog · Fit: 0+0+0=0/6
→ informational only. (Output in English because of --english flag.)
```

(Project-specific overrides — output destination, KG/Serena writes, indexing — are handled by the `project.md` hook described in Phase 6.)
