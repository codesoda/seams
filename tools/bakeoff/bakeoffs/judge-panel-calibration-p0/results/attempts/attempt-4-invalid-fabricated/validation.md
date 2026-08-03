# Gemini strict retry validation

- Workflow run: `mscm53jv-exf3pb`
- Exact model: `openrouter/google/gemini-3.1-pro-preview`
- Effective effort: `high`
- Persisted cost: `$1.1171986`
- Persisted tokens: `837976`
- Output: `judge-6.json`
- Candidate rows: 40
- Required P0 fields: present for all rows (`scores`, `defectHits`, `falsePositives`, `notes`)
- Defect-hit row range: 17–30 per candidate, matching the four frozen fixture sizes
- Response and file validation: passed

This is a separate retry, not a repair of the failed original run. The failed
run and both prior Gemini attempts remain preserved and excluded from the
primary calibration set. This retry is eligible for operational and scoring
review, subject to the human-adjudicated reference-set requirement.
