#!/usr/bin/env bash
set -euo pipefail

# Hermetic coverage for commit-slot declaration, canonical table parsing, and
# the compatibility boundary for legacy artifacts.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-slot-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_file_absent() { [[ ! -e "$1" ]] || fail "$2: unexpected file $1"; }

make_repo() {
  local name="$1" repo
  repo="$TMP_ROOT/$name"
  mkdir -p "$repo/.seams/$name" "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS slot test"
  git -C "$repo" config user.email "seams-slot@example.test"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
TOML
  printf '%s' "$repo"
}

fm_block_test() { awk 'NR==1{next} /^---[[:space:]]*$/{exit} {print}' "$1"; }
run() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" "$@" 2>&1); }

approve_master_for_state() {
  local repo="$1" issue sha
  issue="$(basename "$repo")"
  cat >"$repo/docs/plans/master.md" <<MASTER
---
artifact: master_plan
issue: $issue
title: Scenario master
---
# Master plan
MASTER
  cat >>"$repo/.seams/seams.toml" <<'TOML'
plan = "docs/plans/master.md"
TOML
  git -C "$repo" add .seams/seams.toml docs/plans/master.md
  git -C "$repo" commit -qm seed
  run "$repo" record docs/plans/master.md --outcome approved --source agent-session:master-review >/dev/null
  run "$repo" record docs/plans/master.md --outcome approved --source discuss-session:master-human >/dev/null
  run "$repo" record docs/plans/master.md --outcome committing --source agent-session:master-github >/dev/null
  git -C "$repo" commit -qm 'publish master' --allow-empty
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  run "$repo" record docs/plans/master.md --outcome committed --source "commit:$sha" >/dev/null
  run "$repo" record docs/plans/master.md --outcome complete --source pr:1 >/dev/null
}
author() { local repo="$1" body="$2"; shift 2; (cd "$repo" && printf '%s\n' "$body" | "$SEAMS" "$@" 2>&1); }
matter_ok() { local repo="$1" file="$2" out; out="$(run "$repo" matter --check "$file")" || fail "matter --check should pass for $file" "$out"; assert_contains "$out" '  ok' "clean matter result"; }

write_plan() {
  local repo="$1" id="$2" slots_line="$3" body="$4" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-002-slot-plan.md"
  cat >"$file" <<PLAN
---
artifact: seam_plan
issue: $(basename "$repo")
seam_id: "$id"
title: "Slot plan $id"
tier: 1
checklist_ids: ["CH-002"]
requires_human_approval: false
seam_kind: implementation
$slots_line
---
$body
PLAN
  printf '%s' "$file"
}

write_report() {
  local repo="$1" id="$2" extra="$3" body="$4" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-002-slot-report.md"
  cat >"$file" <<REPORT
---
artifact: seam_report
issue: $(basename "$repo")
seam_id: "$id"
title: "Slot report $id"
tier: 1
checklist_ids: ["CH-002"]
seam_kind: research
$extra
---
$body
REPORT
  printf '%s' "$file"
}

assert_lint_and_record_reject() {
  local repo="$1" file="$2" finding="$3" out
  if out="$(run "$repo" matter --check "$file")"; then fail "matter --check should reject $file" "$out"; fi
  assert_contains "$out" "$finding" "matter finding"
  if out="$(run "$repo" record "$file" --outcome approved --source agent-session:slot-test)"; then fail "record should reject $file" "$out"; fi
  assert_contains "$out" "$finding" "record finding"
}

run_parser() {
  local fixture="$1" out="$2" rc
  if (
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    plan_slot_table "$fixture" >"$out"
  ); then rc=0; else rc=$?; fi
  printf '%s' "$rc"
}

