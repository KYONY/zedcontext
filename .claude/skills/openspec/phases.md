# OpenSpec — Detailed Phases

> **Retry Protocol:** All phases follow the shared retry protocol (`.claude/skills/_shared/retry-protocol.md`).

---

## INIT Subcommand

Goal: install OpenSpec CLI (if needed) and initialize `openspec/` in the project.

### Step 1: Check prerequisites

```bash
which openspec || echo "NOT_INSTALLED"
```

If not installed:
```
AskUserQuestion: "OpenSpec CLI not found. Install it?"
  - "Yes, install globally" → npm install -g @fission-ai/openspec@latest
  - "Skip" → abort
```

### Step 2: Initialize

```bash
openspec init
```

This creates `openspec/` with specs/, changes/, AGENTS.md, project.md.

### Step 3: Enrich project.md with Serena context

```
mcp__serena__read_memory(memory_name="project-structure")
```

Append architecture summary to `openspec/project.md` (2-3 sentences about project structure, key modules, conventions).

### Step 4: Create initial KG entities (if KG available)

```python
# Parse project structure into components
mcp__memory__create_entities(entities=[
  {name: "component/<module1>", entityType: "Component",
   observations: ["Description: ...", "Path: src/<module1>/"]},
  # ... for each major module/component
])
```

If KG unavailable → skip, log "KG: skipped (server disabled)".

### Step 5: Save to Vector Memory

```
vm_store(
  content="Initialized OpenSpec in project [name]. Created openspec/ with specs, changes dirs. Project has N components.",
  memory_type="episode",
  tags=["openspec", "init"]
)
```

### Step 6: Show summary

```
OpenSpec Init: Complete
  Directory:  openspec/
  Artifacts:  project.md, AGENTS.md, specs/, changes/
  VM:         1 episode stored
  KG:         N component entities created | skipped
```

---

## PROPOSE Subcommand

Goal: create a memory-enriched change proposal.

Input: `$ARGUMENTS` after "propose" → `<idea>` (the feature/change description).

### Phase 1: CONTEXT (Memory Pre-Search)

#### 1.1 Vector Memory search (orchestrator, direct)

```
vm_search(query=<idea>, top_k=5)
vm_search(query="decisions " + <idea>, top_k=3, memory_type="lesson")
vm_search(query="architecture patterns", top_k=3, memory_type="pattern")
```

Collect relevant hits (past decisions, patterns, lessons).

#### 1.2 Serena memories (orchestrator, direct)

```
mcp__serena__list_memories()
# Read only relevant ones (by name match), max 2-3:
mcp__serena__read_memory(memory_name="project-structure")
mcp__serena__read_memory(memory_name="<relevant-to-idea>")  # if found
```

Extract concise architecture context (max 200 words).

#### 1.3 Knowledge Graph (orchestrator, direct)

```
mcp__memory__search_nodes(query=<idea>)
# If entities found:
mcp__memory__open_nodes(names=[...found entities...])
```

Extract: related features, specs, components, and their relations.

If KG unavailable → skip silently.

#### 1.4 Context synthesis

Combine all 3 sources into a structured block:

```markdown
## Memory Context

### Past Decisions
- [from VM lessons/patterns]

### Architecture
- [from Serena project-structure]

### Related Entities
- Feature: X (status: completed) — implements Spec Y
- Component: Z — affected by [features]

### Previous Lessons
- [from VM lessons related to this area]
```

#### 1.5 Brainstorming gate (optional)

If idea is vague (1-2 words, no clear scope):

```
AskUserQuestion: "This idea seems broad. Want to brainstorm alternatives first?"
  - "Yes, brainstorm" → chain to /brainstorming with idea, then use top recommendation
  - "No, proceed as-is" → continue
```

### Phase 2: CREATE (Proposal Artifacts)

#### 2.1 Read existing specs for context

```bash
ls openspec/specs/ 2>/dev/null
# Read relevant spec files that the new feature might interact with
```

