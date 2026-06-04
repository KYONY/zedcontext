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
