#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic scenario coverage for the split digest binding (issue #60):
#   - execution integrity: `verified` records bind the tree hash of the
#     staged/cumulative change — report/plan prose edits never stale them;
#   - approval integrity: review approvals keep artifact content-digest
#     binding exactly as before;
#   - the commit gate requires a verified record whose tree hash equals the
#     tree being committed;
#   - evidence citations resolve by coverage, not run-id identity;
#   - migration: legacy verified records without a tree hash are stale in
#     flight but keep already-shipped seams intact.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-treebinding.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off

fail() { printf 'Assertion failed: %s\n' "$1" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'"; return 0; }

state_field() {
  (cd "$1" && "$SEAMS" state 2>/dev/null) | awk -v key="$2" '$0 ~ "^" key ":[[:space:]]" { sub("^" key ":[[:space:]]*", ""); print; exit }'
}
state_out() { (cd "$1" && "$SEAMS" state 2>/dev/null); }

record() {
  local repo="$1" file="$2"; shift 2
  local a outcome="" has_details=0
  local -a args=("$@")
  for ((i=0; i<${#args[@]}; i++)); do
    case "${args[$i]}" in
      --outcome) outcome="${args[$((i+1))]:-}" ;;
      --details) has_details=1 ;;
    esac
  done
  if [[ "$has_details" == 0 ]]; then
    case "$outcome" in changes_requested|approved_with_notes) args+=(--details "tree-binding test findings") ;; esac
  fi
  (cd "$repo" && "$SEAMS" record "$file" "${args[@]}" >/dev/null)
}
record_out() {
  local repo="$1" file="$2"; shift 2
  (cd "$repo" && "$SEAMS" record "$file" "$@" 2>&1)
}
expect_record_fail() {
  local label="$1" repo="$2" file="$3"; shift 3
  if (cd "$repo" && "$SEAMS" record "$file" "$@" >/dev/null 2>&1); then fail "$label: expected failure"; fi
}

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/docs/plans" "$repo/.seams/$name"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS treebinding test"
  git -C "$repo" config user.email "seams-treebinding@example.test"
  # Mirror `seams setup`: .seams/ is git-excluded in real checkouts, so ledger
  # appends and artifact prose never enter the tree verified evidence binds.
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
  cat >"$repo/docs/plans/master.md" <<'MASTER'
---
artifact: master_plan
issue: PLACEHOLDER
title: "Tree binding master plan"
created_by: master_planner
---
# Master plan body

Checklist:
- [ ] CH-001 tree binding work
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
  record "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-1
  record "$repo" docs/plans/master.md --outcome approved --source discuss-session:mp-disc-1
  record "$repo" docs/plans/master.md --outcome committing --source agent-session:mp-gh-1
  git -C "$repo" commit -q --allow-empty -m 'docs: master plan (base PR)'
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  record "$repo" docs/plans/master.md --outcome committed --source "commit:$sha"
  record "$repo" docs/plans/master.md --outcome complete --source pr:1
}

write_plan() {
  local repo="$1" id="$2" tier="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-tree-plan.md"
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
PLAN
  printf '%s' "$file"
}

write_report() {
  local repo="$1" id="$2" tier="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-tree-report.md"
  cat >"$file" <<REPORT
---
artifact: seam_report
issue: $(basename "$repo")
seam_id: "$id"
title: "Report $id"
tier: $tier
checklist_ids: ["CH-001"]
created_by: seam_reporter
---
# Report body $id
REPORT
  printf '%s' "$file"
}

# Stage a code change and capture a non-slot extended verify run for seam 0001.
stage_and_verify() {
  local repo="$1" fname="$2"
  printf 'code for %s\n' "$fname" >"$repo/$fname"
  git -C "$repo" add "$fname"
  (cd "$repo" && "$SEAMS" verify --seam 1 --label ext -- true 2>/dev/null) | awk '/^run_id:/{print $2}'
}

verified_tree_in_ledger() {
  # tree_hash of the newest verified record in the ledger ('' when absent).
  yq ea -p json -oy -r '[.] | map(select(.outcome == "verified")) | reverse | (.[0].tree_hash // "")' \
    "$1/.seams/$(basename "$1")/records/ledger.jsonl" 2>/dev/null || true
}

