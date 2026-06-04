---
name: permissions
description: "Audit and manage Claude Code permissions — view current allow/deny rules, find gaps, add entries to settings.local.json. Use when permission prompts interrupt workflow or when setting up a new project."
effort: low
user_invocable: true
argument-hint: "[audit]"
version: 1.0.0
tier: tool
tools_used: [Read, Write, Edit, AskUserQuestion]
rules_consulted: []
produces: [code-edit]
---

# /permissions — Permission Manager

Analyzes current permission rules in `.claude/settings.local.json`, cross-references with available MCP servers from `.mcp.json`, identifies gaps, and lets the user interactively add new allow/deny rules.

**Announce at start:** "Auditing project permissions..."

## Subcommands

```
/permissions          — full flow: audit + interactive add
/permissions audit    — read-only summary, no changes
```

Parse `$ARGUMENTS`: if starts with `audit` → AUDIT_ONLY mode (stop after Step 3).

---

## Step 1: Read State

Read in parallel:

1. `.claude/settings.local.json` — current permissions (may not exist)
2. `.mcp.json` — available MCP servers (may not exist)

Parse:
- `permissions.allow[]` and `permissions.deny[]` (default to empty arrays if missing)
- MCP server names from `mcpServers` keys in `.mcp.json`
- Preserve all non-permissions keys (e.g. `enableAllProjectMcpServers`) for write-back
- Detect wildcard entries: if `mcp__<server>__*` in allow → that server is fully covered

---

## Step 2: Gap Analysis

### 2a. Native tools

Check which of these are NOT in `allow[]`:
- Read group: `Read`, `Glob`, `Grep`
- Write group: `Edit`, `Write`
- Web group: `WebFetch`, `WebSearch`

### 2b. Bash command groups

Check which of these groups have NO entries in `allow[]`:
- Shell reads: `Bash(ls *)`, `Bash(cat *)`, `Bash(head *)`, `Bash(tail *)`, `Bash(wc *)`, `Bash(find *)`, `Bash(which *)`, `Bash(pwd)`
- Git reads: `Bash(git status)`, `Bash(git status *)`, `Bash(git log *)`, `Bash(git diff *)`, `Bash(git branch)`, `Bash(git branch *)`, `Bash(git show *)`, `Bash(git remote *)`
- Git writes: `Bash(git add *)`, `Bash(git commit *)`
- Build & test: `Bash(npm run *)`, `Bash(npm test *)`, `Bash(npx *)`, `Bash(uv run *)`, `Bash(pytest *)`, `Bash(make *)`

A group has a gap if ANY of its entries are missing from `allow[]`.

### 2c. MCP tools

For each server in `.mcp.json`, look up the **MCP Tool Catalog** (see below).

- If server is in the catalog → compare catalog tools against `allow[]`, compute missing (split by read/write)
- If server is NOT in catalog → check if `mcp__<server>__*` wildcard exists; if not, it's a gap
- If wildcard `mcp__<server>__*` exists → skip, fully covered

### 2d. Deny gaps

Check which deny groups have NO entries in `deny[]`:
- Destructive: `Bash(rm *)`, `Bash(rmdir *)`, `Bash(kill *)`, `Bash(pkill *)`
- Git push & force: `Bash(git push *)`, `Bash(git reset *)`, `Bash(git rebase *)`, `Bash(git clean *)`
- Sensitive files: `Read(./.env)`, `Read(./.env.*)`, `Read(./secrets/**)`, `Read(./**/credentials*)`
- Network: `Bash(curl *)`, `Bash(wget *)`

---

## Step 3: Display Summary

Show a formatted summary:

```
## Permissions Audit

### Current Allow Rules (N total)

| Category            | Count | Details                        |
|---------------------|-------|--------------------------------|
| Native tools        | N     | Read, Glob, ...                |
| Bash commands       | N     | git status, ls, ...            |
| serena              | N/M   | N of M tools                   |
| vector-memory       | N/M   | ...                            |
| (other servers)     | ...   | ...                            |

### Current Deny Rules (N total)
(list or "None")

### Gaps — Available but NOT Allowed

| Category                | Missing                            |
|-------------------------|------------------------------------|
| Native (write)          | Edit, Write                        |
| serena (write)          | replace_symbol_body, ...           |
| vector-memory (read)    | vm_search, vm_get, ...             |
| Bash (build & test)     | npm run, uv run, ...              |

### Suggested Deny Rules (not yet denied)
| Category            | Rules                              |
|---------------------|------------------------------------|
| Destructive         | rm, kill, pkill                    |
| Git push & force    | push, reset, rebase                |
```

- If **no gaps** → print "All available tools are already covered. No changes needed." → **stop**
- If **AUDIT_ONLY** mode → **stop** after summary

