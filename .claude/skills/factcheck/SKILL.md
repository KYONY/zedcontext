---
name: factcheck
description: Verifies facts in markdown documents - versions, dates, technical specifications, links, citations. Generates a report with errors and suggested fixes. Use when you need to check the reliability of information in research, documentation, or comparisons.
allowed-tools: "WebSearch, WebFetch, Read, Edit, Write, Task, AskUserQuestion, Bash, mcp__serena__*, mcp__vector-memory__*, mcp__gemini__*, mcp__groq__*"
version: 1.5.0
effort: medium
tier: workflow
tools_used: [WebSearch, WebFetch, Read, Edit, Write, Task, AskUserQuestion, Bash, mcp__serena, mcp__vector-memory, mcp__gemini, mcp__groq]
rules_consulted: [memory-rules, phase-orchestration, no-placeholders-in-prompts, mcp-health-check]
produces: [research-report, memory-write]
---

# Factcheck - Document Fact Checking

## Purpose

A skill for verifying facts in markdown documents with automatic knowledge accumulation to improve future checks.

## Commands

- `/factcheck <file>` - main document verification
- `/factcheck-status` - view accumulated knowledge and statistics
- `/factcheck-reflect` - detailed reflection on check history

## Options

```
/factcheck <file.md> [options]

--fix          Apply fixes after review
--strict       Meticulous check (more claims, lower threshold)
--dry-run      Show what will be checked without execution
--report-only  Generate report without interactivity
```

---

## PHASE 1: CONTEXT LOADING

### 1.1 Document Reading

```
Read(<file>)
```

### 1.2 Domain Identification

Automatically identify document domain(s) based on:
- Keywords and terms
- Mentioned technologies, libraries, frameworks
- Document type (comparison, tutorial, research, spec)

**Domain examples:** databases, ai-ml, crypto, devops, frontend, backend, security, cloud, etc.

### 1.3 Context Loading from Memory

**Serena memories:**
```
mcp__serena__list_memories()
mcp__serena__read_memory("factcheck-patterns") - if exists
mcp__serena__read_memory("factcheck-sources") - if exists
mcp__serena__read_memory("factcheck-history") - if exists
```

**Vector memory:**
```
mcp__vector-memory__vm_search(
  query="factcheck {detected_domain} lessons patterns",
  top_k=5
)
```

If the domain is new - use general patterns.

---

## PHASE 1.5: DOCUMENT-LEVEL CHECKS

Before extracting individual claims, check the document at the metadata level:

### 1.5.1 Temporal Consistency Check

```
Find in document:
1. Document date (footer, header, metadata)
2. All mentioned release/event dates

Check:
- Is the document "from the future" relative to the creation date?
- Are there anachronisms (describing events after the document date)?

Error example:
- Document: "Updated: February 2025"
- Content: "pgvector 0.8.1 (September 2025)"
- Issue: Document could not describe a release that hadn't happened yet
```

### 1.5.2 Specificity Audit

```
For each highly specific claim (RC1, specific commit, exact date):
- Is there an inline source?
- If not - mark for mandatory verification

Red flags:
- "RC1", "beta2", "alpha" without link
- Exact dates without source
- Specific commit hashes
- Internal implementation details
```

### 1.5.3 Table Clarity Scan

```
For each table, check:
- Are column headers unambiguous?
- Are different metrics mixed in one cell?
- Is the meaning of each value clear?

Problem example:
| Type | Unindexed |
| sparsevec | 16,000 (1000 non-zero) |

Problem: Unclear - does 16,000 mean dimensions or non-zero elements?
```

---

## PHASE 2: CLAIM EXTRACTION

### 2.1 Categories of claims for verification

#### Facts (checking against sources)

| Category | Description | Example | Priority |
|-----------|------|---------|-----------|
| `version_date` | Versions and release dates | "pgvector 0.8.0 released Oct 2024" | high |
| `technical_spec` | Numerical specifications | "max 16,000 dimensions" | high |
| `url_citation` | Links and citations | "[Issue #624](url)" | high |
| `comparison` | Product comparisons | "X faster than Y" | medium |
| `benchmark` | Benchmarks, statistics | "471 QPS @ 99% recall" | medium |
| `api_syntax` | Code, commands, API | SQL examples | medium |
| `license` | Licenses | "Apache 2.0" | low |
| `compatibility` | Version compatibility | "PostgreSQL 12+" | medium |
| `authorship` | Authorship | "@ankane - maintainer" | low |
| `default_value` | Default values | "work_mem = 4MB" | medium |
| `deprecation` | Obsolete features | "Dropped support for X" | medium |

#### Semantics and logic (internal consistency)

| Category | Description | Example | Priority |
|-----------|------|---------|-----------|
| `semantic_precision` | Difference between "fixed", "max", "configurable", "default" | "4096 dim" vs "max 4096 dim" vs "configurable up to 4096" | high |
| `temporal_consistency` | Date logic in document | Document "Feb 2025" describes "Sept 2025" release | high |
| `specificity_audit` | Overly specific details without source | "RC1" without link - where is this info from? | medium |
| `table_clarity` | Ambiguous tables/phrasing | "16,000 (1000 non-zero)" - what does it mean? | medium |
| `unsourced_estimates` | Estimates without references | "10-50 ms" without benchmark reference | low |

