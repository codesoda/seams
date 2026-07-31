## 1. `usage_ledger()` definition and call sites

**Definition**
- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites**
- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"` in `usage_collect()`.
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"` in `cmd_usage()`.
- `bin/seams.sh:3578` — `local uf; uf="$(usage_ledger "$root")"` in `print_seam_sessions()`.

Completeness: searched `bin/seams.sh` with `grep -n -E 'usage_ledger|validate_record_artifact'`.

## 2. `validate_record_artifact()` definition and call sites

**Definition**
- `bin/seams.sh:1785` — `validate_record_artifact() {`.

**Call sites**
- `bin/seams.sh:2206` — `validate_record_artifact "$file"`.
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`.

Completeness: searched `bin/seams.sh` with `grep -n -E 'usage_ledger|validate_record_artifact'`.

## 3. Enclosing function for each `validate_record_artifact()` call site

- `bin/seams.sh:2206` — called from `cmd_record()`.
- `bin/seams.sh:2700` — called from `cmd_author()`.

Completeness: matched the two `validate_record_artifact` call-site lines from `grep -n -E 'usage_ledger|validate_record_artifact'` to the enclosing function definitions in `bin/seams.sh`.
