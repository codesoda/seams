#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic FR-13 lifecycle walk. Every lifecycle mutation and every executed
# check — intermediate slot rows, the verifier-owned final-slot smoke check,
# and the verifier-owned extended pass — comes from fresh `seams state` output.
# Actor-owned file edits, commits, and plan/report authoring follow next_action
# narration.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="${SEAMS_BIN:-$ROOT/bin/seams.sh}"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-e2e-scenarios.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off
export GIT_AUTHOR_DATE='2026-01-02T03:04:05Z'
export GIT_COMMITTER_DATE='2026-01-02T03:04:05Z'

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }

run() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" "$@" 2>&1); }
author() { local repo="$1" body="$2"; shift 2; (cd "$repo" && printf '%s\n' "$body" | "$SEAMS" "$@" 2>&1); }
state_out() { run "$1" state; }

assert_stage() {
  local state="$1" expected="$2" actual count
  actual="$(sed -n 's/^stage:[[:space:]]*//p' <<<"$state")"
  count="$(printf '%s\n' "$actual" | awk 'NF { n++ } END { print n + 0 }')"
  assert_eq "$count" 1 "stage line count"
  assert_eq "$actual" "$expected" "stage"
}

assert_status() {
  local state="$1" expected="$2" actual count
  actual="$(sed -n 's/^[[:space:]]*status:[[:space:]]*//p' <<<"$state")"
  count="$(printf '%s\n' "$actual" | awk 'NF { n++ } END { print n + 0 }')"
  assert_eq "$count" 1 "status line count"
  assert_eq "$actual" "$expected" "status"
}

extract_record_cmd() {
  local state="$1" token="$2" matches="" count line
  while IFS= read -r line; do
    line="${line#"${line%%[![:space:]]*}"}"
    if [[ "$line" == seams\ record\ * && "$line" == *"$token"* ]]; then
      matches+="${matches:+$'\n'}$line"
    fi
  done <<<"$state"
  count="$(printf '%s\n' "$matches" | awk 'NF { n++ } END { print n + 0 }')"
  [[ "$count" -eq 1 ]] || fail "expected one printed record command containing '$token', got $count" "$state"
  printf '%s' "$matches"
}

extract_labeled_cmd() {
  local state="$1" label="$2" matches count
  matches="$(sed -n "s/^[[:space:]]*$label:[[:space:]]*//p" <<<"$state")"
  count="$(printf '%s\n' "$matches" | awk 'NF { n++ } END { print n + 0 }')"
  [[ "$count" -eq 1 ]] || fail "expected one printed $label command, got $count" "$state"
  printf '%s' "$matches"
}

subst() {
  local cmd="$1" pair key value raw="$1"
  shift
  for pair in "$@"; do
    key="${pair%%=*}"
    value="${pair#*=}"
    cmd="${cmd//<$key>/$value}"
  done
  [[ "$cmd" != *'<'* ]] || fail "printed command retains an unsubstituted placeholder" "$raw"
  printf '%s' "$cmd"
}

exec_printed() {
  local repo="$1" cmd="$2" runnable
  [[ "$cmd" == seams\ * ]] || fail "printed command does not start with seams" "$cmd"
  runnable="\"$SEAMS\" ${cmd#seams }"
  (cd "$repo" && bash -c "$runnable" 2>&1)
}

run_id_from() {
  local out="$1" run_id count
  run_id="$(sed -n 's/^run_id:[[:space:]]*//p' <<<"$out")"
  count="$(printf '%s\n' "$run_id" | awk 'NF { n++ } END { print n + 0 }')"
  [[ "$count" -eq 1 ]] || fail "expected one run_id line, got $count" "$out"
  printf '%s' "$run_id"
}

cold_expect() {
  local repo="$1" expected="$2" out
  out="$(run "$repo" state --expect "$expected")" || fail "fresh state process did not reach $expected" "$out"
  assert_eq "$out" "stage: $expected" "state --expect $expected"
}

