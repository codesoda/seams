## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/usage.jsonl`.

Completeness: searched `bin/seams.sh` for one-line `*_ledger()` definitions and `records/*.jsonl` path prints.

## 2. `load_ledger()` counterexample

- No — `bin/seams.sh:1150` defines `load_ledger()` as a multi-line loader; it assigns `lf` from `records_ledger` at `bin/seams.sh:1154` and reads the ledger instead of resolving and printing a path.

Completeness: searched `bin/seams.sh` for `*_ledger()` definitions and inspected the `load_ledger()` definition and its ledger-path operation.

## 3. JSONL paths outside `records/`

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to `$root/.seams/commands.jsonl` (unless `SEAMS_CMD_LOG` overrides it).
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to `$root/.seams/ask.jsonl` (unless `SEAMS_ASK_LOG` overrides it).

Completeness: searched `bin/seams.sh` for `jsonl`, `.jsonl`, `LOG_FILE`, and `ASK_LOG`, then checked each path-setting assignment and append site.
