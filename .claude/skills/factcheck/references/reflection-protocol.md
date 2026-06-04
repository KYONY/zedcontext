# Reflection Protocol Reference

## Session Analysis

Analyze:
- What types of errors were found?
- Which sources were reliable?
- Which search queries worked?
- What can be improved?

## Update Serena memories (via Haiku sub-agent)

Delegate Serena update to sub-agent:

```
Task(
  subagent_type="general-purpose",
  model="haiku",
  description="Factcheck: update Serena memories",
  prompt="""Using Serena MCP (mcp__serena__*):

1. mcp__serena__read_memory("factcheck-patterns") — current patterns
2. mcp__serena__read_memory("factcheck-history") — current history

3. Update factcheck-patterns — add new insights:
   - Domain: {domain}
   - New error patterns: {new_patterns}
   - Reliable sources: {reliable_sources}
   - Effective queries: {effective_queries}

4. Update factcheck-history — add record:
   - {date}: {filename}
   - Domain: {domain}, Claims: {total}, Errors: {errors}, Warnings: {warnings}
   - Error types: {error_categories}
   - Lessons: {key_lessons}

Use mcp__serena__edit_memory for partial edits."""
)
```

## Update Vector memory

```
mcp__vector-memory__vm_store(
  content="When checking {domain} documents, {lesson_learned}",
  memory_type="lesson",
  tags=["factcheck", "{domain}"]
)

mcp__vector-memory__vm_store(
  content="Error pattern in {domain}: {error_pattern}",
  memory_type="pattern",
  tags=["factcheck", "{domain}", "error-pattern"]
)

mcp__vector-memory__vm_store(
  content="Verified fact: {verified_fact}. Source: {source}",
  memory_type="fact",
  tags=["factcheck", "{domain}", "{topic}"]
)
```

## Output reflection summary

```markdown
## Reflection Summary

### Actions Taken
- Claims checked: {total}
- Errors found: {errors}
- Fixed: {fixed}

### Lessons learned
1. {lesson_1}
2. {lesson_2}

### Updated in memory
- Serena: factcheck-patterns ({n} new patterns added)
- Serena: factcheck-history (record added)
- Vector: {m} new entries (lessons, patterns, facts)

### Impact on future checks
- Domain "{domain}" now has specific patterns
- Source "{source}" added as reliable for {domain}
- Query "{query}" will be used for {category}
```
