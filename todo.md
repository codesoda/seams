# Prioritized GitHub Issues

This is a review-order index, not a second workflow state store. GitHub issue
state and each issue's acceptance criteria remain authoritative. Update this
table when priorities, blockers, or issue states change.

_Last reviewed: 2026-08-11_

## Actionable Queue

| Priority | Issue | Relevance | Next bounded step |
|---:|---|---|---|
| 1 | [#41 — Projected plan approval digest](https://github.com/codesoda/seams/issues/41) | The runtime implementation is in review: role-specific projected approval bindings preserve the human gate across valid slot re-cuts while verification-command changes still re-gate the reviewer. | Verify and review the runtime seam, then update the deferred template/docs guidance in a separate seam. |
| 2 | [#35 — Measure the #34 lean-out](https://github.com/codesoda/seams/issues/35) | The 2026-08-11 checkpoint is now reproducible in `docs/performance.md`: fences and reports improved, but aggregate T3 plans remain 369 lines and revisions still re-stream whole plans. Later review changes prevent causal attribution. | Keep routing changes gated on #11 telemetry. Address the measured misses in bounded follow-ups: patch-style revisions first, then test a tighter T3 depth/length control; do not start a broad six-section rewrite from this confounded cohort. |
| 3 | [#21 — Pier/deep-swe agentic evaluations](https://github.com/codesoda/seams/issues/21) | Large evaluation-infrastructure project rather than a bounded runner task. A proper full-pipeline agentic evaluation will likely require adding Pi support to Pier/Harbor before SEAMS can be evaluated faithfully. | Treat as the final actionable item. First design and scope the Pi/Pier/Harbor integration and reproducibility contract; only then pin revisions, establish preserved baselines, and build the evaluation runner and SEAMS adapter. |

## Deferred, Blocked, or Tracking

| Issue | Status | Revisit when |
|---|---|---|
| [#7 — Quality, speed, and cost](https://github.com/codesoda/seams/issues/7) | Tracking umbrella; most concrete fixes have shipped. Not a bounded implementation ticket. | Refresh or split it when a new measured failure mode needs a dedicated issue. |
| [#11 — Capability routing and fine-tuning](https://github.com/codesoda/seams/issues/11) | Phases 1–3 shipped; consequential enforcement/training is evidence-gated. | A corrected shadow cohort, backend/registry decision, and required license confirmation exist. |

## Recently Closed During Triage

| Issue | Resolution |
|---|---|
| [#1](https://github.com/codesoda/seams/issues/1) | Newcomer path refreshed in `a7c90df`. |
| [#31](https://github.com/codesoda/seams/issues/31) | `seams sessions` now provides documented all-session, seam, role, last, and raw-JSON queries with process-local resume-handle guidance. |
| [#33](https://github.com/codesoda/seams/issues/33) | pi-subagents `2b094bb` persists validated parent/root/agent lineage; SEAMS inventories it without misclassifying primary, forked, or legacy sessions. |
| [#32](https://github.com/codesoda/seams/issues/32) | Background resume support shipped in pi-subagents `d309fd5`; SEAMS pins that runtime, backgrounds fresh launches of the eight resume-loop roles, preserves explicit resume choice, and tests the exact role split. |
| [#34](https://github.com/codesoda/seams/issues/34) | Incremental authoring and lean-out shipped; measurement remains in #35. |
| [#36](https://github.com/codesoda/seams/issues/36) | Current slot runner executes complete cells through `bash -c`. |
| [#37](https://github.com/codesoda/seams/issues/37) | Scope-only seams now remain current and in flight across state, progress, JSON, and Mermaid output, then transition normally when their plan appears. |
| [#39](https://github.com/codesoda/seams/issues/39) | Post-change cohort reached 3.14 commits/seam; no further sizing nudge needed. |
| [#40](https://github.com/codesoda/seams/issues/40) | Slot-guide phases 1–2 shipped; remaining digest concern is #41. |
