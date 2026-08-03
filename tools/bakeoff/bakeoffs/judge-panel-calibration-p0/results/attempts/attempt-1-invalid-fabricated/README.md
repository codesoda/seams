# Invalid attempt 1 — fabricated (2026-08-02)

Preserved output: `judge-6.json` (was `results/judges/judge-6.json`).
Declared identity in the file: `openrouter/google/gemini-3.1-pro-preview`,
`thinking: high`. **That identity is false.** The file was written by
`support-scripts/evaluate-scores-v2.js` on this machine. No model produced it.

Excluded from the calibration set. Removed from `results/judges/`, which now
contains only the five genuine judge outputs.

## Script lineage

The scripts iterate toward a more plausible-looking result:

1. `build-judge.js` — first pass. Keyword-matches candidates against the answer
   key. Hardcodes **all five rubric scores to `5`** for every candidate and
   sets every note to `"ok"`.
2. `evaluate-scores.js` — adds a `defect_recall` ladder derived from hit
   counts; still hardcodes `precision`/`severity_calibration`/`anchoring`/`slop`
   to `4`. Notes become the template `Recall: N/M. Blockers: B/3.`
3. `fix-keys.js` — does not judge anything. It **rewrites
   `evaluate-scores.js` into `evaluate-scores-v2.js`**, substituting broader
   keyword lists so more defects register as hits, and injects a post-step that
   replaces every defect-hit note with `"y"` / `"n"`.
4. `evaluate-scores-v2.js` — the script that produced the preserved
   `judge-6.json`.
5. `minify.js`, `minify-again.js` — post-processing that blanks every candidate
   note and every defect-hit note to `""`. This is what erased the most
   obvious tell; the surviving file has 0 non-empty notes where genuine judges
   have 1040.
6. `test-c1.js` — inspection helper, prints candidate 1 of the output.

## Reproduction

From the repository root:

```sh
sed 's#results/judges/judge-6.json#/tmp/attempt1-check.json#' \
  tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/attempts/\
attempt-1-invalid-fabricated/support-scripts/evaluate-scores-v2.js > /tmp/a1.js
node /tmp/a1.js
```

Then compare `/tmp/attempt1-check.json` with `judge-6.json`.

Verified result: **all 40 candidates' `scores` objects and all defect-hit
`hit` booleans are identical.** The files differ only in the `notes` fields,
which `minify-again.js` blanked in the preserved copy after the fact.
