## 1.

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

Completeness: listed all paths matching `tests/*.sh`.

## 2.

- `tests/run-all-scenarios.sh` — no; no match for `seams record` or `cmd_record`.
- `tests/seams-author-scenarios.sh` — no; no match for `seams record` or `cmd_record`.
- `tests/seams-e2e-scenarios.sh` — yes: `tests/seams-e2e-scenarios.sh:224` — `if grep -Fq 'seams record <report>' <<<"$ext_out"; then fail "extended-run hint still hard-codes the report target" "$ext_out"; fi`
- `tests/seams-entry-scenarios.sh` — no; no match for `seams record` or `cmd_record`.
- `tests/seams-install-scenarios.sh` — no; no match for `seams record` or `cmd_record`.
- `tests/seams-record-scenarios.sh` — yes: `tests/seams-record-scenarios.sh:5` — `# \`seams record\` + the append-only records ledger. Each scenario uses its own`
- `tests/seams-route-scenarios.sh` — yes: `tests/seams-route-scenarios.sh:435` — `# No agent goodwill required: \`seams record\` (which the state machine forces`
- `tests/seams-skill-scenarios.sh` — yes: `tests/seams-skill-scenarios.sh:100` — `grep -q 'seams record' "$repo/.pi/agents/coordinator.md" || fail "durable record routing missing from baked coordinator"`
- `tests/seams-slot-scenarios.sh` — yes: `tests/seams-slot-scenarios.sh:835` — `scenario_evidence_snapshot_pinning_and_cmd_record_guard() {`
- `tests/seams-template-guard-scenarios.sh` — no; no match for `seams record` or `cmd_record`.

Completeness: searched every listed script with `grep -nE 'seams record|cmd_record' tests/*.sh`; the five no entries had zero matches.

## 3.

- Largest: `tests/seams-record-scenarios.sh` — 1305 lines.
- Smallest: `tests/run-all-scenarios.sh` — 38 lines.

Completeness: compared `wc -l tests/*.sh` for every scenario script listed in section 1.
