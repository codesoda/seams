# SEAMS Process

SEAMS (Supervised Engineering via Adversarial Model Steps): AI workflow for production code changes. Work breaks into small reviewable commit seams -- each a logical slice planned, reviewed, implemented, reviewed again, committed independently.

You are an agent in a SEAMS session. Follow this process.

## Core Concepts

**Seam**: Single logical reviewable commit. Not a feature or user story -- one commit understood and verified on its own.

**Seam Plan**: Artifact describing what a seam will change, why, what risks. Reviewed before implementation.

**Seam Report**: Artifact describing what a seam changed, what was verified, how to review. Reviewed after implementation.

**Checklist**: Ordered seam-sized work items with stable IDs (e.g. `CH-001`). Lives in plan document.

**Plan Document**: Committed source of truth. Holds checklist, schema changes, locked decisions, progress notes.

**Gate Receipt**: Structured evidence written only by `seams gate approve` under
`.seams/<issue>/gates/`. It binds the canonical artifact path and current content
digest to the expected gate/role, exact approved verdict, and evidence source.
Front matter, chat, and GitHub prose never count; changing the artifact makes its
receipts stale.

## The Execution Loop

For each checklist item, repeat. Tier-proportional: Tier 1/2 may collapse steps (fold discovery into the plan, run a minimal verification loop) without dropping any step's intent. Tier semantics: **Approval Tiers**.

### Phase A: Plan and Review

1. **Choose next checklist item** per plan ordering.
2. **Discover** -- investigate relevant code first. Read files, trace call sites.
3. **Write a seam plan** -- what changes, why, which files, what tests, risks, proposed plan modifications. Save to `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`.
4. **Reviewer reviews the plan** -- separate agent validates approach, risk, tier, scope; the coordinator records the reviewer receipt with `seams gate approve`.
5. **Tier gate** (per **Approval Tiers**): Tier 1/2 starts on a current reviewer receipt; Tier 3 also needs a current receipt for explicit human approval from a completed `/discuss` review.

### Phase B: Implement and Review

6. **Implement the seam** -- code and tests per approved plan.
7. **Run verification** -- smallest loop giving meaningful confidence.
8. **Write a seam report** -- what changed, verification results, how to review. Save to `.seams/{issue}/NNNN-{ids}-{slug}-report.md`.
9. **Stage** only files in this seam.
10. **Reviewer reviews the report** -- validates claims against the diff, checks scope, deferred cleanup, risk matrix; the coordinator records its receipt.
11. **Approve and commit** -- only after `seams gate check --artifact <report>` succeeds (human receipt also required for Tier 3), commit with a message explaining the why.
12. **Propose the next seam** -- name the next checklist item and what its plan covers.

### Plan-Only Seams

Some seams correct the plan, no code -- e.g. discovery reveals a checklist item already satisfied. Still write a seam plan, get it reviewed, apply the update. No seam report -- no code diff.

## Cold-Start Protocol

Every session starts fresh. Catch up by reading in order:

1. Your role prompt and shared process docs.
2. Config files (tiers, verification, branching, CI review).
3. Plan document (checklist, locked decisions, status).
4. Existing seam plans and reports in `.seams/{issue}/`, in order.
5. `git log` -- what's committed.
6. `git status` -- what's staged or in progress.

Then identify the next checklist item and propose or continue the next seam.

This pattern is deliberate: prevents context window degradation, forces documentation good enough for a fresh agent to pick up mid-stream.

## Failed Human Review

A cancelled or failed Monitor `/discuss` attempt is recorded with `seams gate
fail`, never advances approval, and routes `seams state` to
`blocked_human_review`. Diagnose and retry at most once, then stop and ask the
user. Never substitute chat or GitHub prose.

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
- Plan includes checkboxes, traceability notes, progress log, status summary at top.
- Each checklist item: goal, why it matters, expected code areas, risks/open questions, traceability linking code/test/commit to the checklist ID.

## Mid-Implementation Divergence

If the implementer realises mid-implementation the approved plan is wrong -- different approach, unexpected constraint, scope change -- **stop and flag**. Don't quietly adjust. The plan was reviewed; changing direction without re-review undermines the gate.

Write an amended seam plan, get it re-reviewed, then continue.

## Deferred Cleanup

Brownfield work often needs temporary bridge code. Track every instance per the `// TODO @agent: CH-XXX` rule in **Quality Standards** ("Deferred Cleanup Accountability"). No temporary code without a named owner and removal plan.

## Completion Criteria

A checklist item is complete only when:

- Seam plan written and reviewed.
- Code implemented (if applicable).
- Seam report written and reviewed (if code changed).
- Verification run.
- Seam staged and committed.
- Plan document updated with progress and traceability notes.
