# Work order: Luna xhigh versus max for review generation

Read and follow `../AGENTS.md`, `../README.md`, and `../BAKEOFFS.md` before
starting.

## Decision this run informs

Determine whether `openai-codex/gpt-5.6-luna` at `max` should replace `xhigh`
for the existing Luna report-reviewer pin and whether Luna max is strong enough
to justify a separate head-to-head against sol-high for plan-review gates.

This run changes only reasoning effort: the model, briefing, fixtures, sampling,
and judging must otherwise be identical.

## Motivation

DeepSWE's 2026-08-01 leaderboard reports Luna max at 67% +/-4 pass@1 and
$0.61 average cost per task, near much more expensive frontier configurations.
Prior SEAMS runs tested Luna at xhigh or low, never max. DeepSWE measures
implementation rather than review quality, so this run tests the relevant job.

## Required design

1. Confirm the installed Pi runtime and workflow runner accept `thinking:
   "max"` for the exact Luna model. Run one disposable dry pass and inspect the
   persisted session/run record to prove the request executed as Luna max
   rather than being clamped or silently mapped to xhigh. If identity or effort
   cannot be proved, stop and record a harness blocker.
2. Create `../bakeoffs/luna-max-review-effort/` using all four frozen hardened
   fixtures and their existing hidden answer key from
   `../bakeoffs/hard-review-fixtures/`.
3. Compare:
   - A: `openai-codex/gpt-5.6-luna`, `thinking: "xhigh"` (incumbent)
   - B: `openai-codex/gpt-5.6-luna`, `thinking: "max"`
4. Use byte-identical variant briefing, >=5 samples per cell, and the default
   three-vendor frontier judge panel. Dry-pass and verify every exact judge
   model before the full run. Freeze fixtures/key before generation.
5. Use key-grounded review scoring with quality weight >=0.8 for the role gate.
   Measure defect recall, precision, severity calibration, anchoring, slop,
   overall, blocker recall, per-defect/per-class coverage, duration, token use,
   and actual metered cost. Record an economic composite, but do not let it
   override a material recall or blocker regression.
6. Inspect every >=2 judge disagreement, blocker miss, unique hallucination,
   and recurring omission-class miss directly. Apply the normal gap-vs-spread
   and hardness gates.
7. Report dry/full execution counts separately, exact persisted model and
   effort identity, judge offsets/correlations, caveats, prediction scoring,
   actual cost, and exact files changed.

## Decision gate

Promote Luna max for report review only if it has no blocker-recall regression,
its quality improvement exceeds spread or repairs a categorical recurring
xhigh failure, and its measured cost/latency remains acceptable for a
per-seam completion-loop role. Queue the plan-gate comparison only if max
materially improves omission-class recall or overall quality without a new
precision/hallucination failure mode.

## Pre-registered predictions

1. Luna max improves omission-class and low-salience defect recall over xhigh.
2. The overall-quality gain is smaller than DeepSWE's implementation result
   suggests and may remain below within-arm spread.
3. Max increases latency and reasoning-token use, but remains cheaper than
   sol-high at the measured workload.
4. Blocker recall does not regress.

## Correction note (2026-08-01)

Post-fix disposable verification `msan99px-i2hm9t` proves low/medium/high/xhigh/max forwarding and persistence for exact Luna. This task remains ungenerated; execute `2026-08-01-rerun-luna-max-effort.md` after repeating the exact dry pass. See `../audits/2026-08-01-thinking-passthrough-impact.md`.

## Completion

Update the corresponding `../BAKEOFFS.md` row and append a dated run-history
entry. Any winning pin change must be made in `template/` only, followed by
`./install.sh` and committed generated artifacts. If the plan-gate condition
is met, mark `luna-max-vs-sol-plan-review` ready; otherwise close it as not
warranted. Append `## Outcome` here and commit with a clean tree.

## Outcome

**2026-08-01 — harness-blocked before generation.** Initial disposable workflow
`msall93v-bfxxiv` requested exact `openai-codex/gpt-5.6-luna` at `max` and
persisted the exact model but omitted effective effort. After native session
`019fbe3f-86da-7620-9a1c-e38c8c9543f4` proved Pi itself runs exact Luna/max,
instrumented workflow retry `msam7fsn-nx54c1` captured the child environment:
exact Luna through `openai-codex`, but `PI_REASONING_LEVEL=high`. The workflow
silently converted requested max to high. Per Required design step 1, the run
stopped fail-closed before candidate generation or judge dry passes. The two
dry passes cost $0.00538172 total.

No quality metric or registered gate was evaluated; all four predictions remain
unscored. The report-reviewer pin remains xhigh, templates are unchanged, and
`luna-max-vs-sol-plan-review` remains blocked rather than being closed as not
warranted. A retry requires max pass-through plus persisted effective effort for
each workflow agent. Full evidence and the frozen intended design are under
`../bakeoffs/luna-max-review-effort/`.
