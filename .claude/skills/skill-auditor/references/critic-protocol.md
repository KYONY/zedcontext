# Cross-Model Critic Protocol

## Critic Registry

See also: `skills/shared/critic-registry.md` (shared registry for reuse by PDD, audit2plan).

| ID | Model | Agent Type | Invocation | Fallback | Mode |
|----|-------|-----------|------------|----------|------|
| gemini | Gemini Pro | gemini-analyzer | `gemini_analyze` | → Mistral-large, then skip | active |
| groq | Llama 4 Maverick 17B-128E | general-purpose | `mcp__groq__chat_completion` | → Cerebras (Qwen), then skip | active |
| cerebras | Qwen 3 32B | general-purpose | `mcp__cerebras__chat_completion` | skip | shadow |
| mistral | Mistral-large | general-purpose | `mcp__mistral__chat_completion` | skip | shadow |

**Shadow mode:** cerebras and mistral critics log their verdicts but don't affect the final decision. Graduate to active after >80% agreement with existing critics over 10 runs.

**Fallback chains:** see `skills/shared/fallback-chains.md`. When primary critic MCP is unavailable, try fallback model before skipping.

`--with-critic` enables all critics (active only). `--critic=gemini`, `--critic=groq`, `--critic=cerebras`, `--critic=mistral` enables specific ones. `--all-critics` enables both active and shadow.

## Shared Critic Prompt Template

All critics receive the same prompt (substitute `{critic_name}` and `{skill_content}` / `{scores}`):

```
You are {critic_name}, reviewing a Claude Code skill for quality. A Claude Code skill is a markdown
file (SKILL.md) that instructs Claude on HOW to perform a specific task. Skills are triggered
by a "description" field in the frontmatter — Claude matches user queries against this description
to decide whether to activate the skill.

Key concepts:
- Frontmatter: YAML header with name, description (triggering text), user_invocable flag
- Description: the PRIMARY triggering mechanism — must cover synonyms and edge cases
- Token efficiency: every line costs context window space, so bloat = worse performance
- Progressive disclosure: put details in references/ files, not inline

## Skill being audited

{skill_content}

## Claude's scoring (Phase 2 results)

{scores}

## Your task

Provide an independent critique in exactly 3 sections:

### Critique
Specific weaknesses, missed opportunities, things that are wrong or suboptimal.
Quote problematic lines and explain why.

### Counter-proposals
Alternative approaches to structure, instructions, or flow.
Be specific — "replace X in Phase Y with Z because W", not "improve clarity".

### Blind spots
What might Claude miss when self-auditing? Consider:
- Assumptions about its own capabilities that may not hold
- Patterns that look fine to an LLM but confuse execution
- Redundancies Claude wouldn't flag because it generated similar patterns

## Output format

Return structured JSON:
{
  "critique": [{"issue": "...", "severity": "high|medium|low", "example": "..."}],
  "counter_proposals": [{"proposal": "...", "rationale": "...", "applies_to": "phase/section"}],
  "blind_spots": [{"observation": "...", "risk": "..."}]
}

Max 400 words total. Be specific and actionable, not generic.
```

## Critic Dispatch — launch enabled critics in parallel

**Gemini** (existing):
```
Task(
  subagent_type="gemini-analyzer",
  description="Critic: gemini",
  prompt="""[Shared Critic Prompt Template with critic_name="Gemini Pro"]

  Use gemini_analyze(model="pro") to process and return the JSON critique."""
)
```

**Groq** (via MCP):
```
Task(
  subagent_type="general-purpose",
  description="Critic: groq",
  prompt="""Send the critic prompt to Groq via MCP and return the JSON result.

  [Shared Critic Prompt Template with critic_name="Llama 4 Maverick 17B-128E"]

  Call mcp__groq__chat_completion with:
  - model: "{critic_groq}"
  - temperature: 0.3
  - max_completion_tokens: 1500
  - messages: [{role: "user", content: "<critic prompt with skill content>"}]

  Return the JSON critique from the response.
  If the call fails, return: {"error": "<message>"}"""
)
```