make_repo() {
  local name="${1:-e2e-walk}" repo="$TMP_ROOT/${1:-e2e-walk}"
  mkdir -p "$repo/.seams/$name" "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS e2e test"
  git -C "$repo" config user.email "seams-e2e@example.test"
  # Mirror `seams setup`: .seams/ is git-excluded in real checkouts, so ledger
  # appends and artifact prose never enter the tree verified evidence binds.
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
plan = "docs/plans/master.md"
TOML
  printf '%s' "$repo"
}

approve_master_for_state() {
  local repo="$1" sha issue
  issue="$(basename "$repo")"
  cat >"$repo/docs/plans/master.md" <<MASTER
---
artifact: master_plan
issue: $issue
title: Scenario master
---
# Master plan
MASTER
  git -C "$repo" add docs/plans/master.md
  git -C "$repo" commit -qm seed
  run "$repo" record docs/plans/master.md --outcome approved --source agent-session:master-review >/dev/null
  run "$repo" record docs/plans/master.md --outcome approved --source discuss-session:master-human >/dev/null
  run "$repo" record docs/plans/master.md --outcome committing --source agent-session:master-github >/dev/null
  git -C "$repo" commit -qm 'publish master' --allow-empty
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  run "$repo" record docs/plans/master.md --outcome committed --source "commit:$sha" >/dev/null
  run "$repo" record docs/plans/master.md --outcome complete --source pr:1 >/dev/null
}

record_slot_block() {
  local audit="$1" slot="$2"
  awk -v token="slot_commit:committed (slot: $slot)" '
    index($0, token) { shown=1; print; next }
    shown && /^ *[0-9]+\. / { exit }
    shown { print }
  ' <<<"$audit"
}

