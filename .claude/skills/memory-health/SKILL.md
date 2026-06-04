---
name: memory-health
description: "Diagnose and repair memory systems — VM tag sprawl, KG duplicates, Serena staleness, cross-system drift. Use when checking memory health, after /actualize, when user says 'memory health', 'check memories', 'memory audit', 'fix KG', 'clean up memory'. Not for storing memories (use memory-saver agent) or reading memories (use vm_search/serena)."
user_invocable: true
argument-hint: "[--fix] [--kg-only] [--vm-only] [--serena-only] [--entity-only] [--migrate-entities [--force] [--classify-only]]"
tier: workflow
tools_used: [Read, Write, Edit, Bash, Task, AskUserQuestion, mcp__memory, mcp__serena, mcp__vector-memory]
rules_consulted: [memory-rules, entity-page-schema, serena-delegation, phase-orchestration, graceful-degradation, no-placeholders-in-prompts]
produces: [memory-write]
---

# Memory Health

Diagnose and optionally repair all four memory systems. Produces a report card and, with `--fix`, applies safe repairs with user confirmation.

**Systems checked:** Vector Memory (VM), Knowledge Graph (KG), Serena, MEMORY.md, Entity Graph (narrative `entity-*.md` pages — see `.claude/rules/entity-page-schema.md`)

**Modes:**
- Default: diagnostic only (read-only, safe to run anytime)
- `--fix`: diagnose then repair (asks confirmation before each repair action)
- `--kg-only` / `--vm-only` / `--serena-only` / `--entity-only`: scope to one system
- `--migrate-entities`: one-time per-project classifier that promotes legacy Serena memories to the entity-page schema (see § "Mode: `--migrate-entities`" below)

