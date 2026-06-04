# VM Tag Taxonomy

> v1.1.0 | Universal conventions for Vector Memory tags
>
> **Before creating a new tag** — run `get_canonical_tags()` and check if one already exists.

## Rules

1. **2-4 tags per memory** — 1 type tag + 1-3 topic tags
2. **Singular form** — `instinct` not `instincts`, `pattern` not `patterns`
3. **kebab-case** — `mcp-server` not `mcp_server` or `MCP Server`
4. **No date tags** — dates are in metadata (`created_at`). Never tag with `2026-03-14` etc.
5. **Prefer existing tags** — run `get_canonical_tags()` before inventing a new tag
6. **Domain prefix when ambiguous** — use `tool/redis` vs standalone `redis` if the tag could mean multiple things

## Type Tags (standalone, no prefix)

Use exactly one per memory to indicate its purpose:

| Tag | When to use |
|-----|-------------|
| `lesson` | Insights from mistakes, what worked/didn't |
| `pattern` | Recurring approaches, code patterns |
| `episode` | Session summaries, what was done |
| `reflection` | Consolidated reflections from episodes |
| `instinct` | Trigger→action behavioral rules |
| `decision` | Architectural/design decisions with rationale |
| `research` | Research findings, comparisons |

## Domain Prefixes

Use prefixes to group related topic tags when the domain has multiple sub-topics:

| Prefix | When to use | Examples |
|--------|-------------|----------|
| `tool/` | External tools, APIs, MCP servers | `tool/redis`, `tool/sentry` |
| `skill/` | Skill-specific knowledge | `skill/deploy`, `skill/migrate` |
| `model/` | AI model-specific info | `model/gpt4`, `model/llama` |
| `infra/` | Infrastructure, build, CI/CD | `infra/docker`, `infra/ci` |

Projects will develop their own prefixes organically. These are starting conventions, not a closed set.

## Topic Tags

Common standalone topic tags (no prefix needed):

- `architecture`, `workflow`, `debugging`, `testing`, `security`, `permissions`
- `session-context` — session-level context snapshots
- `observability` — logging, monitoring, metrics
- `rate-limit` — API quotas, throttling

New topic tags emerge per-project. Before creating one, check `get_canonical_tags()`.

## How to Use

```
vm_store(
  content="...",
  memory_type="lesson",
  tags=["lesson", "tool/redis", "rate-limit"]
)
```

The `memory-saver` agent and `/actualize` skill follow these conventions.
The `/memory-health` skill detects tag sprawl and duplicate tags.