#### 2.2 Create change directory

```bash
# Sanitize idea to kebab-case for dir name
mkdir -p openspec/changes/<feature-name>/specs
```

If directory already exists:
```
AskUserQuestion: "Change '<feature-name>' already exists. What to do?"
  - "Overwrite" → rm -rf and recreate
  - "Pick new name" → ask for name
  - "Continue existing" → skip creation, go to Phase 3
```

#### 2.3 Create artifacts

Orchestrator (Opus) creates 4 files, injecting memory context from Phase 1:

**proposal.md** — Why this change, scope, expected impact.
- Enriched with: past decisions (VM), architecture constraints (Serena), related features (KG)

**design.md** — Technical approach, alternatives considered.
- Enriched with: architectural patterns (VM), component relationships (KG), existing decisions

**tasks.md** — Implementation checklist with checkboxes.
- Structured as bite-sized steps (2-5 min each, compatible with `/writing-plans` granularity)
- Format: `- [ ] Task description`

**specs/** — Spec delta files (ADDED/MODIFIED/REMOVED).
- Format: GIVEN/WHEN/THEN requirements
- Reference existing specs from `openspec/specs/`

Write each file using the Write tool.

#### 2.4 Validate (if openspec validate is available)

```bash
openspec validate 2>/dev/null
```

If validation fails: show errors, attempt to fix, max 2 retries. Then ask user.

### Phase 3: REMEMBER (Persist to All 3 Memory Systems)

Launch 3 operations in parallel (one message, multiple tool calls):

#### 3a. Vector Memory — memory-saver agent

```
Task(
  subagent_type="memory-saver",
  model="haiku",
  description="VM: save proposal",
  prompt="""Save these memories:
1. Episode: "Proposed feature '<name>': <1-sentence summary>.
   Design: <key technical choice>. Tasks: N items.
   Memory context used: VM hits N, Serena Y/N, KG entities N."
   Tags: ["openspec", "propose", "<feature-tag>"]
2. Fact (if key decision made): "<decision> — because <rationale>"
   Tags: ["openspec", "decision", "<feature-tag>"]
"""
)
```

#### 3b. Serena — serena-updater agent

```
Task(
  subagent_type="serena-updater",
  model="haiku",
  description="Serena: update with proposal",
  prompt="""Using Serena MCP:
1. Read memory "project-structure"
2. Add entry for new feature proposal:
   - Feature: <name>, Status: proposed, Dir: openspec/changes/<name>/
   - Key specs: [list]
   - Components affected: [list]
3. Write updated memory.
"""
)
```

#### 3c. Knowledge Graph (orchestrator, direct)

```python
mcp__memory__create_entities(entities=[
  {name: "feature/<name>", entityType: "Feature",
   observations: ["Status: proposed", "Created: <date>", "Dir: openspec/changes/<name>/"]},
  {name: "spec/<name>/<spec>", entityType: "Spec",
   observations: ["Type: ADDED", "File: openspec/changes/<name>/specs/<file>"]},
  {name: "decision/<name>/<key-decision>", entityType: "Decision",
   observations: ["<rationale>", "Alternatives: <list>"]}
])

mcp__memory__create_relations(relations=[
  {from: "feature/<name>", to: "spec/<name>/<spec>", relationType: "implements"},
  {from: "feature/<name>", to: "component/<affected>", relationType: "modifies"},
  {from: "decision/<name>/<key-decision>", to: "feature/<name>", relationType: "part_of"}
])
```

If KG fails → log warning, continue.

### Propose Summary

```
OpenSpec Propose: <feature-name>
  Change dir:  openspec/changes/<name>/
  Artifacts:   proposal.md, design.md, tasks.md, specs/N files
  VM:          N memories stored
  Serena:      project-structure updated
  KG:          N entities + M relations created | skipped
  Next:        /openspec apply <name> | /writing-plans (refine tasks)
```

---

## APPLY Subcommand

Goal: execute tasks from a change proposal.

Input: `$ARGUMENTS` after "apply" → `<change-name>` (optional, if only one active change).

### Phase 0: LOAD

```
1. If <change-name> not provided → list openspec/changes/ (exclude archive/), pick or ask user
2. Read openspec/changes/<name>/tasks.md
3. Read openspec/changes/<name>/proposal.md (for context)
4. Read openspec/changes/<name>/design.md (for constraints)
5. Parse tasks.md → structured task list (checkbox items)
6. Count: total tasks, completed tasks
```

### Phase 1: CONTEXT

```
1. vm_search(query="implementation patterns " + <change-name>, top_k=3)
2. KG: mcp__memory__open_nodes(names=["feature/<change-name>"])
   → Get related specs, components, dependencies
3. If feature depends_on another feature → check its status
   → If dependency not completed: warn user, ask whether to proceed
```

### Phase 2: DELEGATE (Execution Handoff)

Convert tasks.md into plan format, then ask user:

```
AskUserQuestion: "How to execute N tasks from '<change-name>'?"
  Options:
  - "1. Batch execution" → chain to /pdd batch (batches of 3, review checkpoints)
  - "2. Subagent per task" → chain to /subagent-driven-development (fresh subagent + 2-stage review)
  - "3. Manual" → show task list, user executes manually
```

For batch/subagent options:
1. Create `openspec/changes/<name>/plan.md` — map tasks.md to plan format:
   - Include full task text, design constraints, spec requirements
   - Component context from KG (if available)
2. Invoke chosen skill with plan path

For manual: show formatted task list and stop.

### Phase 3: REMEMBER (after execution completes)

Launch parallel:

**3a. VM — memory-saver (haiku)**
```
Episode: "Applied feature '<name>': N/M tasks completed. Lessons: <key takeaways>."
Tags: ["openspec", "apply", "<feature-tag>"]
```

**3b. Serena — serena-updater (haiku)**
```
Update project-structure: feature status → "in_progress" or "completed"
```

**3c. KG (orchestrator)**
```
Update feature status observation.
Update Task entity statuses (pending → done).
```

### Apply Summary

```
OpenSpec Apply: <name>
  Tasks:       N total, M completed
  Execution:   batch | subagent | manual
  VM:          episode stored
  Serena:      status updated
  KG:          task statuses updated | skipped
  Next:        /openspec verify <name> | /openspec archive <name>
```

---

## ARCHIVE Subcommand

Goal: archive completed change, merge spec deltas into main specs.

Input: `$ARGUMENTS` after "archive" → `<change-name>`.

### Phase 1: ARCHIVE (CLI)

```
1. (Optional) openspec validate 2>/dev/null → if issues, warn user
2. Run: openspec archive
   Or manually: move openspec/changes/<name>/ to openspec/changes/archive/YYYY-MM-DD-<name>/
   And merge spec deltas from changes/<name>/specs/ into openspec/specs/
3. Verify: ls openspec/specs/ — confirm specs were merged
```

If `openspec archive` command is not available, perform manual archive:
```bash
date_prefix=$(date +%Y-%m-%d)
mkdir -p openspec/changes/archive
mv openspec/changes/<name> openspec/changes/archive/${date_prefix}-<name>
# Merge spec deltas manually (copy spec files to openspec/specs/)
```

### Phase 2: REMEMBER (Consolidation)

Launch 3 parallel:

**2a. VM — memory-saver (haiku)**
```
Episode: "Archived feature '<name>'. Duration: <proposed_date> → <archive_date>.
Specs merged: N. Components affected: [list]. Key lessons: [takeaways]."
Tags: ["openspec", "archive", "<feature-tag>"]

If lessons learned → also store as lesson type.
```

**2b. Serena — serena-updater (haiku)**
```
Update project-structure: mark feature as archived, update spec inventory.
If feature changed architecture: update architecture section.
```

**2c. KG (orchestrator)**
```
mcp__memory__add_observations(observations=[
  {entityName: "feature/<name>", contents: ["Status: archived", "Archived: <date>"]}
])
```

### Archive Summary

```
OpenSpec Archive: <name>
  Archived to: openspec/changes/archive/YYYY-MM-DD-<name>/
  Specs merged: N files into openspec/specs/
  VM:           episode stored
  Serena:       project-structure updated
  KG:           feature status → archived | skipped
  Next:         /openspec status
```

---

## VERIFY Subcommand

Goal: multi-model verification that implementation matches specs, design, and proposal.

Input: `$ARGUMENTS` after "verify" → `<change-name>` (optional, if only one active change).

### Phase 1: GATHER (Collect Verification Context)

#### 1.1 Load change artifacts

```
1. If <change-name> not provided → list openspec/changes/ (exclude archive/), pick or ask user
2. Read openspec/changes/<name>/proposal.md  (scope & intent)
3. Read openspec/changes/<name>/design.md    (technical approach)
4. Read openspec/changes/<name>/tasks.md     (implementation checklist)
5. Read openspec/changes/<name>/specs/       (all spec files — GIVEN/WHEN/THEN)
```

#### 1.2 Collect implementation evidence

```bash
# Get the diff of actual code changes (exclude openspec/ artifacts themselves)
git diff main..HEAD -- . ':!openspec/'
# If no diff against main, try finding the base commit from VM
```

If no git diff available (no commits yet), collect changed files manually:
```
1. Parse tasks.md for file paths mentioned
2. Read those files (current state)
3. Use file contents as implementation evidence
```

#### 1.3 Spec format validation (quick pre-check)

```bash
openspec validate 2>/dev/null
```

Or manually: scan spec files for GIVEN/WHEN/THEN format. If format errors found — report immediately, don't proceed to model verification (save API costs).

#### 1.4 Assemble verification payload

Create a structured context block for verifiers:

```markdown
## Change: <name>

### Proposal (intent & scope)
<proposal.md content, trimmed to essentials>

### Design (technical approach)
<design.md content>

### Specs (requirements)
<all spec files concatenated>

### Tasks (checklist)
<tasks.md with completion status>

### Implementation (code diff)
<git diff or file contents>
```

**Large payload handling:** If total context > 30KB, split by dimension:
- Completeness verifier gets: tasks.md + specs + diff
- Scope verifier gets: proposal.md + specs + diff
- Coherence verifier gets: design.md + specs + diff

### Phase 2: PARALLEL AUDIT (Multi-Model Verification)

Launch **all verifiers in parallel** (single message, multiple tool calls).

**Fallback chains:** Gemini→Mistral, Groq→Cerebras (see `skills/shared/fallback-chains.md`).

**Three independent model families** ensure truly independent verification — no single provider judges two dimensions.

**Verifier 1 — Gemini (Completeness)** | fallback: Mistral-large

Checks: are ALL requirements from specs and tasks implemented?

```
mcp__gemini__generate_text(
  prompt="OPENSPEC VERIFICATION — Completeness Check.

  You are verifying that an implementation fully satisfies its specification.

  TASKS (implementation checklist):
  {tasks.md content}

  SPECS (formal requirements — GIVEN/WHEN/THEN):
  {spec files content}

  IMPLEMENTATION (code diff or file contents):
  {diff}

  Check each item:
  1. Every task in tasks.md — is it implemented in the diff? Mark each: DONE / MISSING / PARTIAL
  2. Every spec requirement (GIVEN/WHEN/THEN) — is it satisfied by the code?
  3. Are there specs with no corresponding implementation?

  Respond in this EXACT format:
  VERDICT: PASS | REWORK
  TASKS: N/M completed
  SPECS: N/M satisfied
  MISSING: [list of unimplemented items, if any]
  PARTIAL: [list of partially implemented items, if any]
  NOTES: [brief explanation]",
  model="{fast_gemini}"
)
```

If Gemini fails → fallback to Mistral:
```
mcp__mistral__chat_completion(
  model="{default_mistral}",
  temperature=0.2,
  max_tokens=2000,
  messages=[{role: "user", content: <same prompt as above>}]
)
```

**Verifier 2 — Groq (Scope Discipline)** | fallback: Cerebras

Checks: does the implementation stay within the boundaries defined by proposal and specs?

```
mcp__groq__chat_completion(
  model="llama-3.3-70b-versatile",
  temperature=0.2,
  max_completion_tokens=2000,
  messages=[{
    role: "user",
    content: "OPENSPEC VERIFICATION — Scope Discipline Check.

    You are checking whether an implementation stays within its specified scope.

    PROPOSAL (defines scope & boundaries):
    {proposal.md content}

    SPECS (formal requirements — what SHOULD be changed):
    {spec files content}

    IMPLEMENTATION (what WAS actually changed):
    {diff}

    Check for scope violations:
    1. Files changed that are NOT mentioned in specs or proposal
    2. Features added that are NOT in any spec
    3. Refactoring or 'improvements' beyond what specs require
    4. Dependencies added without spec justification
    5. Config changes not covered by specs

    Respond in this EXACT format:
    VERDICT: PASS | REWORK
    IN_SCOPE: [list of changes that match specs]
    OUT_OF_SCOPE: [list of changes beyond specs, if any]
    NOTES: [brief explanation]"
  }]
)
```

If Groq fails → fallback to Cerebras:
```
mcp__cerebras__chat_completion(
  model="llama-3.3-70b",
  temperature=0.2,
  max_completion_tokens=2000,
  messages=[{role: "user", content: <same prompt as above>}]
)
```

**Verifier 3 — Mistral (Coherence)** | fallback: Gemini Pro

Checks: do proposal, design, specs, and code tell a consistent story? Mistral's reasoning strength makes it ideal for cross-artifact consistency analysis.

**Always runs** (not optional — coherence is a core verification dimension).

```
mcp__mistral__chat_completion(
  model="{default_mistral}",
  temperature=0.2,
  max_tokens=2000,
  messages=[{
    role: "user",
    content: "OPENSPEC VERIFICATION — Coherence Check.

    You are checking whether all artifacts of a change are internally consistent.

    PROPOSAL (why this change):
    {proposal.md}

    DESIGN (technical approach):
    {design.md}

    SPECS (formal requirements):
    {spec files}

    IMPLEMENTATION (actual code diff):
    {diff}

    Check for contradictions and drift:
    1. Does the design approach match what the code actually does?
    2. Do the specs align with the proposal's stated scope?
    3. Are there design decisions in code that contradict design.md?
    4. Do task descriptions match what was actually implemented?
    5. Are naming conventions consistent across all artifacts?

    Respond in this EXACT format:
    VERDICT: PASS | REWORK
    CONTRADICTIONS: [list of inconsistencies between artifacts, if any]
    DRIFT: [areas where implementation diverged from design]
    NOTES: [brief explanation]"
  }]
)
```

If Mistral fails → fallback to Gemini Pro:
```
mcp__gemini__generate_text(
  prompt=<same prompt as above>,
  model="{default_gemini}"
)
```

### Phase 2b: JUDGE (Verdict Matrix)

Parse all verifier responses and determine overall verdict:

| Completeness (Gemini) | Scope (Groq) | Coherence (Mistral) | Verdict |
|----------------------|-------------|--------------------|---------| 
| PASS | PASS | PASS | **ACCEPT** |
| PASS | REWORK | any | **REWORK** — remove out-of-scope changes |
| REWORK | PASS | any | **REWORK** — implement missing items |
| REWORK | REWORK | any | **REWORK** — both issues |
| any | any | REWORK | Add coherence issues to rework list |

**On ACCEPT:**

Show verification summary and suggest next step (`/openspec archive`).

**On REWORK:**

Show issues grouped by verifier:

```
OpenSpec Verify: <name> — REWORK NEEDED

Completeness (Gemini):
  - MISSING: task 3 "Add error handling for API timeout"
  - PARTIAL: spec auth/login.spec — THEN clause not fully covered

Scope (Groq):
  - OUT_OF_SCOPE: modified utils/logger.py (not in specs)
  - OUT_OF_SCOPE: added retry logic to http client (not specified)

Coherence (Mistral):
  - DRIFT: design.md says "polling", code implements "webhooks"
```

Then ask user:
```
AskUserQuestion: "How to proceed?"
  - "Fix issues" → list specific items to address
  - "Update specs" → specs were too narrow, update them to match implementation
  - "Ignore and archive" → proceed to archive despite issues
```

### Phase 3: REMEMBER (Persist Verification Results)

Launch parallel:

#### 3a. Vector Memory — memory-saver agent

```
Task(
  subagent_type="memory-saver",
  model="haiku",
  description="VM: save verification",
  prompt="""Save these memories:
1. Episode: "Verified feature '<name>': <ACCEPT|REWORK>.
   Completeness (Gemini): <PASS|REWORK>. Scope (Groq): <PASS|REWORK>. Coherence (Mistral): <PASS|REWORK>.
   Issues: <count>. Key findings: <1-2 sentences>."
   Tags: ["openspec", "verify", "<feature-tag>"]
2. If REWORK with recurring pattern → Lesson: "<pattern description>"
   Tags: ["openspec", "lesson", "<category>"]
"""
)
```

#### 3b. Knowledge Graph (orchestrator, direct)

```python
mcp__memory__add_observations(observations=[
  {entityName: "feature/<name>",
   contents: ["Verified: <date>", "Verdict: <ACCEPT|REWORK>",
              "Completeness: <verdict>", "Scope: <verdict>"]}
])
```

If KG fails → log warning, continue.

### Verify Summary

```
OpenSpec Verify: <name>
  Verdict:       ACCEPT | REWORK
  Completeness:  PASS | REWORK (Gemini) — N/M tasks, N/M specs
  Scope:         PASS | REWORK (Groq → Cerebras) — N in-scope, M out-of-scope
  Coherence:     PASS | REWORK (Mistral → Gemini Pro) — N contradictions, M drifts
  VM:            episode stored
  KG:            verification recorded | skipped
  Next:          /openspec archive <name> | fix issues
```

---

## STATUS Subcommand

Goal: show current state enriched with memory context.

### Step 1: OpenSpec state

```bash
ls openspec/changes/ 2>/dev/null | grep -v archive
ls openspec/changes/archive/ 2>/dev/null
ls openspec/specs/ 2>/dev/null
```

### Step 2: KG enrichment (if available)

```
mcp__memory__search_nodes(query="feature")
```

Get all Feature entities with statuses.

### Step 3: VM enrichment

```
vm_search(query="openspec", top_k=5)
```

Get recent episodes.

### Step 4: Combined view

```
OpenSpec Status
  Active changes:  [list from changes/]
  Archived:        N features
  Specs:           N spec files
  KG features:     [list with statuses]
  Recent activity: [from VM episodes]
```

---

## ONBOARD / SYNC (v1.1 — Stubs)

### ONBOARD

Currently: direct passthrough to OpenSpec CLI if supported.
```bash
openspec onboard 2>/dev/null || echo "Not supported in this version"
```

Future (v1.1): Serena code analysis → auto-generate specs → KG entity creation.

### SYNC

Currently: direct passthrough to OpenSpec CLI if supported.
```bash
openspec sync 2>/dev/null || echo "Not supported in this version"
```

Future (v1.1): Serena symbol comparison → drift detection → spec update proposals.