# ── Acceptance: report prose edits leave verified records current ────────────
scenario_prose_edit_keeps_verified_current() {
  local repo prel rrel rid report out sha
  repo="$(make_repo prose-current)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null; prel=".seams/prose-current/0001-CH-001-tree-plan.md"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$prel" --outcome started --source agent-session:impl-1
  rid="$(stage_and_verify "$repo" feature.txt)"
  [[ -n "$rid" ]] || fail "no verify run-id captured"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-1 --evidence "$rid"

  # The verified record carries the tree hash of the staged change.
  out="$(verified_tree_in_ledger "$repo")"
  assert_eq "$out" "$(git -C "$repo" write-tree)" "verified record binds the staged tree hash"

  report="$(write_report "$repo" 0001 1)"; rrel=".seams/prose-current/0001-CH-001-tree-report.md"
  assert_eq "$(state_field "$repo" stage)" report_review "verified plan + report routes review"

  # seams state surfaces coverage-based citation resolution.
  out="$(state_out "$repo")"
  assert_contains "$out" "citation satisfied by run $rid" "state surfaces the satisfying run"
  out="$(cd "$repo" && "$SEAMS" state --json 2>/dev/null | yq -p json -oy -r '.current_seam.verified_citation')"
  assert_eq "$out" "$rid" "state --json carries verified_citation"

  # Editing report prose has NO effect on verified currency and demands no
  # re-verify: the stage stays report_review, never implementation_*.
  printf '\nA comma edit to prose.\n' >>"$report"
  assert_eq "$(state_field "$repo" stage)" report_review "report prose edit leaves verified current"
  out="$(record_out "$repo" "$prel" --show)"
  assert_contains "$out" 'tree binding: current' "record --show reports the tree binding current"
  out="$(state_out "$repo")"
  assert_contains "$out" "citation satisfied by run $rid" "citation coverage survives the prose edit"

  # Editing the PLAN document also leaves verified current (plan is locked by
  # the active report, so no review reopening either way — assert directly).
  out="$(record_out "$repo" "$prel" --show)"
  assert_contains "$out" 'tree binding: current' "plan doc digest is irrelevant to verified currency"

  # The GH-1334 citation race completes with ZERO forced re-verifies:
  # edit → re-review → approve → commit, all against the original run.
  record "$repo" "$rrel" --outcome approved --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" commit "re-review approves without a fresh verify"
  record "$repo" "$rrel" --outcome committing --source agent-session:gh-1
  git -C "$repo" commit -qm 'seam 0001'
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  record "$repo" "$rrel" --outcome committed --source "commit:$sha"
  record "$repo" "$rrel" --outcome complete --source pr:2
  assert_eq "$(state_field "$repo" stage)" fresh_seam "citation-race fixture ships with zero re-verifies"
  assert_eq "$(grep -c '"outcome":"verified"' "$repo/.seams/prose-current/records/ledger.jsonl")" 1 \
    "exactly one verified record for the whole loop"
  echo "ok: report prose edits never stale tree-bound verified evidence (GH-1334 race fixture, zero re-verifies)"
}

# ── Acceptance: a staged code change flips verified records stale ────────────
scenario_staged_code_change_stales_verified() {
  local repo prel rid out
  repo="$(make_repo code-stales)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null; prel=".seams/code-stales/0001-CH-001-tree-plan.md"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$prel" --outcome started --source agent-session:impl-1
  rid="$(stage_and_verify "$repo" feature.txt)"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-1 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_write "verified plan writes report"

  # Any staged code change flips the verified record stale.
  printf 'more code\n' >"$repo/extra.txt"
  git -C "$repo" add extra.txt
  assert_eq "$(state_field "$repo" stage)" implementation_resume "staged code change stales verified"
  out="$(record_out "$repo" "$prel" --show)"
  assert_contains "$out" 'tree binding: stale (staged/cumulative tree changed since this run)' \
    "record --show reports the stale tree binding"
  assert_contains "$out" "record a fresh verified after re-running verification: \`seams record $prel --outcome verified --source verifier-session:<verifier-session-id>\`" \
    "stale-tree remediation does not reuse legacy evidence"
  assert_not_contains "$(state_out "$repo")" 'citation satisfied by run' "no citation coverage while stale"

  # A fresh verify against the new tree restores currency (re-recording for
  # the same tree stays a restart-safe no-op afterwards).
  rid="$( (cd "$repo" && "$SEAMS" verify --seam 1 --label ext -- true 2>/dev/null) | awk '/^run_id:/{print $2}')"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-2 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_write "fresh verified against the new tree restores currency"
  out="$(record_out "$repo" "$prel" --outcome verified --source verifier-session:ver-2)"
  assert_contains "$out" 'already recorded' "same-tree verified re-record is a no-op"
  echo "ok: staged code changes stale verified records; fresh verify restores currency"
}

