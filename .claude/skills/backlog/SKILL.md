---
name: backlog
description: "Analyze project area, identify improvements/issues, create structured backlog document in .claude/docs/. Use when you need to audit code and plan what to improve."
user_invocable: true
argument-hint: "<topic or area to analyze>"
model: opus
effort: medium
tier: workflow
tools_used: [Read, Write, Bash, Glob, Grep, mcp__serena]
rules_consulted: [serena-delegation, phase-orchestration]
produces: [backlog-entry]
---

# /backlog — Backlog Document Creator

> v1.0.0 | Audit → Findings → Document

Analyzes a specific project area, identifies improvements, issues and technical debt, then creates a structured backlog document in `.claude/docs/`. The document serves as a living checklist — mark items `[x]` as you complete them.

**Announce at start:** "I'm using the backlog skill to analyze and create a backlog document."

## Input

```
/backlog <topic or area>          — analyze specific area
/backlog                          — will ask what to analyze
```

Parse `$ARGUMENTS`:
- If provided → use as topic/scope description
- If empty → AskUserQuestion: "What area should I analyze?" with 3-4 suggestions based on project structure

---

## Process

### Step 1: Determine Scope

1. Parse topic from arguments or ask the user
2. Collect context:
   ```bash
   git branch --show-current    # → branch name
   date +%Y-%m-%d               # → current date
   ```
3. Check if `.claude/docs/` exists, create if not
4. Check if a backlog for this topic already exists in `.claude/docs/`:
   - If exists → AskUserQuestion: "Backlog for this topic already exists: `<path>`. What to do?"
     - "Update existing" — read it, use as baseline for new analysis
     - "Create new one" — create with a different name (append date or suffix)
     - "Cancel"

### Step 2: Analyze

Investigate the codebase in the specified area. Use a combination of:
- **Serena** — `get_symbols_overview`, `find_symbol` with `depth=1`, `find_referencing_symbols`
- **Grep/Glob** — search for patterns, TODOs, FIXMEs, known anti-patterns
- **Read** — read key files to understand implementation details

Focus on finding:
- Bugs and logical errors
- Missing error handling at system boundaries
- Performance issues
- Security concerns
- Code duplication
- Missing tests for critical paths
- Incomplete implementations (TODOs, stubs)
- Architectural inconsistencies
- Outdated patterns or dependencies

**Important:** Be thorough but focused. Don't analyze the entire codebase — stay within the specified scope.

### Step 3: Discuss Findings

Before creating the document, present findings to the user:

```
Found N items in <scope>:

1. **<Finding title>** — <1-line description>
2. **<Finding title>** — <1-line description>
...

Anything to add, remove, or adjust before I create the document?
```

Wait for user feedback. Adjust findings list accordingly.

### Step 4: Create Document

Write the document to `.claude/docs/<topic-slug>.md`.

**Naming convention:** lowercase, hyphenated topic slug. Examples:
- `/backlog auth system` → `auth-system.md`
- `/backlog TTL cleanup` → `ttl-cleanup.md`
- `/backlog error handling in webhooks` → `webhook-error-handling.md`

### Step 5: Summary

Output:
```
Backlog created: .claude/docs/<name>.md
Branch: <branch>
Items: N findings

To work on items, you can:
- Execute directly — pick items and implement
- /writing-plans — create a detailed implementation plan
- /pdd batch — execute an existing plan
```

---

## Document Format

The format is **adaptive** — structure findings based on what makes sense for the context. But every document MUST include:

### Required Header

```markdown
# <Topic> — Backlog

**Date:** YYYY-MM-DD
**Branch:** `<branch-name>`
**Scope:** <what was analyzed, 1-2 sentences>
**Status:** Active

---
```

### Findings Section

Each finding is a top-level section with a checkbox. Structure within each finding is adaptive:

**Variant A: Improvement backlog** (most common)

```markdown
## Findings

### [ ] 1. <Finding title> (Score: X/5)

**Problem:** What's wrong or suboptimal
**Impact:** What happens if not fixed
**Solution:** Suggested approach

---
```

**Variant B: Strategy/analysis** (when findings are options to choose from)

```markdown
## Analysis

### Current State
<description of how things work now>

### Option 1: <approach>
<pros/cons>

### Option 2: <approach>
<pros/cons>

### Recommendation
<which option and why>

## TODO
- [ ] Step 1
- [ ] Step 2
```

**Variant C: Removal/migration plan** (when scope is removing or replacing something)

```markdown
## Scope
<what to remove/migrate>

## Files to Delete
- `path/to/file.ts`

## Files to Modify
- `path/to/file.ts` — <what to change>

## Steps
- [ ] Step 1
- [ ] Step 2

## Verification
- [ ] Build passes
- [ ] No remaining references
```

**Variant D: Problem/solution** (when scope is a specific issue)

```markdown
## Problem
<description>

## Root Cause
<analysis>

## Solution
<approach>

## Steps
- [ ] Step 1
- [ ] Step 2
```

### Optional: Scoring

Use scoring (X/5) only when there are multiple findings that benefit from prioritization. Base score on:
- **Impact** — how much does this affect the system
- **Effort** — how complex is the fix
- **Risk** — what happens if we don't fix it

### Optional: Notes Section

```markdown
## Notes
<additional context, links, references>
```

---

## Conventions

- **Language:** Match the project's primary language (Ukrainian for Ukrainian projects, English otherwise)
- **File location:** Always `.claude/docs/<name>.md`
- **Checkboxes:** `[ ]` for TODO, `[x]` for DONE — update as items are completed
- **No auto-execution:** This skill only creates the document. User decides next steps.
- **Branch context:** The analysis is done in the context of the current branch. Document records which branch it was created on.
- **Date:** Always include creation date for historical context

---

## Error Handling

| Situation | Behavior |
|-----------|----------|
| Topic too broad | Suggest narrowing scope, offer specific sub-areas |
| No issues found | Create minimal document noting the area was reviewed and is clean |
| Scope unclear | AskUserQuestion with specific options based on project structure |
| `.claude/docs/` doesn't exist | Create the directory |

---

## Integration

| Skill | Relationship |
|-------|-------------|
| `/writing-plans` | Backlog items can be expanded into detailed implementation plans |
| `/pdd batch` | Execute plans created from backlog items |
| `/dev` | Can reference backlog items as task intent |
| `/code-review` | Complementary — review focuses on diffs, backlog on broader improvements |
| `/check-scope` | Backlog identifies what TO do; check-scope ensures you don't do MORE |

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
