#!/usr/bin/env bash
set -euo pipefail

# Scenario tests for the SEAMS setup contract. They simulate the deterministic
# pre-seeding of .seams/seams.toml, run `seams setup`, then verify the resulting
# local SEAMS state (symlinked template layer + rendered runtime files) and the
# phase reported by reconstruct-state.sh.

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
  for key in issue branch_prefix plan instructions done; do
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
  local repo="$1" issue="$2" prefix="$3" plan="${4:-}" instructions="${5:-}"
  mkdir -p "$repo/.seams"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$issue"
branch_prefix = "$prefix"
TOML
  if [[ -n "$plan" ]]; then
    plan="$plan" yq -p toml -o toml -i '.seams.plan = strenv(plan)' "$repo/.seams/seams.toml"
  fi
  if [[ -n "$instructions" ]]; then
    instructions="$instructions" yq -p toml -o toml -i '.seams.instructions = strenv(instructions)' "$repo/.seams/seams.toml"
  fi
}

phase_of() {
  (cd "$1" && ./.seams/reconstruct-state.sh 2>/dev/null) | awk '/^phase:[[:space:]]/{print $2; exit}'
}

state_of() {
  (cd "$1" && ./.seams/reconstruct-state.sh 2>/dev/null)
}

state_field() {
  local repo="$1" field="$2"
  state_of "$repo" | awk -v f="$field" '$0 ~ "^" f ":[[:space:]]" { sub("^" f ":[[:space:]]*", ""); print; exit }'
}

assert_state_field() {
  local repo="$1" field="$2" expected="$3"
  assert_eq "$(state_field "$repo" "$field")" "$expected" "state $field"
}

verify_common_setup() {
  local repo="$1" issue="$2"
  # Real local runtime files.
  assert_file "$repo/.seams/seams.toml"
  assert_file "$repo/.seams/dispatch.config.toml"
  assert_file "$repo/.seams/agents.toml"
  assert_file "$repo/.seams/workflow.toml"
  assert_file "$repo/.seams/state.toml"
  grep -Fq 'runtime = "pi_rpc"' "$repo/.seams/agents.toml" \
    || fail "agents.toml should default to Pi RPC"
  grep -Fq 'human_facing = true' "$repo/.seams/agents.toml" \
    || fail "agents.toml should define a human-facing coordinator"
  # Shared template layer (symlinks back to the template).
  assert_symlink "$repo/.seams/prompts"
  assert_symlink "$repo/.seams/reconstruct-state.sh"
  assert_symlink "$repo/.seams/cleanup.sh"
  assert_symlink "$repo/.seams/README.md"
  # pi-subagents specialist agents + coordinator linked into .pi/agents.
  assert_symlink "$repo/.pi/agents/coordinator.md"
  assert_symlink "$repo/.pi/agents/seam-planner.md"
  [[ -d "$repo/.seams/$issue" ]] || fail "expected issue artifact dir .seams/$issue"
  grep -Fq "cwd = \"$(cd "$repo" && pwd -P)\"" "$repo/.seams/dispatch.config.toml" \
    || fail "dispatch cwd should point at scenario repo" "$(grep -n '^cwd' "$repo/.seams/dispatch.config.toml")"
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
  assert_eq "$(phase_of "$repo")" "needs_source_plan" "plain phase"
  grep -Fq 'name = "source-plan-first"' "$repo/.seams/workflow.toml" \
    || fail "plain no-plan should select source-plan-first workflow"
  assert_state_field "$repo" issue plain-no-plan
  assert_state_field "$repo" plan none
  assert_state_field "$repo" branch_prefix feat/plain-no-plan-
  assert_state_field "$repo" instructions none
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
  grep -Fq 'name = "existing-plan-seams"' "$repo/.seams/workflow.toml" \
    || fail "existing plan should select existing-plan-seams workflow"
  assert_state_field "$repo" issue existing-plan
  assert_state_field "$repo" plan "$plan"
  assert_state_field "$repo" branch_prefix feat/existing-plan-
}

test_instruction_no_plan() {
  local repo="$TMP_DIR/instruction-no-plan"
  local instructions="Focus the source plan on adding Pi adapter support and keepalive behavior."
  make_repo instruction-no-plan "$repo" feat/instruction-no-plan
  seed_toml "$repo" instruction-no-plan feat/instruction-no-plan- "" "$instructions"

  (cd "$repo" && "$SEAMS" setup >/tmp/seams-scenario-instruction.out 2>&1) \
    || fail "setup failed for instruction no-plan" "$(cat /tmp/seams-scenario-instruction.out)"

  verify_common_setup "$repo" instruction-no-plan
  assert_expected_config instruction-no-plan "$repo"
  assert_eq "$(yq -p toml -oy -r '.seams.plan // ""' "$repo/.seams/seams.toml")" "" "instruction plan omitted"
  assert_eq "$(yq -p toml -oy -r '.seams.instructions' "$repo/.seams/seams.toml")" "$instructions" "instructions preserved"
  assert_eq "$(phase_of "$repo")" "needs_source_plan" "instruction phase"
  grep -Fq 'name = "source-plan-first"' "$repo/.seams/workflow.toml" \
    || fail "instruction no-plan should select source-plan-first workflow"
  grep -Fq "instructions: $instructions" <<<"$(state_of "$repo")" \
    || fail "state packet should expose source-plan instructions" "$(state_of "$repo")"
  assert_state_field "$repo" issue instruction-no-plan
  assert_state_field "$repo" plan none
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
  assert_state_field "$repo" issue already-setup-one-seam
  assert_state_field "$repo" plan "$plan"
  assert_state_field "$repo" branch_prefix feat/already-setup-one-seam-

  # reconstruct-state stays lean even when completed seam artifacts already exist;
  # it should not dump or infer progress from artifact bodies/front matter.
  if grep -q 'CH-001\|abc1234\|Seam Report' <<<"$(state_of "$repo")"; then
    fail "state packet should not dump completed seam artifact details" "$(state_of "$repo")"
  fi
}

test_plain_no_plan
test_existing_plan
test_instruction_no_plan
test_already_setup_one_seam

echo "seams skill scenario tests passed"
