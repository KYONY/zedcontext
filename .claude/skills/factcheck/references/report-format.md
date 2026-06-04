# Report Format Reference

## Quality Score Calculation

**Formula:**
```
Before Score = 10 - total_penalties
After Score = 10 - remaining_penalties (after fixes)
```

**Penalty weights:**

| Issue Type | Weight | Example |
|------------|--------|---------|
| Critical error (`temporal_consistency`, `security`) | -1.5 | Anachronism in dates |
| Regular error | -1.0 | Incorrect version |
| Warning (high priority) | -0.5 | semantic_precision, specificity_audit |
| Warning (medium priority) | -0.3 | table_clarity, unsourced_estimates |
| Warning (low priority) | -0.2 | Minor formatting |

**Grade mapping:**

| Score | Grade | Meaning | Emoji |
|-------|-------|---------|-------|
| 9.0-10.0 | A | Excellent - production ready | green |
| 8.0-8.9 | B | Good - minor issues | yellow |
| 7.0-7.9 | C | Acceptable - needs review | orange |
| 6.0-6.9 | D | Needs work | red |
| <6.0 | F | Major issues | stop |

**Visual progress bar:**
```
Score 6.8: ######=...
Score 9.5: #########|

Characters:
- # = full point (1.0)
- = = 0.75
- ~ = 0.5
- . = empty
- | = 0.5
```

**Calculation example:**
```
Document has:
- 1 critical error (temporal_consistency): -1.5
- 0 regular errors: 0
- 2 high warnings (semantic_precision, specificity_audit): -1.0
- 1 medium warning (table_clarity): -0.3

Before Score = 10 - 1.5 - 1.0 - 0.3 = 7.2 (Grade C)

After fixing all:
After Score = 10.0 (Grade A)
```

## Report Template

```markdown
# Factcheck Report: {filename}

**Check date:** {date}
**Domain:** {detected_domain}
**Skill version:** 1.5.0

## Quality Score

|  | Before | After |
|--|--------|-------|
| Score | {before_score}/10 | {after_score}/10 |
| Grade | {before_grade} | {after_grade} |

```
Before: {before_bar} {before_score}
After:  {after_bar} {after_score}
```

### Scoring Breakdown

| Issue Type | Count | Weight | Penalty |
|------------|-------|--------|---------|
| Critical errors | {n} | x1.5 | -{penalty} |
| Regular errors | {n} | x1.0 | -{penalty} |
| Warnings (high) | {n} | x0.5 | -{penalty} |
| Warnings (med/low) | {n} | x0.3 | -{penalty} |
| **Total** | | | **-{total_penalty}** |

## Summary

| Metric | Value |
|---------|----------|
| Total claims | {total} |
| Verified | {verified_count} |
| Likely OK | {likely_ok_count} |
| Uncertain | {uncertain_count} |
| Errors | {error_count} |
| Unverifiable | {unverifiable_count} |
| Fixed | {fixed_count} |
| Avg Confidence | {avg_confidence}% |

### Status Legend

| Status | Meaning | Action Required |
|--------|---------|-----------------|
| Verified | Exact quote confirms claim | None |
| Likely OK | Logically confirmed, no exact quote | Optional review |
| Uncertain | Partial confirmation | Manual review recommended |
| Error | Contradiction found | Fix required |
| Unverifiable | No confirmation found | Research or mark as opinion |

## Errors (require fixing)

| # | Line | Category | Claim | Issue | Suggested Fix | Source |
|---|------|----------|-------|-------|---------------|--------|
| 1 | 12 | version_date | "v0.8.0 Oct 2024" | Exact date 2024-10-30 | "v0.8.0 (2024-10-30)" | [CHANGELOG](url) |

## Warnings (review recommended)

| # | Line | Category | Claim | Issue | Source |
|---|------|----------|-------|-------|--------|

## Verification Details

<details>
<summary>Claim #1: {claim_text}</summary>

- **Status:** {status}
- **Category:** version_date
- **Line:** 12
- **Confidence:** 95%
- **Exact Quote:** `"{exact_quote_from_source}"`
- **Quote Source:** {url_or_file}:{line_or_section}
- **Sources checked:**
  - https://github.com/...
  - https://docs...
- **Found fact:** pgvector 0.8.0 was released on 2024-10-30
- **Discrepancy:** Document says "October 2024", missing exact date
- **Search queries:** "pgvector 0.8.0 release date changelog"
- **Notes:** {verification_notes}

</details>

**IMPORTANT:** Claims without an Exact Quote cannot have "Verified" status

## Cross-Model Verification

| # | Claim | Sonnet | Gemini | Groq | Final | Source |
|---|-------|--------|--------|------|-------|--------|
| 1 | {claim} | {sonnet_status} | {gemini_status} | {groq_status} | {merged_status} | {url} |

**Agreement rate:** {agreement_pct}%
**Discrepancies resolved:** {discrepancies_count}
**Verifiers active:** {list: Sonnet + Gemini + Groq, or subset if unavailable}

> Note: Cross-model verification is supplementary. Columns for unavailable verifiers are omitted.

## Methodology

- Claims extracted: {total}
- Search queries executed: {query_count}
- Sources fetched: {fetch_count}
- Context from memory: {memory_items_used}
- Gemini cross-verification: {gemini_claims_checked} claims
- Groq cross-verification: {groq_claims_checked} claims
```

