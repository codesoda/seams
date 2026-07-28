# Seam Plan Template

Copy this skeleton to `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`. YAML front matter
is the skim index (see **Seam Front Matter**); sections below are the full
reviewable body. Field semantics live in **Seam Plan Format**.

```markdown
---
artifact: seam_plan
issue: GH-000
seam_id: "0001"
title: "Short title"
tier: 1
tier_rationale: "Tier 1 because this is docs/config/test-only per **Approval Tiers**."
# commit_slots: 2  — slot-declaring plans; composed by seams plan --commit-slots N
checklist_ids: ["CH-001"]
branch: "branch-name"
pr_strategy: "{per **Branching Strategy**}"
seam_pr_shape: "{per **Branching Strategy**}"
merge_strategy: "{per **Branching Strategy**}"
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
seam_kind: implementation # implementation | plan_only
created_by: seam_planner
created_at: "YYYY-MM-DD"
---

# Seam Plan: 0001 - Short title

Front matter above is the skim index — issue, branch, tier, checklist IDs,
PR/merge strategy, and plan doc all live there, so no separate header. Sections
below are the full reviewable body. Write terse and tier-proportional per
**Writing Style**; keep all implementer-facing detail.

## Tier 3 Callout

**Tier 3 seams only — omit entirely for Tier 1/2.** Up-front summary of the risky
surface, read first. State **what makes this Tier 3**, **where it lives**
(Proposed Code Change entry), and its **blast radius**. See **Seam Plan Format**
for field semantics and the bar each line must hit. Full evidence and gates remain
in **Tier Rationale and Gates** below.

## Discovery Summary

Findings and surprises only — what exists, what is missing, what differs from
plan assumptions. Not a reading list of files or instruction docs consulted.
*(Tier 1/2: 1-3 lines.)*

## Seam Boundary

- **Smallest slice now**: the exact change this seam makes — one commit by default, or the declared Planned Commits sequence on a `commit_slots` plan.
- **Checklist coverage**: checklist IDs this seam contributes to — traceability
  tags, not permission to finish the full item.
- **Explicit non-scope**: remaining parts of those IDs left for later seams.
- **Why this is not smaller**: why the slice cannot be split further without losing
  compile, test, review, or deploy coherence.

## Tier Rationale and Gates

- **Tier evidence**: cite the matching category from **Approval Tiers**. State
  which surface makes the seam Tier 1, 2, or 3.
- **Gate impact**: name the plan and report gates that tier requires. Tier 3:
  reviewer approval plus a `/discuss` human plan approval before implementation
  (on a multi-slot plan that approval covers the declared slot list), and
  report-reviewer approval plus a `/discuss` human approval before the
  final commit and any publication (see **Review Process**).
- **Risk alignment**: how the risk matrix below supports the tier. If high only
  because independent concerns were bundled, split the seam.

## Design Decisions

Every non-trivial choice: **Options considered** / **Approach chosen** /
**Rationale** (evidence, existing pattern, or risk trade-off — "seemed cleaner" not
acceptable). *(Tier 1/2: only real choices; skip when one approach is obvious.)*

## Proposed Code Changes

Group by file or domain. Pin the contract — exact symbols, signatures, data
shapes, invariants — without transcribing full implementations (verbatim code
only where exactness is the safety mechanism). A complete plan leaves zero
architecture decisions for the implementer.

## Planned Commits

Required whenever `commit_slots` is declared (any N, including 1); omit only
for legacy plans with no `commit_slots` field.

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | One-line commit scope | Files/symbols | Minimal verification command |
| c2 | One-line commit scope | Files/symbols | Minimal verification command |

## Production Deploy Safety

State the deploy/merge safety required by **Branching Strategy**.

## Proposed Plan Changes

State `None` when there are no plan-document changes.

## Test Plan

List tests to add/update and the exact verification commands to run (per
**Verification Policy**).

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
