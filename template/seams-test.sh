#!/usr/bin/env bash
set -euo pipefail

# Tests setup.sh + seams.sh against throwaway git repos, using this seams project
# as the template home. Covers: symlink topology, --config per-file override +
# fallback, rendered local dispatch config (absolute cwd), root ./seams.sh + local
# ignore, seams.toml bootstrap/normalization, worktree handling, the "run setup
# first" guard, and phase transitions. Never touches real consumer state.

SEAMS_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SETUP="$SEAMS_HOME/setup.sh"
TPL="$SEAMS_HOME/template"
SEAMS_SH="$TPL/seams.sh"
CLEANUP_SH="$TPL/cleanup.sh"

TMPDIR_ROOT="${TMPDIR:-/tmp}"
TMP_DIR="$(mktemp -d "${TMPDIR_ROOT%/}/seams-test.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

CAPTURE_OUTPUT=""
CAPTURE_STATUS=0
run_and_capture() { set +e; CAPTURE_OUTPUT="$("$@" 2>&1)"; CAPTURE_STATUS=$?; set -e; }

fail() {
  echo "Assertion failed: $1" >&2
  [[ -n "${2:-}" ]] && { echo "--- context ---" >&2; echo "$2" >&2; echo "---------------" >&2; }
  exit 1
}
assert_file_contains() { grep -Fq -- "$2" "$1" || fail "expected '$1' to contain: $2" "$(cat "$1" 2>/dev/null || echo '<no file>')"; }
assert_contains()      { grep -Fq -- "$2" <<<"$1" || fail "expected output to contain: $2" "$1"; }
assert_symlink_to()    { [[ -L "$1" ]] || fail "expected a symlink at '$1'"; local a; a="$(readlink "$1")"; [[ "$a" == "$2" ]] || fail "expected '$1' -> '$2', got '$a'"; }
assert_real_file()     { [[ -f "$1" && ! -L "$1" ]] || fail "expected a real (non-symlink) file at '$1'"; }

make_consumer_repo() {
  local repo="$1"
  git init -q "$repo"
  git -C "$repo" config user.name "Seams Test"
  git -C "$repo" config user.email "seams-test@example.com"
  mkdir -p "$repo/docs/plans"
  printf '# Plan\n\n- [ ] CH-001 thing\n' >"$repo/docs/plans/2026-05-20-test-plan.md"
  git -C "$repo" add docs/plans/2026-05-20-test-plan.md
  git -C "$repo" commit -q -m "seed"
}

phase_of() {
  local out
  out="$( cd "$1" && ./.seams/reconstruct-state.sh 2>/dev/null )" || true
  awk '/^phase:[[:space:]]/{print $2; exit}' <<<"$out"
}

# ── setup.sh on a plain checkout, default (template) config ──────────────────
test_setup_default() {
  local repo="$TMP_DIR/default"
  make_consumer_repo "$repo"
  local repo_r; repo_r="$(cd "$repo" && pwd -P)"

  run_and_capture bash -c "cd '$repo' && printf '#582\n\n' | '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "setup should succeed" "$CAPTURE_OUTPUT"

  assert_symlink_to "$repo/.seams/prompts"              "$TPL/prompts"
  assert_symlink_to "$repo/.seams/seams.sh"             "$TPL/seams.sh"
  assert_symlink_to "$repo/.seams/reconstruct-state.sh" "$TPL/reconstruct-state.sh"
  assert_symlink_to "$repo/.seams/cleanup.sh"           "$TPL/cleanup.sh"
  assert_symlink_to "$repo/.seams/README.md"            "$TPL/README.md"
  assert_symlink_to "$repo/.seams/config/_tiers.md"     "$TPL/config/_tiers.md"

  assert_real_file "$repo/.seams/dispatch.config.toml"
  assert_file_contains "$repo/.seams/dispatch.config.toml" "cwd = \"$repo_r\""
  assert_file_contains "$repo/.seams/dispatch.config.toml" "prompt_file = \"$repo_r/.seams/prompts/agents/coordinator.md\""

  assert_real_file "$repo/.seams/seams.toml"
  assert_file_contains "$repo/.seams/seams.toml" "issue = \"GH-582\""
  assert_file_contains "$repo/.seams/seams.toml" "branch_prefix = \"feat/gh582-\""
  [[ -d "$repo/.seams/GH-582" ]] || fail "GH-582 dir not created"

  assert_symlink_to "$repo/seams.sh" ".seams/seams.sh"
  assert_file_contains "$(git -C "$repo" rev-parse --absolute-git-dir)/info/exclude" "/seams.sh"

  [[ "$(phase_of "$repo")" == "needs_source_plan" ]] || fail "expected needs_source_plan"
}

