#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic scenario coverage for the decidable review gates (issue #62):
# blocker|note severity floor on changes_requested, tier-scaled round caps
# with --escalate as the only over-cap path, the lint-clean precondition on
# review verdicts (lint-not-review), and the loop-spiral escalation packet.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-gates-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off

fail() { printf 'Assertion failed: %s\n' "$1" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'"; return 0; }

state_field() {
  (cd "$1" && "$SEAMS" state 2>/dev/null) | awk -v key="$2" '$0 ~ "^" key ":[[:space:]]" { sub("^" key ":[[:space:]]*", ""); print; exit }'
}
record_out() {
  local repo="$1" file="$2"; shift 2
  (cd "$repo" && "$SEAMS" record "$file" "$@" 2>&1)
}
record_ok() {
  local out
  out="$(record_out "$@")" || fail "record expected to succeed: $*: $out"
  printf '%s' "$out"
}
record_fail() {
  local out rc=0
  out="$(record_out "$@")" || rc=$?
  [[ "$rc" != 0 ]] || fail "record expected to fail: $*: $out"
  printf '%s' "$out"
}

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/docs/plans" "$repo/.seams/$name"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS test"
  git -C "$repo" config user.email "seams-gates@example.test"
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
  cat >"$repo/docs/plans/master.md" <<'MASTER'
---
artifact: master_plan
issue: PLACEHOLDER
title: "Gates scenario master plan"
created_by: master_planner
---
# Master plan body

Checklist:
- [ ] CH-001 gates work
MASTER
  ISSUE="$name" yq --front-matter=process -i '.issue = strenv(ISSUE)' "$repo/docs/plans/master.md"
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
  record_ok "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-1 >/dev/null
  record_ok "$repo" docs/plans/master.md --outcome approved --source discuss-session:mp-disc-1 >/dev/null
  record_ok "$repo" docs/plans/master.md --outcome committing --source agent-session:mp-gh-1 >/dev/null
  git -C "$repo" add -A; git -C "$repo" commit -qm 'docs: master plan' --allow-empty
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  record_ok "$repo" docs/plans/master.md --outcome committed --source "commit:$sha" >/dev/null
  record_ok "$repo" docs/plans/master.md --outcome complete --source pr:1 >/dev/null
}

write_plan() {
  local repo="$1" id="$2" tier="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-gates-plan.md"
  cat >"$file" <<PLAN
---
artifact: seam_plan
issue: $(basename "$repo")
seam_id: "$id"
title: "Plan $id"
tier: $tier
checklist_ids: ["CH-001"]
seam_kind: implementation
requires_human_approval: false
created_by: seam_planner
---
# Plan body $id

Body text stays small and lint-clean.
PLAN
  printf '%s' "$file"
}

# ── Severity floor: every finding is [blocker]|[note]; only blockers round ──
scenario_severity_floor() {
  local repo rel out
  repo="$(make_repo sev-floor)"; approve_master "$repo"
  write_plan "$repo" 0001 3 >/dev/null
  rel=".seams/sev-floor/0001-CH-001-gates-plan.md"

  # No severity anywhere: rejected, and the error teaches the tag convention.
  out="$(record_fail "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. the error mapping drops the cause\n2. the retry loop rereads stale state')"
  assert_contains "$out" 'requires a severity on every finding' "untagged findings rejected"
  assert_contains "$out" '2 of 2 finding(s) carry none' "untagged count is per finding"
  assert_contains "$out" 'definitionally a note' "blocker definition rides the error"
  assert_eq "$(state_field "$repo" stage)" plan_review "rejected verdict did not mutate state"

  # One tagged, one not: still rejected (every finding needs a severity).
  out="$(record_fail "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. [blocker] the error mapping drops the cause\n2. the retry loop rereads stale state')"
  assert_contains "$out" '1 of 2 finding(s) carry none' "partially tagged findings rejected"

  # All notes: rejected — an all-notes verdict is approved_with_notes.
  out="$(record_fail "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. [note] the naming could be tighter\n2. [note] severity: note prose preference')"
  assert_contains "$out" 'only blockers open a review round' "all-notes CR rejected"
  assert_contains "$out" 'approved_with_notes' "rejection routes to the approval verdict"

  # A blocker (severity: line convention also counts) opens the round.
  out="$(record_ok "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. the error mapping drops the cause\n   severity: blocker\n2. [note] naming could be tighter')"
  assert_eq "$(state_field "$repo" stage)" plan_revision "blocker opened the revision round"

  # approved_with_notes carrying a [blocker] tag is a category error: flagged.
  printf '\nRevised per findings.\n' >>"$repo/$rel"
  out="$(record_ok "$repo" "$rel" --outcome approved_with_notes --source agent-session:rev-1 \
    --details '1. [blocker] left as note anyway')"
  assert_contains "$out" 'warning: approved_with_notes carries a [blocker]-tagged finding' "blocker-in-approval flagged"

  echo "ok: severity floor — untagged and all-notes changes_requested are rejected; blockers open rounds"
}

