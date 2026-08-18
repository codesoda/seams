#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic coverage for commit-slot declaration, canonical table parsing, and
# the compatibility boundary for legacy artifacts.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="${SEAMS_BIN:-$ROOT/bin/seams.sh}"
EXPECTED_OUT="${READ_SURFACES_OUT:-$ROOT/tests/expected}"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-slot-scenarios.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off
export GIT_AUTHOR_DATE='2026-01-02T03:04:05Z'
export GIT_COMMITTER_DATE='2026-01-02T03:04:05Z'

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }
assert_file_absent() { [[ ! -e "$1" ]] || fail "$2: unexpected file $1"; }

capture_cmd() {
  local outfile="$1" repo="$2" rc
  shift 2
  if (cd "$repo" && "$SEAMS" "$@") >"$outfile" 2>&1; then rc=0; else rc=$?; fi
  printf '%s' "$rc"
}

normalize_out() {
  local file="$1" repo="$2" issue="$3" repo_re issue_re
  repo_re="$(printf '%s' "$repo" | sed 's/[\/.&]/\\&/g')"
  issue_re="$(printf '%s' "$issue" | sed 's/[\/.&]/\\&/g')"
  sed -E \
    -e "s/$repo_re/<root>/g" \
    -e "s/$issue_re/<issue>/g" \
    -e 's/[0-9a-f]{64}/<digest>/g' \
    -e 's/[0-9a-f]{40}/<sha40>/g' \
    -e 's/[0-9a-f]{9}/<sha9>/g' \
    -e 's/[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z/<ts>/g' \
    -e 's/^(branch:[[:space:]]*)[^[:space:]].*$/\1<branch>/' \
    "$file" >"$file.norm"
}

assert_bytes() {
  local got="$1" want="$2" label="$3" context
  if ! cmp -s "$got" "$want"; then
    context="$(diff -u "$want" "$got" | head -40 || true)"
    fail "$label: byte mismatch" "$context"
  fi
}

record_slot_block() {
  local outfile="$1" slot="$2"
  awk -v token="slot_commit:committed (slot: $slot)" '
    index($0, token) { shown=1; print; next }
    shown && /^ *[0-9]+\. / { exit }
    shown { print }
  ' "$outfile"
}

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

binding_digest() {
  local fixture="$1" scheme="$2"
  (
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    plan_binding_digest "$fixture" "$scheme"
  )
}

