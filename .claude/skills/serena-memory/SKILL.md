---
name: serena-memory
description: "Manage Serena memories with auto-sync to Vector Memory. CRUD operations."
model: haiku
effort: auto
argument-hint: "[list|read|sync|update] [name]"
allowed-tools: "mcp__serena__*, mcp__vector-memory__*"
tier: tool
tools_used: [mcp__serena, mcp__vector-memory]
rules_consulted: [memory-rules, entity-page-schema, serena-delegation]
produces: [memory-write]
---

# Serena Memory Manager

Manage Serena memory with automatic synchronization to Vector Memory.

**Architecture:**
- **Serena** = source of truth (project-specific: structure, patterns, onboarding)
- **Vector Memory** = semantic index (auto-synced on changes)

## Actions

### 1. List available memories
Always call `mcp__serena__list_memories` first to see the list.

### 2. Read memory
If the user specified a particular memory or the topic is relevant to one:
- `mcp__serena__read_memory` with the file name

### 3. Update memory (with sync)
If information is outdated or needs additions:
1. `mcp__serena__edit_memory` for partial edits
2. **Sync:** `mcp__vector-memory__vm_search` by tag `serena:<name>` → `vm_update` with new content

### 4. Create new memory (with sync)
For new important project information:
1. `mcp__serena__write_memory` with a meaningful name
2. **Sync:** `mcp__vector-memory__vm_store` with:
   - `memory_type`: fact/pattern/procedure/lesson
   - `tags`: ["serena:<memory-name>", ...other relevant]

### 5. Delete memory (with sync)
- `mcp__serena__delete_memory` (only on explicit user request)
- **Sync:** `vm_search` by tag → `vm_delete`

---

## Automatic Actions

### During project work
If discovered during work:
- New important files/directories → update `project-structure`
- New decisions/architectural choices → create corresponding memory
- Outdated information → suggest update

### Syncing project-structure
Periodically check relevance via:
1. `mcp__serena__list_dir` with recursive=true
2. Compare with `project-structure` memory
3. Propose updates

---

## Memory Format

Use Markdown with clear structure:
```markdown
# Topic Name

**Date:** YYYY-MM-DD
**Status:** current/needs update

## Main Information
...

## Details
...

## Notes
...
```

---

## Entity page validation

Files matching `entity-*.md` in `.serena/memories/` follow a stricter schema defined in [`.claude/rules/entity-page-schema.md`](../../../.claude/rules/entity-page-schema.md). This skill MUST validate those files at write-time and reject invalid content with a structured error. Plain memories (no `entity-` prefix) are unaffected by this section.

### When validation triggers

Validation runs whenever this skill writes or edits a file in `.serena/memories/` whose basename matches the regex `^entity-[a-z0-9][a-z0-9-]*[a-z0-9]\.md$`. It runs for both `mcp__serena__write_memory` (create) and `mcp__serena__edit_memory` (modify).

For non-entity files, skip validation entirely — no inspection, no diagnostic.

### What to check

**1. Filename slug** — the `<slug>` portion is lowercase kebab-case matching `^[a-z0-9][a-z0-9-]*[a-z0-9]$`. Reject uppercase, underscores, leading/trailing hyphens.

**2. Frontmatter keys** — parse YAML frontmatter; require exactly these keys (order-independent):
- `type` — MUST be one of: `tool | concept | decision | person | feature | project | dataset`
- `aliases` — MUST be an array (MAY be empty: `[]`)
- `updated` — MUST be a valid ISO date `YYYY-MM-DD`
- `sources` — MUST be an array (MAY be empty: `[]`)
- `schema_version` — OPTIONAL; if present, MUST be an integer. If missing, treat as `1`

Reject missing required keys, unknown keys (warn only), or invalid values.

**3. Required sections** — the body MUST contain all five level-2 sections in this exact order:
1. `## Current state`
2. `## Relations`
3. `## Decisions`
4. `## Open questions`
5. `## Sources`

Empty sections are allowed (placeholder `*None yet.*` or `*(none)*`). Missing headers fail validation.

**4. `updated` auto-refresh** — on write, set `updated:` to today's date automatically. Do not require callers to set it manually.

### How to report errors

On validation failure, emit a structured error containing:

1. **One-line summary:** `Entity page validation failed: <N> issue(s) in <filepath>`
2. **Issue list:** for each problem, one line in the format:
   - `[missing-key] frontmatter.aliases — required array (MAY be empty: [])`
   - `[invalid-type] frontmatter.type = "Tool" — must be lowercase, one of: tool|concept|decision|person|feature|project|dataset`
   - `[missing-section] ## Decisions — required level-2 header, in order after ## Relations`
   - `[invalid-slug] entity-Gemini.md — slug must be lowercase kebab-case`
3. **Auto-fix suggestion:** a diff-style block showing the minimal patch to bring the file into compliance. Example:
   ```diff
   --- current
   +++ fixed
   @@ frontmatter @@
    type: tool
   +aliases: []
    updated: 2026-04-17
   @@ body @@
   +
   +## Decisions
   +
   +*None yet.*
   +
   ```
4. **Rule link:** `See .claude/rules/entity-page-schema.md for the full schema.`

Do NOT write the file. Do NOT partially apply the fix. Hand the error back to the caller (agent or user) to decide.

### `--force` bypass

If the caller passes `--force`, bypass validation and write the file anyway. On force-bypass:

1. Emit a WARN: `Entity page written with --force; schema violations bypassed`
2. List the bypassed issues (same format as above, but labeled `BYPASSED` instead of `ERROR`)
3. Append an invisible audit breadcrumb: add a line `<!-- entity-force-bypass: YYYY-MM-DD -->` at the end of the frontmatter block, so `/memory-health` audit can surface pages written under force

Force is an escape hatch for intentional partial writes during authoring. It MUST NOT become the default path.

### Manual verification cases

After adjusting this skill, verify three scenarios by hand:

1. **Valid entity page passes:** write a file with all required keys, all 5 sections, valid slug → skill accepts
2. **Missing `type` key fails with fix suggestion:** write a file without `type` → skill rejects with error listing the missing key and a diff adding `type: tool` (pick the most plausible type from context)
3. **`--force` bypasses validation:** write the same invalid file with `--force` → skill writes it, emits WARN, adds the bypass breadcrumb in frontmatter

Track failures in follow-up issues; do not silently relax the checks.

---

## Example Commands

```
/serena-memory list              - show all memories
/serena-memory read <name>       - read a specific one
/serena-memory sync              - sync project-structure
/serena-memory update <name>     - update a memory
```

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
