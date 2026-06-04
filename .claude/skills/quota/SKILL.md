---
name: quota
description: "Show free-tier quota usage for Mistral and Cerebras — monthly tokens vs caps, daily/hourly/minute remaining from response headers. Use when user asks 'how much is left', 'скільки залишилось', 'quota', 'limits', or wants to check API budget before running heavy work."
model: haiku
effort: low
allowed-tools: "Bash"
tier: tool
---

# Quota — Free-tier API Budget Snapshot

Prints Mistral monthly token consumption per model (from local aggregation of MCP usage logs) and Cerebras live limits (from rate-limit headers in the latest response). Caps for Mistral come from `~/.claude/.quota-caps.json` (Studio Limits page snapshot).

## Run

```bash
~/.claude/scripts/quota-dump.sh
```

That single command prints everything. The script self-refreshes the monthly aggregator before reading.

## Files involved

| File | Role |
|------|------|
| `~/.claude/.quota-caps.json` | Mistral per-model `tpmonth` ceilings + Cerebras free-tier reference |
| `~/.claude/.mistral-monthly.json` | Aggregated monthly tokens per model (auto-refreshed, 60s cache) |
| `~/.claude/.cerebras-monthly.json` | Same, for Cerebras |
| `~/.claude/.mistral-ratelimit.json` | Latest RPM headers from Mistral API |
| `~/.claude/.cerebras-ratelimit.json` | Latest req/token-min/hour/day headers |
| `~/.claude/scripts/quota-aggregate.sh` | Aggregator — sums tokens from `*.jsonl` for current month |
| `~/.claude/scripts/quota-dump.sh` | Pretty-print dump with colors and percentages |

## When data is stale

Each ratelimit JSON carries `_timestamp` of the last response. Minute-window numbers (`requests/minute`, `tokens/minute`) are only meaningful if `header age < 60s`. Hour windows: < 1h. Day windows: stable for 24h. The dump prints `header age` so you can judge.

## When to bump the caps file

- Mistral changes free-tier ceilings
- You upgrade to paid tier
- New models appear in Studio → Limits page

Edit `~/.claude/.quota-caps.json` directly.
