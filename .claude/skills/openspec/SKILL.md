---
name: openspec
description: "Spec-driven development with OpenSpec CLI + memory systems (VM, Serena, KG). Use when planning features, creating proposals, or managing spec lifecycle. Subcommands: init, propose, apply, archive, verify, status."
argument-hint: "<subcommand> [args]"
context: fork
model: opus
effort: xhigh
tier: workflow
tools_used: [Bash, Read, Write, Edit, Task, AskUserQuestion, mcp__gemini, mcp__groq, mcp__memory, mcp__mistral, mcp__serena, mcp__vector-memory]
rules_consulted: [memory-rules, serena-delegation, mcp-health-check, graceful-degradation, phase-orchestration, no-placeholders-in-prompts]
inherits_consultations_from: [pdd, subagent-driven-development]
produces: [spec-artifact, memory-write]
---

# /openspec — Spec-Driven Development with Memory

> v1.1.0 | OpenSpec CLI wrapper + VM + Serena + Knowledge Graph + Multi-Model Verify
>
> **For full end-to-end pipeline** (discovery → spec → execute → reflect → verify → archive), use `/osdd`.

## Input

```
/openspec <subcommand> [args]

Subcommands:
  init                     One-time setup: install CLI + create openspec/
  propose <idea>           Create memory-enriched change proposal
  apply [change-name]      Execute tasks (delegates to /pdd batch or /sdd)
  archive <change-name>    Archive completed change, merge specs, consolidate memory
  verify [change-name]     Validate specs for correctness
  status                   Current state + memory context
```

`$ARGUMENTS` contains subcommand and args.

---

## Subcommand Routing

Parse `$ARGUMENTS`:
- First word → subcommand
- Remainder → args
- Empty → default to `status`

| Input | Subcommand | Phases | Memory |
|-------|-----------|--------|--------|
| `init` | INIT | setup | VM + KG |
| `propose <idea>` | PROPOSE | context → create → remember | VM + Serena + KG |
| `apply [name]` | APPLY | load → context → delegate → remember | VM + Serena + KG |
| `archive <name>` | ARCHIVE | archive → remember | VM + Serena + KG |
| `verify [name]` | VERIFY | gather → audit → judge → remember | VM + KG |
| `status` | STATUS | query | VM + KG (read-only) |

Read `phases.md` for detailed instructions before executing any subcommand.

---

## Prerequisites Check (every invocation)

Run before routing to any subcommand:

```bash
which openspec || echo "NOT_INSTALLED"
```

If not installed AND subcommand is `init`:
- Offer: `npm install -g @fission-ai/openspec@latest`

If not installed AND subcommand is NOT `init`:
- Error: "OpenSpec CLI not found. Run `/openspec init` first."

```bash
ls openspec/ 2>/dev/null || echo "NOT_INITIALIZED"
```

If not initialized AND subcommand is NOT `init`:
- Error: "openspec/ directory not found. Run `/openspec init` first."

For `propose`: verify change name doesn't already exist in `openspec/changes/`.
For `apply`/`archive`/`verify`: verify change directory exists in `openspec/changes/`.

---

## Subcommand Summaries

### INIT

One-time setup. Sequential steps (not phased):
1. Install CLI if missing
2. `openspec init`
3. Enrich `project.md` with Serena architecture context
4. Create KG Component entities from project structure
5. Store init episode in VM

### PROPOSE

Create a change proposal enriched with project memory. 3 phases:
- **Phase 1: CONTEXT** — Search VM (decisions, patterns, lessons), read Serena (architecture), query KG (related entities). Synthesize into context block.
- **Phase 2: CREATE** — Create `openspec/changes/<name>/` with proposal.md, design.md, tasks.md, specs/. All artifacts enriched with memory context from Phase 1.
- **Phase 3: REMEMBER** — Parallel: VM (episode + facts), Serena (project-structure update), KG (Feature + Spec + Decision entities + relations).

### APPLY

Execute tasks from a change proposal. Delegates to existing execution skills:
- **Phase 0: LOAD** — Read change artifacts (tasks.md, proposal.md, design.md)
- **Phase 1: CONTEXT** — VM search for implementation patterns, KG for dependencies
- **Phase 2: DELEGATE** — AskUserQuestion: batch (/pdd batch) / subagent (/subagent-driven-development) / manual
- **Phase 3: REMEMBER** — Parallel memory save (VM + Serena + KG)

### ARCHIVE

Archive completed change, merge spec deltas:
- **Phase 1: ARCHIVE** — Run `openspec archive` or manual move + merge
- **Phase 2: REMEMBER** — Parallel: VM (completion episode), Serena (architecture update), KG (status → archived)

### VERIFY

