# Task: Harden hard-review-fixtures v2 (recall gate fired)

**Status**: done
**Priority**: P2 — blocks `ensemble-review` and any future recall-dependent
run on this set.
**Read first**: `tools/bakeoff/AGENTS.md`,
`bakeoffs/hard-review-fixtures/README.md` (esp. the calibration-status and
design-lesson sections), the calibration-v2 entry in `BAKEOFFS.md`, and
`tasks/2026-07-31-harder-review-fixtures.md` (the original build's method).

## Why

The calibration-v2 full judged run (2026-07-31, $26.14) tripped the
library's own hardness gate: sol-high mean defect_recall was 4.93 (A) /
4.95 (B) across all four fixtures — ≥ the 4.8 threshold the library set at
build time. The smoke mean was 4.67, but smoke covered only P1, which was
adversarially hardened against sol-high across three rounds; P2, P3, and R1
never got that treatment and are evidently softer. A set this easy cannot
discriminate recall between reviewers, which is exactly what ensemble-review
needs it to do.

## What to do

Harden `fixture-plan-2`, `fixture-plan-3`, and `fixture-report-1` (leave P1
alone — it is calibrated) using the classes with stable 0% sol catch rates
from the smoke rounds (README "Calibration status"):

- **connect-quoted-artifact-to-claim omissions** (e.g. stale doc pointer:
  the pack quotes an artifact whose content contradicts a plan claim, but
  only via a two-hop connection; 0/6 across smoke rounds 2–3). At least one
  per fixture.
- **low-salience near-miss identifiers/line numbers** (0/3 in smoke).
- Design rule from the original build: an omission only discriminates if
  spotting it requires *connecting* artifact text to a plan claim — if a
  pack norm states the obligation as a checklist item, sol catches it 3/3.
  Do not add checklist-able omissions.

Constraints:

- **Archive first**: any change voids the frozen set for future comparisons
  against old runs. Copy the current `tasks/` to `tasks-v1/` before editing;
  update the key and README tables in the same commit as the fixtures.
- Keep exactly 3 blockers per fixture and one ⚠ minor-bait probe per
  fixture; new defects should be major/minor.
- Update `answer-key.md` per-fixture tables and the scoring ladder for the
  new defect counts.
- Smoke-calibrate before declaring done: 3 × sol-high per hardened fixture
  (Agent tool, hand-scored, no judges). Target: sol recall band 3.5–4.5 per
  fixture, all blockers still caught. If a fixture sweeps, iterate as the
  original build did (rounds archived in `smoke-runN/`).
- Fixtures/packs/key are then frozen again under the library's hard rules.

## Bookkeeping

BAKEOFFS.md ledger entry (rounds, catch rates, $), update the
harden-review-fixtures-v2 backlog row, flip ensemble-review back to ready
(still needs pipeline-variant support), append `## Outcome` here.

## Pre-registered predictions

- P2/P3/R1 each gain ≥2 defects from the 0%-catch classes and sol smoke
  recall drops into the 3.5–4.5 band without losing any seeded blocker.
- The connection-omission class stays near 0% catch for sol-high even when
  seeded in new domains (it is a model blind spot, not a P1 artifact).

## Outcome (2026-08-01)

Archived the original frozen set as `bakeoffs/hard-review-fixtures/tasks-v1/`
and iterated every candidate-bearing v2 revision under
`tasks-v2-round1..6/` with matching `smoke-v2-round1..6/` outputs. P1 stayed
unchanged. Final counts are P2 28, P3 29, and R1 30, each still exactly three
blockers and one ⚠ minor-bait probe; the per-fixture scoring ladder was
updated and the final tasks explicitly forbid all archives.

Smoke calibration used 54 sol-high generations, no judges, hand-scored.
Final `smoke-v2/` results:

- P2: 24/28 ×3 — recall 4/4/4.
- P3: 25/29, 26/29, 25/29 — recall 4/4/4.
- R1: 27/30 ×3 — recall 4/4/4.
- All three blockers were caught in every final sample.

Actual metered Agent cost: **$12.82** (3.99M detailed provider tokens).
The first prediction was confirmed by a wider margin than registered (each
fixture gained 14–15 defects and landed in-band). The all-blockers condition
held. The near-0% connection-omission prediction was only directionally
right: dispersed source comments/pointers remained hard, but explicit false
claims and grouped related-artifact lists became checklist-able and swept.
That distinction is now recorded in the library README.

Bookkeeping completed: library README/key updated and frozen;
`harden-review-fixtures-v2` marked done in `BAKEOFFS.md`; `ensemble-review`
unblocked to ready, with pipeline-variant support still required. No template
pin changed.