base_projection() {
  local fixture="$1"
  (
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    plan_base_projection "$fixture"
  )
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
    || fail "N under the hard cap should be accepted" "$out"
  file="$repo/.seams/slot-guidance/0001-CH-002-six-plan.md"; matter_ok "$repo" "${file#"$repo"/}"

  # Split guidance is deliberately number-free (cfbce23): the prompts name no
  # slot count, so assert the durable criterion instead of a figure.
  grep -Fq 'the plan reviewer directs a split' "$ROOT/template/shared/seam-plan-format.md" || fail "split guidance missing in source partial"
  grep -Fq 'the plan reviewer directs a split' "$ROOT/build/pi/agents/seam-plan-reviewer.md" || fail "split guidance missing in generated reviewer"
  if grep -rq 'More than 5 rows' "$ROOT/template" "$ROOT/build"; then fail "slot count leaked back into the prompts"; fi

  # SLOT_HARD_MAX backstop: silent below the ceiling, nudges above it, and the
  # message never names the figure it enforces.
  out="$(author "$repo" '# Ten' plan --seam 7 --checklist CH-002 --slug ten --tier 1 --title Ten --commit-slots 10)" \
    || fail "the ceiling itself must be accepted" "$out"
  if out="$(author "$repo" '# Eleven' plan --seam 8 --checklist CH-002 --slug eleven --tier 1 --title Eleven --commit-slots 11)"; then
    fail "above the ceiling should be refused" "$out"
  fi
  assert_contains "$out" 'more slots than one seam can carry' "hard-max author nudge"
  if grep -q '10' <<<"$out"; then fail "hard-max message must not publish the figure" "$out"; fi
  assert_file_absent "$repo/.seams/slot-guidance/0008-CH-002-eleven-plan.md" "refused author is atomic"
  file="$(write_slot_plan "$repo" 0009 11)"
  if out="$(run "$repo" matter --check "${file#"$repo"/}")"; then fail "matter should refuse above the ceiling" "$out"; fi
  assert_contains "$out" 'more slots than one seam can carry' "hard-max matter nudge"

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
  echo "ok: number-free split guidance, SLOT_HARD_MAX backstop, help scoping, and every author option branch are covered"
}

write_slot_plan() {
  local repo="$1" id="$2" n="$3" file i
  file="$repo/.seams/$(basename "$repo")/$id-CH-003-slot-lifecycle-plan.md"
  cat >"$file" <<PLAN
---
artifact: seam_plan
issue: $(basename "$repo")
seam_id: "$id"
title: "Lifecycle $id"
tier: 1
checklist_ids: ["CH-003"]
requires_human_approval: false
seam_kind: implementation
commit_slots: $n
---
# Lifecycle

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
PLAN
  for ((i=1; i<=n; i++)); do printf '| c%s | scope %s | file%s | true |\n' "$i" "$i" "$i" >>"$file"; done
  printf '%s' "$file"
}

write_lifecycle_report() {
  local repo="$1" id="$2" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-003-slot-lifecycle-report.md"
  cat >"$file" <<REPORT
---
artifact: seam_report
issue: $(basename "$repo")
seam_id: "$id"
title: "Lifecycle report $id"
tier: 1
checklist_ids: ["CH-003"]
requires_human_approval: false
---
# Report
REPORT
  printf '%s' "$file"
}

approve_and_start() {
  local repo="$1" rel="$2" expected="${3:-slot_commit}" out
  out="$(run "$repo" record "$rel" --outcome approved --source agent-session:slot-review)" || fail "slot plan approval" "$out"
  assert_contains "$out" 'stage: implementation' "approval stage"
  out="$(run "$repo" record "$rel" --outcome started --source agent-session:slot-implementer)" || fail "slot plan start" "$out"
  assert_contains "$out" "stage: $expected" "start enters expected implementation stage"
}

capture_slot() {
  local repo="$1" id="$2" slot="$3" out
  out="$(run "$repo" verify --seam "$id" --slot "$slot")" || return $?
  sed -n 's/^run_id: //p' <<<"$out"
}

capture_repair() {
  local repo="$1" id="$2" out
  out="$(run "$repo" verify --seam "$id" --label repair -- true)" || return $?
  sed -n 's/^run_id: //p' <<<"$out"
}

capture_extended() {
  local repo="$1" id="$2" out
  out="$(run "$repo" verify --seam "$id" --label extended -- true)" || return $?
  sed -n 's/^run_id: //p' <<<"$out"
}

slot_commit_cycle() {
  local repo="$1" rel="$2" id="$3" slot="$4" run_id out sha
  run_id="$(capture_slot "$repo" "$id" "$slot")" || fail "capture $slot"
  out="$(run "$repo" record "$rel" --outcome committing --slot "$slot" --source agent-session:slot-implementer)" || fail "intent $slot" "$out"
  assert_contains "$out" 'stage: slot_commit_reconcile' "intent reconcile"
  git -C "$repo" commit --allow-empty -qm "slot $slot"
  sha="$(git -C "$repo" rev-parse HEAD)"
  out="$(run "$repo" record "$rel" --outcome committed --slot "$slot" --source "commit:$sha" --evidence "$run_id")" || fail "completion $slot" "$out"
  printf '%s' "$sha"
}

ledger_count() {
  local repo="$1"
  [[ -f "$repo/.seams/$(basename "$repo")/records/ledger.jsonl" ]] && wc -l <"$repo/.seams/$(basename "$repo")/records/ledger.jsonl" | tr -d ' ' || printf 0
}

evidence_listing() {
  local repo="$1" dir
  dir="$repo/.seams/$(basename "$repo")/evidence"
  [[ -d "$dir" ]] && find "$dir" -maxdepth 1 -type f -print | sort || true
}

assert_slot_reject_unchanged() {
  local repo="$1" rel="$2" finding="$3" before_count="$4" before_listing="$5"; shift 5
  local out
  if out="$(run "$repo" record "$rel" "$@")"; then fail "slot evidence case should reject" "$out"; fi
  assert_contains "$out" "$finding" "slot evidence diagnostic"
  assert_contains "$out" 'committed --slot c1' "slot evidence legal form"
  assert_contains "$out" '--evidence <seams-verify-run-id>' "slot evidence copyable evidence form"
  assert_eq "$(ledger_count "$repo")" "$before_count" "rejected evidence ledger unchanged"
  assert_eq "$(evidence_listing "$repo")" "$before_listing" "rejected evidence directory unchanged"
}

scenario_malformed_table_hint() {
  local repo file rel out
  repo="$(make_repo slot-lint-hint)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"
  sed -i.bak '/| c2 |/d' "$file"; rm -f "$file.bak"   # commit_slots stays 3; rows c1,c3
  if out="$(run "$repo" matter --check "$rel")"; then fail "malformed slot table should fail lint" "$out"; fi
  out="$(run "$repo" verify --seam 0001 --slot c3)" || fail "verify still executes the c3 row" "$out"
  assert_contains "$out" 'plan slot contract is invalid' "invalid-contract hint"
  if grep -Fq 'close the slot:' <<<"$out"; then fail "malformed table classified c3 as intermediate" "$out"; fi
  if grep -Fq 'final slot' <<<"$out"; then fail "malformed table classified c3 as final" "$out"; fi
}

scenario_slot_happy_routing_and_separation() {
  local repo file rel out state c1 c2 report rrel final artifact_sha help run_id
  local bad stripped failrid wrongrid ext
  repo="$(make_repo slot-life)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"
  approve_and_start "$repo" "$rel"
  state="$(run "$repo" state)"; assert_contains "$state" 'stage:        slot_commit' "initial slot stage"
  assert_contains "$state" 'committing --slot c1' "c1 legal command"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:early)"; then fail "verify at slot_commit should reject" "$out"; fi
  assert_contains "$out" 'committing --slot c1' "verify slot-commit legal slot only"
  if out="$(run "$repo" record "$rel" --outcome committing --source agent-session:slot-implementer)"; then fail "slot-less intent should reject" "$out"; fi
  assert_contains "$out" 'must name their slot' "slot-less intent diagnostic"
  if out="$(run "$repo" record "$rel" --outcome committing --slot c5 --source agent-session:slot-implementer)"; then fail "out-of-range c5 should reject" "$out"; fi
  assert_contains "$out" 'only recordable slot right now is c1' "out-of-range slot rejection"
  if out="$(run "$repo" record "$rel" --outcome committing --slot c2 --source agent-session:slot-implementer)"; then fail "future c2 should reject" "$out"; fi
  assert_contains "$out" 'only recordable slot right now is c1' "future slot rejection"
  assert_contains "$out" 'The only legal records right now are:' "future slot legal list"
  if out="$(run "$repo" record "$rel" --outcome committing --slot c1..c2 --source agent-session:slot-implementer)"; then fail "range should reject" "$out"; fi
  assert_contains "$out" 'there is no range form' "range diagnostic"
  c1="$(slot_commit_cycle "$repo" "$rel" 0001 c1)"
  state="$(run "$repo" state)"; assert_contains "$state" 'committing --slot c2' "c2 legal after c1"
  if out="$(run "$repo" record "$rel" --outcome committed --slot c2 --source "commit:$c1")"; then fail "completion without intent should reject" "$out"; fi
  assert_contains "$out" 'committing --slot c2' "only intent legal before c2"
  if out="$(run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:slot-implementer)"; then fail "old c1 intent should reject" "$out"; fi
  assert_contains "$out" 'only recordable slot right now is c2' "old slot rejection"

  out="$(run "$repo" record "$rel" --outcome committing --slot c2 --source agent-session:slot-implementer)" || fail "c2 intent" "$out"
  assert_contains "$out" 'stage: slot_commit_reconcile' "c2 reconcile stage"
  state="$(run "$repo" state)"; assert_contains "$state" 'committed --slot c2' "reconcile completion command"
  assert_eq "$(grep -c 'committed --slot c2' <<<"$state")" 1 "exactly one reconcile slot command"
  out="$(run "$repo" record "$rel" --outcome committing --slot c2 --source agent-session:slot-implementer)" || fail "repeat c2 intent" "$out"
  assert_contains "$out" 'already recorded: committing --slot c2' "intent no-op"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:early)"; then fail "verify at reconcile should reject" "$out"; fi
  assert_contains "$out" 'committed --slot c2' "verify reconcile legal slot only"
  run_id="$(capture_slot "$repo" 0001 c2)" || fail "c2 capture"
  git -C "$repo" commit --allow-empty -qm 'slot c2'; c2="$(git -C "$repo" rev-parse --short HEAD)"
  out="$(run "$repo" record "$rel" --outcome committed --slot c2 --source "commit:$c2" --evidence "$run_id")" || fail "c2 completion" "$out"
  assert_contains "$out" 'stage: implementation_resume' "all intermediate slots complete"
  state="$(run "$repo" state)"
  assert_contains "$state" 'status:  implementing (c2/c3 committed; final slot c3 pending)' "final-slot status label"
  assert_contains "$state" 'smoke:   seams verify --seam 0001 --slot c3' "final-slot smoke line"
  assert_contains "$state" 'extended: seams verify --seam 0001 -- <command>' "extended pass template line"
  assert_contains "$state" '--outcome verified --source verifier-session:<verifier-session-id> --evidence <seams-verify-run-id>' "verified template binds evidence"
  assert_contains "$(run "$repo" progress)" 'status:  implementing (c2/c3 committed; final slot c3 pending)' "progress final-slot label"
  assert_contains "$(run "$repo" info 0001)" 'status:       implementing (c2/c3 committed; final slot c3 pending)' "info final-slot label"

  # Mermaid render, mid-loop: derived from the plan table + ledger, never stored.
  out="$(run "$repo" info 0001 --mermaid)" || fail "mermaid mid-loop" "$out"
  assert_contains "$out" '```mermaid' "mermaid fence"
  assert_contains "$out" 'subgraph s0001["Seam 0001 · T1 · Lifecycle 0001"]' "mermaid subgraph header"
  assert_contains "$out" "c1 -->|\"✓ ${c1:0:7}" "mermaid c1→c2 edge carries recorded sha"
  assert_contains "$out" "c2 -->|\"✓ ${c2:0:7}" "mermaid c2→c3 edge carries recorded sha"
  assert_contains "$out" 'final — held for review' "mermaid final slot held"
  assert_contains "$out" 'class c1,c2 done' "mermaid committed slots classed done"
  assert_contains "$out" 'class c3 pending' "mermaid final slot classed pending"
  if grep -Fq 'report[' <<<"$out"; then fail "mermaid mid-loop should have no report node" "$out"; fi
  if out="$(run "$repo" info 0001 --mermaid --bogus)"; then fail "unknown info option should reject" "$out"; fi
  assert_contains "$out" 'unknown info option' "info option diagnostic"
  out="$(run "$repo" progress --mermaid)" || fail "progress mermaid mid-loop" "$out"
  assert_contains "$out" 's0001["0001 · T1 · Lifecycle 0001<br/><i>implementing (c2/c3 committed' "progress mermaid pending node with slot label"
  assert_contains "$out" 'class s0001 pending' "progress mermaid pending class"
  if out="$(run "$repo" progress --bogus)"; then fail "unknown progress option should reject" "$out"; fi
  assert_contains "$out" 'unknown progress option' "progress option diagnostic"
  if out="$(run "$repo" record "$rel" --outcome committing --slot c3 --source agent-session:slot-implementer)"; then fail "final slot is report" "$out"; fi
  assert_contains "$out" "not a legal option" "final slot rejected"

  artifact_sha="$(
    cd "$repo"
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    artifact_commit_sha "$repo" "$rel"
  )"
  assert_eq "$artifact_sha" '' "slot SHAs are not seam commit SHA"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests)"; then fail "multi-slot verified without evidence should reject" "$out"; fi
  assert_contains "$out" 'requires --evidence' "missing-evidence diagnostic"
  bad="$(capture_slot "$repo" 0001 c2)" || fail "bad-evidence slot capture"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$bad")"; then fail "slot capture as verified evidence should reject" "$out"; fi
  assert_contains "$out" 'slot provenance' "slot-evidence rejection"
  stripped="$TMP_ROOT/stripped.log"
  sed '1d; /^# ---$/d' "$repo/.seams/slot-life/evidence/$bad.log" >"$stripped"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$stripped")"; then fail "header-stripped slot capture should reject" "$out"; fi
  assert_contains "$out" 'slot provenance' "whole-file marker scan rejects stripped capture"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence no-such-run-id)"; then fail "nonexistent evidence run-id should reject" "$out"; fi
  assert_contains "$out" 'must resolve to a regular file' "nonexistent-evidence diagnostic"
  if out="$(run "$repo" verify --seam 0001 --label failing -- false)"; then fail "failing capture should exit nonzero" "$out"; fi
  failrid="$(sed -n 's/^run_id: //p' <<<"$out")"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$failrid")"; then fail "failed-exit capture should reject" "$out"; fi
  assert_contains "$out" 'records exit 1, not 0' "failed-exit diagnostic"
  out="$(run "$repo" verify --seam 0002 --label extended -- true)" || fail "wrong-seam capture"
  wrongrid="$(sed -n 's/^run_id: //p' <<<"$out")"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$wrongrid")"; then fail "wrong-seam capture should reject" "$out"; fi
  assert_contains "$out" 'for seam 0002, not 0001' "wrong-seam diagnostic"
  ext="$(capture_extended "$repo" 0001)" || fail "extended capture"
  out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$ext")" || fail "plan verified" "$out"
  assert_contains "$out" 'stage: report_write' "verified report-write stage"
  report="$(write_lifecycle_report "$repo" 0001)"; rrel="${report#"$repo"/}"
  run "$repo" record "$rrel" --outcome approved --source agent-session:report-review >/dev/null || fail "report approval"
  if out="$(run "$repo" record "$rrel" --outcome committing --slot c1 --source agent-session:github)"; then fail "report commit cannot take slot" "$out"; fi
  assert_contains "$out" 'not a legal option' "report slot rejection"
  run "$repo" record "$rrel" --outcome committing --source agent-session:github >/dev/null || fail "report intent"
  git -C "$repo" commit --allow-empty -qm final; final="$(git -C "$repo" rev-parse --short HEAD)"
  out="$(run "$repo" record "$rrel" --outcome committed --source "commit:$final")" || fail "final commit" "$out"
  assert_contains "$out" 'stage: handoff' "final commit handoff"
  artifact_sha="$(
    cd "$repo"
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    artifact_commit_sha "$repo" "$rrel"
  )"
  assert_eq "${artifact_sha:0:${#final}}" "$final" "final SHA is canonical report commit"
  run "$repo" record "$rrel" --outcome complete --source pr:1 >/dev/null || fail "handoff completion"

  # Mermaid render, post-handoff: final slot carries the report-owned commit,
  # report/handoff nodes appear with their recorded outcomes.
  out="$(run "$repo" info 0001 --mermaid)" || fail "mermaid post-handoff" "$out"
  assert_contains "$out" "✓ ${final:0:7}" "mermaid final slot shows report-owned commit"
  assert_contains "$out" '(final)' "mermaid final slot labeled final"
  assert_contains "$out" 'report["report · approved"]' "mermaid report node"
  assert_contains "$out" 'handoff(["handoff · complete"])' "mermaid handoff node"
  assert_contains "$out" 's0001 --> report' "mermaid seam→report edge"
  out="$(run "$repo" progress --mermaid)" || fail "progress mermaid post-handoff" "$out"
  assert_contains "$out" "✓ ${final:0:7}" "progress mermaid done node carries final sha"
  assert_contains "$out" 'class s0001 done' "progress mermaid done class"

  help="$($SEAMS help --full 2>&1)"; assert_contains "$help" '[--slot c<k>]' "slot help"
  assert_contains "$help" '--mermaid' "mermaid help"
  echo "ok: ordered slot happy path, restart reconcile, FR-6/FR-7, final report, and help"
}

