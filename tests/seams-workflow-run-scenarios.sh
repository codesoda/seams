#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Workflow-run breadcrumbs, run artifacts, and ledger fast-forward checks
# (issue #75 R7/R14 v1). Three surfaces, all hermetic:
#   1. `seams workflow launched` / `seams workflow completed` — append-only
#      breadcrumbs in .seams/<issue>/records/workflows.jsonl (D1: a sibling
#      log, never a first-class ledger record type — the stage machine's
#      legality derivation never sees these rows). Identical re-records are
#      restart-safe no-ops; conflicting or malformed input exits 1.
#   2. `seams workflow result` — the run's returned JSON payload copied INTO
#      truth at .seams/<issue>/records/workflows/<run-id>.json; traversal-
#      shaped run ids and non-JSON payloads are rejected.
#   3. `seams workflow ff` — the R14 phase-entry check: one read-only call,
#      one stable JSON line answering recorded/current/fast_forward for a
#      seam+phase, with the stage machine as the currency authority.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-workflow-run-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

# Handoff completion verification is against live GitHub by default; these
# lifecycle scenarios use fake PRs and opt out (same as record scenarios).
export SEAMS_PR_VERIFY=off

fail() { printf 'Assertion failed: %s\n' "$1" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'"; }
assert_file() { [[ -f "$1" ]] || fail "expected file: $1"; }

expect_fail() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then fail "$label: expected failure"; fi
}

wf() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" --no-log workflow "$@"); }
wf_out() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" --no-log workflow "$@" 2>&1); }
expect_wf_fail() {
  local label="$1" repo="$2"; shift 2
  expect_fail "$label" bash -c 'cd "$1" && shift 2 && exec "$0" --no-log workflow "$@"' "$SEAMS" "$repo" _ "$@"
}

ff_field() {  # repo seam phase jq-ish-path
  local repo="$1" seam="$2" phase="$3" key="$4"
  (cd "$repo" && "$SEAMS" --no-log workflow ff --seam "$seam" --phase "$phase" 2>/dev/null) \
    | yq -p json -oy -r "$key"
}

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/docs/plans" "$repo/.seams/$name"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS test"
  git -C "$repo" config user.email "seams-workflow-run@example.test"
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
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

record() {
  local repo="$1" file="$2"; shift 2
  (cd "$repo" && "$SEAMS" record "$file" "$@" >/dev/null)
}

checkpoint_commit() {
  local repo="$1" label="$2"
  git -C "$repo" add -A
  git -C "$repo" commit -qm "$label" --allow-empty
  git -C "$repo" rev-parse --short HEAD
}

approve_master() {
  local repo="$1" sha
  record "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-1
  record "$repo" docs/plans/master.md --outcome approved --source discuss-session:mp-disc-1
  record "$repo" docs/plans/master.md --outcome committing --source agent-session:mp-gh-1
  sha="$(checkpoint_commit "$repo" 'docs: master plan (base PR)')"
  record "$repo" docs/plans/master.md --outcome committed --source "commit:$sha"
  record "$repo" docs/plans/master.md --outcome complete --source pr:1
}

