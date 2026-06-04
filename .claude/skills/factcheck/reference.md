# Factcheck Reference

## Memory Structure

### Serena Memories

| Memory | Purpose |
|--------|-------------|
| `factcheck-patterns` | Typical errors by domain, detection patterns |
| `factcheck-sources` | Reliable sources by domain, what to avoid |
| `factcheck-history` | History of all checks |

### Vector Memory

| Type | Purpose | Tags |
|------|-------------|------|
| `lesson` | Experience from checks | `["factcheck", "{domain}"]` |
| `pattern` | Error patterns | `["factcheck", "{domain}", "error-pattern"]` |
| `fact` | Verified facts | `["factcheck", "{domain}", "{topic}"]` |
| `procedure` | Effective strategies | `["factcheck", "search-strategy"]` |

---

## Claim Categories

### Critical Priority (NEW v1.4.0)

0. **literal_quote** - text in quotes with attribution
   - REQUIRES exact substring match, not semantic
   - Paraphrase = "likely_ok", not "verified"
   - Query: fetch source URL, search exact text
   - **v1.4.0:** Separate category for quotes

### High Priority

1. **version_date** - versions and release dates
   - Often confused: announcement date vs release date
   - RC versions listed as GA
   - Query: `"{product} {version} release date changelog"`

2. **technical_spec** - numerical characteristics
   - Version-dependent
   - Copied from outdated sources
   - Query: `"{product} {feature} limit maximum documentation"`

3. **url_citation** - links and citations
   - URLs may be dead
   - Quotes may be taken out of context
   - Action: fetch URL, verify quote context

### Medium Priority

4. **comparison** - product comparisons
   - Benchmarks become outdated quickly
   - Testing conditions not specified
   - Query: `"{product1} vs {product2} benchmark {year}"`

5. **benchmark** - performance statistics
   - Depends on hardware, config
   - Must specify conditions
   - Query: `"{product} benchmark {metric} conditions"`

6. **api_syntax** - code and commands
   - API changes between versions
   - Query: `"{product} {function} documentation {version}"`

7. **compatibility** - version compatibility
   - Query: `"{product} supported versions requirements"`

8. **default_value** - default values
   - Change between versions
   - Query: `"{product} {setting} default value"`

9. **deprecation** - deprecated features
   - Query: `"{product} {version} changelog deprecated removed"`

### Low Priority

10. **license** - licenses
    - Query: `"{product} license github"`

11. **authorship** - authorship
    - Query: `"{product} maintainer author"`

### Semantic & Logic (document-level)

12. **semantic_precision** - fixed vs max vs configurable vs default
    - "4096 dim" - check if it's the only option or the maximum
    - Query: `"{product} {feature} configurable options range"`

13. **temporal_consistency** - date logic
    - Document cannot describe events from the future
    - Check git history for creation date

14. **specificity_audit** - overly specific details
    - RC1, beta2, specific commits without a source
    - If no inline link - verification required

15. **table_clarity** - ambiguous tables
    - "16,000 (1000 non-zero)" - what exactly does it mean?
    - Clear phrasing required

16. **unsourced_estimates** - estimates without sources
    - "10-50 ms" without benchmark reference
    - Mark as author estimates or add source

---

## Search Query Optimization

### General Rules

1. Add year for relevance: `"topic 2024 2025"`
2. Use `site:` for reliable sources: `site:github.com`
3. Use quotes for exact match: `"exact phrase"`
4. Combine with version: `"{product} {version} {topic}"`

### By Domain

#### databases
```
"{db} {version} release notes"
"{db} {feature} limit documentation"
"site:github.com {db} changelog"
```

#### ai-ml
```
"{model} {version} parameters documentation"
"{library} {function} api reference"
"site:arxiv.org {paper_title}"
```

#### crypto
```
"{coin} {event} date"
"{protocol} {metric} documentation"
"site:docs.{protocol}.com"
```

---

## Verification Status System (v1.3.0)

### 5-Tier Status System

