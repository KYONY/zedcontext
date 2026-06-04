---
name: resume
description: Fast session-continuity brief — reads pending-notes + recent VM episodes + entity open-questions to show "where to continue". Use when returning to a cold track after a break. Not for current-state snapshot (use /overview).
allowed-tools: Read, Bash, Grep, mcp__vector-memory__search_memories
argument-hint: <optional-topic-query> | --all | --fast | --raw
effort: low
tier: tool
tools_used: [Read, Bash, Grep, mcp__vector-memory]
rules_consulted: [memory-rules, entity-page-schema, graceful-degradation]
produces: [none]
---

# /resume — Session continuity brief

## Purpose

`/resume` is a forward-looking aggregation layer that answers the question "where was I and what do I do next?" after a break. It reads from three sources — pending-notes, recent VM episodes, and entity open-questions — and synthesises them into a single actionable brief. Unlike `/overview` (which describes current project state), `/resume` focuses on continuity: surfacing the last open track and the most immediate next step.

## Invocation surface

| Command | Behavior |
|---------|----------|
| `/resume` | Top-5 most recent tracks (grouped by slug) + VM episodes + entity open-questions |
| `/resume <query>` | Fuzzy-filter; ranked: exact slug > slug-prefix > slug-substring > content-substring; min 3 chars; top-5 |
| `/resume --all` | Ignore 30-day window; show full history |
| `/resume --fast` | Skip VM source |
| `/resume --raw` | Dump pending-notes.md for manual inspection |

## Read algorithm (≤3 tool calls)

1. **Parse args** — Examine the invocation for a query string and flags (`--all`, `--fast`, `--raw`). If a query string is present and its length is less than 3 characters, immediately stop and respond: "Query too short (min 3 chars). Try /resume --all or broader term."

2. **Call 1 — pending-notes.md:**
   - Use the Read tool on `.serena/memories/pending-notes.md`.
   - If the file does not exist, jump to the bootstrap-empty path (see Graceful degradation — "pending-notes.md missing").
   - The Read tool is filesystem-level and does not require Serena MCP to be available; use it even when Serena MCP is unreachable.
   - If `--raw` flag is set: stop here and dump the raw file contents. Do not proceed to Calls 2–3.
   - If the file is empty: mark pending-notes as empty and proceed but skip Call 2.

3. **Call 2 — VM episodes** (SKIP if `--fast` flag is set, or if pending-notes was empty):
   - Call `mcp__vector-memory__search_memories` with `query="session-context"` and `limit=5`.
   - Filter results client-side: keep only entries whose timestamp falls within the last 30 days (or ignore the window if `--all` is set).
   - From the filtered set, keep top 3 by recency.

4. **Call 3 — Entity open-questions:**
   - Run: `find .serena/memories -name 'entity-*.md' -type f -mtime -30` (omit the `-mtime -30` constraint if `--all` is set).
   - If no files match: skip this section silently.
   - For each matched file, extract the `## Open questions` section body with:
     `awk '/^## Open questions/{flag=1; next} /^## /{flag=0} flag' <file>`
   - Pair each extracted line item with its source entity filename for display.

5. **Compose output** using the fixed template defined in the Output template section. Omit any section that has no content entirely — do not emit an empty header.

6. **Query filtering** (if a query string was provided and length ≥ 3): apply fuzzy-match ranking (see Fuzzy-match ranking section) to pending-notes entries before composing output. Show only matched entries, top 5.

## Output template

```
📝 Pending notes — <N> tracks, <window> window

▸ <track-slug-1>     <date>
  Next: <next-step or "(no next step recorded)">

▸ <track-slug-2>     <date>
  ...

🧠 Recent episodes (VM, <window>, top-3):
  • <date>: <episode summary>
  ...

❓ Open questions (entity pages, 30d):
  • [[entity-X]]: <question text>
  ...

💡 Continue with: /resume <suggested-slug>
```

Sections with no content MUST be omitted entirely — do not emit empty headers. The "Continue with" hint defaults to the top-ranked track from pending-notes.

## Graceful degradation

| Situation | Behavior |
|-----------|----------|
| `pending-notes.md` missing | Show: "No pending notes yet. Run `/actualize` at session end to start accumulating." Still attempt VM + entity scans if possible. |
| Serena MCP unreachable | Fallback: raw `Read` tool on `.serena/memories/pending-notes.md` (filesystem access, no MCP required). |
| No `entity-*.md` files exist | Silently skip the Open questions section. |
| `.serena/` not initialized | Show bootstrap message. Proceed with VM-only mode if possible. |
| VM search fails or unreachable | Skip VM section. Append one line: `(VM skipped: <error-summary>)`. |
| All 3 sources empty | Show: "No session context to resume. This is normal on a fresh project. After running `/actualize` or `/reflect` you'll have entries here." |

## Fuzzy-match ranking

When `/resume <query>` is invoked with query length ≥ 3 chars:

1. For each pending-notes entry, compute rank:
   - rank 0: track slug == query (exact, case-insensitive)
   - rank 1: track slug startswith query
   - rank 2: query appears as substring within track slug
   - rank 3: query appears as substring within entry content (Did/Pending/Next body)
   - no match: skip entry

2. Sort candidates by (rank ASC, date DESC).

3. Take top 5 matches. If zero matches: "No matches for '<query>'. Try /resume --all for full history or a broader term."

## References

- [`references/entry-schema.md`](references/entry-schema.md) — pending-notes entry format, field rules, writer marker convention
- [`references/pending-notes-schema.md`](references/pending-notes-schema.md) — overall pending-notes file structure and multi-track layout (**TBD** — file does not exist yet; will be created in a later step)
