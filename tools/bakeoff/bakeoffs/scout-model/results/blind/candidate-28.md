# Scout Report: bin/seams.sh Pattern Analysis

## Question 1: Ledger-path helper functions

bin/seams.sh:1112 — `records_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/ledger.jsonl' "$d"; return 0; }`
bin/seams.sh:3185 — `routes_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/routes.jsonl' "$d"; return 0; }`
bin/seams.sh:3412 — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

Completeness: Found all one-line functions named `*_ledger()` matching the pattern via `grep -n "^[a-z_]*_ledger()" bin/seams.sh`.

## Question 2: Is load_ledger() an instance of this pattern?

No. The definition at bin/seams.sh:1150 is a multi-line function (lines 1150–1160) with conditional caching logic and yq processing, not a simple one-liner that directly prints a records/*.jsonl path. It calls `records_ledger()` internally but adds state management and data transformation, so it does not follow the pattern.

Completeness: Examined the full definition of `load_ledger()` from line 1150 onward.

## Question 3: jsonl files written outside records/

bin/seams.sh:248 — `LOG_FILE="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}"` (written via `>> "$LOG_FILE"` at line 263)
bin/seams.sh:3644 — `logfile="${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}"` (written via `>> "$logfile"` at line 3651)

Completeness: Searched all jsonl file references in bin/seams.sh via `grep -n 'jsonl' bin/seams.sh` and traced each assignment to verify which paths live outside records/.
