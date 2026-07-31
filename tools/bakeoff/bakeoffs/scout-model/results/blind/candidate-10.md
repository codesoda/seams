# Question 1: `usage_ledger()` definition and call sites

**Definition:**
- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites:**
- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"` (in `usage_collect()`)
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"` (in `cmd_usage()`)
- `bin/seams.sh:3578` — `local uf; uf="$(usage_ledger "$root")"` (in `print_seam_sessions()`)

Completeness: searched `grep -n "usage_ledger" bin/seams.sh`; all occurrences found.

---

# Question 2: `validate_record_artifact()` definition and call sites

**Definition:**
- `bin/seams.sh:1785` — `validate_record_artifact() {`

**Call sites:**
- `bin/seams.sh:2206` — `validate_record_artifact "$file"` (in `cmd_record()`)
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"` (in `cmd_author()`)

Completeness: searched `grep -n "validate_record_artifact" bin/seams.sh`; all occurrences found.

---

# Question 3: Enclosing function for each `validate_record_artifact()` call site

- `bin/seams.sh:2206` → enclosed by `cmd_record()` (defined at line 2164)
- `bin/seams.sh:2700` → enclosed by `cmd_author()` (defined at line 2545)

Completeness: determined by mapping call site line numbers to function definition ranges from `grep -n "^[a-z_]*() {" bin/seams.sh`.
