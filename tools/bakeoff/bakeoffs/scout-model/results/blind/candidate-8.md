## 1. `usage_ledger()` definition and call sites

**Definition**
- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites**
- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"`
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"`
- `bin/seams.sh:3578` — `local uf; uf="$(usage_ledger "$root")"`

Complete: searched `bin/seams.sh` with `grep -nE 'usage_ledger|validate_record_artifact'`.

## 2. `validate_record_artifact()` definition and call sites

**Definition**
- `bin/seams.sh:1785` — `validate_record_artifact() {`

**Call sites**
- `bin/seams.sh:2206` — `validate_record_artifact "$file"`
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`

Complete: searched `bin/seams.sh` with `grep -nE 'usage_ledger|validate_record_artifact'`.

## 3. Enclosing function for each `validate_record_artifact()` call site

- `bin/seams.sh:2206` — `validate_record_artifact "$file"`; enclosing function: `cmd_record()` (defined at `bin/seams.sh:2164`).
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`; enclosing function: `cmd_author()` (defined at `bin/seams.sh:2545`).

Complete: searched `bin/seams.sh` with `grep -nE 'usage_ledger|validate_record_artifact'` for calls, then inspected surrounding function definitions with `grep -nE '^[[:alnum:]_]+\(\)[[:space:]]*\{|^function[[:space:]]+[[:alnum:]_]+'`.
