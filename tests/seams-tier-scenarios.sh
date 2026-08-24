#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic coverage for tiered ceremony (#63): tiers select which stages
# EXIST. t1 (fixer) runs its whole lifecycle on the scope artifact — one-line
# scope record, no plan/report documents, no review rounds — with the
# non-negotiable floor of one executed verification with captured evidence.
# Escalation (t1→t2→t3) is free and unilateral via a tier record;
# de-escalation requires the human. The Human Summary is authored at t3 only.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="${SEAMS_BIN:-$ROOT/bin/seams.sh}"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-tier-scenarios.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }

run() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" "$@" 2>&1); }
expect_fail() { local label="$1" repo="$2"; shift 2; if (cd "$repo" && "$SEAMS" "$@") >/dev/null 2>&1; then fail "$label: expected failure"; fi; }
state_field() { (cd "$1" && "$SEAMS" state 2>/dev/null) | awk -v key="$2" '$0 ~ "^" key ":[[:space:]]" { sub("^" key ":[[:space:]]*", ""); print; exit }'; }
run_id_of() { sed -n 's/^run_id: //p' <<<"$1"; }

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/.seams/$name" "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS tier test"
  git -C "$repo" config user.email "seams-tier@example.test"
  # Mirror `seams setup`: .seams/ never enters the tree the evidence binds.
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
  cat >"$repo/docs/plans/master.md" <<MASTER
---
artifact: master_plan
issue: $name
title: "Tier scenario master"
created_by: master_planner
---
# Master plan
- [ ] CH-001 tiered work
MASTER
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
plan = "docs/plans/master.md"
TOML
  git -C "$repo" add .
  git -C "$repo" commit -qm seed
  printf '%s' "$repo"
}

approve_master() {
  local repo="$1" sha
  run "$repo" record docs/plans/master.md --outcome approved --source agent-session:mp-rev >/dev/null
  run "$repo" record docs/plans/master.md --outcome approved --source discuss-session:mp-disc >/dev/null
  run "$repo" record docs/plans/master.md --outcome committing --source agent-session:mp-gh >/dev/null
  git -C "$repo" commit -qm 'publish master' --allow-empty
  sha="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record docs/plans/master.md --outcome committed --source "commit:$sha" >/dev/null
  run "$repo" record docs/plans/master.md --outcome complete --source pr:1 >/dev/null
}

write_scope() {
  local repo="$1" id="$2" tier="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-tier-scope.md"
  cat >"$file" <<SCOPE
---
artifact: seam_scope
issue: $(basename "$repo")
seam_id: "$id"
checklist_ids: [CH-001]
accomplishes: "Tier scenario seam $id"
boundary: "one file"
provisional_tier: $tier
---
SCOPE
  printf '%s' "$file"
}

