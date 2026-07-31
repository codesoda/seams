# STUB — reporter-budget (P2)

**Work order**: `tasks/2026-07-31-planner-and-reporter-bakeoffs.md` (Part 2).

**Question**: Is opus-5 low the right reporter? Report writing from fixed
evidence is the lowest-smarts writing slot — can haiku do it, or does it
need more than opus-low?

**Design**: model bake-off — opus-5 low (incumbent) vs haiku-4-5 vs
sonnet-4-6 (mid arm). Identical briefings. Fixtures: 2-3 "evidence packs"
(seam plan + implementer summary + verification run-ids + diff stat) from
which the reporter must write the seam report. Answer key = claims-vs-evidence
checklist (every claim in a correct report, plus traps: evidence that does
NOT support a tempting claim). Criteria: claims_accuracy (keyed), completeness
(keyed), format_discipline, slop. 5 samples/cell, 3 judges, composite
(quality 0.5 / speed 0.2 / cost 0.3 — reporter runs once per seam, cost
matters less than reviewers assume).

**Needs**: evidence-pack fixtures + keys; report-format rubric; config.json.

**Decision it informs**: seam-reporter model/thinking pin.
