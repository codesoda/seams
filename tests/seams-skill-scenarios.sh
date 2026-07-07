#!/usr/bin/env bash
set -euo pipefail

# Scenario tests for the SEAMS setup contract. They simulate the deterministic
# pre-seeding of .seams/seams.toml, run `seams setup`, then verify the resulting
# local SEAMS state (symlinked template layer + rendered runtime files) and the
# phase reported by `seams state`.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
FIXTURES="$ROOT/tests/fixtures"
# Keep setup hermetic: don't reach out to install the pi-subagents extension.
export SEAMS_SKIP_PI_EXTENSION=1
TMPDIR_ROOT="${TMPDIR:-/tmp}"
TMP_DIR="$(mktemp -d "${TMPDIR_ROOT%/}/seams-skill-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

fail() {
  echo "Assertion failed: $1" >&2
  [[ -n "${2:-}" ]] && { echo "--- context ---" >&2; echo "$2" >&2; echo "---------------" >&2; }
  exit 1
}

assert_eq() {
  local got="$1" expected="$2" label="$3"
  [[ "$got" == "$expected" ]] || fail "$label: expected '$expected', got '$got'"
}

assert_file() { [[ -f "$1" ]] || fail "expected file: $1"; }
assert_symlink() { [[ -L "$1" ]] || fail "expected symlink: $1"; }

assert_expected_config() {
  local scenario="$1" repo="$2" key
  local expected="$ROOT/tests/expected/${scenario}.toml"
  assert_file "$expected"
  for key in issue branch_prefix plan done; do
    local want got
    want="$(yq -p toml -oy -r ".seams.${key} // \"\"" "$expected")"
    got="$(yq -p toml -oy -r ".seams.${key} // \"\"" "$repo/.seams/seams.toml")"
    assert_eq "$got" "$want" "$scenario config $key"
  done
}

make_repo() {
  local fixture="$1" repo="$2" branch="$3"
  mkdir -p "$repo"
  (cd "$FIXTURES/$fixture" && tar cf - .) | (cd "$repo" && tar xf -)
  git -C "$repo" init -q
  git -C "$repo" config user.name "Seams Scenario Test"
  git -C "$repo" config user.email "seams-scenario@example.com"
  git -C "$repo" add .
  git -C "$repo" commit -q -m "seed fixture"
  git -C "$repo" checkout -q -b "$branch"
}

seed_toml() {
  local repo="$1" issue="$2" prefix="$3" plan="${4:-}"
  mkdir -p "$repo/.seams"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$issue"
branch_prefix = "$prefix"
TOML
  if [[ -n "$plan" ]]; then
    plan="$plan" yq -p toml -o toml -i '.seams.plan = strenv(plan)' "$repo/.seams/seams.toml"
  fi
}

phase_of() {
  (cd "$1" && "$SEAMS" state 2>/dev/null) | awk '/^phase:[[:space:]]/{print $2; exit}'
}

state_of() {
  (cd "$1" && "$SEAMS" state 2>/dev/null)
}

state_field() {
  local repo="$1" field="$2"
  state_of "$repo" | awk -v f="$field" '$0 ~ "^" f ":[[:space:]]" { sub("^" f ":[[:space:]]*", ""); print; exit }'
}

brief_of() {
  (cd "$1" && "$SEAMS" brief 2>/dev/null)
}

brief_field() {
  local repo="$1" field="$2"
  brief_of "$repo" | awk -v f="$field" '$0 ~ "^" f ":[[:space:]]" { sub("^" f ":[[:space:]]*", ""); print; exit }'
}

assert_brief_field() {
  local repo="$1" field="$2" expected="$3"
  assert_eq "$(brief_field "$repo" "$field")" "$expected" "brief $field"
}

assert_state_field() {
  local repo="$1" field="$2" expected="$3"
  assert_eq "$(state_field "$repo" "$field")" "$expected" "state $field"
}