# ── Acceptance: committed requires a current-tree verified record ────────────
scenario_commit_gate_tree_equality() {
  local repo prel rrel rid out sha
  repo="$(make_repo commit-gate)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null; prel=".seams/commit-gate/0001-CH-001-tree-plan.md"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$prel" --outcome started --source agent-session:impl-1
  printf 'one\n' >"$repo/f1"; printf 'two\n' >"$repo/f2"
  git -C "$repo" add f1 f2
  rid="$( (cd "$repo" && "$SEAMS" verify --seam 1 --label ext -- true 2>/dev/null) | awk '/^run_id:/{print $2}')"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-1 --evidence "$rid"
  write_report "$repo" 0001 1 >/dev/null; rrel=".seams/commit-gate/0001-CH-001-tree-report.md"
  record "$repo" "$rrel" --outcome approved --source agent-session:rr-1
  record "$repo" "$rrel" --outcome committing --source agent-session:gh-1

  # Create a commit whose tree does NOT match the verified tree (f2 dropped
  # from the commit but restored to the index so the staged tree still
  # matches — only the commit itself diverges).
  git -C "$repo" restore --staged f2 2>/dev/null || git -C "$repo" reset -q f2
  git -C "$repo" commit -qm 'partial commit (f1 only)'
  git -C "$repo" add f2
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  out="$(record_out "$repo" "$rrel" --outcome committed --source "commit:$sha" || true)"
  assert_contains "$out" 'requires verified evidence for the exact tree being committed' \
    "committed is rejected when no verified record binds the commit tree"

  # Amending the commit to the verified tree satisfies the gate.
  git -C "$repo" commit -q --amend -m 'seam 0001 (full tree)'
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  record "$repo" "$rrel" --outcome committed --source "commit:$sha"
  assert_eq "$(state_field "$repo" stage)" handoff "tree-matching commit is accepted"
  echo "ok: committed requires a verified record whose tree hash equals the tree being committed"
}

