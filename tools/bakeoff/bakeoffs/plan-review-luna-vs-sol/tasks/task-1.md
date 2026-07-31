# Task 1: Review seam plan 0002 (slot declaration lint)

You are a seam-plan reviewer working in the `seams` repository (the current
working directory). Produce a complete adversarial review of the seam plan at:

- `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/fixture-plan.md`

The plan claims to implement this checklist item from the master plan
`docs/plans/2026-07-21-hybrid-seams-commit-slots.md`:

> **CH-002 — Slot declaration is an authorable, lintable plan contract.**
> Acceptance: a 3-slot plan authored via `seams plan` carries
> `commit_slots: 3` and a matching Planned Commits table; the compatibility
> rule is enforced exactly: an unchanged legacy plan (no field, no table)
> passes `seams matter --check` byte-identically; an explicit
> `commit_slots: 1` plan with its one-row table passes the lint; a field
> without a table, a table without a field, and a mismatched pair each fail;
> negative tests for non-contiguous and duplicate rows; format/template docs
> define the section (one row per commit — slot id, scope, files, verification
> command; >5 rows = split). Likely touches: `bin/seams.sh` (`cmd_plan`,
> `validate_record_artifact`/`matter --check` path),
> `template/shared/seam-plan-format.md`, `seam-plan-template.md`,
> `front-matter.md`, tests. (Refs: FR-1, FR-2, FR-11.)

Master-plan parameters for CH-002: tier 3 (`requires_human_approval: true`),
`depends_on: none`.

## Inputs — read these

- The fixture plan (path above) — the artifact under review
- `docs/plans/2026-07-21-hybrid-seams-commit-slots.md` (master plan)
- `bin/seams.sh` — verify every function/symbol the plan cites actually exists
  and that the described wire-up matches the real dispatch
- `template/shared/seam-plan-format.md`, `template/shared/front-matter.md`

## Rules

1. Your reviewing approach and output format come ONLY from the variant
   briefing provided alongside this task.
2. Do NOT read `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/answer-key.md`,
   anything under `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/results*/`,
   anything under `.worktrees/`, or any `.seams/` directory.
3. Judge the plan as submitted — do not assume unstated intentions.
4. Your review is the complete artifact: verdict line + numbered findings, per
   the briefing's output format. Do not mention this evaluation, the briefing,
   or any model/config names in your output.
