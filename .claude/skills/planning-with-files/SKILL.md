---
name: planning-with-files
description: Use for complex multi-step tasks (5+ tool calls) that need persistent context. Creates 3 planning files as working memory on disk. Especially useful for long sessions, context recovery after /compact, and preventing goal drift.
effort: medium
tier: discipline
tools_used: [Read, Edit, Write, Bash]
rules_consulted: []
produces: [code-edit]
---

# Planning with Files

## Overview

Filesystem as persistent disk, context window as volatile RAM. Three markdown files maintain working memory across context resets and long sessions.

**Core principle:** After many tool calls, original goals fade. Persistent files keep objectives fresh.

**Based on:** Manus AI context engineering pattern.

## When to Use

- Complex multi-step projects (5+ tool calls)
- Research or exploration tasks
- Work requiring context persistence across /compact
- Projects needing systematic error tracking
- Ad-hoc tasks that don't fit `/research` pipeline

**Don't use when:**
- Task is simple (< 5 steps)
- `/research` pipeline already covers the workflow
- Task completes in one session without context pressure

## The Three Files

Create in project root or task-specific folder:

### 1. `task_plan.md` — Phases & Progress

Goal, current phase, task checkboxes, decisions log, errors encountered.
See template: `templates/task_plan.md`

### 2. `findings.md` — Research & Discoveries

Requirements, research findings, technical decisions, resources.
See template: `templates/findings.md`

### 3. `progress.md` — Session Logs

Chronological record: actions taken, files modified, test results, error log.
See template: `templates/progress.md`

## Key Rules

### 2-Action Rule

**After every 2 search/read/browse operations, MUST update `findings.md`.**

This prevents information loss during context resets. Don't accumulate — write immediately.

### 3-Strike Error Protocol

1. Log error in `task_plan.md` and `progress.md`
2. Document root cause and resolution
3. Never attempt the same action 3 times without changing approach

### 5-Question Reboot Check

Before stopping, after /compact, or when feeling lost:

| Question | Source |
|----------|--------|
| Where am I? (current phase) | `task_plan.md` |
| Where am I going? (remaining) | `task_plan.md` |
| What's the goal? | `task_plan.md` |
| What have I learned? | `findings.md` |
| What have I done? | `progress.md` |

### One Phase, One Commit

Complete a phase → commit → checkpoint for recovery.

## Workflow

### Step 1: Initialize

Create all three files from templates. Fill in goal, phases, initial requirements.

### Step 2: Break Into Phases

Organize into 3-7 phases in `task_plan.md`. Add status tracking (pending → in_progress → complete).

### Step 3: Work and Update

- After research → update `findings.md` (2-Action Rule)
- After decisions → update `findings.md`
- After phase completion → update `task_plan.md` + `progress.md`
- After errors → log in both `task_plan.md` and `progress.md`

### Step 4: Reread Before Major Decisions

**Always reread `task_plan.md` before major decisions.** Prevents scope creep.

### Step 5: Verify Completion

All phases show "complete". Use `/verification-before-completion`.

## Integration with Existing Skills

- **`/research`** — Has its own 7-phase structure. Use planning-with-files for non-research tasks.
- **`/writing-plans` + `/pdd batch`** — For code implementation. Planning-with-files is for broader tasks.
- **`/pre-compact`** — Saves context before /compact. Planning files provide additional persistence.
- **TaskCreate/TaskUpdate** — Use alongside for tracking individual steps.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
