# STUB — severity-calibration-prompt (DONE 2026-07-31 — see BAKEOFFS.md ledger)

> Run complete: the severity-ladder bullet BACKFIRED (1.89 vs 3.09) and was
> removed from templates; claim-verification and doc-obligation bullets
> retained. Successor experiment: calibration-v2. This stub is historical.

**Question**: Do the three bakeoff-derived reviewer-prompt bullets (claim
verification against repo, doc-obligation enumeration, severity ladder) —
added 2026-07-31 to seam-plan-reviewer / master-plan-reviewer /
seam-report-reviewer — actually raise defect_recall and severity_calibration?

**Design**: prompt A/B, identical model (sol-high). Variant A = reviewer
briefing WITHOUT the bullets (pre-change), B = WITH. Reuse the three
plan-review fixtures + answer key verbatim
(`../plan-review-luna-vs-sol/tasks/`). Rubric: `rubrics/plan-review.md`.
5 samples/cell, 3 judges. Target criteria: defect_recall (esp. fixture-1 #5/#7,
the doc-omission and false-claim defects luna missed), severity_calibration
(both models scored ~3.1–3.4 without the bullets).

**Needs**: two variant briefing files (with/without bullets); config.json.
Fixtures/key/rubric already exist — cheapest run on the backlog (~$15 est).

**Decision it informs**: keep/revise the prompt bullets in the three reviewer
templates; whether to port them to the cadence worktree agents.
