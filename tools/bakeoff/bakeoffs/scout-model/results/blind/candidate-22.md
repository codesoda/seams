## Question 1: Ledger-path helpers

bin/seams.sh:1112 — `records_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/ledger.jsonl' "$d"; return 0; }` → records/ledger.jsonl

bin/seams.sh:3185 — `routes_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/routes.jsonl' "$d"; return 0; }` → records/routes.jsonl

bin/seams.sh:3412 — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }` → records/usage.jsonl

Completeness: grep searched for `_ledger()` definitions; all three one-liners matching the pattern (resolve artifact_dir, print records/*.jsonl) found.

## Question 2: Counterexample check

bin/seams.sh:1150 — `load_ledger()` is NOT an instance of the pattern; it is a multi-line function that loads the ledger into a variable (LEDGER_TSV) rather than printing a path.

## Question 3: JSONL files outside records/

bin/seams.sh:248 — `LOG_FILE="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}"` → commands.jsonl

bin/seams.sh:3644 — `logfile="${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}"` → ask.jsonl

Completeness: grep searched for jsonl path assignments and appends (>>, yq >> $lf patterns); all jsonl files written outside records/ directory identified (commands.jsonl and ask.jsonl both in .seams/ root, not in records/ subdirs).