# ── Round caps + --escalate + the loop-spiral escalation packet ─────────────
scenario_round_caps_and_escalation() {
  local repo rel out
  repo="$(make_repo caps)"; approve_master "$repo"
  write_plan "$repo" 0001 2 >/dev/null
  rel=".seams/caps/0001-CH-001-gates-plan.md"

  # Tier 2 cap is 1: round 1 records, round 2 is the anomaly.
  record_ok "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. [blocker] acceptance criterion 2 has no check command' >/dev/null
  printf '\nRevised round 1.\n' >>"$repo/$rel"
  out="$(record_fail "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. [blocker] criterion 2 check still misses the failure path')"
  assert_contains "$out" 'would open review round 2' "cap rejection names the round"
  assert_contains "$out" 'tier-2 cap of 1 round(s)' "cap rejection names tier and cap"
  assert_contains "$out" 'Escalation packet' "rejection prints the escalation packet"
  assert_contains "$out" 'round cap: 1   changes_requested rounds this loop: 1' "packet counts the loop rounds"
  assert_contains "$out" 'round 1 (' "packet summarizes each prior round"
  assert_contains "$out" '1 blocker(s), 0 note(s)' "packet counts severities per round"
  assert_contains "$out" 'accept-with-notes' "packet offers accept-with-notes"
  assert_contains "$out" '--escalate' "packet offers the human-authorized round"
  assert_contains "$out" 're-scope' "packet offers re-scoping"
  assert_contains "$out" 'swap perspective' "packet offers the differently-primed reviewer"
  assert_eq "$(state_field "$repo" stage)" plan_review "over-cap rejection did not mutate state"

  # --escalate must carry the human authorization and records the round.
  out="$(record_fail "$repo" "$rel" --outcome approved --source agent-session:rev-1 --escalate 'nope')"
  assert_contains "$out" '--escalate applies only to changes_requested' "escalate is CR-only"
  out="$(record_ok "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --escalate 'human chose one more round in the escalation packet' \
    --details '1. [blocker] criterion 2 check still misses the failure path')"
  assert_contains "$out" 'escalation: round 2 exceeds the tier-2 cap of 1' "escalated record names the over-cap round"
  assert_eq "$(yq -p json -oy -r 'select(.outcome == "changes_requested") | .escalation // ""' \
    "$repo/.seams/caps/records/ledger.jsonl" | tail -1)" \
    'human chose one more round in the escalation packet' "ledger stores the escalation authorization"

  echo "ok: tier round caps reject over-cap rounds with the human packet; --escalate is the only path through"
}

# ── Master plan gate: widest cap (tier-3 semantics) and loop reset ──────────
scenario_master_plan_cap_and_reset() {
  local repo out
  repo="$(make_repo mp-caps)"

  record_ok "$repo" docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-1 \
    --details '1. [blocker] phase 2 depends on an API the plan never introduces' >/dev/null
  printf '\nRevised r1.\n' >>"$repo/docs/plans/master.md"
  record_ok "$repo" docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-1 \
    --details '1. [blocker] the introduced API contradicts checklist CH-001' >/dev/null
  printf '\nRevised r2.\n' >>"$repo/docs/plans/master.md"
  out="$(record_fail "$repo" docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-1 \
    --details '1. [blocker] round three finding')"
  assert_contains "$out" 'would open review round 3' "master plan round 3 is the anomaly"
  assert_contains "$out" 'changes_requested rounds this loop: 2' "packet counts both master rounds"
  assert_contains "$out" 'round 2 (' "packet lists round 2"

  # An approval closes the loop; a later reopened review counts from zero.
  record_ok "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-1 >/dev/null
  printf '\nPost-approval edit reopens review.\n' >>"$repo/docs/plans/master.md"
  assert_eq "$(state_field "$repo" stage)" master_plan_review "edit reopens master review"
  out="$(record_ok "$repo" docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-2 \
    --details '1. [blocker] fresh-loop finding')"
  assert_not_contains "$out" 'Escalation packet' "approval reset the loop counter"

  echo "ok: master plan review takes the widest cap and approvals reset the loop counter"
}

