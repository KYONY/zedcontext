# Source-of-Truth Gate (GROUND)

> v1.0.0 | Reference methodology for the grounded-execution rule
>
> Skills that build from a spec or plan run this gate to verify **artifact ↔ source**, not just code ↔ spec. Enforces `rules/grounded-execution.md`.

## Why this exists

Multi-model verification (`skills/shared/multi-model-audit.md`) checks "did we build what the spec says." It cannot catch fantasy encoded as an approved spec decision, because every verifier is downstream of the spec and none has access to the authoritative source. This gate opens the loop: it compares facts and scope against the source of truth before (and after) building.

## Artifacts

### Source manifest — `sources.md`

Created during discovery/spec. Every authoritative source the run depends on, with how to resolve it.

```markdown
# Sources

## scope_authority: tracker-iter1
Defines what is IN this iteration. Items absent here are out of scope.

| id | what | type | resolver | scope_authority |
|----|------|------|----------|-----------------|
| tracker-iter1 | Iteration-1 status-code tracker | confluence | atlassian:page/2888171738 | yes |
| api-contract | Tracking API contract | file | docs/tracking-api-contract.md | no |
| fulltracking | Full status table (SUPERSET — not scope) | confluence | atlassian:page/2888171999 | no |
| px-docs | Library X behavior | docs | context7:/org/libx | no |
```

- `resolver` is concrete and machine-runnable, OR the literal `human-only` (then the gate must escalate).
- Exactly one row is the `scope_authority`. A wider source (e.g. `fulltracking`) is explicitly marked **not** scope authority so it is never mistaken for the boundary.

## Resolvers (source-agnostic, Atlassian first-class)

| Source type | Resolver | Tool |
|-------------|----------|------|
| Confluence page / Jira issue | `atlassian:page/<id>`, `atlassian:jql/<query>` | Atlassian MCP (`mcp__atlassian__*`) — canonical for Confluence/Jira |
| Local file | `file:<path>` | `Read` |
| Web page / doc | `url:<https://...>` | `WebFetch` or `mcp__tavily__tavily_extract` |
| Library / API reference | `context7:<lib-id>` | `mcp__context7__query-docs` |
| Tribal / not machine-readable | `human-only` | escalate to user (no auto-resolution) |

If the Atlassian MCP is not configured/available and a source needs it, degrade to `human-only` for that source (see Graceful degradation) — never substitute a guess.

## The gate

### 1. Extract facts

From the spec/plan artifacts, list every `[FACT: ...]` claim, every data value, every enumeration item, and every user-facing string that represents a real system state. (DECISIONs are skipped — they need no source. `[ASSUMPTION]`s are collected separately as blockers.)

### 2. Scope set-diff (deterministic — do NOT use an LLM)

When `scope_authority` is set:

1. Resolve the scope authority; parse its in-scope set (e.g. the list of status codes the tracker marks as iteration-1).
2. Enumerate every item the spec/plan will implement (codes, endpoints, features, files-as-deliverables).
3. `implemented_items − in_scope_set` = **fantasy scope**. Each such item is a HARD violation.

Prefer a literal comparison in code (`Bash`/`python`) over model judgment — set membership is exact and must not be softened by a verifier's opinion.

```bash
# illustrative — adapt to the actual source format
comm -23 <(sort implemented.txt) <(sort in_scope.txt)   # lines only in implemented = out of scope
```

### 3. Provenance check per fact

For each fact bucket by source type:

- **Resolvable source** → fetch it, then verify the claim is supported. For high-volume or semantic claims, feed BOTH the claim and the fetched source to a verifier model and ask the PROVENANCE question (below). Mismatch / unsupported → BLOCK.
- **`human-only` source** → cannot auto-verify. Add to the human-checkpoint list.
- **No source at all** (`[FACT]` with no ref, or an untagged real-world claim) → BLOCK as `UNSOURCED`.

### PROVENANCE verifier prompt

Embed literal text (no placeholders — see `rules/no-placeholders-in-prompts.md`). The source content MUST be in the prompt; a verifier with no source cannot check provenance.

```
PROVENANCE CHECK.

AUTHORITATIVE SOURCE (ground truth):
{fetched source content — verbatim}

CLAIMS TO CHECK (from our spec/diff):
{numbered list of facts / data values / user-facing strings}

For EACH claim, decide:
- SUPPORTED  — the source directly states this
- CONTRADICTED — the source states something different (quote it)
- ABSENT — the source does not cover this claim at all

Do NOT use outside knowledge or plausibility. Only the source above counts.
A grammatically plausible claim the source does not state is ABSENT, not SUPPORTED.

Return JSON:
{
  "results": [
    {"claim": N, "verdict": "SUPPORTED|CONTRADICTED|ABSENT", "source_quote": "...", "note": "..."}
  ]
}
```

Any `CONTRADICTED` or `ABSENT` → BLOCK that claim.

### 4. Verdict

| Condition | Verdict |
|-----------|---------|
| All facts SUPPORTED + no fantasy scope + no `human-only`/UNSOURCED pending | **GROUNDED** — proceed |
| Any CONTRADICTED | **BLOCK** — correct the spec/artifact from source, re-run |
| Any ABSENT / UNSOURCED | **BLOCK** — attach a source, or user ratifies as `[ASSUMPTION]` |
| Any fantasy-scope item | **BLOCK** — remove it, or user explicitly expands scope |
| Any `human-only` source | **HUMAN CHECKPOINT** — present the claims, require explicit user confirmation |

**Never silent-pass.** A blocked gate halts the pipeline until a human resolves it. Only the user can convert an ASSUMPTION to accepted or expand scope (per `rules/grounded-execution.md`).

## Graceful degradation

| Situation | Behavior |
|-----------|----------|
| Atlassian MCP unavailable, source needs it | Mark that source `human-only` for this run → human checkpoint (do NOT guess) |
| All resolvers unavailable | Full human checkpoint: list every fact + scope item, require user confirmation |
| No `scope_authority` declared | Warn the user; ask whether one exists. If genuinely none, scope set-diff is skipped and noted in the report |
| No facts in the artifact (pure-code change, no content/data/enums) | Gate is a no-op; record "no factual claims" and proceed |

Always record degradation in the run report — a degraded gate is a reduced-confidence run, surfaced to the user.

## How to reference

In a skill phase:

```markdown
**Source-of-truth gate:** run `skills/shared/source-of-truth.md`.
Blocks on unsourced facts, contradicted claims, and out-of-scope items.
Enforces `rules/grounded-execution.md`.
```

Then add only the skill-specific wiring (where in the pipeline the gate runs, which artifacts feed it).
