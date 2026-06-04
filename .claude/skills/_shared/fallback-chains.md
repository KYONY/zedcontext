# Fallback Chains — Cross-MCP Resilience Protocol

> v1.1.0 | Referenced by skills that use external model verification/analysis
>
> **Model IDs are defined in [`model-registry.md`](model-registry.md).** This file defines chain order and trigger conditions only.

## Provider Families

| Family | MCP Server | Role |
|--------|-----------|------|
| **Llama** | Groq (`mcp__groq__*`) | Fast inference, scope checks, critic |
| **Qwen** | Cerebras (`mcp__cerebras__*`) | Ultra-fast inference, fallback for Groq |
| **Gemini** | Gemini (`mcp__gemini__*`) | Analysis, search, vision, thinking mode |
| **Mistral** | Mistral (`mcp__mistral__*`) | Reasoning, FIM code completion, vision (pixtral) |

For specific model IDs and fallback models per role, see `model-registry.md`.

## Fallback Chains

```
Groq (Llama)  ──fail──►  Cerebras (Qwen)  ──fail──►  Claude self-assessment
Gemini        ──fail──►  Mistral-large     ──fail──►  Claude self-assessment
```

**Why these pairings:**
- Groq → Cerebras: both optimized for fast inference, similar capability tiers
- Gemini → Mistral: both strong reasoning models with large context windows

## Trigger Conditions

Switch to fallback when the primary model:
1. **Timeout** — no response within 30 seconds
2. **Error response** — HTTP 5xx, rate limit (429), or MCP transport error
3. **MCP unavailable** — server not connected or tool not found
4. **Empty/malformed response** — response is empty or unparseable

Do NOT fallback on:
- Content refusals (model safety filters) — likely same on fallback
- Successful but low-quality response — handle via rework, not fallback

## Integration Pattern

Skills should implement fallback at the point of model invocation:

```markdown
### When calling Groq:
1. Try: `mcp__groq__chat_completion(...)`
2. If error/timeout → Try: `mcp__cerebras__chat_completion(...)` with same messages
3. If both fail → Use Claude's own assessment (note: reduced confidence)
4. Log which model was used in verification results

### When calling Gemini:
1. Try: `mcp__gemini__generate_text(...)`
2. If error/timeout → Try: `mcp__mistral__chat_completion(...)` with equivalent prompt
3. If both fail → Use Claude's own assessment (note: reduced confidence)
4. Log which model was used in verification results
```

**Note:** When falling back from Gemini to Mistral, convert the prompt format:
- Gemini uses `prompt` parameter (string)
- Mistral uses `messages` parameter (array of role/content objects)

## Confidence Reporting

Always note which model(s) were actually used:

| Scenario | Confidence Tag |
|----------|---------------|
| Primary model responded | `[primary]` |
| Fallback model responded | `[fallback: {model}]` |
| Claude self-assessment | `[self-assess: reduced confidence]` |

## Graceful Degradation Tiers

| Tier | Available Models | Quality | Action |
|------|-----------------|---------|--------|
| **Full** | All 4 families | Best | Use as designed |
| **Reduced** | 2-3 families | Good | Fallback chains active, note in results |
| **Minimal** | 1 family or none | Acceptable | Claude self-assessment, warn user |

Never fail the entire pipeline because an external model is unavailable.

## Vision Models (available for future use)

| Model | MCP Tool | Capabilities |
|-------|----------|-------------|
| Gemini Pro | `mcp__gemini__analyze_media` | Image/video analysis, chart interpretation |
| Groq (Llama) | `mcp__groq__analyze_image` | Image analysis, JSON output |
| Pixtral-large | `mcp__mistral__chat_completion` (with image_url in messages) | Vision analysis, chart interpretation |

Currently no skills use vision analysis directly (charts are generated locally). When vision analysis is added to a skill, use the same fallback pattern: Gemini → Pixtral → Groq for image analysis tasks.
