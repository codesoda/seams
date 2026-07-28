# Seam Report Template

Copy this skeleton to `.seams/{issue}/NNNN-{ids}-{slug}-report.md` (same `NNNN`
as the plan). YAML front matter is the skim index (see **Seam Front Matter**);
sections below are the full reviewable body. Field semantics live in
**Seam Report Format**.

```markdown
---
artifact: seam_report
issue: GH-000
seam_id: "0001"
title: "Short title"
tier: 1
tier_rationale: "Tier 1 because the implemented diff remains docs/config/test-only per **Approval Tiers**."
checklist_ids: ["CH-001"]
branch: "branch-name"
pr_strategy: "{per **Branching Strategy**}"
seam_pr_shape: "{per **Branching Strategy**}"
merge_strategy: "{per **Branching Strategy**}"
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
followups: []
next_seam: null
created_by: seam_reporter
created_at: "YYYY-MM-DD"
---

# Seam Report: 0001 - Short title

Front matter above is the skim index — seam plan path, issue, branch, tier,
checklist IDs, PR/merge strategy, and plan doc all live there, so no
separate header. Sections below are the full reviewable body. Write terse and
tier-proportional per **Writing Style**; the report is a **delta against the
approved plan**, not a re-description.

## Tier 3 Callout

**Tier 3 seams only — omit entirely for Tier 1/2.** Up-front summary of the Tier 3
work done in this seam, read first. State **what Tier 3 change shipped**, **where
it lives** (What Changed entry / file + symbol), and its **blast radius** (the
user-visible behavior or stored-data change now in the diff). See **Seam Report
Format** for field semantics and the bar each line must hit. Full evidence and
gates remain in **Tier and Gate Check** below.

## What Changed

Group by domain. Per entry: file, symbol, checklist ID, why it changed. Where the
diff matched the plan, say "per plan" — don't re-explain the design. Call out
anything that diverged.

## Seam Boundary Check

- **Approved slice**: the slice from the approved plan (single commit, or its declared Planned Commits).
- **Implemented slice**: whether the reviewed diff (staged; multi-slot: cumulative) stays inside it.
- **Checklist remainder**: parts of the checklist IDs left for later seams.
- **Overscope check**: `Pass`, or explain separable work that should be split
  before approval.

## Tier and Gate Check

- **Approved tier**: the plan's tier and exact category from **Approval Tiers**.
- **Actual diff tier**: whether the reviewed diff (staged; multi-slot: cumulative) still matches it. If the diff
  changes the tier or adds a new tier-driving surface, stop and route back to the
  coordinator instead of broadening the report.
- **Gate status**: which plan/report gates apply. Tier 3: plan already required
  reviewer plus `/discuss` human approval before implementation; report still
  requires report-reviewer approval plus `/discuss` human approval before the final commit and any publication.
- **Risk alignment**: tie the implemented risk matrix to the tier/gate decision.

## Grounding and Standards

List `AGENTS.md`, `docs/agents/**`, ADRs, local patterns consulted, or state no
known standard was found.

## Production Deploy Safety

State the deploy/merge safety required by **Branching Strategy**.

## Staged Files

List every staged file relative to repo root (multi-slot: final slot's files; review scope is the cumulative diff).

## Verification Completed

Every command with its exact result. State what was not covered. Bugatti/e2e
results must include run IDs and evidence paths. Multi-slot seams: cite each recorded slot's evidence run-id.

## Risk Matrix

Only changes or new risks vs the plan; otherwise state "Unchanged from plan."

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Example | Example consequence | Agent may decide | Addressed |

## Deferred Cleanup

State `None` or list every temporary bridge and its cleanup checklist ID.

## Manual Review Guide

Only non-obvious review steps; cite recorded run-ids/evidence paths instead of
hand-deriving commands. Don't restate the staged-file list.

## If Approved

- Proposed commit message:
- Next seam candidate:
```