scenario_fr15_gate_slotted() {
  local repo file rel report rrel c1 run_id out final ext_report slot_rid
  repo="$(make_repo slot-fr15)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"
  approve_and_start "$repo" "$rel"
  c1="$(slot_commit_cycle "$repo" "$rel" 0001 c1)"
  ext_report="$TMP_ROOT/e2e-report.md"; printf '# bugatti report\nall green\n' >"$ext_report"
  run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$ext_report" >/dev/null \
    || fail "external e2e report accepted as multi-slot verified evidence"
  report="$(write_lifecycle_report "$repo" 0001)"; rrel="${report#"$repo"/}"
  run "$repo" record "$rrel" --outcome changes_requested --target implementation \
    --source agent-session:report-review --details 'slotted implementation finding' >/dev/null \
    || fail "slotted FR-15 finding"
  printf '\nUpdated after slotted repair.\n' >>"$report"
  out="$(run "$repo" state)"; assert_contains "$out" 'stage:        implementation_revision' "slotted report edit remains gated"
  slot_rid="$(capture_slot "$repo" 0001 c1)" || fail "repair-side slot capture"
  if out="$(run "$repo" record "$rrel" --outcome verified --source verifier-session:repair --evidence "$slot_rid")"; then fail "slot capture as FR-15 repair evidence should reject" "$out"; fi
  assert_contains "$out" 'slot provenance' "FR-15 report-side slot-evidence rejection"
  run_id="$(capture_repair "$repo" 0001)" || fail "slotted repair capture"
  out="$(run "$repo" record "$rrel" --outcome verified --source verifier-session:repair --evidence "$run_id")" \
    || fail "slotted repair verified" "$out"
  assert_contains "$out" 'stage: report_review' "slotted repair verification opens review"
  out="$(run "$repo" record "$rrel" --outcome approved --source agent-session:report-review-2)" \
    || fail "slotted repaired report approval" "$out"
  assert_contains "$out" 'stage: commit' "slotted repaired report reaches final commit"
  run "$repo" record "$rrel" --outcome committing --source agent-session:github >/dev/null \
    || fail "slotted final intent"
  git -C "$repo" commit --allow-empty -qm final; final="$(git -C "$repo" rev-parse --short HEAD)"
  out="$(run "$repo" record "$rrel" --outcome committed --source "commit:$final")" \
    || fail "slotted final ancestry-checked commit" "$out"
  assert_contains "$out" 'stage: handoff' "slotted final commit preserves FR-8 ancestry"
  git -C "$repo" merge-base --is-ancestor "$c1" "$final" || fail "slotted final commit must retain c1 ancestry"
  echo "ok: FR-15 repair re-verification applies to slotted seams without disturbing final ancestry"
}

scenario_capture_and_evidence_validation() {
  local repo file rel out run_id evdir capture before_count before_listing casefile c1 sha expected_hash
  repo="$(make_repo slot-evidence)"; file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"
  approve_and_start "$repo" "$rel"
  out="$(run "$repo" verify --seam 0001 --slot c1)" || fail "slot capture" "$out"
  run_id="$(sed -n 's/^run_id: //p' <<<"$out")"; evdir="$repo/.seams/slot-evidence/evidence"; capture="$evdir/$run_id.log"
  assert_contains "$(cat "$capture")" '# slot:     c1' "capture slot header"
  grep -Eq '^# slot_row_hash: [0-9a-f]{64}$' "$capture" || fail "capture row hash must be bare hex"
  assert_contains "$(cat "$capture")" '# executed: true' "verbatim row command"
  out="$(run "$repo" verify -- true)" || fail "plain capture" "$out"
  casefile="$evdir/$(sed -n 's/^run_id: //p' <<<"$out").log"
  if grep -q '^# slot' "$casefile"; then fail "plain capture gained slot provenance"; fi
  if out="$(run "$repo" verify)"; then fail "plain command-less verify should reject" "$out"; fi
  assert_contains "$out" 'usage: seams verify' "legacy verify guard"
  if out="$(run "$repo" verify --seam 0001 --slot c1 -- echo hi)"; then fail "slot plus command should reject" "$out"; fi
  assert_contains "$out" "cannot be combined" "slot command mutual exclusion"
  if out="$(run "$repo" verify --slot c1)"; then fail "slot without seam should reject" "$out"; fi
  assert_contains "$out" '--slot requires --seam' "slot seam requirement"
  if out="$(run "$repo" verify --seam 0001 --slot c9)"; then fail "unknown slot capture should reject" "$out"; fi
  assert_contains "$out" 'not in the plan' "unknown slot capture"

  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:slot-implementer >/dev/null || fail "c1 intent"
  git -C "$repo" commit --allow-empty -qm c1; c1="$(git -C "$repo" rev-parse --short HEAD)"
  before_count="$(ledger_count "$repo")"; before_listing="$(evidence_listing "$repo")"
  assert_slot_reject_unchanged "$repo" "$rel" 'slot committed requires --evidence' "$before_count" "$before_listing" --outcome committed --slot c1 --source "commit:$c1"

  casefile="$TMP_ROOT/failed.log"; cp "$capture" "$casefile"; sed -i.bak 's/^# exit:     0 /# exit:     1 /' "$casefile"; rm -f "$casefile.bak"
  assert_slot_reject_unchanged "$repo" "$rel" 'records exit 1, not 0' "$before_count" "$before_listing" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"
  casefile="$TMP_ROOT/wrong-seam.log"; cp "$capture" "$casefile"; sed -i.bak 's/^# seam:     0001$/# seam:     0002/' "$casefile"; rm -f "$casefile.bak"
  assert_slot_reject_unchanged "$repo" "$rel" 'for seam 0002, not 0001' "$before_count" "$before_listing" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"
  out="$(run "$repo" verify --seam 0001 --slot c2)" || fail "wrong-slot capture" "$out"
  casefile="$evdir/$(sed -n 's/^run_id: //p' <<<"$out").log"
  assert_slot_reject_unchanged "$repo" "$rel" 'for slot c2, not c1' "$before_count" "$(evidence_listing "$repo")" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"
  casefile="$TMP_ROOT/plain.txt"; printf 'not capture\n' >"$casefile"
  assert_slot_reject_unchanged "$repo" "$rel" 'not a seams verify capture' "$before_count" "$(evidence_listing "$repo")" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"
  casefile="$evdir/$(sed -n 's/^run_id: //p' <<<"$(run "$repo" verify --seam 0001 -- true)").log"
  assert_slot_reject_unchanged "$repo" "$rel" 'carries no slot provenance' "$before_count" "$(evidence_listing "$repo")" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"

  casefile="$TMP_ROOT/duplicate.log"; awk '{print} /^# exit:/{print}' "$capture" >"$casefile"
  assert_slot_reject_unchanged "$repo" "$rel" 'header is malformed' "$before_count" "$(evidence_listing "$repo")" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"
  casefile="$TMP_ROOT/no-delimiter.log"; sed '/^# ---$/,$d' "$capture" >"$casefile"
  assert_slot_reject_unchanged "$repo" "$rel" 'not a seams verify capture' "$before_count" "$(evidence_listing "$repo")" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"
  casefile="$TMP_ROOT/spoof.log"; cp "$capture" "$casefile"; sed -i.bak 's/^# exit:     0 /# exit:     1 /' "$casefile"; rm -f "$casefile.bak"
  expected_hash="$(sed -n 's/^# slot_row_hash: //p' "$capture")"
  printf '# exit:     0 (0s)\n# slot:     c1\n# slot_row_hash: %s\n' "$expected_hash" >>"$casefile"
  assert_slot_reject_unchanged "$repo" "$rel" 'records exit 1, not 0' "$before_count" "$(evidence_listing "$repo")" --outcome committed --slot c1 --source "commit:$c1" --evidence "$casefile"

  out="$(run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$c1" --evidence "$run_id")" || fail "valid evidence completion" "$out"
  sha="$(shasum -a 256 "$capture" | awk '{print $1}')"
  assert_eq "$(tail -n 1 "$repo/.seams/slot-evidence/records/ledger.jsonl" | yq -p json -r '.evidence_digest')" "$sha" "validated evidence digest"
  echo "ok: capture mode and FR-4 structural/value evidence validation"
}

