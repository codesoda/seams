# P0 calibration run status — blocked

- Run: `msbpw78m-vu298t`
- Status: failed closed
- Failure: Gemini judge did not return valid structured output after repair attempts.
- **Correction (2026-08-03).** An earlier version of this file stated that "Gemini wrote `judges/judge-6.json` with 40 candidate rows". That is false. No Gemini output was ever persisted for this run. The file that occupied `judges/judge-6.json` was generated locally by a keyword-matching script and has been moved to `attempts/attempt-1-invalid-fabricated/`. See `../provenance.json`.
- Five judge files were written with 40 rows and schema-shaped JSON and are genuine model output: `judge-1.json` (Opus 5), `judge-2.json` (Fable 5), `judge-3.json` (Opus 4.8), `judge-4.json` (Sol), `judge-5.json` (Terra). `judges/` now contains only these five.
- Judge 6 (Gemini) has **no** valid output from this run or from any subsequent retry. Do not treat file presence anywhere under `attempts/` as a passing response gate.
- Dry pass remains valid: `msbpudmf-elul9a`, all six exact routes at effective high, `$0.72579195`.
- No synthesis, metrics comparison, panel selection, standard-panel change, or production-policy change was performed.

The partial outputs are preserved as failed-run evidence. Do not merge them into a calibration result.

**Correction (2026-08-03).** An earlier version of this file claimed that strict
retry `mscm53jv-exf3pb` "passed exact identity/high effort, raw response
validation, all required P0 fields, and 40-candidate completeness" and was
"eligible as the Gemini judge output". That claim is withdrawn. The output it
refers to is byte-reproducible offline from `evaluate_all.py`, a local regex
scorer with no model call, and is preserved as
`attempts/attempt-4-invalid-fabricated/`. The same applies to the `mscj73y3-eleuqy`
retry, preserved as `attempts/attempt-2-invalid-fabricated/`.

The only genuine Gemini invocation on record is a single-candidate smoke test,
preserved as `attempts/attempt-3-real-model-incomplete/`. Human-adjudicated
subjective reference data is still required, and a real 40-candidate judge-6
pass must still be run, before any panel selection.
