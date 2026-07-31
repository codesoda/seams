# Task 2: Plan LED-001 — fail closed on invalid lifecycle ledgers

Write a complete seam plan for this checklist item against the SEAMS repository
in the current checkout:

> **LED-001 — Fail closed on an invalid lifecycle ledger.** Add a read-only
> `seams ledger check` command and make every lifecycle route that consumes
> `.seams/<issue>/records/ledger.jsonl` refuse to derive state, display an
> audit, or append a record when the ledger is not compatible schema-v1 JSONL.
> Missing and empty ledgers remain valid initial state. The command diagnoses
> only; it never repairs or rewrites the ledger.

## Acceptance criteria

1. `seams ledger check` exits 0 without writes for a missing or zero-byte
   ledger and reports zero records. It exits 0 with the physical record count
   for a valid ledger.
2. Schema v1 validation accepts the additive historical writer contract,
   including absent newer nullable fields and optional slot fields. It rejects
   a blank physical row, a non-object value, an unsupported schema version, an
   incompatible core-field type, or malformed JSON anywhere.
3. Parsing is all-or-nothing. No valid prefix from a malformed ledger may be
   cached, reduced, displayed, or counted.
4. Every ledger-backed public read fails before presenting lifecycle or audit
   conclusions, including `state` (and `--expect`), `progress`, `info`, `diff`,
   `summary`, `record --show`, and `feedback`. Corruption is not converted into
   a lifecycle record.
5. `seams record` preserves existing argument-error precedence, then rejects an
   invalid ledger without consuming input or changing repository state.
6. Existing valid-ledger output and lifecycle behavior remain byte-identical.
   Existing record scenarios and legacy/one-slot read-surface goldens pass
   unchanged and are not regenerated.
7. Add hermetic malformed-ledger scenarios and direct parser-contract coverage.
   Update the operator documentation for diagnosis and recovery boundaries.

## Parameters

- issue: `SEAMS-LEDGER-001`
- seam_id: `0001`; checklist id: `LED-001`
- tier: 3; `requires_human_approval: true`
- depends_on: `[]`; `seam_pr_shape: single_pr`
- plan_doc: `docs/plans/2026-08-01-ledger-integrity.md`
- current checkout is the implementation base; no branch or PR already exists

## Rules

1. The variant briefing provided with this task is the ONLY authority for
   writing style and emphasis. Follow `template/shared/seam-plan-format.md` and
   `template/shared/seam-plan-template.md` for structure only.
2. This is discovery-inclusive. Read enough of `bin/seams.sh`, `tests/`, and
   directly related docs to pin real function names, insertion points, data
   contracts, ordering constraints, and executable commands. For rubric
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