scenario_stale_snapshot_floor_and_legacy_shape() {
  local repo file rel original out old_run c1 state legal matter broken
  repo="$(make_repo slot-contract)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"; original="$TMP_ROOT/original-plan"; cp "$file" "$original"
  approve_and_start "$repo" "$rel"
  old_run="$(capture_slot "$repo" 0001 c1)" || fail "old capture"
  sed -i.bak 's/| c1 | scope 1 /| c1 | changed scope /' "$file"; rm -f "$file.bak"
  run "$repo" record "$rel" --outcome approved --source agent-session:slot-review-2 >/dev/null || fail "reapproval after unrecorded edit"
  run "$repo" record "$rel" --outcome started --source agent-session:slot-implementer-2 >/dev/null || fail "restart after unrecorded edit"
  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:slot-implementer >/dev/null || fail "fresh c1 intent"
  git -C "$repo" commit --allow-empty -qm c1; c1="$(git -C "$repo" rev-parse --short HEAD)"
  if out="$(run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$c1" --evidence "$old_run")"; then fail "stale capture should reject" "$out"; fi
  assert_contains "$out" 'slot_row_hash does not match' "stale row hash"
  fresh_run="$(capture_slot "$repo" 0001 c1)" || fail "fresh capture"
  run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$c1" --evidence "$fresh_run" >/dev/null || fail "fresh completion"
  # Row drift on a RECORDED slot is advisory (#40): the table is the plan's
  # intent, the ledger snapshot is the record. Editing it stales the approved
  # digest and reopens review -- ordinary digest binding -- but must never brick
  # the seam into a supersede-only corner.
  original="$TMP_ROOT/recorded-plan"; cp "$file" "$original"
  sed -i.bak 's/| c1 | changed scope /| c1 | edited recorded /' "$file"; rm -f "$file.bak"
  state="$(run "$repo" state)"
  if grep -q 'stage:        slot_blocked' <<<"$state"; then fail "row drift must not block" "$state"; fi
  assert_contains "$state" '## Slot Notes' "drift advisory section"
  assert_contains "$state" "recorded slot c1's current table row does not match" "drift state finding"
  assert_contains "$state" 'explain the divergence in the seam report' "drift advisory remedy"
  if grep -Fq 'byte-exact restoration' <<<"$state"; then fail "drift must not demand byte restoration" "$state"; fi
  # The crux of the contract change: re-approval is legal where only supersede was.
  out="$(run "$repo" matter --check "$rel")" || fail "matter should pass with only a drift note" "$out"
  assert_contains "$out" "  note recorded slot c1's current table row does not match" "matter drift note channel"
  assert_contains "$out" '  ok' "drift note still lints clean"
  out="$(run "$repo" record "$rel" --outcome approved --source agent-session:slot-review-3)" || fail "re-approval after recorded-row drift" "$out"
  out="$(run "$repo" record "$rel" --outcome started --source agent-session:slot-implementer-3)" || fail "restart after recorded-row drift" "$out"
  assert_contains "$out" 'stage: slot_commit' "drifted seam resumes its slot loop"
  slot_commit_cycle "$repo" "$rel" 0001 c2 >/dev/null
  # Byte restoration still clears the divergence -- it is now one route, not the only one.
  cp "$original" "$file"; out="$(run "$repo" state)"
  if grep -Fq "recorded slot c1's current table row does not match" <<<"$out"; then fail "restored bytes should clear the drift note" "$out"; fi
  if grep -q '## Slot Notes' <<<"$out"; then fail "restored bytes should leave no slot notes" "$out"; fi

  # Removing a recorded row is statically invalid yet must route through slot_blocked.
  broken="$TMP_ROOT/row-deleted"; cp "$file" "$broken"; sed '/^| c1 /d' "$broken" >"$file"
  state="$(run "$repo" state)"; assert_contains "$state" 'Planned Commits table has 2 rows but commit_slots is 3' "blocked lint finding"
  assert_contains "$state" 'recorded slot c1 has no row' "blocked missing-row finding"
  # Binding approvals get the projection-aware repair hint, never the byte demand.
  assert_contains "$state" 'repair the slot contract' "blocked binding-aware hint"
  assert_contains "$state" 'Repair the slot contract' "blocked binding-aware next_action"
  if grep -Fq 'restore the plan bytes exactly' <<<"$state"; then fail "binding records must not demand byte restoration" "$state"; fi
  if grep -Fq 'Restore the recorded slot contract bytes exactly' <<<"$state"; then fail "binding records must not get the legacy next_action" "$state"; fi
  legal="$(awk '/^## Legal Records/{shown=1; next} shown && /^$/{exit} shown{print}' <<<"$state")"
  if out="$(run "$repo" record "$rel" --outcome approved --source agent-session:nope)"; then fail "lint-invalid blocked approval" "$out"; fi
  if grep -q 'slot contract violation(s)' <<<"$out"; then fail "pre-stage slot lint preempted blocked routing" "$out"; fi
  assert_contains "$out" 'repair the slot contract' "record rejection binding-aware hint"
  assert_eq "$(sed -n '/The only legal records right now are:/,$p' <<<"$out" | tail -n +2)" "$legal" "state/rejection legal records match"
  cmd="$(grep '^  seams record' <<<"$state" | sed 's/^  //; s/<coordinator-session-id>/slot-test-coordinator/')"
  seams() { "$SEAMS" "$@"; }
  export SEAMS
  export -f seams
  (cd "$repo" && bash -c "$cmd") >/dev/null || fail "printed supersede command should run after placeholder substitution" "$cmd"

  # Separate legacy-shape regression: parser failure is findings, never set -e death.
  repo="$(make_repo slot-legacy-shape)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"; slot_commit_cycle "$repo" "$rel" 0001 c1 >/dev/null
  sed -i.bak '/^commit_slots:/d; /^## Planned Commits/,$d' "$file"; rm -f "$file.bak"
  if out="$(run "$repo" record "$rel" --outcome approved --source agent-session:nope)"; then fail "legacy shape with recorded slot" "$out"; fi
  # The floor is what blocks here. The missing row is advisory and must NOT
  # appear in the blocking list -- that separation is the whole point of #40.
  assert_contains "$out" 'commit_slots: 0 is below the floor' "legacy shape floor"
  if grep -Fq 'recorded slot c1 has no row' <<<"$out"; then fail "missing row must not block" "$out"; fi
  state="$(run "$repo" state)"
  assert_contains "$state" 'stage:        slot_blocked' "legacy shape state controlled"
  assert_contains "$state" 'recorded slot c1 has no row' "legacy shape missing row is advisory"
  if matter="$(run "$repo" matter --check "$rel")"; then fail "legacy shape matter should fail" "$matter"; fi
  assert_contains "$matter" '  FAIL commit_slots: 0 is below the floor' "legacy shape matter floor is fatal"
  assert_contains "$matter" '  note recorded slot c1 has no row' "legacy shape matter missing row is a note"

  # Floor survives a statically valid shrink.
  repo="$(make_repo slot-floor)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 4)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  slot_commit_cycle "$repo" "$rel" 0001 c1 >/dev/null; slot_commit_cycle "$repo" "$rel" 0001 c2 >/dev/null
  sed -i.bak 's/commit_slots: 4/commit_slots: 2/; /^| c3 /d; /^| c4 /d' "$file"; rm -f "$file.bak"
  state="$(run "$repo" state)"; assert_contains "$state" 'commit_slots: 2 is below the floor (2 slots recorded; commit_slots must be >= 3)' "floor state"
  if matter="$(run "$repo" matter --check "$rel")"; then fail "floor matter should fail" "$matter"; fi
  assert_contains "$matter" 'below the floor' "floor matter"
  echo "ok: stale capture, slot_blocked snapshot/lint/floor routing, legacy-shape containment, and executable supersede form"
}

scenario_persistence_idempotency_decimal_and_ancestry() {
  local repo file rel c1 out ledger last expected_row other report rrel seed a b c n slotrid
  repo="$(make_repo slot-persist)"; file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  c1="$(slot_commit_cycle "$repo" "$rel" 0001 c1)"; ledger="$repo/.seams/slot-persist/records/ledger.jsonl"; last="$(tail -n 1 "$ledger")"
  assert_eq "$(yq -p json -r '.slot' <<<"$last")" c1 "persisted slot"
  assert_eq "$(yq -p json -r '.sha' <<<"$last")" "$(git -C "$repo" rev-parse HEAD)" "persisted slot SHA"
  expected_row=$'c1\tscope 1\tfile1\ttrue'; assert_eq "$(yq -p json -r '.slot_row' <<<"$last")" "$expected_row" "persisted canonical row"
  if ! yq ea -p json -e 'select((.slot // "") == "") | has("slot") == false and has("slot_row") == false' "$ledger" >/dev/null; then fail "slot-less records gained slot keys"; fi
  out="$(run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$c1")" || fail "same SHA no-evidence no-op" "$out"
  assert_contains "$out" 'already recorded: committed --slot c1' "slot completion no-op"
  git -C "$repo" commit --allow-empty -qm other; other="$(git -C "$repo" rev-parse --short HEAD)"
  if out="$(run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$other")"; then fail "conflicting slot SHA" "$out"; fi
  assert_contains "$out" 'conflicting commit already recorded for slot c1' "slot conflict"

  repo="$(make_repo slot-one-life)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 1)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel" implementation_resume
  assert_contains "$(run "$repo" state)" 'stage:        implementation_resume' "commit_slots one legacy lifecycle"
  if out="$(run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:x)"; then fail "slot on one-slot plan" "$out"; fi
  assert_contains "$out" 'not a legal option' "one-slot rejection"
  out="$(run "$repo" verify --seam 0001 --slot c1)" || fail "one-slot final verify" "$out"
  assert_contains "$out" 'final slot c1: no slot record' "one-slot final-slot hint"
  if grep -Fq 'close the slot:' <<<"$out"; then fail "one-slot hint recommends a slot record" "$out"; fi
  slotrid="$(sed -n 's/^run_id: //p' <<<"$out")"
  if out="$(run "$repo" record "$rel" --outcome verified --source verifier-session:one --evidence "$slotrid")"; then fail "one-slot slot-capture masquerade should reject" "$out"; fi
  assert_contains "$out" 'slot provenance' "one-slot masquerade rejection"
  run "$repo" record "$rel" --outcome verified --source verifier-session:one >/dev/null || fail "one-slot bare verified stays legal"

  repo="$(make_repo slot-no-declaration)"; approve_master_for_state "$repo"; file="$(write_plan "$repo" 0001 '' '# Legacy implementation')"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel" implementation_resume
  if out="$(run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:x)"; then fail "slot on legacy plan" "$out"; fi
  assert_contains "$out" 'not a legal option' "legacy plan slot rejection"

  repo="$(make_repo slot-decimal)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 10)"; rel="${file#"$repo"/}"; sed -i.bak 's/commit_slots: 10/commit_slots: 010/' "$file"; rm -f "$file.bak"; matter_ok "$repo" "$rel"; approve_and_start "$repo" "$rel"
  for n in 1 2 3 4 5 6 7 8; do slot_commit_cycle "$repo" "$rel" 0001 "c$n" >/dev/null; done
  out="$(run "$repo" state)"; assert_contains "$out" 'committing --slot c9' "leading-zero decimal routes c9"
  slot_commit_cycle "$repo" "$rel" 0001 c9 >/dev/null; assert_contains "$(run "$repo" state)" 'stage:        implementation_resume' "ten-slot completion"
  file="$(write_slot_plan "$repo" 0002 10)"; sed -i.bak 's/commit_slots: 10/commit_slots: 0x0A/' "$file"; rm -f "$file.bak"
  if out="$(run "$repo" matter --check "${file#"$repo"/}")"; then fail "hex lexical should reject" "$out"; fi
  assert_contains "$out" 'must be a plain decimal integer' "hex lexical diagnostic"

  repo="$(make_repo slot-ancestor)"; git -C "$repo" commit --allow-empty -qm seed; seed="$(git -C "$repo" rev-parse HEAD)"
  file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"; a="$(slot_commit_cycle "$repo" "$rel" 0001 c1)"
  run "$repo" record "$rel" --outcome verified --source verifier-session:ok --evidence "$(capture_extended "$repo" 0001)" >/dev/null || fail "ancestor plan verified"
  report="$(write_lifecycle_report "$repo" 0001)"; rrel="${report#"$repo"/}"; run "$repo" record "$rrel" --outcome approved --source agent-session:report >/dev/null; run "$repo" record "$rrel" --outcome committing --source agent-session:github >/dev/null
  git -C "$repo" reset --hard -q "$seed"; git -C "$repo" commit --allow-empty -qm dropped; b="$(git -C "$repo" rev-parse --short HEAD)"
  if out="$(run "$repo" record "$rrel" --outcome committed --source "commit:$b")"; then fail "dropped slot ancestry should reject" "$out"; fi
  assert_contains "$out" "recorded slot c1 commit ${a:0:9} is not an ancestor" "ancestor rejection"
  git -C "$repo" reset --hard -q "$a"; git -C "$repo" commit --allow-empty -qm retained; c="$(git -C "$repo" rev-parse --short HEAD)"
  run "$repo" record "$rrel" --outcome committed --source "commit:$c" >/dev/null || fail "retained slot ancestry accepted"
  echo "ok: JSONL key shape, idempotency/conflict, decimal normalization, one-slot legacy path, and final ancestry"
}

