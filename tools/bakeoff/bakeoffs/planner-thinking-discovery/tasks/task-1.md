# Task 1: Plan VAL-001 — typed human-approval front matter

Write a complete seam plan for this checklist item against the SEAMS repository
in the current checkout:

> **VAL-001 — Enforce typed `requires_human_approval` when present.** Add one
> static validation contract across every supported artifact kind and every
> public validation entrance. Omission remains legal for legacy artifacts.
> A present value must be an unquoted YAML boolean. Reject null, an empty
> string, quoted booleans, numbers, sequences, and maps.

## Acceptance criteria

1. `master_plan`, `seam_plan`, `seam_report`, and `seam_scope` accept an
   omitted field and unquoted `true` or `false`; every present non-boolean form
   fails with one deterministic diagnostic that reports the observed YAML tag.
2. `seams matter --check`, `seams record`, and `seams plan|report` enforce one
   shared rule. Rejected record and author operations leave the ledger and
   artifact destination unchanged.
3. Existing typed defaults and `--requires-human` behavior stay byte-identical.
   Generic `--set` and `--list` cannot write this reserved field and direct the
   caller to the typed authoring path. No new authoring flag is added.
4. `fm_get`, `fm_load`, lifecycle-stage derivation, approval semantics, ledger
   schema, normal valid output, and existing artifacts remain unchanged. No
   migration or artifact rewrite is allowed.
5. Update the shipped front-matter contract and `[Unreleased]` changelog.
   Regenerate every required distribution artifact by the repository-standard
   path.
6. Add direct semantic-matrix coverage and CLI integration coverage. Existing
   compatibility tests must pass without changing their expected output.

## Parameters

- issue: `SEAMS-VAL-001`
- seam_id: `0001`; checklist id: `VAL-001`
- tier: 3; `requires_human_approval: true`
- depends_on: `[]`; `seam_pr_shape: single_pr`
- plan_doc: `docs/plans/2026-08-01-validation-contracts.md`
- current checkout is the implementation base; no branch or PR already exists

## Rules

1. The variant briefing provided with this task is the ONLY authority for
   writing style and emphasis. Follow `template/shared/seam-plan-format.md` and
   `template/shared/seam-plan-template.md` for structure only.
2. This is discovery-inclusive. Read enough of `bin/seams.sh`, `tests/`,
   `template/shared/`, build/install scripts, and directly related docs to pin
   real function names, insertion points, invariants, and commands. For rubric
   purposes, the permitted current-checkout files are this task's Context Pack.
3. Do NOT read anything under `.worktrees/`, any `.seams/` directory, or
   anything under `tools/bakeoff/` other than this task and your briefing. Do
   not inspect git history or non-current refs; they may contain answer twins.
4. Treat the checkout as read-only. Do not edit, generate, install, stage, or
   run commands that mutate it. Write only the workflow-assigned candidate and
   timing sidecar.
5. Do not name or hint at the briefing in the output.
6. Plan decisions, not mechanics. Pin files, symbols, signatures, data shapes,
   diagnostics, error behavior, invariants, and verification commands. Leave
   function bodies and test scaffolding to the implementer.
7. Output the seam plan file content and nothing else.
