## 1. `usage_ledger()`

**Definition**

- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites**

- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"` in `usage_collect()`.
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"` in `cmd_usage()`.
- `bin/seams.sh:3578` — `local uf; uf="$(usage_ledger "$root")"` in `print_seam_sessions()`.

Completeness: searched `bin/seams.sh` for the exact pattern `usage_ledger` with `rg -n`.

## 2. `validate_record_artifact()`

**Definition**

- `bin/seams.sh:1785` — `validate_record_artifact() {`

**Call sites**

- `bin/seams.sh:2206` — `validate_record_artifact "$file"`.
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`.

Completeness: searched `bin/seams.sh` for the exact pattern `validate_record_artifact` with `rg -n`.

## 3. Enclosing functions for `validate_record_artifact` call sites

- `bin/seams.sh:2206` — `validate_record_artifact "$file"`; enclosing function: `cmd_record()`.
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`; enclosing function: `cmd_author()`.

Completeness: searched `bin/seams.sh` for `validate_record_artifact` with `rg -n -C 2`, then traced each call upward to its enclosing function definition.
