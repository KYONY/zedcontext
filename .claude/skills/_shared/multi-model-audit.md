# Multi-Model Audit Pattern

> v1.0.0 | Reference template for parallel model verification
>
> Skills that run dual/triple-model audits should follow this pattern for consistency and fallback behavior.

## Pattern

```
1. Launch 2-3 models IN PARALLEL (single message, multiple tool calls)
2. Each model returns structured JSON (findings, verdicts, scores)
3. Judge/synthesize step cross-references results
4. Fallback: if model unavailable → degrade per fallback-chains.md
```

## Model Selection

Use roles from [`model-registry.md`](model-registry.md), resolved via [`preflight-resolution.md`](preflight-resolution.md):

| Dimension | Provider (role) | Variable | Fallback Variable | Use case |
|-----------|----------------|----------|-------------------|----------|
| Scope/Discipline | Groq (default) | `{default_groq}` | `{default_cerebras}` | "Was anything extra added?" |
| Spec Compliance | Cerebras (default) | `{default_cerebras}` | `{default_groq}` | "Does it match the spec literally?" |
| Architecture/Completeness | Gemini (default) | `{default_gemini}` | `{default_mistral}` | "Does it fit? Was everything done?" |
| Coherence/Patterns | Mistral (default) | `{default_mistral}` | `{default_gemini}` | "Is it consistent with codebase patterns?" |

Pre-flight resolution sets these variables before skill execution. If a variable is `UNAVAILABLE`, that dimension is absorbed by its fallback pair.

## JSON Output Schema

Each verifier should return:

```json
{
  "verdict": "PASS | REWORK",
  "findings": [
    {"description": "...", "category": "...", "severity": "HIGH|MEDIUM|LOW"}
  ],
  "notes": "free-form observations"
}
```

Skills may extend this with domain-specific fields (e.g., `completeness`, `violations`, `feasibility`).

## Synthesis Rules

Cross-reference model verdicts to determine confidence:

### 4-model audits

| Agreement | Confidence | Action |
|-----------|-----------|--------|
| 4/4 agree | HIGH | Accept verdict directly |
| 3/4 agree | MEDIUM | Accept majority, log dissenting concern |
| 2/4 split | LOW | Judge (Opus) reviews all findings, weights by dimension ownership |
| 3/4+ REWORK | HIGH | REWORK — combine revision instructions |

### 3-model audits

| Agreement | Confidence | Action |
|-----------|-----------|--------|
| All models agree | HIGH | Accept verdict directly |
| Majority agrees (2/3) | MEDIUM | Accept majority, note dissent |
| Split (1/3) | LOW | Judge (Opus) reviews findings and decides |

### 2-model audits

| Model A | Model B | Action |
|---------|---------|--------|
| PASS | PASS | ACCEPT |
| PASS | REWORK | Review findings — judge decides |
| REWORK | REWORK | REWORK (both agree) |

## Fallback Behavior

Per `skills/shared/fallback-chains.md`:

| Trigger | Action |
|---------|--------|
| MCP timeout (30s) | Try fallback model from chain |
| HTTP 5xx | Try fallback model |
| MCP unavailable | Skip that model, note degradation |
| All models unavailable | Opus self-assessment (reduced confidence) |

Always tag which model was used: `[primary]`, `[fallback: {model}]`, `[self-assess]`.

## Graceful Degradation

| Available | Behavior |
|-----------|----------|
| All 4 models | Full quad audit (best) |
| 3 models | Triple audit — missing model's dimensions absorbed by its fallback pair |
| 2 models | Dual audit — each model covers expanded dimensions |
| 1 model only | Solo audit — one model checks all dimensions |
| No external models | Opus self-audit (acceptable, reduced quality) |

Always note degradation in results. Use fallback chains (Groq↔Cerebras, Gemini↔Mistral) before degrading.

## Skills Using This Pattern

| Skill | Models | What's audited |
|-------|--------|----------------|
| `/osdd` Phase 5 | Groq + Cerebras + Gemini + Mistral (per-step) | Scope + spec compliance + architecture + coherence |
| `/osdd` Phase 7 | Gemini + Groq + Cerebras + Mistral (verify) | Completeness + scope + spec fidelity + coherence |
| `/pdd` | Gemini + Groq (per-step) | Completeness + scope discipline |
| `/check-scope` | Gemini + Groq → Sonnet judge | Scope creep detection |
| `/check-production-ready` | Claude + Gemini + Groq | 6-dimension production readiness |
| `/factcheck` | Sonnet + Gemini + Groq | Fact verification (HIGH-impact claims) |
| `/brainstorming` | Groq + Gemini | Idea critique (feasibility, weaknesses) |

## How to Reference

In your skill's verification section, add:

```markdown
**Verification pattern:** see `skills/shared/multi-model-audit.md`
```

Then define only your domain-specific prompts and JSON fields. The shared pattern handles model selection, synthesis rules, and fallback behavior.