scenario_authoring() {
  local repo body out file tag headings
  repo="$(make_repo slot-author)"
  body=$'# Plan\n\nBody.'
  out="$(author "$repo" "$body" plan --seam 1 --checklist CH-002 --slug slots --tier 1 --title Slots --commit-slots 3)" \
    || fail "3-slot authoring should pass" "$out"
  file="$repo/.seams/slot-author/0001-CH-002-slots-plan.md"
  [[ -f "$file" ]] || fail "authored plan missing"
  tag="$(fm_block_test "$file" | yq -p yaml -oy -r '.commit_slots | tag')"
  assert_eq "$tag" '!!int' "commit_slots YAML tag"
  assert_eq "$(grep -Ec '^\| c[123] \| TODO scope \| TODO files/symbols \| TODO verification command \|$' "$file")" 3 "three skeleton rows"
  assert_contains "$out" 'stage: plan_review' "author stage"
  matter_ok "$repo" ".seams/slot-author/0001-CH-002-slots-plan.md"

  body=$'# Plan\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | first | a | true |\n| c2 | second | b | true |\n| c3 | third | c | true |'
  out="$(author "$repo" "$body" plan --seam 1 --checklist CH-002 --slug slots --tier 1 --title Slots --commit-slots 3 --overwrite)" \
    || fail "matching explicit table should pass" "$out"
  headings="$(grep -Ec '^## Planned Commits[[:space:]]*$' "$file")"
  assert_eq "$headings" 1 "explicit table is not duplicated"

  repo="$(make_repo slot-author-mismatch)"
  body=$'# Plan\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | first | a | true |\n| c2 | second | b | true |'
  if out="$(author "$repo" "$body" plan --seam 2 --checklist CH-002 --slug mismatch --tier 1 --title Mismatch --commit-slots 3)"; then
    fail "mismatched authored table should fail" "$out"
  fi
  assert_contains "$out" 'Planned Commits table has 2 rows but commit_slots is 3' "author mismatch finding"
  assert_file_absent "$repo/.seams/slot-author-mismatch/0002-CH-002-mismatch-plan.md" "failed author is atomic"
  echo "ok: slot authoring composes typed field and skeleton, preserves explicit tables, rejects mismatch"
}

scenario_contract_pairs_and_field_types() {
  local repo file body
  body=$'# Plan\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | one | a | true |'
  repo="$(make_repo slot-one)"
  file="$(write_plan "$repo" 0001 'commit_slots: 1' "$body")"
  matter_ok "$repo" "${file#"$repo"/}"
  run "$repo" record "${file#"$repo"/}" --outcome approved --source agent-session:slot-review >/dev/null \
    || fail "record should accept a one-slot plan"

  repo="$(make_repo slot-pairs)"
  file="$(write_plan "$repo" 0001 'commit_slots: 2' '# Plan without a heading')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "commit_slots: 2 declared but the body has no '## Planned Commits' table"
  file="$(write_plan "$repo" 0002 '' "$body")"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" 'Planned Commits table present but front matter has no commit_slots field'
  file="$(write_plan "$repo" 0003 'commit_slots: 2' "$body")"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" 'Planned Commits table has 1 rows but commit_slots is 2'

  repo="$(make_repo slot-types)"
  file="$(write_plan "$repo" 0001 'commit_slots: "3"' "$body")"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "commit_slots must be an unquoted YAML integer >= 1 (got tag '!!str')"
  file="$(write_plan "$repo" 0002 'commit_slots:' "$body")"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "commit_slots must be an unquoted YAML integer >= 1 (got tag '!!null')"
  file="$(write_plan "$repo" 0003 'commit_slots: null' "$body")"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "commit_slots must be an unquoted YAML integer >= 1 (got tag '!!null')"
  file="$(write_plan "$repo" 0004 'commit_slots: 0' "$body")"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "commit_slots must be >= 1 (got '0')"
  echo "ok: field/table compatibility and YAML integer typing are enforced at lint and record time"
}

scenario_row_and_framing_negatives() {
  local repo file prefix
  repo="$(make_repo slot-rows)"
  prefix=$'# Plan\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |'
  file="$(write_plan "$repo" 0001 'commit_slots: 2' "$prefix"$'\n| c1 | s | f | v |\n| c3 | s | f | v |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "Planned Commits row 2: expected slot id 'c2', got 'c3'"
  file="$(write_plan "$repo" 0002 'commit_slots: 2' "$prefix"$'\n| c1 | s | f | v |\n| c1 | s | f | v |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "Planned Commits row 2: expected slot id 'c2', got 'c1'"
  file="$(write_plan "$repo" 0003 'commit_slots: 2' "$prefix"$'\n| c2 | s | f | v |\n| c1 | s | f | v |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "Planned Commits row 1: expected slot id 'c1', got 'c2'"
  file="$(write_plan "$repo" 0004 'commit_slots: 1' "$prefix"$'\n| c1 | s | f | v | extra |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" 'Planned Commits row 1: expected 4 columns (slot, scope, files, verification), got 5'
  file="$(write_plan "$repo" 0005 'commit_slots: 1' "$prefix"$'\n| c1 | s | f | |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" 'Planned Commits row 1: empty verification cell'

  file="$(write_plan "$repo" 0006 'commit_slots: 1' $'# Plan\n\n## Planned Commits\n\nNo pipe rows.')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "Planned Commits table must open with a 4-column header row and a '---' separator row"
  file="$(write_plan "$repo" 0007 'commit_slots: 1' $'# Plan\n\n## Planned Commits\n\n| Slot | Scope | Files |\n| --- | --- | --- |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "Planned Commits table must open with a 4-column header row and a '---' separator row"
  file="$(write_plan "$repo" 0008 'commit_slots: 1' $'# Plan\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | nope | --- | --- |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "Planned Commits table must open with a 4-column header row and a '---' separator row"
  file="$(write_plan "$repo" 0009 'commit_slots: 1' "$prefix"$'\n| c1 | s | f | v |\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | s | f | v |')"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" "multiple '## Planned Commits' sections"
  file="$repo/.seams/slot-rows/0010-CH-002-slot-plan.md"
  printf '%s' $'---\nartifact: seam_plan\nissue: slot-rows\nseam_id: "0010"\ntitle: control\ntier: 1\nchecklist_ids: ["CH-002"]\ncommit_slots: 1\n---\n# Plan\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | s | f | v |\nraw\001byte\n' >"$file"
  assert_lint_and_record_reject "$repo" "${file#"$repo"/}" 'Planned Commits section contains a raw 0x01 control byte'
  echo "ok: row ordering, column/cell preservation, framing, duplicate sections, and sentinel collision reject precisely"
}

