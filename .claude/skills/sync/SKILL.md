---
name: sync
description: "Sync project with toolkit — update all installed components (skills, agents, rules, memories, MCP servers) to latest versions. Use when user says '/sync', 'update from toolkit', 'pull toolkit', 'sync skills'. Only updates what's already in the project — never adds new components."
user_invocable: true
argument-hint: "[--dry-run]"
allowed-tools: "Bash, Read, Grep, Glob"
tier: tool
tools_used: [Bash, Read, Grep, Glob]
rules_consulted: []
produces: [code-edit]
---

# /sync — Toolkit Sync

Update all project components to their latest toolkit versions: skills, agents, rules, Serena memories, MCP server configs.

**Principle:** sync only what's already installed — never add new components.

## Input

`$ARGUMENTS`:
- Empty → sync everything
- `--dry-run` → show what would change, don't apply

## Pipeline

### Step 1 — Resolve toolkit path

```bash
TOOLKIT=$(jq -r '.source' .claude/toolkit.json 2>/dev/null)
TOOLKIT="${TOOLKIT/#\~/$HOME}"
```

If `.claude/toolkit.json` doesn't exist → error: "Run `toolkit setup` first."

**Auto-discovery fallback:** if `$TOOLKIT/toolkit` doesn't exist at the configured path, search common locations before failing:

```bash
if [ ! -f "$TOOLKIT/toolkit" ]; then
  for candidate in "$HOME/claude_toolkit" "$HOME/RnD/claude_toolkit" "$HOME/dev/claude_toolkit"; do
    if [ -f "$candidate/toolkit" ]; then
      TOOLKIT="$candidate"
      # Fix toolkit.json so future runs don't need to auto-discover
      rel="${TOOLKIT/#$HOME/\~}"
      jq --arg src "$rel" '.source = $src' .claude/toolkit.json > .claude/toolkit.json.tmp \
        && mv .claude/toolkit.json.tmp .claude/toolkit.json
      echo "  ⚠ toolkit.json source corrected: $rel"
      break
    fi
  done
fi

[ -f "$TOOLKIT/toolkit" ] || { echo "Error: toolkit not found at $TOOLKIT. Run \`toolkit setup\` first." >&2; exit 1; }
```

After auto-discovery, report the correction to the user ("toolkit.json source corrected") so they're aware the config was stale.

### Step 2 — Sync skills, agents, rules (via CLI)

```bash
$TOOLKIT/toolkit sync
```

This handles:
- Skills registered in `.claude/toolkit.json` → compared by hash, updated if toolkit is newer
- Agents (`agents: ["*"]`) → all copied from toolkit
- Rules (`rules: ["*"]`) → all copied from toolkit
- `project.md` files inside skills → preserved (project-specific)

Capture output for the final report.

### Step 3 — Sync Serena memories

Compare `.serena/memories/` between project and toolkit. Update only files that **already exist** in the project.

```bash
# For each memory file in the project's .serena/memories/
for file in $(find .serena/memories/ -name '*.md' -type f 2>/dev/null); do
  # Skip per-project user data — never copy or overwrite these
  case "$file" in
    *pending-notes*) continue ;;
  esac
  toolkit_file="$TOOLKIT/$file"
  if [ -f "$toolkit_file" ]; then
    if ! diff -q "$file" "$toolkit_file" >/dev/null 2>&1; then
      # Toolkit version is different → update
      cp "$toolkit_file" "$file"
      echo "  updated: $file"
    fi
  fi
done
```

Track updated count for report.

**Skip if** `.serena/memories/` doesn't exist in the project.

### Excluded: `pending-notes*`

`.serena/memories/pending-notes.md` and `.serena/memories/pending-notes-archive/**` are **per-project user data**. They accumulate cross-session context specific to the project (written by `/actualize` and `/reflect`, read by `/resume`).

**Toolkit operations MUST NEVER** copy, overwrite, or remove these files:

- `/sync` must exclude them (pattern: `pending-notes*`) — handled by the `case` guard above
- Toolkit setup must not create them (they are created lazily on first write)
- Skill deployment must not touch them

If the sync command uses rsync or similar: include `--exclude='pending-notes*'` (and ensure it also excludes the archive subdirectory via `--exclude='pending-notes-archive/'` or equivalent).

### Step 4 — MCP server configs (handled by `toolkit sync`)

