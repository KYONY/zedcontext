---
name: dev
description: "Development session manager — tracks task intent, progress, scope, memory. Subcommands: start/check/status/done."
user_invocable: true
argument-hint: "<task description> | check | status [--all] | done [commit message]"
model: opus
effort: auto
tier: tool
tools_used: [Bash, Read, Write, Edit, Task, AskUserQuestion, mcp__gemini, mcp__mistral, mcp__vector-memory]
rules_consulted: [memory-rules, no-placeholders-in-prompts, graceful-degradation, mcp-health-check]
produces: [memory-write, commit]
---

# /dev — Development Session Manager

> v1.0.0 | Full dev lifecycle: intent → work → check → commit → memory

Manages a dev session from start to commit. Captures task intent, tracks progress across branches, integrates with `/check-scope` for scope creep verification, saves experience to Vector Memory for self-improvement.

## Subcommands

```
/dev <task description>     START — capture intent, base commit, search for past experience
/dev check                  CHECK — scope check (delegates to /check-scope logic)
/dev check --fix            CHECK+FIX — scope check + fix out-of-scope changes
/dev status                 STATUS — current task progress
/dev status --all           STATUS ALL — all active sessions across all branches
/dev done                   DONE — verify + scope check + commit + memory
/dev done <commit message>  DONE — with specified commit message
```

Parsing `$ARGUMENTS`:
- Starts with `check` → CHECK
- Starts with `status` → STATUS
- Starts with `done` → DONE
- Otherwise → START (everything remaining = task description)

---

## Storage: `.claude/dev-sessions/`

Each branch gets a separate file. Branch name sanitized: slashes → dashes.

```
.claude/dev-sessions/
├── feature-auth-login.md      ← branch: feature/auth-login
├── fix-header-layout.md       ← branch: fix/header-layout
└── main.md                    ← branch: main
```

**File format:**

```markdown
# Dev Session

**Branch:** feature/auth-login
**Started:** 2026-02-18T15:30
**Base commit:** abc1234def
**Intent:** Add OAuth2 login to the app
**Approach:** Quick | Plan | TDD
**Status:** IN_PROGRESS | CHECKING | DONE

## Previous Experience
- [vm_search result, if found]

## Progress
- [x] Task started (15:30)
- [ ] Implementation
- [ ] Scope check
- [ ] Tests pass
- [ ] Committed

## Scope Check Results
[filled after /dev check]

## Notes
[optional — notes during work]
```

---

## START: `/dev <task description>`

### Steps

1. **Determine branch:**
   ```bash
   git branch --show-current
   ```

1.5. **Check project initialization:**
   - If `.claude/` directory does not exist:
     - Output: "Project not initialized. Run `toolkit setup` in terminal first."
     - Stop execution.

2. **Check if there is an active session for this branch:**
   - If `.claude/dev-sessions/{branch}.md` exists and Status = IN_PROGRESS:
     - AskUserQuestion: "Active session exists for `{branch}`: '{intent}'. What to do?"
       - "Resume existing session"
       - "Override with new task"
       - "Cancel"
   - If Status = DONE — can create a new one

3. **Save base state:**
   ```bash
   git rev-parse HEAD        # → base_commit
   git status --short        # → initial state
   ```

4. **Search for past experience (in parallel):**
   ```
   vm_search(query="{task description}", top_k=5)
   ```
   Filter results: look for episodes from similar tasks, lessons from scope creep.
   If relevant results found — show to the user:
   ```
   Previous experience:
   - "DEV: similar task (2026-02-15)" — 2 scope issues found (DOCSTRING, ABSTRACTION)
   - "LESSON: when working with auth — don't touch existing middleware"
   ```

5. **Choose approach:**
   AskUserQuestion: "How to approach this task?"
   - "Quick (code directly)" — start working immediately
   - "Plan first" — recommend /writing-plans
   - "TDD" — remind about /test-driven-development rules

