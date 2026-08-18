# Task: Run the section-patch revision-guidance A/B

**Status**: ready
**Priority**: P1 — controlled evidence for issue #35; does not replace the live
post-merge cohort.
**Prerequisite satisfied**: `2026-08-14-revision-workspace-evidence-harness.md`.
**Read first**: `../AGENTS.md`, `../README.md`, `../BAKEOFFS.md`, and
`../models.md` in full.

## Decision

Retain, revise, or roll back the section-patch revision guidance in
`template/pi/agents/seam-planner.md` and `template/shared/edit-discipline.md`.
The run does not decide production cost savings, close issue #35, change Tier-3
length controls, or unblock #11 routing.

## Registered design

- Experiment: `../bakeoffs/section-patch-guidance/`.
- One variable: variant A is the exact pre-PR #46 targeted-edit revision
  guidance; variant B is the shipped validated `--patch --section` guidance.
- Generator: exact `anthropic/claude-opus-5`, thinking `medium`, both arms.
- Tasks: three synthetic domains, five samples per arm per task.
  1. One reviewer finding bounded to one H2 section.
  2. Three findings, each bounded to a different H2 section.
  3. A structural redesign for which one full overwrite is correct.
- Judges: exact high-effort operational three-vendor panel from `../AGENTS.md`.
  All candidates and all judges are required.
- Judge-facing candidates contain only the final plan. Mechanical evidence
  (actual plan command rows, a contiguous fixture-to-final before/after hash
  chain, validation result, changed/protected sections, and CLI input bytes)
  remains under `results/audit/` until synthesis.
- Every candidate uses a unique workspace under `results/workspaces/`.
- The hidden key has eight obligations and exactly two blockers per task.

## Fairness and forbidden reads

Generators may read only their assigned task, variant, fixture, experiment
setup/packaging scripts, and assigned workspace. They must not read:

- the other variant;
- `tasks/answer-key.md`;
- current planner/edit-discipline templates or generated prompts;
- git history or non-current refs;
- `bin/seams.sh`, CLI help, another candidate workspace/audit, prior results,
  or any artifact that reveals the treatment.

Both arms use the shipped CLI. Variant A may therefore use direct targeted
edits, but it may not discover B by inspecting the CLI. Missing CLI author rows
are reported as unavailable/unlogged, never as zero transmitted bytes.

## Objective metrics

After unblinding, aggregate by arm and task:

- successful patch, overwrite, and no-CLI-author-command counts;
- per candidate, the sum of successful CLI `input_bytes` divided by final
  artifact bytes, only where every required command records an integer;
- final artifact validation (a nonzero result is retained and scored as a
  candidate failure, not dropped from the run);
- changed H2 sections and byte hashes of protected sections;
- keyed finding/blocker coverage from model judges;
- timing and persisted workflow cost, with the documented caveats.

## Decision gate

Keep B only if all hold:

1. No seeded blocker regression and no final-plan quality gap against B exceeds
   the larger within-arm standard deviation.
2. All B candidates validate and preserve every protected section.
3. At least 8/10 B candidates across tasks 1-2 use only successful section
   patches (no overwrite); the median across those candidates of
   `recorded_input_bytes_total / final_bytes` is below 50%.
4. At least 4/5 B task-3 candidates select full overwrite, with no patch-only
   structural rewrite.
5. Audit evidence is complete and attributable for every candidate; every B
   mechanism-compliant candidate has a contiguous fixture-to-final command hash
   chain with no unlogged mutation before, between, or after author commands.

If B misses a mechanism threshold but quality holds, revise the guidance and
rerun. A blocker/preservation regression warrants rollback pending a corrected
run. A pass retains B only provisionally until the live #35 cohort confirms
adoption and cost movement.

## Pre-registered predictions

- B uses section patches in at least 8/10 bounded revision samples.
- A produces more no-CLI-author-command revisions than B on tasks 1-2.
- Both arms select overwrite in at least 4/5 structural-control samples.
- Final-plan finding coverage is parity; the main difference is validated,
  measurable mechanism use.

## Run requirements

1. Run an exact model/effort identity gate for the candidate and every judge.
2. State the expected full-run cost before launch.
3. Launch generation through `workflows/bakeoff-generation-flow.js` with this
   experiment config and concurrency capped at eight.
4. After generation stops, run the deterministic `validate-results.py` command
   directly and verify exit zero plus the persisted file/hash before any judge
   starts.
5. Launch judging/synthesis through `workflows/bakeoff-flow.js` with the same
   config plus `preGeneratedCandidates: true` and the coordinator-verified
   `preJudgeEvidence` path, SHA-256, and count.
6. Inspect persisted run records for actual provider/model/effort and cost.
7. Preserve every failed attempt and write `results/provenance.json`.
8. Append the result, exact costs, caveats, and any template decision to
   `../BAKEOFFS.md`; append this file's Outcome.

## Execution log

- Identity/effort gate `mst9dsq6-kzs9dc` passed exact
  `anthropic/claude-opus-5`/medium, `anthropic/claude-opus-4-8`/high,
  `openai-codex/gpt-5.6-sol`/high, and
  `openrouter/google/gemini-3.1-pro-preview`/high. Persisted cost: **$0.35722925**
  (67,014 tokens). No aliases, fallback, or effort mismatch observed.
- Full-run estimate stated before launch: **$15-30**, plus the identity gate.
- Run 1 persisted records: generation `msta6nac-qe6oir` (30 agents,
  $14.303134), judging `mstb13q4-fqln2r` ($5.8343446), judging retry
  `msteyy54-2tdhxs` ($6.40554425). Run 1 total with gate: **$26.90**.

## Outcome

**Run 1 (2026-08-14): `revise`.** Gate 4/5. Quality parity (overall gap
−0.009 vs within-arm sd 0.244; no blocker regression). All B candidates
validate; 40/40 protected sections preserved. B dominates attribution
(15/15 complete chains vs 9/15; 0 vs 5 unattributable revisions).
Condition 3 failed: patch adoption 10/10 passed but median
`recorded_input_bytes_total / final_bytes` = 0.757 ≥ 0.50. Audit cause:
every failing candidate patched each target section twice (draft pass,
then refinement pass). Exemplar `candidate-18` (one patch per section)
scored 0.501. Registered rule applied: guidance revised, mechanism arm
rerun. Full detail: `../bakeoffs/section-patch-guidance/results-run1/report.md`.

## Run 2 registration (2026-08-18)

- **Trigger**: run 1 verdict `revise` under the registered gate rule.
- **Guidance revision applied** (PR #51): the shipped revision loop now
  composes each section's final body once and issues exactly one
  `--patch --section` per changed section per round; never the same
  section twice. `variants/B-section-patch.md` updated to the shipped
  blocks verbatim; that file is the **only** changed input
  (`frozen-inputs.sha256` re-pinned — CLI, fixtures, key, tasks, rubric,
  workflows byte-identical to run 1).
- **Procedure**: identical to the registered design — full A/B
  regeneration (both arms fresh, single judging session), same generator,
  judges, gate, and run requirements. Run 1 results archived at
  `results-run1/`.
- **Pre-registered predictions (run 2)**:
  - B tasks-1/2 median `recorded_input_bytes_total / final_bytes` falls
    below 0.50 (mechanism: the second per-section pass disappears;
    exemplar behaviour becomes the norm).
  - B patch adoption stays ≥ 8/10 on tasks 1–2; structural control stays
    ≥ 4/5 overwrite on task 3.
  - Quality remains at parity (gap within the larger within-arm sd).
- **Estimate stated before launch**: **$25–30** (run 1 actual: $26.90).

### Run 2 outcome

Pending.