MCP configs are **auto-regenerated** by `toolkit sync` in Step 2 — there is no separate manual action here. For each server present in `.mcp.json` that has a matching `mcp-configs/<server>.json.tmpl`, the CLI re-renders the template (injecting project-specific values via placeholders like `{{project_path}}`, `{{project_name}}`, `{{home}}`, `{{kg_name}}`, `{{toolkit_path}}`) and overwrites that server's entry **only if it differs** from the current config. Updated servers are reported as `mcp:<name> — updated`; unchanged ones as `mcp:<name> — up to date`.

This is why template fixes propagate on the next sync — e.g. a corrected `MEMORY_FILE_PATH` is repointed to its absolute path automatically.

**Caveats:**
- Manual hand-edits to a server's config that are **not** expressible through template placeholders will be overwritten on sync.
- `toolkit sync` repoints paths but does **not** migrate the data behind them (e.g. an existing KG graph file at the old path) — migrate such data manually **before** syncing.
- The running MCP server reads `.mcp.json` only at session start — restart the session for changes to take effect.

**Read-only preflight:** `$TOOLKIT/toolkit sync --check` scans `.mcp.json` for known config footguns (e.g. a relative `MEMORY_FILE_PATH`, which resolves against CWD and collapses every project onto one shared graph file) and exits non-zero if any are found — without mutating anything. Run it before `/sync` when in doubt.

### Step 5 — Report

Parse the output from `toolkit sync`. It now includes two sections:

**Section 1 — Sync results** (skills updated, unchanged, conflicts):
```
## Sync Report

| Component | Updated | Up to date | Details |
|-----------|---------|------------|---------|
| Skills    | 3       | 12         | actualize, research, commit updated |
| Agents    | 1       | 10         | code-reviewer updated |
| Rules     | 0       | 11         | all current |
| Memories  | 2       | 8          | skills/actualize, project/architecture updated |
| MCP servers | 1       | 7          | memory — repointed to absolute path |
```

**Section 2 — Available skills** (new in toolkit, not in this project):

The `toolkit sync` output now includes a table of skills available in the toolkit but not installed in this project. Present this table to the user:

```
## Available Skills (not installed)

| Skill | Category | Description |
|-------|----------|-------------|
| pdd | own | Plan-Driven Development — step-by-step with dual verification |
| brainstorming | own | Structured ideation using Sequential Thinking |
| ... | ... | ... |

To install: tell me which skills you'd like, and I'll add them to toolkit.json and re-sync.
```

**If the user asks to install a skill:**
1. Read `.claude/toolkit.json`
2. Add the skill ref (e.g., `"own/pdd"`) to the `skills` array
3. Write back toolkit.json
4. Run `$TOOLKIT/toolkit sync` again
5. Report the newly installed skill(s)

**Important:** When adding skills, use the exact `category/name` ref shown in the sync output.

### Dry-run mode

If `--dry-run`:
1. Run `$TOOLKIT/toolkit status` (shows skill/agent/rule status without applying)
2. Diff Serena memories (show which would change)
3. Run `$TOOLKIT/toolkit sync --check` (read-only — flags known MCP config footguns)
4. Report what WOULD be updated, without changing anything

Note: `toolkit status` and `sync --check` do not preview the full MCP template re-render — only `toolkit sync` (without `--check`) computes and applies MCP diffs.

## Auto-installation

This skill must be present in every project that uses the toolkit. To ensure this:

1. **toolkit.json** must include `"global/sync"` in the skills array
2. **toolkit setup** installs it automatically with the project
3. **toolkit sync** keeps it up to date (it syncs itself)

## Notes

- Available skills are shown after every sync — no need to visit the toolkit repo to discover new skills
- Skill dependencies (`requires` in frontmatter) are resolved automatically — installing a skill also installs its deps
- To resolve conflicts (local changes vs toolkit) → use `toolkit diff <name>` and `toolkit reset <name>`
- MCP configs ARE auto-regenerated from templates on sync; project-specific paths are injected via placeholders ({{project_path}}, {{home}}, {{kg_name}}, etc.), so standard paths are preserved — but manual hand-edits outside the template will be overwritten. `toolkit sync --check` is a read-only preflight for known MCP footguns.
- Serena memories are only updated if they already exist in the project — no new memories added