verify_common_setup() {
  local repo="$1" issue="$2"
  # Real local runtime files.
  assert_file "$repo/.seams/seams.toml"
  assert_symlink "$repo/.seams/README.md"
  # Shared methodology docs are baked into the agents, not linked.
  [[ -e "$repo/.seams/prompts" ]] && fail "unexpected .seams/prompts (shared is baked, not linked)"
  # Specialist agents are baked REAL files in .pi/agents: shared partials and
  # project config inlined, no unresolved include markers.
  assert_file "$repo/.pi/agents/coordinator.md"
  assert_file "$repo/.pi/agents/seam-planner.md"
  grep -q '{{@' "$repo/.pi/agents/seam-planner.md" && fail "unbaked include marker in seam-planner.md"
  grep -q '^# Approval Tiers' "$repo/.pi/agents/seam-planner.md" || fail "project config not baked into seam-planner.md"
  [[ -d "$repo/.seams/$issue" ]] || fail "expected issue artifact dir .seams/$issue"
}

test_plain_no_plan() {
  local repo="$TMP_DIR/plain-no-plan"
  make_repo plain-no-plan "$repo" feat/plain-no-plan
  seed_toml "$repo" plain-no-plan feat/plain-no-plan-

  (cd "$repo" && "$SEAMS" setup >/tmp/seams-scenario-plain.out 2>&1) \
    || fail "setup failed for plain no-plan" "$(cat /tmp/seams-scenario-plain.out)"

  verify_common_setup "$repo" plain-no-plan
  assert_expected_config plain-no-plan "$repo"
  assert_eq "$(yq -p toml -oy -r '.seams.issue' "$repo/.seams/seams.toml")" "plain-no-plan" "plain issue"
  assert_eq "$(yq -p toml -oy -r '.seams.branch_prefix' "$repo/.seams/seams.toml")" "feat/plain-no-plan-" "plain branch_prefix"
  assert_eq "$(yq -p toml -oy -r '.seams.plan // ""' "$repo/.seams/seams.toml")" "" "plain plan omitted"
  assert_eq "$(phase_of "$repo")" "needs_master_plan" "plain phase"
  assert_state_field "$repo" artifact_folder .seams/plain-no-plan/
  assert_state_field "$repo" master_plan none
  assert_state_field "$repo" branch_prefix feat/plain-no-plan-
}

test_existing_plan() {
  local repo="$TMP_DIR/existing-plan" plan="docs/plans/2026-06-21-existing-plan.md"
  make_repo existing-plan "$repo" feat/existing-plan
  seed_toml "$repo" existing-plan feat/existing-plan- "$plan"

  (cd "$repo" && "$SEAMS" setup >/tmp/seams-scenario-existing.out 2>&1) \
    || fail "setup failed for existing-plan" "$(cat /tmp/seams-scenario-existing.out)"

  verify_common_setup "$repo" existing-plan
  assert_expected_config existing-plan "$repo"
  assert_eq "$(yq -p toml -oy -r '.seams.plan' "$repo/.seams/seams.toml")" "$plan" "existing plan"
  assert_eq "$(phase_of "$repo")" "seams_in_progress" "existing plan phase"
  assert_state_field "$repo" artifact_folder .seams/existing-plan/
  assert_state_field "$repo" master_plan "$plan"
  assert_state_field "$repo" branch_prefix feat/existing-plan-
}


test_already_setup_one_seam() {
  local repo="$TMP_DIR/already-setup-one-seam" plan="docs/plans/2026-06-21-existing-plan.md"
  make_repo already-setup-one-seam "$repo" feat/already-setup-one-seam

  (cd "$repo" && "$SEAMS" setup >/tmp/seams-scenario-already.out 2>&1) \
    || fail "setup failed for already setup one-seam" "$(cat /tmp/seams-scenario-already.out)"

  verify_common_setup "$repo" already-setup-one-seam
  assert_expected_config already-setup-one-seam "$repo"
  assert_file "$repo/.seams/already-setup-one-seam/0001-CH-001-first-thing-report.md"
  assert_eq "$(yq -p toml -oy -r '.seams.plan' "$repo/.seams/seams.toml")" "$plan" "already setup plan"
  assert_eq "$(phase_of "$repo")" "seams_in_progress" "already setup phase"
  assert_state_field "$repo" artifact_folder .seams/already-setup-one-seam/
  assert_state_field "$repo" master_plan "$plan"
  assert_state_field "$repo" branch_prefix feat/already-setup-one-seam-

  # `seams state` stays lean even when completed seam artifacts already exist;
  # it should not dump or infer progress from artifact bodies/front matter.
  if grep -q 'CH-001\|abc1234\|Seam Report' <<<"$(state_of "$repo")"; then
    fail "state packet should not dump completed seam artifact details" "$(state_of "$repo")"
  fi
}

