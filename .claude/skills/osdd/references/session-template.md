---
id: osdd-{hash}
feature: "{feature name}"
status: in-progress
current_phase: 0
next_phase: 1
spec: ""
plan: ""
base_commit: ""
scope_authority: ""        # source id (in sources.md) that defines in-scope items; "" = none
sources: "sources.md"       # source manifest path; "" = none
ground_status: ""           # grounded | blocked | human-checkpoint | not-run | no-op
created: "{ISO 8601}"
updated: "{ISO 8601}"
metrics:
  steps_total: 0
  steps_completed: 0
  steps_first_pass: 0
  reworks: 0
  reflect_cycles: 0
  facts_verified: 0          # facts checked against a source at GROUND
  facts_unsourced: 0         # facts the user had to ratify as assumptions
  out_of_scope_blocked: 0    # items blocked by the scope set-diff
  phase_times: {}
---

# OSDD Session: {feature name}

## Decisions Log

<!-- Append key decisions as they happen -->

## Phase Outputs

<!-- Each phase appends its summary here -->
