# Question 1: `usage_ledger()` definition and call sites

**Definition:**
- bin/seams.sh:3412 — usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }

**Call sites:**
- bin/seams.sh:3434 — lf="$(usage_ledger "$root")"
- bin/seams.sh:3538 — lf="$(usage_ledger "$root")"
- bin/seams.sh:3578 — local uf; uf="$(usage_ledger "$root")"

Searched: `grep -n "usage_ledger" bin/seams.sh` to locate all occurrences. Definition identified by function declaration syntax.

# Question 2: `validate_record_artifact()` definition and call sites

**Definition:**
- bin/seams.sh:1785 — validate_record_artifact() {

**Call sites:**
- bin/seams.sh:2206 — validate_record_artifact "$file"
- bin/seams.sh:2700 — validate_record_artifact "$tmp"

Searched: `grep -n "validate_record_artifact" bin/seams.sh` to locate all occurrences. Definition identified by function declaration syntax.

# Question 3: Enclosing functions for each `validate_record_artifact()` call site

- bin/seams.sh:2206 — enclosing function: cmd_record()
- bin/seams.sh:2700 — enclosing function: cmd_author()

Identified by scanning backwards from each call site to the preceding function definition with pattern `^[a-zA-Z_][a-zA-Z0-9_]*\(\)`.
