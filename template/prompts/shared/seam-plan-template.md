# Seam Plan Template

Copy this skeleton to `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`. The YAML front
matter is the skim index (see `front-matter.md`); the sections below it are the
full reviewable body. Field semantics for every section live in
`seam-plan-format.md`.

```markdown
---
artifact: seam_plan
issue: GH-000
seam_id: "0001"
title: "Short title"
status: planned
tier: 1
tier_rationale: "Tier 1 because this is docs/config/test-only per .seams/config/_tiers.md."
checklist_ids: ["CH-001"]
branch: "branch-name"
pr_strategy: "{per .seams/config/_branching.md}"
seam_pr_shape: "{per .seams/config/_branching.md}"
merge_strategy: "{per .seams/config/_branching.md}"
plan_doc: docs/plans/example.md
description: "Describe what this plan contains and why this seam exists."
summary: "One sentence summary."
key_points:
  - "Key planned change."
  - "Main boundary."
  - "Verification focus."
depends_on: []
expected_files: []
risk_flags: []
requires_human_approval: false
created_by: seam_planner
created_at: "YYYY-MM-DD"
---

# Seam Plan: 0001 - Short title

The front matter above is the skim index — issue, branch, tier, checklist IDs,
PR/merge strategy, and plan doc all live there, so there is no separate header.
The sections below remain the full reviewable plan body. Write terse and
tier-proportional per `writing-style.md`; keep all implementer-facing detail.

## Tier 3 Callout

**Tier 3 seams only — omit this section entirely for Tier 1/2.** Up-front summary
of the risky surface so it is the first thing the reviewer and human read. State
**what makes this Tier 3**, **where it lives** (Proposed Code Change entry), and
its **blast radius**. See `seam-plan-format.md` for the field semantics and the
bar each line must hit. Full evidence and gates remain in **Tier Rationale and
Gates** below.

## Discovery Summary

List concrete files, functions, and docs read. State what already exists, what is
missing, and any surprises that change the expected approach. *(Tier 1/2: 1-3
lines.)*

## Seam Boundary

- **Smallest slice now**: the exact commit-sized change this seam will make.
- **Checklist coverage**: the checklist IDs this seam contributes to. These IDs
  are traceability tags, not permission to finish the full checklist item.
- **Explicit non-scope**: the remaining parts of those checklist IDs left for
  later seams.
- **Why this is not smaller**: why this slice cannot be split further without
  losing compile, test, review, or deploy coherence.

## Tier Rationale and Gates

- **Tier evidence**: cite the matching category from `.seams/config/_tiers.md`.
  State exactly which surface makes the seam Tier 1, Tier 2, or Tier 3.
- **Gate impact**: name the plan and report gates required by that tier. For
  Tier 3, state that reviewer approval plus a `/discuss` human plan approval are
  required before implementation, and report-reviewer approval plus a `/discuss`
  human approval are required before commit (see `.seams/config/_review.md`).
- **Risk alignment**: how the risk matrix below supports the tier. If the tier is
  high only because independent concerns were bundled, split the seam instead.

## Design Decisions

For every non-trivial choice: **Options considered** / **Approach chosen** /
**Rationale** (evidence, existing pattern, or risk trade-off — "seemed cleaner" is
not acceptable). *(Tier 1/2: only real choices; skip when one approach is
obvious.)*

## Proposed Code Changes

Group by file or domain. Include exact symbols, signatures, and data shape when
known. A complete plan leaves zero architecture decisions for the implementer.

## Production Deploy Safety

State the deploy/merge safety required by `.seams/config/_branching.md`.

## Proposed Plan Changes

State `None` when there are no plan-document changes.

## Test Plan

List tests to add/update and the exact verification commands to run (per
`.seams/config/_verification.md`).

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Example | Example consequence | Agent may decide | Addressed |

*(Tier 1: "None material" is acceptable.)*

## Deferred Cleanup

State `None` or list every temporary bridge with the `// TODO @agent: CH-XXX`
checklist ID that removes it.

## Dependencies

State `None` or list required prior seams, migrations, services, or approvals.
```
