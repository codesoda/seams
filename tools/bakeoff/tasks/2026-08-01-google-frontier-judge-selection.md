# Work order: select and validate the Google frontier judge

Read and follow `../AGENTS.md`, `../README.md`, and `../BAKEOFFS.md` before
starting. This work order is intentionally executable by a cold session.

## Decisions this run informs

1. Choose one Google model as the third member of the default vendor-diverse
   frontier judge panel in `../AGENTS.md`:
   - `openrouter/google/gemini-3.1-pro-preview`
   - `openrouter/google/gemini-3.5-flash`
   - `openrouter/google/gemini-3.6-flash`
2. Use the winner for a genuine Gemini judging pass over the prior
   `ensemble-review` run, replacing the invalid third-judge evidence, then
   recompute that run's synthesis, scoring, correlations, and decision.

This is a **judge-calibration and result-repair experiment**, not candidate
model generation. These Gemini models are authorized only for frontier
judging in this task. Do not use them for generation, merging, scouting,
routine repository work, or synthesis.

## Why this repair is required

The ensemble-review configuration requested `google/gemini-3-pro`, but the
persisted full-run session shows that judge 3 actually executed
`openai-codex/gpt-5.6-sol`. The committed report therefore has two OpenAI
judges, not three vendor-diverse judges. Its candidate artifacts remain valid;
its claims about the third judge and vendor diversity do not.

As of 2026-08-01, OpenRouter reports stronger broad metrics for 3.6 Flash than
3.1 Pro Preview (Artificial Analysis intelligence 50.1 vs 46.5; agentic 38.7
vs 21.4). DeepSWE reports 49% +/-5 for 3.6 Flash, 37% +/-2 for 3.5 Flash, and
12% +/-2 for 3.1 Pro. DeepSWE measures long-horizon implementation rather than
artifact judging, so it motivates this calibration but cannot select the
judge by itself.

## Frozen inputs

Reuse, without regeneration or edits:

- 40 blind artifacts:
  `../bakeoffs/ensemble-review/results/blind/candidate-{1..40}.md`
- Candidate mapping:
  `../bakeoffs/ensemble-review/results/mapping.json`
- Existing valid non-Google scores:
  `../bakeoffs/ensemble-review/results/judges/judge-1.json` and
  `judge-2.json`
- Rubric: `../rubrics/plan-review.md`
- Hidden key:
  `../bakeoffs/hard-review-fixtures/tasks/answer-key.md`
- Original ensemble config and report:
  `../bakeoffs/ensemble-review/config.json` and
  `../bakeoffs/ensemble-review/results/report.md`

Do not edit any candidate, fixture, rubric, mapping, or answer key after the
first Gemini call. Record hashes before starting. If provenance or required
files are missing, stop and record the blocker rather than substituting data.

## Output layout

Create `../bakeoffs/google-frontier-judge-selection/` containing at least:

- `config.json` — exact models, thinking, selected candidates, prompt version,
  input hashes, and decision rules
- `pilot/<model-slug>/dry.json` — one-candidate identity/schema pass
- `pilot/<model-slug>/remaining.json` — the other four pilot judgments
- `pilot/adjudication.json` — manually verified candidate-by-defect hit matrix
- `pilot/analysis.json` and `pilot/report.md`
- `full/` — selected winner's complete 40-candidate output and run provenance
- `results/report.md` — selection plus ensemble-repair conclusion
- `results/cost.json` — dry, pilot, full, per-model, and total actual cost
- `results/files-changed.txt`

Preserve raw outputs. Do not overwrite or silently relabel failed attempts.

## Phase A: five-judgment Gemini calibration

### Fixed pilot sample

Use these exact five candidates, in this order:

1. `candidate-1` — task-plan-1, arm A, representative solo review
2. `candidate-12` — task-plan-2, arm B, known duplicate/merge-noise candidate
3. `candidate-21` — task-plan-3, arm A, omission-heavy plan fixture
4. `candidate-38` — task-report-1, arm B, known direct merged contradiction
5. `candidate-39` — task-report-1, arm A, solo control for the same domain

This covers all four fixture domains, both arms, ordinary and difficult
artifacts, merge noise, and a same-domain A/B contrast. Do not choose samples
based on Gemini output.

### Execution protocol

