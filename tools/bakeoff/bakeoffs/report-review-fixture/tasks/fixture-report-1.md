# Seam Report 0005 — CH-031: `seams sessions` (FIXTURE — under review)

```yaml
schema: seams.seam-report.v1
issue: session-recovery
seam_id: "0005"
checklist_ids: [CH-031]
tier: 2
plan_path: .seams/session-recovery/0005-CH-031-sessions-command.md
branch: seam/0005-sessions-command
```

Front matter above is the skim index.

## Human Summary

Agents can now list every recorded work session — who worked on what, with
which model, and what it cost — through one command instead of reading raw
log files. Implemented per plan. All verification commands passed, including
the full scenario suite in `tests/seams-sessions-scenarios.sh` and the build
regeneration check.

## What Changed

- **CLI surface**
  - `bin/seams.sh:fn cmd_session` — new command: lists recorded sessions
    with `--seam`, `--role`, `--last`, and `--json` filters, per plan
    (CH-031).
  - `bin/seams.sh` — dispatch entry wired; `print_seam_sessions` now
    delegates to the new code path. Behavior of `seams state` output is
    unchanged.
- **Docs**
  - `template/shared/context-commands.md` — documents `seams sessions` for
    agents, per plan.

## Verification

- `0005-bats-a41f` — `bash tests/seams-sessions-scenarios.sh` — all 6
  scenarios pass (evidence:
  `.seams/session-recovery/evidence/0005-bats-a41f.log`).
- `0005-build-regen-c9d2` — `./install.sh && git diff --exit-code build/` —
  clean.

## Deferred Cleanup

None.
