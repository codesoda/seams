# STUB — report-review-fixture (P1)

**Question**: Validate the seam-report-reviewer luna-xhigh swap (decided
2026-07-31 from *plan*-review evidence) on its actual job: reviewing seam
*reports*.

**Design**: model A/B (sol-high vs luna-xhigh), identical briefings. New
fixtures: 2-3 seeded-defect seam REPORTS (8 defects / 2 blockers each) with a
matching fake diff/evidence context. Defect classes per the report-reviewer's
checks: staged-files/report mismatch, wrong slot SHA claims, unverified or
invented Bugatti run-id citation, missing tier-3 gate, "behavior unchanged"
claims contradicted by the diff, Human Summary misrepresenting the change,
missing TODO owner on a bridge, wordiness-as-blocker bait (calibration trap).
New rubric or extend `rubrics/plan-review.md` (recall/precision/calibration/
anchoring/slop). 5 samples/cell, 3 judges, good/fast/cheap composite.

**Needs**: fixture reports + fake diff context + answer key (hardest part:
the diff the report describes must exist as a fixture too); config.json.

**Decision it informs**: confirm or revert the luna report-reviewer pin.
