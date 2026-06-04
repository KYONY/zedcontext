# PDD Verification Logging Protocol

After each step's Phase 2e JUDGE, the orchestrator MUST append one structured JSON line to `~/.claude/logs/pdd-verify.jsonl`.

---

## JSONL Schema

```json
{
  "ts": "ISO8601 UTC",
  "project": "basename of $PWD",
  "plan": "plan filename without .md",
  "step": 1,
  "step_title": "Create verification JSONL logger",
  "tier": "standard",
  "gemini_verdict": "PASS|REWORK|SKIP|UNAVAILABLE",
  "groq_verdict": "PASS|REWORK|SKIP|UNAVAILABLE",
  "mistral_verdict": "PASS|REWORK|UNAVAILABLE|null",
  "thinking_verdict": "PASS|REWORK|null",
  "final_verdict": "ACCEPT|REWORK",
  "rework_cycle": 0,
  "rework_reasons": [],
  "diff_lines": 42,
  "files_changed": 3,
  "session": "$CLAUDE_SESSION_ID"
}
```

---

## Field Descriptions

| Field | Type | Description |
|-------|------|-------------|
| `ts` | string | ISO 8601 UTC timestamp of the JUDGE decision (e.g. `2026-04-01T10:23:45Z`) |
| `project` | string | `basename` of `$PWD` — identifies which project the plan belongs to |
| `plan` | string | Plan filename without the `.md` extension (e.g. `2026-04-01-auth-migration`) |
| `step` | integer | Step number (1-based) |
| `step_title` | string | Step title as written in the plan |
| `tier` | string | Verification tier: `standard`, `light`, or `deep` |
| `gemini_verdict` | string | Outcome from the Gemini completeness check — see verdict values below |
| `groq_verdict` | string | Outcome from the Groq scope discipline check — see verdict values below |
| `mistral_verdict` | string/null | Outcome from the Mistral correctness/regression gate — only present for `critical` tier (counts toward `final_verdict`); `null` or omitted for light/standard |
| `thinking_verdict` | string/null | Outcome from Sequential Thinking safety analysis — only present for `critical` tier; `null` or omitted for light/standard |
| `final_verdict` | string | Orchestrator's final decision: `ACCEPT` or `REWORK` |
| `rework_cycle` | integer | `0` for the first attempt; increments with each rework iteration |
| `rework_reasons` | array | List of issue strings causing REWORK (empty `[]` when `final_verdict` is `ACCEPT`) |
| `diff_lines` | integer | Total lines in the step diff (`git diff HEAD~1..HEAD \| wc -l`) |
| `files_changed` | integer | Number of files changed in the step diff |
| `session` | string | Value of `$CLAUDE_SESSION_ID` environment variable |

### Verdict values

| Value | Meaning |
|-------|---------|
| `PASS` | Verifier ran and approved the step |
| `REWORK` | Verifier ran and found issues |
| `SKIP` | Tier is `light` — verifier intentionally not called |
| `UNAVAILABLE` | MCP server was unreachable; graceful degradation applied |

### `final_verdict` values

| Value | Meaning |
|-------|---------|
| `ACCEPT` | Step accepted (both verifiers PASS, or degraded-mode accept) |
| `REWORK` | Step sent back for fixes |

---

## Per-Tier Examples

### Tier: standard

Both Gemini and Groq called. Both must PASS for ACCEPT.

```json
{"ts":"2026-04-01T10:23:45Z","project":"claude-toolkit","plan":"2026-04-01-six-sigma-verification","step":1,"step_title":"Create verification JSONL logger","tier":"standard","gemini_verdict":"PASS","groq_verdict":"PASS","final_verdict":"ACCEPT","rework_cycle":0,"rework_reasons":[],"diff_lines":42,"files_changed":3,"session":"sess_abc123"}
```

### Tier: light

Verification intentionally skipped for both verifiers (e.g. trivial formatting step).

```json
{"ts":"2026-04-01T10:45:00Z","project":"claude-toolkit","plan":"2026-04-01-six-sigma-verification","step":2,"step_title":"Update changelog entry","tier":"light","gemini_verdict":"SKIP","groq_verdict":"SKIP","final_verdict":"ACCEPT","rework_cycle":0,"rework_reasons":[],"diff_lines":5,"files_changed":1,"session":"sess_abc123"}
```

### Tier: critical

