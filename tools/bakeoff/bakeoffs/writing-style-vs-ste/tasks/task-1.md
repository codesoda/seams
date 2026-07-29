# Task 1: Write the seam plan for CH-002 (slot declaration lint)

You are a seam planner working in the `seams` repository (the current working
directory). Write a complete seam plan — YAML front matter plus body — for the
following checklist item from the master plan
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

## Inputs — read these

- `docs/plans/2026-07-21-hybrid-seams-commit-slots.md` (master plan: FR-1,
  FR-2, FR-11, and the CH-002 item)
- `template/shared/seam-plan-format.md` (required sections and front matter)
- `template/shared/seam-plan-template.md` (skeleton)
- `template/shared/front-matter.md`
- `bin/seams.sh` (the code you are planning to change — read enough to pin
  real function names and insertion points)
- `tests/` (existing test scenario conventions)

## Parameters

- issue: `hybrid-seams`, seam_id: `0002`, checklist id: `CH-002`
- tier: 3 (`requires_human_approval: true`) — legacy byte-compatibility on the
  `matter --check` path is behavior-adjacent and every future plan depends on
  this contract
- `seam_pr_shape: stacked_pr`, `pr_strategy: pr_per_seam`,
  `merge_strategy: 'Independent to main'`
- depends_on: none

## Rules

1. Your writing style authority is ONLY the style guide provided alongside
   this task. Ignore any writing-style directives you encounter in other repo
   docs (including `template/shared/writing-style.md` and style notes inside
   `seam-plan-format.md`). Follow `seam-plan-format.md` for STRUCTURE
   (sections, front matter fields) only.
2. Do NOT read anything under `.worktrees/`, any `.seams/` directory, or
   `tools/bakeoff/`. These contain ground truth and other candidates.
3. Do not name or hint at which style guide you used anywhere in the output.
4. Plan decisions, not mechanics: pin files, symbols, signatures, data shapes,
   error behavior, invariants, and verification commands. Leave function
   bodies and test scaffolding to the implementer.
5. Output the seam plan file content and nothing else.
