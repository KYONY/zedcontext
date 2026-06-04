---
name: think-harder
description: "Deep analysis using Sequential Thinking (8-12 steps). Use for complex problems requiring structured reasoning. Not for creative ideation or feature exploration (use brainstorming)."
argument-hint: "[question or problem]"
allowed-tools: "mcp__sequential-thinking__*, mcp__vector-memory__vm_search, mcp__vector-memory__vm_store"
context: fork
model: opus
effort: max
tier: workflow
tools_used: [mcp__sequential-thinking, mcp__vector-memory]
rules_consulted: [memory-rules, phase-orchestration]
produces: [memory-write]
---

# Think Harder — Deep Analysis

Wrapper over Sequential Thinking for deep structured reasoning.

## Input

`$ARGUMENTS` — question or problem to analyze (**required**).

If `$ARGUMENTS` is empty — ask what exactly needs to be analyzed.

## Steps

### Step 1 — Context

Before analysis, check what is already known:
```
vm_search(query=$ARGUMENTS, top_k=5)
```
If relevant context is found — use it as a starting point.

### Step 2 — Deep Analysis via Sequential Thinking

Use `mcp__sequential-thinking__sequentialthinking` with **8-12 steps**:

| Step | Goal | Parameters |
|------|------|-----------|
| 1 | Decompose the problem into components | `thoughtNumber=1, totalThoughts=10` |
| 2-3 | Analyze each aspect separately | |
| 4-5 | Consider alternative approaches | `branchFromThought=3, branchId="alt"` |
| 6-7 | Critical evaluation, search for weak points | |
| 8 | Revise early conclusions if needed | `isRevision=true, revisesThought=2` |
| 9-10 | Synthesis — consolidate the analysis | |

Key principles:
- **Don't rush** — each step should be substantive
- **Revise** — if a later step contradicts an earlier one, return isRevision=true
- **Branch** — for alternatives use branchFromThought
- **Add steps** — if 10 is not enough, increase totalThoughts

### Step 3 — Result

Show a structured conclusion:

```markdown
## Problem
[Brief formulation]

## Analysis
1. [Aspect 1 — conclusion]
2. [Aspect 2 — conclusion]
...

## Alternatives
| Option | Pros | Cons |
|--------|------|------|
| A | ... | ... |
| B | ... | ... |

## Conclusion
[Clear answer with reasoning]

## Confidence Level
[High / Medium / Low] — why
```

### Step 4 — Save (optional)

Ask the user:
> Save the conclusion to Vector Memory?

If yes:
```
vm_store(content="Think Harder: [topic]. Conclusion: [1-2 sentences]", memory_type="lesson", tags=["think-harder", "[topic-tag]"])
```

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
