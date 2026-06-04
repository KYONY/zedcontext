# Verification Methods Reference

## Optimized search queries by category

| Category | Query template |
|-----------|----------------|
| version_date | "{product} {version} release date changelog" |
| technical_spec | "{product} {feature} limit maximum documentation" |
| url_citation | Fetch URL directly, extract relevant section |
| comparison | "{product1} vs {product2} benchmark {year}" |
| benchmark | "{product} benchmark performance {metric}" |
| api_syntax | "{product} {function} documentation example" |
| license | "{product} license github" |
| compatibility | "{product} supported versions requirements" |
| semantic_precision | "{product} {feature} configurable options default" |
| deprecation | "{product} {version} changelog dropped removed deprecated" |

## Fallback Source Strategy

When the primary source is unavailable or does not render:

| Primary | Fallback 1 | Fallback 2 | Fallback 3 |
|---------|------------|------------|------------|
| CHANGELOG.md | GitHub Releases | Git tags API | Blog announcements |
| Official docs | GitHub README | Issues (maintainer) | StackOverflow |
| API reference | Source code | Tests | Community examples |
| Benchmark page | Academic papers | Third-party benchmarks | GitHub discussions |

```
# Fallback for CHANGELOG
If WebFetch(changelog_url) fails:
1. WebSearch("{product} {version} release notes")
2. WebFetch("https://github.com/{repo}/releases/tag/v{version}")
3. WebSearch("site:github.com {product} {version} released")
4. WebSearch("{product} blog {version} announcement")
```

## Evidence-Based Verification (CRITICAL)

**Rule:** Every claim with "verified" status MUST have an exact_quote from the source.

```
IMPORTANT: DO NOT mark a claim as "verified" if there is no exact quote!

Agent response format:
{
  "claim_id": "{id}",
  "status": "verified|likely_ok|uncertain|unverifiable|error",
  "confidence": 0.0-1.0,
  "exact_quote": "Exact quote from source confirming the claim",
  "quote_source": "URL or file:line",
  "found_fact": "Found fact",
  "discrepancy": "Discrepancy (if any)",
  ...
}

Status rules:
- "verified" (95-100%): exact_quote MANDATORY, exactly confirms claim
- "likely_ok" (85-94%): source confirms logically, but without exact quote
- "uncertain" (70-84%): partial confirmation, needs review
- "unverifiable" (<70%): no confirmation found
- "error": contradiction found with source

If exact_quote is empty → status CANNOT be "verified"!
```

## Literal Quote Verification

**For `literal_quote` category claims (quoted text with attribution):**

```
Task(
  subagent_type="general-purpose",
  model="sonnet",
  description="Factcheck: verify literal quote",
  prompt="""
  Literal quote verification:

  Quoted text: "{quoted_text}"
  Attribution: {attribution}
  Source URL: {source_url}

  VERIFICATION SEQUENCE:

  1. WebFetch source URL
  2. Search for EXACT substring match:
     - Use Ctrl+F logic — exact text match
     - Allowed: differences in punctuation, whitespace
     - NOT allowed: paraphrase, word reordering, abbreviations

  3. If exact match found:
     - status = "verified"
     - exact_quote = found text (copy-paste)
     - quote_source = URL + position

  4. If only semantic match (paraphrase):
     - status = "likely_ok"
     - note = "Quote is paraphrase, not verbatim. Original: '{actual_text}'"
     - suggested_fix = "Remove quotation marks or mark as paraphrase"

  5. If not found:
     - status = "unverifiable"
     - note = "Quoted text not found in cited source"
     - suggested_fix = "Verify source or remove attribution"

  IMPORTANT: Quote in marks = claim of VERBATIM accuracy, not just semantic truth!

  Return JSON:
  {
    "claim_id": "{id}",
    "status": "verified|likely_ok|unverifiable",
    "exact_match_found": true|false,
    "exact_quote": "exact text from source",
    "quote_source": "URL + position",
    "similarity": "verbatim|paraphrase|not_found",
    "actual_text_in_source": "if paraphrase - original text",
    "suggested_fix": "recommendation"
  }
  """
)
```

## Deep CHANGELOG Verification

**For `version_date`, `deprecation`, `compatibility` type claims:**

```
Task(
  subagent_type="general-purpose",
  model="sonnet",
  description="Factcheck: deep changelog verify",
  prompt="""
  Deep verification of CHANGELOG claim:

  Claim: "{claim_text}"
  Product: {product}
  Version: {version}

  VERIFICATION SEQUENCE:

  1. WebFetch CHANGELOG directly:
     - https://github.com/{repo}/blob/master/CHANGELOG.md
     - https://raw.githubusercontent.com/{repo}/master/CHANGELOG.md

  2. If CHANGELOG does not render, use GitHub CLI:
     ```bash
     gh api repos/{owner}/{repo}/releases --jq '.[] | select(.tag_name | contains("{version}"))'
     gh api repos/{owner}/{repo}/tags --jq '.[] | select(.name | contains("{version}"))'
     ```

  3. WebSearch fallback:
     - "{product} {version} release notes site:github.com"
     - "{product} {version} changelog"
     - "{product} {version} what's new"

  4. For deprecation claims:
     - Search keywords: "dropped", "removed", "no longer", "deprecated"
     - "{product} {version} dropped {feature}"

  RESPONSE REQUIREMENTS:

  - exact_quote: EXACT text from source (copy-paste)
  - quote_source: URL + section/line
  - If no exact quote found → status = "unverifiable"

  EXAMPLE:
  Claim: "Dropped PostgreSQL 12 support in 0.8.0"

  Correct response if found:
  {
    "status": "verified",
    "exact_quote": "Drop support for Postgres 12",
    "quote_source": "CHANGELOG.md, section 0.8.0"
  }

  Correct response if NOT found:
  {
    "status": "unverifiable",
    "exact_quote": "",
    "note": "CHANGELOG does not contain mention of dropped PostgreSQL 12 in section 0.8.0"
  }

  DO NOT GUESS! If not found — say it wasn't found.
  """
)
```
