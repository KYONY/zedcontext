# Pending-notes entry schema

Reference for the format of a single entry in `pending-notes.md`.

---

## Entry header regex

```
^### (\d{4}-\d{2}-\d{2}) \[track: ([a-z0-9-][a-z0-9-]*[a-z0-9])\]
```

- Group 1 — ISO date (YYYY-MM-DD, zero-padded)
- Group 2 — track slug (see slug rules below)

### Slug regex

```
^[a-z0-9][a-z0-9-]*[a-z0-9]$
```

Lowercase kebab-case. Must start and end with an alphanumeric character. No consecutive hyphens enforced by convention.

---

## Body fields

| Header | Required | Notes |
|--------|----------|-------|
| `**Did:**` | optional | Completed work since the previous entry |
| `**Pending:**` | optional | Work started but not finished |
| `**Next:**` | optional | Concrete next action(s) |

**At least one body field must be present.** Omit a header entirely when it has no content — do NOT leave empty placeholders.

Backlinks (`[[entity-X]]`, `[[research/Y]]`) are plaintext markers and may appear in any field. They are parsed by the scan step.

---

## Writer marker convention

The writer marker is placed on the same `###` line as the date and track slug, after the closing `]`, before the newline:

```
### 2026-04-23 [track: osdd] <!-- by: actualize -->
```

| Marker | Written by | Behaviour |
|--------|-----------|-----------|
| `<!-- by: actualize -->` | `/actualize` | Silent always-write; no user prompt |
| `<!-- by: reflect -->` | `/reflect` | Interactive carry-forward; user confirms |

---

## Date format

ISO YYYY-MM-DD, always zero-padded (e.g. `2026-04-03`, not `2026-4-3`).

---

## Example entry

```markdown
### 2026-04-23 [track: osdd] <!-- by: actualize -->

**Did:** Completed phase-1 problem analysis; archived session to `.claude/sessions/`.

**Pending:** Step 6 mirror sync — `SKILL.md` Quick Reference section still draft.

**Next:** Run `/osdd step 6` to finalise the mirror and open Step 7 verify phase. See [[entity-osdd]] for current state.
```