### 2.2 Extracted claim format

```json
{
  "id": "c1",
  "text": "exact text from document",
  "category": "version_date",
  "source_cited": "URL if any",
  "line_number": 45,
  "context": "surrounding paragraph",
  "priority": "high",
  "similar_past_errors": []
}
```

### 2.3 Prioritization

Based on:
1. Category (version_date, technical_spec = high)
2. Past errors in this domain (from vector memory)
3. Source presence (no source = higher verification priority)

### 2.4 Changelog Section Exhaustive Check (NEW v1.4.0)

**CRITICAL:** If the document contains a "Changelog", "Version History", "Release Notes", or "Versions" section:

1. Extract **EVERY bullet point** as a separate claim
2. Category: `version_date` or `deprecation`
3. Priority: **HIGH** for all without exception

```
Section example:

### 0.8.0 (October 2024)
- Iterative index scans     → claim: "0.8.0 added iterative index scans"
- L1 distance for HNSW      → claim: "0.8.0 added L1 distance for HNSW"  ← DO NOT SKIP!
- Dropped PostgreSQL 12     → claim: "0.8.0 dropped PostgreSQL 12"

Each item = separate claim for verification!
```

**Common omissions:**
- Items without explicit versions (inherit from section header)
- Short items ("Performance improvements")
- Items in the middle of a list (focusing only on first/last)

### 2.5 Benchmark Claims with Conditions (NEW v1.4.0)

For claims in the `benchmark` category:

1. Check for footnote/asterisk ("*", "†", "‡")
2. If present — extract conditions as part of the claim
3. Verify that conditions are specific enough

**Red flags:**
- "~90-95% recall" without dataset/dimensions specified
- "*" without explanation in text
- Ranges without benchmark source
- Comparisons without test conditions

```json
{
  "id": "c_benchmark_1",
  "text": "Binary quantization | ~90-95%*",
  "category": "benchmark",
  "conditions_footnote": "*With reranking recall is significantly higher",
  "verification_required": ["dataset", "dimensions", "reranking_enabled"],
  "priority": "high"
}
```

### 2.6 Literal Quote Extraction (NEW v1.4.0)

For quoted text with attribution, create a separate category:

| Category | Description | Priority |
|-----------|------|-----------|
| `literal_quote` | Quoted text with attribution to author | HIGH |

```
Example:
> "the vector type supports up to 16,000 dimensions" — @ankane

→ claim: {
    "category": "literal_quote",
    "quoted_text": "the vector type supports up to 16,000 dimensions",
    "attribution": "@ankane",
    "verification": "exact_match_required"
  }
```

**Verification requirements:**
- Exact substring match in source = `verified`
- Semantic match only (paraphrase) = `likely_ok` + note
- Not found = `unverifiable` + "recommend remove attribution or mark as paraphrase"

---

## PHASE 3: PARALLEL VERIFICATION

### 3.1 Running verification agents

For each claim (or groups of 3-5), start a Task agent:

```
Task(
  subagent_type="general-purpose",
  model="sonnet",
  description="Factcheck: verify claim",
  prompt="""
  Verify the following claim:

  Claim: "{claim_text}"
  Category: {category}
  Source cited: {source_url}

  Instructions:
  1. WebSearch: find current information
     - Query: "{optimized_search_query}"
  2. WebFetch: check cited source (if any)
  3. Compare claim with found information

  STATUS SYSTEM (5-tier):

  | Status | Confidence | When to use |
  |--------|------------|---------------------|
  | verified | 95-100% | There is an exact_quote that EXACTLY confirms the claim |
  | likely_ok | 85-94% | Source logically confirms, but without exact quote |
  | uncertain | 70-84% | Partial confirmation, needs manual review |
  | unverifiable | <70% | Confirmation not found in reliable sources |
  | error | any | CONTRADICTION found with reliable source |

  CRITICAL: "verified" status REQUIRES exact_quote!

  ADDITIONAL CHECKS:

  4. Semantic Precision Check:
     - If claim says "X dim" - check if it's fixed/max/default/configurable
     - "4096 dim" vs "up to 4096 dim" vs "configurable 32-4096 dim" - different things!

  5. Specificity Check:
     - If claim contains a highly specific detail (RC1, beta, specific commit):
       - Is there a source confirming this?
       - If not - status = "uncertain" with note "specificity without source"

  6. Changelog Deep Check (for version_date, deprecation):
     - If CHANGELOG does not render, try:
       a) GitHub releases page
       b) Git tags with dates (gh api repos/.../tags)
       c) GitHub Issues/Discussions about release
       d) Official blog
     - Use Deep CHANGELOG Verification (section 3.5)

  Return JSON:
  {
    "claim_id": "{id}",
    "status": "verified|likely_ok|uncertain|unverifiable|error",
    "confidence": 0.0-1.0,
    "exact_quote": "EXACT quote from source (copy-paste), MANDATORY for verified",
    "quote_source": "URL + section/line where quote found",
    "found_fact": "actual fact from reliable source",
    "discrepancy": "what's wrong (if any)",
    "semantic_issue": "fixed vs max vs configurable distinction if relevant",
    "sources_checked": ["url1", "url2"],
    "fallback_sources_tried": ["if primary failed"],
    "best_source": "most reliable url",
    "suggested_fix": "corrected text",
    "search_queries_used": ["query1"],
    "verification_notes": "reasoning"
  }

  IMPORTANT:
  - DO NOT GUESS! If no confirmation found — status = "unverifiable"
  - exact_quote empty → status CANNOT be "verified"
  - Better "unverifiable" than a false "verified"
  """
)
```