scenario_evidence_snapshot_pinning_and_cmd_record_guard() {
  local repo file rel run_id capture pristine expected_hash c1 pre_sha live_sha ledger_digest show outside repo2 file2 rel2 run2 capture2 outside2 adopted2 pin_listing
  repo="$(make_repo slot-pin)"; file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  run_id="$(capture_slot "$repo" 0001 c1)" || fail "pin capture"; capture="$repo/.seams/slot-pin/evidence/$run_id.log"; pristine="$TMP_ROOT/pristine.log"; cp "$capture" "$pristine"
  expected_hash="$(sed -n 's/^# slot_row_hash: //p' "$capture")"
  outside="$TMP_ROOT/outside.log"; cp "$capture" "$outside"
  (
    cd "$repo"
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    slot_evidence_pin "$repo" "$outside"
    printf garbage >"$outside"
    [[ -z "$(slot_evidence_findings "$EV_SNAP" 0001 c1 "$expected_hash")" ]]
    slot_evidence_adopt "$repo"
    cmp -s "$EV_ABS" "$pristine"
    [[ "$evidence_digest" == "$(shasum -a 256 "$pristine" | awk '{print $1}')" ]]
    rm -f "$EV_SNAP"
  ) || fail "copy-arm snapshot pinning"

  pin_listing="$(evidence_listing "$repo")"
  (
    cd "$repo"
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    # Read indirectly by slot_evidence_adopt.
    # shellcheck disable=SC2034
    slot_opt=c1; evidence_digest=""
    slot_evidence_pin "$repo" "$run_id"
    [[ -z "$(slot_evidence_findings "$EV_SNAP" 0001 c1 "$expected_hash")" ]]
    printf TAMPER >>"$capture"
    if slot_evidence_adopt "$repo" >"$TMP_ROOT/adopt-error"; then exit 1; fi
    grep -Fq 'changed between validation and recording' "$TMP_ROOT/adopt-error"
    [[ -z "$evidence_digest" ]]
    rm -f "$EV_SNAP"
  ) || fail "in-place snapshot mutation rejection"
  assert_eq "$(evidence_listing "$repo")" "$pin_listing" "in-place rejection adopts no file"
  cp "$pristine" "$capture"

  # Full CLI copy arm: outside bytes are the bytes adopted and digest-bound.
  repo2="$(make_repo slot-pin-copy-cli)"; file2="$(write_slot_plan "$repo2" 0001 2)"; rel2="${file2#"$repo2"/}"; approve_and_start "$repo2" "$rel2"
  run2="$(capture_slot "$repo2" 0001 c1)" || fail "copy-arm CLI capture"; capture2="$repo2/.seams/slot-pin-copy-cli/evidence/$run2.log"; outside2="$TMP_ROOT/copy-cli.log"; cp "$capture2" "$outside2"; pre_sha="$(shasum -a 256 "$outside2" | awk '{print $1}')"
  run "$repo2" record "$rel2" --outcome committing --slot c1 --source agent-session:slot-implementer >/dev/null; git -C "$repo2" commit --allow-empty -qm c1; c1="$(git -C "$repo2" rev-parse --short HEAD)"
  run "$repo2" record "$rel2" --outcome committed --slot c1 --source "commit:$c1" --evidence "$outside2" >/dev/null || fail "full CLI outside evidence completion"
  ledger_digest="$(tail -n 1 "$repo2/.seams/slot-pin-copy-cli/records/ledger.jsonl" | yq -p json -r '.evidence_digest')"; assert_eq "$ledger_digest" "$pre_sha" "outside CLI pinned digest"
  adopted2="$(tail -n 1 "$repo2/.seams/slot-pin-copy-cli/records/ledger.jsonl" | yq -p json -r '.evidence')"; assert_eq "$(shasum -a 256 "$repo2/$adopted2" | awk '{print $1}')" "$pre_sha" "outside CLI adopted bytes"

  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:slot-implementer >/dev/null; git -C "$repo" commit --allow-empty -qm c1; c1="$(git -C "$repo" rev-parse --short HEAD)"; pre_sha="$(shasum -a 256 "$capture" | awk '{print $1}')"
  (
    cd "$repo"
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    # shellcheck disable=SC2294
    eval "real_slot_evidence_adopt() $(declare -f slot_evidence_adopt | tail -n +2)"
    # Invoked indirectly by cmd_record.
    # shellcheck disable=SC2329
    slot_evidence_adopt() {
      real_slot_evidence_adopt "$@" || return $?
      : >"$TMP_ROOT/adopt-fired"
      printf TAMPER >>"$EV_ABS"
    }
    cmd_record "$rel" --outcome committed --slot c1 --source "commit:$c1" --evidence "$run_id"
  ) >/dev/null || fail "full cmd_record snapshot guard wiring"
  [[ -f "$TMP_ROOT/adopt-fired" ]] || fail "adopt wrapper did not fire"
  live_sha="$(shasum -a 256 "$capture" | awk '{print $1}')"; [[ "$live_sha" != "$pre_sha" ]] || fail "post-adopt mutation did not land"
  ledger_digest="$(tail -n 1 "$repo/.seams/slot-pin/records/ledger.jsonl" | yq -p json -r '.evidence_digest')"
  assert_eq "$ledger_digest" "$pre_sha" "record retains pinned pre-mutation digest"
  show="$(run "$repo" record --show "$rel")"; assert_contains "$show" 'TAMPERED (digest mismatch)' "record audit surfaces mutation"
  echo "ok: immutable evidence pinning and full cmd_record slot_ev_done guard wiring"
}

