---
name: brainstorming
description: "Structured ideation using Sequential Thinking and Vector Memory. Use when exploring a new idea, feature, or design before implementation. Triggers on brainstorm, ideation, generate ideas, come up with ideas, explore options, think through approaches, what should we build, creative exploration, or any request to systematically generate and evaluate ideas. Not for analytical problem-solving or debugging (use think-harder)."
argument-hint: "[topic or problem]"
allowed-tools: "mcp__sequential-thinking__*, mcp__vector-memory__vm_search, mcp__vector-memory__vm_store, mcp__gemini__generate_text, mcp__groq__chat_completion, mcp__cerebras__chat_completion, mcp__mistral__chat_completion, AskUserQuestion"
context: fork
effort: high
tier: workflow
tools_used: [mcp__sequential-thinking, mcp__vector-memory, mcp__gemini, mcp__groq, mcp__cerebras, mcp__mistral]
rules_consulted: [memory-rules, mcp-health-check, graceful-degradation, no-placeholders-in-prompts]
produces: [memory-write]
---

# Brainstorm — Structured Ideation

**Pre-flight model resolution:** follow `skills/shared/preflight-resolution.md`

Generating and evaluating ideas through Sequential Thinking.

## Input

`$ARGUMENTS` — topic or problem for brainstorming (**required**).

If `$ARGUMENTS` is empty — ask what needs to be explored.

## Phases

### Phase 1 — Context

Check what is already known:
```
vm_search(query=$ARGUMENTS, top_k=5)
```
Briefly summarize existing knowledge (if any). This helps avoid generating already known ideas.

### Phase 2 — Idea Generation

Use `mcp__sequential-thinking__sequentialthinking` to achieve these outcomes (choose step count dynamically — typically 6-10):

1. **Problem formulation** — clearly define what we're looking for, constraints, success criteria
2. **Divergent thinking** — generate 5-7 ideas without filters, quantity > quality. Optionally apply a creative lens: SCAMPER (Substitute/Combine/Adapt/Modify/Eliminate/Reverse) or Reverse Brainstorming ("How could we fail?" then invert)
3. **Develop the best ones** — pick 3-4 most interesting, develop each with specifics
4. **Cross-pollination** — combine elements of different ideas with each other
5. **Critique** — counter-arguments for each idea, weak points. Use `isRevision=true` to re-evaluate after critique
6. **Synthesis** — rank by criteria, select top 3 with concrete next steps

Key principles:
- Add more steps if needed (`needsMoreThoughts=true`)
- Use `branchFromThought` to explore alternative directions
- Use `isRevision=true` when later thinking contradicts earlier conclusions

### Phase 2.5 — Cross-Model Critique (Groq + Gemini, parallel)

After Sequential Thinking synthesis, get **two independent critiques** from different model families.
Launch both calls in parallel (no dependency between them).
**Fallback chains:** see `skills/shared/fallback-chains.md` — Groq→Cerebras, Gemini→Mistral.

#### Critic A — Groq/Llama (fallback: Cerebras)

```
mcp__groq__chat_completion(
  model="{critic_groq}",
  temperature=0.5,
  max_completion_tokens=1500,
  messages=[{
    role: "user",
    content: "You are a critical thinker. Critique these top 3 ideas
    for the problem: [problem formulation from Step 1].

    [Top 3 ideas — name + description for each]

    For each idea return JSON:
    {\"critiques\": [
      {\"idea\": \"...\", \"strongest_weakness\": \"...\", \"improvement\": \"...\", \"feasibility\": 1-5}
    ]}

    Be specific and constructive. Challenge assumptions. Max 300 words."
  }]
)
```

#### Critic B — Gemini Pro (fallback: Mistral-large)

```
mcp__gemini__generate_text(
  model="{default_gemini}",
  prompt="You are an independent critical reviewer. Critique these top 3 ideas
  for the problem: [problem formulation from Step 1].

  [Top 3 ideas — name + description for each]

  For each idea return JSON:
  {\"critiques\": [
    {\"idea\": \"...\", \"strongest_weakness\": \"...\", \"blind_spot\": \"...\", \"improvement\": \"...\", \"feasibility\": 1-5}
  ]}

  Focus on blind spots the original author might miss. Challenge assumptions. Max 300 words."
)
```

#### Synthesis of critiques

After both critics respond, synthesize:

1. **Agreement** — weaknesses both critics flagged → high-confidence risks, must address
2. **Disagreement** — one critic flagged but the other didn't → note as "disputed risk" with both perspectives
3. **Feasibility divergence** — if Llama and Gemini feasibility scores differ by ≥2 points → highlight the discrepancy and your own assessment as tiebreaker
4. Feed all of the above into Phase 3 scoring and output

**Graceful degradation:** Each critic is independent. If one fails — proceed with the other. If both fail — Phase 3 proceeds without cross-model input.

### Phase 3 — Evaluation

Incorporate Phase 2.5 critique (if available) into scoring.

For each final idea (top 3-5):

| Criterion | Description | Score (1-5) |
|-----------|-------------|-------------|
| Feasibility | How achievable with current resources | |
| Novelty | How different from existing solutions | |
| Value | What benefit it brings | |
| Effort | How much effort needed to implement (5=low) | |

**Overall score** = average of 4 criteria.

If top ideas score within 0.5 of each other — note this in the Recommendation and explain the tiebreaker rationale (e.g., lower risk, better fit for project context, faster to validate).

### Phase 4 — Save

Automatically save the result:
```
vm_store(
  content="Brainstorm: [$ARGUMENTS]. Top ideas: [1. name, 2. name, 3. name]. Best: [name] (score X/5)",
  memory_type="episode",
  tags=["brainstorm", "[topic-tag]"]
)
```

### Optional: Co-Design Refinement

If the top idea needs detailed planning before implementation, invoke `/co-design` methodology:
- **REFINE** — break the winning idea into aspects, brainstorm 5-15 options for each, user curates
- **VALIDATE** — run fresh-eyes check via sub-agent (reads only the final proposal, no brainstorm context)

Skip if the brainstorm output is already actionable.

---

## Output Format

```markdown
## Topic
[Problem formulation]

## Context
[What is already known — from VM or "new topic"]

## Ideas (ranked)

### 1. [Idea Name] — Score: X/5
**Description:** [2-3 sentences]
**Pros:** [list]
**Risks:** [list, include cross-model critiques if available; mark agreed risks with ⚠️, disputed with ❓]
**Next step:** [concrete action]

### 2. [Idea Name] — Score: X/5
...

### 3. [Idea Name] — Score: X/5
...

## Recommendation
[Which idea to choose and why, considering the project context]
```

---


> **Verification pattern:** This skill uses the multi-model audit pattern from `skills/shared/multi-model-audit.md`.

## Optional: Fresh Angle

After the top ideas are scored, optionally delegate to the `gemini-analyzer` agent to challenge the winning concept from a different framing — useful when the group converges too quickly or when the user asks "what are we missing?" Not part of the default flow — opt-in only.

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
