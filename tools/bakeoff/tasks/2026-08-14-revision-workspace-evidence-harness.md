# Task: Add isolated workspace and evidence support to the bake-off flow

**Status**: done
**Priority**: P1 — prerequisite for the section-patch guidance experiment.
**Read first**: `../AGENTS.md`, `../README.md`, `../BAKEOFFS.md`, and
`../models.md` in full.

## Decision this work enables

The existing artifact-only flow cannot fairly test whether a planner uses a
validated section patch, a direct file edit, or a full overwrite. Add the
smallest backward-compatible workflow surface required by
`2026-08-14-section-patch-guidance-ab.md`.

## Required changes

1. Add optional candidate-specific `workspaceRoot` and `auditDir` paths to
   `workflows/bakeoff-flow.js`. Expose only the current candidate's paths in its
   generation briefing. Hide all workspaces and audit evidence from judges.
2. Add fail-closed `requireAllCandidates` and `requireAllJudges` options.
3. Add `judgeConfigs: [{model, thinking}]` while retaining `judgeModels` and
   `judges` compatibility. Add optional model-produced top-level identity
   attestation fields when `attestJudgeIdentity` is set.
4. Add optional `synthesisInstructions` and `synthesisConfig` without changing
   existing experiment behavior.
5. Document the fields in `../README.md` and register the current exact
   `anthropic/claude-opus-5` planner-generation route in `../models.md`.
6. Add or run syntax/regression checks that prove existing configs still parse
   and the workflow remains valid JavaScript.

The flow does not create workspaces or fabricate evidence. Experiment-local,
preserved setup and packaging scripts own those mechanics. Scripts may produce
mechanical audit JSON, but never judge-shaped JSON.

## Acceptance criteria

- Existing experiment configs remain supported.
- A behavior config can assign 30 collision-free workspaces and audit paths.
- Registered runs can fail closed on any missing candidate or judge.
- Exact model and thinking reach every judge call and are required in its
  model-produced response when configured.
- Judges cannot read workspace/audit paths from their prompt.
- No script writes or repairs `results/judges/*`.

## Outcome

Completed 2026-08-14. `workflows/bakeoff-generation-flow.js` provides the
stoppable generation half needed for coordinator-run deterministic validation.
`workflows/bakeoff-flow.js` now supports coordinator-validated pre-generated
candidates, optional unique candidate workspaces/audits, fail-closed
candidate/judge completeness, exact judge model/effort configuration and
response comparison, exact candidate/defect-set checks, and experiment-specific
synthesis instructions/config. `README.md` and `models.md` document the surface.

Verification:

- `node --check tools/bakeoff/workflows/bakeoff-flow.js`
- `node tools/bakeoff/tests/bakeoff-flow-config-smoke.mjs` — legacy config,
  30 unique workspaces/audits, missing-candidate failure, and judge-identity
  mismatch failure all passed.
- The section-patch experiment's setup/package/pre-judge scripts passed a
  30-workspace mechanical smoke plus collision, attribution, three-patch, and
  structural-overwrite checks.

The section-patch guidance experiment is unblocked for its required identity
pass and full run.
