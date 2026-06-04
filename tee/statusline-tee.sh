#!/bin/bash
# statusline-tee.sh — thin wrapper around the existing statusline-command.sh.
#
# Captures the live statusLine JSON that Claude Code passes on stdin into a
# per-session state file, then pipes the SAME stdin into the unchanged
# statusline-command.sh. This is the only additive change outside the app;
# statusline-command.sh itself is never modified.
#
# Install: in ~/.claude/settings.json set
#   "statusLine": { "type": "command", "command": "/bin/bash ~/.claude/statusline-tee.sh", "padding": 0 }
# and copy this file to ~/.claude/statusline-tee.sh.

set -o pipefail

in=$(cat)

STATE_DIR="$HOME/.claude/.statusline-state"
mkdir -p "$STATE_DIR"

# session_id keys the per-session state file. Fall back to "unknown".
sid=$(printf '%s' "$in" | jq -r '.session_id // "unknown"' 2>/dev/null)
[ -z "$sid" ] && sid="unknown"

# Atomic write: write to a temp file then rename (atomic on APFS) so the app
# never reads a half-written JSON.
tmp="$STATE_DIR/.${sid}.json.tmp.$$"
printf '%s' "$in" > "$tmp" && mv -f "$tmp" "$STATE_DIR/${sid}.json"

# TTL prune: drop state files not touched in 7 days (prevents unbounded growth).
find "$STATE_DIR" -maxdepth 1 -name '*.json' -mtime +7 -delete 2>/dev/null

# Hand the original stdin to the real, unmodified status line.
printf '%s' "$in" | /bin/bash "$HOME/.claude/statusline-command.sh"