Read `references/verification-methods.md` for: search query templates by category, fallback source strategy, evidence-based verification rules, literal quote verification, and deep CHANGELOG verification protocols.

Read `references/cross-model-verification.md` when using cross-model verification (Gemini/Groq). Contains: agent prompts, merge strategies, literal quote semantic matching.

---

## PHASE 4: REPORT GENERATION

### 4.1 Create report file

File: `<original_file>.factcheck-report.md`

Read `references/report-format.md` for: quality score calculation (penalty weights, grade mapping, visual bar), full report template, and pre-report checks (sanity check, claims coverage audit, internal consistency check, table formulation helper).

---

## PHASE 5: USER REVIEW

### 5.1 Show summary

Output a brief summary to the console.

### 5.2 Ask for action

```
AskUserQuestion(
  questions=[{
    "question": "Found {n} errors and {m} warnings. What to do?",
    "header": "Action",
    "options": [
      {"label": "Apply all fixes", "description": "Automatically fix all found errors"},
      {"label": "Review each one", "description": "Interactively confirm each fix"},
      {"label": "Only save report", "description": "Do not make changes, report only"},
      {"label": "Cancel", "description": "Finish without changes"}
    ],
    "multiSelect": false
  }]
)
```

---

## PHASE 6: APPLY FIXES

### 6.1 For each confirmed fix

```
Edit(
  file_path=<file>,
  old_string=<original_text>,
  new_string=<fixed_text>
)
```

### 6.2 Add metadata to document

At the end of the document, add or update:

```markdown
---
*Factcheck: {date} | Claims: {total}, Errors fixed: {fixed_count}*
```

### 6.3 Quick re-validation

Check that fixes are correct (quick verification of modified claims only).

---

## PHASE 7: REFLECTION (automatic)

Read `references/reflection-protocol.md` for: session analysis steps, Serena memory update (via Haiku sub-agent), Vector memory update templates, and reflection summary format.

---

## /factcheck-status

Command to view accumulated knowledge.

### Instructions

1. Load all factcheck memories:
```
mcp__serena__read_memory("factcheck-patterns")
mcp__serena__read_memory("factcheck-sources")
mcp__serena__read_memory("factcheck-history")
mcp__vector-memory__vm_list(memory_type="lesson")
mcp__vector-memory__vm_list(memory_type="pattern")
mcp__vector-memory__vm_list(memory_type="fact")
```

2. Output report:

```markdown
# Factcheck Knowledge Base Status

## Statistics

| Metric | Value |
|---------|----------|
| Total checks | {total_checks} |
| Documents checked | {unique_docs} |
| Domains covered | {domains_count} |
| Patterns accumulated | {patterns_count} |
| Facts stored | {facts_count} |
| Lessons learned | {lessons_count} |

## Domains with patterns

| Domain | Checks | Typical Errors | Reliable Sources |
|-------|-----------|-----------------|-----------------|
| databases | 5 | 8 | 4 |
| ai-ml | 2 | 3 | 2 |

## Recent checks

| Date | File | Domain | Claims | Errors |
|------|------|-------|--------|--------|
| 2025-02-05 | pgvector-high-dimensional.md | databases | 25 | 4 |

## Top lessons learned

1. {lesson_1}
2. {lesson_2}
3. {lesson_3}

## Quality Impact

- Average error detection improvement: estimated based on reused patterns
- Most valuable sources: {top_sources}
- Most common error categories: {top_categories}
```

---

## /factcheck-reflect

Detailed reflection across the entire history.

### Instructions

1. Load full history
2. Analyze trends:
   - What error types are most frequent?
   - Which domains are most problematic?
   - Which sources are most reliable?
   - Is quality improving over time?

3. Suggest improvements:
   - New patterns to add
   - Sources for updating
   - Queries for optimization

4. Optional: update memories with new insights

---

## Important Notes

1. **Recency** - always look for the most up-to-date data
2. **Sources** - priority: official documentation > GitHub > blogs
3. **Versions** - always specify version for technical specs
4. **Context** - preserve context for disambiguation
5. **Reflection** - always output result for user understanding
6. **Accumulation** - every check improves future ones

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
