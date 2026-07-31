## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/usage.jsonl`.

Completeness: searched one-line `*_ledger() {` definitions and `.jsonl` references in `bin/seams.sh`.

## 2. Counterexample: `load_ledger()`

- No — `bin/seams.sh:1150` defines `load_ledger()` as a multiline function that reads the path returned by `records_ledger` into `lf` and loads its contents; it does not resolve `artifact_dir` and print a `records/*.jsonl` path.

Completeness: searched the `load_ledger` definition and all one-line `*_ledger() {` definitions in `bin/seams.sh`.

## 3. JSONL files outside `records/`

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to `${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}`.
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to `${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}`.

Completeness: searched every `.jsonl` reference in `bin/seams.sh` and excluded paths produced by the ledger-path helpers above.
