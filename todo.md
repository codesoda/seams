# Prioritized GitHub Issues

This is a review-order index, not a second workflow state store. GitHub issue
state and each issue's acceptance criteria remain authoritative. Update this
table when priorities, blockers, or issue states change.

_Last reviewed: 2026-08-09_

## Actionable Queue

| Priority | Issue | Relevance | Next bounded step |
|---:|---|---|---|
| 1 | [#21 — Pier/deep-swe agentic evaluations](https://github.com/codesoda/seams/issues/21) | Oldest bounded actionable issue. Existing bake-offs evaluate individual roles, not harness transfer or the full SEAMS pipeline. | Implement Phase 1 only: pin Pier/deep-swe revisions, add a reproducible 10-task seed-0 runner and `docs/evals.md`, preserve baseline results, and defer the Pi/SEAMS adapter. |
| 2 | [#31 — `seams sessions`](https://github.com/codesoda/seams/issues/31) | Session usage data exists, but recovery still requires internal ledger knowledge. | Add the documented query surface and structured filters; describe agent IDs as process-local resume handles rather than durable cross-restart handles. |
| 3 | [#37 — Scope-only seam state](https://github.com/codesoda/seams/issues/37) | A recorded scope without a plan is still omitted from effective lifecycle derivation and can report `fresh_seam`. | Make scope-only seams current/in-flight in `state`, `progress`, JSON, and Mermaid output; add a scope → plan transition regression scenario. |
| 4 | [#41 — Projected plan approval digest](https://github.com/codesoda/seams/issues/41) | Whole-file hashing still re-gates slot-count edits even though slot shape is intended as guidance. | Choose and test a canonical projected digest that frees slicing/count changes while continuing to bind scope, tier, and verification commands. |
| 5 | [#35 — Measure the #34 lean-out](https://github.com/codesoda/seams/issues/35) | Still relevant, but the planned post-change checkpoint is around 2026-08-12 and later planner changes confound a naive comparison. | Preserve a defensible before/after report, then decide grandfather-text cleanup, section consolidation, or further authoring changes. |

## Deferred, Blocked, or Tracking

| Issue | Status | Revisit when |
|---|---|---|
| [#7 — Quality, speed, and cost](https://github.com/codesoda/seams/issues/7) | Tracking umbrella; most concrete fixes have shipped. Not a bounded implementation ticket. | Refresh or split it when a new measured failure mode needs a dedicated issue. |
| [#11 — Capability routing and fine-tuning](https://github.com/codesoda/seams/issues/11) | Phases 1–3 shipped; consequential enforcement/training is evidence-gated. | A corrected shadow cohort, backend/registry decision, and required license confirmation exist. |
| [#33 — Durable subagent lineage](https://github.com/codesoda/seams/issues/33) | Blocked on cross-repository Pi/pi-subagents support. | Parent/root session lineage is durably persisted upstream and can be exposed through #31. |

## Recently Closed During Triage

| Issue | Resolution |
|---|---|
| [#1](https://github.com/codesoda/seams/issues/1) | Newcomer path refreshed in `a7c90df`. |
| [#32](https://github.com/codesoda/seams/issues/32) | Background resume support shipped in pi-subagents `d309fd5`; SEAMS pins that runtime, backgrounds fresh launches of the eight resume-loop roles, preserves explicit resume choice, and tests the exact role split. |
| [#34](https://github.com/codesoda/seams/issues/34) | Incremental authoring and lean-out shipped; measurement remains in #35. |
| [#36](https://github.com/codesoda/seams/issues/36) | Current slot runner executes complete cells through `bash -c`. |
| [#39](https://github.com/codesoda/seams/issues/39) | Post-change cohort reached 3.14 commits/seam; no further sizing nudge needed. |
| [#40](https://github.com/codesoda/seams/issues/40) | Slot-guide phases 1–2 shipped; remaining digest concern is #41. |
