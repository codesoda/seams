# Work order: reusable shadow-judge workflow

Read `../AGENTS.md`, `../README.md`, and `../BAKEOFFS.md` first.

## Decision this work informs

Create a reusable, isolated workflow for evaluating a perspective judge (first
candidate: an exact Kimi R3 provider/model if available) against existing
bake-off artifacts. Shadow results must measure judge accuracy, independence,
and operational reliability without changing any official judge output,
report, mapping, or decision.

## Required changes

1. Move the official orchestration script to
   `tools/bakeoff/workflows/bakeoff-flow.js` without changing its behavior.
2. Add `tools/bakeoff/workflows/shadow-judge-flow.js`. It must accept parsed
   args containing:
   - `candidates`: explicit `{id,file}` blind-artifact paths;
   - `rubric`, `answerKey`, and a separate `outputFile`;
   - exact provider-qualified `model` and explicit `thinking`; and
   - optional `tier`.
3. The shadow workflow must read only the listed blind artifacts, rubric, and
   hidden key; write only its separate output; return structured JSON; and
   persist model/thinking in the workflow record. It must not read official
   judge files or alter `report.md`/`mapping.json`.
4. Update `tools/bakeoff/README.md` and `tools/bakeoff/AGENTS.md` to document
   the two workflow entry points, separate shadow output directories, and
   background execution for long runs.

## Calibration protocol for the first shadow run

Use the completed Luna xhigh-vs-max artifacts in
`tools/bakeoff/bakeoffs/luna-max-review-effort/results/blind/` with the frozen
round-6 rubric and key. Start with 8–12 preregistered candidates spanning all
four fixtures and both arms, then expand to all 40 only if the first pass is
schema-valid and answer-key accuracy is credible. Store results under
`results/shadow-<judge>-<date>/`, never under `results/judges/`.

Before generation of shadow scores, dry-pass the exact Kimi provider/model and
judge effort. Inspect the persisted workflow record for exact provider, model,
and effective thinking. Fail closed on aliases, fallback, missing effort,
provider mismatch, or any non-judge use of Gemini. Kimi is a shadow judge only;
its scores cannot affect the official Luna decision.

Evaluate against the answer key: defect-hit accuracy, blocker recall,
omission/low-salience recall, false-positive precision, schema completeness,
judge offset/correlation versus the official panel, tokens, duration, and
cost. Promote Kimi to an official judge candidate only if it adds independent
answer-key-accurate signal; otherwise record it as unsuitable.

## Verification

- `node --check` (or the repository-supported equivalent) passes for both
  workflow scripts.
- JSON args and shadow output validate against the documented shape.
- Existing official results remain byte-identical.
- `git diff --check` passes.

Append an `## Outcome` section with the implementation commit and calibration
result when complete. Do not run the Kimi calibration as part of this setup
work unless separately authorized with an exact provider/model and effort.
