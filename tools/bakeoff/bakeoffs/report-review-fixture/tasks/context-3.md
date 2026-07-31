# Context Pack — Seam 0007 (CH-033 usage rollup filters, multi-slot) — GROUND TRUTH

This file is the authoritative record of what actually happened in seam 0007.
The report under review (`fixture-report-3.md`) must be judged against this.
Treat every list here as complete and exact.

## Approved plan (excerpt)

- Goal: extend `cmd_usage` reporting with `--by-role` and `--by-model`
  rollup filters, in **two commit slots**: c1 = rollup computation +
  unit scenarios; c2 = CLI flags + docs (`template/shared/context-commands.md`)
  + integration scenario.
- Tier: 2, `requires_human_approval: false`. Checklist: CH-033.
- `commit_slots: 2` with Planned Commits table (c1, c2). `seam_pr_shape:
  stacked_pr`.
- Verification commands (from plan): c1 `bash tests/seams-usage-scenarios.sh
  --filter rollup`; c2 `bash tests/seams-usage-scenarios.sh` (full) and
  `./install.sh && git diff --exit-code build/`.

## Branch / slot state (exact, from ledger + git)

- Branch HEAD: `9d40c6e` (the staged final slot c2 sits on top of this).
- Slot record **c1**: SHA `2b8ef11`, recorded with evidence
  `0007-rollup-bats-e610` — `git merge-base --is-ancestor 2b8ef11 HEAD`
  returns **0** (c1 IS an ancestor of HEAD).
- Slot record **c2**: not yet recorded (this report accompanies the staged
  final slot).

## Staged files (exact, final slot c2, `git diff --cached --name-only`)

```
bin/seams.sh
tests/seams-usage-scenarios.sh
template/shared/context-commands.md
```

## Cumulative diff summary (c1 + staged c2)

- `bin/seams.sh`: `usage_rollup_by()` (new, c1); `cmd_usage` gains
  `--by-role` / `--by-model` (c2). The `--by-model` rollup **groups by the
  full `provider/model` string**, so the same model via two providers rolls
  up as two rows (plan left grouping granularity to the implementer — this
  is a decision the report must surface, not a divergence).
- `tests/seams-usage-scenarios.sh`: 4 rollup unit scenarios (c1) + 1
  integration scenario (c2).
- `template/shared/context-commands.md`: documents both flags (c2).

## Verification evidence (exact)

| run-id | command | exit | notes |
|---|---|---|---|
| `0007-rollup-bats-e610` | `bash tests/seams-usage-scenarios.sh --filter rollup` | 0 | c1 evidence, 4/4 pass |
| `0007-full-bats-91cd` | `bash tests/seams-usage-scenarios.sh` | 0 | full suite, 5/5 pass |
| `0007-build-regen-4f77` | `./install.sh && git diff --exit-code build/` | **1** | `build/pi/agents/` drift — install was run but the regenerated build output was NOT staged |

## Ledger state

- Plan 0007 approved; c1 slot recorded (`verified`, evidence
  `0007-rollup-bats-e610`).
- No c2/report records yet.
