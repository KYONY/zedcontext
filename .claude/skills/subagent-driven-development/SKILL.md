---
name: subagent-driven-development
description: Use when executing implementation plans with independent tasks - fresh subagent per task with two-stage review
effort: xhigh
tier: discipline
tools_used: [Task, TaskCreate, TaskUpdate]
rules_consulted: [no-placeholders-in-prompts]
produces: [none]
---

# Subagent-Driven Development

Execute plan by dispatching fresh subagent per task, with two-stage review: spec compliance first, then code quality.

**Core principle:** Fresh subagent per task + two-stage review = high quality, fast iteration.

## When to Use

- Have an implementation plan with independent tasks
- Want to stay in this session (vs batch execution)
- Tasks are mostly independent (not tightly coupled)

**vs. `/pdd batch`:**
- Same session, no context switch
- Fresh subagent per task (no context pollution)
- Two-stage review after each task
- Faster iteration

## The Process

### 1. Load Plan

```
1. Read plan file
2. Extract ALL tasks with full text and context
3. Create TaskCreate for each task
```

### 2. Per Task: Implement → Spec Review → Quality Review

**Step A: Dispatch Implementer**

```
Task(
  description="Implement: <task name>",
  subagent_type="general-purpose",
  model="sonnet",
  prompt="""
  You are implementing Task N of [plan name].

  **Task:** [full task text from plan]
  **Context:** [what was done before, relevant files]
  **Constraints:** Follow TDD. Don't change code outside task scope.

  Steps:
  1. Read relevant files
  2. Write failing test
  3. Run test — verify it fails
  4. Write minimal implementation
  5. Run test — verify it passes
  6. Commit with descriptive message

  Return: Summary of what you implemented and test results.
  """
)
```

If implementer asks questions — answer clearly, then re-dispatch.

**Step B: Dispatch Spec Reviewer**

```
Task(
  subagent_type="code-reviewer",
  description="Spec review: <task name>",
  prompt="""SPEC COMPLIANCE REVIEW.

  **Task spec:** [full task text from plan]
  **What was implemented:** [implementer summary]

  Run git diff to see changes. Verify:
  1. ALL requirements from spec are implemented
  2. NOTHING extra was added (YAGNI)
  3. Tests cover the specified behavior

  Return: ✅ Spec compliant OR ❌ Issues: [list gaps/extras]"""
)
```

If issues found → implementer fixes → spec reviewer reviews again.

**Step C: Dispatch Quality Reviewer**

Only after spec review passes.

```
Task(
  subagent_type="code-reviewer",
  description="Quality review: <task name>",
  prompt="""QUALITY REVIEW of changes between {BASE_SHA} and {HEAD_SHA}.

  **Context:** [what this code does]

  Run git diff {BASE_SHA}..{HEAD_SHA} and review for all 5 dimensions.
  Rate issues as Critical / Important / Minor.
  Return: Approved OR issues list with file:line references."""
)
```

If issues found → implementer fixes → quality reviewer reviews again.

**Step D: Mark task complete**

TaskUpdate → completed. Move to next task.

### 3. Final Review

After all tasks complete:
- Dispatch final reviewer for entire implementation
- Use `/verification-before-completion`

## Key Rules

**Never:**
- Skip either review (spec OR quality)
- Proceed with unfixed issues
- Dispatch parallel implementation subagents (conflicts)
- Start quality review before spec compliance passes
- Move to next task with open review issues

**If subagent asks questions:**
- Answer clearly and completely
- Don't rush into implementation

**If reviewer finds issues:**
- Implementer fixes → reviewer reviews again
- Repeat until approved

**If subagent fails task:**
- Dispatch new fix subagent with specific instructions
- Don't fix manually (context pollution)

## Advantages

- **Fresh context** per task — no confusion from prior work
- **Two-stage review** catches both spec gaps and quality issues
- **Fast iteration** — no human-in-loop between tasks
- **Spec compliance** prevents over/under-building

## Integration

- **`/writing-plans`** — Creates the plan this skill executes
- **`/dispatching-parallel-agents`** — For independent non-implementation tasks
- **`/test-driven-development`** — Each subagent follows TDD
- **`/requesting-code-review`** — Review pattern for reviewer subagents
- **`/verification-before-completion`** — Final verification

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
