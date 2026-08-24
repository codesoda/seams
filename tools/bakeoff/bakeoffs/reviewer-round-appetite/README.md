# reviewer-round-appetite — GH-64 measurement instrument

**Status: execution-ready, run NOT yet executed.** No model has been run for
this experiment and no reviewer evidence exists here. The executable contract
is `tasks/2026-08-24-reviewer-round-appetite-calibration.md`; read it plus
`../../AGENTS.md`, `../../README.md`, `../../BAKEOFFS.md`, and `../../models.md`
in full before running anything.

## What exists (this commit) vs what the funded run adds

Exists now — everything deterministic:

- `config-plan-baseline.json` / `config-report-baseline.json` — full-cell run
  configs per the registered design: incumbent arms only (first run baselines
  incumbents; a mining-pass candidate becomes variant B, byte-identical except
  the candidate prompt-block change), 5 samples/cell, 3 identity-attested
  panel judges, `defectHits`/`defectIdsByTask` mechanical grading rows,
  quality weight 0.8, split-run protocol (`preGeneratedCandidates` +
  `preJudgeEvidence` — fill sha/count from the deterministic validator).
- `variants/A-plan-incumbent.md`, `variants/A-report-incumbent.md` — frozen
  byte-copies of the shipped incumbent reviewer prompts
  (`build/pi/agents/seam-plan-reviewer.md`, `seam-report-reviewer.md` at the
  commit stamped in each file) behind a shared harness adapter that must stay
  byte-identical across arms.
- `support-scripts/score-appetite.mjs` — the deterministic scorecard
  generator. It aggregates graded rows (judge `defectHits` + out-of-charter
  counts, or a documented hand-scored smoke) into the pre-registered
  scorecard: recall %, mean rounds-to-converge, out-of-charter count, round-2
  new-material count, pass rate. It never grades and never writes judge
  files; its output is stamped with the input's data status
  (`synthetic-selftest` / `hand-scored-smoke` / `official-judged`).
- `selftest/` — a SYNTHETIC input plus the expected scorecard it must
  produce. `tools/bakeoff/tests/score-appetite-selftest.mjs` regenerates and
  diffs it. This proves the harness produces the registered scorecard format;
  the numbers are meaningless and are not evidence about any reviewer prompt.

The funded run adds: round-1 candidates via `bakeoff-generation-flow.js`, the
deterministic scripted revision (script preserved in `support-scripts/`,
fixing exactly the round-1-cited defects, no more, no less), round-2
candidates over the revision, deterministic pre-judge validation, official
judging via `bakeoff-flow.js`, then `score-appetite.mjs` over the
judge-derived rows → `results/<cell>/scorecard.md`.

## Funding gate (stated out loud, per AGENTS.md)

Cost estimate for the full baseline (both cells): 15 candidate pairs per cell
(3 tasks × 5 samples × 2 rounds = 30 generations) + 3 panel judges reading
30 artifacts per cell — comparable to plan-review run 2 (~14M tokens,
$6.83–$21.70 historical band). **Estimate: ~$15–30 total for both cells.**
Do not launch without the user approving that spend. Fabricating results, or
scripting anything into `results/judges/`, is forbidden — a failed run is a
failed run.

## Caveats registered before any run

- Report-cell fixtures (`report-review-fixture/tasks/`) predate the
  hard-review hardening; luna hit high recall on them historically. Confirm
  they still discriminate (round-2 new-material is the primary instrument for
  this cell) or author harder report fixtures per the key rules before
  spending.
- Panel judge availability is fail-closed: dry-pass and identity-attest the
  exact IDs in the configs first; stop on alias/fallback/mismatch.