Multi-model verification that implementation matches specs, design, and proposal. 3 phases + judge:
- **Phase 1: GATHER** — Load change artifacts (proposal, design, tasks, specs), collect code diff, run format pre-check, assemble verification payload
- **Phase 2: AUDIT** — Parallel 3-model verification across independent model families: Gemini (completeness — all tasks/specs implemented?), Groq (scope — nothing beyond specs?, fallback: Cerebras), Mistral (coherence — artifacts consistent?, fallback: Gemini Pro)
- **Phase 2b: JUDGE** — Verdict matrix: all PASS → ACCEPT, any REWORK → aggregate issues, ask user how to proceed (fix / update specs / ignore)
- **Phase 3: REMEMBER** — Parallel: VM (verification episode + lessons), KG (verification status on feature entity)

### STATUS

Current state with memory enrichment:
- List active changes from `openspec/changes/`
- KG: feature graph with statuses
- VM: recent openspec episodes

---

## Output Format

After every subcommand, show:

```
OpenSpec [subcommand]: [change-name]
  Change dir:  openspec/changes/[name]/
  Artifacts:   [list of created/modified files]
  VM:          [N memories stored | skipped | failed]
  Serena:      [what was updated | skipped | failed]
  KG:          [N entities + M relations | skipped (disabled) | failed]
  Next:        [suggested next command]
```

---

## Error Handling

| Situation | Behavior |
|-----------|----------|
| OpenSpec CLI not installed | Offer to install (init) or error (other subcommands) |
| `openspec/` dir missing | Offer to run init or error |
| KG server unavailable | Continue without KG, note "KG: skipped" in summary |
| VM unavailable | Continue without VM, note in summary |
| Serena unavailable | Continue without Serena, note in summary |
| All 3 memory systems fail | Continue with CLI only, warn user |
| `openspec validate` fails | Show errors, AskUserQuestion: fix or proceed |
| tasks.md empty/missing | AskUserQuestion: create manually or re-propose |
| Change dir exists (propose) | AskUserQuestion: overwrite / new name / continue |
| Dependency not completed (apply) | Warn user, ask whether to proceed |

### Retry Protocol

Per shared protocol (`.claude/skills/_shared/retry-protocol.md`):
- Level 1: Task() calls → retry once on failure
- Level 2: MCP operations → retry once within agents
- Memory failures never block pipeline

---

## Memory Integration Summary

| Subcommand | Before (Context) | After (Persist) |
|------------|------------------|-----------------|
| init | — | VM: episode, KG: Component entities |
| propose | VM: decisions, patterns, lessons. Serena: architecture. KG: related entities | VM: episode + facts. Serena: project-structure. KG: Feature + Spec + Decision |
| apply | VM: implementation patterns. KG: dependencies | VM: episode + lessons. Serena: status update. KG: task statuses |
| archive | — | VM: completion episode. Serena: architecture snapshot. KG: status → archived |
| verify | — | VM: verification episode + lessons. KG: verification status |
| status | VM: recent episodes. KG: feature graph | — (read-only) |

KG schema reference: `references/kg-schema.md`.

---

## Sub-Agent Usage

| Phase | Agent | Model | max_turns | Purpose |
|-------|-------|-------|-----------|---------|
| propose/Phase 1 | _(orchestrator)_ | opus | — | Memory pre-search |
| propose/Phase 2 | _(orchestrator)_ | opus | — | Create artifacts |
| propose/Phase 3a | memory-saver | haiku | 5 | VM: episode + facts |
| propose/Phase 3b | serena-updater | haiku | 7 | Serena: project-structure |
| propose/Phase 3c | _(orchestrator)_ | opus | — | KG: entities + relations |
| apply/Phase 2 | _(delegation)_ | — | — | Chain to /pdd batch or /sdd |
| apply/Phase 3 | memory-saver + serena-updater | haiku | 5/7 | Parallel memory save |
| archive/Phase 2 | memory-saver + serena-updater | haiku | 5/7 | Parallel memory save |
| verify/Phase 2 | _(orchestrator)_ | opus | — | Gemini + Groq + Mistral API calls (parallel) |
| verify/Phase 3 | memory-saver | haiku | 5 | VM: verification episode + lessons |
| verify/Phase 3 | _(orchestrator)_ | opus | — | KG: verification status |

No new agents needed. Reuses: `memory-saver`, `serena-updater`.

KG operations done by orchestrator directly (simple API calls, no agent overhead).

---

## Integration

- **`/brainstorming`** — Chain before `propose` when idea is vague
- **`/writing-plans`** — Chain after `propose` to refine tasks.md into granular steps
- **`/pdd batch`** — Execute tasks from `apply` in batches with review checkpoints
- **`/subagent-driven-development`** — Execute tasks with fresh subagent per task + 2-stage review
- **`/actualize`** — Chain after `archive` to sync full project state
- **`/verification-before-completion`** — Final verification after `apply` completes
- **`/check-scope`** — Check for scope creep after `apply`

## Self-Improvement

Each run builds project knowledge:
- **propose**: past decisions and patterns inform new proposals
- **apply**: lessons from implementation improve future task quality
- **archive**: accumulated specs become the project's living documentation
- **KG**: entity graph grows, enabling increasingly rich context queries

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions.