All three verifiers called (Gemini + Groq + Sequential Thinking). Clean pass:

```json
{"ts":"2026-04-01T11:00:00Z","project":"claude-toolkit","plan":"2026-04-01-six-sigma-verification","step":3,"step_title":"[critical] Add payment webhook handler","tier":"critical","gemini_verdict":"PASS","groq_verdict":"PASS","thinking_verdict":"PASS","final_verdict":"ACCEPT","rework_cycle":0,"rework_reasons":[],"diff_lines":85,"files_changed":4,"session":"sess_abc123"}
```

### Tier: standard — rework scenario

Groq found a scope violation; step sent for rework. The rework iteration produces a second log line.

First attempt (rework_cycle 0):
```json
{"ts":"2026-04-01T11:15:00Z","project":"claude-toolkit","plan":"2026-04-01-six-sigma-verification","step":4,"step_title":"Add DPMO calculator","tier":"standard","gemini_verdict":"PASS","groq_verdict":"REWORK","final_verdict":"REWORK","rework_cycle":0,"rework_reasons":["Added error-handling wrapper not requested in step"],"diff_lines":120,"files_changed":4,"session":"sess_abc123"}
```

After rework (rework_cycle 1):
```json
{"ts":"2026-04-01T11:27:30Z","project":"claude-toolkit","plan":"2026-04-01-six-sigma-verification","step":4,"step_title":"Add DPMO calculator","tier":"standard","gemini_verdict":"PASS","groq_verdict":"PASS","final_verdict":"ACCEPT","rework_cycle":1,"rework_reasons":[],"diff_lines":98,"files_changed":4,"session":"sess_abc123"}
```

### Tier: standard — MCP server unavailable

Gemini MCP was unreachable; Groq passed. Orchestrator degrades gracefully and accepts.

```json
{"ts":"2026-04-01T12:05:10Z","project":"claude-toolkit","plan":"2026-04-01-six-sigma-verification","step":4,"step_title":"Wire logger into Phase 2e","tier":"standard","gemini_verdict":"UNAVAILABLE","groq_verdict":"PASS","final_verdict":"ACCEPT","rework_cycle":0,"rework_reasons":[],"diff_lines":30,"files_changed":2,"session":"sess_abc123"}
```

---

## Writing the Log Entry — Bash Snippet

Use `jq -n --compact-output` to build and append a valid JSON line:

```bash
jq -n --compact-output \
  --arg     ts            "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg     project       "$(basename "$PWD")" \
  --arg     plan          "2026-04-01-six-sigma-verification" \
  --argjson step          1 \
  --arg     step_title    "Create verification JSONL logger" \
  --arg     tier          "standard" \
  --arg     gemini_verdict "PASS" \
  --arg     groq_verdict  "PASS" \
  --arg     thinking_verdict "null" \
  --arg     final_verdict "ACCEPT" \
  --argjson rework_cycle  0 \
  --argjson rework_reasons '[]' \
  --argjson diff_lines    42 \
  --argjson files_changed 3 \
  --arg     session       "${CLAUDE_SESSION_ID:-unknown}" \
  '{
    ts:             $ts,
    project:        $project,
    plan:           $plan,
    step:           $step,
    step_title:     $step_title,
    tier:           $tier,
    gemini_verdict: $gemini_verdict,
    groq_verdict:   $groq_verdict,
    thinking_verdict: (if $thinking_verdict == "null" then null else $thinking_verdict end),
    final_verdict:  $final_verdict,
    rework_cycle:   $rework_cycle,
    rework_reasons: $rework_reasons,
    diff_lines:     $diff_lines,
    files_changed:  $files_changed,
    session:        $session
  }' >> ~/.claude/logs/pdd-verify.jsonl
```

Ensure the log directory exists before writing:

```bash
mkdir -p ~/.claude/logs
```

---

## Orchestrator Checklist (Phase 2e)

1. Collect `gemini_verdict` and `groq_verdict` from verifier responses.
2. Determine `final_verdict` using the JUDGE table in SKILL.md Phase 2e.
3. Collect `rework_reasons` — concatenate Gemini `missing` list and Groq `violations` descriptions (empty when ACCEPT).
4. Get `diff_lines` and `files_changed`:
   ```bash
   git diff HEAD~1..HEAD | wc -l
   git diff --name-only HEAD~1..HEAD | wc -l
   ```
