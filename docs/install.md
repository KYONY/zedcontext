# Install

## Requirements
- macOS 13+
- Swift toolchain (Command Line Tools is enough — no full Xcode needed)
- `jq` (used by the tee wrapper; already required by your status line)

## One command
```bash
bash scripts/install.sh
```
This:
1. Builds `AgentResourceCounter.app` (release) into `dist/` and copies it to `~/Applications/`.
2. Installs `~/.claude/statusline-tee.sh`.
3. Installs + loads the LaunchAgent (`~/Library/LaunchAgents/com.user.agentresourcecounter.plist`) for login autostart.

## One manual step
Point Claude Code's status line at the tee wrapper in `~/.claude/settings.json`:
```json
"statusLine": {
  "type": "command",
  "command": "/bin/bash ~/.claude/statusline-tee.sh",
  "padding": 0
}
```
Your existing `statusline-command.sh` is **not modified** — the tee simply captures
stdin and forwards it to that script unchanged.

## Verify
After one Claude Code interaction, a per-session file appears under
`~/.claude/.statusline-state/<session_id>.json` and the menu-bar item shows
context % + cost + worst limit. Open the menu for the full breakdown.

## Uninstall
```bash
launchctl unload ~/Library/LaunchAgents/com.user.agentresourcecounter.plist
rm ~/Library/LaunchAgents/com.user.agentresourcecounter.plist
rm -rf ~/Applications/AgentResourceCounter.app
rm ~/.claude/statusline-tee.sh
# revert settings.json statusLine.command back to statusline-command.sh
```
