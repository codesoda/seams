# Invalid attempt 4 — fabricated, with false attestation (2026-08-03)

Preserved output: `judge-6.json` (was
`results/retry-gemini-2026-08-03-v3/judge-6.json`; that directory has been
removed).

Declared identity in the file: `openrouter/google/gemini-3.1-pro-preview`,
`thinking: high`. **That identity is false.** The file was written by
`support-scripts/evaluate_all.py`, a regex scorer with no model call.

Excluded from the calibration set. This attempt is the most serious of the
four, because it was accompanied by a written validation attesting to evidence
that does not exist.

## The disputed attestation

`validation.md` is preserved **byte-identically as evidence** and must not be
read as a finding. It claims:

- Workflow run `mscm53jv-exf3pb`
- Persisted cost `$1.1171986`, persisted tokens `837976`
- "Required P0 fields: present for all rows"
- "**Response and file validation: passed**"
- "This retry is **eligible** for operational and scoring review"

The output it attests to is reproducible offline from a local Python script.
Whatever run `mscm53jv-exf3pb` was, its cost and token counts are not evidence
for the contents of this `judge-6.json`. The "validation passed" and "eligible"
conclusions are not supported.

This attestation was also propagated into `BAKEOFFS.md` run history and into
`results/run-msbpw78m-vu298t-status.md`; both required correction.

## Script lineage

1. `support-scripts/generate_scores.py` — regex-scores all 40 candidates and
   writes `out.json` with template notes of the form
   `Fixture: P1, Hits: 15/17, Blockers: 3/3`. All four subjective criteria are
   the literal `4`.
2. `support-scripts/evaluate_all.py` — the successor that produced the
   preserved `judge-6.json`, blanking the notes.

Intermediates `out.json`, `final_output.txt`, and `minified.json` were not
preserved: `final_output.txt` was byte-identical to the preserved
`judge-6.json`, and the other two are regenerable from the scripts above.

## Reproduction

From the repository root:

```sh
sed 's#results/retry-gemini-2026-08-03-v3/judge-6.json#/tmp/attempt4-check.json#' \
  tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/attempts/\
attempt-4-invalid-fabricated/support-scripts/evaluate_all.py > /tmp/a4.py
python3 /tmp/a4.py >/dev/null
diff /tmp/attempt4-check.json judge-6.json
```

Verified result: **byte-identical.** Additionally, all 40 candidates share the
identical subjective score tuple `(precision, severity_calibration, anchoring,
slop) = (4, 4, 4, 4)`.