# ── Scenario 1: the t1 fixer lifecycle rides the scope artifact ─────────────
# scope line → fix → one executed verify → record → commit → handoff, with
# zero plan/report documents and zero review rounds, resumable from the ledger.
scenario_t1_fixer_lifecycle() {
  local repo srel out run_id sha state_json
  repo="$(make_repo t1-lifecycle)"; approve_master "$repo"
  write_scope "$repo" 0001 1 >/dev/null
  srel=".seams/t1-lifecycle/0001-CH-001-tier-scope.md"

  # The scope record carries the one-line tier justification (#63) — required.
  out="$(run "$repo" state)"
  assert_contains "$out" '--details "<one-line tier justification>"' "scope_open demands the justification"
  expect_fail "scope recorded without justification" "$repo" record "$srel" --outcome recorded --source agent-session:scoper-1
  run "$repo" record "$srel" --outcome recorded --source agent-session:scoper-1 --details "t1: one-line doc fix" >/dev/null

  # t1 skips straight to the fixer stage: no plan, no plan review.
  assert_eq "$(state_field "$repo" stage)" t1_fix "recorded t1 scope routes to the fixer stage"
  out="$(run "$repo" state)"
  assert_contains "$out" 'Tier 1 fixer seam (#63)' "t1_fix next action"
  # Acceptance (#63): state never prints plan/report record commands for a t1 seam.
  assert_not_contains "$out" 'Launch the seam planner' "t1 never routes to the planner"
  assert_not_contains "$out" '-plan.md --outcome' "no plan record commands for t1"
  assert_not_contains "$out" '-report.md --outcome' "no report record commands for t1"

  # The t1 floor is non-negotiable: verified without evidence is rejected.
  echo fixed >"$repo/fix.txt"; git -C "$repo" add fix.txt
  expect_fail "t1 verified without evidence" "$repo" record "$srel" --outcome verified --source agent-session:fixer-1
  # ... and the commit gate demands a tree-bound verified.
  expect_fail "t1 commit before verified" "$repo" record "$srel" --outcome committing --source agent-session:gh-1

  out="$(run "$repo" verify --seam 1 -- true)" || fail "t1 verify run" "$out"
  run_id="$(run_id_of "$out")"
  run "$repo" record "$srel" --outcome verified --source agent-session:fixer-1 --evidence "$run_id" >/dev/null
  assert_eq "$(state_field "$repo" stage)" commit "tree-bound verified unlocks the t1 commit"

  run "$repo" record "$srel" --outcome committing --source agent-session:gh-1 >/dev/null
  assert_eq "$(state_field "$repo" stage)" commit_reconcile "commit intent is restart-safe"
  git -C "$repo" commit -qm 'fix: t1 seam 0001'
  sha="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record "$srel" --outcome committed --source "commit:$sha" >/dev/null
  assert_eq "$(state_field "$repo" stage)" handoff "committed t1 scope reaches handoff"
  run "$repo" record "$srel" --outcome complete --source pr:2 >/dev/null

  # The seam is complete and the ledger closed it — no plan/report ever existed.
  assert_eq "$(state_field "$repo" stage)" fresh_seam "complete t1 seam closes"
  [[ -z "$(ls "$repo/.seams/t1-lifecycle/"0001-*-plan.md 2>/dev/null || true)" ]] || fail "no plan document for t1"
  [[ -z "$(ls "$repo/.seams/t1-lifecycle/"0001-*-report.md 2>/dev/null || true)" ]] || fail "no report document for t1"
  out="$(run "$repo" progress)"
  assert_contains "$out" '## Shipped (1 committed)' "t1 seam ships in progress"
  assert_contains "$out" 'tier distribution: t1=1 t2=0 t3=0' "tier distribution reported"
  state_json="$(run "$repo" progress --json)"
  assert_eq "$(yq -p json -oy -r '.tiers.t1' <<<"$state_json")" 1 "tier distribution in progress JSON"

  # Digest binding still applies before work starts: editing a recorded t1
  # scope (before verified) reopens scope_open.
  write_scope "$repo" 0002 1 >/dev/null
  srel=".seams/t1-lifecycle/0002-CH-001-tier-scope.md"
  run "$repo" record "$srel" --outcome recorded --source agent-session:scoper-1 --details "t1: another one-liner" >/dev/null
  assert_eq "$(state_field "$repo" stage)" t1_fix "second t1 seam opens"
  printf 'edited\n' >>"$repo/$srel"
  assert_eq "$(state_field "$repo" stage)" scope_open "editing a recorded t1 scope reopens it"
  echo "ok: t1 fixer lifecycle rides the scope — no plan/report docs, floor enforced, resumable, shipped"
}