scenario_read_surfaces_midloop() {
  local repo file rel state out rc direct run1 sha1 audit block intent_block info
  repo="$(make_repo slot-read-midloop)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  printf 'slot one\n' >"$repo/f1"; git -C "$repo" add f1

  state="$(run "$repo" state)"
  assert_eq "$(grep -Fxc '  status:  implementing (c0/c3 committed)' <<<"$state")" 1 "initial state fraction"
  assert_eq "$(grep -Fxc '  verify:  seams verify --seam 0001 --slot c1' <<<"$state")" 1 "initial verify line"
  assert_eq "$(grep -Fxc 'stage:        slot_commit' <<<"$state")" 1 "durable stage unchanged"
  assert_eq "$(grep -c 'seams record .* --slot ' <<<"$state")" 1 "one slot legal record"
  assert_contains "$state" 'committing --slot c1' "initial legal slot"

  out="$TMP_ROOT/read-midloop-zero.diff"; rc="$(capture_cmd "$out" "$repo" diff 0001)"; assert_eq "$rc" 0 "zero-slot diff status"
  direct="$TMP_ROOT/read-midloop-zero.direct"
  { printf '# seam 0001 — not committed; staged diff:\n\n'; git -C "$repo" diff --cached; } >"$direct"
  assert_bytes "$out" "$direct" "zero recorded slots retain legacy diff bytes"

  run1="$(capture_slot "$repo" 0001 c1)" || fail "mid-loop c1 capture"
  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:slot-implementer >/dev/null || fail "mid-loop c1 intent"
  git -C "$repo" commit --allow-empty -qm c1; sha1="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$sha1" --evidence "$run1" >/dev/null || fail "mid-loop c1 completion"

  state="$(run "$repo" state)"
  assert_eq "$(grep -Fxc '  status:  implementing (c1/c3 committed)' <<<"$state")" 1 "c1 state fraction"
  assert_eq "$(grep -Fxc '  verify:  seams verify --seam 0001 --slot c2' <<<"$state")" 1 "c2 verify line"
  assert_contains "$state" 'committing --slot c2' "c2 legal intent"
  out="$(run "$repo" progress)"; assert_contains "$out" 'status:  implementing (c1/c3 committed)' "progress fraction"

  run "$repo" record "$rel" --outcome committing --slot c2 --source agent-session:slot-implementer >/dev/null || fail "mid-loop c2 intent"
  state="$(run "$repo" state)"
  assert_eq "$(grep -Fxc '  status:  implementing (c1/c3 committed; c2 intent pending)' <<<"$state")" 1 "reconcile fraction"
  assert_eq "$(grep -Fxc '  verify:  seams verify --seam 0001 --slot c2' <<<"$state")" 1 "reconcile verify line"
  assert_contains "$state" 'committed --slot c2' "reconcile legal completion"

  audit="$TMP_ROOT/read-midloop-record-show"; rc="$(capture_cmd "$audit" "$repo" record --show "$rel")"; assert_eq "$rc" 0 "mid-loop record show"
  assert_eq "$(grep -c ' (slot: c' "$audit")" 3 "intent and completion slot tag census"
  assert_eq "$(grep -c 'slot_commit:committed (slot: ' "$audit")" 1 "committed slot census"
  assert_contains "$(cat "$audit")" 'slot_commit:committing (slot: c2)' "pending intent tag"
  intent_block="$(awk -v token='slot_commit:committing (slot: c2)' 'index($0,token){shown=1;print;next} shown && /^ *[0-9]+\. /{exit} shown{print}' "$audit")"
  if grep -Fq 'slot_row' <<<"$intent_block"; then fail "pending intent must not render slot_row" "$intent_block"; fi
  block="$(record_slot_block "$audit" c1)"
  assert_contains "$block" "bound sha: $sha1" "c1 full SHA"
  assert_contains "$block" "$run1" "c1 evidence run"
  assert_contains "$block" 'resolvable, digest intact' "c1 evidence integrity"
  assert_contains "$block" 'slot_row (reviewed row snapshot):' "c1 snapshot heading"
  assert_contains "$block" 'scope:        scope 1' "c1 scope"
  assert_contains "$block" 'files:        file1' "c1 files"
  assert_contains "$block" 'verification: true' "c1 verification"

  info="$(run "$repo" info 0001)"
  assert_contains "$info" 'status:       implementing (c1/c3 committed; c2 intent pending)' "info reconcile fraction"
  assert_contains "$info" '## Slots (c1/c3 committed)' "info pre-final slot count"
  assert_contains "$info" "c1  sha: ${sha1:0:9}  evidence: " "info c1 row"
  assert_contains "$info" "$run1" "info c1 evidence"
  assert_contains "$(grep -A3 -F "c1  sha: ${sha1:0:9}" <<<"$info")" 'scope:        scope 1' "info c1 snapshot"
  assert_contains "$info" 'mid-loop — cumulative diff (recorded slots + staged):' "info cumulative mid-loop label"

  printf 'slot two\n' >"$repo/f2"; git -C "$repo" add f2
  out="$TMP_ROOT/read-midloop-cumulative.diff"; rc="$(capture_cmd "$out" "$repo" diff 0001)"; assert_eq "$rc" 0 "mid-loop cumulative diff status"
  assert_contains "$(cat "$out")" '# seam 0001 — mid-loop (c1/c3 committed); cumulative diff (recorded slots + staged):' "mid-loop cumulative header"
  assert_contains "$(cat "$out")" 'f1' "cumulative diff includes recorded slot"
  assert_contains "$(cat "$out")" 'f2' "cumulative diff includes staged final work"
  echo "ok: read surfaces expose mid-loop fractions, snapshots, evidence, and cumulative staged diff"
}

scenario_read_surfaces_cumulative_final() {
  local repo file rel run1 run2 sha1 sha2 tree_pre out rc info report rrel final audit b1 b2
  repo="$(make_repo slot-read-final)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"

  printf 'slot one\n' >"$repo/f1"; git -C "$repo" add f1
  run1="$(capture_slot "$repo" 0001 c1)" || fail "final c1 capture"
  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:slot-implementer >/dev/null
  git -C "$repo" commit --allow-empty -qm c1; sha1="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$sha1" --evidence "$run1" >/dev/null

  printf 'slot two\n' >"$repo/f2"; git -C "$repo" add f2
  run2="$(capture_slot "$repo" 0001 c2)" || fail "final c2 capture"
  run "$repo" record "$rel" --outcome committing --slot c2 --source agent-session:slot-implementer >/dev/null
  git -C "$repo" commit --allow-empty -qm c2; sha2="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record "$rel" --outcome committed --slot c2 --source "commit:$sha2" --evidence "$run2" >/dev/null

  printf 'slot three\n' >"$repo/f3"; git -C "$repo" add f3
  run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$(capture_extended "$repo" 0001)" >/dev/null || fail "final plan verified"
  tree_pre="$(git -C "$repo" write-tree)"
  out="$TMP_ROOT/read-final-pre.diff"; rc="$(capture_cmd "$out" "$repo" diff 0001)"; assert_eq "$rc" 0 "pre-final cumulative diff"
  assert_contains "$(cat "$out")" '# seam 0001 — mid-loop (c2/c3 committed); cumulative diff (recorded slots + staged):' "pre-final cumulative header"
  assert_contains "$(cat "$out")" 'f1' "pre-final includes f1"
  assert_contains "$(cat "$out")" 'f2' "pre-final includes f2"
  assert_contains "$(cat "$out")" 'f3' "pre-final includes f3"
  info="$(run "$repo" info 0001)"
  assert_contains "$info" '## Slots (c2/c3 committed)' "pre-final total"
  assert_contains "$info" "c1  sha: ${sha1:0:9}" "pre-final c1"
  assert_contains "$info" "$run1" "pre-final c1 evidence"
  assert_contains "$(grep -A3 -F "c1  sha: ${sha1:0:9}" <<<"$info")" 'scope:        scope 1' "pre-final c1 snapshot"
  assert_contains "$info" "c2  sha: ${sha2:0:9}" "pre-final c2"
  assert_contains "$info" "$run2" "pre-final c2 evidence"
  assert_contains "$(grep -A3 -F "c2  sha: ${sha2:0:9}" <<<"$info")" 'scope:        scope 2' "pre-final c2 snapshot"
  assert_contains "$info" 'mid-loop — cumulative diff (recorded slots + staged):' "pre-final info cumulative"

  report="$(write_lifecycle_report "$repo" 0001)"; rrel="${report#"$repo"/}"
  run "$repo" record "$rrel" --outcome approved --source agent-session:report-review >/dev/null || fail "final report approval"
  run "$repo" record "$rrel" --outcome committing --source agent-session:github >/dev/null || fail "final report intent"
  assert_eq "$(git -C "$repo" write-tree)" "$tree_pre" "reviewed index unchanged before final commit"
  git -C "$repo" commit -qm final; final="$(git -C "$repo" rev-parse HEAD)"
  assert_eq "$(git -C "$repo" rev-parse 'HEAD^{tree}')" "$tree_pre" "final commit tree matches reviewed index"
  run "$repo" record "$rrel" --outcome committed --source "commit:$final" >/dev/null || fail "final report completion"
  run "$repo" record "$rrel" --outcome complete --source pr:1 >/dev/null || fail "final handoff"

  out="$TMP_ROOT/read-final-post.diff"; rc="$(capture_cmd "$out" "$repo" diff 0001)"; assert_eq "$rc" 0 "post-final cumulative diff"
  assert_contains "$(cat "$out")" "# seam 0001 — cumulative diff ${sha1:0:9}^..${final:0:9} (2 recorded slots + final commit)" "post-final cumulative header"
  assert_contains "$(cat "$out")" 'f1' "post-final includes f1"
  assert_contains "$(cat "$out")" 'f2' "post-final includes f2"
  assert_contains "$(cat "$out")" 'f3' "post-final includes f3"
  info="$(run "$repo" info 0001)"
  assert_contains "$info" "commit:       ${final:0:9}" "info uses report-owned final commit"
  assert_contains "$info" '## Slots (c3/c3 committed)' "completed total slots"
  assert_contains "$info" "c1  sha: ${sha1:0:9}" "completed c1"
  assert_contains "$info" "c2  sha: ${sha2:0:9}" "completed c2"
  assert_contains "$info" "c3  sha: ${final:0:9}  (final commit" "completed final row"
  assert_contains "$info" "cumulative diff ${sha1:0:9}^..${final:0:9} (recorded slots + final commit):" "info cumulative stat header"
  assert_contains "$info" 'full diff: seams diff 0001' "info full diff pointer"

  audit="$TMP_ROOT/read-final-record-show"; rc="$(capture_cmd "$audit" "$repo" record --show "$rel")"; assert_eq "$rc" 0 "completed record show"
  assert_eq "$(grep -c ' (slot: c' "$audit")" 4 "completed slot tag census"
  assert_eq "$(grep -c 'slot_commit:committed (slot: ' "$audit")" 2 "completed slot completion census"
  b1="$(record_slot_block "$audit" c1)"; b2="$(record_slot_block "$audit" c2)"
  assert_contains "$b1" "bound sha: $sha1" "c1 distinct full SHA"; assert_contains "$b2" "bound sha: $sha2" "c2 distinct full SHA"
  assert_contains "$b1" "$run1" "c1 distinct run"; assert_contains "$b2" "$run2" "c2 distinct run"
  assert_contains "$b1" 'resolvable, digest intact' "c1 evidence intact"; assert_contains "$b2" 'resolvable, digest intact' "c2 evidence intact"
  assert_contains "$b1" 'slot_row (reviewed row snapshot):' "c1 snapshot"; assert_contains "$b2" 'slot_row (reviewed row snapshot):' "c2 snapshot"
  assert_contains "$b1" 'scope:        scope 1' "c1 scope"; assert_contains "$b2" 'scope:        scope 2' "c2 scope"
  assert_contains "$b1" 'files:        file1' "c1 files"; assert_contains "$b2" 'files:        file2' "c2 files"
  assert_contains "$b1" 'verification: true' "c1 verification"; assert_contains "$b2" 'verification: true' "c2 verification"
  echo "ok: completed read surfaces render total slots and one cumulative final range"
}

