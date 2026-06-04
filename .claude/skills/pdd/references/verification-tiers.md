# PDD Verification Tiers

The orchestrator MUST classify each step into a verification tier before running Phase 2e. Tier determines which verifiers are called and how the log entry is filled.

---

## Detection Order

Tiers are resolved in this priority order (first match wins):

1. **Explicit tag** in step title — `[light]` or `[critical]`
2. **Keyword match** — critical keywords found in step title or body
3. **File path match** — changed files match critical path patterns
4. **Diff size check** — diff ≤ 20 lines AND files outside config/docs absent
5. **Default** — `standard`

---

## Tier Definitions

### Tier: `light`

**Trigger conditions (ALL must be true, no explicit tag required):**
- Diff ≤ 20 lines
- No files changed outside `**/config/**`, `**/docs/**`, `**/references/**`, `**/*.md`, `**/*.json`, `**/*.yaml`, `**/*.yml`, `**/*.toml`
- No critical keywords present (see `critical` tier list)

**Verification:** Opus self-review against the step spec only. No external models called.

**Log values:**
```
"tier": "light"
"gemini_verdict": "SKIP"
"groq_verdict": "SKIP"
```

---

### Tier: `standard`

**Trigger conditions:** Everything that is not classified as `light` or `critical`.

**Verification:** Gemini (completeness check) + Groq (scope discipline check) called in parallel.

**Log values:**
```
"tier": "standard"
"gemini_verdict": "PASS|REWORK|UNAVAILABLE"
"groq_verdict":  "PASS|REWORK|UNAVAILABLE"
```

---

### Tier: `critical`

**Trigger conditions (ANY one is sufficient):**

| Type | Condition |
|------|-----------|
| Explicit tag | Step title contains `[critical]` |
| Keywords | Step title or body contains any of: `auth`, `secret`, `token`, `password`, `delete`, `drop`, `migration`, `permission`, `security`, `encrypt`, `credential`, `API key`, `payment` |
| File paths | Any changed file matches: `**/migrations/**`, `**/auth/**`, `**/security/**` |

**Verification:** Gemini (completeness) + Groq (scope) + Mistral (correctness/regression) — three orthogonal **counting gates** — plus Sequential Thinking (3-step safety reasoning). OpenAI's standard-tier third-voice is NOT called on critical: Mistral's correctness axis supersedes a fourth, redundant completeness echo.

Sequential Thinking prompt focus: **(1)** What could go wrong? **(2)** Are irreversible actions involved? **(3)** Is the diff safe to accept?

**Mistral correctness verifier (counts):** Runs in parallel with Gemini + Groq. Uses `mcp__mistral__chat_completion` with a **correctness/regression** prompt (NOT the completeness prompt). Verdict is logged as `mistral_verdict` and is a hard gate — a REWORK blocks ACCEPT. This is the third orthogonal axis: Gemini = complete, Groq = scope, Mistral = correct.

**Log values:**
```
"tier": "critical"
"gemini_verdict":  "PASS|REWORK|UNAVAILABLE"
"groq_verdict":    "PASS|REWORK|UNAVAILABLE"
"mistral_verdict": "PASS|REWORK|UNAVAILABLE"
"thinking_verdict": "PASS|REWORK"
```

> `thinking_verdict` and `mistral_verdict` are only present for `critical` tier entries. Add them to the JSONL line alongside the other verdict fields.

---

## Override Rules

| Tag in step title | Result |
|-------------------|--------|
| `[light]`    | Force `light` tier — skip keyword and diff checks |
| `[critical]` | Force `critical` tier — skip keyword and diff checks |

Explicit tag always wins over keyword match, file path match, and diff size.

---

## Tier Detection Algorithm

```
function detect_tier(step_title, step_body, diff_lines, changed_files):
    # 1. Explicit tag (highest priority)
    if "[critical]" in step_title.lower():
        return "critical"
    if "[light]" in step_title.lower():
        return "light"

    # 2. Critical keywords
    critical_keywords = [
        "auth", "secret", "token", "password", "delete", "drop",
        "migration", "permission", "security", "encrypt",
        "credential", "api key", "payment"
    ]
    text = (step_title + " " + step_body).lower()
    if any(kw in text for kw in critical_keywords):
        return "critical"

    # 3. Critical file paths
    critical_path_patterns = ["migrations/", "auth/", "security/"]
    if any(pattern in f for f in changed_files for pattern in critical_path_patterns):
        return "critical"

    # 4. Light diff check
    config_doc_extensions = {".md", ".json", ".yaml", ".yml", ".toml"}
    config_doc_dirs = {"config", "docs", "references"}
    non_config = [
        f for f in changed_files
        if not any(d in f.split("/") for d in config_doc_dirs)
        and not any(f.endswith(ext) for ext in config_doc_extensions)
    ]
    if diff_lines <= 20 and len(non_config) == 0:
        return "light"

    # 5. Default
    return "standard"
```

---

## Per-Tier Verifier Calls

| Tier | Gemini | Groq | OpenAI | Mistral (correctness) | Sequential Thinking |
|------|--------|------|--------|----------------------|---------------------|
| `light` | — | — | — | — | — |
| `standard` | parallel | parallel | parallel | — | — |
| `critical` | parallel | parallel | — | parallel (counts) | after gates, sequential |

For `critical`: run Gemini + Groq + Mistral in parallel (OpenAI is skipped), then run Sequential Thinking regardless of their verdicts. All three verifier gates plus the Sequential Thinking verdict feed into `final_verdict`: ACCEPT requires all three gates PASS.

---

## `final_verdict` Logic by Tier

| Tier | ACCEPT condition |
|------|-----------------|
| `light` | Self-review finds no issues |
| `standard` | Both verifiers PASS (or graceful degradation if UNAVAILABLE) |
| `critical` | All three gates PASS — Gemini (completeness) + Groq (scope) + Mistral (correctness) — plus Thinking PASS (graceful degradation if a gate is UNAVAILABLE) |

Graceful degradation: if a verifier is `UNAVAILABLE`, it does not block ACCEPT provided the remaining gates returned PASS — note the reduced confidence (an abstaining correctness gate is never silently treated as PASS).

---

## JSONL Schema Additions for `critical` Tier

Extend the standard log entry with `thinking_verdict` when tier is `critical`:

```json
{
  "ts": "ISO8601 UTC",
  "project": "claude-toolkit",
  "plan": "2026-04-01-six-sigma-verification",
  "step": 5,
  "step_title": "[critical] Add payment webhook handler",
  "tier": "critical",
  "gemini_verdict": "PASS",
  "groq_verdict": "PASS",
  "mistral_verdict": "PASS",
  "thinking_verdict": "PASS",
  "final_verdict": "ACCEPT",
  "rework_cycle": 0,
  "rework_reasons": [],
  "diff_lines": 85,
  "files_changed": 4,
  "session": "sess_abc123"
}
```

For `light` and `standard` tiers, omit the `thinking_verdict` and `mistral_verdict` fields entirely.

---

## Orchestrator Checklist — Tier Detection (before Phase 2e)

1. Read step title and body.
2. Run `detect_tier()` using the algorithm above.
3. Record `tier` — pass it to Phase 2e and include in the JSONL log entry.
4. Call only the verifiers defined for that tier.
5. For `critical` tier, add `thinking_verdict` to the log entry.
