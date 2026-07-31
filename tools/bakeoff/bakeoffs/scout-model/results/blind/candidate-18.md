## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/usage.jsonl`.

Complete: searched `^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*_ledger[[:space:]]*()[[:space:]]*\{` in `bin/seams.sh` and checked each definition's `records/*.jsonl` path.

## 2. `load_ledger()` counterexample

- No. `bin/seams.sh:1150` defines `load_ledger()` as a multi-line loader; it obtains its path by calling `records_ledger` at `bin/seams.sh:1154`, rather than being a one-line `*_ledger()` path helper.

Complete: searched `load_ledger` and inspected its definition and path assignment in `bin/seams.sh`.

## 3. JSONL files outside `records/`

- `commands.jsonl` — path set at `bin/seams.sh:248` as `LOG_FILE="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}"`.
- `ask.jsonl` — path set at `bin/seams.sh:3644` as `logfile="${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}"`.

Complete: searched all `.jsonl` and `records/` occurrences in `bin/seams.sh`, then identified the paths used for writes outside `records/`.
