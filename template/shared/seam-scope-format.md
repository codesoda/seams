# Seam Scope Format

Written by the **seam scoper** (the carve step) — a short, dedicated launch that runs **before** detailed seam planning. The scope answers one question: *what is the next seam, and what shape is it?* Its front-matter fields become the routing input for every downstream dispatch of the seam (planner, support agents, implementer, verifiers, reporter). Keep it small: carving is a scoping act, not a planning act.

The detailed seam plan must **restate and may refine** the scope. Tier may only move **up** without approval (escalation is free and unilateral — `seams record <artifact> --outcome escalated --target <2|3>`); de-escalation requires the human. A plan that contradicts its scope (different boundary, new subsystems) means the scope was wrong — supersede it and re-carve rather than silently diverging. A **Tier 1 scope is the seam's only document**: the whole fixer lifecycle (fix → one `seams verify` → `verified --evidence` → commit → handoff) records on the scope and no plan or report is ever written.

## File Naming

```
.seams/{issue}/NNNN-{checklist-ids}-{short-slug}-scope.md
```

`NNNN` is the same sequence number the seam's plan and report will use.

## Format: front matter only

A seam scope is **frontmatter-only markdown** (`seam-scope.v1`). The body is optional and at most a few lines of context for the planner; everything that matters lives in the YAML:

```yaml
---
artifact: seam_scope
issue: gh-1001
seam_id: "0007"
checklist_ids: [CH-004]
accomplishes: "Selector falls back to last-good snapshot when staleness exceeds threshold"
boundary: "selector read path only; no schema or write-path changes"
non_scope: ["retention policy", "admin UI"]
provisional_tier: 3
risk_flags: [selector-serving-behavior-change]
expected_surface:
  files: ["crates/api/src/selector.rs"]
  subsystems: [api]
  languages: [rust]
known_unknowns: ["caller retry behavior unconfirmed"]
task_kind_hint: localized_implementation
---
```

Field rules:

- **`accomplishes`** — one sentence, outcome-shaped, no implementation detail.
  It seeds the plan's **Human Summary** first line (the surface the human gate
  reads), so write it in product language a non-implementer understands.
- **`boundary`** — what the seam owns; phrased so a reviewer can detect a plan that exceeds it.
- **`non_scope`** — the adjacent things this seam explicitly does *not* touch.
- **`provisional_tier`** — proposed tier per the **Approval Tiers** stage-existence matrix; the scope record's `--details` carries its one-line justification. Any agent may raise it later (free escalation); only the human may lower it.
- **`risk_flags`** — free-form slugs; flags touching risk-floor domains (auth, authz, schema, billing, permissions, secrets, migrations) force Tier 3 routing floors regardless of the declared tier.
- **`expected_surface`** — files/subsystems/languages the seam is expected to touch. Estimates, not commitments; used for routing breadth signals.
- **`known_unknowns`** — what the carver could not determine; these seed the planner's discovery.
- **`task_kind_hint`** — one of the ten task varieties (`file_test_discovery`, `callsite_tracing`, `mechanical_edit`, `localized_implementation`, `cross_cutting_implementation`, `root_cause_debugging`, `architecture_and_seam_slicing`, `adversarial_review`, `command_verification`, `evidence_synthesis`); a hint, not a binding classification.

Lifecycle facts never live in front matter. The scope is digest-bound in the ledger like every other artifact:

```
seams record .seams/{issue}/NNNN-…-scope.md --outcome recorded --source agent-session:<scoper-session-id> --details "<one-line tier justification>" --agent seam-scoper
```

Editing a recorded scope makes the record stale (digest binding) — re-record it, or supersede and re-carve when the seam's shape actually changed.

Lint before recording: `seams matter --check <scope-file>`.
