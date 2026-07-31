## 1. `usage_ledger()` definition and call sites

**Definition**

- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites**

- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"` in `usage_collect()`.
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"` in the usage-record command handler.
- `bin/seams.sh:3578` — `local uf; uf="$(usage_ledger "$root")"` in `print_seam_sessions()`.

Completeness: searched `bin/seams.sh` for `usage_ledger` with line-numbered ripgrep (`rg -n -C 2 'usage_ledger|validate_record_artifact' bin/seams.sh`).

## 2. `validate_record_artifact()` definition and call sites

**Definition**

- `bin/seams.sh:1785` — `validate_record_artifact() {`.

**Call sites**

- `bin/seams.sh:2206` — `validate_record_artifact "$file"`.
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`.

Completeness: searched `bin/seams.sh` for `validate_record_artifact` with line-numbered ripgrep (`rg -n -C 2 'usage_ledger|validate_record_artifact' bin/seams.sh`).

## 3. Enclosing functions for `validate_record_artifact()` call sites

- `bin/seams.sh:2206` — called from `cmd_record()`.
- `bin/seams.sh:2700` — called from `cmd_author()`.

Completeness: matched both `validate_record_artifact` call lines from the line-numbered search against the enclosing function declarations in `bin/seams.sh`.
