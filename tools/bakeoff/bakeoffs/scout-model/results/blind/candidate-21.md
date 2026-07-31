## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `%s/records/ledger.jsonl`; maps to `ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `%s/records/routes.jsonl`; maps to `routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `%s/records/usage.jsonl`; maps to `usage.jsonl`.

Completeness: complete (searched one-line `*_ledger()` definitions and `records/*.jsonl` path literals in `bin/seams.sh`).

## 2. `load_ledger()` counterexample

- No. `bin/seams.sh:1150` — `load_ledger()` is a multiline loader that assigns `lf` from `records_ledger` and reads the file; it is not a one-line `*_ledger()` path-resolving helper.

Completeness: complete (searched `load_ledger`, `*_ledger()` definitions, and `artifact_dir` references in `bin/seams.sh`).

## 3. JSONL files outside `records/`

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to `${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}`.
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to `${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}`.

Completeness: complete (searched all `.jsonl` references and JSONL write redirections in `bin/seams.sh`, excluding paths produced by ledger-path helpers).
