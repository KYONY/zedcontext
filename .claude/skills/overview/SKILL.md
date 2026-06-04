---
name: overview
description: "Project snapshot - git status, research docs, skills, memories in one view."
model: haiku
effort: low
allowed-tools: "Read, Glob, Grep, Bash, mcp__serena__*, mcp__vector-memory__*"
tier: tool
tools_used: [Read, Glob, Grep, Bash, mcp__serena, mcp__vector-memory]
rules_consulted: [memory-rules]
produces: [none]
---

# Overview — Project Snapshot

Full project state at a glance.

## Steps

### Step 1 — Collect data (in parallel)

Run **in a single message** as many parallel requests as possible:

**Git block (Bash):**
- `git branch --show-current`
- `git log --oneline -10`
- `git status --short`
- `git shortlog -sn --all`

**Structure block:**
- `mcp__serena__list_dir(".", recursive=false)` — top-level folders
- `ls .claude/skills/` — list of skills

**Memory block:**
- `mcp__serena__list_memories()` — serena memories
- `vm_stats()` — vector memory statistics

### Step 2 — Counts

Based on the collected data, count:
- Number of research folders (those containing `*Report.md` or `*.md` reports)
- Number of skills (folders in `.claude/skills/`)
- Number of serena memories
- Number of vector memories
- Number of contributors

### Step 3 — Output format

Show the result in a structured format:

```markdown
# Project Overview — [date]

## Statistics
| Metric | Value |
|--------|-------|
| Branch | [branch] |
| Research | [N] |
| Skills | [N] |
| Serena memories | [N] |
| Vector memories | [N] |
| Contributors | [N] |
| Last commit | [hash + message] |

## Research
| Folder | Main file | Modified |
|--------|-----------|----------|
| [folder] | [Report.md] | [date] |
| ... | ... | ... |

## Skills
| Skill | Description |
|-------|-------------|
| /research | Research Pipeline |
| /commit | Smart Commit |
| ... | ... |

## Serena Memories
[List of names, 3-4 per line]

## Current State
- **Uncommitted changes:** [yes/no — details]
- **Untracked files:** [list if any]
```

## Notes

- Do not modify any files — this is a read-only operation
- For large projects, limit the research list to the 20 most recent
- If a data block is unavailable — skip with a "N/A" note

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