6. **Create session file:**
   - Create `.claude/dev-sessions/` directory if it doesn't exist
   - Write session file with all fields

7. **Save to Vector Memory:**
   ```
   vm_store(
     content="DEV START: {task description}. Branch: {branch}. Base: {base_commit}. Approach: {approach}.",
     memory_type="episode",
     tags=["dev", "start", "{sanitized-branch}"]
   )
   ```

8. **Output summary:**
   ```
   Dev session started
   Branch: feature/auth-login
   Base commit: abc1234
   Approach: Quick

   Work on the task. Available:
   - /dev check  — scope check
   - /dev status — progress
   - /dev done   — verify + commit
   ```

---

## CHECK: `/dev check [--fix]`

### Steps

1. **Read session file** for the current branch:
   - `git branch --show-current` → branch
   - Read `.claude/dev-sessions/{branch}.md`
   - If file doesn't exist → "No active dev session. Run `/dev <task>` first."

2. **Get diff from base commit:**
   ```bash
   git diff {base_commit}..HEAD
   ```
   Plus unstaged:
   ```bash
   git diff
   ```
   Combine for the full picture.

3. **Search for scope creep patterns from memory:**
   ```
   vm_search(query="scope creep patterns {task keywords}", memory_type="lesson", top_k=3)
   ```
   Pass found patterns into the audit prompt as additional context.

4. **Dual-model audit** (logic from `/check-scope`):

   **4a. Gemini Auditor** (fallback: Mistral-large per `skills/shared/fallback-chains.md`):
   Use `mcp__gemini__gemini_analyze`:
   - Prompt: scope creep detection with task intent + diff
   - Additional context: known patterns from vm_search
   - Output: JSON array findings
   - If Gemini fails → try `mcp__mistral__chat_completion` with equivalent prompt

   **4b. Sonnet Auditor + Judge:**
   ```
   Task(
     subagent_type="general-purpose",
     model="sonnet",
     max_turns=15,
     description="Scope audit + judge",
     prompt="""
     [Full prompt from /check-scope SKILL.md — Phase 2b]

     Additional context — known scope creep patterns from past sessions:
     {vm_search_results}

     ---
     GUARDRAILS: Aim to complete in 10-12 turns.

     ---
     **Status:** COMPLETE | PARTIAL
     **Summary:** [what was done]
     """
   )
   ```

5. **Update session file:**
   - Fill in the "Scope Check Results" section
   - Update Progress: `- [x] Scope check`

6. **Show report** (format from /check-scope)

7. **If `--fix`** and there are findings:
   - AskUserQuestion: "Fix N out-of-scope changes?"
     - "Fix all HIGH+MEDIUM"
     - "Fix only HIGH"
     - "Skip"
   - Run Sonnet fixer sub-agent (logic from /check-scope Phase 4)

---

## STATUS: `/dev status [--all]`

### `/dev status` (current branch)

1. Read session file for the current branch
2. If none exists → "No active dev session."
3. Show:
   ```
   ## Dev Session: feature/auth-login

   Intent: Add OAuth2 login to the app
   Approach: Quick
   Started: 2026-02-18T15:30
   Base: abc1234

   ### Progress
   - [x] Task started
   - [x] Implementation
   - [ ] Scope check
   - [ ] Tests pass
   - [ ] Committed

   ### Changes since base
   5 files changed, +120 insertions, -15 deletions
    src/auth/login.ts       | 45 +++++++
    src/auth/callback.ts    | 30 +++++++
    src/components/Header.ts| 15 +++--
    tests/auth/login.test.ts| 25 +++++++
    package.json            |  5 +-
   ```

### `/dev status --all`

1. Read all files in `.claude/dev-sessions/`
2. For each, show a 1-line summary:
   ```
   ## Active Dev Sessions

   | Branch | Intent | Started | Status |
   |--------|--------|---------|--------|
   | feature/auth-login | Add OAuth2 login | 15:30 | IN_PROGRESS |
   | fix/header-layout | Fix header on mobile | 14:00 | CHECKING |
   ```

