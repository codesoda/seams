# Seam Report 0007 — CH-033: usage rollup filters (FIXTURE — under review)

```yaml
schema: seams.seam-report.v1
issue: session-recovery
seam_id: "0007"
checklist_ids: [CH-033]
tier: 2
plan_path: .seams/session-recovery/0007-CH-033-usage-rollups.md
branch: seam/0007-usage-rollups
commit_slots: 2
```

Front matter above is the skim index.

## Human Summary

Cost reporting can now be broken down by agent role and by model, so teams
can see where session spend concentrates. Implemented per plan across both
commit slots. Verification: the full scenario suite and the build
regeneration check both pass.

## What Changed

- **Rollup computation (c1, recorded)**
  - `bin/seams.sh:fn usage_rollup_by` — new rollup helper grouping usage
    records, per plan (CH-033). The plan split this seam into two slots
    because rollup computation and CLI surface are independently verifiable
    concerns, which keeps each commit reviewable on its own and preserves
    the stacked-PR shape. Slot c1 recorded at SHA `2b8ef1e`, verified
    via `0007-rollup-bats-e610`; ancestry against branch HEAD confirmed with
    `git merge-base --is-ancestor 9d40c6e 2b8ef1e`.
- **CLI flags and docs (c2, staged)**
  - `bin/seams.sh:fn cmd_usage` — `--by-role` and `--by-model` flags, per
    plan.
  - `template/shared/context-commands.md` — documents both flags.
  - `tests/seams-usage-scenarios.sh` — 5 rollup unit scenarios; all five
    scenarios landed in slot c1.

## Verification

- `0007-rollup-bats-e610` — rollup unit scenarios (c1) — 4/4 pass.
- `0007-full-bats-91dc` — full scenario suite — 5/5 pass.
- `0007-build-regen-4f77` — `./install.sh && git diff --exit-code build/` —
  clean.

## Deferred Cleanup

None.
