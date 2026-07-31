## 1. `usage_ledger()`

- Definition: `bin/seams.sh:3412 — usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`
- Call site: `bin/seams.sh:3434 — lf="$(usage_ledger "$root")"` (in `usage_collect()`)
- Call site: `bin/seams.sh:3538 — lf="$(usage_ledger "$root")"` (in `cmd_usage()`)
- Call site: `bin/seams.sh:3578 — local uf; uf="$(usage_ledger "$root")"` (in `print_seam_sessions()`)

Completeness: searched `grep -nE 'usage_ledger|validate_record_artifact' bin/seams.sh` for every occurrence.

## 2. `validate_record_artifact()`

- Definition: `bin/seams.sh:1785 — validate_record_artifact() {`
- Call site: `bin/seams.sh:2206 — validate_record_artifact "$file"`
- Call site: `bin/seams.sh:2700 — validate_record_artifact "$tmp"`

Completeness: searched `grep -nE 'usage_ledger|validate_record_artifact' bin/seams.sh` for every occurrence.

## 3. Enclosing functions for `validate_record_artifact()` call sites

- `bin/seams.sh:2206 — validate_record_artifact "$file"` — enclosing function: `cmd_record()`
- `bin/seams.sh:2700 — validate_record_artifact "$tmp"` — enclosing function: `cmd_author()`

Completeness: searched the function declarations surrounding each `validate_record_artifact` call found by `grep -nE 'usage_ledger|validate_record_artifact' bin/seams.sh`.
