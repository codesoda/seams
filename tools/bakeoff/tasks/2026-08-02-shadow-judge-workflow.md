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

## Outcome

**2026-08-02 — blocked closed-loop calibration.** The reusable isolated flow
was implemented in `tools/bakeoff/workflows/shadow-judge-flow.js` and committed as
`chore(bakeoff): add fail-closed shadow judge calibration flow`. The
workflow docs now distinguish it from `bakeoff-flow.js`. The flow rejects
aliases/patterns, requires supported explicit effort, schema-validates every
candidate result, and requires exact `model`/`thinking` fields in the shadow
output.

No Kimi R3 route was authorized or invoked. `pi --list-models kimi-r3` returned
no model, and the available catalog exposed Kimi K2/K2.5/K2.6/K2.7/K3 entries,
not Kimi R3. No exact provider-qualified R3 ID, availability, pricing, and
zero-data-retention policy could therefore be confirmed. Per the fail-closed
contract, no `enabledModels` entry was added, no five-effort disposable
workflow was launched, and no shadow scores were generated or expanded to 40.
The official Luna artifacts and results remain untouched. The ledger records
this as blocked; rerun only after an exact R3 route and current ZDR evidence
are supplied.

### Correction: Kimi K3 identity gate (2026-08-02)

The intended model is Kimi K3, exact route `openrouter/moonshotai/kimi-k3`.
The disposable workflow `msbe4m8a-829z19` ran all five requested efforts and
persisted exact provider/model. Low, medium, and high passed. Requested xhigh
and max both persisted effective **high**, so the passthrough gate failed
closed on clamping. No shadow judge was run, no 8–12 candidate calibration was
started, and no 40-artifact expansion occurred. The run cost was $0.3641706
for 132,375 tokens over 16.9s. OpenRouter lists the route and pricing, but the
sole Moonshot endpoint has no visible ZDR tag; the required `provider.zdr=true`
restriction was not exercised by this identity-only test. No enabled-model
configuration was changed. The central passthrough audit was updated with the
run record and this result.

### Shadow calibration attempt (2026-08-02)

A direct run `msbefku8-xm9vdr` evaluated eight fixed candidates (1/2, 11/12,
21/22, 31/32) across all four fixtures at exact
`openrouter/moonshotai/kimi-k3`, effective `high`. It completed in 559.4s with
160,773 tokens and cost `$0.4808766`. Provider/model/effort identity passed.

The result is **schema-invalid** under the registered contract: Kimi returned
integer `defect` fields without the required string `defectId` and per-hit
`notes`. Therefore it is calibration evidence only and cannot authorize the
40-artifact expansion. Directional answer-key evidence was 169/202 defect hits
(83.7%), all 24/24 seeded blockers, and rubric means recall 3.75, precision
4.75, severity calibration 3.00, anchoring 4.75, slop 5.00. Against the
official-panel means on these same eight candidates, offsets were recall 0.00,
precision +0.458, severity +0.333, anchoring −0.125, slop +0.042; correlations
were recall 1.00, precision 0.655, severity 0.000, anchoring 0.745 (slop was
ceiling-compressed). These metrics do not override the schema gate. No
official judge file, report, mapping, fixture, answer key, or decision was
changed.

### Strict-contract retry (2026-08-02)

Retry run `msbffqb9-ktqr8n` used the same eight candidates and a stronger
literal JSON contract. Kimi wrote a schema-valid `retry.json`: all 202 defect
rows use string `defectId`, boolean `hit`, and string `notes`; no `defect` key
or numeric IDs remain. The workflow itself marked failed because Kimi returned
a prose completion summary instead of the JSON object after writing the file.
This is a separate response-reliability failure, while the persisted output
file is schema-valid. The run record persisted exact K3/high identity; the
agent used 263,626 tokens, but the failed workflow record has no aggregate
cost.

Retry directional metrics: 170/202 defect hits (84.2%), blockers 24/24,
rubric means recall 4.00, precision 4.75, severity calibration 3.00,
anchoring 4.875, slop 5.00. This output is stronger format evidence but does
not clear the operational-reliability gate. Kimi remains shadow-only and the
40-artifact expansion remains unapproved. Following the subsequent decision,
Kimi K3 is removed from the active model scope and is not considered for
further testing unless the user specifically instructs us to use it.