# ── --config: per-file override + per-file fallback + rendered-from-override ──
test_setup_config_override() {
  local repo="$TMP_DIR/override"
  make_consumer_repo "$repo"
  local repo_r; repo_r="$(cd "$repo" && pwd -P)"

  mkdir -p "$repo/docs/seams_config"
  printf '# Custom Tiers\nMARKER_CUSTOM_TIERS\n' >"$repo/docs/seams_config/_tiers.md"
  # A dispatch source with a marker so we can prove it was the render source.
  cat >"$repo/docs/seams_config/dispatch.config.toml" <<'TOML'
name = "SEAMS"
cell_id = "seams"
cwd = ".."
# MARKER_CUSTOM_DISPATCH
[[agents]]
name = "co-ordinator"
prompt_file = "prompts/agents/coordinator.md"
launch = false
TOML

  run_and_capture bash -c "cd '$repo' && printf '#7\n\n' | '$SETUP' --config docs/seams_config"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "setup --config should succeed" "$CAPTURE_OUTPUT"

  # Overridden file links to the project folder; un-overridden file falls back.
  assert_symlink_to "$repo/.seams/config/_tiers.md"  "$repo_r/docs/seams_config/_tiers.md"
  assert_symlink_to "$repo/.seams/config/_review.md" "$TPL/config/_review.md"

  # Dispatch rendered FROM the override source (marker present) with absolute cwd.
  assert_real_file "$repo/.seams/dispatch.config.toml"
  assert_file_contains "$repo/.seams/dispatch.config.toml" "MARKER_CUSTOM_DISPATCH"
  assert_file_contains "$repo/.seams/dispatch.config.toml" "cwd = \"$repo_r\""
}

# ── Worktree: same treatment, rendered cwd = the worktree ────────────────────
test_setup_worktree() {
  local main="$TMP_DIR/wt-main" wt="$TMP_DIR/wt-feature"
  make_consumer_repo "$main"
  git -C "$main" worktree add -q "$wt" -b feature-x
  local wt_r; wt_r="$(cd "$wt" && pwd -P)"

  run_and_capture bash -c "cd '$wt' && printf '#910\n\n' | '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "worktree setup should succeed" "$CAPTURE_OUTPUT"

  assert_symlink_to "$wt/.seams/prompts"  "$TPL/prompts"
  assert_symlink_to "$wt/.seams/seams.sh" "$TPL/seams.sh"
  assert_real_file  "$wt/.seams/seams.toml"
  assert_real_file  "$wt/.seams/dispatch.config.toml"
  assert_file_contains "$wt/.seams/dispatch.config.toml" "cwd = \"$wt_r\""
  assert_file_contains "$wt/.seams/seams.toml" "issue = \"GH-910\""
}

# ── seams.sh refuses to run before setup ─────────────────────────────────────
test_seams_requires_setup() {
  local repo="$TMP_DIR/nosetup"
  make_consumer_repo "$repo"
  run_and_capture bash -c "cd '$repo' && '$SEAMS_SH' --once"
  [[ "$CAPTURE_STATUS" != "0" ]] || fail "seams.sh should fail without setup" "$CAPTURE_OUTPUT"
  assert_contains "$CAPTURE_OUTPUT" "setup.sh"
}

