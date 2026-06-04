# Pre-flight Model Resolution

> v2.0.0 | Execute these steps before any skill that uses external models.
>
> Skills include this with: `**Pre-flight model resolution:** follow skills/shared/preflight-resolution.md`
>
> The live registry is at `~/.claude/model-registry.md` (global, shared across all projects).

## Steps

### 0. Bootstrap + Validate registry

**Bootstrap:** If `~/.claude/model-registry.md` does not exist, create it by copying `skills/shared/model-registry.md` (seed template).

**Validate (once per 24h):** Read the `last_validated` line from the registry header.

- If `last_validated` is present and less than 24 hours ago → **skip validation**, proceed to step 1
- If `last_validated` is missing or older than 24 hours → **run validation:**

#### Validation procedure

1. Call `list_models` / `list_chat_models` on all 4 providers **in parallel**:
   ```
   mcp__groq__list_chat_models()
   mcp__cerebras__list_models()
   mcp__gemini__list_models(capability="text")
   mcp__mistral__list_models()
   ```

2. If a provider's `list_models` call fails → leave that provider's rows unchanged, print warning, continue.

3. For each row in the registry, check if the **primary Model ID** exists in that provider's `list_models` response:

   - **Model exists** → no change
   - **Model NOT found, fallback exists in list_models** → promote fallback to primary, select new fallback from list_models (same family, closest size/version). Print: `⚠️ <provider>/<role>: <old> → <new> (fallback promoted)`
   - **Neither primary nor fallback found** → search list_models for closest match (same provider, same model family prefix, largest/newest). Print: `⚠️ <provider>/<role>: <old> → <new> (auto-selected)`
   - **No reasonable match** → set Model ID to `DEPRECATED`. Print: `❌ <provider>/<role>: <old> → DEPRECATED (no replacement found)`

4. **Verify each replacement** before committing: send a minimal ping to the replacement model. If ping fails → try next candidate. If all candidates fail → mark `DEPRECATED`.

5. **Update the registry file** (`~/.claude/model-registry.md`) with any changes.

6. **Update `last_validated`** to current ISO 8601 datetime (e.g., `2026-04-12T15:30:00+03:00`).

7. **Print summary:**
   - If no changes: `✓ Registry validated: all models current`
   - If changes made: list each replacement, then `Registry updated: N models replaced`

### 1. Read health status

Read `~/.claude/.mcp-health.json`. Parse each provider's status:

| Status | Meaning | Action |
|--------|---------|--------|
| `ok` | Provider healthy, all models available | Use primary model from registry |
| `warning` + `missing_models` | Provider up but some models missing | Use primary if available, else fallback |
| `error` | Provider unreachable (API key / service down) | Mark all roles for this provider as `UNAVAILABLE` |
| `skip` | Server not configured | Mark as `UNAVAILABLE` |

**If health file is missing or unreadable:** assume all providers available (optimistic default).

### 2. Resolve models from registry

Read `~/.claude/model-registry.md`. For each (provider, role) pair needed by this skill:

1. Check if the provider is healthy (from step 1)
2. If healthy → set `{role}_{provider}` = primary Model ID from registry
3. If provider has `warning` with this model in `missing_models` → set `{role}_{provider}` = Fallback Model from registry
4. If provider has `warning` and BOTH primary and fallback are in `missing_models` → set `{role}_{provider}` = `UNAVAILABLE`
5. If provider has `error` → set `{role}_{provider}` = `UNAVAILABLE`
6. If a role is not found for a provider → fall back to `default` role for that provider

### 3. Determine degradation tier

Count how many of the 4 provider families (groq, cerebras, gemini, mistral) are available (status `ok` or `warning` with usable models):

| Available Providers | Tier | Behavior |
|--------------------|------|----------|
| 4 | `FULL` | All audit dimensions use assigned models |
| 3 | `REDUCED` | Missing provider's dimensions absorbed by fallback pair |
| 2 | `REDUCED` | Each available provider covers expanded dimensions |
| 1 | `MINIMAL` | Solo model checks all dimensions |
| 0 | `MINIMAL` | Claude self-assessment only — warn user |

### 4. Output resolution summary

Print a brief summary confirming resolution:

```
📡 Model resolution:
  groq: llama-3.3-70b-versatile [primary]
  cerebras: qwen-3-235b-a22b-instruct-2507 [primary]
  gemini: gemini-2.5-pro [primary]
  mistral: UNAVAILABLE
  Tier: REDUCED (3/4 providers)
```

Only list providers relevant to the current skill. Tag each as `[primary]`, `[fallback]`, or `UNAVAILABLE`.

### 5. Proceed with skill

Continue executing the skill body. Use the resolved `{role}_{provider}` values wherever the skill references model parameters.

## Variable Convention

Variables follow `{role}_{provider}` format:

| Variable | Example resolved value |
|----------|----------------------|
| `{default_groq}` | `llama-3.3-70b-versatile` |
| `{critic_groq}` | `meta-llama/llama-4-scout-17b-16e-instruct` |
| `{default_cerebras}` | `qwen-3-235b-a22b-instruct-2507` |
| `{default_gemini}` | `gemini-2.5-pro` |
| `{fast_gemini}` | `gemini-2.5-flash` |
| `{default_mistral}` | `mistral-large-latest` |
| `{code_mistral}` | `codestral-latest` |

## Handling UNAVAILABLE

When a variable resolves to `UNAVAILABLE`:

1. **Do NOT call** that provider's MCP tool — it will fail
2. **Skip** that model in the audit/verification step
3. **Adjust consensus rules** per `skills/shared/multi-model-audit.md` degradation tiers
4. **Note in output** which models were skipped and why
