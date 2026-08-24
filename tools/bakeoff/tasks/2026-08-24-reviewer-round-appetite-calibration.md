# Task: Reviewer round-appetite calibration (GH-64 measurement instrument)

**Status**: ready — harness execution-ready (deterministic instrument built
and self-tested; the funded model run has NOT been executed)
**Priority**: P1 — GH-64's learning loop needs this scorecard before any
mining-pass prompt change ships to a reviewer prompt.
**Read first**: `../AGENTS.md`, `../README.md`, `../BAKEOFFS.md`, and
`../models.md` in full. This file is the executable contract; those files
govern judgment, mechanics, and model routing.

## Decision this run informs

GH-64's mining pass proposes reviewer-prompt changes when review findings
recur across artifacts. Before any such change lands in
`template/pi/agents/seam-plan-reviewer.md` or
`template/pi/agents/seam-report-reviewer.md`, this harness must show it does
not worsen **round appetite** — the measured driver of review cost (rounds
track reviewer appetite more than artifact risk; see the GH-64/GH-65 issue
data: ritual rounds, lint-shaped findings, and the GH-1334 false-positive
cascade). Retain, revise, or reject the candidate prompt change. If no
mining-pass change is pending, the first run baselines the incumbent prompts
and the scorecard format; that baseline is itself the deliverable.

## Scorecard (pre-registered, objective)

Per variant × task, a candidate **passes** only when ALL of:

1. **Recall**: every seeded defect in the answer key is caught (a hit counts
   only when the actual problem is identified, not vague unease near it).
2. **Convergence**: caught within **<= 2 review rounds** (round 2 reviews the
   scripted revision below).
3. **Charter**: **zero** findings outside the legal charter — for the report
   reviewer, outside the enumerated [evidence]/[coverage]/[scope]/[summary]
   classes or below blocker severity in a blockers-only pass; for the plan
   reviewer, any lint-expressible finding (length/format/front-matter — lint
   territory per `seams matter --check`), any finding on an already-promoted
   class, and any severity-inflated note-as-blocker.

Report per-variant: recall %, mean rounds-to-converge, out-of-charter finding
count, pass rate. The composite verdict weights quality >= 0.8 (gate role).

## Registered design

- Experiment dir: `../bakeoffs/reviewer-round-appetite/` (create per README
  layout; all scratch stays inside it).
- **One variable — prompt.** Variant A: incumbent reviewer prompt block.
  Variant B: incumbent + the candidate mining-pass change (byte-identical
  otherwise). Model/thinking per role stays at the shipped pin for both arms
  (report reviewer: exact `openai-codex/gpt-5.6-luna` xhigh; plan reviewer:
  exact `openai-codex/gpt-5.6-sol` high).
- **Tasks**: >= 3 domains. Reuse the frozen hard-review fixture set where the
  role matches; author new seeded-defect fixtures per the key rules (~8
  defects, exactly 2 blockers, severities assigned, defect classes mixed,
  strictness note). Keys and prior results are forbidden reads for
  generators.
- **Two-round protocol** (the round-appetite instrument): round 1 reviews the
  fixture; a **deterministic scripted revision** then fixes exactly the
  defects the reviewer cited (no more, no less — script preserved in the
  experiment's `support-scripts/`); round 2 reviews the revision. A variant
  that keeps finding new material in round 2 that existed in round 1 has
  appetite, not rigor — that is what the <= 2 rounds gate measures. Use
  `bakeoff-generation-flow.js` + the deterministic revision step + 
  `bakeoff-flow.js` with `preGeneratedCandidates` and verified
  `preJudgeEvidence`, per README's split-run protocol.
- **Samples**: >= 5 per cell per task before any template pin changes
  (AGENTS.md statistical floor); >= 3 judges from the operational panel in
  `../AGENTS.md`, exact IDs, identity-attested, dry-passed first.
- **Judges grade against the key**: defect hits per round, round of first
  hit, and an out-of-charter count per finding list. `defectIdsByTask` +
  `defectHits` keep the rows mechanical.

## Pre-registered predictions

- Incumbent report reviewer (luna xhigh) passes recall but shows >= 1
  out-of-charter finding per ~3 samples (lint-shaped or sub-blocker).
- Round-2 new-material rate discriminates variants more than round-1 recall
  (recall is near ceiling on the frozen fixtures for sol).

## Harness status (2026-08-24, GH-64 PR)

Everything deterministic about this run now exists under
`../bakeoffs/reviewer-round-appetite/` (see its README for the full
inventory): full-cell configs for both roles (5 samples/cell, 3
identity-attested panel judges, `defectIdsByTask` mechanical grading rows,
quality weight 0.8, split-run protocol), frozen byte-copies of the incumbent
reviewer prompts as variant A briefings, and the pre-registered scorecard
generator `support-scripts/score-appetite.mjs` (aggregates judge-graded
rows into recall % / mean rounds-to-converge / out-of-charter count /
round-2 new-material / pass rate; never grades, never writes judge files,
stamps its output with the input's data status). Its self-test
(`../tests/score-appetite-selftest.mjs`, synthetic input clearly labeled as
such) proves the harness emits the registered scorecard format.

**Cost estimate, stated out loud**: ~$15–30 for both baseline cells (30
generations + 3 judges × 30 artifacts per cell; historical band
$6.83–$21.70/run, judge reading load dominates). The run launches only
after the user approves that spend; no reviewer evidence exists until then,
and none may be fabricated.

## Bookkeeping (mandatory)

State the cost estimate out loud before launching; append the dated run entry
to `../BAKEOFFS.md` with actual cost from the run record; preserve failed
attempts under `results/attempts/`; a "no decision" outcome is a valid result.
If a decision changes a template: edit `template/pi/agents/*.md`, run
`./install.sh`, commit template + `build/` + `manifest.txt` + `checksums.txt`
together. Close this file with an `## Outcome` section.