# A project setup hook (<config dir>/setup-hook.sh) runs last, with SEAMS_* env.
test_setup_hook_runs() {
  local repo="$TMP_DIR/setup-hook" cfg="$TMP_DIR/setup-hook/seams_config"
  make_repo plain-no-plan "$repo" feat/setup-hook
  seed_toml "$repo" setup-hook feat/setup-hook-
  mkdir -p "$cfg"
  cat >"$cfg/setup-hook.sh" <<'HOOK'
echo "ISSUE=$SEAMS_ISSUE PREFIX=$SEAMS_BRANCH_PREFIX IS_WT=$SEAMS_IS_WORKTREE ROOT=$SEAMS_ROOT" > "$SEAMS_ROOT/.seams/hook-ran.txt"
HOOK
  (cd "$repo" && "$SEAMS" setup --config seams_config --no-worktree >/tmp/seams-scenario-hook.out 2>&1) \
    || fail "setup failed with a passing hook" "$(cat /tmp/seams-scenario-hook.out)"
  assert_file "$repo/.seams/hook-ran.txt"
  grep -q "ISSUE=setup-hook" "$repo/.seams/hook-ran.txt" || fail "hook did not receive SEAMS_ISSUE" "$(cat "$repo/.seams/hook-ran.txt")"
}

# A non-zero hook must fail setup (setup is incomplete).
test_setup_hook_failure_fails_setup() {
  local repo="$TMP_DIR/setup-hook-fail" cfg="$TMP_DIR/setup-hook-fail/seams_config"
  make_repo plain-no-plan "$repo" feat/setup-hook-fail
  seed_toml "$repo" setup-hook-fail feat/setup-hook-fail-
  mkdir -p "$cfg"
  printf 'exit 7\n' >"$cfg/setup-hook.sh"
  if (cd "$repo" && "$SEAMS" setup --config seams_config --no-worktree >/tmp/seams-scenario-hookfail.out 2>&1); then
    fail "setup should fail when the hook exits non-zero" "$(cat /tmp/seams-scenario-hookfail.out)"
  fi
  grep -qi "hook failed" /tmp/seams-scenario-hookfail.out || fail "expected 'hook failed' message" "$(cat /tmp/seams-scenario-hookfail.out)"
}

