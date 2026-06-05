# statusline-tee.sh — the live-data bridge

Claude Code passes the live status-line payload (context %, official cost, native
5h/7d rate limits, model, project, transcript path) **only on stdin** to the status-line
command, and persists none of it. An external app therefore cannot read those values
directly. The tee wrapper is the bridge.

## What it does
`tee/statusline-tee.sh`:
1. reads the full stdin JSON,
2. writes it atomically (`tmp` + `mv`) to `~/.claude/.statusline-state/<session_id>.json`,
3. TTL-prunes state files older than 7 days,
4. pipes the **same** stdin into the unchanged `~/.claude/statusline-command.sh`.

Your 656-line `statusline-command.sh` is never edited — the tee only wraps it.

## Why a wrapper (not editing statusline-command.sh)
Keeps the working status line byte-for-byte intact (zero regression risk) while still
capturing live data. The wrapper is the single additive change, declared in
`settings.json`.

## Active-session detection
Each Claude Code session writes its own `<session_id>.json`, refreshed on every render.
The app treats the **newest mtime** file as the active session (debounced, with a freshness
threshold). No window-focus / Accessibility permissions required.

## Install
Copy to `~/.claude/statusline-tee.sh` and set `settings.json` →
`statusLine.command` to `/bin/bash ~/.claude/statusline-tee.sh`. (Handled by `scripts/install.sh`.)
