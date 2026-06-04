# Report Template

## Base Sections (always included)

```markdown
# [Topic] — Research Report
> Date: YYYY-MM-DD | Quality: pending verification

## Summary
[2-3 sentences TL;DR]

## Key Findings
- Finding 1
- Finding 2
- Finding 3

## Detailed Analysis
### [Subsection 1]
...

## Conclusions & Recommendations
...

## Sources
- [Source 1](url) (source type)
- [Source 2](url) (source type)
```

## Example: Comparison Report

```markdown
# SQLite vs DuckDB for Analytics — Research Report
> Date: 2026-03-07 | Quality: 8/10

## Summary
DuckDB outperforms SQLite for analytical queries by 10-100x due to columnar storage and vectorized execution. SQLite remains better for OLTP workloads and embedded apps with <1GB data.

## Key Findings
- DuckDB processes 1M-row aggregations in ~50ms vs SQLite's ~2s (T1: official benchmarks)
- SQLite's WAL mode supports concurrent reads but single-writer; DuckDB supports concurrent reads natively
- Both are embeddable, single-file databases with zero configuration

## Comparison Table
| Criteria | SQLite | DuckDB |
|----------|--------|--------|
| Query type | OLTP | OLAP |
| Storage | Row-oriented | Columnar |
| Concurrency | WAL (single writer) | MVCC |

## Sources
- [DuckDB Benchmarks](https://duckdb.org/docs/benchmarks) (T1, official docs)
- [SQLite WAL Mode](https://sqlite.org/wal.html) (T1, official docs)
```

## Additional Sections (based on topic type from Phase 3)

- **comparison** → `## Comparison Table` (criteria × options)
- **timeline** → `## Timeline` with dates and events
- **technical** → `## Architecture`, `## Code Examples`
- **practical** → `## Step-by-Step Guide`, `## Common Pitfalls`
- **overview** → `## Market Landscape`, `## Key Players`

If Phase 3 identified gaps → add `## Limitations`
