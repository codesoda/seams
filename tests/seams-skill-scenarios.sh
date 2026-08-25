#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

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
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'"; }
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
  grep -q 'seams record' "$repo/.pi/agents/coordinator.md" || fail "durable record routing missing from baked coordinator"
  grep -q 'phase: plan_draft' "$repo/.pi/agents/coordinator.md" || fail "plan_draft phase routing missing from baked coordinator"
  grep -q 'Every fresh `Agent` call.*MUST include' "$repo/.pi/agents/coordinator.md" || fail "deliberate subagent session naming requirement missing from baked coordinator"
  grep -q 'name: "CH-005 plan"' "$repo/.pi/agents/coordinator.md" || fail "named Agent launch example missing from baked coordinator"
  grep -q 'Use `<seam-id> <action>`' "$repo/.pi/agents/coordinator.md" || fail "subagent session naming convention missing from baked coordinator"
  grep -q 'The report is the research seam' "$repo/.pi/agents/coordinator.md" || fail "research-mode partial not baked into coordinator"
  grep -q 'Inquiry boundaries, not message boundaries' "$repo/.pi/agents/coordinator.md" || fail "inquiry-boundary guidance missing from baked coordinator"
  grep -q '{{@' "$repo/.pi/agents/coordinator.md" && fail "unbaked include marker in coordinator.md"
  grep -q 'seams transition' "$repo/.pi/agents/coordinator.md" && fail "obsolete 'seams transition' in baked coordinator"
  grep -q 'seams gate' "$repo/.pi/agents/coordinator.md" && fail "obsolete 'seams gate' in baked coordinator"
  grep -q -- '--verdict-options' "$repo/.pi/agents/coordinator.md" || fail "Tier 3 discuss verdict options missing from baked coordinator"
  grep -q 'session.done.*payload.verdict' "$repo/.pi/agents/coordinator.md" || fail "Tier 3 discuss final verdict handling missing from baked coordinator"
  grep -q 'artifact: master_plan' "$repo/.pi/agents/master-planner.md" || fail "master-plan identity schema missing from baked planner"
  grep -q 'records ledger' "$repo/.pi/agents/seam-reporter.md" || fail "records-ledger model missing from baked reporter"
  grep -q 'handoff_status:' "$repo/.pi/agents/seam-reporter.md" && fail "obsolete lifecycle front matter in baked reporter"
  grep -q 'fixup_commit' "$repo/.pi/agents/seam-github.md" || fail "post-commit fixup route missing from baked GitHub agent"
  grep -q 'Approved Plan-Only Seam Application' "$repo/.pi/agents/master-planner.md" || fail "plan-only staging owner missing from baked master planner"

  # Fresh launches of the long-lived resume-loop specialists must return their
  # agent IDs immediately. Every other role retains per-call foreground/background
  # choice; frontmatter is intentionally absent there.
  local agent_file agent_name
  local background_agents=' master-planner master-plan-reviewer seam-planner seam-plan-reviewer seam-implementer seam-reporter seam-report-reviewer seam-github '
  for agent_file in "$repo"/.pi/agents/*.md; do
    agent_name="$(basename "$agent_file" .md)"
    if [[ "$background_agents" == *" $agent_name "* ]]; then
      grep -q '^run_in_background: true$' "$agent_file" \
        || fail "background-default missing from $agent_name.md"
    else
      grep -q '^run_in_background:' "$agent_file" \
        && fail "caller-selected role forces background mode: $agent_name.md"
    fi
  done
  grep -q 'Record the returned agent ID immediately' "$repo/.pi/agents/coordinator.md" \
    || fail "coordinator omits immediate background agent-ID capture"
  grep -q 'A resume stays foreground by default' "$repo/.pi/agents/coordinator.md" \
    || fail "coordinator omits explicit background-resume split"

  # Granular support agents stay read-only and persist full transcripts through
  # Pi's normal session-dir precedence (no project-specific session_dir).
  local support name expected_tools expected_thinking expected_turns
  for name in support-file-finder support-callsite-tracer support-pattern-scout support-test-scout support-claim-challenger; do
    support="$repo/.pi/agents/$name.md"
    case "$name" in
      support-file-finder) expected_tools='grep, find'; expected_thinking=low; expected_turns=12 ;;
      support-callsite-tracer) expected_tools='read, grep, find'; expected_thinking=low; expected_turns=20 ;;
      support-claim-challenger) expected_tools='read, grep, find'; expected_thinking=low; expected_turns=16 ;;
      *) expected_tools='read, grep, find'; expected_thinking=low; expected_turns=16 ;;
    esac
    assert_file "$support"
    grep -q '{{@' "$support" && fail "unbaked include marker in $name.md"
    grep -q '^model: openai-codex/gpt-5.6-luna$' "$support" || fail "unexpected model in $name.md"
    grep -q "^tools: $expected_tools$" "$support" || fail "unexpected tools in $name.md"
    grep -q "^thinking: $expected_thinking$" "$support" || fail "unexpected thinking in $name.md"
    grep -q "^max_turns: $expected_turns$" "$support" || fail "unexpected turn cap in $name.md"
    grep -q '^extensions: false$' "$support" || fail "extensions enabled in $name.md"
    grep -q '^skills: false$' "$support" || fail "skills enabled in $name.md"
    grep -q '^persist_session: true$' "$support" || fail "missing transcript persistence in $name.md"
    grep -q '^session_dir:' "$support" && fail "support agent overrides Pi session location: $name.md"
  done

  # Only the four discovery/review owners opt into nested delegation. Their
  # allowlists are explicit; leaf support agents inherit allow_subagents=false.
  grep -q '^allow_subagents: true$' "$repo/.pi/agents/master-planner.md" || fail "nested support disabled in master-planner.md"
  grep -q '^allowed_subagents: support-file-finder, support-callsite-tracer, support-pattern-scout, support-test-scout$' "$repo/.pi/agents/master-planner.md" || fail "unexpected nested allowlist in master-planner.md"

  # seam-planner additionally gets support-claim-challenger — not for discovery,
  # but to falsify its own finished draft before review sees it. In the source
  # corpus, 62 of 213 review objections (29%) were claims about existing code
  # that were simply untrue, each costing a full review-plus-revision round; a
  # challenger run is ~4 minutes and under $0.10.
  grep -q '^allow_subagents: true$' "$repo/.pi/agents/seam-planner.md" || fail "nested support disabled in seam-planner.md"
  grep -q '^allowed_subagents: support-file-finder, support-callsite-tracer, support-pattern-scout, support-test-scout, support-claim-challenger$' "$repo/.pi/agents/seam-planner.md" || fail "unexpected nested allowlist in seam-planner.md"
  for name in master-plan-reviewer seam-plan-reviewer; do
    grep -q '^allow_subagents: true$' "$repo/.pi/agents/$name.md" || fail "nested support disabled in $name.md"
    grep -q '^allowed_subagents: support-claim-challenger$' "$repo/.pi/agents/$name.md" || fail "unexpected nested allowlist in $name.md"
  done
  for name in support-file-finder support-callsite-tracer support-pattern-scout support-test-scout support-claim-challenger; do
    grep -q '^allow_subagents:' "$repo/.pi/agents/$name.md" && fail "leaf support agent enables nesting: $name.md"
  done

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
  # An existing recorded plan still needs its approvals in the records ledger
  # before seam carving begins — no projection from file existence or prose.
  assert_eq "$(phase_of "$repo")" "needs_master_plan" "existing plan phase"
  assert_eq "$(state_field "$repo" stage)" "master_plan_review" "existing plan stage"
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
  # Without ledger records, prior artifacts prove nothing: approvals must be
  # recorded before the session is back in seams_in_progress.
  assert_eq "$(phase_of "$repo")" "needs_master_plan" "already setup phase"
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

# A stale pi-subagents ref cannot satisfy prompts that require newer Agent tool
# parameters. Setup must install the required ref project-locally so it overrides
# an older user-wide or project-local package.
test_stale_pi_subagents_ref_is_upgraded() {
  local repo="$TMP_DIR/stale-pi-subagents" stub="$TMP_DIR/stale-pi-subagents-bin"
  local args="$TMP_DIR/stale-pi-subagents-install-args.txt"
  make_repo plain-no-plan "$repo" feat/stale-pi-subagents
  seed_toml "$repo" stale-pi-subagents feat/stale-pi-subagents-
  mkdir -p "$stub"
  cat >"$stub/pi" <<'STUB'
#!/usr/bin/env bash
case "${1:-}" in
  list)
    echo '  git:github.com/codesoda/pi-subagents@v0.10.4-persist-nested'
    ;;
  install)
    printf '%s\n' "$*" >>"$PI_ARGS_OUT"
    ;;
  *)
    echo "unexpected pi command: $*" >&2
    exit 2
    ;;
esac
STUB
  chmod +x "$stub/pi"

  (cd "$repo" && env -u SEAMS_SKIP_PI_EXTENSION PI_ARGS_OUT="$args" PATH="$stub:$PATH" \
    "$SEAMS" setup --no-worktree >/tmp/seams-scenario-pi-upgrade.out 2>&1) \
    || fail "setup failed while upgrading stale pi-subagents" "$(cat /tmp/seams-scenario-pi-upgrade.out)"

  # setup installs more than one extension, so assert on the pi-subagents line
  # rather than on the last write — otherwise adding an extension breaks this.
  assert_file "$args"
  assert_contains "$(cat "$args")" \
    "install -l git:github.com/codesoda/pi-subagents@v0.10.4-seams-session-lineage" \
    "stale pi-subagents upgrade command"
  assert_contains "$(cat "$args")" "install -l" "session-roll extension installed project-locally"
}

# --help is a lean, agent-friendly command index with zero stderr; the full
# prose lives behind `seams help --full`.
test_lean_help() {
  local out err full
  out="$("$SEAMS" --help 2>/tmp/seams-scenario-help.err)" || fail "seams --help exited non-zero"
  err="$(cat /tmp/seams-scenario-help.err)"
  [[ -z "$err" ]] || fail "seams --help must not write to stderr (no banner)" "$err"
  grep -q 'seams <command|url|"question">' <<<"$out" || fail "lean help should open with the command index" "$out"
  grep -q 'prefer `seams` directly' <<<"$out" || fail "lean help should demote setup to a scripts/CI escape hatch" "$out"
  grep -q 'seams help --full' <<<"$out" || fail "lean help should point at help --full" "$out"
  grep -q 'tools.*PATH-only' <<<"$out" || fail "lean help should list the read-only tools packet" "$out"
  # Budget raised 1800 -> 1950 for the paired `tools` / `tool add` registry entries;
  # 1950 -> 2030 for the `pr-feedback` capture command (#66);
  # 2030 -> 2210 for the GH-64 learning-loop rows (hint lifecycle, reflect, mine);
  # 2210 -> 2270 for the `workflow` breadcrumb/fast-forward row (#75 v1).
  [[ "${#out}" -lt 2270 ]] || fail "lean help should stay compact (<2270 bytes, got ${#out})"
  full="$("$SEAMS" help --full 2>/tmp/seams-scenario-helpfull.err)" || fail "seams help --full exited non-zero"
  [[ -z "$(cat /tmp/seams-scenario-helpfull.err)" ]] || fail "seams help --full must not write to stderr"
  grep -q 'Install model' <<<"$full" || fail "help --full should contain the full prose" "$full"
}

test_plain_no_plan
test_existing_plan
test_already_setup_one_seam
test_setup_hook_runs
test_setup_hook_failure_fails_setup
test_stale_pi_subagents_ref_is_upgraded
test_lean_help

echo "seams skill scenario tests passed"
