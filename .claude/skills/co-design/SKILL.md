---
name: co-design
description: "Collaborative refinement through structured dialogue — context gathering, sectional brainstorm, fresh-eyes validation. Use when requirements are vague, when planning a feature collaboratively, when refining a spec or proposal, or when any skill needs interactive co-design with the user. Triggers on: co-design, let's figure this out together, help me plan, refine this idea, let's flesh this out. Not for solo analysis (use think-harder) or autonomous implementation (use implement)."
user_invocable: true
argument-hint: "<what to co-design>"
effort: high
tier: discipline
tools_used: [Task, Read]
rules_consulted: [no-placeholders-in-prompts]
produces: [code-edit]
---

# Co-Design

Structured collaborative refinement methodology. Adapted from Anthropic's doc-coauthoring pattern. Works standalone or as methodology invoked by other skills (`/implement`, `/brainstorming`, `/writing-plans`).

## Input

`$ARGUMENTS` — what to co-design (feature plan, spec, proposal, architecture decision, etc.)

---

## Phase 1: GATHER — Context Collection

Collect everything needed to understand the problem space. The goal is to close knowledge gaps before any drafting begins.

### Meta-questions (ask 5-10)

Adapt to the artifact type, but always cover:
- **Goal** — what should the final artifact achieve?
- **Audience** — who will read/use this? What do they already know?
- **Constraints** — budget, timeline, tech stack, team size, existing systems
- **Success criteria** — how will we know it worked?
- **Non-goals** — what is explicitly out of scope?
- **Prior art** — has something similar been tried before? What happened?

### "Dump" mode

Encourage unstructured input — the user can share stream-of-consciousness notes, paste Slack messages, reference files, or link documents. Claude organizes the chaos:

> "Just tell me everything you know about this — don't worry about structure. I'll organize it."

After the dump:
1. Summarize what was collected into structured categories
2. Identify gaps — what's still unclear or missing?
3. Ask targeted follow-up questions (3-5) for remaining gaps
4. Continue until you can articulate the user's edge cases and trade-offs back to them

### Context extraction

Pull context from available sources:
- Conversation history — extract decisions already made
- Referenced files — read and summarize relevant code/docs
- Project memories — check Serena/Vector Memory for related context

### Gather exit criterion

You're done gathering when you can answer: "If I had to design this alone right now, what would a reasonable first draft look like?" If you can't — keep asking.

---

## Phase 2: REFINE — Section-by-Section Brainstorm

Break the artifact into logical sections. For each section, run a focused brainstorm-curate-draft cycle.

### Section ordering

Start with sections containing the **most unknowns** — these benefit most from interactive refinement. Save straightforward sections for later (they can often be drafted without user input).

### Per-section cycle

For each section:

**Step 1 — Brainstorm options** (5-15 per section)
Generate a range of approaches, ideas, or content options. Include:
- Obvious choices (establish baseline)
- Creative alternatives (challenge assumptions)
- Contrarian options (what if we did the opposite?)

Present as a numbered list with 1-line descriptions.

**Step 2 — User curates**
> "Which of these resonate? You can: keep (number), remove (number), combine (numbers), or add your own."

Accept any format: "keep 1,3,5" or "I like the idea of combining 2 and 4" or just "3 is the one."

**Step 3 — Gap check**
After curation, ask: "Is anything missing? Anything we haven't considered for this section?"

**Step 4 — Draft the section**
Write a draft incorporating curated choices. Keep it concise — this is a working draft, not final copy.

**Step 5 — Iterate**
Present the draft. Accept feedback: "looks good" (move on), specific edits (apply and re-present), or "start over" (return to Step 1).

### Refinement principles

- **Don't over-polish early** — get structure right first, details later
- **Track decisions** — note what was chosen and why (useful for Phase 3)
- **Respect the user's energy** — if they're saying "looks good" to everything, they might want less granularity. Offer to batch remaining sections.

---

## Phase 3: VALIDATE — Fresh-Eyes Testing

Test the final artifact through a perspective uncorrupted by the co-design conversation.

### Sub-agent validation

Dispatch a sub-agent that has NOT seen the co-design dialogue:

```
Task(
  subagent_type="general-purpose",
  description="Co-design: fresh-eyes review",
  prompt="""You are reviewing an artifact for clarity and completeness.
You have NO context about how it was created — judge it on its own merits.

## Artifact

{final_artifact_content}

## Your task

Read this as if you're seeing it for the first time. Answer:

1. **Clarity**: What parts are confusing or ambiguous? (list specific phrases/sections)
2. **Completeness**: What questions would you have after reading this? What's missing?
3. **Assumptions**: What unstated assumptions does this artifact make?
4. **Contradictions**: Does anything contradict itself?
5. **Actionability**: Could someone act on this without asking follow-up questions?

Be specific. Quote the problematic text. Max 300 words."""
)
```

### Process findings

1. Present the sub-agent's findings to the user
2. For each issue — decide together: fix, acknowledge (add clarification), or dismiss (false positive)
3. Apply fixes to the artifact
4. If significant changes were made — consider running validation again (max 2 rounds)

### Skip conditions

Skip Phase 3 if:
- The artifact is very short (<1 page / <500 words)
- The user explicitly says "I don't need validation"
- Time pressure makes another round impractical

---

## When invoked by other skills

`/co-design` is designed to be referenced as a methodology, not just called standalone:

| Calling Skill | Integration Point | Phases Used |
|--------------|-------------------|-------------|
| `/implement` | Phase 1 (Discovery) | GATHER + REFINE for feature spec |
| `/brainstorming` | After Phase 3 (Evaluation) | REFINE + VALIDATE for winning idea |
| `/writing-plans` | Pre-planning step | GATHER + REFINE for requirements |

When invoked as methodology by another skill:
- Skip standalone frontmatter/intro — jump straight to the relevant phase
- Adapt section granularity to the calling skill's context
- Return results in the calling skill's expected format

---

## Output

The final artifact — whatever was being co-designed (plan, spec, proposal, architecture doc). Formatted in markdown. Include a brief "Decisions Log" at the end noting key choices made during refinement.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
