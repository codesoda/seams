# Seam Report Template

Copy this skeleton to `.seams/{issue}/NNNN-{ids}-{slug}-report.md` (same `NNNN`
as the plan). The YAML front matter is the skim index (see `front-matter.md`);
the sections below it are the full reviewable body. Field semantics live in
`seam-report-format.md`.

```markdown
---
artifact: seam_report
issue: GH-000
seam_id: "0001"
title: "Short title"
status: reported
tier: 1
tier_rationale: "Tier 1 because the implemented diff remains docs/config/test-only per .seams/config/_tiers.md."
checklist_ids: ["CH-001"]
branch: "branch-name"
pr_strategy: "{per .seams/config/_branching.md}"
seam_pr_shape: "{per .seams/config/_branching.md}"
merge_strategy: "{per .seams/config/_branching.md}"
plan_doc: docs/plans/example.md
plan_path: .seams/GH-000/0001-CH-001-example-plan.md
description: "Describe what this report contains and what changed."
summary: "One sentence completion summary."
key_points:
  - "Key completed change."
  - "Verification result."
  - "Follow-up or residual risk."
changed_files: []
verification_summary: "Not run yet."
review_verdict: pending
commit: null
followups: []
next_seam: null
created_by: seam_reporter
created_at: "YYYY-MM-DD"
---

# Seam Report: 0001 - Short title

The front matter above is the skim index. The sections below remain the full
reviewable report body.

## Header

- **Seam plan**: `.seams/GH-000/0001-CH-001-example-plan.md`
- **Issue**: `GH-000`
- **Branch**: `branch-name`
- **PR Strategy**: {per `.seams/config/_branching.md`}
- **Seam PR Shape**: {per `.seams/config/_branching.md`}
- **Checklist IDs**: `CH-001`
- **Approval Tier**: Tier 1 - docs/config/test-only, per `.seams/config/_tiers.md`
- **Tier Rationale**: one concise sentence matching front matter; detailed
  evidence lives in **Tier and Gate Check** below.
- **Merge Strategy**: {per `.seams/config/_branching.md`}
- **Plan document**: `docs/plans/example.md`

## What Changed

Group by domain. For each entry, name the file, symbol, checklist ID, and why it
changed.

## Seam Boundary Check

- **Approved slice**: restate the commit-sized slice from the approved plan.
- **Implemented slice**: whether the staged diff stays inside that slice.
- **Checklist remainder**: parts of the checklist IDs intentionally left for
  later seams.
- **Overscope check**: `Pass`, or explain any separable work that should be split
  before approval.

## Tier and Gate Check

- **Approved tier**: restate the plan's tier and the exact category from
  `.seams/config/_tiers.md`.
- **Actual diff tier**: whether the staged diff still matches the approved tier.
  If the diff changes the tier or adds a new tier-driving surface, stop and route
  back to the coordinator instead of broadening the report.
- **Gate status**: which plan/report gates apply. For Tier 3, the plan already
  required reviewer plus `/discuss` human approval before implementation, and the
  report still requires report-reviewer approval plus `/discuss` human approval
  before commit.
- **Risk alignment**: tie the implemented risk matrix to the tier/gate decision.

## Grounding and Standards

List `AGENTS.md`, `docs/agents/**`, ADRs, local patterns consulted, or state that
no known standard was found.

## Production Deploy Safety

State the deploy/merge safety required by `.seams/config/_branching.md`.

## Staged Files

List every staged file relative to repo root.

## Verification Completed

List every command with its exact result. State what was not covered. Bugatti/e2e
results must include run IDs and evidence paths.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Example | Example consequence | Agent may decide | Addressed |

## Deferred Cleanup

State `None` or list every temporary bridge and its cleanup checklist ID.

## Manual Review Guide

Tell the reviewer exactly what to inspect and how to re-run verification.

## If Approved

- Proposed commit message:
- Next seam candidate:
```