# `seams brief` — compact orientation block: flat key:value lines, relative
# paths only, byte-stable across checkouts, anomaly rollup lines when stranded.
test_brief() {
  local repo="$TMP_DIR/brief" plan="docs/plans/2026-06-21-existing-plan.md" d
  make_repo already-setup-one-seam "$repo" feat/brief
  d="$repo/.seams/already-setup-one-seam"

  assert_brief_field "$repo" phase seams_in_progress
  assert_brief_field "$repo" issue already-setup-one-seam
  assert_brief_field "$repo" seam "(none)"
  assert_brief_field "$repo" artifact_folder .seams/already-setup-one-seam/
  assert_brief_field "$repo" master_plan "$plan"
  assert_brief_field "$repo" branch feat/brief
  assert_brief_field "$repo" branch_prefix feat/already-setup-one-seam-
  assert_brief_field "$repo" shipped 1
  assert_brief_field "$repo" in_flight 0
  assert_brief_field "$repo" anomalies 0
  # Byte-stable: no absolute paths (checkout location) may appear.
  if grep -qF "$repo" <<<"$(brief_of "$repo")"; then
    fail "brief output leaks the checkout path" "$(brief_of "$repo")"
  fi

  # Add an in-flight seam: it becomes the current seam and counts as in_flight.
  cat >"$d/0002-CH-002-second-plan.md" <<'MD'
---
artifact: seam_plan
seam_id: "0002"
title: "CH-002 second thing"
tier: T1
status: planned
checklist_ids: ["CH-002"]
---
# Plan
MD
  assert_brief_field "$repo" seam "0002"
  assert_brief_field "$repo" title "CH-002 second thing"
  assert_brief_field "$repo" tier T1
  assert_brief_field "$repo" status planned
  assert_brief_field "$repo" in_flight 1

  # Strand it: report without commit, then a later committed seam.
  cat >"$d/0002-CH-002-second-report.md" <<'MD'
---
artifact: seam_report
seam_id: "0002"
title: "CH-002 second thing"
status: reported
checklist_ids: ["CH-002"]
---
# Report
MD
  cat >"$d/0003-CH-003-third-report.md" <<'MD'
---
artifact: seam_report
seam_id: "0003"
title: "CH-003 third thing"
status: committed
checklist_ids: ["CH-003"]
commit: def5678
---
# Report
MD
  assert_brief_field "$repo" seam "(none)"
  assert_brief_field "$repo" shipped 2
  assert_brief_field "$repo" in_flight 0
  assert_brief_field "$repo" anomalies 1
  local anom
  anom="$(brief_of "$repo" | grep '^anomaly:' || true)"
  assert_eq "$anom" 'anomaly: 0002 CH-002 "CH-002 second thing" reported-but-not-committed (stranded)' "brief anomaly line"
}

# The invocation log must stay valid JSONL even when args/agent carry double
# quotes and backslashes (JSON is now hand-built with printf, not yq).
test_command_log_json_escaping() {
  local repo="$TMP_DIR/log-json" query='quote " and back\slash here'
  make_repo plain-no-plan "$repo" feat/log-json
  seed_toml "$repo" log-json feat/log-json-
  (cd "$repo" && "$SEAMS" --agent 'coord"inator' ask "$query" >/dev/null 2>&1) || true
  assert_file "$repo/.seams/commands.jsonl"
  local line got
  line="$(tail -1 "$repo/.seams/commands.jsonl")"
  if command -v python3 >/dev/null 2>&1; then
    got="$(printf '%s' "$line" | python3 -c 'import json,sys; o=json.load(sys.stdin); print(o["args"])')" \
      || fail "commands.jsonl line is not valid JSON" "$line"
    assert_eq "$got" "$query" "logged args round-trip"
    got="$(printf '%s' "$line" | python3 -c 'import json,sys; print(json.load(sys.stdin)["agent"])')"
    assert_eq "$got" 'coord"inator' "logged agent round-trip"
  else
    got="$(printf '%s' "$line" | yq -p json -oy -r '.args')" \
      || fail "commands.jsonl line is not valid JSON" "$line"
    assert_eq "$got" "$query" "logged args round-trip"
  fi
}

# Default help is a lean command index: under 1KB, no banner on stderr;
# the full prose moved to `seams help --full`.
test_lean_help() {
  local out_bytes err_bytes full_bytes
  out_bytes="$("$SEAMS" --help | wc -c | tr -d ' ')"
  err_bytes="$("$SEAMS" --help 2>&1 >/dev/null | wc -c | tr -d ' ')"
  [[ "$out_bytes" -lt 1024 ]] || fail "lean help should be under 1KB, got $out_bytes bytes"
  assert_eq "$err_bytes" "0" "lean help stderr bytes (no banner)"
  "$SEAMS" --help | grep -q '^  brief ' || fail "lean help should list brief"
  full_bytes="$("$SEAMS" help --full | wc -c | tr -d ' ')"
  [[ "$full_bytes" -gt "$out_bytes" ]] || fail "help --full should carry the full prose"
  "$SEAMS" help --full | grep -q 'seams matter <f>' || fail "help --full missing full usage text"
}

test_plain_no_plan
test_existing_plan
test_already_setup_one_seam
test_setup_hook_runs
test_setup_hook_failure_fails_setup
test_brief
test_command_log_json_escaping
test_lean_help

echo "seams skill scenario tests passed"
