# Pending-notes file schema

This document describes the overall file format and multi-track layout of `pending-notes.md`. Writers (`/actualize`, `/reflect`) use it to ensure correct structure on every write; `/resume` uses it to parse and surface entries at session start.

## File header template

Every `pending-notes.md` begins with this exact header block:

```markdown
# Pending Notes

> Newest-first. Append via `/actualize` (always) or `/reflect` (carry-forward).
> Schema: prepend-only. Distinct from entity-*.md schema (which appends at bottom).
```

## Multi-entry layout

Entries are prepended — newest at top, immediately after the header block, before any existing entries. Chronological order is top-to-bottom descending (most recent first).

```markdown
# Pending Notes

> Newest-first. Append via `/actualize` (always) or `/reflect` (carry-forward).
> Schema: prepend-only. Distinct from entity-*.md schema (which appends at bottom).

<!-- by: actualize -->
## 2026-04-23 | [track: osdd]
**Pending:** Step 4 — write entry-schema.md.
**Next:** Run /reflect after step 4 completes.

<!-- by: reflect -->
## 2026-04-21 | [track: osdd]
**Did:** Steps 1-2 complete — SKILL.md and Quick Reference updated.
**Pending:** Step 3 — pending-notes-schema.md.

<!-- by: actualize -->
## 2026-04-19 | [track: research]
**Did:** Tavily deep-dive on SQLite-vec; pricing confirmed.
**Next:** Benchmark write throughput on M-series.
```

## Entry format

> See [`entry-schema.md`](entry-schema.md) for the full entry regex, field rules, writer markers, and examples.

Three critical facts for writers:

- Each entry MUST include `[track: <slug>]` in the heading and a writer marker (`<!-- by: actualize -->` or `<!-- by: reflect -->`) immediately before the heading.
- At least one body field is required: `**Did:**`, `**Pending:**`, or `**Next:**`.
- Prepend position: insert immediately after the file header block, before any existing entries.

## Lifecycle

- **Creation:** file is created LAZILY on first write by `/actualize` or `/reflect`. Neither toolkit setup nor `/sync` creates this file.
- **Location:** `.serena/memories/pending-notes.md` (git-tracked per-project, user data).
- **Ordering:** prepend-only, newest-first — never reorder or delete existing entries.
- **Archive:** when `/memory-health` detects entries older than 180 days OR more than 100 total entries, the user is prompted to archive old entries to `.serena/memories/pending-notes-archive/YYYY-QN.md`.

## NOT toolkit-synced

`pending-notes.md` and `pending-notes-archive/` are per-project user data. They are NEVER copied or overwritten by toolkit operations (`/sync`, toolkit setup, or skill deployment). The `/sync` skill's exclusion list must include `pending-notes*`.

## Distinct from entity-page schema

Entity pages (`entity-*.md`) use an **append-at-bottom, dated-paragraphs-in-`## Current state`** schema where automation only ever adds content at the end. `pending-notes.md` uses **prepend-only, newest-first discrete entries** where each write inserts at the top. These are DELIBERATELY different conventions and must not be conflated.