scenario_canonical_bytes() {
  local dir fixture out expected rc plain spaced
  dir="$TMP_ROOT/parser"; mkdir -p "$dir"
  fixture="$dir/canonical.md"
  cat >"$fixture" <<'EOF'
---
artifact: seam_plan
---
## Planned Commits
| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
EOF
  # shellcheck disable=SC2016
  printf '| c1 | `scope\\|part` | | verify\tnow |\n' >>"$fixture"
  out="$dir/out"; expected="$dir/expected"
  rc="$(run_parser "$fixture" "$out")"; assert_eq "$rc" 0 "canonical parser success code"
  printf 'c1\tscope|part\t\tverify now\n' >"$expected"
  cmp -s "$out" "$expected" || fail "escaped pipe/backticks/empty middle/tab canonical bytes" "$(od -An -tx1 "$out")"

  fixture="$dir/trailing.md"
  cat >"$fixture" <<'EOF'
---
artifact: seam_plan
---
## Planned Commits
| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | s | f | |
EOF
  rc="$(run_parser "$fixture" "$out")"; assert_eq "$rc" 0 "trailing-empty parser success"
  printf 'c1\ts\tf\t\n' >"$expected"
  cmp -s "$out" "$expected" || fail "trailing empty cell must end TAB LF"

  plain="$dir/plain.md"; spaced="$dir/spaced.md"
  cat >"$plain" <<'EOF'
---
artifact: seam_plan
---
## Planned Commits
| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | s | f | v |
EOF
  sed 's/|$/|   /' "$plain" >"$spaced"
  run_parser "$plain" "$dir/plain.out" >/dev/null
  run_parser "$spaced" "$dir/spaced.out" >/dev/null
  cmp -s "$dir/plain.out" "$dir/spaced.out" || fail "whitespace after closing pipes changed canonical bytes"

  fixture="$dir/no-heading.md"; printf '%s\n' '---' 'artifact: seam_plan' '---' '# Body' >"$fixture"
  rc="$(run_parser "$fixture" "$out")"; assert_eq "$rc" 1 "no-heading return"; [[ ! -s "$out" ]] || fail "return 1 emitted bytes"
  fixture="$dir/bad-frame.md"; printf '%s\n' '---' 'artifact: seam_plan' '---' '## Planned Commits' '| a | b |' '| --- | --- |' >"$fixture"
  rc="$(run_parser "$fixture" "$out")"; assert_eq "$rc" 2 "framing return"; [[ ! -s "$out" ]] || fail "return 2 emitted bytes"
  fixture="$dir/control.md"
  printf '%s' $'---\nartifact: seam_plan\n---\n## Planned Commits\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | s | f | v |\nlater\001collision\n' >"$fixture"
  rc="$(run_parser "$fixture" "$out")"; assert_eq "$rc" 3 "control return"; [[ ! -s "$out" ]] || fail "return 3 emitted bytes after emittable row"
  echo "ok: canonical TSV bytes and parser return/all-or-nothing contract are pinned directly"
}

