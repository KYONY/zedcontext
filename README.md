# Agent Resource Counter

A native macOS menu-bar app that mirrors your Claude Code status line **for the
currently active agent** — and aggregates resource usage across all projects.

It auto-follows whichever Claude Code session you're interacting with and shows, at a
glance, context fill %, session cost, the worst rate-limit, third-party API quotas
(Groq, Cerebras, Mistral, Tavily, GitHub Models), and day/week/month spend.

## How it works
- A thin `statusline-tee.sh` wrapper captures the live status-line stdin into per-session
  state files. Your existing `statusline-command.sh` is **untouched**. See
  [docs/tee-wrapper.md](docs/tee-wrapper.md).
- The app is **read-only** over `~/.claude`: it reads the state files plus the same quota
  source files and `cost-history.csv` the status line uses, applying the same formulas.
- Live values (context %, official cost, 5h/7d limits) are taken **as-is** from the state
  file — never recomputed — so the bar always matches the CLI.

## Bar vs menu
- **Bar:** `ctx% $cost worstLimit%`, tinted green/yellow/red by the worst limit.
- **Menu:** active project header · API quota row · Claude 5h/7d rate limits ·
  spend (session/d/w/m + per-model + Gemini F/P) · cost-sorted project list ·
  Pin / Refresh / Open ~/.claude / Quit.

## Install
```bash
bash scripts/install.sh
```
Then point `~/.claude/settings.json` `statusLine.command` at `statusline-tee.sh`
(see [docs/install.md](docs/install.md)).

## Build / test
```bash
swift build
swift test
bash scripts/build-app.sh     # → dist/AgentResourceCounter.app
```

Stack: Swift + AppKit (`NSStatusItem`), SwiftPM, non-sandboxed `.app`, LaunchAgent autostart.
See [docs/pricing-and-schema.md](docs/pricing-and-schema.md) for the pricing-table coupling
and schema-drift checklist.
