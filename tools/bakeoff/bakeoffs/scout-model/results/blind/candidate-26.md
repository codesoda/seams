## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `records/ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `records/routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `records/usage.jsonl`.

Completeness: searched one-line `_ledger()` definitions and matched `artifact_dir`, `printf`, `records/`, and `.jsonl` in `bin/seams.sh`.

## 2. `load_ledger()` counterexample

- No — `bin/seams.sh:1150` — `load_ledger()` is a multiline function that assigns `lf` from `records_ledger` and does not itself resolve `artifact_dir` or print a `records/*.jsonl` path.

Completeness: searched all `_ledger()` definitions and inspected the `load_ledger()` definition for the required one-line helper operations.

## 3. JSONL files outside `records/`

- `bin/seams.sh:248` — `LOG_FILE` is set to `${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}`; this writes `commands.jsonl` outside `records/`.
- `bin/seams.sh:3644` — `logfile` is set to `${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}`; this writes `ask.jsonl` outside `records/`.

Completeness: searched every `jsonl` occurrence in `bin/seams.sh`, then checked path assignments and write redirections for files outside `records/`.
