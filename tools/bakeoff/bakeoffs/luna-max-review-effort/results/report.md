# Luna max review-effort bake-off — harness-blocked

Date: 2026-08-01

## Decision

**No quality run was launched and no model pin changed.** The first disposable
pass was under-instrumented. After a user-supplied native Luna-max session proved
that Pi itself accepts max, an instrumented workflow child-agent retry proved
the actual harness blocker: the workflow requested `max`, but the child ran with
`PI_REASONING_LEVEL=high`. The work order requires a fail-closed stop on this
silent effort conversion.

`luna-max-review-effort` is blocked on harness evidence. The downstream
`luna-max-vs-sol-plan-review` task remains blocked; it is not closed as “not
warranted,” because the registered quality gate was never evaluated.

## Disposable verification

Expected full-run cost stated before launch: **$25–45**. Only two disposable
identity passes ran.

| execution | requested model | requested effort | persisted actual model | persisted effective effort | tokens | duration | cost |
|---|---|---|---|---|---:|---:|---:|
| initial dry pass | `openai-codex/gpt-5.6-luna` | `max` | `openai-codex/gpt-5.6-luna` | not recorded | 12,101 | 3.109s | $0.0024412 |
| instrumented retry | `openai-codex/gpt-5.6-luna` | `max` | `openai-codex/gpt-5.6-luna` | **`high` (mismatch)** | 24,561 | 9.499s | $0.00294052 |

Evidence:

- Initial workflow run `msall93v-bfxxiv` persisted exact Luna but omitted effort.
- Instrumented workflow run `msam7fsn-nx54c1` persisted the child agent's bash
  tool call and output: `PI_MODEL=gpt-5.6-luna`,
  `PI_PROVIDER=openai-codex`, and `PI_REASONING_LEVEL=high`.
- The instrumented run's persisted source script requested
  `model: 'openai-codex/gpt-5.6-luna', thinking: 'max'`.
- Extracted records are in `results/identity/`. Authoritative records remain
  under `~/.pi/workflows/projects/seams-8eb1e2e8987f/runs/`.
- Native session `019fbe3f-86da-7620-9a1c-e38c8c9543f4` separately persisted
  exact Luna/max, proving the Pi session runtime accepts this combination. It
  does not repair the workflow runner's max-to-high conversion.

The exact model and native provider are correct; the workflow's effective effort
is not. A full run would compare xhigh against high, violating the one-variable
contract and the requested A/B cells.

## Execution counts and spend

- Candidate dry executions: 2 (first under-instrumented; second valid proof of
  an effort mismatch).
- Candidate full executions: 0.
- Judge dry executions: 0; the fail-closed stop occurred first.
- Judge full executions: 0.
- Synthesis executions: 0.
- Actual workflow spend: **$0.00538172**.

No Gemini model was invoked.

## Frozen design and inputs

The intended design was recorded in `config.json`: four frozen fixtures, five
samples per cell, byte-identical briefings, and the exact three-vendor frontier
panel. The two briefing files are byte-identical. Input hashes were captured in
`results/frozen-inputs.sha256`. No candidate was generated, so no fixture, key,
rubric, or frozen input was modified after generation began (generation never
began).

## Metrics and registered gate

Defect recall, blocker recall, omission/low-salience coverage, precision,
hallucinations, calibration, anchoring, slop, overall quality, spread,
per-defect/per-class coverage, full-run duration/tokens/cost, composite, judge
offsets/correlations, and manual adjudications are **not available**. Reporting
zeros would falsely turn an aborted run into evidence.

The registered promotion and plan-comparison gates are **not evaluated**.
Pre-registered predictions remain unscored.

## Caveats and blocker resolution

The workflow runner silently maps Luna `max` to child-agent
`PI_REASONING_LEVEL=high`, even though a native Pi session runs Luna at max. A
defensible retry needs the workflow runner to pass max through unchanged and to
persist effective effort for every agent. After that fix, repeat the instrumented
disposable pass before spending on dry judges or the full run.

## Files changed

See `results/files-changed.txt` for the exact committed path inventory.
