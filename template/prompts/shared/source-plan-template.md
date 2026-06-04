# Source Plan Template

The **source plan** is the committed source-of-truth document in `docs/plans/`. It
is written by the source planner, reviewed by the source plan reviewer, and
human-approved via `/discuss` before any seam begins. It is a PRD-grade document
adapted for SEAMS.

**Its job is to be a great _source_ for carving seams — not a list of seams.**
The seam planner reads this plan plus the current code and dynamically carves the
**smallest reviewable next change**, repeatedly. So this document captures
*intent, evidence, decisions, constraints, and scope* — and deliberately does
**not** prescribe a seam-by-seam breakdown. The **Scope Areas** below are
dependency-ordered outcomes (like PRD user stories); one area may take several
seams. Seam count is not knowable up front — the seam planner decides boundaries.

Clarify before drafting: if the issue is ambiguous on problem, scope, or success
criteria, the clarifying answers (gathered by the coordinator from the user, PRD
interview style) should be reflected here. Capture anything still unresolved under
**Open Questions**.

## File Naming

```
docs/plans/YYYY-MM-DD-{short-slug}.md
```

## Skeleton

```markdown
# {Descriptive title}

- **Issue:** [#NNN](https://github.com/{owner}/{repo}/issues/NNN) — *issue title*
- **Date:** YYYY-MM-DD
- **Status:** draft | approved | in progress | done
- **Verified against:** `main` @ `<short-sha>` — line numbers may drift; **prefer
  symbol/function names** over line numbers throughout.

## Overview / Problem

What this is and the problem it solves. The concrete pain, risk, or opportunity,
and who is affected. Enough that a fresh agent understands the "why" without
external context.

## Goals

Specific, measurable objectives (bullet list). What this work achieves.

## Current State (evidence)

How it actually works today, with concrete `path:symbol` references (prefer names
over line numbers). What already exists, what is missing, what is partially done.
This is the ground truth the seam planner reasons against — be specific and
verified, not assumed.

## Desired End State

What "done" looks like in terms of behavior, data shape, and contracts — the
*shape* of the solution, not the steps to get there.

## Locked Decisions

The non-negotiable choices, each with a one-line rationale (options considered →
chosen → why). These constrain every seam. Anything still open goes under Open
Questions, not here.

## Invariants & Constraints

Rules every seam must respect regardless of how it is sliced — e.g. tenant
scoping, additive/backward-compatible contract changes, reversible migrations,
error paths report to Sentry, no hand-edited generated caches, deploy-safety.
Pull the project-specific guardrails relevant to this work from `AGENTS.md` and
`docs/agents/**`.

## Definition of Done (applies to every seam)

Global quality gates each seam must satisfy before commit (the per-seam reviewer
enforces these), e.g.:

- Acceptance criteria for the slice met.
- Tests written and passing; new non-trivial branches covered.
- Format/lint/build clean (per `.seams/config/_verification.md`).
- Docs/`.sqlx`/migrations handled per project rules.

## Patterns & Utilities to Reuse

Existing helpers, traits, conventions, and prior art to use instead of
reinventing, with paths. Steers seams toward the grain of the codebase.

## Functional Requirements

Numbered, unambiguous, referenceable requirements (seam plans cite these):

- **FR-1:** The system must …
- **FR-2:** When a user does X, the system must …

## Scope Areas (backlog — NOT seams)

Dependency-ordered **outcomes** with stable IDs for traceability (seam reports
cite these in `checklist_ids`). Each is an outcome with verifiable acceptance
criteria and an affected-area hint — **not** a step and **not** a seam. Prefer
additive/independently-shippable outcomes (each could in principle land without
breaking the system). One area may require several seams; the seam planner carves
the smallest next change from these areas against the live code.

- [ ] **CH-001 — {outcome}.** Acceptance: {verifiable criteria}. Likely touches:
  {areas/crates/files}. (Refs: FR-1, FR-2)
- [ ] **CH-002 — {outcome}.** Acceptance: {verifiable criteria}. Likely touches:
  {areas}.

> Ordering is a dependency hint (foundational first), not a seam sequence. Do
> **not** expand these into prescriptive seam steps here — that is the seam
> planner's job, per seam, against the live code.

## Out of Scope (Non-Goals)

What this plan explicitly does **not** cover. This boundary is what keeps dynamic
seam-carving from drifting.

## Risks & Open Questions

Risks, unknowns, and questions that could change the approach mid-flight. Flag
anything a seam might discover that should trigger re-planning rather than a quiet
workaround. Ideally resolve questions during the clarifying step so this is
minimal.

## Verification Strategy & Success Metrics

How we will know the whole change works: test types, integration/e2e or Bugatti
flows, acceptance for the overall outcome, and any measurable success metrics.
Per-seam verification is decided per seam (see `.seams/config/_verification.md`);
this is the end-to-end bar.

## Rollback / Safety

For schema, behavior, billing, or data-state work: how to back out safely, and any
deploy-ordering constraints. State `N/A` if genuinely not applicable.

## Progress Log

Append-only as seams land (seam ID → what shipped → commit). Maintained through
the seam process, not edited ad hoc.
```