# ── Lint-not-review: matter --check covers the ritual surface; review needs it clean ──
scenario_lint_not_review() {
  local repo rel out i
  repo="$(make_repo lint)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null
  rel=".seams/lint/0001-CH-001-gates-plan.md"

  # Blow past the tier-1 hard cap (2x ~60 = 120 nonblank lines).
  for ((i = 0; i < 130; i++)); do printf 'Line %d of deliberate over-cap padding.\n' "$i" >>"$repo/$rel"; done
  out="$( (cd "$repo" && "$SEAMS" matter --check "$rel") 2>&1 )" && fail "over-cap body must fail lint" "$out"
  assert_contains "$out" 'over the Tier 1 hard cap of 120' "length lint names the hard cap"

  # The same text as a review finding is rejected: review verdicts require a
  # lint-clean artifact, so the reviewer never charges round-price for it.
  out="$(record_fail "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. [blocker] body is 132 nonblank lines — over the length guideline')"
  assert_contains "$out" 'fails lint' "review verdict on lint-dirty artifact rejected"
  assert_contains "$out" 'precondition for review verdicts' "rejection names the precondition"
  assert_contains "$out" 'illegal review finding' "rejection names the lint-not-review rule"
  out="$(record_fail "$repo" "$rel" --outcome approved --source agent-session:rev-1)"
  assert_contains "$out" 'fails lint' "approval on lint-dirty artifact rejected too"

  # A recorded waiver turns the failure into a note and reopens the gate.
  yq --front-matter=process -i '.length_waiver = "risk matrix genuinely spans the padding"' "$repo/$rel"
  out="$( (cd "$repo" && "$SEAMS" matter --check "$rel") 2>&1 )" || fail "waived over-cap body must pass lint" "$out"
  assert_contains "$out" 'length_waiver present' "waiver note surfaces"
  assert_not_contains "$out" 'FAIL' "waived length is not a failure"

  # Lint-shaped review findings are flagged even when they ride a blocker.
  out="$(record_ok "$repo" "$rel" --outcome changes_requested --source agent-session:rev-1 \
    --details '1. [blocker] body is 132 nonblank lines — over the length guideline')"
  assert_contains "$out" 'lint-shaped' "lint-expressible finding flagged"
  assert_contains "$out" 'illegal review finding' "flag names the rule"

  # Human Summary constraints: file paths fail a report, note a plan.
  cat >"$repo/.seams/lint/0002-CH-001-summary-report.md" <<'REPORT'
---
artifact: seam_report
issue: lint
seam_id: "0002"
title: "Summary lint"
tier: 1
checklist_ids: ["CH-001"]
created_by: seam_reporter
---
# Report

## Human Summary

Shipped the retry fix in src/retry/backoff.rs for resilient uploads.

## Risk Notes and Deferred Cleanup

None. Cleanup owner: TODO @agent follow up someday.
REPORT
  out="$( (cd "$repo" && "$SEAMS" matter --check .seams/lint/0002-CH-001-summary-report.md) 2>&1 )" \
    && fail "file path in a report Human Summary must fail lint" "$out"
  assert_contains "$out" 'file-path-shaped' "summary path lint names the finding"
  assert_contains "$out" 'product language' "summary lint states the constraint"
  assert_contains "$out" "without a 'TODO @agent: CH-XXX' checklist owner" "citation-shape note surfaces"

  # Present-tense comment rule: change-narrating comments in proposed code.
  printf '\n```rust\n// Changed the retry cap to 5\nlet cap = 5;\n```\n' >>"$repo/$rel"
  out="$( (cd "$repo" && "$SEAMS" matter --check "$rel") 2>&1 )" || fail "tense note must stay advisory" "$out"
  assert_contains "$out" 'present tense' "comment-tense note surfaces"

  echo "ok: lint covers length/summary/citation/tense surface and review verdicts require a lint-clean artifact"
}

scenario_severity_floor
scenario_round_caps_and_escalation
scenario_master_plan_cap_and_reset
scenario_lint_not_review
echo "seams-gates-scenarios: OK"