| Status | Emoji | Confidence | Exact Quote Required | Action |
|--------|-------|------------|---------------------|--------|
| `verified` | ✅ | 95-100% | **YES, MANDATORY** | None |
| `likely_ok` | 🟢 | 85-94% | No (logical confirm) | Optional review |
| `uncertain` | 🟡 | 70-84% | No (partial) | Manual review |
| `unverifiable` | ❓ | <70% | N/A | Research needed |
| `error` | ❌ | any | Contradiction quote | Fix required |

### Status Decision Tree

```
Claim verification complete?
├── Found contradiction? → status = "error"
├── Found exact quote that confirms?
│   ├── Confidence >= 95%? → status = "verified" ✅
│   └── Confidence < 95%? → status = "likely_ok" 🟢
├── Found logical confirmation (no exact quote)?
│   ├── Confidence >= 85%? → status = "likely_ok" 🟢
│   └── Confidence < 85%? → status = "uncertain" 🟡
└── No confirmation found? → status = "unverifiable" ❓
```

### Sanity Check Rules

Before generating report, auto-check:

1. `status == "verified"` BUT `exact_quote == ""` → Downgrade to `likely_ok`
2. `status == "verified"` BUT `confidence < 95%` → Downgrade to `likely_ok`
3. Category `deprecation/version_date` without keyword match in quote → `uncertain`

---

## Reliability Scoring

### Sources by Reliability

| Tier | Sources | Reliability |
|------|---------|-------------|
| 1 | Official docs, GitHub README/CHANGELOG | 95-100% |
| 2 | GitHub Issues (maintainer responses) | 85-95% |
| 3 | Official blog posts | 80-90% |
| 4 | StackOverflow (accepted + high votes) | 70-85% |
| 5 | Medium, Dev.to (recent) | 50-70% |
| 6 | Random blogs, old posts | 30-50% |

### Red flags

- Article older than 1 year for fast-changing technologies
- No publication date
- No author or credentials
- Copies other content
- Contradicts official documentation

---

## Error Patterns Database

### Common across all domains

1. **Outdated numbers** - specs copied from old sources
2. **Version mismatch** - feature attributed to wrong version
3. **Partial quotes** - citation taken out of context
4. **Dead links** - URLs no longer valid
5. **Confusion between similar products** - mixing up v1/v2, model variants
6. **Semantic imprecision** - "X" vs "max X" vs "configurable X" vs "default X"
7. **Temporal anachronism** - document date vs event dates inconsistency
8. **Specificity without source** - very specific details (RC1, beta2) without citation
9. **Ambiguous tables** - unclear what values represent
10. **Paraphrase as verbatim** (NEW v1.4.0) - text in quotes that isn't exact match
11. **Incomplete changelog verification** (NEW v1.4.0) - not all bullets verified
12. **Benchmark without conditions** (NEW v1.4.0) - "~90-95%" without dataset/config

### Semantic Precision Patterns

| Written | May Actually Mean | How to Verify |
|---------|-------------------|---------------|
| "4096 dim" | fixed 4096? max 4096? default 4096? | Check if configurable |
| "supports X" | full support? partial? experimental? | Check release notes |
| "released Oct 2024" | tagged? GA? announced? | Check exact date + type |
| "dropped support" | removed? deprecated? not tested? | Check changelog wording |

### Temporal Consistency Patterns

```
Red flags:
- Document dated "Month YYYY" describes event from "Month+N YYYY"
- "Updated: February 2025" but describes "September 2025 release"
- Future tense for past events or vice versa

Check:
1. Document creation/update date (footer, git history)
2. All mentioned dates
3. Logical consistency
```

### Table Clarity Patterns

**Common ambiguity types:**

| Problem | Example | Issue |
|---------|---------|-------|
| Mixed units | "16,000 (1000 non-zero)" | What's 16,000? dims? elements? |
| Implicit context | "4,000 dim" | With or without index? |
| Merged concepts | "Max: 16K/1K" | Hard to parse |
| Missing headers | Values without clear column meaning | Reader confusion |

**Resolution templates:**