1. Confirm all three exact IDs occur once in Pi `enabledModels` and are present
   in `pi --list-models`. Do not use aliases.
2. Use the same judge prompt, rubric, key, score schema, candidate order, and
   thinking level for every model. Pin `thinking: "high"` unless a dry request
   proves one exact model rejects it; if so, stop and document rather than
   changing only that model's effort.
3. For each model, judge `candidate-1` first as the dry pass. Inspect the
   persisted session/run record and prove:
   - provider is `openrouter`;
   - exact requested model ID executed;
   - no fallback or fuzzy alias occurred;
   - structured output parsed;
   - every criterion and every seeded defect for that task is present.
4. Only after all three dry passes succeed, judge the remaining four candidates
   with each exact model. The dry candidate counts toward the requested five,
   so Phase A yields exactly five judgments per model, not six.
5. Keep all three models as shadow judges in Phase A. Their scores must not yet
   alter the ensemble-review verdict.

### Manual adjudication and metrics

Manually read the five candidates against the key and produce one authoritative
candidate-by-defect hit matrix before comparing model rankings. For all three
models report:

- defect-hit binary accuracy, recall, precision, F1, and blocker recall against
  the manual matrix;
- per-candidate and per-defect errors, especially omission-class misses;
- rubric score offsets and rank agreement against valid judge 1 and judge 2;
- exact >=2-point score disagreements;
- unsupported deductions, hallucinated anchors, and whether notes accurately
  explain deductions;
- structured-output completeness, retries/failures, duration, tokens, and
  actual cost.

Directly inspect every blocker miss, every model-unique hit/miss, every
unsupported deduction, every >=2-point disagreement, and `candidate-38`'s
contradiction handling. Correlation alone is not correctness.

### Selection gate

Five samples are enough only for a **provisional operational choice**, not a
broad statistical quality claim. Select the model in this order:

1. no blocker miss that another Gemini model catches correctly;
2. highest manually verified defect-hit accuracy/F1, with omission-class
   recall as the tie-breaker;
3. no recurring hallucinated or unsupported deductions;
4. valid schema and stable exact-model execution;
5. if quality is tied, lower actual cost and latency.

Do not use the usual gap-vs-spread rule as if n=5 established superiority.
If the models split materially or no model is credible, stop after Phase A,
keep the current panel choice explicitly provisional, and prescribe a larger
calibration rather than forcing a winner.

## Phase B: genuine Gemini repair of ensemble-review

Run this phase only if Phase A produces a credible winner.

1. Have the selected exact Gemini model judge **all 40 frozen candidates in one
   fresh pass**, using the original ensemble judge prompt/schema, rubric, key,
   candidate order, and `thinking: "high"`. Do not splice the five pilot
   outputs into the official pass.
2. Inspect the persisted record before using the scores. Prove exact model and
   OpenRouter execution again. Record actual cost and run ID.
3. Preserve the old `judge-3.json` as invalid historical evidence, clearly
   labeled as an actual Sol execution; do not delete it. Add the genuine Gemini
   raw output with unambiguous naming and provenance.
4. Recompute all ensemble-review metrics from valid judge 1 (Anthropic), valid
   judge 2 (OpenAI), and the new Gemini judge:
   - criterion means/SD and gap-vs-spread decisions;
   - majority defect hits, per-defect and per-class coverage;
   - blocker counts and hardness/decision gates;
   - judge offsets and pairwise correlations;
   - quality and registered composite verdicts.
5. Directly inspect every cell with judge spread >=2, every Gemini-unique
   blocker miss/hit, and every case capable of changing the original decision.
6. Update the ensemble report, config/provenance notes, `BAKEOFFS.md`, both
   original task Outcomes, and any other committed claim that incorrectly says
   the original full run used Google or three distinct vendors. State the
   correction transparently; do not rewrite history as though the bad run
   never happened.
7. If the corrected evidence changes the synthesis/scoring/decision, update it.
   If it does not, say that the decision survived corrected judging.

## Pre-registered predictions

1. 3.6 Flash will beat 3.1 Pro on schema reliability and latency.
2. 3.6 Flash will match or exceed 3.1 Pro on manually verified defect-hit F1
   without a blocker-recall loss.