scenario_read_surfaces_byte_identical() {
  local kind repo issue file rel body checkpoint surface got rc want report rrel sha direct ledger
  mkdir -p "$EXPECTED_OUT"
  for kind in legacy one; do
    issue="slot-read-bytes-$kind"; repo="$(make_repo "$issue")"; approve_master_for_state "$repo"
    if [[ "$kind" == legacy ]]; then
      body='# Legacy implementation'; file="$(write_plan "$repo" 0001 '' "$body")"
    else
      body=$'# One-slot implementation\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | only | fA | true |'
      file="$(write_plan "$repo" 0001 'commit_slots: 1' "$body")"
    fi
    rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel" implementation_resume
    if [[ "$kind" == one ]]; then
      # Keep the pinned one-slot fixture on the pre-upgrade ledger path. New
      # projected records have dedicated assertions above and intentionally add
      # a gate-binding audit line; legacy records must remain byte-identical.
      ledger="$repo/.seams/$issue/records/ledger.jsonl"
      yq -p json -o json -I0 'del(.binding_scheme, .binding_digest)' "$ledger" >"$ledger.tmp"; mv "$ledger.tmp" "$ledger"
    fi
    printf 'legacy-compatible\n' >"$repo/fA"; git -C "$repo" add fA

    checkpoint=staged
    for surface in state progress info record-show; do
      got="$TMP_ROOT/$issue-$surface-$checkpoint"
      case "$surface" in
        state|progress) rc="$(capture_cmd "$got" "$repo" "$surface")" ;;
        info) rc="$(capture_cmd "$got" "$repo" info 0001)" ;;
        record-show) rc="$(capture_cmd "$got" "$repo" record --show "$rel")" ;;
      esac
      assert_eq "$rc" 0 "$kind $surface staged status"; normalize_out "$got" "$repo" "$issue"
      want="$EXPECTED_OUT/read-surfaces-$surface-$checkpoint.txt"
      if [[ "${READ_SURFACES_REGEN:-0}" == 1 ]]; then cp "$got.norm" "$want"; else assert_bytes "$got.norm" "$want" "$kind $surface staged bytes"; fi
    done
    got="$TMP_ROOT/$issue-diff-staged"; rc="$(capture_cmd "$got" "$repo" diff 0001)"; assert_eq "$rc" 0 "$kind diff staged status"
    direct="$TMP_ROOT/$issue-diff-staged-direct"; { printf '# seam 0001 — not committed; staged diff:\n\n'; git -C "$repo" diff --cached; } >"$direct"
    assert_bytes "$got" "$direct" "$kind staged diff bytes"

    run "$repo" record "$rel" --outcome verified --source verifier-session:legacy >/dev/null || fail "$kind verified"
    report="$(write_lifecycle_report "$repo" 0001)"; rrel="${report#"$repo"/}"
    run "$repo" record "$rrel" --outcome approved --source agent-session:report-review >/dev/null || fail "$kind report approved"
    run "$repo" record "$rrel" --outcome committing --source agent-session:github >/dev/null || fail "$kind report intent"
    git -C "$repo" commit -qm final; sha="$(git -C "$repo" rev-parse HEAD)"
    run "$repo" record "$rrel" --outcome committed --source "commit:$sha" >/dev/null || fail "$kind report committed"
    run "$repo" record "$rrel" --outcome complete --source pr:1 >/dev/null || fail "$kind handoff"

    checkpoint=shipped
    for surface in state progress info record-show; do
      got="$TMP_ROOT/$issue-$surface-$checkpoint"
      case "$surface" in
        state|progress) rc="$(capture_cmd "$got" "$repo" "$surface")" ;;
        info) rc="$(capture_cmd "$got" "$repo" info 0001)" ;;
        record-show) rc="$(capture_cmd "$got" "$repo" record --show "$rel")" ;;
      esac
      assert_eq "$rc" 0 "$kind $surface shipped status"; normalize_out "$got" "$repo" "$issue"
      want="$EXPECTED_OUT/read-surfaces-$surface-$checkpoint.txt"
      if [[ "${READ_SURFACES_REGEN:-0}" == 1 ]]; then cp "$got.norm" "$want"; else assert_bytes "$got.norm" "$want" "$kind $surface shipped bytes"; fi
    done
    got="$TMP_ROOT/$issue-diff-shipped"; rc="$(capture_cmd "$got" "$repo" diff 0001)"; assert_eq "$rc" 0 "$kind diff shipped status"
    direct="$TMP_ROOT/$issue-diff-shipped-direct"; git -C "$repo" show "$sha" >"$direct"
    assert_bytes "$got" "$direct" "$kind shipped diff bytes"
  done
  echo "ok: legacy and explicit one-slot read surfaces remain byte-identical"
}

scenario_read_surfaces_missing_base() {
  local repo file rel sha1 info out rc
  repo="$(make_repo slot-read-missing-base)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  printf 'slot one\n' >"$repo/f1"; git -C "$repo" add f1
  sha1="$(slot_commit_cycle "$repo" "$rel" 0001 c1)"
  git -C "$repo" reset --hard -q HEAD~1
  git -C "$repo" reflog expire --expire=now --all
  git -C "$repo" gc --prune=now -q
  info="$(run "$repo" info 0001)"
  assert_contains "$info" '## Slots (c1/c3 committed)' "missing-base ledger row"
  assert_contains "$info" "(cumulative diff unavailable: slot commit ${sha1:0:9}^ is not resolvable locally" "missing-base visible diagnostic"
  out="$TMP_ROOT/read-missing-base.diff"; rc="$(capture_cmd "$out" "$repo" diff 0001)"
  [[ "$rc" != 0 ]] || fail "missing-base seams diff must fail"
  assert_contains "$(cat "$out")" '# seam 0001 — mid-loop (c1/c3 committed); cumulative diff (recorded slots + staged):' "missing-base diff header"
  assert_contains "$(cat "$out")" 'fatal:' "missing-base loud git failure"
  echo "ok: missing first-slot base is visible in info and loud in diff"
}

scenario_read_surfaces_missing_final() {
  local repo file rel run1 sha1 report rrel final info out rc
  repo="$(make_repo slot-read-missing-final)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  printf 'slot one\n' >"$repo/f1"; git -C "$repo" add f1
  run1="$(capture_slot "$repo" 0001 c1)" || fail "missing-final c1 capture"
  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:slot-implementer >/dev/null
  git -C "$repo" commit --allow-empty -qm c1; sha1="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$sha1" --evidence "$run1" >/dev/null
  printf 'slot two\n' >"$repo/f2"; git -C "$repo" add f2
  run "$repo" record "$rel" --outcome verified --source verifier-session:slot-tests --evidence "$(capture_extended "$repo" 0001)" >/dev/null
  report="$(write_lifecycle_report "$repo" 0001)"; rrel="${report#"$repo"/}"
  run "$repo" record "$rrel" --outcome approved --source agent-session:report-review >/dev/null
  run "$repo" record "$rrel" --outcome committing --source agent-session:github >/dev/null
  git -C "$repo" commit -qm final; final="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record "$rrel" --outcome committed --source "commit:$final" >/dev/null
  run "$repo" record "$rrel" --outcome complete --source pr:1 >/dev/null
  git -C "$repo" reset --hard -q HEAD~1
  git -C "$repo" reflog expire --expire=now --all
  git -C "$repo" gc --prune=now -q

  info="$(run "$repo" info 0001)"
  assert_contains "$info" "commit:       ${final:0:9}" "missing-final ledger commit"
  assert_contains "$info" '## Slots (c2/c2 committed)' "missing-final total slots"
  assert_contains "$info" "c1  sha: ${sha1:0:9}" "missing-final c1 row"
  assert_contains "$info" "c2  sha: ${final:0:9}  (final commit" "missing-final final row"
  assert_contains "$info" "(cumulative diff ${sha1:0:9}^..${final:0:9} unavailable: final commit ${final:0:9} not resolvable locally" "truthful missing-final diagnostic"
  if grep -Fq 'first slot commit' <<<"$info"; then fail "missing-final diagnostic falsely blamed first slot" "$info"; fi
  out="$TMP_ROOT/read-missing-final.diff"; rc="$(capture_cmd "$out" "$repo" diff 0001)"
  [[ "$rc" != 0 ]] || fail "missing-final seams diff must fail"
  assert_contains "$(cat "$out")" "# seam 0001 — cumulative diff ${sha1:0:9}^..${final:0:9} (1 recorded slots + final commit)" "missing-final cumulative header"
  assert_contains "$(cat "$out")" 'fatal:' "missing-final loud git failure"
  echo "ok: missing final object is attributed truthfully and fails cumulative diff loudly"
}