scenario_fr13_walk() {
  local repo plan_rel report_rel body state cmd out verify_out run1 run2 sha1 sha2 final_sha
  local smoke_out ext_out ext_run bad progress audit b1 b2 ledger review_counts slot_count
  repo="$(make_repo)"
  approve_master_for_state "$repo"

  body=$'# Walk\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |\n| c1 | first fixture | f1 | test -f f1 |\n| c2 | second fixture | f2 | test -f f2 |\n| c3 | final fixture | f3 | test -f f3 |'
  out="$(author "$repo" "$body" plan --seam 1 --checklist CH-001 --slug walk --tier 1 --title Walk --commit-slots 3)" \
    || fail "fixture plan authoring failed" "$out"
  plan_rel='.seams/e2e-walk/0001-CH-001-walk-plan.md'
  [[ -f "$repo/$plan_rel" ]] || fail "fixture plan was not authored"

  state="$(state_out "$repo")"; assert_stage "$state" plan_review
  cmd="$(extract_record_cmd "$state" ' --outcome approved --source ')"
  cmd="$(subst "$cmd" reviewer-session-id=e2e-reviewer)"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed plan approval failed" "$out"

  state="$(state_out "$repo")"; assert_stage "$state" implementation
  cmd="$(extract_record_cmd "$state" ' --outcome started --source ')"
  cmd="$(subst "$cmd" implementer-session-id=e2e-implementer)"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed implementation start failed" "$out"

  cold_expect "$repo" slot_commit
  state="$(state_out "$repo")"; assert_stage "$state" slot_commit
  assert_status "$state" 'implementing (c0/c3 committed)'
  cmd="$(extract_labeled_cmd "$state" verify)"
  assert_eq "$cmd" 'seams verify --seam 0001 --slot c1' "c1 printed verify"
  printf 'one\n' >"$repo/f1"
  verify_out="$(exec_printed "$repo" "$cmd")" || fail "printed c1 verify failed" "$verify_out"
  assert_contains "$verify_out" 'close the slot: record committing --slot c1' "intermediate closing hint"
  run1="$(run_id_from "$verify_out")"
  state="$(state_out "$repo")"
  cmd="$(extract_record_cmd "$state" ' --outcome committing --slot c1 --source ')"
  cmd="$(subst "$cmd" implementer-session-id=e2e-implementer)"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed c1 intent failed" "$out"
  git -C "$repo" add f1
  git -C "$repo" commit -qm 'slot c1'
  sha1="$(git -C "$repo" rev-parse --short HEAD)"
  state="$(state_out "$repo")"
  cmd="$(extract_record_cmd "$state" ' --outcome committed --slot c1 --source ')"
  cmd="$(subst "$cmd" "sha=$sha1" "seams-verify-run-id=$run1")"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed c1 completion failed" "$out"

  cold_expect "$repo" slot_commit
  state="$(state_out "$repo")"; assert_stage "$state" slot_commit
  assert_status "$state" 'implementing (c1/c3 committed)'

  printf 'two\n' >"$repo/f2"
  cmd="$(extract_labeled_cmd "$state" verify)"
  assert_eq "$cmd" 'seams verify --seam 0001 --slot c2' "c2 printed verify"
  verify_out="$(exec_printed "$repo" "$cmd")" || fail "printed c2 verify failed" "$verify_out"
  run2="$(run_id_from "$verify_out")"
  state="$(state_out "$repo")"
  cmd="$(extract_record_cmd "$state" ' --outcome committing --slot c2 --source ')"
  cmd="$(subst "$cmd" implementer-session-id=e2e-implementer)"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed c2 intent failed" "$out"
  git -C "$repo" add f2
  git -C "$repo" commit -qm 'slot c2'
  sha2="$(git -C "$repo" rev-parse --short HEAD)"
  cold_expect "$repo" slot_commit_reconcile
  state="$(state_out "$repo")"; assert_stage "$state" slot_commit_reconcile
  assert_status "$state" 'implementing (c1/c3 committed; c2 intent pending)'
  cmd="$(extract_record_cmd "$state" ' --outcome committed --slot c2 --source ')"
  cmd="$(subst "$cmd" "sha=$sha2" "seams-verify-run-id=$run2")"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed c2 reconcile completion failed" "$out"

  printf 'three\n' >"$repo/f3"
  git -C "$repo" add f3
  cold_expect "$repo" implementation_resume
  state="$(state_out "$repo")"; assert_stage "$state" implementation_resume
  assert_status "$state" 'implementing (c2/c3 committed; final slot c3 pending)'
  cmd="$(extract_labeled_cmd "$state" smoke)"
  assert_eq "$cmd" 'seams verify --seam 0001 --slot c3' "final-slot smoke command"
  smoke_out="$(exec_printed "$repo" "$cmd")" || fail "printed c3 smoke check failed" "$smoke_out"
  assert_contains "$smoke_out" 'final slot c3: no slot record' "final-slot closing hint"
  if grep -Fq 'close the slot: record committing --slot c3' <<<"$smoke_out"; then fail "final-slot hint still recommends a slot record" "$smoke_out"; fi
  cmd="$(extract_labeled_cmd "$state" extended)"
  cmd="$(subst "$cmd" 'command=test -f f3')"
  ext_out="$(exec_printed "$repo" "$cmd")" || fail "extended verification failed" "$ext_out"
  ext_run="$(run_id_from "$ext_out")"
  assert_contains "$ext_out" 'first pass targets the seam plan' "extended-run hint names the plan target"
  if grep -Fq 'seams record <report>' <<<"$ext_out"; then fail "extended-run hint still hard-codes the report target" "$ext_out"; fi
  state="$(state_out "$repo")"
  cmd="$(extract_record_cmd "$state" ' --outcome verified --source ')"
  bad="$(subst "$cmd" verifier-session-id=e2e-verifier "seams-verify-run-id=$run2")"
  if out="$(exec_printed "$repo" "$bad")"; then fail "slot smoke evidence must not satisfy verified" "$out"; fi
  assert_contains "$out" 'slot provenance' "slot-evidence rejection reason"
  cmd="$(subst "$cmd" verifier-session-id=e2e-verifier "seams-verify-run-id=$ext_run")"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed implementation verification record failed" "$out"

  body=$'# Report\n\nThe three-slot fixture completed its lifecycle.'
  out="$(author "$repo" "$body" report --seam 1 --checklist CH-001 --slug walk --tier 1 --title Walk)" \
    || fail "fixture report authoring failed" "$out"
  report_rel='.seams/e2e-walk/0001-CH-001-walk-report.md'
  [[ -f "$repo/$report_rel" ]] || fail "fixture report was not authored"
  state="$(state_out "$repo")"; assert_stage "$state" report_review
  cmd="$(extract_record_cmd "$state" ' --outcome approved --source ')"
  cmd="$(subst "$cmd" reviewer-session-id=e2e-report-reviewer)"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed report approval failed" "$out"

  state="$(state_out "$repo")"; assert_stage "$state" commit
  cmd="$(extract_record_cmd "$state" ' --outcome committing --source ')"
  cmd="$(subst "$cmd" github-session-id=e2e-github)"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed final commit intent failed" "$out"
  git -C "$repo" add -A
  git -C "$repo" commit -qm 'final slot and report'
  final_sha="$(git -C "$repo" rev-parse --short HEAD)"
  state="$(state_out "$repo")"
  cmd="$(extract_record_cmd "$state" ' --outcome committed --source ')"
  cmd="$(subst "$cmd" "sha=$final_sha")"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed final commit completion failed" "$out"

  state="$(state_out "$repo")"; assert_stage "$state" handoff
  cmd="$(extract_record_cmd "$state" ' --outcome complete --source ')"
  cmd="$(subst "$cmd" pr-url-or-number=99)"
  out="$(exec_printed "$repo" "$cmd")" || fail "printed handoff completion failed" "$out"
  assert_contains "$out" 'SEAMS_PR_VERIFY=off — recording handoff WITHOUT verifying' "unverified handoff warning"

  cold_expect "$repo" fresh_seam
  progress="$(run "$repo" progress)"
  assert_contains "$progress" '0001' "progress seam id"
  assert_contains "$progress" 'Shipped' "progress shipped status"

  audit="$(run "$repo" record --show "$plan_rel")" || fail "plan record audit failed" "$audit"
  b1="$(record_slot_block "$audit" c1)"; b2="$(record_slot_block "$audit" c2)"
  assert_contains "$b1" 'resolvable, digest intact' "c1 evidence audit"
  assert_contains "$b2" 'resolvable, digest intact' "c2 evidence audit"
  assert_contains "$b1" 'slot_row (reviewed row snapshot):' "c1 slot row audit"
  assert_contains "$b2" 'slot_row (reviewed row snapshot):' "c2 slot row audit"

  ledger="$repo/.seams/e2e-walk/records/ledger.jsonl"
  review_counts="$(yq -p json -o tsv '[.artifact, .record, .outcome]' "$ledger" | awk -F '\t' -v p="$plan_rel" -v r="$report_rel" '$1 == p && $2 == "plan_review" && $3 == "approved" { plan++ } $1 == r && $2 == "report_review" && $3 == "approved" { report++ } END { print (plan + 0) ":" (report + 0) }')"
  assert_eq "$review_counts" '1:1' "one plan and one report adversarial approval"
  slot_count="$(yq -p json -o tsv '[.artifact, .record, .outcome]' "$ledger" | awk -F '\t' -v p="$plan_rel" '$1 == p && $2 == "slot_commit" && $3 == "committed" { n++ } END { print n + 0 }')"
  assert_eq "$slot_count" 2 "intermediate slot completion record count"

  echo "ok: FR-13 state-output-driven three-slot walk, reconcile restart, verifier-owned final-slot smoke + evidence-bound extended pass, final commit, and handoff"
}