write_plan() {
  local repo="$1" id="$2" tier="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-scenario-plan.md"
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

capture_verify() {
  local repo="$1" id="${2:-0001}"
  (cd "$repo" && "$SEAMS" verify --seam "$id" --label check -- true 2>/dev/null) |
    awk '/^run_id:/{print $2}'
}

# ── 1. Launch breadcrumbs: happy path, dedupe, conflicts, malformed input ────
scenario_launch_breadcrumbs() {
  local repo out lf rid
  repo="$(make_repo wf-launch)"
  lf="$repo/.seams/wf-launch/records/workflows.jsonl"

  # Generated run id, echoed for capture; breadcrumb row carries the flight plan.
  out="$(wf "$repo" launched --name seam-t2 --phases 'Brief,Implement,Verify,Report,Adversarial Pass,Fix,Handoff')"
  rid="$(awk '/^run_id:/{print $2}' <<<"$out")"
  [[ -n "$rid" ]] || fail "launched must echo run_id"
  assert_file "$lf"
  out="$(tail -1 "$lf")"
  assert_contains "$out" '"event":"launched"' "launch breadcrumb event"
  assert_contains "$out" '"workflow":"seam-t2"' "launch breadcrumb workflow name"
  assert_contains "$out" '"phases":["Brief","Implement","Verify","Report","Adversarial Pass","Fix","Handoff"]' "launch breadcrumb declared phases"
  assert_contains "$out" "\"run_id\":\"$rid\"" "launch breadcrumb run id"

  # Explicit run id; identical re-record is a restart-safe no-op (D1 design:
  # dedupe, not append — the log stays one row per launch event).
  wf "$repo" launched --run-id run-1 --name seam-t1 --phases 'A,B' >/dev/null
  out="$(wf_out "$repo" launched --run-id run-1 --name seam-t1 --phases 'A,B')"
  assert_contains "$out" 'already recorded: workflow launched run-1' "identical relaunch no-op"
  assert_eq "$(grep -c '"event":"launched"' "$lf")" 2 "no duplicate launched rows appended"

  # Conflicting breadcrumb for the same run id is rejected (exit 1).
  out="$(wf_out "$repo" launched --run-id run-1 --name seam-t1 --phases 'A,C' || true)"
  assert_contains "$out" 'conflicting launch breadcrumb' "conflicting launch message"
  expect_wf_fail "conflicting launch phases" "$repo" launched --run-id run-1 --name seam-t1 --phases 'A,C'
  expect_wf_fail "conflicting launch name" "$repo" launched --run-id run-1 --name seam-t2 --phases 'A,B'

  # Malformed input exits 1 like any illegal record.
  expect_wf_fail "launched without --name" "$repo" launched --phases 'A,B'
  expect_wf_fail "launched without --phases" "$repo" launched --name seam-t1
  expect_wf_fail "empty phase list" "$repo" launched --name seam-t1 --phases ''
  expect_wf_fail "empty phase item" "$repo" launched --name seam-t1 --phases 'A,,B'
  expect_wf_fail "traversal run id" "$repo" launched --run-id '../evil' --name seam-t1 --phases 'A'
  expect_wf_fail "slash run id" "$repo" launched --run-id 'a/b' --name seam-t1 --phases 'A'
  expect_wf_fail "dotfile run id" "$repo" launched --run-id '.hidden' --name seam-t1 --phases 'A'
  assert_eq "$(grep -c '"event":"launched"' "$lf")" 2 "rejected launches never append"
}

# ── 2. Run artifacts: copy into truth, traversal + non-JSON rejection ────────
scenario_run_artifacts() {
  local repo out art
  repo="$(make_repo wf-artifact)"
  wf "$repo" launched --run-id run-a --name seam-t2 --phases 'A,B' >/dev/null

  printf '{"status":"gate-ready","workflow":"seam-t2","gate":{"pr":null}}\n' >"$TMP_ROOT/payload.json"
  out="$(wf "$repo" result --run-id run-a "$TMP_ROOT/payload.json")"
  assert_contains "$out" 'artifact: .seams/wf-artifact/records/workflows/run-a.json' "result echoes artifact path"
  art="$repo/.seams/wf-artifact/records/workflows/run-a.json"
  assert_file "$art"
  assert_eq "$(yq -p json -oy -r '.status' "$art")" gate-ready "artifact is the payload copy"

  # stdin variant; overwrite of the same run's artifact is idempotent.
  printf '{"status":"gate-ready","note":"v2"}\n' | (cd "$repo" && "$SEAMS" --no-log workflow result --run-id run-a - >/dev/null)
  assert_eq "$(yq -p json -oy -r '.note' "$art")" v2 "stdin payload lands"

  # Rejections: unknown run id, traversal run id, non-JSON, non-object JSON.
  expect_wf_fail "result without launch breadcrumb" "$repo" result --run-id ghost "$TMP_ROOT/payload.json"
  expect_wf_fail "result traversal run id" "$repo" result --run-id '../../etc/passwd' "$TMP_ROOT/payload.json"
  printf 'not json at all\n' >"$TMP_ROOT/bad.txt"
  expect_wf_fail "non-JSON payload" "$repo" result --run-id run-a "$TMP_ROOT/bad.txt"
  printf '"just a string"\n' >"$TMP_ROOT/scalar.json"
  expect_wf_fail "non-object JSON payload" "$repo" result --run-id run-a "$TMP_ROOT/scalar.json"
  expect_fail "non-JSON stdin payload" bash -c \
    'printf "nope" | (cd "$1" && "$2" --no-log workflow result --run-id run-a -)' _ "$repo" "$SEAMS"
  [[ ! -e "$repo/.seams/wf-artifact/records/workflows/ghost.json" ]] || fail "rejected result must not write"
}

# ── 3. Completion breadcrumbs: divergence, dedupe, conflicts, legality ───────
scenario_completion_breadcrumbs() {
  local repo out lf
  repo="$(make_repo wf-complete)"
  lf="$repo/.seams/wf-complete/records/workflows.jsonl"

  # Clean gate-ready run covering every declared phase: no divergence.
  wf "$repo" launched --run-id run-c1 --name seam-t1 --phases 'A,B,C' >/dev/null
  printf '{"status":"gate-ready"}\n' >"$TMP_ROOT/done.json"
  out="$(wf "$repo" completed --run-id run-c1 --status gate-ready --phases-completed 'A,B,C' --result "$TMP_ROOT/done.json")"
  assert_contains "$out" 'divergence: false' "full gate-ready run has no divergence"
  out="$(tail -1 "$lf")"
  assert_contains "$out" '"event":"completed"' "completion breadcrumb event"
  assert_contains "$out" '"divergence":false' "completion divergence false"
  assert_contains "$out" '"artifact":".seams/wf-complete/records/workflows/run-c1.json"' "completion references the run artifact"
  assert_file "$repo/.seams/wf-complete/records/workflows/run-c1.json"

  # Identical completion re-record is a no-op; conflicting one exits 1.
  out="$(wf_out "$repo" completed --run-id run-c1 --status gate-ready --phases-completed 'A,B,C')"
  assert_contains "$out" 'already recorded: workflow completed run-c1' "identical completion no-op"
  expect_wf_fail "conflicting completion" "$repo" completed --run-id run-c1 --status aborted
  assert_eq "$(grep -c '"event":"completed"' "$lf")" 1 "one completion row per run"

  # By-design skips (R14 fast-forward, Fix with zero blockers) are NOT
  # divergence: a gate-ready run where every declared phase was completed or
  # skipped stays clean. phases_skipped still lands in the breadcrumb.
  wf "$repo" launched --run-id run-c1b --name seam-t2 --phases 'A,B,C' >/dev/null
  out="$(wf "$repo" completed --run-id run-c1b --status gate-ready --phases-completed 'A,C' --phases-skipped 'B')"
  assert_contains "$out" 'divergence: false' "skips-only gate-ready run has no divergence"
  out="$(tail -1 "$lf")"
  assert_contains "$out" '"phases_skipped":["B"]' "by-design skips stay visible in the breadcrumb"
  assert_contains "$out" '"divergence":false' "by-design skips do not flag divergence"

  # Never-entered phases + non-gate exit = divergence data (skips still not
  # part of the flag).
  wf "$repo" launched --run-id run-c2 --name seam-t2 --phases 'A,B,C,D' >/dev/null
  out="$(wf "$repo" completed --run-id run-c2 --status escalation --phases-completed 'A' --phases-skipped 'B')"
  assert_contains "$out" 'divergence: true' "divergent run flagged"
  out="$(tail -1 "$lf")"
  assert_contains "$out" '"phases_skipped":["B"]' "skipped phases recorded"
  assert_contains "$out" '"phases_missing":["C","D"]' "never-entered phases computed"
  assert_contains "$out" '"status":"escalation"' "structured exit status recorded"
  assert_contains "$out" '"artifact":null' "no run artifact -> null reference"

  # A missing phase alone diverges even on a gate-ready exit; a non-gate-ready
  # exit alone diverges even with every phase accounted for.
  wf "$repo" launched --run-id run-c3 --name seam-t1 --phases 'A,B' >/dev/null
  out="$(wf "$repo" completed --run-id run-c3 --status gate-ready --phases-completed 'A')"
  assert_contains "$out" 'divergence: true' "missing phase alone flags divergence"
  assert_contains "$(tail -1 "$lf")" '"phases_missing":["B"]' "missing phase recorded"
  wf "$repo" launched --run-id run-c4 --name seam-t1 --phases 'A,B' >/dev/null
  out="$(wf "$repo" completed --run-id run-c4 --status budget-blown --phases-completed 'A,B')"
  assert_contains "$out" 'divergence: true' "non-gate-ready status alone flags divergence"

  # Legality: completion without a launch, bad status, malformed lists.
  expect_wf_fail "completion without launch" "$repo" completed --run-id ghost --status gate-ready
  expect_wf_fail "unknown status" "$repo" completed --run-id run-c2 --status done
  expect_wf_fail "malformed phase list" "$repo" completed --run-id run-c2 --status aborted --phases-completed ',,'
}

# ── 4. Fast-forward checks across a real seam lifecycle (R14) ────────────────
scenario_fast_forward_checks() {
  local repo prel rrel rid sha
  repo="$(make_repo wf-ff)"; approve_master "$repo"
  write_plan "$repo" 0001 2 >/dev/null
  prel=".seams/wf-ff/0001-CH-001-scenario-plan.md"

  # Unrecorded: plan approved, nothing implemented yet.
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  assert_eq "$(ff_field "$repo" 1 implement .recorded)" false "implement unrecorded"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" false "implement no fast-forward yet"
  assert_eq "$(ff_field "$repo" 1 implement .stage)" implementation "ff reports the durable stage"
  assert_eq "$(ff_field "$repo" 1 handoff .recorded)" false "handoff unrecorded"

  # Started: recorded but not done — a crashed implement phase re-executes.
  record "$repo" "$prel" --outcome started --source agent-session:impl-1
  assert_eq "$(ff_field "$repo" 1 implement .recorded)" true "started implementation is recorded"
  assert_eq "$(ff_field "$repo" 1 implement .current)" false "started implementation is not done"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" false "in-progress phase never fast-forwards"
  assert_eq "$(ff_field "$repo" 1 verify .recorded)" false "no verified record yet"

  # Verified with captured evidence: implement + verify fast-forward and cite
  # the verify run; report is still unrecorded.
  rid="$(capture_verify "$repo" 1)"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-1 --evidence "$rid"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" true "verified implement fast-forwards"
  assert_eq "$(ff_field "$repo" 1 verify .fast_forward)" true "verified verify fast-forwards"
  assert_contains "$(ff_field "$repo" 1 verify .citation)" "$rid" "fast-forward cites the verify run"
  assert_eq "$(ff_field "$repo" 1 report .recorded)" false "report unrecorded"
  assert_eq "$(ff_field "$repo" 1 report .fast_forward)" false "report no fast-forward"

  # Stale: staging new work moves the code tree; the verified record no longer
  # covers it (issue #60), so implement is recorded-but-stale — re-execute.
  printf 'drift\n' >"$repo/drift.txt"
  git -C "$repo" add drift.txt
  assert_eq "$(ff_field "$repo" 1 implement .recorded)" true "stale implement still recorded"
  assert_eq "$(ff_field "$repo" 1 implement .current)" false "stale implement not current"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" false "stale evidence never fast-forwards"
  git -C "$repo" reset -q drift.txt && rm "$repo/drift.txt"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" true "restored tree restores currency"

  # Report written: report phase fast-forwards; the review pass does not.
  write_report "$repo" 0001 2 >/dev/null
  rrel=".seams/wf-ff/0001-CH-001-scenario-report.md"
  assert_eq "$(ff_field "$repo" 1 report .fast_forward)" true "written report fast-forwards"
  assert_eq "$(ff_field "$repo" 1 report .citation)" "$rrel" "report citation is the artifact"
  assert_eq "$(ff_field "$repo" 1 review .recorded)" false "review unrecorded"
  assert_eq "$(ff_field "$repo" 1 review .fast_forward)" false "review must run"

  # A review verdict that reopens implementation makes review recorded-but-
  # stale AND pulls implement out of currency (repair lane, FR-15).
  record "$repo" "$rrel" --outcome changes_requested --target implementation --source agent-session:rr-2 --details "[blocker] scenario finding"
  assert_eq "$(ff_field "$repo" 1 review .recorded)" true "reopening verdict still recorded"
  assert_eq "$(ff_field "$repo" 1 review .fast_forward)" false "reopened review never fast-forwards"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" false "repair lane blocks implement fast-forward"
  rid="$(capture_verify "$repo" 1)"
  record "$repo" "$rrel" --outcome verified --source verifier-session:ver-2 --evidence "$rid"

  # Approved review: the adversarial pass fast-forwards; handoff still runs.
  record "$repo" "$rrel" --outcome approved --source agent-session:rr-3
  assert_eq "$(ff_field "$repo" 1 review .recorded)" true "approved review recorded"
  assert_eq "$(ff_field "$repo" 1 review .fast_forward)" true "approved review fast-forwards"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" true "fresh repair verification restores implement"
  assert_eq "$(ff_field "$repo" 1 handoff .fast_forward)" false "handoff not complete yet"

  # Commit + handoff complete: everything cites, nothing re-executes.
  record "$repo" "$rrel" --outcome committing --source agent-session:gh-1
  sha="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rrel" --outcome committed --source "commit:$sha"
  assert_eq "$(ff_field "$repo" 1 handoff .recorded)" false "committed but not handed off"
  record "$repo" "$rrel" --outcome complete --source pr:7
  assert_eq "$(ff_field "$repo" 1 handoff .recorded)" true "handoff complete recorded"
  assert_eq "$(ff_field "$repo" 1 handoff .fast_forward)" true "complete handoff fast-forwards"
  assert_contains "$(ff_field "$repo" 1 handoff .citation)" 'handoff complete' "handoff citation"
  assert_eq "$(ff_field "$repo" 1 implement .fast_forward)" true "shipped seam: implement cites"
  assert_eq "$(ff_field "$repo" 1 review .fast_forward)" true "shipped seam: review cites"

  # The answer is stable machine-readable JSON.
  local out
  out="$( (cd "$repo" && "$SEAMS" --no-log workflow ff --seam 1 --phase implement) )"
  assert_eq "$(yq -p json -oy -r '.schema' <<<"$out")" seams.workflow-ff.v1 "ff schema id"
  assert_eq "$(yq -p json -oy -r '.seam' <<<"$out")" 0001 "ff normalized seam id"

  # Usage errors exit 1.
  expect_wf_fail "ff unknown phase" "$repo" ff --seam 1 --phase paint
  expect_wf_fail "ff unknown seam" "$repo" ff --seam 42 --phase implement
  expect_wf_fail "ff non-numeric seam" "$repo" ff --seam abc --phase implement
}

# ── 5. Breadcrumbs never touch stage-machine legality (D1 guarantee) ─────────
scenario_ledger_isolation() {
  local repo prel
  repo="$(make_repo wf-isolation)"; approve_master "$repo"
  write_plan "$repo" 0001 2 >/dev/null
  prel=".seams/wf-isolation/0001-CH-001-scenario-plan.md"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev-1
  wf "$repo" launched --run-id iso-1 --name seam-t2 --phases 'A,B' >/dev/null
  wf "$repo" completed --run-id iso-1 --status aborted >/dev/null
  # The records ledger has no workflow rows, and the durable stage is untouched.
  ! grep -q '"event"' "$repo/.seams/wf-isolation/records/ledger.jsonl" \
    || fail "breadcrumbs must never enter records/ledger.jsonl"
  local stage
  stage="$( (cd "$repo" && "$SEAMS" state 2>/dev/null) | awk '/^stage:/ && !seen {print $2; seen=1}')"
  assert_eq "$stage" implementation "breadcrumbs leave the stage machine untouched"
}

scenario_launch_breadcrumbs
scenario_run_artifacts
scenario_completion_breadcrumbs
scenario_fast_forward_checks
scenario_ledger_isolation

echo "seams-workflow-run-scenarios: OK"
