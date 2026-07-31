# Question 1: usage_ledger() — definition and call sites

**Definition:**
bin/seams.sh:3412 — usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }

**Call sites:**
bin/seams.sh:3434 — lf="$(usage_ledger "$root")"
bin/seams.sh:3538 — lf="$(usage_ledger "$root")"
bin/seams.sh:3578 — local uf; uf="$(usage_ledger "$root")"

Searched: grep -n "usage_ledger" bin/seams.sh to locate definition (line 3412) and all call sites.

# Question 2: validate_record_artifact() — definition and call sites

**Definition:**
bin/seams.sh:1785 — validate_record_artifact() {

**Call sites:**
bin/seams.sh:2206 — validate_record_artifact "$file"
bin/seams.sh:2700 — validate_record_artifact "$tmp"

Searched: grep -n "validate_record_artifact" bin/seams.sh to locate definition (line 1785) and all call sites.

# Question 3: Enclosing function for each validate_record_artifact() call site

bin/seams.sh:2206 — enclosing function: cmd_record()
bin/seams.sh:2700 — enclosing function: cmd_author()

Searched: for each call site line, identified the most recent function declaration by searching backwards from that line number.