# ── Re-running setup is idempotent and preserves seams.toml ──────────────────
test_setup_idempotent() {
  local repo="$TMP_DIR/idem"
  make_consumer_repo "$repo"
  run_and_capture bash -c "cd '$repo' && printf '#1\n\n' | '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "first setup should succeed" "$CAPTURE_OUTPUT"
  # Second run needs no stdin (issue already recorded) and must not error.
  run_and_capture bash -c "cd '$repo' && '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "re-run should succeed" "$CAPTURE_OUTPUT"
  assert_file_contains "$repo/.seams/seams.toml" "issue = \"GH-1\""
}

# ── Legacy .env.seams is migrated to seams.toml ──────────────────────────────
test_setup_migrates_legacy_env() {
  local repo="$TMP_DIR/legacy"
  make_consumer_repo "$repo"
  mkdir -p "$repo/.seams"
  cat >"$repo/.seams/.env.seams" <<'ENV'
SEAMS_ISSUE=GH-77
SEAMS_BRANCH_PREFIX=feat/gh77-
SEAMS_PLAN=docs/plans/2026-05-20-test-plan.md
SEAMS_DONE=1
ENV

  run_and_capture bash -c "cd '$repo' && '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "legacy setup migration should succeed" "$CAPTURE_OUTPUT"
  assert_file_contains "$repo/.seams/seams.toml" "issue = \"GH-77\""
  assert_file_contains "$repo/.seams/seams.toml" "branch_prefix = \"feat/gh77-\""
  assert_file_contains "$repo/.seams/seams.toml" "plan = \"docs/plans/2026-05-20-test-plan.md\""
  assert_file_contains "$repo/.seams/seams.toml" "done = true"
  [[ "$(phase_of "$repo")" == "finished" ]] || fail "expected migrated session to be finished"
}

# ── Phase transitions via the (symlinked) reconstruct-state.sh ───────────────
test_phase_transitions() {
  local repo="$TMP_DIR/phases"
  make_consumer_repo "$repo"
  run_and_capture bash -c "cd '$repo' && printf '#582\n\n' | '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "setup should succeed" "$CAPTURE_OUTPUT"

  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "GH-582"
branch_prefix = "feat/gh582-"
plan = "docs/plans/2026-05-20-test-plan.md"
TOML
  [[ "$(phase_of "$repo")" == "seams_in_progress" ]] || fail "expected seams_in_progress"

  yq -p toml -o toml -i '.seams.done = true' "$repo/.seams/seams.toml"
  [[ "$(phase_of "$repo")" == "finished" ]] || fail "expected finished"
}

# ── Lean state packet: no stray-issue guessing, no artifact dump ─────────────
test_state_is_lean_and_scoped() {
  local repo="$TMP_DIR/lean"
  make_consumer_repo "$repo"
  run_and_capture bash -c "cd '$repo' && printf '#582\n\n' | '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "setup should succeed" "$CAPTURE_OUTPUT"

  # seams.toml with no issue + a stray report dir from an unrelated item.
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
branch_prefix = "feat/x-"
TOML
  mkdir -p "$repo/.seams/GH-999"
  printf -- '---\nartifact: seam_report\nissue: GH-999\ncommit: null\n---\n# stray\n' \
    >"$repo/.seams/GH-999/0001-stray-report.md"

  local out
  out="$( cd "$repo" && ./.seams/reconstruct-state.sh 2>/dev/null )" || true

  if grep -q 'GH-999' <<<"$out"; then fail "state leaked the stray issue GH-999" "$out"; fi
  grep -q 'phase: bootstrap_incomplete' <<<"$out" || fail "expected bootstrap_incomplete with no issue" "$out"
  if grep -qE 'Seam Artifacts|Front Matter Skim|Report Commit Cross-Check|Plan Headings|## Git Status' <<<"$out"; then
    fail "lean packet must not dump artifact/git sections" "$out"
  fi
}

