#!/usr/bin/env bash
set -euo pipefail

# Hermetic FR-13 lifecycle walk. Every lifecycle mutation and each printed
# pending-slot check is executed from fresh `seams state` output. Actor-owned
# file edits, commits, and plan/report authoring follow next_action narration.
# The final extended check is the documented F1 bridge because state does not
# print that check yet.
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

extract_verify_cmd() {
  local state="$1" matches count
  matches="$(sed -n 's/^[[:space:]]*verify:[[:space:]]*//p' <<<"$state")"
  count="$(printf '%s\n' "$matches" | awk 'NF { n++ } END { print n + 0 }')"
  [[ "$count" -eq 1 ]] || fail "expected one printed verify command, got $count" "$state"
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
  local repo="$TMP_ROOT/e2e-walk"
  mkdir -p "$repo/.seams/e2e-walk" "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS e2e test"
  git -C "$repo" config user.email "seams-e2e@example.test"
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "e2e-walk"
branch_prefix = "feat/e2e-walk-"
plan = "docs/plans/master.md"
TOML
  printf '%s' "$repo"
}

approve_master_for_state() {
  local repo="$1" sha
  cat >"$repo/docs/plans/master.md" <<'MASTER'
---
artifact: master_plan
issue: e2e-walk
title: Scenario master
---
# Master plan
MASTER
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
  local f1b_out bridge_out progress audit b1 b2 ledger review_counts slot_count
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
  cmd="$(extract_verify_cmd "$state")"
  assert_eq "$cmd" 'seams verify --seam 0001 --slot c1' "c1 printed verify"
  printf 'one\n' >"$repo/f1"
  verify_out="$(exec_printed "$repo" "$cmd")" || fail "printed c1 verify failed" "$verify_out"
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
  cmd="$(extract_verify_cmd "$state")"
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
  # TODO @agent: CH-007 follow-up seam will remove this bridge — teach implementation_resume to print the final-slot check (F1a), fix the misleading 'verify --slot cN' closing hint (F1b), then drive this step from state output and update these pin assertions.
  state="$(state_out "$repo")"; assert_stage "$state" implementation_resume
  assert_status "$state" implementation_resume
  if grep -Eq '^[[:space:]]*verify:[[:space:]]+' <<<"$state"; then fail "F1a pin: implementation_resume unexpectedly prints verify" "$state"; fi
  if grep -Fq -- '--slot c3' <<<"$state"; then fail "F1a pin: implementation_resume unexpectedly mentions --slot c3" "$state"; fi
  f1b_out="$(run "$repo" verify --seam 0001 --slot c3)" || fail "F1b pin verify --slot c3 should currently succeed" "$f1b_out"
  assert_contains "$f1b_out" 'record committing --slot c3' "F1b misleading closing hint pin"
  bridge_out="$(run "$repo" verify --seam 0001 -- test -f f3)" || fail "F1 bridge extended verification failed" "$bridge_out"
  state="$(state_out "$repo")"
  cmd="$(extract_record_cmd "$state" ' --outcome verified --source ')"
  cmd="$(subst "$cmd" verifier-session-id=e2e-verifier)"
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

  echo "ok: FR-13 state-output-driven three-slot walk, reconcile restart, F1 pins, final commit, and handoff"
}

scenario_fr13_walk
