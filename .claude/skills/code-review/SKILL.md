---
name: code-review
description: "Comprehensive 5-dimension code review and architecture analysis. Use when reviewing a PR, evaluating code quality, or auditing architecture. Not for scope creep detection (use check-scope) or linting (use check)."
effort: high
user_invocable: true
argument-hint: "[--with-groq] [path or scope]"
tier: workflow
tools_used: [Read, Bash, Glob, Grep, mcp__groq, mcp__cerebras, mcp__mistral, mcp__github_models]
rules_consulted: [mcp-health-check, graceful-degradation, no-placeholders-in-prompts]
produces: [none]
---

**Pre-flight model resolution:** follow `skills/shared/preflight-resolution.md`

Perform a comprehensive code review and architecture analysis of the current implementation.

**Options:**
- `--with-groq` — enable Groq/Llama cross-model review (Step 6)
- `--with-openai` — enable OpenAI GPT-4.1 cross-model review via GitHub Models (Step 6b). Independent non-Anthropic, non-OSS perspective. High tier — 50 RPD cap, so reserve for important PRs.

## Review Process

### 1. Code Quality Analysis
- Run linters (ruff, pyright, pylint) on all Python files in app/
- Check for code smells, anti-patterns, and potential bugs
- Verify type hints coverage and correctness

### 2. Architecture Review
Analyze the project structure and evaluate:
- **Separation of Concerns**: Are responsibilities properly divided?
- **SOLID Principles**: Single responsibility, Open/closed, Liskov substitution, Interface segregation, Dependency inversion
- **Design Patterns**: Are patterns used appropriately?
- **Dependency Management**: Are dependencies injected properly? Is there tight coupling?

### 3. Maintainability Assessment
Evaluate:
- Code readability and documentation
- Test coverage and testability
- Configuration management
- Error handling consistency
- Logging practices

### 4. Extensibility Analysis
Check how easy it is to:
- Add new tools to the agent
- Add new API endpoints
- Change LLM provider
- Add new features without modifying existing code

### 5. Security Review
- Environment variables handling
- API key management
- Input validation
- Error message exposure

## Output Format

Provide a structured report:

```
## Code Quality Score: X/10

### Strengths
- [List positive aspects]

### Issues Found
| Severity | File | Issue | Recommendation |
|----------|------|-------|----------------|
| HIGH/MEDIUM/LOW | path/to/file.py | Description | How to fix |

### Architecture Assessment
- Current architecture diagram (text-based)
- Identified problems
- Improvement suggestions

### Recommended Refactoring
1. [Priority 1 change]
2. [Priority 2 change]
...

### Action Items
- [ ] Immediate fixes (blocking issues)
- [ ] Short-term improvements
- [ ] Long-term refactoring suggestions
```

Focus on actionable improvements that will make the codebase easier to maintain and extend.

---

### 6. Cross-Model Review (optional, `--with-groq`)

Skip this step unless `--with-groq` was passed.

After completing steps 1-5, send the diff and your review findings to Groq/Llama for an independent second opinion:

```
mcp__groq__chat_completion(
  model="{critic_groq}",
  temperature=0.3,
  max_completion_tokens=2000,
  messages=[{
    role: "user",
    content: "You are a senior code reviewer (Llama 4 Maverick). Another reviewer already analyzed this code.
    Your job: find issues they MISSED, challenge findings you disagree with.

    ## Diff
    {diff}

    ## Primary Review Findings
    {issues table + architecture assessment from steps 1-5}

    Return JSON:
    {
      \"missed_issues\": [{\"file\": \"...\", \"severity\": \"HIGH|MEDIUM|LOW\", \"issue\": \"...\", \"recommendation\": \"...\"}],
      \"disagreements\": [{\"original_finding\": \"...\", \"counter_view\": \"...\"}],
      \"confirmed_critical\": [\"issues from primary review that are definitely correct\"]
    }

    Focus on security, logic errors, and architectural problems. Max 400 words."
  }]
)
```

**After receiving Groq response:**
1. Append `### Cross-Model Findings (Llama 4 Maverick)` section to the report
2. Add missed issues to the Issues Found table with `[Llama]` tag
3. Note disagreements as "Counter-views" for the user to evaluate
4. Issues confirmed by both reviewers → mark as **high confidence**

**Graceful degradation:** If `mcp__groq__chat_completion` fails — try `mcp__cerebras__chat_completion` with same messages (per `skills/shared/model-registry.md` fallback chains). If both fail — log "Groq+Cerebras unavailable, skipping cross-model review" and present the main review as-is.

