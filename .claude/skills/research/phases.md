# Research Pipeline — Detailed Phases

## Table of Contents

- [Shared Definitions](#shared-definitions) — Source priority, model rationale, constants, error handling
- [Phase 0: Configure](#phase-0-configure-defaults--cli-flags) — Apply defaults and CLI flags (no prompts)
- [Phase 0.5: Capability Check](#phase-05-capability-check) — Tool availability verification
- [Phase 1: Context](#phase-1-context-pre-search) — Pre-search, memory, decision (NEW/UPDATE/SHOW)
- [Phase 2: Collect](#phase-2-collect-parallel-multi-source) — Parallel multi-source data collection
- [Phase 3: Analyze](#phase-3-analyze-gemini-pre-analysis--sonnet--sequential-thinking) — Gemini pre-analysis + Sonnet + Sequential Thinking
- [Phase 4: Write](#phase-4-write-sonnet-sub-agent) — Report generation
- [Phase 4.5: Visualize](#phase-45-visualize-optional) — Optional crypto chart generation
- [Phase 5: Verify](#phase-5-verify-sonnet-sub-agent) — Factcheck and cross-model verification
- [Phase 5.5: Ingest](#phase-55-ingest-entity-page-updates) — Entity page creation/update (Karpathy compound wiki)
- [Phase 6: Remember](#phase-6-remember-parallel-memory-storage) — Parallel memory storage
- [Phase 7: README](#phase-7-readme-haiku-sub-agent-user-approval) — README entry generation

---

## Shared Definitions

### Source Priority (referenced by Phases 2 and 5)

From most to least reliable:
1. **T1** (95-100%): Official docs, GitHub README/CHANGELOG
2. **T2** (85-95%): Peer-reviewed, RFC, whitepapers, GitHub Issues (maintainer responses)
3. **T3** (80-90%): Official blog posts, verified tech blogs (with code examples)
4. **T4** (70-85%): StackOverflow (accepted + high votes), news sites, analyst reports
5. **T5** (50-70%): Medium, Dev.to (recent, <6 months), forum posts, Reddit (supplementary only)

For each fact, indicate the source type and tier.

### Model Selection Rationale

| Phase | Model | Why |
|-------|-------|-----|
| Orchestrator | Opus | Complex routing, state management across 7 phases, merge decisions |
| Phase 2: Search agents | Haiku (default) / Sonnet (deep) | Simple query→format task; Sonnet for deep mode adds source analysis |
| Phase 3.1a: Gemini pre-analysis | Gemini Pro | Cross-model perspective, thinking mode for pattern detection |
| Phase 3.1b: Mistral pre-analysis | Mistral-large | Independent reasoning perspective, different model family for diversity |
| Phase 3.2: Main analysis | Sonnet | Sequential Thinking needs strong reasoning but not Opus cost |
| Phase 4: Report writing | Sonnet | Writing quality matters; Haiku would produce shallow content |
| Phase 5: Factcheck | Sonnet | Claim extraction + verification needs reasoning; Haiku misses nuance |
| Phase 5: Mistral cross-verify | Mistral-large | Independent cross-model verification alongside Gemini |
| Phase 6: Memory storage | Haiku | Simple store operations, no reasoning needed |
| Phase 7: README entry | Haiku | Template-following task, no complex reasoning |

### Magic Constants Rationale

| Constant | Value | Why |
|----------|-------|-----|
| max_turns (search agents) | 8 | 1 query + 1-2 WebFetch + formatting = 5-6 turns typical |
| max_turns (analysis) | 15 | 6 Sequential Thinking steps + data reading + formatting |
| max_turns (factcheck) | 18 | Read report + extract claims + 8-12 WebSearch verifications + write report |
| max_turns (light verify) | 12 | Read + extract numerical claims + 4-6 WebSearch + edit |
| max_words (default search) | 400 | Balances detail vs aggregation overhead for 3-4 agents |
| max_words (deep search) | 600 | Deep mode trades aggregation cost for richer per-agent data |

### Phase Transition Confidence

After each major phase, assess data sufficiency before proceeding:

| Transition | Continue if | Pause & ask user if |
|-----------|-------------|---------------------|
| Phase 2 → 3 | At least 1 agent returned COMPLETE with 3+ facts | All agents PARTIAL or < 3 total facts |
| Phase 3 → 4 | Analysis produced Key Findings + Topic Type | Analysis returned empty or only gaps |
| Phase 4 → 5 | Report written with 3+ substantive sections | Report is stub or single section |
| Phase 5 → 6 | Quality Score ≥ 4/10 or verify=skip | Quality Score < 4/10 — ask: retry search or accept |

### Error Handling (all phases)

The pipeline degrades gracefully. Each external dependency is optional except: minimum 1 search agent must return data.

| Dependency | If unavailable | Impact |
|------------|---------------|--------|
| WebSearch | Notify user, rely on Tavily + Gemini Search | Reduced coverage |
| Tavily API (no key, curl error) | Continue without, note in summary | One fewer source |
| Gemini MCP | Skip Gemini phases (3.1, 5 cross-verify), note | Pipeline works without |
| Gemini pre-analysis fails | Sonnet analysis works standalone | Slightly less structured |
| Gemini verification fails | Use only Sonnet factcheck results | Single-model verify |
| Factcheck skill | Fallback to light verify, note in output | Reduced rigor |
| vm_store fails | Continue, note in summary | No memory saved |
| Groq MCP (compound_tool error) | Continue without, note in summary | One fewer source |
| All search agents failed | Notify user, suggest retry or manual search | Pipeline stops |
| Topic too broad | AskUserQuestion for clarification | Pipeline pauses |

---

## PHASE 0: CONFIGURE (Defaults + CLI Flags)

Goal: build the `config` object from hard-coded defaults and CLI flags. **No interactive prompts.** The pipeline never asks the user about depth, verification, or language — flags override defaults silently.

### 0.1 Defaults

```
config = {
  mode:   "deep",   # Deep mode (5 Sonnet agents, cross-model verification)
  verify: "full",   # Full factcheck (Sonnet + Gemini + Mistral cross-verify)
  lang:   "uk"      # Ukrainian
}
```

### 0.2 Parse CLI flags

Parse `$ARGUMENTS`. Treat everything that is not a recognized flag as part of `topic`.

| Flag | Effect on config |
|------|-----------------|
| `--quick` | `mode = "quick"` (also forces `verify = "skip"` per override below) |
| `--standard` | `mode = "default"` |
| `--deep` | `mode = "deep"` (explicit; same as default) |
| `--no-verify` | `verify = "skip"` |
| `--light-verify` | `verify = "light"` |
| `--english` (alias `--en`) | `lang = "en"` |
| `--ukrainian` (alias `--uk`) | `lang = "uk"` (explicit; same as default) |
| `--update` | sets the update flag for Phase 1 (not part of config) |
| `--ingest-*`, `--no-ingest` | Phase 5.5 controls (not part of config) |

If a mode flag is passed multiple times, the last one wins (e.g. `--quick --deep` → deep).

**Quick mode override:** if `mode == "quick"`, automatically set `verify = "skip"` (even if `--light-verify` or no verify flag was passed).

### 0.3 Final config

After parsing, `config` looks like:
```
config = {
  mode:   "deep" | "default" | "quick",
  verify: "full" | "light" | "skip",
  lang:   "uk"   | "en"
}
```

Log one line so the user sees what was applied: `Config: mode=<m>, verify=<v>, lang=<l> (defaults unless overridden by flags)`.

---

## PHASE 0.5: CAPABILITY CHECK

Goal: verify tool availability before starting the pipeline, so phases can be pre-adjusted rather than failing mid-execution.

### 0.5.1 Check tools

Run these checks (inline, no sub-agent):

| Tool | Check | If unavailable |
|------|-------|---------------|
| WebSearch | Already available in Claude Code | Core — always present |
| Tavily | `echo $TAVILY_API_KEY` via Bash — non-empty? | Skip Tavily agents in Phase 2 |
| Gemini MCP | `mcp__gemini__gemini("ping", model="flash")` | Skip Phase 3.1a; fallback to Mistral in Phase 5 |
| Mistral MCP | `mcp__mistral__chat_completion(messages=[{role:"user",content:"ping"}], model="{default_mistral}", max_tokens=5)` | Skip Phase 3.1b, 5 Mistral cross-verify |
| Vector Memory | `mcp__vector-memory__vm_stats()` | Skip Phase 6 VM storage |
| Sequential Thinking | `mcp__sequential-thinking__sequentialthinking(...)` | Use inline analysis instead |
| Groq MCP | `mcp__groq__chat_completion(messages=[{role:"user",content:"ping"}], model="{default_groq}", max_completion_tokens=5)` | Skip Groq agent in Phase 2; fallback to Cerebras |
| Cerebras MCP | `mcp__cerebras__chat_completion(messages=[{role:"user",content:"ping"}], model="qwen-3-32b", max_completion_tokens=5)` | Groq fallback unavailable — skip if Groq also down |

**Fallback chains:** see `skills/shared/fallback-chains.md` — Groq→Cerebras, Gemini→Mistral.

### 0.5.2 Adjust pipeline

Store availability flags in config:
```
config.tools = {
  tavily: true/false,
  gemini: true/false,
  mistral: true/false,
  groq: true/false,
  cerebras: true/false,
  vector_memory: true/false,
  sequential_thinking: true/false
}
```

Log unavailable tools once: `"Note: [tool] unavailable — [phase] will be adjusted."`

---

## PHASE 1: CONTEXT (Pre-search)

Goal: understand what we already know, avoid duplicate work.

### 1.1 Parse input

Parameters are already defined in Phase 0. Here only:
- Check `--update` flag (it is not part of interactive selection, as it is determined automatically)

### 1.2 Create progress tasks

Create 7 tasks to track pipeline progress (Phase 0 is not tracked — it is already completed):

```
TaskCreate(subject="Phase 1: Gather context", activeForm="Gathering context from memory...", description="Pre-search: vm_search + serena memories + decision")
TaskCreate(subject="Phase 2: Collect data from sources", activeForm="Collecting data from web search...", description="Adaptive queries + parallel search + dedup")
TaskCreate(subject="Phase 3: Analyze data", activeForm="Analyzing via Sequential Thinking...", description="Structure, compare, key findings, conclusions")
TaskCreate(subject="Phase 4: Generate report", activeForm="Generating markdown report...", description="Adaptive template report generation")
TaskCreate(subject="Phase 4.5: Visualize data", activeForm="Generating charts...", description="(optional) domain-specific visualization via project.md hook")
TaskCreate(subject="Phase 5: Verify report", activeForm="Verifying report...", description="Factcheck or light verification")
TaskCreate(subject="Phase 6: Save to memory", activeForm="Saving results...", description="Parallel: Vector Memory + Serena Memory")
TaskCreate(subject="Phase 7: Update README", activeForm="Updating README.md...", description="Generate README entry + user approval")
```

If `config.mode=quick` or `config.verify=skip` — immediately `TaskUpdate(taskId=phase_5_id, status="completed")`.
If `config.mode=quick` — also `TaskUpdate(taskId=phase_7_id, status="completed")`.

After creating tasks: `TaskUpdate(taskId=phase_1_id, status="in_progress")`

### 1.3 Vector Memory search

```
vm_search(query=topic, top_k=5)
vm_search(query="research lessons " + topic, top_k=3, memory_type="lesson")
vm_search(query="research process lessons", top_k=3, memory_type="lesson")
```

### 1.4 Serena memories (direct)

Execute directly (no sub-agent — these are fast read-only operations):
```
mcp__serena__list_memories()
```
Review the list. Read only those relevant to the topic (by name):
```
mcp__serena__read_memory(memory_file_name="<relevant-name>")
```
Max 2-3 memories. Extract concise context (max 200 words).

### 1.5 Decision

Based on findings, make a decision:

| Situation | Action |
|-----------|--------|
| Nothing found | **NEW** — full research |
| Episode/fact found | **UPDATE** — supplement existing |
| Recent report found | **SHOW** — show existing, ask whether to update |

If `--update` — always UPDATE mode.

**UPDATE merge strategy:**
1. Read existing report
2. Determine which sections are current, which need updating
3. Phase 2 → search only for information for outdated sections
4. Phase 4 → rewrite only changed sections, preserving valid ones
5. Update date and Quality Score

Notify the user about the decision and found context before continuing.

`TaskUpdate(taskId=phase_1_id, status="completed")`

Print progress: `✓ Phase 1: Context gathered ([N] memories found, mode: [NEW/UPDATE])`

---

## PHASE 2: COLLECT (Parallel Multi-source)

`TaskUpdate(taskId=phase_2_id, status="in_progress")`

Goal: collect information from various sources in parallel via sub-agents.

### 2.1 Adaptive query generation

Instead of fixed templates, generate queries adaptively for the topic:

```
mcp__sequential-thinking__sequentialthinking({
  thought: "Topic: [topic]. Type: [comparison/overview/technical/timeline/practical].
  What 3-5 search queries will yield the most relevant results?
  Each query should cover a DIFFERENT aspect of the topic.
  Context from Phase 1: [what we already know, what we need to find out].
  For UPDATE mode: search only for [outdated aspects].",
  thoughtNumber: 1,
  totalThoughts: 1,
  nextThoughtNeeded: false
})
```

Result: 3-5 search queries adapted to the specific topic.

Also check for Telegram channels:
```
vm_search(query="telegram channels " + topic)
```

### 2.2 Launch parallel sub-agents

Launch **in a single message** up to 6 Task sub-agents.

**Model selection for search agents (based on config.mode from Phase 0):**

| config.mode | Model | WebSearch agents | Tavily agent | Gemini agent | Groq agent | WebFetch | Max words |
|-------------|-------|-----------------|--------------|--------------|------------|----------|-----------|
| `quick` | haiku | 2 | — | — | — | 0 | 400 |
| `default` | haiku | 3-4 | 1 (advanced) | 1 (flash) | 1 ({compound_groq}) | 1 | 400 |
| `deep` | **sonnet** | 3-5 | 1 (advanced) | 1 (flash) | 1 ({compound_groq}) | 2 | 600 |

#### Default/Quick mode (Haiku agents)

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=8,
  description="Research: search 1",
  prompt="""
  Perform a web search on the topic "[topic]".

  Context: [1-2 sentences from Phase 1]

  WebSearch("[adaptive_query_1]")

  If an authoritative source is found (official docs, GitHub, RFC, changelog) — WebFetch(url) for details (max 1 page).

  Apply SOURCE PRIORITY from Shared Definitions (T1-T5). For each fact, indicate source type and tier.

  FORMAT:
  ### Query: "[query_1]"
  **Key data:**
  1. [fact] — [URL] (tier: T1/T2/T3/T4/T5)
  2. [fact] — [URL] (tier: T1/T2/T3/T4/T5)

  ### WebFetch (if performed)
  [Concise extract, max 200 words]

  Max 400 words total. Facts with sources only.

  GUARDRAILS: Aim to complete in 5-6 turns. If unable to find relevant results after 3 WebSearch attempts, return what you have.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was found]
  **If PARTIAL — Next Steps:** [what queries to try next]
  """
)
```

#### Deep mode (Sonnet agents)

```
Task(
  subagent_type="general-purpose",
  # target: sonnet-tier agent
  max_turns=12,
  description="Research: deep search 1",
  prompt="""
  Perform a DEEP web search on the topic "[topic]".

  Context: [1-2 sentences from Phase 1]

  WebSearch("[adaptive_query_1]")

  For authoritative sources — WebFetch(url) for details (up to 2 pages).

  Apply SOURCE PRIORITY from Shared Definitions (T1-T5).

  DEEP ANALYSIS:
  - For each fact, INDICATE the source type
  - Critically assess each source's reliability (1-5)
  - Pay attention to context and nuances, not just bare facts
  - If a source contradicts others — note this explicitly

  FORMAT:
  ### Query: "[query_1]"
  **Key data:**
  1. [fact + context] — [URL] (type: docs/blog/forum, reliability: X/5)
  2. [fact + context] — [URL] (type: docs/blog/forum, reliability: X/5)

  ### WebFetch (up to 2 sources)
  [Detailed extract with analysis, max 300 words each]

  ### Source Assessment
  [Which sources are most reliable and why]

  Max 600 words total. Facts with sources + analysis.

  GUARDRAILS: Aim to complete in 8-9 turns. If unable to find relevant results after 4 WebSearch attempts, return what you have.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was found]
  **If PARTIAL — Next Steps:** [what queries to try next]
  """
)
```

For queries 2-5 — similar prompt with the corresponding adaptive_query.

#### Tavily search agent (default and deep mode)

Launched **in parallel** with WebSearch agents. Skipped if `config.mode=quick`.

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=6,
  description="Research: tavily search",
  prompt="""
  Perform a search via Tavily API on the topic "[topic]".

  Context: [1-2 sentences from Phase 1]

  Run Bash with curl:

  curl -s -X POST "https://api.tavily.com/search" \
    -H "Content-Type: application/json" \
    -d '{
      "api_key": "'$TAVILY_API_KEY'",
      "query": "[adaptive_query — choose the most important aspect of the topic that DIFFERS from WebSearch queries]",
      "search_depth": "advanced",
      "include_answer": true,
      "max_results": 5,
      "topic": "[general or news — if the topic is about current events, use news]"
    }'

  RESPONSE FORMAT:
  ### Query (Tavily): "[query]"
  **AI Summary:** [answer from Tavily response, if available]

  **Key data:**
  1. [fact] — [URL] (type: docs/blog/news, source: Tavily)
  2. [fact] — [URL] (type: docs/blog/news, source: Tavily)

  Max 400 words. Facts with sources only.
  If TAVILY_API_KEY is not set or curl returned an error — return "Tavily unavailable" and the reason.

  GUARDRAILS: Aim to complete in 4 turns. Single API call + format response.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was found]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

#### Gemini Search agent (default and deep mode)

Launched **in parallel** with WebSearch and Tavily agents. Skipped if `config.mode=quick`.

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=6,
  description="Research: gemini search",
  prompt="""
  Perform a search via Gemini Search (Google Search grounding) on the topic "[topic]".
  Context: [1-2 sentences from Phase 1]

  Call:
  mcp__gemini__gemini_search(prompt="[adaptive_query — aspect that COMPLEMENTS WebSearch and Tavily]", model="flash")

  RESPONSE FORMAT:
  ### Query (Gemini): "[query]"
  **AI Summary:** [Gemini response — concisely, max 200 words]
  **Key data:**
  1. [fact] — [URL from Sources] (type: docs/blog/news, source: Gemini Search)

  Max 400 words. If gemini_search returned an error — return "Gemini Search unavailable" and the reason.

  GUARDRAILS: Aim to complete in 4 turns. Single gemini_search call + format response.
  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was found]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

#### Groq Compound Search agent (default and deep mode)

Launched **in parallel** with WebSearch, Tavily, and Gemini agents. Skipped if `config.mode=quick` or `config.tools.groq=false`.

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=6,
  description="Research: groq search",
  prompt="""
  Perform a search via Groq Compound tool on the topic "[topic]".
  Context: [1-2 sentences from Phase 1]

  Call:
  mcp__groq__compound_tool(
    model="{compound_groq}",
    messages=[{role: "user", content: "[adaptive_query — aspect that COMPLEMENTS WebSearch, Tavily, and Gemini. Focus on a different angle or sub-topic.]"}]
  )

  RESPONSE FORMAT:
  ### Query (Groq): "[query]"
  **Key data:**
  1. [fact] — [URL if available] (source: Groq Compound)
  2. [fact] — [URL if available] (source: Groq Compound)

  Apply SOURCE PRIORITY from Shared Definitions (T1-T5).

  Max 400 words. If compound_tool returned an error — return "Groq Search unavailable" and the reason.

  GUARDRAILS: Aim to complete in 4 turns. Single compound_tool call + format response.
  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was found]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

```
// Conditional: only if vm_search found channels
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=8,
  description="Research: telegram",
  prompt="""
  scrape_channel([channel_url], max_posts=20). Return key posts relevant to [topic]. Max 400 words.

  GUARDRAILS: Aim to complete in 5-6 turns. If channel unavailable or scraping fails, return immediately.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was found]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

**Quick mode (`config.mode=quick`):** launch only 2 Haiku WebSearch sub-agents, no Tavily, no Gemini, no Groq, no WebFetch, no Telegram.
**Deep mode (`config.mode=deep`):** Sonnet WebSearch sub-agents with extended prompt, up to 2 WebFetch each + 1 Tavily agent (haiku) + 1 Gemini Search agent (haiku) + 1 Groq Compound agent (haiku).

### 2.3 Aggregate

Collect results from all sub-agents into a single collected data block.

### 2.3.1 Check sub-agent status

For each sub-agent check Status:
- If all COMPLETE — continue
- If some are PARTIAL — notify user which agents did not fully complete
- If all PARTIAL or failed — AskUserQuestion: retry with different queries or continue with available data
- Minimum 1 agent must return COMPLETE to continue pipeline

### 2.4 Deduplication

Specific deduplication steps:
1. **Facts from Phase 1** — remove everything already in vector memory or serena
2. **Cross-agent duplicates** — if 2+ sub-agents returned the same fact, keep the one with the most reliable source
3. **Contradictions** — if facts conflict, keep both marked with "⚠️ conflict" for Phase 3

`TaskUpdate(taskId=phase_2_id, status="completed")`

Print progress: `✓ Phase 2: Data collected ([N]/[M] agents complete, [K] facts)`

---

## PHASE 3: ANALYZE (Gemini Pre-analysis + Sonnet + Sequential Thinking)

`TaskUpdate(taskId=phase_3_id, status="in_progress")`

Goal: structure data, identify key facts, form conclusions.

### 3.1 Gemini Pre-analysis (default and deep mode)

Skip if `config.mode=quick`.

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=6,
  description="Research: gemini pre-analysis",
  prompt="""
  Use Gemini for preliminary analysis of collected data.
  TOPIC: [topic]

  Call:
  mcp__gemini__gemini_analyze(
    prompt="Analyze this research data. Identify: 1) Main themes and categories, 2) Contradictions between sources, 3) Key patterns and trends, 4) Data gaps. Return structured analysis in markdown.",
    content="[aggregated data from Phase 2]",
    model="pro",
    thinking=true
  )

  FORMAT: Themes / Contradictions / Patterns / Gaps. Max 500 words.
  If error — return "Gemini analysis unavailable".

  GUARDRAILS: Aim to complete in 4 turns. Single gemini_analyze call + format.
  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was analyzed]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

### 3.1b Mistral Pre-analysis (default and deep mode, parallel with 3.1)

Skip if `config.mode=quick` or if Mistral MCP unavailable.

Launched **in parallel** with Phase 3.1 (Gemini). Provides an independent reasoning perspective from a different model family.

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=6,
  description="Research: mistral pre-analysis",
  prompt="""
  Use Mistral-large for preliminary analysis of collected data.
  TOPIC: [topic]

  Call:
  mcp__mistral__chat_completion(
    messages=[{
      "role": "user",
      "content": "Analyze this research data. Identify: 1) Main themes and categories, 2) Contradictions between sources, 3) Key patterns and trends, 4) Data gaps. Return structured analysis in markdown.\n\nDATA:\n[aggregated data from Phase 2]"
    }],
    model="{default_mistral}",
    temperature=0.3,
    max_tokens=2000
  )

  FORMAT: Themes / Contradictions / Patterns / Gaps. Max 500 words.
  If error — return "Mistral analysis unavailable".

  GUARDRAILS: Aim to complete in 4 turns. Single chat_completion call + format.
  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was analyzed]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

**Graceful degradation:** If Mistral MCP is unavailable or returns an error, skip silently — Phase 3.2 and Gemini pre-analysis are sufficient.

### 3.2 Sonnet Analysis (main analysis)

**Default mode:** launched AFTER Phase 3.1/3.1b (sequentially). The prompt includes blocks with Gemini and Mistral results.
**Deep mode (`config.mode=deep`):** Phase 3.1, 3.1b, and 3.2 are launched **IN PARALLEL** (cross-analysis). After all complete — Opus merges results (see below).

```
Task(
  subagent_type="general-purpose",
  # target: sonnet-tier agent
  max_turns=15,
  description="Research: analyze data",
  prompt="""
  Analyze collected data via Sequential Thinking (6 steps).

  TOPIC: [topic]
  CONTEXT FROM PHASE 1: [what we already know, lessons, previous research]

  COLLECTED DATA FROM PHASE 2:
  [insert aggregated and deduplicated data from Phase 2]

  GEMINI PRE-ANALYSIS (structured themes and contradictions):
  [Phase 3.1 result — if Gemini unavailable or config.mode=quick, skip this block]

  MISTRAL PRE-ANALYSIS (independent reasoning perspective):
  [Phase 3.1b result — if Mistral unavailable or config.mode=quick, skip this block]

  Use mcp__sequential-thinking__sequentialthinking for each step:

  Step 1 (thoughtNumber=1, totalThoughts=6): Structuring
  - Group facts by categories
  - Determine topic type: comparison / overview / technical / timeline / practical

  Step 2: Compare with known context from Phase 1

  Step 3: Key findings — identify 3-5 most important facts

  Step 4: Contradictions and gaps — where do sources diverge? What is missing?

  Step 5: Hypothesis → verification → revision (if needed, isRevision=true)

  Step 6: Actionable recommendations

  RESPONSE FORMAT (REQUIRED):
  ### Topic Type: [comparison/overview/technical/timeline/practical]
  ### Key Findings:
  - [finding 1]
  - [finding 2]
  - [finding 3]
  ### Analysis:
  [structured analysis by categories]
  ### Conflicts:
  [if there are contradictions between sources]
  ### Gaps/Limitations:
  [if there are data gaps]
  ### Recommendations:
  [actionable conclusions]

  GUARDRAILS: Aim to complete in 10-12 turns. 6 Sequential Thinking steps + format response. If a step yields no new insight, skip it.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [which aspects were analyzed]
  **If PARTIAL — Next Steps:** [which analysis steps were not completed]
  """
)
```

### 3.3 Deep mode merge (only for `config.mode=deep`)

After all agents complete (3.1, 3.1b, and 3.2), Opus merges via Sequential Thinking:

```
mcp__sequential-thinking__sequentialthinking({
  thought: "Merge Gemini (3.1), Mistral (3.1b), and Sonnet (3.2) analysis results.

  GEMINI FINDINGS: [list key findings from 3.1]
  MISTRAL FINDINGS: [list key findings from 3.1b — if unavailable, note 'Mistral: skipped']
  SONNET FINDINGS: [list key findings from 3.2]

  For each finding, classify:
  - All available models agree → HIGH confidence
  - 2 of 3 agree → MEDIUM-HIGH confidence
  - Only one model found it → MEDIUM confidence
  - Models contradict → FLAG for Phase 5 verification

  Produce merged analysis with confidence tags on each finding.",
  thoughtNumber: 1,
  totalThoughts: 2,
  nextThoughtNeeded: true
})
```

Step 2: Structure the merged output in the same format as Phase 3.2 (Topic Type / Key Findings / Analysis / Conflicts / Gaps / Recommendations), adding `[HIGH]` / `[MEDIUM]` / `[FLAG]` confidence tags to each finding.

`TaskUpdate(taskId=phase_3_id, status="completed")`

Print progress: `✓ Phase 3: Analysis done ([N] key findings, [M] gaps identified)`

---

## PHASE 4: WRITE (Sonnet sub-agent)

`TaskUpdate(taskId=phase_4_id, status="in_progress")`

Goal: generate a structured markdown report with an adaptive template.

### 4.1 Determine folder (Opus)

```
folder_name = topic in kebab-case (e.g.: "vector-databases-comparison")
file_name = Topic_In_Title_Case_Report.md
```

If the folder already exists (UPDATE mode) — read the existing file to pass to Sonnet.

### 4.2 Delegate writing to Sonnet

```
Task(
  subagent_type="general-purpose",
  # target: sonnet-tier agent
  max_turns=10,
  description="Research: write report",
  prompt="""
  Generate a markdown research report and write it to a file.

  ANALYSIS RESULT FROM PHASE 3:
  [insert full Phase 3 result: topic type, key findings, analysis, conflicts, gaps, recommendations]

  FILE: Write(file_path="<project_root>/<folder_name>/<file_name>")

  REPORT LANGUAGE: [config.lang — "uk" for Ukrainian, "en" for English]
  All report content (headers, text, conclusions) must be written in the selected language.
  Keep technical terms and product names in their original language.

  Use the template from report-template.md (bundled resource in the same skill directory).

  Write the file via Write tool.
  Return: file path and list of sections.

  GUARDRAILS: Aim to complete in 7-8 turns. Read template, generate content, write file.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was written, file path]
  **If PARTIAL — Next Steps:** [which sections were not written]
  """
)
```

**For UPDATE mode** — add to the prompt:
```
EXISTING REPORT:
[insert content of the existing file]

MERGE STRATEGY:
- Determine which sections are current (leave unchanged)
- Update only sections with new information
- Preserve valid data, add new
- Update date
```

`TaskUpdate(taskId=phase_4_id, status="completed")`

Print progress: `✓ Phase 4: Report written ([N] words → [folder_name]/)`

---

## PHASE 4.5: VISUALIZE (optional, via project.md)

> Domain-specific visualization hook. Behavior defined in `project.md` alongside SKILL.md.

### How it works

1. Check if `project.md` exists in the skill directory
2. If it defines a `visualize` section with trigger keywords and a script — execute it
3. If no `project.md` or no `visualize` section — skip, summary: `Charts: not applicable`

### project.md visualize format (example)

```yaml
visualize:
  trigger_keywords: [BTC, ETH, crypto, bitcoin, price, forecast]
  script: "uv run .claude/skills/crypto-charts/scripts/crypto_chart.py --from-report {report_path}"
  output_format: json_array  # [{"type": "...", "file": "...", "path": "..."}]
  insert_strategy: after_matching_section  # find section by chart type, insert after table
```

### Execution (when triggered)

1. Run the script from `project.md`
2. Process stdout according to `output_format`
3. Insert chart references in report at appropriate sections
4. On any error — skip gracefully, note in summary: `Charts: skipped ({reason})`

`TaskUpdate(taskId=phase_45_id, status="completed")`

Print progress: `✓ Phase 4.5: Charts: [N generated] / not applicable / skipped`

---

## PHASE 5: VERIFY (Sonnet sub-agent)

**Skip if `config.verify=skip`** (task already marked completed in Phase 1.2).

`TaskUpdate(taskId=phase_5_id, status="in_progress")`

### Verification mode (defined in Phase 0)

| config.verify | Mode | Execution |
|---------------|------|-----------|
| `full` | **Full factcheck** | Sonnet sub-agent: reads report → claims → WebSearch → factcheck-report → corrections |
| `light` | **Light verify** | Sonnet sub-agent: inline check of numbers, versions, dates |
| `skip` | **Skip** | Skip |

### Full factcheck (default)

Delegate to Sonnet sub-agent:

```
Task(
  subagent_type="general-purpose",
  # target: sonnet-tier agent
  max_turns=18,
  description="Research: verify report",
  prompt="""
  Verify the research report with explicit source verification.

  REPORT PATH: [path-to-report]
  REPORT LANGUAGE: [config.lang — factcheck report in the same language as the main report]

  KNOWN LESSONS (from previous factchecks):
  [insert relevant lessons from Phase 1.3 vm_search, if any]

  Apply SOURCE PRIORITY tiers (T1-T5) from Shared Definitions.

  METHODOLOGY: Chain-of-Verification (CoV) — for each claim: extract → list verifiable facts → write verification queries → answer independently → revise if conflicts.

  STEPS:
  1. Read(file_path="[path-to-report]") — read the report
  2. Extract ALL factual claims: versions, dates, numbers, URLs, technical specs
  3. **Explicit Source Verification (CoV)** — for each claim:
     a. WebSearch for verification (minimum 1 query)
     b. For HIGH-impact claims (numbers, versions, dates, prices) — **2+ independent sources**
     c. Assess source tier of each found source (T1-T5)
     d. If sources contradict each other — note conflict, use the most reliable one
     e. If claim = quoted text — verify exact match (substring), otherwise downgrade to "likely_ok"
  4. **Cross-reference**: group claims by topic, check internal consistency (e.g., different numbers for the same fact)
  5. **Coverage audit**: count extracted claims vs potential — warning if < 80%
  6. Assess error severity: HIGH (incorrect fact) / MEDIUM (inaccuracy) / LOW (minor)
  7. Calculate Quality Score (X/10) based on % of confirmed claims
  8. Write factcheck report:
     Write(file_path="[path-to-report].factcheck-report.md") in the format:
     ```
     # Factcheck Report: [topic]
     > Date: YYYY-MM-DD | Quality Score: X/10
     > Claims checked: N | Confirmed: M | Issues: K
     > Sources used: S | Multi-source verified: V

     ## Issues Found
     ### [HIGH/MEDIUM/LOW] [error description]
     - **Claim:** [what is written in report]
     - **Reality:** [what was found via WebSearch]
     - **Sources:** [URL1] (T1), [URL2] (T3)
     - **Action:** [fixed/noted]

     ## Verified Claims
     - [claim] ✅ [source] (tier)

     ## Cross-Reference Conflicts
     - [if there are internal inconsistencies]

     ## Coverage
     - Claims extracted: N / ~M potential (X%)
     ```
  9. If there are HIGH severity issues — Edit(file_path="[path-to-report]") to fix them
  10. Edit report header: replace "pending verification" with "Quality: X/10"

  RETURN: Quality Score, number of checked claims, multi-source verified, number of corrections.

  GUARDRAILS: Aim to complete in 18-20 turns. Prioritize HIGH-impact claims first. If running low on turns, skip LOW-priority claims and report coverage.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [claims checked: N, Quality Score: X/10, issues found: K]
  **If PARTIAL — Next Steps:** [which claims were not checked, coverage %]
  """
)
```

#### Gemini cross-model verification (in parallel with Sonnet factcheck)

Launched **in parallel** with Sonnet factcheck agent (in a single message).
Only for `config.verify=full` (not light, not skip).

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=10,
  description="Research: gemini verify",
  prompt="""
  Verify HIGH-impact claims via Gemini Search (cross-model verification).
  REPORT PATH: [path-to-report]

  STEPS:
  1. Read report
  2. Extract only HIGH-impact claims (versions, dates, numbers, prices) — max 8-10
  3. For each: mcp__gemini__gemini_search(prompt="Verify: [claim]. Accurate as of [current date]?", model="flash")
  4. Classify: ✅ confirmed | ⚠️ needs review | ❌ contradicted

  FORMAT:
  | # | Claim | Gemini Result | Status | Source |
  |---|-------|--------------|--------|--------|
  Summary: confirmed N, needs review N, contradicted N

  GUARDRAILS: Aim to complete in 7-8 turns. Prioritize most critical claims first.
  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [claims verified: N, confirmed: M, needs review: K, contradicted: L]
  **If PARTIAL — Next Steps:** [which claims were not checked]
  """
)
```

#### Mistral cross-model verification (in parallel with Sonnet factcheck and Gemini verification)

Launched **in parallel** with Sonnet factcheck and Gemini verification agents (in a single message).
Only for `config.verify=full` (not light, not skip). Skip if Mistral MCP unavailable.

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=10,
  description="Research: mistral verify",
  prompt="""
  Verify HIGH-impact claims via Mistral-large (cross-model verification).
  REPORT PATH: [path-to-report]

  STEPS:
  1. Read report
  2. Extract only HIGH-impact claims (versions, dates, numbers, prices) — max 8-10
  3. For each: mcp__mistral__chat_completion(
       messages=[{"role": "user", "content": "Verify this claim: [claim]. Is it accurate as of [current date]? Respond with: CONFIRMED, NEEDS_REVIEW, or CONTRADICTED, with brief explanation."}],
       model="{default_mistral}",
       temperature=0.2,
       max_tokens=500
     )
  4. Classify: ✅ confirmed | ⚠️ needs review | ❌ contradicted

  FORMAT:
  | # | Claim | Mistral Result | Status |
  |---|-------|---------------|--------|
  Summary: confirmed N, needs review N, contradicted N

  GUARDRAILS: Aim to complete in 7-8 turns. Prioritize most critical claims first.
  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [claims verified: N, confirmed: M, needs review: K, contradicted: L]
  **If PARTIAL — Next Steps:** [which claims were not checked]
  """
)
```

**Graceful degradation:** If Mistral MCP is unavailable or returns an error, skip silently — Sonnet factcheck + Gemini verification are sufficient.

#### Merge strategy (Opus orchestrator)

After all agents (Sonnet factcheck + Gemini verification + Mistral verification):
1. Sonnet → Quality Score + detailed issues
2. Gemini → confirmation table + flags
3. Mistral → confirmation table + flags (if available)
4. Claim confirmed by ALL available models → **HIGH confidence**
5. Claim confirmed by 2 of 3 → **MEDIUM-HIGH confidence**
6. Discrepancy → orchestrator reviews, edits report if needed
7. Append `## Cross-Model Verification (Gemini + Mistral)` section to factcheck-report.md
8. If Gemini or Mistral agent failed → graceful degradation, use available results

### Light verify (`config.verify=light`)

```
Task(
  subagent_type="general-purpose",
  # target: sonnet-tier agent
  max_turns=12,
  description="Research: light verify",
  prompt="""
  Quick report verification (inline, no separate report).

  REPORT PATH: [path-to-report]

  1. Read report
  2. Extract only numerical claims: versions, dates, prices, sizes, %
  3. For each — WebSearch for confirmation (prefer T1-T2 sources: official docs, GitHub)
  4. For key numerical claims (prices, law dates, technical limits) — 2 sources
  5. If an error is found — Edit report to fix inline
  6. Calculate Quality Score
  7. Edit report header: replace "pending verification" with "Quality: X/10"

  DO NOT generate a separate factcheck report.
  RETURN: Quality Score, number of checked claims, number of corrections.

  GUARDRAILS: Aim to complete in 8-9 turns. Focus on numerical claims only. Skip non-critical text claims.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [claims checked: N, Quality Score: X/10, fixes: K]
  **If PARTIAL — Next Steps:** [which claims were not checked]
  """
)
```

`TaskUpdate(taskId=phase_5_id, status="completed")`

Print progress: `✓ Phase 5: Verified (Quality: [X]/10, [K] fixes applied)` or `✓ Phase 5: Skipped (verify=skip)`

---

## PHASE 5.5: INGEST (Entity Page Updates)

`TaskUpdate(taskId=phase_5_5_id, status="in_progress")`

Goal: after the report is written and factchecked, update narrative entity pages (`.serena/memories/entity-*.md`) so knowledge compounds across sessions. Implements the Karpathy "Ingest" operation. Schema: `.claude/rules/entity-page-schema.md`.

**Skip this phase when:** `config.verify == "skip"` AND no factcheck has run (we don't seed entity pages from unverified content) — except if user explicitly passes `--ingest-anyway`. Also skip when report is `<500 words` (too thin to extract meaningful entities).

### 5.5.1 Extract candidates (hybrid regex + LLM)

**Pass 1 — regex candidates:**
- Proper nouns: `[A-Z][a-zA-Z0-9]+(?:[ -][A-Z][a-zA-Z0-9]+)*` — dedup, frequency-count
- Existing `[[entity-<slug>]]` markers in the report — extract slugs directly, always include
- Known tool-name patterns: domain dictionaries (optional, from `project.md`)

Produce a list: `[{candidate: str, count: int, kind: "proper-noun" | "explicit-marker" | "tool"}]`.

**Pass 2 — LLM rank (single call):**
- Model: Gemini Flash (cheap) with Groq Compound as fallback
- Prompt: "Given this research report and the candidate list, score each candidate 0-10 for entity-worthiness — named, reusable, domain-relevant. Output JSON array of `{name, slug, type, score, reason}`."
- Apply top-N cutoff: default `N = 10`, configurable via `project.md` or `--ingest-top-n=<num>`
- Discard scores < 5 regardless of cutoff — low-signal candidates

### 5.5.2 For each selected entity — resolve existing page

For each `{name, slug, type, score, reason}` in the ranked list:

1. Check `.serena/memories/entity-<slug>.md` exists
2. If exists → **update path** (append-only)
3. If not exists → **create path** (new page with schema)
4. Also check `aliases` of existing entity pages (grep frontmatter `aliases:` arrays) — if the candidate name matches an alias, update that page instead of creating a duplicate

### 5.5.3 Update existing entity page (append-only)

Read existing page. Prepare an append to `## Current state`:

```markdown
{today}: {1-2 sentence summary of what the new report adds about this entity}. See [[{report-relative-path}]].
```

The summary is generated by a short Haiku call (input: entity name + relevant paragraphs from report mentioning the entity + existing page's current state). Length constraint: ≤2 sentences.

Also:
- Update `updated:` frontmatter to today's date
- Append the report path to `sources:` array (skip if already present)

**Never rewrite existing paragraphs** — append-only is invariant (see `.claude/rules/entity-page-schema.md` § "Append-only semantics").

Delegate the actual write to `serena-memory` skill so its schema validator runs.

### 5.5.4 Create new entity page

Build a full schema-compliant file:

```markdown
---
type: {type}
aliases: []
updated: {today}
sources:
  - {report-relative-path}
---

# {Entity Name}

## Current state

{today}: {one-paragraph summary generated by Haiku from report content about this entity, including a [[backlink]] to the report}

## Relations

*None yet.*

## Decisions

*None yet.*

## Open questions

*None yet.*

## Sources

- `{report-relative-path}` ({today}): {one-line context from the report}
```

Delegate write to `serena-memory` skill.

### 5.5.5 Dry-run mode

If `--ingest-dry-run` is set:
- Run 5.5.1–5.5.2 normally
- For 5.5.3/5.5.4, output proposed diffs to stdout (do NOT write)
- Emit summary: `[dry-run] would create: N, would update: M`
- Return without proceeding

### 5.5.6 Confirm

Check write results. For each entity page:
- **Success** → note in summary
- **Validation error from serena-memory** → log error, skip this entity, continue others (graceful degradation)
- **Total failure** → include in phase summary but do NOT block pipeline

`TaskUpdate(taskId=phase_5_5_id, status="completed")`

Print progress: `✓ Phase 5.5: Ingested ([N] entity pages created, [M] updated, [K] skipped)`

**Graceful degradation:**
- Gemini Flash unavailable → use Groq Compound for ranking
- No candidates score ≥ 5 → log "no entity candidates met threshold" and skip to Phase 6 cleanly
- serena-memory validation fails on a file → skip that entity, continue others
- All writes fail → phase reports failure but pipeline proceeds to Phase 6

---

## PHASE 6: REMEMBER (Parallel Memory Storage)

`TaskUpdate(taskId=phase_6_id, status="in_progress")`

Goal: save knowledge for future research in parallel.

### 6.1 Prepare

Calculate data for storage:
- **episode:** `"Research: [topic]. Date: [date]. Key findings: [1-2 sentence summary]. Quality: [score]. Path: [file path]"`
- **facts:** 1-3 most important facts from the research
- **factcheck lesson:** (conditional) if factcheck found errors — what was wrong and why
- **process lesson:** (conditional) reflection on the research process:
  - Which queries yielded the best results? Which were useless?
  - Which template type was a good fit? Which sections turned out to be unnecessary?
  - Were there enough sources? Where did the best data come from?
  - Format: `"Research process: topic type [X] — [what worked/didn't work]. Recommendation: [concrete advice for similar topics]"`
- **serena summary:** concise summary for serena memory (if the topic is new and significant)

### 6.2 Launch 2 parallel sub-agents

Launch **in a single message** 2 Task sub-agents.
**Use `model: "haiku"`** — sufficient for vm_store/write_memory.

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=5,
  description="Research: store vector memory",
  prompt="""
  Save research results to Vector Memory:

  1. vm_store(content="[episode text]", memory_type="episode", tags=["research", "[topic_tag]"])
  2. For each fact: vm_store(content="[fact]", memory_type="fact", tags=["research", "[topic_tag]"])
  3. [Conditional] vm_store(content="[factcheck lesson]", memory_type="lesson", tags=["research", "factcheck", "self-improvement"])
  4. [Conditional] vm_store(content="[process lesson]", memory_type="lesson", tags=["research", "process", "self-improvement"])

  Confirm what was saved: count of episodes, facts, lessons.

  GUARDRAILS: Aim to complete in 3-4 turns. One vm_store call per item.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [saved: N episodes, M facts, K lessons]
  **If PARTIAL — Next Steps:** [what was not saved]
  """
)

Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=7,
  description="Research: store serena memory",
  prompt="""
  Serena MCP:
  1. write_memory(memory_file_name="[topic-slug]", content="[serena summary]")
  2. [Conditional, if new folder] read_memory("project-structure"), then edit_memory — add new folder
  Confirm result.

  GUARDRAILS: Aim to complete in 5 turns. Write memory + optional edit.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [what was saved to Serena]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

### 6.3 Confirm

Check results from both sub-agents. If one of them failed — log the error in summary, but do not block the pipeline.

`TaskUpdate(taskId=phase_6_id, status="completed")`

Print progress: `✓ Phase 6: Memory saved ([N] episodes, [M] facts, [K] lessons)`

---

## PHASE 7: README (Haiku sub-agent, user approval)

`TaskUpdate(taskId=phase_7_id, status="in_progress")`

Goal: update README.md with a new research entry, preserving the existing structure.

**Skip if `config.mode=quick`** (task already marked completed in Phase 1.2).

### 7.1 Prepare entry

Haiku sub-agent reads README.md and generates a new entry:

```
Task(
  subagent_type="general-purpose",
  # target: haiku-tier agent
  max_turns=8,
  description="Research: prepare README entry",
  prompt="""
  Read README.md and generate a new entry for the research.

  REPORT PATH: [path-to-report]
  TOPIC: [topic]
  QUALITY: [X/10 or "not verified"]
  DATE: [YYYY-MM-DD]
  FOLDER: [folder_name]
  FILE: [file_name]
  KEY FINDINGS SUMMARY: [2-3 sentences TL;DR from Phase 3/4]

  1. Read(file_path="<project_root>/README.md")
  2. Determine the current last number in TOC (e.g. 15)
  3. Generate 2 fragments for insertion:

  **TOC entry** (add at end of numbered list):
  ```
  N. [Research title](#n-anchor-name)
  ```

  **Detailed section** (add before `---` before "## Skills"):
  ```
  ### N. [Research title](./folder/file.md) — DD.MM.YYYY | Quality: X/10
  Research description 2-4 sentences. Key findings and recommendations.
  ```

  IMPORTANT:
  - Language: [config.lang — "uk" for Ukrainian, "en" for English]. Match the report language.
  - Anchor link format: lowercase, hyphens instead of spaces, no special characters
  - If the topic fits an existing group (e.g., cryptocurrencies) — add as a sub-item
  - Description: 2-4 substantive sentences as in existing entries

  RETURN:
  - toc_entry: line for TOC
  - detailed_section: full block for section
  - insert_after_toc: line number or text after which to insert TOC entry
  - insert_after_section: line number or text after which to insert detailed section

  GUARDRAILS: Aim to complete in 5-6 turns. Read README, generate entry, return.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [generated TOC entry + detailed section]
  **If PARTIAL — Next Steps:** [what failed]
  """
)
```

### 7.2 User approval

Show the user the generated entry and ask for confirmation:

```
AskUserQuestion(questions=[{
  question: "Add this entry to README.md?",
  header: "README",
  options: [
    {label: "Yes, add", description: "Insert the entry as is"},
    {label: "Add with edits", description: "I will edit the text before insertion"},
    {label: "Skip", description: "Do not update README"}
  ],
  multiSelect: false
}])
```

### 7.3 Apply (conditional)

If the user confirmed:
1. Edit README.md — insert TOC entry
2. Edit README.md — insert detailed section
3. If "Add with edits" — show the entry, wait for user edits, then apply

`TaskUpdate(taskId=phase_7_id, status="completed")`

Print progress: `✓ Phase 7: README updated` or `✓ Phase 7: README skipped`

**Now print the final summary table** (see SKILL.md → Output section). This ensures PIPE shows 7/7 when "Research Complete" appears.