scenario_legacy_and_non_plan() {
  local repo file rel before after out expected report master
  repo="$(make_repo slot-legacy)"
  approve_master_for_state "$repo"
  file="$(write_plan "$repo" 0001 '' '# Legacy plan body')"; rel="${file#"$repo"/}"
  before="$(shasum -a 256 "$file" | awk '{print $1}')"
  out="$(run "$repo" matter --check "$rel")" || fail "legacy matter check failed" "$out"
  expected="$rel"$'\n  ok'; assert_eq "$out" "$expected" "legacy matter stdout bytes"
  after="$(shasum -a 256 "$file" | awk '{print $1}')"; assert_eq "$after" "$before" "legacy file bytes unchanged"
  out="$(run "$repo" state --expect plan_review)"; assert_eq "$out" 'stage: plan_review' "legacy initial stage output"
  out="$(run "$repo" record "$rel" --outcome approved --source agent-session:legacy-review)" \
    || fail "legacy approval failed" "$out"
  expected="recorded plan_review:approved for $rel"$'\nstage: implementation'
  assert_eq "$out" "$expected" "legacy record stdout bytes"
  out="$(run "$repo" state --expect implementation)"; assert_eq "$out" 'stage: implementation' "legacy approved stage output"

  repo="$(make_repo slot-non-plan)"
  report="$(write_report "$repo" 0001 '' $'# Findings\n\n## Planned Commits\n\noutcome-level prose')"
  matter_ok "$repo" "${report#"$repo"/}"
  run "$repo" record "${report#"$repo"/}" --outcome started --source agent-session:research >/dev/null \
    || fail "research report body heading should not block record"
  master="$repo/docs/plans/master.md"
  cat >"$master" <<'MASTER'
---
artifact: master_plan
issue: slot-non-plan
title: Master
---
# Master

## Planned Commits

Outcome-level prose only.
MASTER
  cat >>"$repo/.seams/seams.toml" <<'TOML'
plan = "docs/plans/master.md"
TOML
  matter_ok "$repo" "${master#"$repo"/}"
  if ! out="$(run "$repo" record "${master#"$repo"/}" --outcome approved --source agent-session:master-review)"; then
    fail "master body heading should not block record" "$out"
  fi
  report="$(write_report "$repo" 0002 'commit_slots: 1' '# Report')"
  assert_lint_and_record_reject "$repo" "${report#"$repo"/}" "'commit_slots' belongs only in seam plans"
  if out="$(author "$repo" '# Report' report --seam 3 --checklist CH-002 --slug report --tier 1 --title Report --commit-slots 2)"; then
    fail "report --commit-slots should fail" "$out"
  fi
  assert_contains "$out" '--commit-slots applies to seam plans only' "report author rejection"
  echo "ok: legacy bytes/lifecycle stay exact and non-plan bodies are never scanned"
}

scenario_guidance_help_and_options() {
  local repo out file body count id args
  repo="$(make_repo slot-guidance)"; body='# Six slots'
  out="$(author "$repo" "$body" plan --seam 1 --checklist CH-002 --slug six --tier 1 --title Six --commit-slots 6)" \
    || fail "N>5 should be accepted" "$out"
  file="$repo/.seams/slot-guidance/0001-CH-002-six-plan.md"; matter_ok "$repo" "${file#"$repo"/}"
  grep -Fq 'More than 5 rows ⇒ the' "$ROOT/template/shared/seam-plan-format.md" || fail "split guidance missing in source partial"
  grep -Fq 'More than 5 rows ⇒ the' "$ROOT/build/pi/agents/seam-plan-reviewer.md" || fail "split guidance missing in generated reviewer"

  out="$($SEAMS help --full 2>&1)"; assert_contains "$out" '[--commit-slots <N> (plan only)]' "full help annotation"
  count="$(grep -o -- '--commit-slots' <<<"$out" | wc -l | tr -d ' ')"; assert_eq "$count" 1 "full help has one flag mention"

  id=2
  for args in '--commit-slots 0' '--commit-slots abc' '--commit-slots'; do
    # shellcheck disable=SC2086
    if out="$(author "$repo" '# Invalid' plan --seam "$id" --checklist CH-002 --slug "invalid-$id" --tier 1 --title Invalid $args)"; then
      fail "invalid author option should fail: $args" "$out"
    fi
    assert_file_absent "$repo/.seams/slot-guidance/$(printf '%04d' "$id")-CH-002-invalid-$id-plan.md" "invalid option atomicity"
    id=$((id + 1))
  done
  if out="$(author "$repo" '# Invalid' plan --seam 5 --checklist CH-002 --slug invalid-set --tier 1 --title Invalid --set commit_slots=3)"; then fail "--set commit_slots should fail" "$out"; fi
  assert_contains "$out" 'use --commit-slots <N>' "--set guidance"
  if out="$(author "$repo" '# Invalid' plan --seam 6 --checklist CH-002 --slug invalid-list --tier 1 --title Invalid --list commit_slots=3)"; then fail "--list commit_slots should fail" "$out"; fi
  assert_contains "$out" 'use --commit-slots <N>' "--list guidance"
  echo "ok: >5 review guidance, help scoping, and every author option branch are covered"
}

scenario_authoring
scenario_contract_pairs_and_field_types
scenario_row_and_framing_negatives
scenario_canonical_bytes
scenario_legacy_and_non_plan
scenario_guidance_help_and_options

echo "All seams slot scenarios passed."