# ── Migration: legacy verified records without a tree hash ───────────────────
scenario_legacy_records_migration() {
  local repo prel rrel rid ledger out sha
  # In flight: stripping the tree hash forces one fresh verify.
  repo="$(make_repo legacy-inflight)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null; prel=".seams/legacy-inflight/0001-CH-001-tree-plan.md"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$prel" --outcome started --source agent-session:impl-1
  rid="$(stage_and_verify "$repo" feature.txt)"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-1 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_write "tree-bound verified is current"
  ledger="$repo/.seams/legacy-inflight/records/ledger.jsonl"
  yq -p json -o json -I0 'del(.tree_hash)' "$ledger" >"$ledger.tmp"; mv "$ledger.tmp" "$ledger"
  assert_eq "$(state_field "$repo" stage)" implementation_resume "legacy verified (no tree hash) is stale in flight"
  out="$(record_out "$repo" "$prel" --show)"
  assert_contains "$out" 'tree binding: legacy (no tree hash)' "record --show flags the legacy record"
  assert_contains "$out" "stale; record a fresh verified: \`seams record $prel --outcome verified --source verifier-session:<verifier-session-id>\`" \
    "in-flight legacy remediation derives the legal verified record"
  # And the commit gate never accepts a legacy record.
  write_report "$repo" 0001 1 >/dev/null; rrel=".seams/legacy-inflight/0001-CH-001-tree-report.md"
  expect_record_fail "legacy verified cannot reach review" "$repo" "$rrel" --outcome approved --source agent-session:rr-1

  # Already shipped: legacy records keep the pre-split byte-digest rule so
  # completed seams stay complete after the upgrade.
  repo="$(make_repo legacy-shipped)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null; prel=".seams/legacy-shipped/0001-CH-001-tree-plan.md"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$prel" --outcome started --source agent-session:impl-1
  rid="$(stage_and_verify "$repo" feature.txt)"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-1 --evidence "$rid"
  write_report "$repo" 0001 1 >/dev/null; rrel=".seams/legacy-shipped/0001-CH-001-tree-report.md"
  record "$repo" "$rrel" --outcome approved --source agent-session:rr-1
  record "$repo" "$rrel" --outcome committing --source agent-session:gh-1
  git -C "$repo" commit -qm 'seam 0001'
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  record "$repo" "$rrel" --outcome committed --source "commit:$sha"
  record "$repo" "$rrel" --outcome complete --source pr:2
  ledger="$repo/.seams/legacy-shipped/records/ledger.jsonl"
  yq -p json -o json -I0 'del(.tree_hash)' "$ledger" >"$ledger.tmp"; mv "$ledger.tmp" "$ledger"
  assert_eq "$(state_field "$repo" stage)" fresh_seam "shipped seam stays shipped with legacy records"
  out="$(record_out "$repo" "$prel" --show)"
  assert_contains "$out" "tree binding: legacy (no tree hash) — no verified record is legal at stage plan_locked — act on the matching report; run 'seams state' for its next action" \
    "shipped legacy remediation names recovery instead of an illegal record"
  out="$(cd "$repo" && "$SEAMS" progress 2>/dev/null)"
  assert_contains "$out" '## Shipped (1 committed)' "progress keeps the legacy seam shipped"
  echo "ok: legacy verified records are stale in flight but keep shipped seams intact"
}

# ── FR-15 repair loop: coverage, not run-id identity ─────────────────────────
scenario_repair_coverage_not_identity() {
  local repo prel rrel report rid rid2 out
  repo="$(make_repo repair-coverage)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null; prel=".seams/repair-coverage/0001-CH-001-tree-plan.md"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$prel" --outcome started --source agent-session:impl-1
  rid="$(stage_and_verify "$repo" feature.txt)"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-1 --evidence "$rid"
  report="$(write_report "$repo" 0001 1)"; rrel=".seams/repair-coverage/0001-CH-001-tree-report.md"

  # Reviewer finds a code defect: the fix changes the tree, so the repair
  # verified is genuinely required (this is the guarantee the split keeps).
  record "$repo" "$rrel" --outcome changes_requested --target implementation --source agent-session:rr-1
  printf 'fixed code\n' >"$repo/feature.txt"; git -C "$repo" add feature.txt
  assert_eq "$(state_field "$repo" stage)" implementation_revision "code finding blocks review"
  rid2="$( (cd "$repo" && "$SEAMS" verify --seam 1 --label repair -- true 2>/dev/null) | awk '/^run_id:/{print $2}')"
  record "$repo" "$rrel" --outcome verified --source verifier-session:ver-2 --evidence "$rid2"
  assert_eq "$(state_field "$repo" stage)" report_review "repair verified reopens review"

  # The plan's original verified is tree-stale, but the seam's support is
  # resolved by COVERAGE: the report's repair verified covers the current
  # tree, so the report loop keeps moving and cites the satisfying run.
  out="$(state_out "$repo")"
  assert_contains "$out" "citation satisfied by run $rid2" "coverage cites the repair run"
  # A report prose edit mid-round does not re-stale the repair verification.
  printf '\nEdited after repair.\n' >>"$report"
  assert_eq "$(state_field "$repo" stage)" report_review "prose edit after repair demands no re-verify"
  record "$repo" "$rrel" --outcome approved --source agent-session:rr-2
  assert_eq "$(state_field "$repo" stage)" commit "repair loop converges without an extra verify"
  echo "ok: evidence resolves by tree coverage across plan and report records, not run-id identity"
}

scenario_prose_edit_keeps_verified_current
scenario_staged_code_change_stales_verified
scenario_commit_gate_tree_equality
scenario_legacy_records_migration
scenario_repair_coverage_not_identity

echo "seams-treebinding-scenarios: OK"
