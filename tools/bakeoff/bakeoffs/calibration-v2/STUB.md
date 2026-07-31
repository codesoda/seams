# STUB — calibration-v2 (P2, READY — hard-review-fixtures built 2026-07-31)

**Question**: Can a demotion-biased severity prompt fix the shared 3.0-3.4
calibration floor without v1's inflation failure?

**History**: v1 (an explicit blocker/major/minor ladder) BACKFIRED —
severity_calibration 1.89 vs baseline 3.09 (2026-07-31 run, $29.47): given a
blocker definition, sol pattern-matched 6-9 findings per review into it.
Removed from templates same day.

**Design (when unblocked)**: prompt A/B on sol-high over the hard fixture set.
B = baseline + demotion-biased guidance: "default to major; blocker requires
an acceptance-criteria violation you can quote; when unsure, demote; expect
most findings to be major or minor". Must beat baseline on
severity_calibration WITHOUT recall cost before it ships to any template.
Also carries the queued luna omission-nudge for the report-reviewer
("enumerate decisions the plan left open; confirm the report surfaces each")
as a second B-arm bullet IF the run design can keep the variables separate —
otherwise run it as its own A/B.

**Work order**: `tasks/2026-07-31-calibration-v2-run.md` (full design,
ship criteria, predictions).

**Unblocked 2026-07-31**: use `bakeoffs/hard-review-fixtures/tasks/`
(4 tasks, 12-17 defects each, strict key). Copy that library's config.json
and swap the variants for the prompt A/B. Sol-high smoke recall on the set:
4/5/5 — headroom exists but is thin; recall-cost measurement is possible,
just report it against the smoke baseline.

**Decision it informs**: reviewer-template severity guidance; report-reviewer
omission check.
