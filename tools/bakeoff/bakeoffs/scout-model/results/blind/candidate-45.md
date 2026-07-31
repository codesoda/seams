## 1. Scenario scripts

- `tests/run-all-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-author-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-e2e-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-entry-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-install-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-record-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-route-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-skill-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-slot-scenarios.sh:1` — `#!/usr/bin/env bash`
- `tests/seams-template-guard-scenarios.sh:1` — `#!/usr/bin/env bash`

Completeness: enumerated `tests/*.sh`.

## 2. `seams record` coverage

- `tests/run-all-scenarios.sh` — **no**; none found (searched: `seams record|cmd_record`).
- `tests/seams-author-scenarios.sh` — **no**; none found (searched: `seams record|cmd_record`).
- `tests/seams-e2e-scenarios.sh` — **yes**:
  - `tests/seams-e2e-scenarios.sh:224` — `if grep -Fq 'seams record <report>' <<<"$ext_out"; then`
- `tests/seams-entry-scenarios.sh` — **no**; none found (searched: `seams record|cmd_record`).
- `tests/seams-install-scenarios.sh` — **no**; none found (searched: `seams record|cmd_record`).
- `tests/seams-record-scenarios.sh` — **yes**:
  - `tests/seams-record-scenarios.sh:5` — `` `seams record` + the append-only records ledger.``
  - `tests/seams-record-scenarios.sh:35` — ``record_verified: run `seams record` with PR verification ON``
  - `tests/seams-record-scenarios.sh:262` — ``# `seams record --show` — evidence audit``
  - `tests/seams-record-scenarios.sh:487` — `assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source agent-session:"`
  - `tests/seams-record-scenarios.sh:567` — `assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source discuss-session:"`
  - `tests/seams-record-scenarios.sh:821` — `assert_eq "$(grep -c '^  seams record ' <<<"$out")" 2`
  - `tests/seams-record-scenarios.sh:822` — `grep -Fxq "  seams record $rel --outcome verified --source verifier-session:<verifier-session-id>`
  - `tests/seams-record-scenarios.sh:824` — `grep -Fxq "  seams record $rel --outcome superseded --source agent-session:<coordinator-session-id>`
  - `tests/seams-record-scenarios.sh:1216` — `assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source agent-session:"`
- `tests/seams-route-scenarios.sh` — **yes**:
  - `tests/seams-route-scenarios.sh:435` — `# No agent goodwill required: `seams record` (which the state machine forces`
  - `tests/seams-route-scenarios.sh:452` — `# A plain `seams record` (scope recording) must sweep the store.`
  - `tests/seams-route-scenarios.sh:456` — `[[ -f "$uf" ]] || fail "seams record must auto-collect session usage"`
  - `tests/seams-route-scenarios.sh:469` — `echo "ok: usage collection auto-triggers on seams record and seams route"`
- `tests/seams-skill-scenarios.sh` — **yes**:
  - `tests/seams-skill-scenarios.sh:100` — `grep -q 'seams record' "$repo/.pi/agents/coordinator.md"`
- `tests/seams-slot-scenarios.sh` — **yes**:
  - `tests/seams-slot-scenarios.sh:738` — `assert_eq "$(grep -c '^  seams record' <<<"$state")" 1`
  - `tests/seams-slot-scenarios.sh:759` — `cmd="$(grep '^  seams record' <<<"$state" | sed`
  - `tests/seams-slot-scenarios.sh:835` — `scenario_evidence_snapshot_pinning_and_cmd_record_guard() {`
  - `tests/seams-slot-scenarios.sh:888` — `# Invoked indirectly by cmd_record.`
  - `tests/seams-slot-scenarios.sh:895` — `cmd_record "$rel" --outcome committed --slot c1 --source "commit:$c1" --evidence "$run_id"`
  - `tests/seams-slot-scenarios.sh:896` — `) >/dev/null || fail "full cmd_record snapshot guard wiring"`
  - `tests/seams-slot-scenarios.sh:902` — `echo "ok: immutable evidence pinning and full cmd_record slot_ev_done guard wiring"`
  - `tests/seams-slot-scenarios.sh:915` — `assert_eq "$(grep -c 'seams record .* --slot ' <<<"$state")" 1`
  - `tests/seams-slot-scenarios.sh:1171` — `scenario_evidence_snapshot_pinning_and_cmd_record_guard`
- `tests/seams-template-guard-scenarios.sh` — **no**; none found (searched: `seams record|cmd_record`).

Completeness: searched every `tests/*.sh` with the patterns `seams record` and `cmd_record` using `grep -nE`.

## 3. Largest and smallest

- Largest: `tests/seams-record-scenarios.sh:1305` — 1305 lines.
- Smallest: `tests/run-all-scenarios.sh:38` — 38 lines.

Completeness: compared the `wc -l tests/*.sh` line counts for all ten scenario scripts.