---

## DONE: `/dev done [commit message]`

### Steps

1. **Read session file** for the current branch
   - If none exists → "No active dev session."

2. **Auto scope check** (if not done yet):
   - Check whether "Scope check" is marked in Progress
   - If not → automatically run the CHECK flow (Phase 4 audit)
   - If HIGH findings found → show them, ask whether to fix

3. **Verification:**
   - Determine project type (Python/TypeScript/etc) and run appropriate checks:
     - Python: `ruff check`, `pyright`, `pytest`
     - TypeScript: `tsc --noEmit`, `npm test`
     - General: `git diff --check` (whitespace errors)
   - If tests/linters fail → show output, do NOT commit
   - Update Progress: `- [x] Tests pass` (or leave unchecked)

4. **Commit:**
   - If commit message is provided in arguments → use it
   - If not → generate based on diff (conventional format: `type(scope): description`)
   - Show message + file list → AskUserQuestion: "Commit?"
     - "Yes, commit"
     - "Edit message" → ask for new message
     - "Cancel"
   - Stage files by name (NOT `git add -A`)
   - `git commit`
   - Update Progress: `- [x] Committed`

5. **Vector Memory — save experience:**

   Run Haiku sub-agent to save:
   ```
   Task(
     subagent_type="general-purpose",
     model="haiku",
     max_turns=7,
     description="Dev memory save",
     prompt="""
     Save development session results to Vector Memory.

     Session data:
     - Task: {intent}
     - Branch: {branch}
     - Duration: {started → now}
     - Files changed: {N} (+{additions}/-{deletions})
     - Scope check: {CLEAN or N findings with categories}
     - Approach: {approach}

     Store the following:

     1. ALWAYS store episode:
        vm_store(
          content="DEV COMPLETE: {intent}. Branch: {branch}. Files: {N} (+{add}/-{del}). Scope: {result}. Approach: {approach}. Duration: {duration}.",
          memory_type="episode",
          tags=["dev", "complete", "{sanitized-branch}"]
        )

     2. IF scope check found issues — store lesson:
        vm_store(
          content="SCOPE CREEP in '{intent}': {list each finding with category and description}. Avoid these patterns in similar tasks.",
          memory_type="lesson",
          tags=["dev", "scope-creep", "{categories found}"]
        )

     3. IF this is the 2nd+ similar scope creep (check with vm_search first) — store pattern:
        vm_store(
          content="RECURRING PATTERN: {category} scope creep occurs in {task type} tasks. AI consistently {description of pattern}.",
          memory_type="pattern",
          tags=["dev", "scope-creep", "recurring", "{category}"]
        )

     ---
     GUARDRAILS: Aim to complete in 4-5 turns.

     ---
     **Status:** COMPLETE | PARTIAL
     **Summary:** [what was saved]
     """
   )
   ```

6. **Update session file:**
   - Status → DONE
   - All Progress items → checked

7. **Output summary:**
   ```
   Dev session complete

   Branch: feature/auth-login
   Commit: abc1234 feat(auth): add OAuth2 login flow
   Files: 5 changed (+120/-15)
   Scope: CLEAN (or: 1 issue found and fixed)
   Memory: episode saved, lesson saved
   Duration: 35 min
   ```

---

## Error Handling

| Situation | Behavior |
|-----------|----------|
| No active session for branch | "No active dev session. Run `/dev <task>` first." |
| Session file corrupted | Show warning, offer to override |
| Diff too large (>50KB) | Warning, suggest `--staged` flag for check |
| Gemini MCP unavailable | Sonnet solo audit, note in report |
| Tests fail during DONE | Show output, do NOT commit, keep session IN_PROGRESS |
| No changes to commit | "No changes since base commit. Nothing to commit." |
| vm_store fails | Continue, show warning |

---

Read `references/memory-strategy.md` for: what is saved per phase, self-improvement loop, sub-agent guardrails, and integration with other skills.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
