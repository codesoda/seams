## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `<artifact_dir>/records/usage.jsonl`.

Completeness: searched `bin/seams.sh` for one-line `*_ledger()` definitions and for `artifact_dir`, `records/`, and `.jsonl` references.

## 2. `load_ledger()` counterexample

No — `bin/seams.sh:1150` defines `load_ledger()` as a multiline function; at `bin/seams.sh:1153` it assigns `lf` from `records_ledger` and does not itself resolve `artifact_dir` and print a `records/*.jsonl` path.

Completeness: searched for the `load_ledger()` definition and checked its body against the ledger-path pattern.

## 3. JSONL files outside `records/`

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to `$root/.seams/commands.jsonl` (or the `SEAMS_CMD_LOG` override).
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to `$root/.seams/ask.jsonl` (or the `SEAMS_ASK_LOG` override).

Completeness: searched all `.jsonl` references and JSONL write redirections in `bin/seams.sh`, excluding paths produced by the ledger helpers.
