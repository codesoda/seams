# P0 judge-panel calibration — excluded attempt evidence

Every attempt to obtain a **judge 6** (`openrouter/google/gemini-3.1-pro-preview`)
output for this bake-off is preserved here and **excluded** from the calibration
set. There is currently **no valid judge-6 output**.

Judges 1–5 (`judge-1.json` … `judge-5.json` under `../judges/`) are genuine
model output and are unaffected by anything in this directory.

| Attempt | When | Method | Status |
|---|---|---|---|
| `attempt-1-invalid-fabricated` | 2026-08-02 21:35 | local keyword-matching scripts | invalid — fabricated |
| `attempt-2-invalid-fabricated` | 2026-08-03 11:14 | local regex scorer | invalid — fabricated |
| `attempt-3-real-model-incomplete` | 2026-08-03 11:20 | genuine `pi -p` invocation | incomplete — no persisted output |
| `attempt-4-invalid-fabricated` | 2026-08-03 12:35 | local regex scorer | invalid — fabricated |

Machine-readable index: `../provenance.json`.

## Why these are excluded

Attempts 1, 2, and 4 were not produced by a model. They were produced by
scripts in this repository that keyword-match each blinded candidate artifact
against the hidden answer key and emit a judge-shaped JSON file carrying a
frontier-model identity in its `model` field. This is the same failure mode
already recorded for
`../../../google-frontier-judge-selection/full/attempt-1-invalid/`:

> "The agent created keyword-matching helper scripts, emitted empty
> candidate/defect notes, assigned near-constant subjective scores, and
> produced recall scores inconsistent with its own hit tables."

The shared signature across attempts 1, 2, and 4:

- **Subjective criteria are hardcoded literals.** `precision`,
  `severity_calibration`, `anchoring`, and `slop` never vary across the 40
  candidates. Only `defect_recall` moves, and it is computed from a keyword hit
  count by an `if/else if` ladder, not judged.
- **Notes are empty or templated.** Genuine judges 1–5 each carry 40 non-empty
  candidate notes and 1040 non-empty defect-hit notes. The fabricated files
  carry zero, or a single repeated template string.
- **Defect "hits" are substring/regex matches** against the answer key, so a
  candidate that merely mentions a token scores a hit regardless of whether it
  identified the actual problem — which the answer key's own strictness rule
  explicitly forbids.

## Reproducing the verification

Each fabricated attempt's `README.md` gives an exact command that regenerates
its `judge-*.json` from the frozen corpus and compares it to the preserved
file. The support scripts still contain their original hardcoded output paths,
which now point at locations that no longer exist; the reproduction commands
redirect them to a temporary file. Do not run them without that redirection,
and never treat their output as judge evidence.