5. Append one JSONL line using the bash snippet above.
6. Each rework cycle appends a **new** line — never overwrite an existing entry.

---

## Plan-Level Audit Entry

After Phase 2.9 completes (or `/pdd audit` runs), append one `plan_audit` entry to `~/.claude/logs/pdd-verify.jsonl`:

```json
{
  "ts": "ISO8601 UTC",
  "type": "plan_audit",
  "project": "basename of $PWD",
  "plan": "plan filename without .md",
  "total_steps": 7,
  "completed_steps": 7,
  "base_commit": "abc1234",
  "head_commit": "def5678",
  "tests_total": 3,
  "tests_passed": 3,
  "gemini_completeness": "95%",
  "groq_scope_compliance": "100%",
  "unauthorized_count": 0,
  "compliance_rate": "95%",
  "verdict": "PASS",
  "session": "$CLAUDE_SESSION_ID"
}
```

### Field Descriptions

| Field | Type | Description |
|-------|------|-------------|
| `type` | string | Always `"plan_audit"` — distinguishes from step-level entries (which have no `type` field) |
| `total_steps` | integer | Total steps in plan |
| `completed_steps` | integer | Steps with status `done` |
| `base_commit` | string | Plan's base commit SHA (short) |
| `head_commit` | string | Current HEAD at audit time |
| `tests_total` | integer | Number of test commands re-run in Phase 2.9a |
| `tests_passed` | integer | Number that exited 0 |
| `gemini_completeness` | string | Overall completeness percentage from Gemini (or `"UNAVAILABLE"`) |
| `groq_scope_compliance` | string | Scope compliance percentage from Groq (or `"UNAVAILABLE"`) |
| `unauthorized_count` | integer | Number of unauthorized changes found by Groq |
| `compliance_rate` | string | Overall compliance rate |
| `verdict` | string | `PASS`, `NEEDS_WORK`, or `FAIL` |

### Bash Snippet — Plan Audit Entry

```bash
jq -n --compact-output \
  --arg     ts                   "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg     type                 "plan_audit" \
  --arg     project              "$(basename "$PWD")" \
  --arg     plan                 "{plan_filename_without_md}" \
  --argjson total_steps          {N} \
  --argjson completed_steps      {N} \
  --arg     base_commit          "{base_commit_sha}" \
  --arg     head_commit          "$(git rev-parse --short HEAD)" \
  --argjson tests_total          {N} \
  --argjson tests_passed         {N} \
  --arg     gemini_completeness  "{percentage}" \
  --arg     groq_scope_compliance "{percentage}" \
  --argjson unauthorized_count   {N} \
  --arg     compliance_rate      "{percentage}" \
  --arg     verdict              "{PASS|NEEDS_WORK|FAIL}" \
  --arg     session              "${CLAUDE_SESSION_ID:-unknown}" \
  '{ts:$ts,type:$type,project:$project,plan:$plan,total_steps:$total_steps,completed_steps:$completed_steps,base_commit:$base_commit,head_commit:$head_commit,tests_total:$tests_total,tests_passed:$tests_passed,gemini_completeness:$gemini_completeness,groq_scope_compliance:$groq_scope_compliance,unauthorized_count:$unauthorized_count,compliance_rate:$compliance_rate,verdict:$verdict,session:$session}' \
  >> ~/.claude/logs/pdd-verify.jsonl
```

### Example — Full Audit Pass

```json
{"ts":"2026-04-04T14:00:00Z","type":"plan_audit","project":"claude-toolkit","plan":"2026-04-04-pdd-post-execution-verification","total_steps":9,"completed_steps":9,"base_commit":"9342427","head_commit":"abc5678","tests_total":6,"tests_passed":6,"gemini_completeness":"100%","groq_scope_compliance":"100%","unauthorized_count":0,"compliance_rate":"100%","verdict":"PASS","session":"sess_abc123"}
```

### Example — Audit with Issues

```json
{"ts":"2026-04-04T15:30:00Z","type":"plan_audit","project":"my-api","plan":"2026-04-04-auth-migration","total_steps":5,"completed_steps":5,"base_commit":"def1234","head_commit":"ghi5678","tests_total":4,"tests_passed":3,"gemini_completeness":"80%","groq_scope_compliance":"90%","unauthorized_count":2,"compliance_rate":"75%","verdict":"NEEDS_WORK","session":"sess_def456"}
```
