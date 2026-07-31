## 1

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `records/ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `records/routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `records/usage.jsonl`.

Completeness: searched `^[[:space:]]*[[:alnum:]_]+_ledger[[:space:]]*\(\)` definitions and the `artifact_dir`, `records/`, and `.jsonl` patterns in `bin/seams.sh`.

## 2

- No. `bin/seams.sh:1150` — `load_ledger()` is a multiline loader that calls `records_ledger` and reads the resulting file; it does not itself resolve `artifact_dir` and print a `records/*.jsonl` path.

Completeness: searched all `_ledger()` definitions with `^[[:space:]]*[[:alnum:]_]+_ledger[[:space:]]*\(\)` and inspected the `load_ledger()` definition.

## 3

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to `${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}`.
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to `${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}`.

Completeness: searched `bin/seams.sh` for `.jsonl` path assignments and all append/write sites using `grep -nE '(>>|>|tee|LOG_FILE|ASK_LOG|jsonl)'`.
