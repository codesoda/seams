## 1. `usage_ledger()`

**Definition**

- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites**

- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"`
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"`
- `bin/seams.sh:3578` — `uf="$(usage_ledger "$root")"`

Completeness: searched `bin/seams.sh` with `grep -nE '(^|[[:space:]])(usage_ledger|validate_record_artifact)[[:space:]]*\\('` and the function-definition pattern `^[[:space:]]*(usage_ledger|validate_record_artifact)[[:space:]]*\\(\\)`.

## 2. `validate_record_artifact()`

**Definition**

- `bin/seams.sh:1785` — `validate_record_artifact() {`

**Call sites**

- `bin/seams.sh:2206` — `validate_record_artifact "$file"`
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`

Completeness: searched `bin/seams.sh` with `grep -nE '(^|[[:space:]])(usage_ledger|validate_record_artifact)[[:space:]]*\\('` and the function-definition pattern `^[[:space:]]*(usage_ledger|validate_record_artifact)[[:space:]]*\\(\\)`.

## 3. Enclosing functions for `validate_record_artifact()` call sites

- `bin/seams.sh:2206` — called from `cmd_record()`, defined at `bin/seams.sh:2164`.
- `bin/seams.sh:2700` — called from `cmd_author()`, defined at `bin/seams.sh:2545`.

Completeness: searched all `validate_record_artifact` matches with `grep -n -C 2 -E 'usage_ledger|validate_record_artifact' bin/seams.sh` and identified the enclosing function definitions with `grep -nE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\\(\\)[[:space:]]*\\{' bin/seams.sh`.