**Phases:** [1. Collect](#phase-1--collect) → [2. Diagnose](#phase-2--diagnose) → [3. Report](#phase-3--report) → [4. Repair](#phase-4--repair-fix-only) (if `--fix`)

---

## Phase 1 — Collect

Gather raw data from all systems in parallel. Delegate to sub-agents to preserve main context.

Launch **simultaneously** (one message, multiple tool calls):

### 1a. VM diagnostics → sub-agent

```
Task(
  subagent_type="general-purpose",
  description="VM: collect diagnostics",
  prompt="""Using Vector Memory MCP (mcp__vector-memory__*), collect ALL of the following:

1. get_memory_stats — full stats
2. get_tag_frequencies — all tags with counts
3. get_canonical_tags — canonical tag list
4. tag_normalize_preview with threshold=0.85 — find similar tags
5. clear_old_memories with days_old=60 — stale candidates (NOTE: no dry_run param, tool deletes live but is safe with high days_old)
6. list_recent_memories with limit=10 — recent activity
7. search_memories with query="instinct", tags=["instinct"], top_k=50 — instinct inventory

Return ALL raw results, no summarization."""
)
```

### 1b. KG diagnostics → sub-agent

```
Task(
  subagent_type="general-purpose",
  description="KG: collect diagnostics",
  prompt="""Using Knowledge Graph MCP (mcp__memory__*):

1. read_graph — full graph state
2. Count entities by type, noting casing conflicts (e.g. "Component" vs "component")
3. Find duplicate entities: same concept, different names (prefix variants like "groq-module/X" vs "groq/X", or "X skill" vs "skill/X")
4. Find orphan entities with no relations
5. Find relation type casing conflicts (e.g. "uses" vs "USES")
6. Count total entities and relations

Return structured analysis:
- entity_type_conflicts: [{type1, type2, count1, count2}]
- duplicate_entities: [{name1, name2, reason}]
- orphan_entities: [{name, type}]
- relation_type_conflicts: [{type1, type2, count1, count2}]
- totals: {entities, relations, unique_types, unique_relation_types}"""
)
```

### 1c. Serena diagnostics → sub-agent

```
Task(
  subagent_type="general-purpose",
  description="Serena: collect diagnostics",
  prompt="""Using Serena MCP (mcp__serena__*):

1. list_memories — get all memory names
2. For each memory: read_memory and note:
   - Last meaningful content date (if mentioned)
   - Whether it references files/paths that might not exist
   - Content length (short/medium/long)
   - Whether content looks outdated (references old patterns, removed tools, etc.)
3. Check if any memories reference each other or overlap significantly

Return structured analysis:
- memories: [{name, content_summary (1 line), length, potential_issues}]
- overlaps: [{memory1, memory2, overlap_description}]
- total_count: N"""
)
```

### 1d. MEMORY.md check (inline, no sub-agent)

Read `MEMORY.md` from the auto-memory path. Check:
- Number of entries (warn if > 150 lines — truncation risk at 200)
- Any broken links to memory files
- Duplicate entries

### 1e. Entity pages → sub-agent

Skip if `.serena/memories/` absent or contains no `entity-*.md` files.

```
Task(
  subagent_type="general-purpose",
  description="Entity graph: collect diagnostics",
  prompt="""Read .claude/rules/entity-page-schema.md for the schema contract.

1. List all .serena/memories/entity-*.md files
2. For each: parse frontmatter (type, aliases, updated, sources, schema_version),
   extract backlinks (regex `\[\[entity-[a-z0-9-]+\]\]`), extract section headers
3. Build link graph: {page: [targets_it_links_to]}
4. Grep ../research/**/Report.md for `[[entity-*]]` references (incoming-from-reports)
5. For each page, compute `## Current state` section text (for similarity checks in Phase 2)

Return structured data:
- pages: [{filename, slug, type, aliases, updated, sources, schema_version,
          sections_present, sections_missing, links_out, current_state_text}]
- link_graph: {page: [target_pages_linked]}
- report_backlinks: {page: [report_paths_referencing_it]}
- total_count: N"""
)
```

Defer semantic similarity (for duplicate detection in Phase 2) to VM:

```
mcp__vector-memory__vm_search(query=<current_state_text>, filter={tags: ["entity-page"]}, top_k=3)
```

Use VM similarity scores in Phase 2's duplicate check.

---

## Phase 2 — Diagnose

Analyze collected data. Apply these diagnostic rules:

### VM Diagnostics

| Check | Condition | Severity |
|-------|-----------|----------|
| **Tag sprawl** | unique_tags / total_memories > 0.7 | WARN |
| **Tag sprawl (critical)** | unique_tags > 100 | ERROR |
| **Stale memories** | clear_old_memories found candidates | INFO |
| **Normalize candidates** | tag_normalize_preview found merges | WARN |
| **Low-access memories** | memories with access_count=0 and age > 14 days | INFO |
| **Category imbalance** | >80% in one category | WARN |
| **DB size** | > 50 MB | WARN |
| **DB size (critical)** | > 200 MB | ERROR |

### KG Diagnostics

| Check | Condition | Severity |
|-------|-----------|----------|
| **Type casing conflicts** | same type, different case | ERROR |
| **Duplicate entities** | same concept, different names | ERROR |
| **Orphan entities** | no incoming or outgoing relations | WARN |
| **Relation casing conflicts** | same relation, different case | ERROR |
| **Graph bloat** | > 500 entities | WARN |
| **Graph bloat (critical)** | > 1000 entities | ERROR |
| **Naming inconsistency** | multiple prefix conventions | WARN |

### Serena Diagnostics

| Check | Condition | Severity |
|-------|-----------|----------|
| **Stale memory** | references removed files/tools | WARN |
| **Overlap** | two memories cover same topic significantly | INFO |
| **Missing coverage** | key project areas have no memory | INFO |

### MEMORY.md Diagnostics

| Check | Condition | Severity |
|-------|-----------|----------|
| **Near truncation** | > 150 lines | WARN |
| **Broken links** | file referenced doesn't exist | ERROR |
| **Duplicates** | same file referenced twice | WARN |

### Entity Graph Diagnostics

| Check | Condition | Severity |
|-------|-----------|----------|
| **Broken backlink** | `[[entity-X]]` marker where target file missing | ERROR |
| **Schema violation** | missing required frontmatter key or section | ERROR |
| **Invalid type** | `type` not in {tool\|concept\|decision\|person\|feature\|project\|dataset} | ERROR |
| **Invalid date** | `updated` not a valid ISO date | ERROR |
| **Future schema_version** | `schema_version > latest_known` | WARN |
| **Orphan page** | 0 incoming backlinks (from other entity pages OR research reports) | WARN |
| **Stale page** | `today - updated` > per-type threshold (see schema rule) | WARN |
| **Duplicate candidates** | VM cosine similarity ≥ 0.85 between `## Current state` of two pages | WARN |
| **Force-bypass breadcrumb** | `<!-- entity-force-bypass: ... -->` found in frontmatter | INFO |

**Stale thresholds** (from `.claude/rules/entity-page-schema.md`):
- tool: 90 days · dataset: 180d · feature: 180d · concept: 365d · person: 365d · project: 365d · decision: 730d

**Duplicate detection:** for each entity page, use `vm_search` on its `## Current state` section text (with tag filter `entity-page`). If top result (excluding self) has similarity ≥ 0.85, flag as candidate duplicate — WARN only, never auto-merge.

### Memory Rules Drift Diagnostics

KG naming convention is defined once in `~/RnD/claude_toolkit/agents/memory-saver.md` (single source of truth). Project-level `.claude/rules/memory-rules.md` should only point to it, not replicate canonical lists. Drift between the two = a future cleanup burden.

If `.claude/scripts/check-memory-rules-drift.sh` exists in the project, run it as part of Phase 1 collection:

```bash
bash .claude/scripts/check-memory-rules-drift.sh 2>&1
```

Capture the output and apply these checks:

| Check | Condition | Severity |
|-------|-----------|----------|
| **Missing toolkit pointer** | project rule lacks reference to `claude_toolkit/agents/memory-saver.md` | WARN |
| **Toolkit anchor missing** | `KG Naming Conventions (MANDATORY)` not found in toolkit memory-saver agent | ERROR |
| **Canonical list duplication** | project rule has 3+ canonical entity-types or relation-types on a single line | WARN |

Skip if the script is absent — that means the project hasn't opted into this guardrail yet, not a failure.

### Tier Validator (skill ↔ rule frontmatter drift)

Per `openspec/changes/skill-tier-architecture/specs/tier-validator/spec.md`, invoke
the tier-validator if it exists in the toolkit:

```bash
TOOLKIT=$(jq -r '.source' .claude/toolkit.json 2>/dev/null)
TOOLKIT="${TOOLKIT/#\~/$HOME}"
VALIDATOR="$TOOLKIT/scripts/tier-validator.py"

if [[ -f "$VALIDATOR" ]]; then
  uv run "$VALIDATOR" "$PWD" --json 2>/dev/null
fi
```

Parse the JSON output (`summary.errors`, `summary.warnings`, `findings[]`):

| Signal | Severity in report |
|---|---|
| `summary.errors > 0` | 🔴 ERROR — declarative drift in skill/rule frontmatter |
| `summary.warnings > 0` only | 🟡 WARN — orphan rules or shadow patterns |
| `summary.errors == 0 && summary.warnings == 0` | 🟢 OK |
| validator script missing | skip — not installed |
| validator returns exit 3 | 🟡 WARN — internal validator failure |

Surface in Phase 3 report under a "Tier Validator" subsection with: counts, top-3 finding codes, plus a "run `uv run $VALIDATOR $PWD` for full report" pointer.

---

## Phase 3 — Report

Output a structured report card:

```
## Memory Health Report

### Summary
| System | Status | Issues |
|--------|--------|--------|
| Vector Memory | 🟢 OK / 🟡 WARN / 🔴 ERROR | brief |
| Knowledge Graph | 🟢 / 🟡 / 🔴 | brief |
| Serena | 🟢 / 🟡 / 🔴 | brief |
| MEMORY.md | 🟢 / 🟡 / 🔴 | brief |
| Entity Graph | 🟢 / 🟡 / 🔴 | brief |

### Detailed Findings

#### Vector Memory (N memories, M tags, X MB)
- [SEVERITY] Finding description
- ...

#### Knowledge Graph (N entities, M relations)
- [SEVERITY] Finding description
- ...

#### Serena (N memories)
- [SEVERITY] Finding description
- ...

#### Entity Graph (N pages)
- [SEVERITY] Finding description (e.g., `ERROR: broken backlink [[entity-missing]] in entity-gemini.md:23`)
- ...

#### MEMORY.md (N lines, M entries)
- [SEVERITY] Finding description
- ...

#### Tier Validator (N skills, M rules scanned)
- [SEVERITY] Top finding 1 (e.g., `ERROR UNDECLARED_DEPENDENCY: skills/own/foo missing memory-rules`)
- [SEVERITY] Top finding 2
- [SEVERITY] Top finding 3
- (full report: `uv run <toolkit>/scripts/tier-validator.py $PWD`)

### Recommended Actions
1. [action] — fixes [finding]
2. ...
```

**If no `--fix` flag:** stop here. Show report and suggest `Run /memory-health --fix to apply repairs`.

---

## Phase 4 — Repair (`--fix` only)

Apply repairs in order of safety. **Always ask confirmation before each category of repair.**

### 4a. VM Tag Normalization

If `tag_normalize_preview` found merges:

1. Create snapshot first: `snapshot_create(description="pre-health-fix")`
2. Show user the planned merges
3. On confirmation: `tag_normalize_apply(preview_id=..., snapshot_id=...)`
4. Report result

### 4b. VM Stale Cleanup

If stale candidates found:

1. Show the list with content previews
2. On confirmation: `delete_by_memory_id` for each
3. Report: "Deleted N stale memories"

### 4c. KG Deduplication

For each set of duplicate entities:

1. **Choose canonical name** — prefer shorter, consistently-cased name with namespace prefix (e.g., `groq/tts` over `groq-module/groq_tts`)
2. Show planned merges to user
3. On confirmation, for each duplicate pair:
   - `open_nodes` on both entities to get full data
   - `delete_entities` the non-canonical one
   - If relations from deleted entity don't exist on canonical: recreate them via `create_relations`
4. Report: "Merged N duplicate entity pairs"

### 4d. KG Casing Normalization

For relation type conflicts (e.g., `uses` vs `USES`):

1. Choose canonical casing — prefer `UPPER_SNAKE_CASE` for relation types
2. Show planned changes
3. On confirmation: delete relations with wrong casing, recreate with correct casing
4. Report: "Normalized N relation types"

For entity type conflicts: these are harder to fix (entity types are implicit). Note them in the report for manual review.

### 4e. KG Orphan Cleanup

1. Show orphan entities
2. On confirmation: `delete_entities` for orphans that aren't meaningful standalone
3. Report: "Deleted N orphan entities"

### 4g. Entity Graph Repairs

Safe repairs only. NEVER auto-merges duplicates, NEVER auto-resolves contradictions, NEVER rewrites existing content in `## Current state` sections.

| Repair | Action | Safe? |
|--------|--------|-------|
| **Missing backlink** — a research report references `[[entity-X]]` but the `## Sources` of `entity-X.md` omits the report | Append report to `sources:` frontmatter array and to `## Sources` section | Yes |
| **Frontmatter key normalization** — keys present but out-of-order or with wrong casing | Rewrite frontmatter in schema-standard order, preserve values | Yes |
| **Missing placeholder section** — section header present but body empty | Insert `*None yet.*` placeholder | Yes |
| **Update `schema_version`** — page missing the field | Add `schema_version: 1` to frontmatter | Yes |
| **Force-bypass breadcrumb cleanup** — page no longer violates schema | Remove `<!-- entity-force-bypass: ... -->` comment | Yes |

**NEVER auto-fix:**
- Broken `[[entity-X]]` backlinks (the target is missing — adding a stub page without content is worse)
- Duplicate candidates (semantic merge requires human judgment)
- Stale pages (staleness is a signal to investigate, not to mass-touch `updated:`)
- Invalid `type` values (ambiguous — user must decide the right classification)

For each proposed repair, prompt for confirmation (default Y for batch accept): `Apply N safe entity-graph repairs? [Y/n/review]`. Review mode shows each diff before applying.

### 4f. Serena Memory Refresh

For stale memories:

1. Show which memories reference removed/changed files
2. On confirmation: delegate to sub-agent to rewrite the memory with current state

### Repair Summary

After all repairs:

```
## Repair Summary
| Action | Result |
|--------|--------|
| VM tag normalization | Merged N tag groups |
| VM stale cleanup | Deleted N memories |
| KG dedup | Merged N entity pairs |
| KG casing | Normalized N relation types |
| KG orphans | Deleted N orphan entities |
| Serena refresh | Updated N memories |
| Entity graph repairs | N backlinks added, M frontmatter normalized, K placeholders added |

Snapshot ID: [id] (use snapshot_restore to rollback VM changes)
```

---

## Phase 5 — Pending-notes archive

Archive old entries from `.serena/memories/pending-notes.md` to keep the file fast for `/resume`. User-confirmed. OR-triggered: age-based OR count-based.

### Inputs
- `.serena/memories/pending-notes.md` (skip this phase silently if missing)

### Procedure

**1. Read and parse pending-notes.md.**

Extract all entries via regex: `^### (\d{4}-\d{2}-\d{2}) \[track: ([a-z0-9-]+)\]`.
Capture: date, track slug, position in file, writer marker (if present).

**2. Compute archive candidates (OR-logic — BOTH conditions evaluated independently):**

   - **Age-based:** all entries where `(today - entry_date) > 180 days`
   - **Count-based:** if total entry count > 100 → the oldest `(N - 100)` entries (so file shrinks back to 100)

   Union of both sets = archive candidates.

**3. If zero candidates: skip silently** (do not emit any output for this phase in the health report).

**4. Else: prompt user.**

   Show summary:
   ```
   📚 Pending-notes archive check
     • X entries older than 180 days
     • Y entries beyond 100-entry limit
     • Z total candidates (deduplicated)
   Archive to .serena/memories/pending-notes-archive/YYYY-QN.md? (y/n):
   ```

   Default on Enter: `n`.

**5. On "y":**

   a. Create `.serena/memories/pending-notes-archive/` directory if missing.
   b. Group candidates by (year, quarter) using their date:
      - Q1 = Jan-Mar, Q2 = Apr-Jun, Q3 = Jul-Sep, Q4 = Oct-Dec
   c. For each (year, quarter) group:
      - Target file: `.serena/memories/pending-notes-archive/YYYY-QN.md`
      - If file does not exist: create with header `# Pending Notes Archive — YYYY QN\n\n`
      - **Append entries to the bottom** of the archive file (append-at-bottom for archive, unlike prepend-only for main pending-notes.md)
   d. Remove archived entries from `pending-notes.md` (preserve file header + any non-archived entries in original order).
   e. Report:
      ```
      ✓ Archived Z entries to N archive file(s):
        - .serena/memories/pending-notes-archive/2025-Q4.md (X entries)
        - .serena/memories/pending-notes-archive/2026-Q1.md (Y entries)
      ```

**6. On "n":** log `archive deferred — Z candidates remain` in the phase output. Do not modify any file.

### Error handling

- If archive directory cannot be created (permission, disk) → WARN, skip archive, continue /memory-health.
- If writing to an archive file fails mid-batch → STOP, do NOT remove from main (avoid data loss), emit WARN.
- If parsing any entry fails → skip that entry, include in WARN count.

### Why OR-logic, not AND

The threshold was designed with two independent pathologies in mind:
- A light user may have only 5 entries but all very old — age trigger alone catches this.
- A heavy user may have 150 entries all within 30 days — count trigger alone catches this.
Using AND would mean neither pathology is resolved automatically. OR-logic addresses both.

---

## Mode: `--migrate-entities` (one-time per project)

Classifies existing `.serena/memories/*.md` and promotes entity-like ones to the schema defined in `.claude/rules/entity-page-schema.md`. Runs **outside** the regular 4-phase audit flow — it is a standalone pipeline triggered by the `--migrate-entities` flag.

**Idempotency contract:** writes a marker `.serena/.entity-migration-done` on successful completion. Re-invocations with the marker present report "migration already complete" and exit unless `--force` is passed. With `--force`, the marker is overwritten and files are reclassified (skips files already matching `entity-*.md` schema — nothing to re-migrate there).

**Modes within migration:**
- `--migrate-entities` — full pipeline: classify, confirm, apply, mark
- `--migrate-entities --classify-only` — dry-run: classify and dump proposals to stdout, do NOT apply, do NOT write marker
- `--migrate-entities --force` — re-run even if marker exists

### Migration Pipeline

#### M1 — Inventory

```
find .serena/memories -type f -name '*.md' ! -name 'entity-*.md'
```

Walk subdirectories. Skip files already matching `entity-*.md` at any depth — they're already in the schema.

#### M2 — Project-doc exclusion filter

Two-layer exclusion: **directory-based** (strict) and **filename-based** (strict). Matches at either layer → classified as `project-doc`, no LLM call.

**Directory-based exclusions** (strict `project-doc`):
- `project/*` — project-level config, state, operational docs
- `infra/*` — infrastructure docs (health checks, registries, observability)
- `config/*`, `ops/*`, `docs/*` (when present) — same rationale

**Directory-based defaults** (pass to LLM, but bias toward `project-doc`):
- `skills/*` — skill-implementation docs; SKILL.md is the source of truth. Default classification `project-doc`. LLM may reclassify to `entity` only if the file contains significant cross-session narrative (decisions, evolutions, relations), not just a description of what the skill does. User can override in confirmation step.

**Directory-based entity-eligible** (pass to LLM normally):
- `agents/*`, `mcp-servers/*`, root-level files — typically external tools, core concepts, or ungrouped memories.

**Filename-based exclusions** (strict `project-doc`, basename match, case-insensitive):
- `project-*` · `onboarding*` · `conventions*` · `structure*` · `style-*` · `how-*-works*`

A file matches `project-doc` if it hits ANY exclusion rule. LLM classifier runs only on remaining files.

#### M3 — LLM classifier (sub-agent)

For each non-excluded file, delegate classification to a sub-agent:

```
Task(
  subagent_type="general-purpose",
  description="Classify serena memory: <filepath>",
  prompt="""
  Read .serena/memories/<filepath>.
  Classify as one of:
  - entity — narrative about a named tool/concept/decision/person/feature/project/dataset
    that accumulates cross-session knowledge worth compounding
  - project-doc — operational/architectural docs (structure, conventions, how-things-work)
  - stale — clearly outdated, references removed code/tools, or superseded

  IMPORTANT — bias rules:
  - Files under skills/ default to `project-doc` unless the content is substantially more
    than a "what this skill does" description (must include decisions, evolution, or
    cross-entity relations). The canonical skill description is in skills/own/<name>/SKILL.md
    — don't duplicate it as an entity page.
  - Files under agents/ or mcp-servers/ are usually `entity` unless the file is a setup
    guide rather than a narrative about the tool itself.

  For `entity`: output slug (BARE, no type suffix — `gemini` NOT `gemini-tool`, `research`
  NOT `research-skill`), type (tool|concept|decision|person|feature|project|dataset),
  aliases ([]), rationale (1 sentence).

  For `stale`: output reason (1 sentence).

  Return JSON: {classification, slug?, type?, aliases?, rationale?, reason?}.
  """
)
```

Aggregate classifications into a proposal list.

#### M4 — Batched interactive confirmation

Present proposals in batches of 10 (configurable via `--batch-size=N`). For each file in the batch, show:

```
[3/24] .serena/memories/gemini-notes.md → entity-gemini.md
  type: tool
  aliases: [gemini-api, google-gemini]
  rationale: Narrative about Google's LLM tool used in research pipeline
  action: promote to entity-page schema

[A]ccept  [R]eject  [E]dit  [S]kip this batch  [Q]uit
```

User choices:
- **Accept** — proceeds to M5 for this file
- **Reject** — keeps original file unchanged, marks as reviewed
- **Edit** — prompts for slug/type/aliases overrides
- **Skip batch** — pauses; on resume starts at next unreviewed file
- **Quit** — writes checkpoint to marker (partial progress), exits

Stale-candidate proposals get `[D]elete  [K]eep  [S]kip batch  [Q]uit` with explicit delete requiring typed confirmation.

**Resume support:** the marker file stores `{started_at, batch_index, decisions: {file: action}}`. On resume, skip files with existing decisions, continue from `batch_index`.

#### M5 — Schema reshape for accepted entities

For each accepted `entity` classification:

1. Read original file content
2. Construct frontmatter per schema (type, aliases, updated=today, sources=[], schema_version=1)
3. Best-effort section mapping:
   - Existing `# <Title>` → `# <Name>` (use slug-derived name)
   - Put majority of narrative content under `## Current state` (prefix with today's date)
   - Extract any existing "decisions" / "questions" mentions into their sections if obvious; else `*None yet.*` placeholder
   - Empty `## Relations` and `## Open questions` with `*None yet.*`
   - Build `## Sources` from URLs/paths found in original content, or `*None yet.*`
4. Delegate write to `serena-memory` skill (schema validation runs automatically)
5. Ask user: "Delete original file `<old-filename>`?" (default Y) — if yes, `mcp__serena__delete_memory`

#### M6 — Stale deletion

For each accepted `stale` classification:
- Show file content preview (first 30 lines)
- Explicit confirmation: user types `DELETE` to proceed
- Delete via `mcp__serena__delete_memory`
- Log reason in marker summary

#### M7 — Marker write

On completion, write `.serena/.entity-migration-done`:

```yaml
---
completed_at: 2026-04-17T14:23:00Z
started_at: 2026-04-17T14:18:00Z
counts:
  inventoried: 24
  excluded_project_docs: 8
  classified_entity: 10
  classified_project_doc: 3
  classified_stale: 3
promoted: 9
kept_as_project_doc: 3
deleted_stale: 2
rejected: 1
schema_version: 1
---

# Entity Migration Log

- entity-gemini.md (from gemini-notes.md) — accepted, original deleted
- entity-toolkit.md (from toolkit-overview.md) — accepted, original kept
- ... (per-file log)
```

On re-run with marker present + no `--force`: print "Migration already complete (2026-04-17). Use --force to re-run." and exit 0.

### `--classify-only` mode

Skip M4-M7; after M3, dump the proposal list to stdout as JSON + human-readable summary. Useful for planning a migration without committing to it:

```
$ /memory-health --migrate-entities --classify-only

== Entity Migration Classification (dry-run) ==

24 files inventoried
8 excluded as project-docs (pattern match)
Remaining 16 classified by LLM:
  10 entity candidates
  3 additional project-docs
  3 stale candidates

== Entity candidates ==
[1] gemini-notes.md → entity-gemini.md (type: tool)
    Aliases: [gemini-api, google-gemini]
    Rationale: Narrative about Google's LLM tool
...

No changes applied. Run without --classify-only to migrate.
```

---

## Integration with /actualize

When called from `/actualize` (Phase 2.5), run in **diagnostic-only mode** (no `--fix`). Include findings in the actualize summary table:

| Phase | Status | Details |
|-------|--------|---------|
| Memory health | 🟢/🟡/🔴 | N issues (M errors, K warnings) — run `/memory-health --fix` to repair |

If any ERROR-level findings: suggest running `/memory-health --fix` after actualize completes.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
