# Master Plan Template

The **master plan** is the committed source-of-truth in `docs/plans/`, written by the master planner, reviewed by the master plan reviewer, and approved by a human via `/discuss` before any **implementation** seam begins (research seams in spike-first sessions run against the draft — see **Draft accretion rules**). PRD-grade, adapted for SEAMS.

**Its job: be a great _source_ for carving seams — NOT a list of seams.** The seam planner reads this plan plus current code and dynamically carves the **next coherent approval outcome**, repeatedly, using the largest slice that still reviews as one cumulative diff. So capture *intent, evidence, decisions, constraints, scope* — not a seam-by-seam breakdown. The **Scope Areas** below are dependency-ordered outcomes (like PRD user stories); one area may take one seam or several. Seam count is not knowable up front — the seam scoper and planner decide boundaries.

Clarify before drafting: if the issue is ambiguous on problem, scope, or success criteria, reflect clarifying answers here (coordinator gathers from user, PRD interview style). Capture anything unresolved under **Open Questions**.

Every new master plan starts with the static YAML identity block below. The coordinator records its path with `seams set plan <path>` as soon as the draft exists; review and human approval are then recorded in the append-only records ledger via `seams record` (by the reviewer and the completed `/discuss` session), never in front matter or prose. Once approved, the document is immutable: approval records bind its content digest, any hand edit routes it back to review, and per-seam progress is derived by `seams progress` from the ledger — not from edits to this file.

**Draft accretion rules.** Before approval the plan is a draft, and in spike-first sessions (`phase: plan_draft`) it is a *workable* draft: research-seam findings append checklist items freely, with no review event per amendment. Three rules hold in every state, draft or approved:

- **Checklist IDs are append-only forever.** Never renumber, never repurpose; a dropped item is marked dropped-with-evidence, not deleted.
- **The goal / success-criteria preamble is the fixed star.** Changing it after approval is a full re-review event, not a delta.
- **Front matter stays static identity.** New lifecycle facts (research records, submission, approval) live in the ledger, never in this file.

A spike-first draft may also never be submitted at all: when the driving question is answered and there is nothing to build, the session ends `done=true` with the research reports as the deliverable — that is a success state, not an unfinished plan.

## File Naming

```
docs/plans/YYYY-MM-DD-{short-slug}.md
```

## Skeleton

```markdown
---
artifact: master_plan
issue: GH-000
title: "Descriptive title"
created_by: master_planner
created_at: "YYYY-MM-DD"
---

# {Descriptive title}

- **Issue:** [#NNN](https://github.com/{owner}/{repo}/issues/NNN) — *issue title*
- **Date:** YYYY-MM-DD
- **Verified against:** `main` @ `<short-sha>` — line numbers may drift; **prefer
  symbol/function names** over line numbers throughout.

## Overview / Problem

What this is and the problem it solves. Concrete pain, risk, or opportunity, and
who is affected. Enough that a fresh agent understands the "why" without external
context.

## Goals

Specific, measurable objectives (bullet list). What this work achieves.

## Current State (evidence)

How it works today, with concrete `path:symbol` references. What exists, what is
missing, what is partially done. Ground truth the seam planner reasons against —
specific and verified, not assumed.

## Desired End State

What "done" looks like — behavior, data shape, contracts. The *shape* of the
solution, not the steps to get there.

## Locked Decisions

Non-negotiable choices, each with a one-line rationale (options → chosen → why).
These constrain every seam. Anything open goes under Open Questions, not here.

## Invariants & Constraints

Rules every seam must respect however it's sliced — e.g. tenant scoping,
additive/backward-compatible contract changes, reversible migrations, error paths
report to Sentry, no hand-edited generated caches, deploy-safety. Pull
project-specific guardrails relevant to this work from `AGENTS.md` and
`docs/agents/**`.

## Definition of Done (applies to every seam)

Global quality gates each seam must satisfy before the final commit and any
publication (per-seam reviewer enforces). Beyond the universal bars in **Quality Standards** and the commands in
**Verification Policy**, note plan-specific gates here, e.g.:

- Acceptance criteria for the slice met.
- Tests written and passing; new non-trivial branches covered.
- Docs/`.sqlx`/migrations handled per project rules.

## Patterns & Utilities to Reuse

Existing helpers, traits, conventions, prior art to reuse instead of reinventing,
with paths. Steers seams toward the grain of the codebase.

## Functional Requirements

Numbered, unambiguous, referenceable requirements (seam plans cite these):

- **FR-1:** The system must …
- **FR-2:** When a user does X, the system must …

## Scope Areas (backlog — NOT seams)

Dependency-ordered **outcomes** with stable IDs for traceability (seam reports
cite these in `checklist_ids`). Each: an outcome with verifiable acceptance
criteria and an affected-area hint. Prefer additive/independently-shippable
outcomes (each could in principle land without breaking the system).
Scope areas stay outcome-level: no `commit_slots` or Planned Commits tables in a master plan — slot slicing is per-seam planner work, and slots bound a seam, not a CH item.

- [ ] **CH-001 — {outcome}.** Acceptance: {verifiable criteria}. Likely touches:
  {areas/crates/files}. (Refs: FR-1, FR-2)
- [ ] **CH-002 — {outcome}.** Acceptance: {verifiable criteria}. Likely touches:
  {areas}.

> Ordering is a dependency hint (foundational first), not a seam sequence.

## Out of Scope (Non-Goals)

What this plan explicitly does **not** cover. Keeps dynamic seam-carving from
drifting.

## Risks & Open Questions

Risks, unknowns, questions that could change the approach mid-flight. Flag
anything a seam might discover that should trigger re-planning rather than a quiet
workaround. Resolve questions during the clarifying step so this stays minimal.

## Verification Strategy & Success Metrics

How we'll know the whole change works: test types, integration/e2e or Bugatti
flows, acceptance for the overall outcome, measurable success metrics. Per-seam
verification is decided per seam (see **Verification Policy**); this is the
end-to-end bar.

## Rollback / Safety

For schema, behavior, billing, or data-state work: how to back out safely, and
deploy-ordering constraints. State `N/A` if genuinely not applicable.

## Progress Log

Append-only as seams land (seam ID → what shipped → commit). Maintained through
the seam process, not edited ad hoc.
```