```markdown
# Template 1: Split columns
| Type | Without Index | With Index |
|------|---------------|------------|
| vector | 16,000 dims | 4,000 dims |

# Template 2: Add units
| Type | Max Dimensions | Max Non-zero Elements |
|------|----------------|----------------------|
| sparsevec | unlimited | 16,000 (no index) / 1,000 (HNSW) |

# Template 3: Add footnotes
| Type | Limit¹ |
|------|--------|
| sparsevec | 16,000 / 1,000 |

¹ Format: without index / with HNSW index. Values represent max non-zero elements.

# Template 4: Separate rows
| Type | Index Type | Limit | Unit |
|------|------------|-------|------|
| sparsevec | none | 16,000 | non-zero elements |
| sparsevec | HNSW | 1,000 | non-zero elements |
```

### Domain-specific

#### databases
- Mixing index limits vs storage limits
- Confusing release candidate with GA
- Old benchmark numbers
- **NEW**: Mixing dimensions vs non-zero elements (sparsevec)
- **NEW**: Claiming features from unreleased versions
- **NEW**: Confusing PostgreSQL version support (RC vs GA)

#### ai-ml
- Unconfirmed model parameters (GPT-4 size)
- Mixing model versions (GPT-3.5 vs GPT-4)
- Outdated API examples
- **NEW**: "X dim" vs "max X dim" vs "configurable 32-X dim"
- **NEW**: Model size variants (8B vs 4B) with different specs

#### crypto
- Mixing mainnet/testnet dates
- Old tokenomics
- Regulatory status changes

---

## Reflection Questions

After each check, answer:

1. **Accuracy**: How many claims verified vs error?
2. **Coverage**: Are all important claims checked?
3. **Sources**: Which sources were most useful?
4. **Queries**: Which search queries worked best?
5. **Patterns**: Were new error patterns identified?
6. **Gaps**: What is missing in the knowledge base?
7. **Improvements**: How to improve the next check?

---

## Claims Coverage Audit (NEW v1.4.0)

### Coverage Calculation

```python
def calculate_coverage(document: str, extracted_claims: list) -> float:
    """
    Calculate claims coverage ratio

    Potential claims:
    - Version mentions: /v?\d+\.\d+(\.\d+)?/
    - Numeric specs: /\d+[,.]?\d*\s*(dim|bytes|KB|MB|ms|QPS)/
    - Changelog bullets: count all "- " in version sections
    - Quoted text: /"[^"]+"/
    - URL citations: count [text](url) patterns
    """
    potential = count_potential_claims(document)
    extracted = len(extracted_claims)
    return extracted / potential if potential > 0 else 1.0
```

### Coverage Thresholds

| Coverage | Status | Action |
|----------|--------|--------|
| >= 90% | ✅ Good | No warning |
| 80-89% | 🟡 Acceptable | Minor warning in report |
| 70-79% | 🟠 Low | Warning + list missed claims |
| < 70% | 🔴 Insufficient | Error + require re-extraction |

### Commonly Missed Claims

```
1. Changelog middle bullets (not first/last)
2. Table cells with numeric values
3. Footnotes and asterisk explanations
4. Inline code with versions (`v0.7.0`)
5. Benchmark conditions after "*"
6. Nested list items (second level)
```

---

## Internal Consistency Check (NEW v1.4.0)

### Grouping Claims by Topic

```python
topic_groups = {
    "pgvector_versions": ["0.7.0", "0.8.0", "0.8.1"],
    "embedding_dims": ["text-embedding-3", "Qwen3", "Cohere"],
    "limits": ["16000", "2000", "4000", "64000"],
}

for topic, keywords in topic_groups.items():
    related_claims = filter_claims_by_keywords(claims, keywords)
    check_consistency(related_claims)
```

### Inconsistency Types

| Type | Example | Severity |
|------|---------|----------|
| Version conflict | "L1 in 0.8.0" vs CHANGELOG "L1 in 0.7.0" | HIGH |
| Number mismatch | "max 16000" vs "up to 16,000" | LOW (formatting) |
| Feature attribution | "0.8.0 added X" but X existed before | HIGH |
| Spec conflict | "fixed 4096" vs "configurable 32-4096" | MEDIUM |

### Resolution

```
If inconsistency found:
1. Trust external verified source over document claim
2. Mark conflicting claim as "error"
3. Suggest fix based on verified fact
4. Add to report with cross-reference
```