3. 3.5 Flash will not beat 3.6 Flash on the registered selection gate.
4. DeepSWE's large 3.6-vs-3.1 implementation gap will shrink on static judging.
5. Replacing duplicate Sol with genuine Gemini will lower judge correlation
   but will not reverse the ensemble-review decision to keep sol-high solo.

## Cost and bookkeeping

Before launching, state a cost estimate. Record dry/pilot/full executions
separately and actual cost per Gemini model from persisted workflow/session
records. Also record the prior invalid judge's actual identity and cost without
counting it as Gemini spend.

Update the corresponding `../BAKEOFFS.md` backlog row and append a dated run
history entry. Change the third frontier-panel model in `../AGENTS.md` only if
Phase A selects a winner. Preserve the rule that Gemini is never used outside
frontier judging without explicit user approval. Remove losing Gemini models
from `enabledModels` only if the user has asked for that cleanup; global Pi
settings are not a repository artifact.

Append `## Outcome` here with prediction scoring, run IDs, actual identities,
actual cost, result paths, exact files changed, caveats, and final decisions.
Commit the completed work with a clean repository tree.

## Outcome (2026-08-01)

Phase A completed exactly five judgments per exact model: dry run
`msa9wtla-nji5tv` judged candidate 1 and remaining run `msa9zo9p-vvgla2`
judged candidates 12, 21, 38, and 39. Persisted sessions prove provider
`openrouter`, exact requested model IDs, high thinking, and no fallback for all
six executions. The manually fixed 134-cell matrix selected
`openrouter/google/gemini-3.1-pro-preview`: accuracy/F1 0.9851/0.9915 versus
0.9776/0.9872 for 3.5 Flash and 0.9776/0.9873 for 3.6 Flash. All models caught
all blockers; 3.1 and 3.6 tied on omission recall. Five samples support only a
provisional operational choice.

Phase B replaced the invalid third judge. The old request was
`google/gemini-3-pro`, but session
`019fbb6b-4651-7e16-9a5a-d654b88cbdfd` proves actual execution was
`openai-codex/gpt-5.6-sol` ($1.956983); it remains preserved and excluded.
The valid replacement session is
`019fbd8b-ab3e-7ccf-99ac-cdb95db27f18`: exact
`openrouter/google/gemini-3.1-pro-preview`, high thinking, $0.873232, all 40
frozen candidates in one fresh no-tools completion. A same-session continuation
completed the sole omitted candidate-36/R1-30 row. Five invalid/aborted
full-output attempts are transparently preserved and excluded.

Corrected result: **keep sol-high solo**. Recall ties at 4.267; overall is
4.480 A versus 4.403 B; majority coverage ties at 459/520; all blockers remain
60/60 per arm. No gap exceeds SD. Registered composite is 0.9220 A versus
0.7916 B; Tier-3 sensitivity is 0.8960 versus 0.8212. Corrected pairwise
all-cell correlations are 0.830 Anthropic–OpenAI, 0.310
Anthropic–Gemini, and 0.313 OpenAI–Gemini. The decision survived genuine
three-vendor judging.

Prediction scoring: (1) partial—3.6 latency beat 3.1, pilot schema reliability
tied, and 3.1 full-scale reliability was poor; (2) falsified on F1, blocker
recall tied; (3) confirmed—3.5 did not beat 3.6; (4) confirmed—the DeepSWE gap
shrunk and reversed on static judging; (5) confirmed—correlation fell without
reversing the ensemble decision.

Valid evidence cost was $3.18425885. Total Gemini spend including excluded
attempts was **$8.00793485**, inside the stated $8–25 estimate. Per model: 3.1
$6.4767188, 3.5 $0.8829513, 3.6 $0.64826475. Results:
`bakeoffs/google-frontier-judge-selection/{pilot,full,results}/` and corrected
`bakeoffs/ensemble-review/results/report.md`. Exact changed paths are recorded
in `results/files-changed.txt`.

Final decisions: set the frontier panel's third model to exact 3.1 Pro Preview;
retain the Gemini-for-frontier-judging-only restriction; keep sol-high solo;
do not alter frozen candidates, fixtures, rubric, mapping, key, or valid J1/J2.
Primary caveats are n=5 selection evidence, shared candidate-38 contradiction
blindness, ceiling-heavy Gemini severity scores, and poor full-output
reliability.
