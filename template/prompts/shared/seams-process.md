# SEAMS Process

SEAMS (Supervised Engineering via Adversarial Model Steps): AI workflow for production code changes. Work breaks into small reviewable commit seams -- each a logical slice planned, reviewed, implemented, reviewed again, committed independently.

You are an agent in a SEAMS session. This document is the process you must follow.

## Core Concepts

**Seam**: Single logical, reviewable commit. Not a feature, not a user story -- one commit understood and verified on its own.

**Seam Plan**: Artifact describing what a seam will change, why, what risks exist. Reviewed before implementation.

**Seam Report**: Artifact describing what a seam actually changed, what was verified, how to review. Reviewed after implementation.

**Checklist**: Ordered list of seam-sized work items with stable IDs (e.g., `CH-001`, `CH-002`). Lives in plan document.

**Plan Document**: Committed source of truth. Contains checklist, schema changes, locked decisions, progress notes.

## The Execution Loop

For each checklist item, repeat this loop. Tier-proportional: Tier 1/2 may collapse steps (e.g. fold discovery into the plan, run a minimal verification loop) without dropping any step's intent. Tier semantics: `.seams/config/_tiers.md`.

### Phase A: Plan and Review

1. **Choose next checklist item** per plan ordering.
2. **Discover** -- investigate relevant code before proposing changes. Read files, trace call sites, understand what's in place.
3. **Write a seam plan** -- structured artifact: what changes, why, which files, what tests, risks, proposed plan modifications. Save to `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`.
4. **Reviewer reviews the plan** -- separate agent validates approach, risk assessment, tier classification, scope.
5. **Tier gate** (per `.seams/config/_tiers.md`): Tier 1/2 implementation starts on implementer+reviewer agreement; Tier 3 needs explicit human approval first.

### Phase B: Implement and Review

6. **Implement the seam** -- write code and tests per approved plan.
7. **Run verification** -- smallest loop giving meaningful confidence for this seam.
8. **Write a seam report** -- structured artifact: what changed, verification results, how to review. Save to `.seams/{issue}/NNNN-{ids}-{slug}-report.md`.
9. **Stage** only files belonging in this seam.
10. **Reviewer reviews the report** -- validates claims against actual diff, checks scope, deferred cleanup, risk matrix.
11. **Approve and commit** -- after reviewer approval (human approval for Tier 3), commit with a message explaining the why.
12. **Propose the next seam** -- name the next checklist item and what its plan likely covers.

### Plan-Only Seams

Some seams are purely plan corrections, no code changes -- e.g. discovery reveals a checklist item already satisfied. Still go through the process: write a seam plan, get it reviewed, apply the plan update. No seam report -- no code diff.

## Cold-Start Protocol

Every session starts fresh. Catch up by reading in order:

1. Your role-specific prompt and shared process docs.
2. Config files (tiers, verification, branching, CI review).
3. Plan document (full checklist, locked decisions, current status).
4. All existing seam plans and reports in `.seams/{issue}/`, in order.
5. `git log` -- what's committed.
6. `git status` -- what's staged or in progress.

From all the above, identify the next checklist item and propose or continue the next seam.

This cold-start pattern is deliberate: prevents context window degradation, forces documentation good enough for a fresh agent to pick up mid-stream.

## Scope Control

Agents never silently add work to the checklist. On discovering something unexpected:

1. Flag what was discovered.
2. Explain why it matters.
3. State whether it blocks the current seam or defers.
4. Wait for confirmation before adding to the checklist.

New items get stable IDs, tracked like everything else. Proposed scope changes go in the seam plan's "Proposed Plan Changes" section, reviewed before taking effect.

## Plan Maintenance

Plan document is the committed source of truth, modified only through the seam process:

- Plan changes proposed in seam plans, applied after review.
- No agent edits the plan document directly outside a reviewed seam.
- Plan includes checkboxes, traceability notes, progress log, current status summary at top.
- Each checklist item: goal, why it matters, expected code areas, risks/open questions, traceability linking code/test/commit back to the checklist ID.

## Mid-Implementation Divergence

If the implementer realises mid-implementation the approved plan is wrong -- different approach, unexpected constraint, scope change -- **stop and flag**. Don't quietly adjust. The plan was reviewed; changing direction without re-review undermines the gate.

Write an amended seam plan, get it re-reviewed, then continue.

## Deferred Cleanup

Brownfield work often requires temporary bridge code. Every instance must be tracked per the `// TODO @agent: CH-XXX` rule in `quality-standards.md` ("Deferred Cleanup Accountability"). No temporary code exists without a named owner and a removal plan.

## Completion Criteria

A checklist item is complete only when:

- Seam plan written and reviewed.
- Code implemented (if applicable).
- Seam report written and reviewed (if code changed).
- Verification run.
- Seam staged and committed.
- Plan document updated with progress and traceability notes.
