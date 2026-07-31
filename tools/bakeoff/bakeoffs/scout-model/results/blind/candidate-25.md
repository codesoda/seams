# Question 1: Ledger-path helpers

records_ledger — bin/seams.sh:1112
routes_ledger — bin/seams.sh:3185
usage_ledger — bin/seams.sh:3412

Completeness: searched for one-line functions matching `^[a-z_]*_ledger\(\)` that follow the pattern `local d; d="$(artifact_dir "$1")"; ... printf '%s/records/...jsonl'`.

## Mappings

- records_ledger — records/ledger.jsonl
- routes_ledger — records/routes.jsonl
- usage_ledger — records/usage.jsonl

# Question 2: Is load_ledger() an instance of the ledger-path pattern?

No. load_ledger (bin/seams.sh:1150) is a multi-line function that loads a ledger into LEDGER_TSV rather than a one-line helper that returns a path.

# Question 3: jsonl files outside records/ written by bin/seams.sh

commands.jsonl — bin/seams.sh:266 (path set 248: $root/.seams/commands.jsonl)
ask.jsonl — bin/seams.sh:3651 (path set 3644: $root/.seams/ask.jsonl)

Completeness: searched for all .jsonl pathname assignments and write operations (>> operators) throughout bin/seams.sh; verified each outside the records/ directory tree.
