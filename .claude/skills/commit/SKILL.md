---
name: commit
description: "Smart commit with auto-generated message, security check, conventional format. Use when committing code changes, saving work to git, or when user says commit, /commit, save changes. Handles staging, message generation, and secret detection."
user_invocable: true
model: sonnet
effort: low
argument-hint: "[optional commit message]"
allowed-tools: "Bash, Read, Grep, Glob"
tier: workflow
tools_used: [Bash, Read, Grep, Glob]
rules_consulted: []
produces: [commit]
---

# Smart Commit

Intelligent commit with auto-generated message.

## Input

`$ARGUMENTS` — optional commit message. If not provided — generate automatically.

## Steps

### Step 1 — Analyze changes (in parallel)

Run simultaneously:
- `git status` — check for changes
- `git diff` — view unstaged changes
- `git diff --cached` — view staged changes
- `git log --oneline -5` — recent commits (for message style)

If no changes — inform and stop.

### Step 2 — Security check

Secrets in git history are nearly impossible to fully remove and can lead to compromised credentials. Review files for:
- `.env`, `.env.*` — stop and warn
- `credentials.json`, `*_key.json`, `*.pem` — stop and warn
- Files with `password`, `secret`, `token` in their name — warn

If a potentially dangerous file is found — **stop, explain the risk, and do not commit until resolved**.

### Step 3 — Generate message

**If `$ARGUMENTS` is provided** — use as commit message.

**If not** — generate based on diff:
- Format: `type(scope): description`
- Types: `feat`, `fix`, `refactor`, `docs`, `chore`, `test`, `style`
- Scope: folder or module
- Subject: what changed (in English, up to 72 characters)
- Body (for non-trivial changes): explain **why** the change was made, not just what — intent matters more than a diff summary

**Examples:**
```
feat(auth): add JWT token refresh endpoint

Tokens were expiring mid-session causing silent logouts.
```
```
fix(parser): handle empty input without panic
```
```
chore(deps): bump ruff to 0.9.x
```

### Step 4 — Commit

1. Stage files **by name** (NOT `git add -A`):
   - Group logically related files
   - If changes span different scopes — ask whether to split into multiple commits
2. `git commit -m "[message]"` (use HEREDOC for multiline)
3. Show result: `git log --oneline -1`

### Error handling

- **Pre-commit hook fails** — read the error, fix the issue, re-stage, create a NEW commit (do not --amend)
- **Merge conflicts in index** — inform the user, do not attempt to commit
- **Partially staged files** — warn and ask whether to commit staged-only or stage everything

## Conventions

- Commit message language: **English**
- **NO** Co-Authored-By
- Do not push automatically (commit only)

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