## Pre-Report Checks

### Sanity Check (CRITICAL)

**Before generating report, perform automatic check:**

```
For each claim in results:

1. If status == "verified" BUT exact_quote is empty:
   -> Change status to "likely_ok" or "uncertain"
   -> Add note: "Downgraded: no exact quote provided"

2. If status == "verified" BUT confidence < 95%:
   -> Change status to "likely_ok"
   -> Add note: "Downgraded: confidence below 95%"

3. If claim is category "deprecation" or "version_date":
   -> Check if exact_quote contains keywords
   -> If not -> status = "uncertain"

Result: Guarantee that "verified" = truly confirmed
```

### Claims Coverage Audit

**Before generating report, check coverage completeness:**

```
1. Count potential claims in document:
   - Number of versions/dates in text
   - Number of numerical values (specs, limits)
   - Number of bullet points in changelog sections
   - Number of quotes in marks
   - Number of URL links

2. Compare with extracted claims:
   extracted_claims / potential_claims = coverage_ratio

3. If coverage_ratio < 80%:
   - WARNING: "Low claim coverage ({ratio}%)"
   - List potentially missed claims

4. Special attention to:
   - Changelog sections: EVERY bullet = claim
   - Tables: every cell with a fact = potential claim
   - Footnotes: often contain important clarifications
```

**Warning example:**
```
Claims Coverage Warning

Coverage: 12/18 claims (67%)

Potentially missed:
- Line 347: "Iterative index scans" (changelog item)
- Line 348: "L1 distance for HNSW" (changelog item)  <- MISSED!
- Line 349: "Improved cost estimation" (changelog item)
- Line 298: "~90-95%*" benchmark condition
```

### Internal Consistency Check

**After verification, check internal consistency:**

```
1. Group verified claims by topic:
   - pgvector versions -> [c1, c5, c9]
   - embedding dimensions -> [c2, c3, c4]
   - limits -> [c6, c7, c8]

2. For each group, check:
   - Any contradictions between claims?
   - Do all claims on one topic have identical facts?

3. Flag inconsistencies:
   - "Claim c5 says '0.8.0 added L1 distance' but c9 implies it was in 0.7.0"
   - "Claim c2 says 'max 4096 dim' but c4 says 'configurable 32-4096'"

4. Cross-reference with external facts:
   - If verified fact from one source contradicts another claim
```

**Inconsistency example:**
```
Internal Consistency Warning

Topic: pgvector L1 distance

- Line 348: "L1 distance for HNSW" (in 0.8.0 section)
- CHANGELOG 0.7.0: "Added L1 distance support for HNSW"

INCONSISTENCY: Feature attributed to wrong version
Suggested fix: Move "L1 distance for HNSW" to 0.7.0 section
```

### Table Formulation Helper

**For each `table_clarity` warning:**

```
If table_clarity issue found:

1. Extract current phrasing
2. Generate 2-3 alternative options
3. Add "Table Improvements" section to report

Format in report:

## Table Improvements (Suggested)

### Table at line {line_number}

**Current:**
| Column | Value |
|--------|-------|
| {col} | {ambiguous_value} |

**Option A (Recommended):**
| Column | Value |
|--------|-------|
| {col} | {clear_value_a} |

**Option B:**
| Column | Value |
|--------|-------|
| {col} | {clear_value_b} |
```
