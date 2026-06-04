#!/bin/bash
# Install: build the .app, install the LaunchAgent (login autostart), install the
# statusline tee, and print the one-line settings.json change for the user.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="AgentResourceCounter"
APP_DEST="$HOME/Applications/$APP_NAME.app"
LA_LABEL="com.user.agentresourcecounter"
LA_DEST="$HOME/Library/LaunchAgents/$LA_LABEL.plist"

echo "→ building app"
bash "$ROOT/scripts/build-app.sh"

echo "→ installing app to $APP_DEST"
mkdir -p "$HOME/Applications"
rm -rf "$APP_DEST"
cp -R "$ROOT/dist/$APP_NAME.app" "$APP_DEST"

echo "→ installing statusline tee to ~/.claude/statusline-tee.sh"
cp "$ROOT/tee/statusline-tee.sh" "$HOME/.claude/statusline-tee.sh"
chmod +x "$HOME/.claude/statusline-tee.sh"

echo "→ installing LaunchAgent"
sed "s|__APP_PATH__|$APP_DEST/Contents/MacOS/$APP_NAME|" \
    "$ROOT/launchagent/$LA_LABEL.plist" > "$LA_DEST"
launchctl unload "$LA_DEST" 2>/dev/null || true
launchctl load "$LA_DEST"

cat <<'EOF'

✓ Installed.

ONE manual step — point Claude Code's status line at the tee wrapper.
Edit ~/.claude/settings.json so "statusLine.command" is:

    "statusLine": {
      "type": "command",
      "command": "/bin/bash ~/.claude/statusline-tee.sh",
      "padding": 0
    }

(Your existing statusline-command.sh stays exactly as-is; the tee just calls it.)
After one Claude Code interaction, the menu-bar item will show live data.
EOF
