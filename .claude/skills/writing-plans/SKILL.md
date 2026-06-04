---
name: writing-plans
description: Use when you have a spec or requirements for a multi-step task, before touching code
effort: high
tier: discipline
tools_used: [Write]
rules_consulted: []
produces: [code-edit]
---

# Writing Plans

## Pre-Planning: Co-Design (optional)

If requirements are vague or the user wants collaborative refinement before planning, apply `/co-design` methodology:
1. **GATHER** — collect all context about what needs to be built (5-10 meta-questions, "dump" mode OK)
2. **REFINE** — for each major component, brainstorm approaches → user picks → draft spec
3. **VALIDATE** — fresh-eyes check on the refined spec before writing implementation tasks

Skip if requirements are already clear and detailed.

## Overview

Write comprehensive implementation plans assuming the engineer has zero context. Document everything: which files to touch, code, testing, how to verify. Give the whole plan as bite-sized tasks. DRY. YAGNI. TDD. Frequent commits.

**Announce at start:** "I'm using the writing-plans skill to create the implementation plan."

## Plan Location

Save plans to the relevant topic folder:
- Feature plans: `docs/plans/YYYY-MM-DD-<feature-name>.md`
- Research plans: `<topic-folder>/PLAN-<name>.md`

## Bite-Sized Task Granularity

**Each step is one action (2-5 minutes):**
- "Write the failing test" - step
- "Run it to make sure it fails" - step
- "Implement the minimal code to make the test pass" - step
- "Run the tests and make sure they pass" - step
- "Commit" - step

## Plan Document Header

**Every plan MUST start with:**

```markdown
# [Feature Name] Implementation Plan

**Goal:** [One sentence describing what this builds]

**Architecture:** [2-3 sentences about approach]

**Tech Stack:** [Key technologies/libraries]

---
```

## Task Structure

```markdown
### Task N: [Component Name]

**Files:**
- Create: `exact/path/to/file.py`
- Modify: `exact/path/to/existing.py:123-145`
- Test: `tests/exact/path/to/test.py`

**Step 1: Write the failing test**

[Complete test code]

**Step 2: Run test to verify it fails**

Run: `pytest tests/path/test.py::test_name -v`
Expected: FAIL with "function not defined"

**Step 3: Write minimal implementation**

[Complete implementation code]

**Step 4: Run test to verify it passes**

Run: `pytest tests/path/test.py::test_name -v`
Expected: PASS

**Step 5: Commit**

```bash
git add tests/path/test.py src/path/file.py
git commit -m "feat: add specific feature"
```
```

## Requirements

- **Exact file paths** always
- **Complete code** in plan (not "add validation")
- **Exact commands** with expected output
- **DRY, YAGNI, TDD**, frequent commits

## Execution Handoff

After saving the plan, offer execution choice:

**"Plan saved to `<path>`. Two options:**

**1. Subagent-Driven (this session)** — Fresh subagent per task + two-stage review. Use `/subagent-driven-development`.

**2. Batch Execution (this session)** — Execute tasks in batches of 3 with review checkpoints. Use `/pdd batch`.

**Which approach?"**

## Integration

- **`/co-design`** — Use for pre-planning when requirements are vague (gather → refine → validate)
- **EnterPlanMode** — Use for initial exploration before writing the plan
- **`/pdd batch`** — Executes the plan this skill creates
- **`/subagent-driven-development`** — Alternative: subagent per task with reviews
- **`/test-driven-development`** — Each task follows TDD

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
