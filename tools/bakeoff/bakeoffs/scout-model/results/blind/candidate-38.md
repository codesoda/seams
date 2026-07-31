## 1. Scenario scripts

- `tests/run-all-scenarios.sh`
- `tests/seams-author-scenarios.sh`
- `tests/seams-e2e-scenarios.sh`
- `tests/seams-entry-scenarios.sh`
- `tests/seams-install-scenarios.sh`
- `tests/seams-record-scenarios.sh`
- `tests/seams-route-scenarios.sh`
- `tests/seams-skill-scenarios.sh`
- `tests/seams-slot-scenarios.sh`
- `tests/seams-template-guard-scenarios.sh`

Completeness: searched with `find tests -maxdepth 1 -type f -name '*.sh' -print | sort`.

## 2. `seams record` coverage

- **No** — `tests/run-all-scenarios.sh`; none found (searched: `seams record|cmd_record`).
- **No** — `tests/seams-author-scenarios.sh`; none found (searched: `seams record|cmd_record`).
- **Yes** — `tests/seams-e2e-scenarios.sh`
  - `tests/seams-e2e-scenarios.sh:224` — `if grep -Fq 'seams record <report>' <<<"$ext_out"; then fail "extended-run hint still hard-codes the report target" "$ext_out"; fi`
- **No** — `tests/seams-entry-scenarios.sh`; none found (searched: `seams record|cmd_record`).
- **No** — `tests/seams-install-scenarios.sh`; none found (searched: `seams record|cmd_record`).
- **Yes** — `tests/seams-record-scenarios.sh`
  - `tests/seams-record-scenarios.sh:5` — `# \`seams record\` + the append-only records ledger. Each scenario uses its own`
  - `tests/seams-record-scenarios.sh:35` — `# record_verified: run \`seams record\` with PR verification ON and the gh stub`
  - `tests/seams-record-scenarios.sh:262` — `# \`seams record --show\` — evidence audit: outcomes mapped to sources, digest`
  - `tests/seams-record-scenarios.sh:487` — `assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source agent-session:" "state legal approve command"`
  - `tests/seams-record-scenarios.sh:567` — `assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source discuss-session:" "rejection prints legal commands"`
  - `tests/seams-record-scenarios.sh:821` — `assert_eq "$(grep -c '^  seams record ' <<<"$out")" 2 "blocked stage exact legal record count"`
  - `tests/seams-record-scenarios.sh:822` — `grep -Fxq "  seams record $rel --outcome verified --source verifier-session:<verifier-session-id> --evidence <seams-verify-run-id>" <<<"$out" \\`
  - `tests/seams-record-scenarios.sh:824` — `grep -Fxq "  seams record $rel --outcome superseded --source agent-session:<coordinator-session-id>" <<<"$out" \\`
  - `tests/seams-record-scenarios.sh:1216` — `assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source agent-session:" "plan_draft still lists review submission records"`
- **Yes** — `tests/seams-route-scenarios.sh`
  - `tests/seams-route-scenarios.sh:435` — `# No agent goodwill required: \`seams record\` (which the state machine forces`
  - `tests/seams-route-scenarios.sh:452` — `# A plain \`seams record\` (scope recording) must sweep the store.`
  - `tests/seams-route-scenarios.sh:456` — `[[ -f "$uf" ]] || fail "seams record must auto-collect session usage"`
  - `tests/seams-route-scenarios.sh:469` — `echo "ok: usage collection auto-triggers on seams record and seams route"`
- **Yes** — `tests/seams-skill-scenarios.sh`
  - `tests/seams-skill-scenarios.sh:100` — `grep -q 'seams record' "$repo/.pi/agents/coordinator.md" || fail "durable record routing missing from baked coordinator"`
- **Yes** — `tests/seams-slot-scenarios.sh`
  - `tests/seams-slot-scenarios.sh:738` — `assert_eq "$(grep -c '^  seams record' <<<"$state")" 1 "blocked state one command"`
  - `tests/seams-slot-scenarios.sh:759` — `cmd="$(grep '^  seams record' <<<"$state" | sed 's/^  //; s/<coordinator-session-id>/slot-test-coordinator/')"`
  - `tests/seams-slot-scenarios.sh:835` — `scenario_evidence_snapshot_pinning_and_cmd_record_guard() {`
  - `tests/seams-slot-scenarios.sh:888` — `# Invoked indirectly by cmd_record.`
  - `tests/seams-slot-scenarios.sh:895` — `cmd_record "$rel" --outcome committed --slot c1 --source "commit:$c1" --evidence "$run_id"`
  - `tests/seams-slot-scenarios.sh:896` — `) >/dev/null || fail "full cmd_record snapshot guard wiring"`
  - `tests/seams-slot-scenarios.sh:902` — `echo "ok: immutable evidence pinning and full cmd_record slot_ev_done guard wiring"`
  - `tests/seams-slot-scenarios.sh:915` — `assert_eq "$(grep -c 'seams record .* --slot ' <<<"$state")" 1 "one slot legal record"`
  - `tests/seams-slot-scenarios.sh:1171` — `scenario_evidence_snapshot_pinning_and_cmd_record_guard`
- **No** — `tests/seams-template-guard-scenarios.sh`; none found (searched: `seams record|cmd_record`).

Completeness: searched every `tests/*.sh` with `grep -nE 'seams record|cmd_record' tests/*.sh`.

## 3. Largest and smallest scenarios

- Largest: `tests/seams-record-scenarios.sh` — 1305 lines.
- Smallest: `tests/run-all-scenarios.sh` — 38 lines.

Completeness: compared `wc -l tests/*.sh` output sorted numerically by line count.
