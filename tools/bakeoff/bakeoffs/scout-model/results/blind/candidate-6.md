## 1. `usage_ledger()`

**Definition**

- `bin/seams.sh:3412` — `usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }`

**Call sites**

- `bin/seams.sh:3434` — `lf="$(usage_ledger "$root")"`
- `bin/seams.sh:3538` — `lf="$(usage_ledger "$root")"`
- `bin/seams.sh:3578` — `local uf; uf="$(usage_ledger "$root")"`

Completeness: searched `grep -nE '(^|[^[:alnum:]_])usage_ledger([^[:alnum:]_]|$)' bin/seams.sh`.

## 2. `validate_record_artifact()`

**Definition**

- `bin/seams.sh:1785` — `validate_record_artifact() {`

**Call sites**

- `bin/seams.sh:2206` — `validate_record_artifact "$file"`
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`

Completeness: searched `grep -nE '(^|[^[:alnum:]_])validate_record_artifact([^[:alnum:]_]|$)' bin/seams.sh`.

## 3. Enclosing functions for `validate_record_artifact()` call sites

- `bin/seams.sh:2206` — `validate_record_artifact "$file"`; enclosing function is `cmd_record()` (defined at `bin/seams.sh:2164`).
- `bin/seams.sh:2700` — `validate_record_artifact "$tmp"`; enclosing function is `cmd_author()` (defined at `bin/seams.sh:2545`).

Completeness: searched the `validate_record_artifact` matches with `grep -nE '(^|[^[:alnum:]_])validate_record_artifact([^[:alnum:]_]|$)' bin/seams.sh` and enclosing function definitions with `grep -nE '^[[:alnum:]_][[:alnum:]_]*\(\)[[:space:]]*\{' bin/seams.sh`.
