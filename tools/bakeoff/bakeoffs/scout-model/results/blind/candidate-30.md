## 1. Ledger-path helpers

- `bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `.seams/<ISSUE>/records/ledger.jsonl`.
- `bin/seams.sh:3185` — `routes_ledger()` resolves `artifact_dir` and prints `.seams/<ISSUE>/records/routes.jsonl`.
- `bin/seams.sh:3412` — `usage_ledger()` resolves `artifact_dir` and prints `.seams/<ISSUE>/records/usage.jsonl`.

Completeness: searched `^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*_ledger[[:space:]]*\(\)` and checked each definition for `artifact_dir` plus a `records/*.jsonl` path.

## 2. `load_ledger()` counterexample

- No — `bin/seams.sh:1150` defines a multi-line loader; it does not resolve `artifact_dir` or print a `records/*.jsonl` path, and instead calls `records_ledger` at `bin/seams.sh:1154`.

Completeness: searched all `*_ledger()` definitions with `^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*_ledger[[:space:]]*\(\)` and inspected the `load_ledger()` definition separately.

## 3. JSONL paths outside `records/`

- `commands.jsonl` — `bin/seams.sh:248` sets `LOG_FILE` to `$root/.seams/commands.jsonl`.
- `ask.jsonl` — `bin/seams.sh:3644` sets `logfile` to `$root/.seams/ask.jsonl`.

Completeness: searched `jsonl|\.jsonl` throughout `bin/seams.sh`, then checked each path assignment and write site against the three ledger helpers above.