---

## Literal Quote Verification (NEW v1.4.0)

### Exact Match vs Semantic Match

| Type | Example | Status |
|-----|---------|--------|
| Exact match | Source: "supports up to 16,000" / Doc: "supports up to 16,000" | ✅ verified |
| Whitespace diff | Source: "supports  up" / Doc: "supports up" | ✅ verified |
| Punctuation diff | Source: "supports up to 16,000." / Doc: "supports up to 16,000" | ✅ verified |
| Paraphrase | Source: "maximum is 16,000" / Doc: "supports up to 16,000" | 🟢 likely_ok |
| Not found | Source doesn't contain this text | ❓ unverifiable |

### Verification Steps

```
1. Extract quoted text from document: "text in quotes"
2. Extract attribution: @author, source URL
3. Fetch source content
4. Search for exact substring:
   - Case-sensitive first
   - Case-insensitive if not found
   - Ignore punctuation differences
5. Determine status based on match type
```

### Suggested Fixes for Paraphrases

```markdown
Original (problematic):
> "the vector type supports up to 16,000 dimensions" — @ankane

If paraphrase, suggest:
Option A: Remove quotes, keep attribution
> The vector type supports up to 16,000 dimensions (per @ankane)

Option B: Mark as paraphrase
> Paraphrasing @ankane: the vector type supports up to 16,000 dimensions

Option C: Find actual quote
> "[actual text from source]" — @ankane
```

---

## Deep CHANGELOG Verification

### GitHub API Commands

```bash
# Get releases with details
gh api repos/{owner}/{repo}/releases --jq '.[] | {tag: .tag_name, date: .published_at, body: .body}'

# Get specific release
gh api repos/{owner}/{repo}/releases/tags/v{version}

# Get tags with dates
gh api repos/{owner}/{repo}/tags --jq '.[] | .name'

# Get commit date for tag
gh api repos/{owner}/{repo}/git/refs/tags/v{version}
```

### CHANGELOG Keywords by Category

| Category | Keywords to search |
|----------|-------------------|
| `deprecation` | "drop", "dropped", "remove", "removed", "no longer", "deprecated", "discontinue" |
| `version_date` | "release", "released", "version", date patterns (YYYY-MM-DD) |
| `compatibility` | "support", "supported", "require", "minimum", "compatible" |
| `new_feature` | "add", "added", "new", "introduce", "implement" |
| `fix` | "fix", "fixed", "resolve", "resolved", "bug", "issue" |

### Verification Checklist for CHANGELOG claims

```
□ 1. Found CHANGELOG/release notes?
□ 2. Found section for specific version?
□ 3. Found exact text that confirms claim?
□ 4. Copied exact quote?
□ 5. Noted source location (file:section)?

If any □ is unchecked → status ≠ "verified"
```

### Common False Positive Patterns

| Claim Type | False Positive Risk | How to Avoid |
|------------|---------------------|--------------|
| "Dropped X" | Confusing deprecation with removal | Look for exact "drop" keyword |
| "Improved Y" | General improvement vs specific | Need exact feature mention |
| "Released Z" | Announced vs actually released | Check tag date, not blog date |
| "Supports A" | Experimental vs GA support | Check for "experimental" qualifier |

---

## Integration Notes

### Serena MCP

```python
# Read memory
mcp__serena__read_memory(memory_file_name="factcheck-patterns")

# Write/update memory
mcp__serena__write_memory(
    memory_file_name="factcheck-patterns",
    content="..."
)

# Edit specific section
mcp__serena__edit_memory(
    memory_file_name="factcheck-patterns",
    needle="## databases",
    repl="## databases\n- new pattern",
    mode="literal"
)
```

### Vector Memory MCP

```python
# Store lesson
mcp__vector-memory__vm_store(
    content="Lesson learned...",
    memory_type="lesson",
    tags=["factcheck", "databases"]
)

# Search similar
mcp__vector-memory__vm_search(
    query="factcheck databases version errors",
    memory_type="lesson",
    top_k=5
)

# List all
mcp__vector-memory__vm_list(memory_type="lesson", limit=50)
```
