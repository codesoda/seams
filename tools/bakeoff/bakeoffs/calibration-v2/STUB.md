# STUB — calibration-v2 (P2, BLOCKED on hard-review-fixtures)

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

**Blocker**: needs the hard fixture set (see
`tasks/2026-07-31-harder-review-fixtures.md`) — current fixtures are
recall-saturated, which blinds half the measurement.

**Decision it informs**: reviewer-template severity guidance; report-reviewer
omission check.
