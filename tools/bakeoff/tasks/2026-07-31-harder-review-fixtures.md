# Task: Build the harder review-fixture set (cadence-shaped)

**Status**: open
**Priority**: P1 — this is the bottleneck: it unblocks `calibration-v2`,
`ensemble-review`, and any future frontier-vs-frontier reviewer comparison.
**Read first**: `tools/bakeoff/AGENTS.md` (judgment + statistical floor),
`tools/bakeoff/BAKEOFFS.md` (run history — especially the 2026-07-31 entries),
`tools/bakeoff/README.md` (mechanics/config schema).

## Why

The existing plan-review fixtures (`bakeoffs/plan-review-luna-vs-sol/tasks/`)
are exhausted: in the last two runs every frontier variant hit 5.0 ceilings on
defect_recall and anchoring, so the fixtures can no longer separate good
reviewers. Three queued experiments need a set where strong models
demonstrably miss things.

## The idea: synthetic fixtures from real cadence seams data

`~/projects/cadence/.worktrees/*/.seams/GH-*/` holds ~163 REAL seam plan /
report / scope artifacts from production SEAMS sessions (e.g.
`gh-1128/.seams/GH-1128/0001-CH-001-alb-redirect-decouple-plan.md`, and
gh-1001 has full plan+report pairs). These have realistic shape, domain
complexity (ALB/ACM/Cloudflare infra, webhook convergence, member sync),
tiering, and multi-seam dependency structure that hand-invented fixtures lack.

Build fixtures by: pick a real plan (or plan+report pair) → anonymize/trim if
needed → seed defects by MUTATING it (change a SHA, invert a dependency, gloss
a divergence, alter a threshold, break a cross-reference) → the unmutated
original + its repo context is your ground truth for the answer key.

**Important**: the fixture must be self-contained in the seams repo (copy the
needed context into a context-pack file, as
`bakeoffs/report-review-fixture/tasks/context-*.md` did) — generators run in
the seams repo and cannot read `~/projects/cadence`. Strip anything
cadence-confidential; rename services if in doubt.

## Deliverable

`bakeoffs/hard-review-fixtures/` (a fixture library, not an experiment):

- 3-4 plan fixtures + 1-2 report fixtures, each with:
  - 12+ seeded defects, 2-3 blockers, severities assigned in the key
  - at least 4 defects of the classes frontier models currently miss
    (see BAKEOFFS.md): **omission-class** (missing doc/test obligations,
    glossed implementer decisions), **cross-file contradictions** (defect only
    visible by reading two fixture files together), **plausible-but-wrong
    constants/SHAs/run-ids** (near-miss identifiers), and **false claims about
    context** ("X already handles this")
  - one minor-bait calibration probe per fixture (style/presentation issue
    that must NOT be filed as blocker)
  - a strict answer key following the existing pattern (scoring ladder,
    "counts only if the actual problem is identified")
- Task files per fixture (forbid the key + results dirs, per existing tasks)
- **Calibration target**: sol-high should score ~3-4 on recall against the new
  set, not 5. Validate by running a small smoke cell (1 task × 3 samples ×
  sol-high only, no judges needed — hand-check against the key) before
  declaring the set done. If sol still sweeps it, add subtler defects.

## Then (same session if budget allows, else spin off new task files)

1. **calibration-v2** (`bakeoffs/calibration-v2/STUB.md` has the design):
   demotion-biased severity prompt A/B on the new fixtures. Remember: v1's
   severity ladder BACKFIRED (1.89 vs 3.09) — the rewrite must bias toward
   demotion ("default to major; blocker requires an acceptance violation you
   can quote; when unsure, demote") and must beat baseline on calibration
   without recall cost before it ships to templates.
2. **ensemble-review** (`bakeoffs/ensemble-review/STUB.md`): sol solo vs
   sol+luna union — only meaningful once sol misses things. Note it needs a
   pipeline-variant (two generators + merge); see the STUB for options.

## Process reminders (hard rules)

- ≥3 task domains × ≥5 samples/cell × 3 judges before any template pin
  changes; below that, record as "hold".
- Never edit a fixture or key after any candidate is generated — archive and
  restart.
- State a $ cost estimate before each launch; record actuals from
  `~/.pi/workflows/projects/seams-*/runs/<runId>.json` → `tokenUsage.cost`
  in the ledger entry. History: $12-32/run; judge reading load dominates.
- Ledger entry per run in `BAKEOFFS.md` (setup, stats, $, decisions with exact
  files, caveats); update backlog rows; append `## Outcome` here.
- Template changes: `template/pi/agents/` only, then `./install.sh`, commit
  template + `build/` + `manifest.txt` + `checksums.txt` together.

## Pre-registered predictions (score these in the Outcome)

- On a properly-hard set, sol-high recall lands 3.5-4.5 (not 5.0).
- Luna-xhigh's omission-class miss rate persists (≥1/3 of omission defects
  missed) — its temperament, not fixture luck.
- Ensemble (sol+luna union) beats sol solo on recall by ≥0.3 but loses
  precision ≥0.2 to union noise.

## Outcome (2026-07-31)

**Delivered**: `bakeoffs/hard-review-fixtures/` — 3 plan fixtures + 1 report
fixture (12–17 seeded defects each, 3 blockers each, one minor-bait probe
each, ≥4 frontier-miss-class defects each), built by mutating real cadence
seam artifacts (GH-1001 dispatch-failure-reset + selector-staleness, GH-1128
ALB redirect-decouple) and anonymizing to a fictional "tempo" product. Fully
self-contained: per-fixture ground-truth context packs, strict answer key
with scaled scoring ladder, task files with forbidden paths, reference
config.json (sol vs luna cell), identical A/B variant briefings.

**Smoke validation** (task-plan-1 × 3 samples × sol-high, hand-scored, 3
rounds, ~0.25M tokens, est. $2–4 actual vs $3–5/round estimated):

- Round 1: 14/14 ×3 — sweep. Cause: context packs pre-chewed conclusions.
  Archived (`smoke-run1/`); all packs rewritten to raw facts + multi-hop
  inference + distractors.
- Round 2: 14/15 ×3 — uniform miss of the same connection-omission defect.
  Archived (`smoke-run2/`); P1 hardened (N=17).
- Round 3 (final): **recall 4, 5, 5 (mean 4.67)**; all blockers caught.
  Stable 0%-catch classes: quoted-artifact connection omissions (0/6),
  low-salience near-miss line numbers (0/3).

**Prediction scoring**:
1. "sol-high recall lands 3.5–4.5, not 5.0" — **partially wrong**: recall is
   off the ceiling (4/5/5) but the mean (4.67) sits above the band. Recorded
   per the design-so-the-incumbent-can-lose rule.
2. Luna omission-miss-rate prediction — **untested** (no luna cell this
   session; the set's 0%-sol-catch omission classes make it testable).
3. Ensemble ≥0.3 recall gain — **untested** (needs the pipeline variant).

**Follow-through**: calibration-v2 and ensemble-review backlog rows flipped
to ready; both STUBs updated to point at this set. Neither run launched this
session (each is a ~$20–30 judged run; budget spent here went to fixture
construction + three smoke rounds); spun off as dated work orders instead:
`2026-07-31-calibration-v2-run.md` and `2026-07-31-ensemble-review-run.md`. Caveat carried into the ledger: if a
full judged run shows sol mean recall ≥4.8 across all four fixtures, harden
further before any template-pin decision rides on this set.
