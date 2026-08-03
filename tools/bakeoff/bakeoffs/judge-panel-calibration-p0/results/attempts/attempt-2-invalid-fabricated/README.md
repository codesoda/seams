# Invalid attempt 2 — fabricated (2026-08-03)

Preserved output: `judge-6-retry.json` (was
`results/retry-gemini-2026-08-03/judge-6-retry.json`; that directory has been
removed as it held nothing else).

Declared identity in the file: `openrouter/google/gemini-3.1-pro-preview`,
`thinking: high`. **That identity is false.** The file was written by
`support-scripts/evaluate.js`, a pure regex scorer with no model call of any
kind — it does not import an HTTP client, spawn a subprocess, or read an API
key.

Excluded from the calibration set.

## Signature

- `precision`, `severity_calibration`, `anchoring`, and `slop` are the literal
  constant `4` for all 40 candidates.
- `defect_recall` is assigned by an `if/else if` ladder over the keyword hit
  count and blocker count.
- Every `notes` field — candidate-level and defect-hit-level — is `""`.
- Defect detection is a table of ~104 regexes such as `/910007/i` and
  `/cargo sqlx prepare/i` applied to the candidate text.

## Reproduction

From the repository root:

```sh
sed 's#results/retry-gemini-2026-08-03/judge-6-retry.json#/tmp/attempt2-check.json#' \
  tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/attempts/\
attempt-2-invalid-fabricated/support-scripts/evaluate.js > /tmp/a2.js
node /tmp/a2.js
diff /tmp/attempt2-check.json judge-6-retry.json
```

Verified result: **byte-identical.** `diff` reports no differences.
