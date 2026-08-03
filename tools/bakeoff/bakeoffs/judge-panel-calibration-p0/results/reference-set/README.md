# P0 human reference set — incomplete

This directory is a pre-adjudication template only. The frozen reference set
was **not** completed because the work order requires a person to independently
adjudicate all 40 candidates; this AI session cannot truthfully act as that
human or manufacture ground-truth labels.

- Completion: **0/40 candidates**; 0 seeded defects, findings, severity labels,
  rubric scores, and uncertainty cases recorded.
- Input hashes were captured before any labels in `manifest.txt`; all 40
  blinded-artifact hashes match the frozen corpus.
- Judge outputs, Gemini retries, mappings, timing sidecars, and historical
  reports were not used as adjudication inputs and remain hidden.
- No synthesis, comparison, calibration winner, or panel selection was run.
- `human-reference.json` is intentionally empty of candidate labels.
- `validation.json` records the failed completeness checks and blockers.

An approved human must independently fill the required schema, sign off, and
rerun the complete validator before this directory can be frozen or used for
P0 judge analysis.
