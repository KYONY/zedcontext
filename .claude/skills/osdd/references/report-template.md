# OSDD Report: {feature name}

> Completed: {date} | Duration: {total time} | Branch: {branch}

## Summary

{1-3 sentences: what was built and why}

## Phases

| Phase | Status | Duration | Notes |
|-------|--------|----------|-------|
| Init | OK | {time} | |
| Discovery | OK | {time} | {N questions, M sections} |
| Spec | OK | {time} | {artifact count} |
| Plan | OK | {time} | {N steps} |
| Execute | OK | {time} | {N steps, M reworks} |
| Reflect | OK | {time} | {N cycles} |
| De-slop | OK/SKIP | {time} | {N lines removed or "clean"} |
| Verify | PASS | {time} | {verdict details} |

## Quality Metrics

- **Steps:** {total} total, {first_pass}% first-pass acceptance
- **Reworks:** {count} ({reasons summary})
- **Reflect cycles:** {count} total across all steps
- **Verification:** {final verdict} ({model verdicts})

## Resource Utilization

| Provider | Calls | Input Tokens | Output Tokens |
|----------|-------|-------------|--------------|
| Groq | {N} | {N} | {N} |
| Cerebras | {N} | {N} | {N} |
| Gemini | {N} | {N} | {N} |
| Mistral | {N} | {N} | {N} |
| **Total** | {N} | {N} | {N} |

> Aggregated from `~/.claude/logs/*.jsonl` for this session timeframe.

## Files Changed

{git diff --stat output}

## Key Decisions

{from session.md decisions log}

## Improvement Suggestions

{Based on rework patterns, model disagreements, pipeline friction}
