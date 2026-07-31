## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `records/ledger.jsonl`; maps to `ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `records/routes.jsonl`; maps to `routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `records/usage.jsonl`; maps to `usage.jsonl`.

Completeness: searched `bin/seams.sh` for one-line `*_ledger()` definitions and for `records/*.jsonl` path expressions.

## 2. `load_ledger()` counterexample

No. `bin/seams.sh:1150` defines `load_ledger()` as a multi-line cache-loading function; it does not itself resolve `artifact_dir` and print a `records/*.jsonl` path.

Completeness: searched the `*_ledger()` definitions and the `load_ledger()` definition for the required one-line path-producing form.

## 3. JSONL files outside `records/`

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to the default path `$root/.seams/commands.jsonl`.
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to the default path `$root/.seams/ask.jsonl`.

Completeness: searched all `.jsonl` path assignments and append sites in `bin/seams.sh`, excluding paths returned by ledger helpers and read-only session-file scans.
