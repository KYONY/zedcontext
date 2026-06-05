# Install

## Requirements
- macOS 13+
- Swift toolchain (Command Line Tools is enough — no full Xcode needed)
- [Zed](https://zed.dev) with the Claude Agent Panel (claude-acp) — that's the data source.

## One command
```bash
bash scripts/install.sh
```
This:
1. Builds `ZedContext.app` (release) into `dist/` and copies it to `/Applications`
   (falls back to `~/Applications` if `/Applications` isn't writable).
2. Installs + loads the LaunchAgent (`~/Library/LaunchAgents/com.zedcontext.app.plist`)
   so ZedContext starts at login.
3. Installs `~/.claude/statusline-tee.sh` (only relevant for the optional rate-limit
   feature below).

After it's running, use a Claude thread in Zed's Agent Panel and the gauge in the
menu bar will start tracking that thread's context window. Open the dropdown for the
full breakdown, and use **Show context in menu bar** to add the `context% · model · $`
text next to the gauge.

## Optional — Claude 5h / 7d rate limits
These limits are only delivered on the Claude Code CLI status-line stdin (Zed threads
don't fire it). To surface them in the dropdown, point the CLI status line at the tee
wrapper in `~/.claude/settings.json`:
```json
"statusLine": {
  "type": "command",
  "command": "/bin/bash ~/.claude/statusline-tee.sh",
  "padding": 0
}
```
Your existing `statusline-command.sh` is **not modified** — the tee captures stdin and
forwards it unchanged. Skip this entirely if you don't use the CLI; everything Zed-related
works without it.

## Uninstall
```bash
launchctl unload ~/Library/LaunchAgents/com.zedcontext.app.plist
rm ~/Library/LaunchAgents/com.zedcontext.app.plist
rm -rf /Applications/ZedContext.app ~/Applications/ZedContext.app
rm -f ~/.claude/statusline-tee.sh
# if you added the tee, revert settings.json statusLine.command back to statusline-command.sh
```