**Cerebras** (shadow mode — log but don't affect decisions):
```
Task(
  subagent_type="general-purpose",
  description="Critic: cerebras (shadow)",
  prompt="""Send the critic prompt to Cerebras via MCP and return the JSON result.

  [Shared Critic Prompt Template with critic_name="Qwen 3 32B"]

  Call mcp__cerebras__chat_completion with:
  - model: "qwen-3-32b"
  - temperature: 0.3
  - max_completion_tokens: 1500
  - messages: [{role: "user", content: "<critic prompt with skill content>"}]

  Return the JSON critique from the response.
  If the call fails, return: {"error": "<message>"}"""
)
```

**Mistral** (shadow mode — log but don't affect decisions):
```
Task(
  subagent_type="general-purpose",
  description="Critic: mistral (shadow)",
  prompt="""Send the critic prompt to Mistral via MCP and return the JSON result.

  [Shared Critic Prompt Template with critic_name="Mistral-large"]

  Call mcp__mistral__chat_completion with:
  - model: "{default_mistral}"
  - temperature: 0.3
  - max_tokens: 1500
  - messages: [{role: "user", content: "<critic prompt with skill content>"}]

  Return the JSON critique from the response.
  If the call fails, return: {"error": "<message>"}"""
)
```

**Graceful degradation:** Each critic fails independently. If a critic is unavailable (MCP down, tool error), log a warning ("{critic_id} critic unavailable, skipping") and continue with remaining critics. If ALL critics fail, proceed with Phase 3a + 3b results only.

## Critic Analysis & Ranking

After receiving critic outputs, analyze and curate proposals from all critics:

1. **Collect** — gather results from all critics that returned successfully. Skip critics that errored.

2. **Filter** — per-critic, remove proposals that:
   - Misunderstand the Claude Code skill format (e.g., suggest adding Python code to SKILL.md)
   - Are generic prompt-engineering advice not specific to this skill
   - Contradict established skill-writing best practices from Phase 1

3. **Rank** — categorize each surviving proposal:
   - **Critical** — addresses a real flaw that impacts skill quality
   - **Recommended** — valid improvement with clear benefit
   - **Nice to have** — marginal or stylistic improvement

4. **Cross-critic dedup** — compare proposals across critics (active + shadow). If 2+ critics flag the same issue (same section, same type of problem), merge into one entry with combined tag (e.g., `[gemini+groq]`). Keep the more specific/actionable wording. Shadow critic agreements strengthen confidence but don't add new findings to the active set.

5. **Auditor dedup** — compare surviving proposals with Claude's Phase 2 findings. If overlap, merge and tag as composite (e.g., `[auditor+gemini]`, `[auditor+groq]`, `[auditor+gemini+groq]`).

6. **Merge** — combine deduplicated critic proposals with auditor and research findings into the unified improvement list.

## 4-Way Conflict Resolution

| Active Critics Agree | Shadow Critics Agree | Confidence |
|---------------------|---------------------|------------|
| Both approve | Both agree | Highest |
| Both approve | Mixed/disagree | High (shadow dissent noted) |
| One approves, one revises | — | Medium (review adjustments) |
| Both revise | — | Needs attention |
| Any reject | — | Remove/revise fundamentally |

Shadow critics provide supplementary signal only — they never override active critic decisions.

## Source Tags

- `[auditor]` — from Claude's own Phase 2 analysis
- `[research]` — from Phase 3a web research
- `[gemini]` — from Gemini critic only
- `[groq]` — from Groq critic only
- `[cerebras]` — from Cerebras critic (shadow)
- `[mistral]` — from Mistral critic (shadow)
- Composite tags use `+`, sorted alphabetically: `[auditor+gemini]`, `[gemini+groq]`, `[auditor+gemini+groq+mistral]`
- More sources agreeing = higher confidence
