# Question 1: Ledger-path pattern helpers

bin/seams.sh:1112 — records_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/ledger.jsonl' "$d"; return 0; } → records/ledger.jsonl
bin/seams.sh:3185 — routes_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/routes.jsonl' "$d"; return 0; } → records/routes.jsonl
bin/seams.sh:3412 — usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; } → records/usage.jsonl

Completeness: Searched grep -n "_ledger()" bin/seams.sh and verified all matches against the pattern definition.

# Question 2: Counterexample check — load_ledger()

No. bin/seams.sh:1150 load_ledger() is a multi-line function that *calls* records_ledger() rather than implementing the pattern itself — it does not directly resolve artifact_dir and print a records/*.jsonl path.

Completeness: Examined full definition at line 1150.

# Question 3: JSONL files outside records/

bin/seams.sh:248 — LOG_FILE="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}" [written at line 266: yq ... >> "$LOG_FILE"]
bin/seams.sh:3644 — logfile="${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}" [written at line 3652: yq ... >> "$logfile"]

Completeness: Searched grep -n '\.jsonl' bin/seams.sh to locate all jsonl references; verified write operations (>> operator) for each variable assignment outside records/ directory.
