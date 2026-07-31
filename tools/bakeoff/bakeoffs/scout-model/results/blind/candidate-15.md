## 1. `usage_ledger()` definition and call sites

**Definition**

- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites**

- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"` in `usage_collect()`.
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"` in `cmd_usage()`.
- `bin/seams.sh:3578` — `local uf; uf="$(usage_ledger "$root")"` in `print_seam_sessions()`.

Completeness: searched `bin/seams.sh` with `grep -n -E '^[[:space:]]*(usage_ledger|validate_record_artifact)[[:space:]]*\(\)|\b(usage_ledger|validate_record_artifact)\b'`.

## 2. `validate_record_artifact()` definition and call sites

**Definition**

- `bin/seams.sh:1785` — `validate_record_artifact() {`

**Call sites**

- `bin/seams.sh:2206` — `validate_record_artifact "$file"` in `cmd_record()`.
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"` in `cmd_author()`.

Completeness: searched `bin/seams.sh` with `grep -n -E '^[[:space:]]*(usage_ledger|validate_record_artifact)[[:space:]]*\(\)|\b(usage_ledger|validate_record_artifact)\b'`.

## 3. Enclosing functions for `validate_record_artifact()` call sites

- `bin/seams.sh:2206` — enclosing function: `cmd_record()`.
- `bin/seams.sh:2700` — enclosing function: `cmd_author()`.

Completeness: located each `validate_record_artifact` match from the targeted grep, then searched backward from each call with `sed` and function-definition grep to identify the nearest enclosing function declaration.