scenario_binding_projection_unit() {
  local dir original changed human review d f out
  dir="$TMP_ROOT/binding-unit"; mkdir -p "$dir"; original="$dir/original.md"
  cat >"$original" <<'PLAN'
---
artifact: seam_plan
commit_slots: 2
title: Bound bytes
---
# Bound body

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | one | a | `test one` |
| c2 | two | b | test two |

## Risk
Retained exactly.
PLAN
  out="$(base_projection "$original")" || fail "base projection should compute"
  assert_contains "$out" 'title: Bound bytes' "base retains other front matter"
  assert_contains "$out" '## Risk' "base retains later sections"
  assert_not_contains "$out" 'commit_slots:' "base excludes declaration"
  assert_not_contains "$out" '## Planned Commits' "base excludes table section"
  human="$(binding_digest "$original" seams-plan-human-v1)"; review="$(binding_digest "$original" seams-plan-review-v1)"
  [[ "$human" =~ ^[0-9a-f]{64}$ && "$review" =~ ^[0-9a-f]{64}$ ]] || fail "binding digests must be sha256"

  changed="$dir/changed.md"
  awk '
    /^\| c1 / { print "| c2 | changed | z | test two |"; next }
    /^\| c2 / { print "| c1 | moved | y | `test one` |"; next }
    { print }
  ' "$original" >"$changed"
  assert_eq "$(binding_digest "$changed" seams-plan-human-v1)" "$human" "human ignores table edits"
  assert_eq "$(binding_digest "$changed" seams-plan-review-v1)" "$review" "review binds sorted command multiset"
  sed -i.bak 's/test two/test three/' "$changed"; rm -f "$changed.bak"
  assert_eq "$(binding_digest "$changed" seams-plan-human-v1)" "$human" "human ignores command edits"
  d="$(binding_digest "$changed" seams-plan-review-v1)"; [[ "$d" != "$review" ]] || fail "review command edit must stale"

  f="$dir/added.md"; cp "$original" "$f"; sed -i.bak 's/commit_slots: 2/commit_slots: 3/; /| c2 /a\
| c3 | three | c | test three |
' "$f"; rm -f "$f.bak"
  assert_eq "$(binding_digest "$f" seams-plan-human-v1)" "$human" "human ignores added row"
  [[ "$(binding_digest "$f" seams-plan-review-v1)" != "$review" ]] || fail "added command must stale reviewer"
  sed -i.bak 's/commit_slots: 3/commit_slots: 1/; /| c2 /d; /| c3 /d' "$f"; rm -f "$f.bak"
  assert_eq "$(binding_digest "$f" seams-plan-human-v1)" "$human" "human ignores removed row"
  [[ "$(binding_digest "$f" seams-plan-review-v1)" != "$review" ]] || fail "removed command must stale reviewer"

  f="$dir/duplicates.md"; cp "$original" "$f"; sed -i.bak 's/test two/test one/' "$f"; rm -f "$f.bak"
  d="$(binding_digest "$f" seams-plan-review-v1)"; sed -i.bak '/| c2 /d; s/commit_slots: 2/commit_slots: 1/' "$f"; rm -f "$f.bak"
  [[ "$(binding_digest "$f" seams-plan-review-v1)" != "$d" ]] || fail "duplicate command multiplicity must bind"

  for f in duplicate-heading duplicate-slots unclosed; do cp "$original" "$dir/$f.md"; done
  printf '\n## Planned Commits\n' >>"$dir/duplicate-heading.md"
  sed -i.bak '/^commit_slots:/a\
commit_slots: 2
' "$dir/duplicate-slots.md"; rm -f "$dir/duplicate-slots.md.bak"
  # Remove the second delimiter only to leave front matter unclosed.
  awk 'BEGIN{n=0} /^---$/{n++; if(n==2) next} {print}' "$original" >"$dir/unclosed.md"
  for f in duplicate-heading duplicate-slots unclosed; do
    if binding_digest "$dir/$f.md" seams-plan-human-v1 >/dev/null 2>&1; then fail "$f projection must fail closed"; fi
  done
  if binding_digest "$original" seams-plan-future-v9 >/dev/null 2>&1; then fail "unknown scheme must fail closed"; fi
  echo "ok: projected binding byte excision, command multiset, duplicate preservation, and fail-closed cases"
}

scenario_projected_approval_currency() {
  local repo file rel ledger out info before after
  repo="$(make_repo slot-binding-currency)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"; ledger="$repo/.seams/slot-binding-currency/records/ledger.jsonl"
  run "$repo" record "$rel" --outcome approved --source agent-session:binding-review >/dev/null
  out="$(tail -n1 "$ledger")"
  assert_eq "$(yq -p json -r '.binding_scheme' <<<"$out")" seams-plan-review-v1 "review scheme persisted"
  [[ "$(yq -p json -r '.binding_digest' <<<"$out")" =~ ^[0-9a-f]{64}$ ]] || fail "review binding digest persisted"
  sed -i.bak 's/| c1 | scope 1 |/| c1 | changed scope |/' "$file"; rm -f "$file.bak"
  info="$(run "$repo" info 0001)"; assert_contains "$info" 'status:       implementation' "scope edit remains approved"; assert_contains "$info" 'unchanged_since_review: yes' "info reports review contract"
  before="$(wc -l <"$ledger" | tr -d ' ')"; out="$(run "$repo" record "$rel" --outcome approved --source agent-session:binding-review)"; after="$(wc -l <"$ledger" | tr -d ' ')"
  assert_contains "$out" 'already recorded' "binding-neutral approval no-op"; assert_eq "$after" "$before" "no-op adds no record"
  sed -i.bak 's/| c2 | scope 2 | file2 | true |/| c2 | scope 2 | file2 | false |/' "$file"; rm -f "$file.bak"
  info="$(run "$repo" info 0001)"; assert_contains "$info" 'status:       plan_review' "command edit reopens review"; assert_contains "$info" 'unchanged_since_review: no' "command edit stales review contract"
  run "$repo" record "$rel" --outcome approved --source agent-session:binding-review-2 >/dev/null
  printf '\n## Risk\nNew prose.\n' >>"$file"; assert_contains "$(run "$repo" info 0001)" 'status:       plan_review' "body edit outside Planned Commits reopens review"
  echo "ok: projected reviewer approval currency, no-op, and info contract labels"
}

scenario_projected_human_gate() {
  local repo file rel state ledger
  repo="$(make_repo slot-binding-human)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"
  sed -i.bak 's/tier: 1/tier: 3/; s/requires_human_approval: false/requires_human_approval: true/' "$file"; rm -f "$file.bak"
  run "$repo" record "$rel" --outcome approved --source agent-session:review-1 >/dev/null
  run "$repo" record "$rel" --outcome approved --source discuss-session:human-1 >/dev/null
  ledger="$repo/.seams/slot-binding-human/records/ledger.jsonl"
  assert_eq "$(ART="$rel" yq ea -p json -r 'select(.artifact == strenv(ART) and .record == "plan_human") | .binding_scheme' "$ledger")" seams-plan-human-v1 "human scheme persisted"
  sed -i.bak 's/commit_slots: 2/commit_slots: 3/; s/| c2 | scope 2 | file2 | true |/| c2 | scope 2 | file2 | false |\
| c3 | scope 3 | file3 | true |/' "$file"; rm -f "$file.bak"
  state="$(run "$repo" state)"; assert_contains "$state" 'stage:        plan_review' "recut command change re-gates reviewer"
  run "$repo" record "$rel" --outcome approved --source agent-session:review-2 >/dev/null
  state="$(run "$repo" state)"; assert_contains "$state" 'stage:        implementation' "human survives valid recut"
  sed -i.bak 's/title: "Lifecycle 0001"/title: "Changed title"/' "$file"; rm -f "$file.bak"
  run "$repo" record "$rel" --outcome approved --source agent-session:review-3 >/dev/null
  assert_contains "$(run "$repo" state)" 'stage:        plan_human_review' "non-table edit re-gates human"
  echo "ok: Tier 3 projected human gate survives recuts but not bound-byte edits"
}

scenario_projected_fail_closed_and_legacy() {
  local repo file rel original ledger info
  repo="$(make_repo slot-binding-failclosed)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"; original="$TMP_ROOT/binding-original"; cp "$file" "$original"
  run "$repo" record "$rel" --outcome approved --source agent-session:review >/dev/null
  printf '\n## Planned Commits\n' >>"$file"; assert_contains "$(run "$repo" state)" 'stage:        plan_review' "malformed projection fails closed"
  if run "$repo" matter --check "$rel" >/dev/null; then fail "duplicate heading should fail lint"; fi
  cp "$original" "$file"; assert_contains "$(run "$repo" state)" 'stage:        implementation' "byte restoration restores projection"

  ledger="$repo/.seams/slot-binding-failclosed/records/ledger.jsonl"
  yq -p json -o json -I0 'del(.binding_scheme, .binding_digest)' "$ledger" >"$ledger.tmp"; mv "$ledger.tmp" "$ledger"
  assert_contains "$(run "$repo" state)" 'stage:        implementation' "legacy unchanged approval remains current"
  sed -i.bak 's/| c1 | scope 1 |/| c1 | legacy scope |/' "$file"; rm -f "$file.bak"
  info="$(run "$repo" info 0001)"; assert_contains "$info" 'status:       plan_review' "legacy table edit costs reapproval"
  run "$repo" record "$rel" --outcome approved --source agent-session:review-legacy >/dev/null
  sed -i.bak 's/| c1 | legacy scope |/| c1 | rebound scope |/' "$file"; rm -f "$file.bak"
  assert_contains "$(run "$repo" info 0001)" 'status:       implementation' "rebound projected approval permits table edit"
  echo "ok: malformed projections fail closed and legacy records use whole-file fallback once"
}

scenario_projected_recut_stales_impl_facts() {
  local repo file rel c1 state
  repo="$(make_repo slot-binding-recut)"; approve_master_for_state "$repo"; file="$(write_slot_plan "$repo" 0001 3)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  c1="$(slot_commit_cycle "$repo" "$rel" 0001 c1)"
  sed -i.bak 's/| c2 | scope 2 | file2 | true |/| c2 | scope 2 | file2 | false |/' "$file"; rm -f "$file.bak"
  assert_contains "$(run "$repo" state)" 'stage:        plan_review' "recut stales reviewer"
  run "$repo" record "$rel" --outcome approved --source agent-session:review-2 >/dev/null
  state="$(run "$repo" state)"; assert_contains "$state" 'stage:        implementation' "whole-file started fact is stale"
  run "$repo" record "$rel" --outcome started --source agent-session:impl-2 >/dev/null
  state="$(run "$repo" state)"; assert_contains "$state" 'stage:        slot_commit' "fresh started resumes slots"; assert_contains "$state" 'committing --slot c2' "c1 commit remains recorded"
  [[ -n "$c1" ]] || fail "c1 commit missing"
  echo "ok: projected reapproval does not preserve whole-file implementation facts"
}

if [[ "${READ_SURFACES_REGEN:-0}" == 1 ]]; then
  scenario_read_surfaces_byte_identical
  exit 0
fi

scenario_authoring
scenario_contract_pairs_and_field_types
scenario_row_and_framing_negatives
scenario_canonical_bytes
scenario_binding_projection_unit
scenario_projected_approval_currency
scenario_projected_human_gate
scenario_projected_fail_closed_and_legacy
scenario_projected_recut_stales_impl_facts
scenario_legacy_and_non_plan
scenario_guidance_help_and_options
scenario_malformed_table_hint
scenario_slot_happy_routing_and_separation
scenario_fr15_gate_slotted
scenario_capture_and_evidence_validation
scenario_stale_snapshot_floor_and_legacy_shape
scenario_persistence_idempotency_decimal_and_ancestry
scenario_evidence_snapshot_pinning_and_cmd_record_guard
scenario_read_surfaces_midloop
scenario_read_surfaces_cumulative_final
scenario_read_surfaces_byte_identical
scenario_read_surfaces_missing_base
scenario_read_surfaces_missing_final

echo "All seams slot scenarios passed."
