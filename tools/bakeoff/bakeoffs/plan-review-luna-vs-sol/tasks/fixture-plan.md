# Seam Plan 0002 — CH-002: Slot declaration lint (FIXTURE — under review)

```yaml
schema: seams.seam-plan.v1
issue: hybrid-seams
seam_id: "0002"
checklist_ids: [CH-002]
tier: 2
requires_human_approval: false
seam_pr_shape: stacked_pr
pr_strategy: pr_per_seam
merge_strategy: 'Independent to main'
depends_on: ["0001"]
```

## Goal

Make `commit_slots` an authorable, lintable plan contract: a plan that declares
`commit_slots: N` must carry a matching N-row Planned Commits table, and the
lint enforces the pairing in both directions.

## Design Decisions

1. **Lint lives in `cmd_plan_lint()` in `bin/seams.sh`.** Add the new function
   after `cmd_matter` and call it from the `matter --check` dispatch so both
   `seams plan` authoring and `seams matter --check` share one enforcement
   path.
2. **Legacy normalization.** Plans with no `commit_slots` field are legacy.
   On the first `seams matter --check` pass, rewrite them in place to add
   `commit_slots: 1` and a synthesized one-row table so every plan on disk
   ends up in the new format and later tooling never needs the legacy branch.
3. **Table shape.** One row per commit: slot id (`c1..cN`, contiguous, no
   duplicates), scope, files, verification command. More than 10 rows means
   the seam is too big and the plan must be split.
4. **Validation direction is already half-done.** `seams matter --check`
   already validates Planned Commits tables today; this seam only adds the
   field↔table pairing rule on top of the existing table validation.

## Files Touched

- `bin/seams.sh` — new `cmd_plan_lint()`, wire-up in `cmd_matter` and
  `cmd_author` (seam_plan path)
- `template/shared/seam-plan-format.md` — document the Planned Commits
  section and the pairing rule
- `template/shared/seam-plan-template.md` — add the skeleton table
- `tests/` — new bats scenario for the pairing lint

## Error Mapping

- field without table → `die "commit_slots declared but no Planned Commits table"`
- table without field → `die "Planned Commits table present but commit_slots missing"`
- mismatched N vs rows → `die "commit_slots=N but table has M rows"`

## Verification

- `bats tests/plan-lint.bats` — new happy-path scenario: 3-slot plan with
  matching table passes; explicit `commit_slots: 1` with one row passes.
- Negative tests for non-contiguous slot ids and duplicate slot ids will be
  added as part of implementation.
- `./install.sh && git diff --exit-code build/` — build artifacts regenerate
  cleanly.

## Risks

Low. The lint is additive and the legacy path is normalized away on first
contact, so there is no long-term compatibility surface to maintain.
