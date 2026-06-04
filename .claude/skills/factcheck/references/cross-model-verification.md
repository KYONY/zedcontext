# Cross-Model Verification Reference

## Gemini Cross-Model Verification

**Runs PARALLEL** with main Sonnet verification agents.
Uses Gemini Search grounding for independent verification of HIGH-impact claims.

```
Task(
  subagent_type="general-purpose",
  model="haiku",
  max_turns=10,
  description="Factcheck: gemini cross-verify",
  prompt="""
  Independent verification of HIGH-impact claims via Gemini Search (cross-model).

  CLAIMS TO VERIFY:
  [insert only HIGH-priority claims: version_date, technical_spec, benchmark, literal_quote — max 10]

  STEPS:
  1. For each claim:
     mcp__gemini__gemini_search(
       prompt="Verify: [claim text]. Is this accurate as of {current_date}? Provide source.",
       model="flash"
     )
  2. Classify result:
     - confirmed — Gemini confirms with source
     - needs_review — partial confirmation or discrepancy
     - contradicted — Gemini finds contradiction

  RESPONSE FORMAT:
  | # | Claim | Gemini Result | Status | Source |
  |---|-------|--------------|--------|--------|
  | 1 | [claim] | [what Gemini found] | confirmed/needs_review/contradicted | [URL] |

  Summary: confirmed N, needs_review N, contradicted N

  GUARDRAILS: Aim to complete in 7-8 turns. Prioritize most critical claims first.
  If Gemini MCP unavailable — return "Gemini unavailable" immediately.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [claims verified: N, confirmed: M, needs_review: K, contradicted: L]
  **If PARTIAL — Next Steps:** [which claims not checked]
  """
)
```

### Merge Strategy (orchestrator)

After completing BOTH verification paths (Sonnet agents + Gemini agent):

1. **Claim confirmed by BOTH** → confidence boost → status `verified` (HIGH confidence)
2. **Sonnet verified, Gemini needs_review** → keep Sonnet status, flag for manual review
3. **Sonnet uncertain, Gemini confirmed** → upgrade to `likely_ok`
4. **Discrepancy (one says error, other says ok)** → orchestrator reviews both sources, picks most reliable
5. **Gemini contradicted** → immediate flag regardless of Sonnet status
6. **Gemini unavailable** → graceful degradation, use only Sonnet results (no penalty to score)

Append `## Cross-Model Verification` section to factcheck report.

## Groq/Llama Cross-Model Verification

**Runs PARALLEL** with Sonnet + Gemini verification (all three launched in a single message).
Uses Groq/Llama 3.3 70B for independent verification of HIGH-impact claims from a different model family.

```
Task(
  subagent_type="general-purpose",
  max_turns=8,
  description="Factcheck: groq cross-verify",
  prompt="""
  Independent verification of HIGH-impact claims via Groq/Llama (cross-model).

  CLAIMS TO VERIFY:
  [insert only HIGH-priority claims: version_date, technical_spec, benchmark — max 8]

  STEPS:
  1. For each claim, call mcp__groq__chat_completion:
     mcp__groq__chat_completion(
       model="deepseek-r1-distill-llama-70b",
       temperature=0.2,
       max_completion_tokens=1500,
       messages=[{role: "user", content: "Verify this factual claim: [claim text].
         Is this accurate? Reply with JSON: {\"status\": \"confirmed|needs_review|contradicted\", \"explanation\": \"...\"}"}]
     )
  2. Aggregate results into table.

  RESPONSE FORMAT:
  | # | Claim | Llama Result | Status | Reasoning |
  |---|-------|-------------|--------|-----------|
  | 1 | [claim] | [what Llama assessed] | confirmed/needs_review/contradicted | [brief reasoning] |

  Summary: confirmed N, needs_review N, contradicted N

  GUARDRAILS: Aim to complete in 6-7 turns. Prioritize most critical claims first.
  If mcp__groq__chat_completion fails — return "Groq unavailable" immediately.

  ---
  **Status:** COMPLETE | PARTIAL
  **Summary:** [claims verified: N, confirmed: M, needs_review: K, contradicted: L]
  **If PARTIAL — Next Steps:** [which claims not checked]
  """
)
```

### Updated Merge Strategy (orchestrator)

After completing ALL verification paths (Sonnet + Gemini + Groq):

1. **Claim confirmed by 3/3** → VERY HIGH confidence → status `verified`
2. **Confirmed by 2/3** → HIGH confidence → status `verified`
3. **Confirmed by 1/3, others uncertain** → MEDIUM → status `likely_ok`
4. **Any verifier contradicted** → immediate flag → orchestrator reviews sources, picks most reliable
5. **Gemini unavailable** → use Sonnet + Groq (2-model merge)
6. **Groq unavailable** → use Sonnet + Gemini (original merge, no penalty)
7. **Both Gemini and Groq unavailable** → use Sonnet only (no penalty to score)

## Literal Quote Semantic Matching via Gemini

**For `literal_quote` category claims** where exact match was not found via WebFetch:

```
mcp__gemini__gemini_analyze(
  prompt="Compare these two texts. Is Text B a verbatim quote, close paraphrase, or loose paraphrase of Text A? Rate similarity 0-100%.",
  content="Text A (claimed quote): '{quoted_text}'\n\nText B (found in source): '{actual_text_in_source}'",
  model="flash"
)
```

The result is used to clarify status:
- similarity > 95% → `verified` (verbatim with minor punctuation differences)
- similarity 80-95% → `likely_ok` + "close paraphrase"
- similarity < 80% → `uncertain` + "loose paraphrase, consider removing quotes"