---

## Step 4: Interactive Selection

Build AskUserQuestion dynamically. **Only include options where gaps exist.** Max 4 options per question — if more categories have gaps, split across multiple AskUserQuestion calls.

### Q1 — Allow rules (multiSelect)

```
question: "Select permission groups to ADD to allow list:"
header: "Allow"
multiSelect: true
```

Build options from these categories (skip if no gap):

| Label | Description | Condition |
|-------|-------------|-----------|
| Native read tools | Read, Glob, Grep | any missing |
| Native write tools | Edit, Write | any missing |
| Web access | WebFetch, WebSearch | any missing |
| Shell read commands | ls, cat, head, tail, wc, find, which, pwd | any missing |
| Git read commands | git status, log, diff, branch, show, remote | any missing |
| Git write commands | git add, git commit | any missing |
| Build & test | npm run, uv run, pytest, make, npx | any missing |
| `<server>` — read tools | N tools: tool1, tool2, ... | MCP gap |
| `<server>` — write tools | N tools: tool1, tool2, ... | MCP gap |
| `<server>` — all (wildcard) | mcp__server__* | unknown server |

If more than 4 options → use multiple AskUserQuestion calls (first for native+bash, then for MCP servers).

### Q2 — Deny rules (multiSelect)

Only if there are deny gaps:

```
question: "Select rules to DENY (block even if requested):"
header: "Deny"
multiSelect: true
```

Options (skip if already denied):

| Label | Description |
|-------|-------------|
| Destructive commands | rm, rmdir, kill, pkill |
| Git push & force ops | git push, reset, rebase, clean |
| Sensitive file access | .env, secrets/, credentials |
| Network requests | curl, wget |

If user selects nothing in either question → "No changes made." → stop.

---

## Step 5: Apply Changes

### 5a. Expand selections

Map each selected label to permission strings using the reference tables below.

### 5b. Merge

1. Read current `settings.local.json` (or start with `{}`)
2. Preserve all non-permissions keys
3. Add new entries to `permissions.allow[]`
4. Add new entries to `permissions.deny[]` (create if needed)
5. **Deduplicate** — skip entries that already exist
6. **Sort** each array: native tools first → `Bash(...)` → `mcp__...` (alphabetical within each group)

### 5c. Write

Write `settings.local.json` using `Write` tool with 2-space indent JSON.
If `deny[]` would be empty → omit the `deny` key entirely.

### 5d. Summary

```
## Permissions Updated

Added N allow rules:
- <group1> (N rules)
- <group2> (N rules)

Added N deny rules:
- <group1> (N rules)

Total: N allow / N deny rules
```

---

## MCP Tool Catalog

Tools are prefixed with `mcp__<server>__` in permission strings.

### serena

| Category | Tools |
|----------|-------|
| read | `list_dir`, `find_file`, `search_for_pattern`, `get_symbols_overview`, `find_symbol`, `find_referencing_symbols`, `list_memories`, `read_memory`, `check_onboarding_performed`, `initial_instructions` |
| write | `replace_symbol_body`, `insert_after_symbol`, `insert_before_symbol`, `rename_symbol`, `write_memory`, `edit_memory`, `delete_memory`, `rename_memory` |

### vector-memory

| Category | Tools |
|----------|-------|
| read | `vm_search`, `vm_get`, `vm_list`, `vm_stats` |
| write | `vm_store`, `vm_update`, `vm_delete`, `vm_reflect_complete`, `vm_reflect_candidates`, `vm_clear`, `vm_set_project` |

### memory (knowledge graph)

| Category | Tools |
|----------|-------|
| read | `read_graph`, `search_nodes`, `open_nodes` |
| write | `create_entities`, `create_relations`, `add_observations`, `delete_entities`, `delete_observations`, `delete_relations` |

### sequential-thinking

| Category | Tools |
|----------|-------|
| all | `sequentialthinking` |

### gemini

| Category | Tools |
|----------|-------|
| all | `gemini`, `gemini_search`, `gemini_analyze` |

**Unknown servers** (not in catalog): offer wildcard `mcp__<server>__*`.

---

## Edge Cases

| Situation | Behavior |
|-----------|----------|
| `settings.local.json` not found | Create new file with selected permissions |
| `.mcp.json` not found | Skip MCP section, only show native + bash |
| No gaps at all | Show audit, print "All covered", stop |
| Wildcard covers server | Show as "covered (wildcard)", skip from gaps |
| User selects nothing | "No changes made", stop |
| Other keys in settings.local.json | Preserve them during write-back |

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md.
> If found, read and apply those instructions — they may extend, modify, or override the defaults above.