scenario_projected_tier3_recut_walk() {
  local repo plan_rel plan ledger state out rid sha1 ext report_rel human_count
  repo="$(make_repo e2e-binding)"; approve_master_for_state "$repo"; plan_rel='.seams/e2e-binding/0001-CH-001-binding-plan.md'; plan="$repo/$plan_rel"
  cat >"$plan" <<'PLAN'
---
artifact: seam_plan
issue: e2e-binding
seam_id: "0001"
title: Binding walk
tier: 3
checklist_ids: ["CH-001"]
requires_human_approval: true
seam_kind: implementation
commit_slots: 2
---
# Binding walk

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | first | f1 | test -f f1 |
| c2 | final | f2 | test -f f2 |
PLAN
  run "$repo" record "$plan_rel" --outcome approved --source agent-session:review-1 >/dev/null
  run "$repo" record "$plan_rel" --outcome approved --source discuss-session:human-1 >/dev/null
  run "$repo" record "$plan_rel" --outcome started --source agent-session:impl-1 >/dev/null
  printf one >"$repo/f1"; rid="$(run_id_from "$(run "$repo" verify --seam 0001 --slot c1)")"
  run "$repo" record "$plan_rel" --outcome committing --slot c1 --source agent-session:impl-1 >/dev/null
  git -C "$repo" add f1; git -C "$repo" commit -qm c1; sha1="$(git -C "$repo" rev-parse --short HEAD)"
  run "$repo" record "$plan_rel" --outcome committed --slot c1 --source "commit:$sha1" --evidence "$rid" >/dev/null

  sed -i.bak 's/commit_slots: 2/commit_slots: 3/; s/| c2 | final | f2 | test -f f2 |/| c2 | second | f2 | test -s f2 |\
| c3 | final | f3 | test -f f3 |/' "$plan"; rm -f "$plan.bak"
  assert_stage "$(state_out "$repo")" plan_review
  run "$repo" record "$plan_rel" --outcome approved --source agent-session:review-2 >/dev/null
  state="$(state_out "$repo")"; assert_stage "$state" implementation
  ledger="$repo/.seams/e2e-binding/records/ledger.jsonl"; human_count="$(ART="$plan_rel" yq ea -p json -r 'select(.artifact == strenv(ART) and .record == "plan_human" and .outcome == "approved") | .record' "$ledger" | wc -l | tr -d ' ')"; assert_eq "$human_count" 1 "recut needs no second human approval"
  run "$repo" record "$plan_rel" --outcome started --source agent-session:impl-2 >/dev/null
  printf two >"$repo/f2"; rid="$(run_id_from "$(run "$repo" verify --seam 0001 --slot c2)")"
  run "$repo" record "$plan_rel" --outcome committing --slot c2 --source agent-session:impl-2 >/dev/null
  git -C "$repo" add f2; git -C "$repo" commit -qm c2; sha1="$(git -C "$repo" rev-parse --short HEAD)"
  run "$repo" record "$plan_rel" --outcome committed --slot c2 --source "commit:$sha1" --evidence "$rid" >/dev/null
  printf three >"$repo/f3"; git -C "$repo" add f3
  ext="$(run_id_from "$(run "$repo" verify --seam 0001 --label extended -- test -f f3)")"
  run "$repo" record "$plan_rel" --outcome verified --source verifier-session:e2e-binding --evidence "$ext" >/dev/null
  report_rel='.seams/e2e-binding/0001-CH-001-binding-report.md'
  cat >"$repo/$report_rel" <<'REPORT'
---
artifact: seam_report
issue: e2e-binding
seam_id: "0001"
title: Binding report
tier: 3
checklist_ids: ["CH-001"]
---
# Report
REPORT
  out="$(run "$repo" state)"; assert_stage "$out" report_review
  echo "ok: projected Tier 3 recut walk re-reviews without a second human gate and reaches report review"
}

scenario_fr13_walk
scenario_projected_tier3_recut_walk
