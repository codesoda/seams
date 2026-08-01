# Task: Vendor-diverse judges (harness improvement)

**Status**: done
**Priority**: P3 — harness infrastructure, not an experiment. Do it BEFORE
the next big judged run if convenient (calibration-v2 or
planner-opus-vs-fable would immediately benefit); it is small.
**Read first**: `tools/bakeoff/AGENTS.md`, `tools/bakeoff/README.md` (config
schema), `tools/bakeoff/workflow.js` (judge fan-out ~lines 108-135),
`tools/bakeoff/BAKEOFFS.md` 2026-07-31 entries: severity-calibration-prompt
caveats ("near-identical judge scores — effective judge n ≈ 1-2,
shared-rubric correlation") and sol-thinking-level decision 3 (first ≥2-point
judge disagreement; judge-2 fixture-level bias; "strengthens the
vendor-diverse-judges idea (unactioned)").

## The problem

All judges currently run on the same model (`cfg.judgeTier` → one tier for
every judge: `workflow.js` line ~131). Three same-model judges produce
near-identical scores, so "3 judges" buys almost no independent signal
(effective n ≈ 1-2), and a single model's systematic bias (e.g. judge-2's
fixture-level bias) flows straight into the aggregate. Reviewer/generator
models are also sometimes the same vendor as the judge — self-preference
bias is unmeasured.

## Deliverable

1. **workflow.js**: allow per-judge model configuration, backward-compatible.
   Config schema addition:
   ```json
   "judgeModels": ["anthropic/claude-opus-5", "openai-codex/gpt-5.6-sol", "google/gemini-3-pro"]
   ```
   - If `judgeModels` present, its length overrides `cfg.judges` and judge j
     runs on `judgeModels[j]` (pass as `model` in agent opts, keeping
     `tier: cfg.judgeTier` as fallback when an entry is null).
   - Absent `judgeModels` = exactly current behavior. Keep the change
     data-driven; no other workflow.js behavior may change.
2. **README.md**: document the field in the config schema section, with the
   guidance: judges should span ≥2 vendors, and no judge should share a
   vendor with a variant under test when avoidable (note it as "avoid", not
   a hard rule — model bake-offs across vendors make it impossible).
3. **AGENTS.md**: one bullet under "Interpreting results" — with
   vendor-diverse judges, per-judge disagreement is signal about the
   *candidate* (read those candidates yourself, existing rule) AND about
   judge bias (a judge consistently off-mean across all candidates gets
   noted in the run's caveats).
4. **Validation**: do not burn a dedicated run. Piggyback on the next
   scheduled judged run (calibration-v2 or planner-opus-vs-fable): set
   `judgeModels` to a cross-vendor trio, and in that run's ledger entry
   report per-judge mean offsets and pairwise score correlation vs the
   historical same-model baseline (severity-calibration-prompt run had
   near-perfect correlation — compare against that).

## Constraints

- Choose judge models actually available in this environment; verify each
  responds before the full run (one-candidate dry judge pass).
- Judges still see only blinded candidates + rubric + key; model diversity
  changes nothing about blinding.
- Cost note: cross-vendor judges may be pricier per token than the current
  judge tier — state the delta in the piggyback run's estimate.

## Bookkeeping

No ledger entry of its own (infra) — but the piggyback run's entry must
name the judge trio and report the correlation numbers. Append `## Outcome`
here (date, commit, which run validated it, correlation findings). Update
the backlog row.

## Pre-registered predictions (score in Outcome)

- Cross-vendor pairwise judge correlation drops materially below the
  same-model baseline (more independent signal), while answer-key-anchored
  criteria (defect_recall) stay tightly correlated — the key constrains
  objective scores, diversity mostly moves the subjective criteria
  (precision/slop/calibration).
- At least one systematic per-judge offset (≥0.3 mean shift on a subjective
  criterion) appears and gets documented — previously invisible.

## Outcome (2026-08-01)

Implemented in this commit and validated by `ensemble-review` (workflow legs
`ms9s6sf7-4lqv9g` and `ms9tpuax-ny1i4o`). `tools/bakeoff/workflow.js` now
accepts `judgeModels`; its length overrides `judges`, each non-null entry is
passed as `model`, and a null entry retains `judgeTier` fallback. Configs that
omit the field retain the old behavior. `tools/bakeoff/README.md` documents the
schema and cross-vendor guidance; `tools/bakeoff/AGENTS.md` documents judge-bias
interpretation.

The original configuration requested `anthropic/claude-opus-5`,
`openai-codex/gpt-5.6-sol`, and `google/gemini-3-pro`, but **the validation
claim was corrected on 2026-08-01**: persisted full-run evidence proves judge 3
actually executed another `openai-codex/gpt-5.6-sol`. The original run did not
validate three-vendor execution. `google-frontier-judge-selection` subsequently
supplied the missing validation with exact
`openrouter/google/gemini-3.1-pro-preview`; all three valid judges saw only the
same 40 frozen final artifacts, rubric, and key.

Prediction scoring:

1. **Confirmed after repair.** Corrected pairwise all-cell correlations are
   0.830 Anthropic–OpenAI, 0.310 Anthropic–Gemini, and 0.313 OpenAI–Gemini;
   subjective correlations are 0.846/0.173/0.277. Recall remains tight at
   0.913/0.950/0.867.
2. **Confirmed after repair.** Material offsets are visible: J2 calibration
   −0.983, Gemini calibration +0.917, and Gemini slop −0.358. Exact corrected
   offsets and correlations are in the ensemble report.

The completed continuation record reports $14.09283230; the interrupted
first leg contributes $13.81035751 from persisted provider usage, for
$27.90318981 actual experiment cost. This infrastructure task has no separate
ledger run entry; the `ensemble-review` entry carries its validation evidence.
