#!/usr/bin/env bash
set -euo pipefail

# Hermetic scenario coverage for the consolidated durable-state command:
# `seams record` + the append-only records ledger. Each scenario uses its own
# temporary git repository. Lifecycle truth lives in the ledger; artifact front
# matter is static identity metadata and is never read for lifecycle.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-record-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'Assertion failed: %s\n' "$1" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'"; return 0; }

state_field() {
  (cd "$1" && "$SEAMS" state 2>/dev/null) | awk -v key="$2" '$0 ~ "^" key ":[[:space:]]" { sub("^" key ":[[:space:]]*", ""); print; exit }'
}
state_out() { (cd "$1" && "$SEAMS" state 2>/dev/null); }
progress() { (cd "$1" && "$SEAMS" progress 2>/dev/null); }

record() {
  local repo="$1" file="$2"; shift 2
  (cd "$repo" && "$SEAMS" record "$file" "$@" >/dev/null)
}
record_out() {
  local repo="$1" file="$2"; shift 2
  (cd "$repo" && "$SEAMS" record "$file" "$@" 2>&1)
}

expect_fail() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then fail "$label: expected failure"; fi
}
expect_record_fail() {
  local label="$1" repo="$2" file="$3"; shift 3
  expect_fail "$label" bash -c 'cd "$1" && shift 2 && exec "$0" "$@"' "$SEAMS" "$repo" _ record "$file" "$@"
}

body() { awk '/^---[[:space:]]*$/ { markers++; next } markers >= 2 { print }' "$1"; }

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/docs/plans" "$repo/.seams/$name"
  git -C "$TMP_ROOT" >/dev/null 2>&1 || true
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS test"
  git -C "$repo" config user.email "seams-record@example.test"
  cat >"$repo/docs/plans/master.md" <<'MASTER'
---
artifact: master_plan
issue: PLACEHOLDER
title: "Scenario master plan"
created_by: master_planner
---
# Master plan body

Checklist:
- [ ] CH-001 scenario work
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
  local repo="$1"
  record "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-1
  record "$repo" docs/plans/master.md --outcome approved --source discuss-session:mp-disc-1
}

# Seam artifacts carry static identity metadata only — no lifecycle fields.
write_plan() {
  local repo="$1" id="$2" tier="$3" kind="${4:-implementation}" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-scenario-plan.md"
  cat >"$file" <<PLAN
---
artifact: seam_plan
issue: $(basename "$repo")
seam_id: "$id"
title: "Plan $id"
tier: $tier
checklist_ids: ["CH-001"]
seam_kind: $kind
requires_human_approval: false
created_by: seam_planner
---
# Plan body $id

Body text must survive every record exactly.
PLAN
  printf '%s' "$file"
}

