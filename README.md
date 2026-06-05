<p align="center">
  <img src="docs/images/icon.png" width="104" alt="ZedContext icon"><br>
  <b>ZedContext</b>
</p>

<p align="center">
  A tiny native macOS <b>menu-bar gauge for the <a href="https://zed.dev">Zed</a> editor's
  Claude agent</b> — see at a glance how full your context window is and what the thread costs.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-1a1b26" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-AppKit-orange" alt="Swift + AppKit">
  <img src="https://img.shields.io/badge/license-MIT-73daca" alt="MIT">
</p>

---

By default the menu bar shows **just the gauge icon** — its arc fills with the active Zed
thread's context-window usage:

<p align="center">
  <img src="docs/images/menubar-collapsed.png" height="30" alt="menu bar, collapsed">
  &nbsp;&nbsp;→ flip the toggle →&nbsp;&nbsp;
  <img src="docs/images/menubar-expanded.png" height="30" alt="menu bar, expanded">
</p>

The gauge fill and color track how close the thread is to filling its context window:

<p align="center">
  <img src="docs/images/gauge-scale.png" width="540" alt="gauge fill from 0% to 100%">
</p>

Open the dropdown to pick exactly what's shown in the bar, follow a specific thread,
and review quotas/spend:

<p align="center">
  <img src="docs/images/dropdown.png" width="380" alt="ZedContext dropdown menu">
</p>

> The screenshots above are rendered illustrations (same gauge geometry the app uses);
> the dropdown is a representative mock.

## Why
Zed's Claude agent doesn't surface how close you are to filling the context window
or what the thread has cost so far. ZedContext reads that straight from Zed's own
data and shows it in the menu bar, so you can tell when it's time to start a fresh
thread before the model starts dropping earlier context.

## What it shows
- **Bar (always):** a context gauge that fills with the active thread's context-window usage.
- **Bar (optional):** flip the **Show in menu bar** switch at the top of the dropdown to add a
  text label, then tick exactly which segments it contains:
  - **Context %** — the active Zed thread's context-window fill;
  - **Model + cost** — short model name + session $;
  - **Claude rate limit (5h / 7d)** — account-wide usage left *(needs the tee, see below)*;
  - **API quotas** — Groq / Cerebras / Mistral / Gemini / Tavily / GitHub Models, if you use them.

  Each segment is an independent toggle and the choice is remembered across restarts.
  Colors follow the Tokyo Night traffic-light scheme (green → yellow → red by remaining).
- **Dropdown:**
  - active thread — title, model, context %, session cost;
  - every recent Zed thread (click to **pin** and follow a specific one);
  - account-wide **Claude 5h / 7d rate limits** *(optional — needs the tee, see below)*;
  - third-party API quotas (Groq, Cerebras, Mistral, Gemini, Tavily, GitHub Models) if you use them;
  - day / week / month spend, per-model and per-project.

## How it works
ZedContext is **read-only**. It never writes to or modifies anything under `~/.claude`
or Zed's files.

- It reads Zed's workspace DB (`sidebar_threads` where `agent_id = 'claude-acp'`,
  opened read-only/immutable) to learn which Claude Code sessions are Zed Agent
  Panel threads and their titles.
- For each thread it recomputes **context %** and **cost** directly from that
  session's transcript JSONL (`~/.claude/projects/<cwd>/<session>.jsonl` + subagents),
  using the same dedup-by-`requestId` × pricing-table logic the Claude Code status
  line uses.
- The active thread = the freshest one by modification time (debounced to avoid
  flicker), or whichever thread you've pinned.

### Optional: Claude rate limits
The 5h / 7d Claude usage limits are only delivered on the live status-line stdin,
which Zed threads don't fire. If you *also* run the Claude Code CLI and want those
limits in the dropdown, install the included `tee/statusline-tee.sh` wrapper — it
captures the status-line stdin into per-session state files (your existing
`statusline-command.sh` is forwarded **unchanged**). Without it, everything else
still works; the rate-limit section is simply hidden.

## Install
```bash
bash scripts/install.sh
```
This builds `ZedContext.app`, installs it to `/Applications` (or `~/Applications`),
and loads a LaunchAgent so it starts at login. See [docs/install.md](docs/install.md)
for the optional tee/status-line step and uninstall instructions.

## Build / test
```bash
swift build
swift run ARCTests              # plain self-test harness (no Xcode needed)
swift run ZedContext --dump     # print one live snapshot to stdout
bash scripts/build-app.sh       # → dist/ZedContext.app
```
The app icon and the README illustrations are generated from code — regenerate with:
```bash
swift scripts/make-icon.swift assets/AppIcon.iconset            # app icon → .iconset
iconutil -c icns assets/AppIcon.iconset -o Resources/AppIcon.icns
swift scripts/make-docs-images.swift                            # README images → docs/images/
```

## Stack
Swift + AppKit (`NSStatusItem`), SwiftPM, non-sandboxed `.app`, LaunchAgent autostart.
Colors follow the Tokyo Night palette. See
[docs/pricing-and-schema.md](docs/pricing-and-schema.md) for the pricing-table coupling
and schema-drift checklist.

## License
MIT — see [LICENSE](LICENSE).
