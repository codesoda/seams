## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `.../records/ledger.jsonl`; maps to `ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `.../records/routes.jsonl`; maps to `routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `.../records/usage.jsonl`; maps to `usage.jsonl`.

Completeness: searched `^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*_ledger[[:space:]]*\(\)[[:space:]]*\{` and checked each definition for `artifact_dir`, `records/*.jsonl`, and path output.

## 2. `load_ledger()` counterexample

- **No** — `bin/seams.sh:1150` defines `load_ledger()` as a multi-line loader; it assigns `lf` from `records_ledger` and reads the file into `LEDGER_TSV`, rather than being a one-line helper that resolves `artifact_dir` and prints a `records/*.jsonl` path.

Completeness: searched the ledger-named function definitions and inspected the `load_ledger()` definition at `bin/seams.sh:1150`.

## 3. JSONL paths outside `records/`

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to `${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}`.
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to `${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}`.

Completeness: searched `bin/seams.sh` for `jsonl`, JSONL append redirections, and path assignments to `LOG_FILE` or `logfile`; excluded paths obtained from `records_ledger`, `routes_ledger`, and `usage_ledger`.