---

### 6b. OpenAI GPT-4.1 Cross-Model Review (optional, `--with-openai`)

Skip this step unless `--with-openai` was passed.

After steps 1-5 (and 6 if enabled), send the diff and findings to OpenAI GPT-4.1 via GitHub Models for an independent **non-Anthropic, non-OSS** perspective. This is the only step that gives you a fresh OpenAI-family lens — useful when the diff touches API contracts, prompt-engineering, or anywhere GPT-trained intuition diverges from Llama/Sonnet.

```
mcp__github_models__chat_completion(
  model="{default_github}",   # resolves to openai/gpt-4.1 (High tier — 8K in / 4K out / 50 RPD)
  temperature=0.3,
  max_tokens=2000,
  messages=[{
    role: "user",
    content: "You are a senior code reviewer (OpenAI GPT-4.1). One or two other reviewers already analyzed this code.
    Your job: bring an OpenAI-family lens — flag what Anthropic/OSS-trained reviewers tend to miss.
    Focus on: API contract violations, prompt-engineering issues, security-by-default gaps, idiomatic mistakes.

    ## Diff
    {diff}

    ## Prior Review Findings
    {issues table + architecture assessment from steps 1-5 (and Step 6 if it ran)}

    Return JSON:
    {
      \"missed_issues\": [{\"file\": \"...\", \"severity\": \"HIGH|MEDIUM|LOW\", \"issue\": \"...\", \"recommendation\": \"...\"}],
      \"disagreements\": [{\"original_finding\": \"...\", \"counter_view\": \"...\"}],
      \"confirmed_critical\": [\"issues that are definitely correct\"]
    }

    Max 400 words."
  }]
)
```

**After receiving the response:**
1. Append `### Cross-Model Findings (OpenAI GPT-4.1)` section to the report
2. Add missed issues to the Issues Found table with `[OpenAI]` tag
3. Note disagreements as "Counter-views"
4. Issues confirmed by all reviewers (primary + Llama + OpenAI) → mark as **very high confidence**

**Token-budget guardrails:**
- 8K input cap: if diff > 6K tokens (≈25KB), **chunk per-file** the same way Step 6 does — send each file-diff as its own request, aggregate. Each file-chunk counts as 1 RPD against your 50/day budget.
- Reserve `--with-openai` for important PRs. Don't run it on every commit.

**Graceful degradation:** If `mcp__github_models__chat_completion` fails (rate-limit / 403 / 5xx) — log "OpenAI cross-review unavailable, skipping" and present whatever previous reviews ran. Do NOT auto-fall-back to a different cross-reviewer; if the user asked for the OpenAI lens specifically, silence is the honest answer.

---

## Step 7 (optional): Codestral FIM Fix Suggestions

Skip if `--no-fim` flag passed or if Mistral MCP unavailable.

After completing the review (steps 1-6), for each HIGH/MEDIUM severity issue that involves **missing or incorrect code** (not style/naming), generate a fix suggestion using Codestral FIM:

1. Extract the code context around the issue:
   - `prefix`: 10-20 lines before the problematic code
   - `suffix`: 10-20 lines after the problematic code

2. Call FIM:
```
mcp__mistral__code_completion(
  prompt="<prefix code>",
  suffix="<suffix code>",
  model="{code_mistral}",
  temperature=0.2,
  max_tokens=500
)
```

3. Present as **suggestion only** — never auto-apply:
```markdown
### FIM Fix Suggestion (Codestral)
**Issue:** [issue description]
**Suggested fix:**
\`\`\`[language]
[FIM-generated code]
\`\`\`
**Confidence:** [high if straightforward fix, medium if complex] — review before applying
```

**Scope:** Only suggest fixes for:
- Missing error handling (try/catch, null checks)
- Incomplete implementations (TODO/FIXME placeholders)
- Simple refactors (extract variable, simplify condition)

**Do NOT** suggest fixes for: architectural issues, naming conventions, style preferences.

**Tracking:** When FIM suggestions are presented, log to the review output how many were generated and for which issue types. This enables future analysis of FIM utility.

**Graceful degradation:** If `mcp__mistral__code_completion` fails — skip FIM suggestions silently. The review is complete without them.

---

## Optional: Cross-Model Dissent

For architecture-level second perspective on a change, optionally delegate to the `gemini-analyzer` agent. Use when the user asks for "a second opinion" or when the review identifies high-ambiguity architectural choices that warrant independent framing. Not part of the default flow — opt-in only.

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
