---
name: reflect
description: "Capture mid-pipeline corrections and adjustments from the current conversation. Extracts what was corrected, why, and how — saves to corrections journal (.claude/corrections/) and Vector Memory. Use whenever the user asks to reflect on corrections, save adjustments, capture what we changed, or says 'зроби рефлексію' / 'reflect on what we did'. Also use when the user says 'reflect' at any point during a pipeline."
effort: auto
model: sonnet
user_invocable: true
argument-hint: "[topic or context hint]"
tier: workflow
tools_used: [Read, Write, Edit, Bash, mcp__vector-memory]
rules_consulted: [memory-rules]
produces: [memory-write]
---

# /reflect — Capture Mid-Pipeline Corrections

Extract corrections and adjustments from the current conversation and persist them for future learning.

## Why this matters

When working through a pipeline (PDD, implement, etc.), corrections happen naturally — the user overrides a decision, the AI proposes a better approach, or both converge on a compromise. These step-level adjustments are valuable but ephemeral: by session end, they've dissolved into the conversation. `/reflect` captures them while they're fresh, so `/actualize` can later convert the best ones into durable instincts.

## Input

`$ARGUMENTS` — optional topic hint or context (e.g., "pdd auth refactor", "implement phase 2"). If omitted, infer from conversation context.

## Steps

### 1. Determine scan range

Identify the conversation range to analyze:
- If a previous `/reflect` was called this session → scan from that point forward
- Otherwise → scan from the session start

### 2. Extract corrections

Scan the conversation for moments where the approach changed. Look for these signals:

| Signal | Category | Example |
|--------|----------|---------|
| User says "no", "not that", "change this", overrides a proposal | `override` | "Don't use mocks here" |
| User suggests alternative, AI agrees or adapts | `direction-change` | "Let's use Sonnet instead of Opus for this" |
| Initial proposal was refined with user input | `refinement` | "Add error handling to that function" |
| Neither the user's nor AI's original idea won — merged into a middle ground | `consensus` | "Keep the structure but change the format" |

For each correction found, formulate a structured entry (in English):

```
## N. {short title}
- **Context:** what was happening at the time
- **Original:** what was done or proposed initially
- **Corrected:** what we actually did and why
- **Hint:** WHEN {trigger situation} → THEN {correct action}
```

The **Hint** field is deliberately close to the instinct format (`WHEN → THEN`). This makes it easy for `/actualize` Phase 3c to pick up corrections and evaluate them as instinct candidates. Write hints that are general enough to apply beyond this specific situation — not "WHEN working on auth refactor" but "WHEN choosing test strategy for code with external dependencies".

### 3. Generate session key

Format: `{YYYY-MM-DD}-{topic-slug}`

- Date: today's date
- Slug: 2-4 word kebab-case summary auto-derived from the conversation topic
- If a file with the same key already exists, append corrections to it (don't overwrite)
- Examples: `2026-04-03-reflect-skill-design`, `2026-04-03-pdd-auth-refactor`

### 4. Save to corrections journal

Write to `.claude/corrections/{session-key}.md`:

```markdown
# Corrections — {session-key}
Date: {YYYY-MM-DD}
Pipeline: {pipeline or context description}

## 1. {short title}
- **Context:** ...
- **Original:** ...
- **Corrected:** ...
- **Hint:** WHEN ... → THEN ...

## 2. ...
```

Create `.claude/corrections/` directory if it doesn't exist.

### 5. Save to Vector Memory

For each correction, store a separate Vector Memory entry:

```
vm_store(
  content: "{short title}. Context: {context}. Original: {original}. Corrected: {corrected}. Hint: {hint}",
  memory_type: "lesson",
  tags: ["correction", "{pipeline}", "{category}", "session:{session-key}"],
  source: "reflect"
)
```

Where:
- `{pipeline}` — the pipeline or skill being used (e.g., "pdd", "implement", "co-design")
- `{category}` — one of: `override`, `direction-change`, `refinement`, `consensus`

### 6. Carry-forward prompt (interactive, optional)

For each captured correction, ask the user whether to carry it forward to the cross-session backlog (`pending-notes.md`). This is what `/resume` reads in future sessions.

**1. For each correction captured in this run:**

   - Print a 1-line summary: `{WHEN trigger} → {THEN action}`
   - Ask: `Carry forward to pending-notes? (y/n): `
   - Default on Enter without input: `n` (no)

**2. Non-interactive context** (no TTY, CI, background automation):

   - Detect via: `[ -t 0 ]` fails, or env var `CI=true`, or similar signal
   - Default to "no" for ALL corrections
   - Emit single WARN to stderr: `reflect: non-interactive context — skipping carry-forward prompts`
   - Proceed to step 7 (report)

**3. On "y" response, write the carry-forward entry:**

   a. **Infer track-slug** (same 4-step precedence as `/actualize`):
      - Read `.claude/dev.json` → `active_task.description` → slugify first 3-5 words
      - Else: git branch → strip prefixes (`feat/`, `wip/`, `fix/`, `chore/`) → slugify
      - Else: if `.claude/osdd/session.md` with `status: in-progress` → `feature:` field → slugify
      - Fallback: `manual-<today-ISO>`

   b. **Read** `.serena/memories/pending-notes.md` via raw `Read` tool; create file with header if missing (same lazy-creation pattern as `/actualize` — see `skills/own/resume/references/pending-notes-schema.md` for the header block).

   c. **Prepend** a new entry (immediately after the file header block, before any existing entries):

      ```markdown
      ### <today-ISO> [track: <slug>] <!-- by: reflect -->

      **Pending:** <WHEN trigger from correction>

      **Next:** <THEN action from correction>
      ```

      - Omit `Did:` — reflect captures triggers, not action-logs.
      - Writer marker `<!-- by: reflect -->` MUST be on the same line as `### <date> [track: ...]`.
      - Omit `Pending:` or `Next:` if the correction doesn't have that side (but at least one body field required).

   d. **Write** file.

**4. Dedup note:** do NOT dedup with `/actualize` entries. By-reflect and by-actualize entries can coexist for the same date + track (different writer markers, different semantics).

**5. Multiple "y" responses:** each carry-forward becomes its own discrete entry (not a merged entry). They are prepended in reverse order (last confirmed ends up second-from-top, etc.) — this preserves insertion order visibility.

**6. Error handling:** if the write fails for any reason, emit a WARN to stderr but do NOT abort `/reflect`. The correction is still saved in the journal + VM.

**Reference:** see `skills/own/resume/references/pending-notes-schema.md` for schema.

### 7. Report

Output a brief summary to the user:

```
Captured N corrections → .claude/corrections/{session-key}.md + Vector Memory
- {title 1} (category)
- {title 2} (category)
- ...
```

No detailed review needed — the user trusts the extraction. Keep the summary to 3-5 lines.

## Integration with /actualize

`/actualize` Phase 3c (Instinct Extraction) should check `.claude/corrections/` for recent entries. The **Hint** fields are pre-formatted as `WHEN → THEN` candidates, reducing extraction effort. `/actualize` evaluates them like any other instinct candidate: Save, Improve, Absorb, or Drop.

## Error handling

- **Vector Memory unavailable:** Save to journal file only, note in output that VM was skipped
- **No corrections found:** Tell the user "No corrections detected in the scanned range. If I missed something, point me to it and I'll capture it manually."
- **Conversation too short:** If fewer than 5 exchanges in scan range, note this and still attempt extraction

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
