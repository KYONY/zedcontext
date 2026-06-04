# Memory Strategy & Integration Reference

## What is saved

| Phase | Memory Type | Content | Tags |
|-------|-------------|---------|------|
| START | `episode` | DEV START: task, branch, base, approach | `["dev", "start", branch]` |
| DONE | `episode` | DEV COMPLETE: task, files, scope result, duration | `["dev", "complete", branch]` |
| DONE | `lesson` | Scope creep details (if found) | `["dev", "scope-creep", categories]` |
| DONE | `pattern` | Recurring scope creep pattern (if 2+ times) | `["dev", "scope-creep", "recurring"]` |
| DONE | `fact` | Architecture change (if significant) | `["dev", "architecture", domain]` |

## Self-Improvement Loop

```
/dev start → vm_search (past experience) → show lessons
  ↓
... work ...
  ↓
/dev check → vm_search (scope patterns) → informed audit
  ↓
/dev done → vm_store (episode + lesson) → available for next session
```

Each session improves the next through accumulated lessons in Vector Memory.

## Sub-Agent Guardrails

| Agent | Model | max_turns | Soft limit | Phase |
|-------|-------|-----------|------------|-------|
| Gemini auditor | gemini (MCP) | N/A | single call | CHECK |
| Sonnet auditor+judge | sonnet | 15 | 10-12 | CHECK |
| Sonnet fixer | sonnet | 15 | 10-12 | CHECK --fix |
| Haiku memory saver | haiku | 7 | 4-5 | DONE |

All sub-agents follow conventions from `ORCHESTRATOR-GUARDRAILS.md`.

## Integration with Other Skills

| Skill | Integration |
|-------|-------------|
| `/check-scope` | CHECK phase delegates audit logic; standalone use also works |
| `/writing-plans` | START can recommend; plan Goal → session intent |
| `/pdd batch` | Works inside a dev session |
| `/test-driven-development` | TDD approach in START |
| `/verification-before-completion` | DONE phase verification logic |
| `/commit` | DONE phase commit logic |
| `/pre-compact` | Session file survives /compact; vm_search restores context |
