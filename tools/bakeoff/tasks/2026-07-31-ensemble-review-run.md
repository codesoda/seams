# Task: Build pipeline-variant support + run ensemble-review (sol vs sol+luna union)

**Status**: done
**Priority**: P3 — unblocked 2026-07-31 by `bakeoffs/hard-review-fixtures/`;
run AFTER calibration-v2 (same fixtures; calibration-v2's run doubles as
fresh sol-solo baseline data and re-validates fixture hardness first).
**Read first**: `tools/bakeoff/AGENTS.md`, `tools/bakeoff/BAKEOFFS.md`
(2026-07-31 hard-review-fixtures entry; plan-review run 2 for luna's
omission-miss profile), `bakeoffs/ensemble-review/STUB.md`,
`bakeoffs/hard-review-fixtures/README.md`.

## The question

Does a sol-high + luna-xhigh union review beat sol-high alone on defect
recall per dollar? Now answerable: smoke showed sol-solo has stable 0%-catch
classes on the hard set (quoted-artifact connection omissions 0/6,
low-salience near-miss identifiers 0/3) — but plan-review run 2 showed
luna's own blind spot is omission-class defects, so the union may not cover
the gap. That overlap question is exactly what the run measures.

## Part 1 — pipeline-variant support (build first, small)

`workflow.js` variants currently map 1 variant → 1 generator. B needs two
generators + a merge. Two acceptable implementations — pick the smaller:

1. **Wrapper-task approach (preferred, no workflow.js change)**: variant B's
   briefing instructs a single generator agent to produce the review in two
   independent passes is NOT acceptable (one model can't be two). Instead
   add a `pipeline` field per variant in config consumed by a thin extension:
   `"pipeline": [{"model": "...sol", "thinking": "high"}, {"model":
   "...luna", "thinking": "xhigh"}, {"merge": true}]` — generators run
   independently (neither sees the other's output), then a cheap merge agent
   (haiku-4-5 or luna-low) unions the two finding lists: dedupe identical
   findings, keep both severities' max, preserve anchors, no new findings
   allowed, output in the standard verdict+findings format.
2. If extending workflow.js is disproportionate, run B's two passes as plain
   extra cells and merge with a scripted post-pass — but then timing/cost
   sidecars must be summed manually and the blind-judging path must still
   see only the merged artifact.

Hard requirements either way: judges see ONE blinded artifact per B sample;
the merge agent must not read the answer key or invent findings; B's
`unitPrice` charges both models + merge (3.47 + 0.61 + ~0.05 ≈ 4.13).
Keep the workflow.js change data-driven and backward-compatible (absent
`pipeline` field = current behavior); note it in `README.md`'s config schema.

## Part 2 — the run

- Variants: A = sol-high solo (baseline, briefing =
  `bakeoffs/hard-review-fixtures/variants/A-sol.md`); B = sol-high +
  luna-xhigh union via Part 1. Briefings for B's two passes are byte-identical
  to A's (the pipeline is the only variable).
- Tasks: all four hard-review-fixtures tasks. Fixtures/key are frozen —
  never edit after generation starts.
- 2 variants × 4 tasks × 5 samples = 40 judged candidates (B additionally
  spends 40 hidden generator passes + 20 merges), 3 judges,
  `rubrics/plan-review.md` criteria, answer key from the library. Composite
  weights 0.6/0.15/0.25, unitPrice A 3.47 / B ≈ 4.13.
- Hardness gate: if A (sol solo) lands mean recall ≥4.8 across fixtures,
  record hold and open a fixture-hardening task (same gate as
  calibration-v2).

## Measurement

- Primary: recall B−A, and specifically **per-defect-class coverage**: does
  the union recover the connection-omission and near-miss defects sol misses
  (key items P1 #12/#17-class)? Judges' per-defect notes matter more than
  means — request per-seeded-defect hit tables in judge output.
- Cost of union noise: precision and slop B−A (prediction: union loses
  precision to duplicate/near-duplicate findings surviving the merge).
- Calibration: whether merge-max severity inflates (union files more
  blockers than either input would).

## Decision it informs

Whether plan review becomes a two-model gate:
`template/pi/agents/seam-plan-reviewer.md` (+ master-plan-reviewer) gaining a
second-pass/union instruction — a process change, so quality weight ≥0.8
reasoning applies before composite can decide (AGENTS.md tier-3 gate rule).
Recall gain that only recovers minor-severity defects does not justify 1.2x
price + pipeline complexity — say so explicitly if that's the shape.

## Cost

Estimate before launch; record actuals from the workflow run record.
40 judged candidates + 40 hidden passes + 20 merges over long artifacts:
expect **$35-50** (judge load on 40 candidates dominates; B's hidden passes
add generator cost but no judge cost).

## Bookkeeping

Ledger entry (setup, per-class recall table, $, decisions with exact files,
caveats), backlog row update, `## Outcome` appended here with prediction
scoring.

## Pre-registered predictions (score in Outcome; carried from the
harder-fixtures task)

- Union beats sol solo on recall by ≥0.3.
- Union loses ≥0.2 precision to union noise.
- Luna's omission-class blindness persists inside the union: the
  connection-omission defects (P1 #12-class) stay majority-missed even by
  the ensemble — i.e. the union's gain comes from near-miss identifiers and
  constants, not from omissions.

## Outcome (2026-08-01)

Implemented backward-compatible pipeline variants in
`tools/bakeoff/workflow.js` and documented them in
`tools/bakeoff/README.md`. A pipeline runs independent generator entries,
keeps their artifacts outside the blind directory, and requires exactly one
merge entry. The merge sees only pass artifacts, deduplicates, preserves the
strongest anchors and maximum severity, may add no finding, and writes one
blinded artifact with additive pass-plus-merge timing. Variants without
`pipeline` retain single-generator behavior. The run also enabled optional
per-seeded-defect judge tables (`defectHits`) for auditable class coverage.

The complete experiment used all four frozen hardened fixtures, 5 samples per
cell, and three dry-pass-verified cross-vendor judges. Forty final artifacts,
40 timing sidecars, 40 hidden B passes per model, 20 merges, three 40-candidate
judge files, mapping, and the report are under
`bakeoffs/ensemble-review/results/`. The run was interrupted after generation
and resumed without regenerating fixtures, key, generator passes, or completed
merges; run IDs are `ms9s6sf7-4lqv9g` and `ms9tpuax-ny1i4o`.

Result: **keep sol-high alone; do not add a union gate.** Recall was 4.283 A
versus 4.267 B (B−A −0.017), overall 4.400 versus 4.327, and no criterion gap
exceeded the larger within-arm artifact SD. A's recall is below the 4.8
hardness stop. All 12 keyed blockers were hit in all samples by both arms.
Majority defect coverage was 460/520 A versus 459/520 B. The dispersed hard
pointer/comment subset remained 4/40 (10%) for both; broad connection
omissions were 113/150 (75.3%) for both; low-salience near misses declined
from 46/55 A to 43/55 B. Direct inspection confirmed duplicate and sometimes
contradictory union findings. Precision fell 0.283 and slop 0.217 nominally,
though both gaps remained below SD. A was 2.11× faster and won the registered
composite 0.9100 to 0.7801 and the ≥0.8-quality sensitivity 0.8800 to 0.8059.
No reviewer template changed.

Prediction scoring:

1. **Falsified:** union recall did not improve by ≥0.3; it declined 0.017.
2. **Confirmed nominally:** precision declined 0.283, with the caveat that the
   gap is below B's 0.419 SD.
3. **Partially confirmed:** the dispersed omission blind spot persisted, but
   there was no union gain to attribute to near misses/constants and
   low-salience near-miss coverage was worse.

Actual experiment cost was **$27.90318981**, below the $35–50 estimate: the
completed continuation run record reports $14.09283230, and persisted
provider usage for the paused generation leg contributes $13.81035751. Exact
provenance is in `results/cost.json`.
