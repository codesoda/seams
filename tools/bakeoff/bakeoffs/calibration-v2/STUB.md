# calibration-v2 — DONE 2026-07-31: demotion block BACKFIRED (no ship)

**Question**: Can a demotion-biased severity prompt fix the shared 3.0-3.4
calibration floor without v1's inflation failure? **Answer: no.**

**Run** (2026-07-31, run id ms8lppo9-6z1mwf, $26.14): prompt A/B on
gpt-5.6-sol high, all four hard-review-fixtures tasks × 5 samples × 3
judges. Full stats in `BAKEOFFS.md`; results in `results/`; work order +
prediction scoring in `tasks/2026-07-31-calibration-v2-run.md`.

- severity_calibration: A (baseline) 3.48 vs B (demotion) **2.72** — the
  block moved the metric the wrong way (paired t(19)≈5.0, 14/20 pairs).
- B filed 6.65 blockers/review vs A's 3.80 (key: 3). The "blocker requires
  a quotable AC violation or false ground-truth claim" bar acted as a
  **promotion license**: sol argued findings over the bar per-finding.
- Recall guard held (4.93/4.95); bait-inflation 0% both arms; seeded
  blockers never demoted. Failure is pure inflation — same sign as v1, not
  the predicted mirror-image collapse.
- Hardness gate fired (recall ≥4.8): set saturated for recall →
  `tasks/2026-07-31-harden-review-fixtures-v2.md`.

**Standing lesson (two runs deep)**: sol converts any per-finding severity
*definition* — ladder (v1) or demotion bias (v2) — into an argumentation
target that inflates blocker counts. If a v3 is ever attempted, test a
**structural constraint** instead of severity prose (e.g. a blocker budget:
"a review names at most N blockers; rank and cut"), and only on a
recall-discriminating fixture set. Not queued as a backlog row.

**Templates**: unchanged. The reviewer templates carry no severity block.
