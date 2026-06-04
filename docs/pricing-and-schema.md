# Pricing table & schema coupling

## Why this app is not sandboxed
It reads `~/.claude/**` (transcripts, quota state files, `cost-history.csv`) and writes
nothing there. App Sandbox would block that path, so the app ships **non-sandboxed**.
This is acceptable for a personal LaunchAgent menu-bar utility; it is not intended for
the App Store. No network access is made.

## Pricing table coupling (KNOWN)
`Sources/AgentResourceCounter/Support.swift` (`Pricing`) hardcodes per-1M-token USD prices,
**mirrored from `~/.claude/statusline-command.sh`**:

| Model  | input | output | cache write | cache read |
|--------|-------|--------|-------------|------------|
| Opus   | $5    | $25    | $6.25       | $0.5       |
| Sonnet | $3    | $15    | $3.75       | $0.3       |
| Haiku  | $1    | $5     | $1.25       | $0.1       |
| Gemini Flash | $0.30 in | $2.50 out+thinking | — | — |
| Gemini Pro   | $1.25 in | $10.00 out+thinking | — | — |

If Anthropic/Google prices change, update **both** `statusline-command.sh` and `Support.swift`.
Note: the app prefers the **official** session cost from the live state file (no recompute),
so Claude session cost is unaffected by this table — it is used only for the Gemini monthly
Flash/Pro split read from `logs/gemini.jsonl`.

## statusLine JSON schema drift
The app decodes the live state with all fields Optional (`StatuslineState`), so missing or
new fields never crash it. Claude Code has changed this schema before (e.g. native
`rate_limits` landed in 2.1.80, replacing a proxy). Upgrade checklist when bumping Claude Code:
1. Capture a fresh `~/.claude/.statusline-state/<sid>.json`.
2. Confirm `context_window`, `cost`, `rate_limits` keys still match `StatuslineState`.
3. If a key was renamed, add/adjust the `CodingKeys`; old installs keep working via defaults.

## Quota source-file formats
`QuotaReader` reads the same files `statusline-command.sh` reads
(`.groq-ratelimit.json`, `.cerebras-ratelimit.json`, `.mistral-monthly.json` +
`.quota-caps.json`, `.tavily-usage.json`, `.github_models-today-tier.json`). These formats
are produced by external toolkit scripts (`quota-aggregate.sh`, `tavily-usage-refresh.sh`).
If those change, update `QuotaReader` accordingly.
