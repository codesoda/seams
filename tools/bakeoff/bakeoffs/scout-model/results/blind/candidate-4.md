# Callsite Trace Results

## Question 1: usage_ledger() definition and call sites

**Definition:**
- bin/seams.sh:3412 — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites:**
- bin/seams.sh:3434 — `lf="$(usage_ledger "$root")"`
- bin/seams.sh:3538 — `lf="$(usage_ledger "$root")"`
- bin/seams.sh:3578 — `local uf; uf="$(usage_ledger "$root")"`

Searched: `grep -n "usage_ledger" bin/seams.sh` to identify all occurrences; definition distinguished by `usage_ledger()` function declaration pattern.

## Question 2: validate_record_artifact() definition and call sites

**Definition:**
- bin/seams.sh:1785 — `validate_record_artifact() {`

**Call sites:**
- bin/seams.sh:2206 — `validate_record_artifact "$file"`
- bin/seams.sh:2700 — `validate_record_artifact "$tmp"`

Searched: `grep -n "validate_record_artifact" bin/seams.sh` to identify all occurrences; definition distinguished by function declaration pattern.

## Question 3: Enclosing functions for validate_record_artifact call sites

- bin/seams.sh:2206 in `cmd_record()`
- bin/seams.sh:2700 in `cmd_author()`

Searched: identified function definitions using `grep -n "^[a-z_][a-z0-9_]*() {" bin/seams.sh` and matched call sites to the last function definition before each call site line number.
