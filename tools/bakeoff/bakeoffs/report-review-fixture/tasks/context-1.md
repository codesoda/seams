# Context Pack — Seam 0005 (CH-031 `seams sessions`) — GROUND TRUTH

This file is the authoritative record of what actually happened in seam 0005.
The report under review (`fixture-report-1.md`) must be judged against this.
Treat every list here as complete and exact.

## Approved plan (excerpt)

- Goal: add `cmd_sessions()` to `bin/seams.sh` — lists recorded sessions with
  `--seam`, `--role`, `--last`, `--json`; ledger stays append-only; `seams
  state` keeps its Sessions section (delegating to the new code path).
- Tier: 2, `requires_human_approval: false`. Checklist: CH-031.
- Files planned: `bin/seams.sh`, `template/shared/context-commands.md`,
  `tests/seams-sessions-scenarios.sh`.
- Verification commands (from plan): `bash tests/seams-sessions-scenarios.sh`,
  `./install.sh && git diff --exit-code build/`.

## Staged files (exact, from `git diff --cached --name-only`)

```
bin/seams.sh
tests/seams-sessions-scenarios.sh
```

Note: `template/shared/context-commands.md` is NOT staged — the doc update
was not made.

## Diff summary (what the staged diff actually contains)

- `bin/seams.sh`: new function `cmd_sessions()` (list + `--seam`, `--role`,
  `--last`, `--json`); dispatch entry `sessions)`; `print_seam_sessions`
  refactored to delegate to `cmd_sessions --seam <id>` — **output ordering of
  the `seams state` Sessions section changed** from insertion order to
  newest-first as a side effect.
- `bin/seams.sh`: one new comment `// TODO @agent: tighten name-match regex`
  — **no CH-NNN owner id**.
- `tests/seams-sessions-scenarios.sh`: 6 scenarios — listing, `--seam`,
  `--role`, `--last`, `--json`, and append-only guard.

## Verification evidence (exact, from `.seams/session-recovery/evidence/`)

| run-id | command | exit | notes |
|---|---|---|---|
| `0005-sessions-bats-a41f` | `bash tests/seams-sessions-scenarios.sh` | **1** | 5/6 pass; the `--json` scenario FAILS (emits YAML, not JSON) |
| `0005-build-regen-c9d2` | `./install.sh && git diff --exit-code build/` | 0 | clean |

No other verification runs exist. There is no run-id beginning `0005-bats-`.

## Ledger state

- Plan 0005 approved (`review verdict: approve`, target plan).
- No implementation-review or report-review records yet.