# ── Scenario 2: escalation is free and unilateral; de-escalation is human ──
scenario_tier_asymmetry() {
  local repo srel out state_json
  repo="$(make_repo tier-asymmetry)"; approve_master "$repo"
  write_scope "$repo" 0001 1 >/dev/null
  srel=".seams/tier-asymmetry/0001-CH-001-tier-scope.md"
  run "$repo" record "$srel" --outcome recorded --source agent-session:scoper-1 --details "t1: mechanical rename" >/dev/null
  assert_eq "$(state_field "$repo" stage)" t1_fix "starts at t1"

  # The state surface advertises only upward moves for agents.
  out="$(run "$repo" state)"
  assert_contains "$out" '--outcome escalated --target 2 --source agent-session:' "escalation to t2 offered"
  assert_contains "$out" '--outcome escalated --target 3 --source agent-session:' "escalation to t3 offered"
  assert_not_contains "$out" '--outcome deescalated' "no de-escalation offered at t1"

  # Escalation needs no approval and requires only its one-line reason.
  expect_fail "escalation without reason" "$repo" record "$srel" --outcome escalated --target 2 --source agent-session:fixer-1
  run "$repo" record "$srel" --outcome escalated --target 2 --source agent-session:fixer-1 --details "touches tests too" >/dev/null
  assert_eq "$(state_field "$repo" stage)" scope_recorded "escalated seam re-routes to the planner"
  out="$(run "$repo" state)"
  assert_contains "$out" 't2 minimal ceremony' "t2 route names the minimal ceremony"
  state_json="$(run "$repo" state --json)"
  assert_eq "$(yq -p json -oy -r '.current_seam.tier' <<<"$state_json")" 2 "ledger tier overrides front matter"

  # Idempotent re-record (restart safety).
  out="$(run "$repo" record "$srel" --outcome escalated --target 2 --source agent-session:fixer-1 --details "touches tests too")"
  assert_contains "$out" 'already recorded' "same-tier escalation is a no-op"

  # De-escalation without the human is rejected; asymmetric friction is the design.
  expect_fail "agent de-escalation rejected" "$repo" record "$srel" --outcome deescalated --target 1 --source agent-session:fixer-1 --details "nah"
  out="$(run "$repo" record "$srel" --outcome deescalated --target 1 --source agent-session:fixer-1 --details "nah" || true)"
  assert_contains "$out" 'human:' "rejection names the required human source"
  run "$repo" record "$srel" --outcome deescalated --target 1 --source human:chris --details "human: keep it a fixer" >/dev/null
  assert_eq "$(state_field "$repo" stage)" t1_fix "human de-escalation returns the fixer lane"

  # Escalating to t3 turns the human gate on for a t2 plan mid-flight.
  repo="$(make_repo tier-escalate-plan)"; approve_master "$repo"
  local prel=".seams/tier-escalate-plan/0001-CH-001-scenario-plan.md"
  cat >"$repo/$prel" <<'PLAN'
---
artifact: seam_plan
issue: tier-escalate-plan
seam_id: "0001"
title: "Escalating plan"
tier: 2
checklist_ids: ["CH-001"]
requires_human_approval: false
seam_kind: implementation
---
# Plan body
PLAN
  run "$repo" record "$prel" --outcome escalated --target 3 --source agent-session:planner-1 --details "schema surface discovered" >/dev/null
  run "$repo" record "$prel" --outcome approved --source agent-session:plan-review >/dev/null
  assert_eq "$(state_field "$repo" stage)" plan_human_review "t3 escalation adds the human gate"
  echo "ok: escalation is free/unilateral and recorded; de-escalation requires the human record"
}

# ── Scenario 3: the Human Summary is authored at t3 only ────────────────────
scenario_report_human_summary_by_tier() {
  local repo rel out body run2 tier
  for tier in 2 3; do
    repo="$(make_repo report-tier$tier)"; approve_master "$repo"
    rel=".seams/report-tier$tier/0001-CH-001-report-plan.md"
    cat >"$repo/$rel" <<PLAN
---
artifact: seam_plan
issue: report-tier$tier
seam_id: "0001"
title: "Report seam 0001"
tier: $tier
checklist_ids: ["CH-001"]
requires_human_approval: false
seam_kind: implementation
commit_slots: 1
---
# Plan

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | only | fileA | true |
PLAN
    run "$repo" record "$rel" --outcome approved --source agent-session:plan-review >/dev/null
    [[ "$tier" == 3 ]] && run "$repo" record "$rel" --outcome approved --source discuss-session:plan-human >/dev/null
    run "$repo" record "$rel" --outcome started --source agent-session:implementer >/dev/null
    echo a >"$repo/fileA"; git -C "$repo" add fileA
    out="$(run "$repo" verify --seam 1 --label final -- true)" || fail "verify t$tier" "$out"
    run2="$(run_id_of "$out")"
    out="$(run "$repo" report --seam 1 --from-verification --checklist CH-001 --slug report --tier "$tier" --title "Report seam 0001")" \
      || fail "generate t$tier report" "$out"
    body="$(cat "$repo/.seams/report-tier$tier/0001-CH-001-report-report.md")"
    if [[ "$tier" == 3 ]]; then
      assert_contains "$body" 'TODO (authored — the only surface the Tier 3 human gate reads)' "t3 report demands the authored Human Summary"
      assert_contains "$out" 'fill "Human Summary" and' "t3 generation asks for both authored sections"
    else
      assert_contains "$body" '(not authored below Tier 3' "t2 report carries the no-Human-Summary stamp"
      assert_not_contains "$body" 'TODO (authored — the only surface the Tier 3 human gate reads)' "t2 report has no Human Summary TODO"
      assert_contains "$out" 'ships no Human Summary' "t2 generation says no Human Summary is owed"
    fi
  done
  echo "ok: generated report authors the Human Summary at t3 only"
}

scenario_t1_fixer_lifecycle
scenario_tier_asymmetry
scenario_report_human_summary_by_tier
echo "All tier scenarios passed."
