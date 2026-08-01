# Luna max review-effort bake-off — harness-blocked

Date: 2026-08-01

## Decision

**No quality run was launched and no model pin changed.** The mandatory first
identity/effort verification proved the exact requested model but did not
persist the executed reasoning effort. Therefore it cannot rule out clamping,
aliasing, or silent conversion from `max` to `xhigh`. The work order requires a
fail-closed stop in this condition.

`luna-max-review-effort` is blocked on harness evidence. The downstream
`luna-max-vs-sol-plan-review` task remains blocked; it is not closed as “not
warranted,” because the registered quality gate was never evaluated.

## Disposable verification

Expected full-run cost stated before launch: **$25–45**. Only the disposable
identity pass ran.

| execution | requested model | requested effort | persisted actual model | persisted actual effort | tokens | duration | cost |
|---|---|---|---|---|---:|---:|---:|
| candidate identity dry pass | `openai-codex/gpt-5.6-luna` | `max` | `openai-codex/gpt-5.6-luna` | **not recorded** | 12,101 | 3.109s | $0.0024412 |

Evidence:

- Workflow run: `msall93v-bfxxiv`.
- Persisted source script contains `model: 'openai-codex/gpt-5.6-luna', thinking: 'max'`.
- Persisted agent record contains exact `model: openai-codex/gpt-5.6-luna`.
- Neither the agent record nor token-usage record has a thinking/effort field.
- The shared session referenced by the run is the parent Pi session, not a
  separately persisted child-agent execution record; it therefore cannot
  establish the child agent's effective effort.
- Extracted persisted evidence is in
  `results/identity/disposable-run-record.json`. The authoritative record
  remains `~/.pi/workflows/projects/seams-8eb1e2e8987f/runs/msall93v-bfxxiv.json`.

This proves no model fallback or model alias occurred, but it does **not** prove
that Luna executed at max rather than xhigh. Requested configuration is not
execution evidence.

## Execution counts and spend

- Candidate dry executions: 1 (valid model identity, invalid effort proof).
- Candidate full executions: 0.
- Judge dry executions: 0; the fail-closed stop occurred first.
- Judge full executions: 0.
- Synthesis executions: 0.
- Actual spend: **$0.0024412**.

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

The workflow persisted the requested effort only inside its script, not the
effective effort beside the executed agent identity. A defensible rerun needs
the workflow runtime to persist an `actualThinking`/effective-effort field (or
an equivalent provider response field) for every agent, including candidate and
judge executions. After that change, repeat the disposable pass and inspect the
record before spending on dry judges or the full run.

## Files changed

See `results/files-changed.txt` for the exact committed path inventory.