# ── seams.sh launches the broker with a per-session monitor port ─────────────
test_cleanup_script() {
  local repo="$TMP_DIR/cleanup"
  make_consumer_repo "$repo"
  run_and_capture bash -c "cd '$repo' && printf '#44\n\n' | '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "setup should succeed" "$CAPTURE_OUTPUT"

  run_and_capture bash -c "cd '$repo' && '$CLEANUP_SH'"
  [[ "$CAPTURE_STATUS" != "0" ]] || fail "cleanup should refuse unfinished session" "$CAPTURE_OUTPUT"
  assert_contains "$CAPTURE_OUTPUT" "appears unfinished"
  [[ -d "$repo/.seams" ]] || fail "unfinished cleanup must leave .seams"

  yq -p toml -o toml -i '.seams.done = true' "$repo/.seams/seams.toml"
  run_and_capture bash -c "cd '$repo' && ./.seams/cleanup.sh"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "cleanup should succeed for finished session" "$CAPTURE_OUTPUT"
  [[ ! -e "$repo/.seams" ]] || fail "cleanup should remove .seams"
  [[ ! -e "$repo/seams.sh" ]] || fail "cleanup should remove root seams.sh symlink"
}

# ── seams.sh launches the broker with a per-session monitor port ─────────────
test_monitor_port_flag() {
  local repo="$TMP_DIR/monport"
  make_consumer_repo "$repo"
  run_and_capture bash -c "cd '$repo' && printf '#123\n\n' | '$SETUP'"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "setup should succeed" "$CAPTURE_OUTPUT"

  # Stub bin (outside the repo so it can't perturb git/reconstruct-state):
  #   dispatch — `team` fails until `serve` has run (so the launch path is taken),
  #              `serve` records the --monitor port and marks the broker "up".
  #   lsof     — always "nothing listening", so monitor_port's probe is a no-op
  #              and the assertion pins the deterministic derived port.
  local bin="$TMP_DIR/monport-bin" state="$TMP_DIR/monport-state"
  mkdir -p "$bin" "$state"
  cat >"$bin/dispatch" <<'STUB'
#!/usr/bin/env bash
cmd=""; monitor=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --config)  shift 2 ;;
    --monitor) monitor="$2"; shift 2 ;;
    serve)     cmd="serve"; shift ;;
    team)      cmd="team"; shift ;;
    *)         shift ;;
  esac
done
case "$cmd" in
  team)  [[ -f "$DISPATCH_STUB_STATE/up" ]] && exit 0 || exit 1 ;;
  serve) printf '%s\n' "$monitor" >"$DISPATCH_STUB_STATE/monitor_port"; : >"$DISPATCH_STUB_STATE/up"; exit 0 ;;
  *)     exit 0 ;;
esac
STUB
  printf '#!/usr/bin/env bash\nexit 1\n' >"$bin/lsof"   # probe always sees the port as free
  chmod +x "$bin/dispatch" "$bin/lsof"

  # One loop with the stubbed broker + a no-op coordinator (nothing real launches).
  run_and_capture bash -c "cd '$repo' && PATH=\"$bin:\$PATH\" DISPATCH_STUB_STATE='$state' SEAMS_COORDINATOR_CMD=true '$SEAMS_SH' --once"
  [[ "$CAPTURE_STATUS" == "0" ]] || fail "seams.sh --once should succeed with stubbed broker" "$CAPTURE_OUTPUT"

  # GH-123 → MONITOR_PORT_BASE(8385) + 123 % MONITOR_PORT_SPAN(400) = 8508.
  assert_file_contains "$state/monitor_port" "8508"
  assert_contains "$CAPTURE_OUTPUT" "monitor: http://localhost:8508"
}

test_setup_default
test_setup_config_override
test_setup_worktree
test_seams_requires_setup
test_setup_idempotent
test_setup_migrates_legacy_env
test_phase_transitions
test_state_is_lean_and_scoped
test_cleanup_script
test_monitor_port_flag

echo "seams tests passed"
