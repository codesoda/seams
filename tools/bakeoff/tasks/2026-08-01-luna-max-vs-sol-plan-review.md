# Correction note (2026-08-01)

Still blocked. The Luna max prerequisite must pass post-fix, and Sol effort must be proven before this comparison can run. See `../audits/2026-08-01-thinking-passthrough-impact.md`.

# Work order: Luna max versus sol-high for plan review

Read and follow `../AGENTS.md`, `../README.md`, and `../BAKEOFFS.md` before
starting.

## Blocker

Do not run this task until `2026-08-01-luna-max-review-effort.md` is complete
and its registered gate finds that Luna max materially improves omission-class
recall or overall quality without introducing a blocker, precision, or
hallucination regression. If that gate fails, close this task as not warranted
without spending on a run.

## Decision this run informs

Determine whether Luna max can replace sol-high in either or both Tier-3 plan
reviewer roles:

- `template/pi/agents/seam-plan-reviewer.md`
- `template/pi/agents/master-plan-reviewer.md`

The incumbent may lose, but recall and blockers dominate economics for these
gate roles.

## Required design

1. Create `../bakeoffs/luna-max-vs-sol-plan-review/` using all four frozen
   hardened fixtures and the existing hidden answer key from
   `../bakeoffs/hard-review-fixtures/`.
2. Compare byte-identical briefings:
   - A: `openai-codex/gpt-5.6-sol`, `thinking: "high"` (incumbent)
   - B: `openai-codex/gpt-5.6-luna`, `thinking: "max"`
3. Use >=5 samples per cell and the exact default three-vendor frontier judge
   panel. Dry-pass every candidate model/effort and judge, then inspect
   persisted records to prove exact identities and Luna max effort before the
   full run. Stop on fallback, aliasing, or effort clamping.
4. Freeze fixtures and key before generation. Use key-grounded scoring and a
   Tier-3 composite with quality weight >=0.8.
5. Calculate defect recall, blocker recall, per-defect/per-class coverage,
   precision, hallucinations, severity calibration, anchoring, slop, overall,
   spread, duration, tokens, and actual metered cost.
6. Directly inspect every blocker miss, omission-class difference,
   hallucination, and >=2 judge disagreement. Apply hardness and
   gap-vs-spread gates.
7. Report dry/full execution counts and costs separately, exact persisted
   identities/efforts, judge offsets/correlations, predictions, caveats, and
   exact files changed.

## Decision gate

Luna max may replace sol-high only if blocker recall is non-inferior, its
key-grounded recall loss is zero or below a preregistered negligible margin,
no recurring omission/hallucination failure remains, and quality is parity by
spread. Under those conditions, require a decisive measured cost or latency
advantage. A quality-weight-0.8 composite win alone is insufficient if Luna
has a categorical gate-corrupting failure.

## Pre-registered predictions

1. Luna max narrows the historical subtle-omission gap versus sol-high.
2. Sol-high retains at least a directional key-grounded recall advantage.
3. Luna max wins cost and likely latency despite increased effort.
4. The final decision remains role-sensitive rather than a blanket Luna
   replacement.

## Completion

Update the corresponding `../BAKEOFFS.md` row and append a dated run-history
entry. Make any winning model/effort changes in `template/` only, run
`./install.sh`, and commit source plus generated artifacts. Append `## Outcome`
here with prediction scoring and result paths. Finish with a clean tree.
