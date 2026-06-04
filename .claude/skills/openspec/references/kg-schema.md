# Knowledge Graph Schema for OpenSpec

## Entity Types

| Type | Name Pattern | Observations |
|------|-------------|-------------|
| Feature | `feature/<name>` | Status (proposed/in_progress/completed/archived), created_date, change_dir |
| Spec | `spec/<feature>/<name>` | Type (ADDED/MODIFIED/REMOVED), file_path, requirement summary |
| Component | `component/<name>` | Description, file paths, role in architecture |
| Decision | `decision/<feature>/<short-name>` | Description, rationale, alternatives_considered, date |
| Task | `task/<feature>/<number>` | Description, status (pending/done), from tasks.md |

## Relations

| From | Relation | To | Meaning |
|------|----------|-----|---------|
| Feature | implements | Spec | Feature fulfills this specification |
| Feature | depends_on | Feature | Must complete dependency first |
| Feature | modifies | Component | Feature changes this component |
| Decision | part_of | Feature | Decision was made in context of feature |
| Decision | supersedes | Decision | New decision replaces old one |
| Task | part_of | Feature | Task belongs to feature's tasks.md |
| Spec | affects | Component | Spec has requirements about this component |

## Example Queries

```
"What specs affect the auth component?"
→ search_nodes("auth") → find component/auth
→ find Spec entities with "affects" relation

"What decisions led to feature X?"
→ open_nodes(["feature/X"])
→ find Decision entities with "part_of" relation

"What features are blocked?"
→ search_nodes("feature") → check depends_on relations
→ find features whose dependencies aren't archived
```

## Graceful Degradation

- KG server unavailable (disabled in settings) → skip silently, log "KG: skipped (server disabled)"
- Individual create_entities fails → log warning, continue with VM + Serena
- KG data is supplementary — VM + Serena are sufficient for core functionality
- Never block pipeline on KG failures