write_report() {
  local repo="$1" id="$2" tier="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-scenario-report.md"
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

# Research seams are report-only: opened with the question, closed with findings.
write_research_report() {
  local repo="$1" id="$2" title="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-inquiry-report.md"
  cat >"$file" <<REPORT
---
artifact: seam_report
issue: $(basename "$repo")
seam_id: "$id"
title: "$title"
tier: 1
checklist_ids: ["CH-001"]
seam_kind: research
question: "$title"
proposed_items: []
created_by: coordinator
---
# Inquiry $id

Question under investigation.
REPORT
  printf '%s' "$file"
}

checkpoint_commit() {
  local repo="$1" label="$2"
  git -C "$repo" add -A
  git -C "$repo" commit -qm "$label" --allow-empty
  git -C "$repo" rev-parse --short HEAD
}

ready_implementation_plan() {
  local repo="$1" rel="$2" tier="$3"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  [[ "$tier" == "3" ]] && record "$repo" "$rel" --outcome approved --source discuss-session:plan-disc-1
  record "$repo" "$rel" --outcome started --source agent-session:impl-1
  record "$repo" "$rel" --outcome verified --source verifier-session:ver-1
}

scenario_master_gates_and_digest() {
  local repo master out checksum
  repo="$(make_repo master-gates)"; master="$repo/docs/plans/master.md"

  assert_eq "$(state_field "$repo" phase)" needs_master_plan "new master phase"
  assert_eq "$(state_field "$repo" stage)" master_plan_review "new master review stage"

  # state lists exactly the legal record commands, copyable.
  out="$(state_out "$repo")"
  assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source agent-session:" "state legal approve command"
  assert_contains "$out" "--outcome changes_requested" "state legal changes command"
  assert_not_contains "$out" "--outcome committed" "no commit command before approval"

  # Reviewer requests changes; artifact edit reopens review automatically.
  record "$repo" docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-1
  assert_eq "$(state_field "$repo" stage)" master_plan_revision "master revision stage"
  printf '\nRevised per findings.\n' >>"$master"
  assert_eq "$(state_field "$repo" stage)" master_plan_review "editing reopens master review"

  record "$repo" docs/plans/master.md --outcome approved_with_notes --source agent-session:mp-rev-1
  assert_eq "$(state_field "$repo" stage)" master_plan_human_review "master human stage"

  # A cancelled/failed /discuss attempt is durable and never advances.
  record "$repo" docs/plans/master.md --outcome cancelled --source monitor:mon-1
  assert_eq "$(state_field "$repo" stage)" master_plan_human_blocked "cancelled discuss blocks durably"
  out="$(state_out "$repo")"
  assert_contains "$out" "discuss-session:<completed-session-id>" "blocked stage still lists discuss evidence"
  record "$repo" docs/plans/master.md --outcome failed --source monitor:mon-2
  assert_eq "$(state_field "$repo" stage)" master_plan_human_blocked "failed discuss blocks durably"

  record "$repo" docs/plans/master.md --outcome approved --source discuss-session:disc-1
  assert_eq "$(state_field "$repo" phase)" seams_in_progress "approved master phase"
  assert_eq "$(state_field "$repo" stage)" fresh_seam "approved master fresh seam"

  # Recording never mutates the artifact.
  checksum="$(shasum "$master")"
  (cd "$repo" && "$SEAMS" record docs/plans/master.md --outcome approved --source discuss-session:disc-1 >/dev/null)
  assert_eq "$(shasum "$master")" "$checksum" "record leaves artifact bytes untouched"

  # Editing the approved master plan makes both approvals stale.
  printf '\nDrive-by edit.\n' >>"$master"
  assert_eq "$(state_field "$repo" stage)" master_plan_review "editing approved master routes back to review"
}

scenario_false_approval_rejected() {
  local repo out
  repo="$(make_repo false-approval)"

  # PR prose / checkbox / chat sentence / front-matter field are not evidence.
  expect_record_fail "free-text source" "$repo" docs/plans/master.md \
    --outcome approved --source "PR description says both gates passed"
  expect_record_fail "checkbox source" "$repo" docs/plans/master.md \
    --outcome approved --source "[x] master-plan-reviewer approved"
  expect_record_fail "bare url-ish free text" "$repo" docs/plans/master.md \
    --outcome approved --source "approved in chat"
  # Right value, wrong structured prefix for this gate.
  expect_record_fail "wrong prefix (discuss at review stage)" "$repo" docs/plans/master.md \
    --outcome approved --source discuss-session:disc-1
  expect_record_fail "pr evidence at review stage" "$repo" docs/plans/master.md \
    --outcome approved --source pr:1234

  # Hand-editing front matter cannot approve: state only reads the ledger.
  yq --front-matter=process -i '.review_verdict = "approve" | .human_approval = "approved" | .status = "approved"' "$repo/docs/plans/master.md"
  assert_eq "$(state_field "$repo" stage)" master_plan_review "front-matter fields do not approve"

  # Human approval requires reviewer approval first (stage ordering).
  expect_record_fail "human approval before reviewer" "$repo" docs/plans/master.md \
    --outcome approved --source discuss-session:disc-1
  record "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-9
  expect_record_fail "monitor evidence for approval" "$repo" docs/plans/master.md \
    --outcome approved --source monitor:mon-9
  out="$(record_out "$repo" docs/plans/master.md --outcome committed --source commit:deadbee || true)"
  assert_contains "$out" "not a legal record" "illegal outcome rejected"
  assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source discuss-session:" "rejection prints legal commands"
}

scenario_invalid_inputs() {
  local repo plan outside malformed symlink bad_tier
  repo="$(make_repo invalid-inputs)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"

  outside="$repo/outside.md"; cp "$plan" "$outside"
  expect_record_fail "artifact outside allowed locations" "$repo" outside.md \
    --outcome approved --source agent-session:r1
  symlink="$repo/.seams/invalid-inputs/0002-link-plan.md"
  ln -s "$(basename "$plan")" "$symlink"
  expect_record_fail "symlink artifact" "$repo" .seams/invalid-inputs/0002-link-plan.md \
    --outcome approved --source agent-session:r1
  malformed="$repo/.seams/invalid-inputs/0003-bad-plan.md"
  printf -- '---\nartifact: seam_plan\nseam_id: "0003"\ntier: 1\n# missing closing delimiter\n' >"$malformed"
  expect_record_fail "unclosed front matter" "$repo" .seams/invalid-inputs/0003-bad-plan.md \
    --outcome approved --source agent-session:r1
  bad_tier="$repo/.seams/invalid-inputs/0004-bad-plan.md"
  cat >"$bad_tier" <<'BAD'
---
artifact: seam_plan
seam_id: "0004"
title: "Bad tier"
tier: 9
checklist_ids: ["CH-001"]
---
body
BAD
  expect_record_fail "invalid tier enum" "$repo" .seams/invalid-inputs/0004-bad-plan.md \
    --outcome approved --source agent-session:r1
  expect_record_fail "unknown outcome" "$repo" .seams/invalid-inputs/0001-CH-001-scenario-plan.md \
    --outcome blessed --source agent-session:r1
  expect_record_fail "bad target enum" "$repo" .seams/invalid-inputs/0001-CH-001-scenario-plan.md \
    --outcome changes_requested --target everything --source agent-session:r1

  # A path escaping the checkout is rejected.
  cp "$plan" "$TMP_ROOT/outside-plan.md"
  expect_fail "escaping relative path" bash -c \
    'cd "$1" && "$2" record ../outside-plan.md --outcome approved --source agent-session:r1' _ "$repo" "$SEAMS"
}

scenario_set_plan_ordering() {
  local repo candidate
  repo="$TMP_ROOT/unrecorded-master"
  mkdir -p "$repo/docs/plans" "$repo/.seams/unrecorded-master"
  git init -q "$repo"; git -C "$repo" config user.name t; git -C "$repo" config user.email t@example.test
  candidate="$repo/docs/plans/candidate.md"
  cat >"$candidate" <<'MASTER'
---
artifact: master_plan
issue: unrecorded-master
title: "Recovered draft"
---
# Draft body
MASTER
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "unrecorded-master"
branch_prefix = "feat/unrecorded-master-"
TOML
  git -C "$repo" add .; git -C "$repo" commit -qm seed
  assert_eq "$(state_field "$repo" stage)" master_plan_unrecorded "unrecorded draft recovered"
  # Recording the draft path comes FIRST; review receipts come after.
  (cd "$repo" && "$SEAMS" set plan docs/plans/candidate.md >/dev/null)
  assert_eq "$(state_field "$repo" stage)" master_plan_review "recorded draft routes to review"
}

scenario_plan_gates_and_implementation() {
  local repo plan rel checksum out
  repo="$(make_repo tier-one)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; rel=".seams/tier-one/0001-CH-001-scenario-plan.md"
  assert_eq "$(state_field "$repo" stage)" plan_review "T1 plan review"
  expect_record_fail "implementation before approval" "$repo" "$rel" --outcome started --source agent-session:impl-1
  expect_record_fail "verified before started" "$repo" "$rel" --outcome verified --source verifier-session:ver-1
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  assert_eq "$(state_field "$repo" stage)" implementation "T1 approval routes straight to implementation"
  expect_record_fail "verified requires started" "$repo" "$rel" --outcome verified --source verifier-session:ver-1
  record "$repo" "$rel" --outcome started --source agent-session:impl-1
  assert_eq "$(state_field "$repo" stage)" implementation_resume "implementation resume"
  record "$repo" "$rel" --outcome started --source agent-session:impl-1   # idempotent
  record "$repo" "$rel" --outcome verified --source verifier-session:ver-1
  assert_eq "$(state_field "$repo" stage)" report_write "verified plan writes report"
  checksum="$(shasum "$plan")"
  record "$repo" "$rel" --outcome verified --source verifier-session:ver-1  # idempotent
  assert_eq "$(shasum "$plan")" "$checksum" "records never touch plan bytes"

  # Editing the approved plan mid-implementation stales approval AND implementation.
  printf '\nDrift.\n' >>"$plan"
  assert_eq "$(state_field "$repo" stage)" plan_review "editing approved plan reopens review"

  # Tier 3: human gate between reviewer approval and implementation.
  repo="$(make_repo tier-three)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 3)"; rel=".seams/tier-three/0001-CH-001-scenario-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  assert_eq "$(state_field "$repo" stage)" plan_human_review "T3 human gate before implementation"
  expect_record_fail "T3 implementation before human gate" "$repo" "$rel" --outcome started --source agent-session:impl-1
  record "$repo" "$rel" --outcome cancelled --source monitor:mon-3
  assert_eq "$(state_field "$repo" stage)" plan_human_blocked "cancelled T3 discuss blocks durably"
  record "$repo" "$rel" --outcome approved --source discuss-session:disc-3
  assert_eq "$(state_field "$repo" stage)" implementation "T3 human approval unlocks implementation"
  # Human changes_requested routes back through revision.
  out="$(state_out "$repo")"; assert_contains "$out" "started" "implementation stage offers started"
}

scenario_report_flow() {
  local repo plan report rel prel out commit_sha
  repo="$(make_repo report-flow)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; prel=".seams/report-flow/0001-CH-001-scenario-plan.md"

  # A report against an unapproved/unverified plan is blocked.
  report="$(write_report "$repo" 0001 1)"; rel=".seams/report-flow/0001-CH-001-scenario-report.md"
  assert_eq "$(state_field "$repo" stage)" report_blocked "report without verified plan is blocked"
  expect_record_fail "blocked report review" "$repo" "$rel" --outcome approved --source agent-session:rr-1
  rm "$report"
  ready_implementation_plan "$repo" "$prel" 1
  report="$(write_report "$repo" 0001 1)"
  assert_eq "$(state_field "$repo" stage)" report_review "verified plan + report routes review"

  # An active report owns the seam lifecycle; the plan is locked.
  expect_record_fail "active report locks plan" "$repo" "$prel" --outcome changes_requested --source agent-session:plan-rev-1
  expect_record_fail "active report locks plan supersede" "$repo" "$prel" --outcome superseded --source agent-session:coord-1

  # Report changes always carry a revision target.
  expect_record_fail "report changes need target" "$repo" "$rel" --outcome changes_requested --source agent-session:rr-1
  record "$repo" "$rel" --outcome changes_requested --target implementation --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" implementation_revision "implementation target routes implementer"
  printf '\nUpdated after fix.\n' >>"$report"
  assert_eq "$(state_field "$repo" stage)" report_review "revised report reopens review"
  record "$repo" "$rel" --outcome changes_requested --target report --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" report_revision "report target routes reporter"
  printf '\nReport-only fix.\n' >>"$report"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" commit "approved report routes commit"

  # Two-phase commit with SHA validation.
  expect_record_fail "unknown commit object" "$repo" "$rel" --outcome committed --source commit:deadbee
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  assert_eq "$(state_field "$repo" stage)" commit_reconcile "commit intent is durable"
  git -C "$repo" checkout -qb side
  git -C "$repo" commit -q --allow-empty -m unreachable
  local side_sha; side_sha="$(git -C "$repo" rev-parse --short HEAD)"
  git -C "$repo" checkout -q -
  git -C "$repo" branch -q -D side || true
  expect_record_fail "unreachable commit SHA" "$repo" "$rel" --outcome committed --source "commit:$side_sha"
  commit_sha="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"   # idempotent
  assert_eq "$(state_field "$repo" stage)" handoff "recorded commit routes handoff"
  out="$(progress "$repo")"; assert_contains "$out" 'committed (handoff pending)' "pending handoff stays in flight"
  expect_fail "done pending handoff" bash -c 'cd "$1" && "$2" set done true' _ "$repo" "$SEAMS"
  expect_record_fail "conflicting commit" "$repo" "$rel" --outcome committed --source commit:def5678

  # Post-commit review reopening wins over handoff.
  record "$repo" "$rel" --outcome changes_requested --target implementation --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" implementation_revision "post-commit review request wins"
  expect_record_fail "handoff with reopened review" "$repo" "$rel" --outcome complete --source pr:99
  record "$repo" "$rel" --outcome approved --source agent-session:rr-1
  expect_record_fail "handoff needs structured pr evidence" "$repo" "$rel" --outcome complete --source "all checks green"
  record "$repo" "$rel" --outcome complete --source pr:https://github.com/acme/x/pull/99
  assert_eq "$(state_field "$repo" stage)" fresh_seam "complete handoff ships seam"
  out="$(progress "$repo")"; assert_contains "$out" '## Shipped (1 committed)' "complete handoff shipped"
  expect_record_fail "supersede completed handoff" "$repo" "$rel" --outcome superseded --source agent-session:coord-1

  # A shipped seam can be reopened only by an explicit changes_requested record.
  record "$repo" "$rel" --outcome changes_requested --target implementation --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" implementation_revision "reopened shipped seam"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-1
  record "$repo" "$rel" --outcome complete --source pr:99
  (cd "$repo" && "$SEAMS" set done true >/dev/null)
  expect_record_fail "record while done" "$repo" "$rel" --outcome changes_requested --target report --source agent-session:rr-1
  (cd "$repo" && "$SEAMS" set done false >/dev/null)

  # Tier 3 report: human gate before commit.
  repo="$(make_repo report-tier-three)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 3)"; prel=".seams/report-tier-three/0001-CH-001-scenario-plan.md"
  ready_implementation_plan "$repo" "$prel" 3
  report="$(write_report "$repo" 0001 3)"; rel=".seams/report-tier-three/0001-CH-001-scenario-report.md"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-3
  assert_eq "$(state_field "$repo" stage)" report_human_review "T3 report human gate"
  expect_record_fail "T3 commit before human gate" "$repo" "$rel" --outcome committing --source agent-session:gh-1
  record "$repo" "$rel" --outcome changes_requested --target report --source discuss-session:disc-9
  assert_eq "$(state_field "$repo" stage)" report_revision "human changes route reporter"
  printf '\nHuman-requested fix.\n' >>"$report"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-3
  record "$repo" "$rel" --outcome approved --source discuss-session:disc-10
  assert_eq "$(state_field "$repo" stage)" commit "T3 human approval unlocks commit"
}

scenario_plan_only() {
  local repo plan rel out commit_sha
  repo="$(make_repo plan-only)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1 plan_only)"; rel=".seams/plan-only/0001-CH-001-scenario-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  assert_eq "$(state_field "$repo" stage)" apply_plan_update "plan-only routes plan application"
  expect_record_fail "plan-only started is illegal" "$repo" "$rel" --outcome started --source agent-session:impl-1
  record "$repo" "$rel" --outcome verified --source agent-session:planner-1
  assert_eq "$(state_field "$repo" stage)" commit "plan-only commit stage"
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  assert_eq "$(state_field "$repo" stage)" commit_reconcile "plan-only commit reconcile"
  expect_record_fail "unknown commit object" "$repo" "$rel" --outcome committed --source commit:deadbee
  commit_sha="$(checkpoint_commit "$repo" 'plan only commit')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  assert_eq "$(state_field "$repo" stage)" handoff "plan-only handoff"
  record "$repo" "$rel" --outcome complete --source pr:12
  assert_eq "$(state_field "$repo" stage)" fresh_seam "plan-only shipped"
  expect_record_fail "supersede completed handoff" "$repo" "$rel" --outcome superseded --source agent-session:coord-1
  out="$(progress "$repo")"; assert_contains "$out" '## Shipped (1 committed)' "plan-only progress shipped"
}

scenario_superseded_and_done() {
  local repo plan report rel prel out
  repo="$(make_repo superseded)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; prel=".seams/superseded/0001-CH-001-scenario-plan.md"
  expect_fail "done with pending plan" bash -c 'cd "$1" && "$2" set done true' _ "$repo" "$SEAMS"
  record "$repo" "$prel" --outcome superseded --source agent-session:coord-1
  record "$repo" "$prel" --outcome superseded --source agent-session:coord-1   # idempotent
  expect_record_fail "record on superseded artifact" "$repo" "$prel" --outcome approved --source agent-session:r1
  out="$(progress "$repo")"; assert_contains "$out" 'superseded' "superseded rollup"
  (cd "$repo" && "$SEAMS" set done true >/dev/null)
  (cd "$repo" && "$SEAMS" set done false >/dev/null)

  # Superseding only the report falls back to the still-active plan.
  repo="$(make_repo superseded-report)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; prel=".seams/superseded-report/0001-CH-001-scenario-plan.md"
  ready_implementation_plan "$repo" "$prel" 1
  report="$(write_report "$repo" 0001 1)"; rel=".seams/superseded-report/0001-CH-001-scenario-report.md"
  record "$repo" "$rel" --outcome superseded --source agent-session:coord-1
  assert_eq "$(state_field "$repo" stage)" report_write "superseded report falls back to verified plan"
  record "$repo" "$prel" --outcome superseded --source agent-session:coord-1
  assert_eq "$(state_field "$repo" stage)" fresh_seam "fully superseded seam is closed"
}

scenario_ledger_derivation_and_expect() {
  local repo plan report rel prel out commit_sha
  repo="$(make_repo derivation)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; prel=".seams/derivation/0001-CH-001-scenario-plan.md"
  ready_implementation_plan "$repo" "$prel" 1
  report="$(write_report "$repo" 0001 1)"; rel=".seams/derivation/0001-CH-001-scenario-report.md"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-1
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  commit_sha="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  record "$repo" "$rel" --outcome complete --source pr:5

  # progress derives shipped/checklist rollup entirely from the ledger:
  # the artifacts carry no lifecycle front matter at all.
  for f in "$plan" "$report"; do
    for key in status review_verdict human_approval implementation_status commit handoff_status revision_target; do
      assert_eq "$(yq --front-matter=extract -oy -r ".$key // \"\"" "$f")" "" "no lifecycle key $key in $(basename "$f")"
    done
  done
  out="$(progress "$repo")"
  assert_contains "$out" '## Shipped (1 committed)' "ledger-derived shipped rollup"
  assert_contains "$out" 'CH-001' "checklist id from static metadata"
  assert_contains "$out" "$commit_sha" "commit sha from ledger"
  out="$(cd "$repo" && "$SEAMS" info 0001 2>/dev/null)"
  assert_contains "$out" 'shipped' "info disposition from ledger"

  # Shipping the seam required zero edits to the approved master plan:
  # its approval receipts are still current.
  assert_eq "$(state_field "$repo" stage)" fresh_seam "master approval survives shipped seam"

  # state --expect: scripted stage assertion.
  (cd "$repo" && "$SEAMS" state --expect fresh_seam >/dev/null 2>&1) || fail "state --expect match"
  expect_fail "state --expect mismatch" bash -c 'cd "$1" && "$2" state --expect commit' _ "$repo" "$SEAMS"

  # The record ledger is the only mutation surface: no public transition/gate.
  expect_fail "no public transition command" bash -c 'cd "$1" && "$2" transition x review-approved' _ "$repo" "$SEAMS"
  expect_fail "no public gate command" bash -c 'cd "$1" && "$2" gate approve' _ "$repo" "$SEAMS"
  expect_fail "no public checkpoint command" bash -c 'cd "$1" && "$2" checkpoint x' _ "$repo" "$SEAMS"
}

scenario_prompts_have_no_obsolete_commands() {
  local dir f
  for dir in "$ROOT/template/pi/agents" "$ROOT/build/pi/agents"; do
    [[ -d "$dir" ]] || continue
    for f in "$dir"/*.md; do
      grep -q 'seams transition' "$f" && fail "obsolete 'seams transition' in $f"
      grep -q 'seams gate' "$f" && fail "obsolete 'seams gate' in $f"
      grep -q 'seams checkpoint' "$f" && fail "obsolete 'seams checkpoint' in $f"
      grep -Eq 'review-approved|human-approved|review-pending|commit-recorded|handoff-complete|implementation-started|implementation-verified|commit-started' "$f" \
        && fail "obsolete transition event vocabulary in $f"
    done
  done
  for f in "$ROOT"/template/shared/*.md "$ROOT"/docs/seams-process.md "$ROOT"/docs/running-a-session.md; do
    grep -q 'seams transition' "$f" && fail "obsolete 'seams transition' in $f"
    grep -q 'seams gate ' "$f" && fail "obsolete 'seams gate' in $f"
  done
  return 0
}

# Spike-first burn-up: plan_draft phase, research seam lifecycle, carving
# gate, done-from-draft (CH-002/003/004/005/008).
scenario_spike_first_burn_up() {
  local repo report rrel plan prel out
  repo="$(make_repo spike-first)"
  yq -p toml -o toml -i '.seams.workflow = "spike-first"' "$repo/.seams/seams.toml"

  # CH-003: unapproved plan under the spike-first marker is a workable draft.
  assert_eq "$(state_field "$repo" phase)" plan_draft "spike-first draft phase"
  (cd "$repo" && "$SEAMS" state --expect plan_draft >/dev/null 2>&1) || fail "state --expect plan_draft"
  out="$(state_out "$repo")"
  assert_contains "$out" "Carve a research seam" "plan_draft next_action offers carving"
  assert_contains "$out" "done=true" "plan_draft next_action names the no-plan exit"
  assert_contains "$out" "seams record docs/plans/master.md --outcome approved --source agent-session:" "plan_draft still lists review submission records"

  # CH-004: implementation seams are rejected while the plan is a draft.
  plan="$(write_plan "$repo" 0002 1)"; prel=".seams/spike-first/0002-CH-001-scenario-plan.md"
  out="$(record_out "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1 || true)"
  assert_contains "$out" "research seams only" "implementation seam rejected under draft plan"
  rm "$plan"

  # CH-002: research seam lifecycle started -> complete, report-only.
  report="$(write_research_report "$repo" 0001 "Why does the flusher drop writes?")"
  rrel=".seams/spike-first/0001-CH-001-inquiry-report.md"
  assert_eq "$(state_field "$repo" stage)" research_open "fresh inquiry routes research_open"
  expect_record_fail "complete before started" "$repo" "$rrel" --outcome complete --source agent-session:coord-1
  record "$repo" "$rrel" --outcome started --source agent-session:coord-1
  assert_eq "$(state_field "$repo" stage)" research_active "opened inquiry routes research_active"
  # The report accretes after started; the stale started digest is harmless.
  printf '\nFinding: WAL fsync skipped under backpressure.\n' >>"$report"
  assert_eq "$(state_field "$repo" stage)" research_active "accreting report keeps inquiry open"
  expect_record_fail "verified is never legal for research" "$repo" "$rrel" --outcome verified --source verifier-session:ver-1
  record "$repo" "$rrel" --outcome complete --source agent-session:coord-1
  assert_eq "$(state_field "$repo" stage)" plan_draft "closed inquiry returns to plan_draft"

  # CH-008: completed research seams collapse into one progress rollup line.
  out="$(progress "$repo")"
  assert_contains "$out" 'research (1): 0001 "Why does the flusher drop writes?"' "research rollup line"
  assert_contains "$out" '## Shipped (0 committed)' "research seams are not counted as commits"

  # CH-005: done=true is a legal exit from plan_draft with zero implementation
  # seams and no plan review ever recorded.
  (cd "$repo" && "$SEAMS" set done true >/dev/null)
  assert_eq "$(state_field "$repo" phase)" finished "answered spike finishes without a plan review"
  (cd "$repo" && "$SEAMS" set done false >/dev/null)

  # CH-004: after the pivot (approved plan), implementation seams are accepted.
  approve_master "$repo"
  plan="$(write_plan "$repo" 0002 1)"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  assert_eq "$(state_field "$repo" stage)" implementation "approved plan unlocks implementation seams"

  # Invalid research kind placement still rejected.
  local bad="$repo/.seams/spike-first/0003-CH-001-bad-report.md"
  cat >"$bad" <<'BAD'
---
artifact: seam_report
issue: spike-first
seam_id: "0003"
title: "Bad kind"
tier: 1
checklist_ids: ["CH-001"]
seam_kind: exploratory
created_by: coordinator
---
# Bad
BAD
  expect_record_fail "invalid report seam_kind" "$repo" .seams/spike-first/0003-CH-001-bad-report.md --outcome started --source agent-session:coord-9
}

# Plan-first sessions must not change: no spike marker means no plan_draft
# phase and no research records offered.
scenario_plan_first_unchanged_by_spike_work() {
  local repo out
  repo="$(make_repo plan-first-guard)"
  assert_eq "$(state_field "$repo" phase)" needs_master_plan "plan-first keeps needs_master_plan"
  out="$(state_out "$repo")"
  assert_not_contains "$out" "plan_draft" "no draft routing without marker"
  assert_not_contains "$out" "research" "no research vocabulary without marker"
}

scenario_master_gates_and_digest
scenario_false_approval_rejected
scenario_invalid_inputs
scenario_set_plan_ordering
scenario_plan_gates_and_implementation
scenario_report_flow
scenario_plan_only
scenario_superseded_and_done
scenario_ledger_derivation_and_expect
scenario_spike_first_burn_up
scenario_plan_first_unchanged_by_spike_work
scenario_prompts_have_no_obsolete_commands

echo "seams-record-scenarios: OK"
