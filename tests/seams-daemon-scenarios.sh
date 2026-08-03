#!/usr/bin/env bash
set -euo pipefail

# Hermetic shell-side seamsd integration and machine-readable state contracts.
# The real daemon is covered by its Rust tests; this suite proves the Bash CLI
# remains optional, non-blocking, correctly identified, and test-disableable.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq required" >&2; exit 1; }
# run-all exports the mandatory test opt-out; this suite uses only its local
# stub and toggles the opt-out explicitly in the scenarios below.
unset SEAMS_NO_DAEMON

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-daemon-scenarios.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
trap 'rm -rf "$TMP_ROOT"' EXIT
STUB_BIN="$TMP_ROOT/bin"
CALLS="$TMP_ROOT/seamsd.calls"
mkdir -p "$STUB_BIN"

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }

cat >"$STUB_BIN/seamsd" <<'STUB'
#!/usr/bin/env bash
line='CALL'
for arg in "$@"; do line+=" <$arg>"; done
printf '%s\n' "$line" >>"${SEAMSD_CALLS:?}"
exit 0
STUB
chmod +x "$STUB_BIN/seamsd"
cat >"$STUB_BIN/pi" <<'STUB'
#!/usr/bin/env bash
exit 0
STUB
chmod +x "$STUB_BIN/pi"
export SEAMSD_CALLS="$CALLS"

wait_for_calls() {
  local needle="$1" i
  for ((i=0; i<100; i++)); do
    [[ -f "$CALLS" ]] && grep -Fq -- "$needle" "$CALLS" && return 0
    sleep 0.02
  done
  fail "timed out waiting for seamsd call containing $needle" "$(cat "$CALLS" 2>/dev/null || true)"
}

make_repo() {
  local repo="$TMP_ROOT/repo"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS daemon test"
  git -C "$repo" config user.email "seams-daemon@example.test"
  printf '# fixture\n' >"$repo/README.md"
  git -C "$repo" add README.md
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/.seams/demo"
  printf '[seams]\nissue = "demo"\n' >"$repo/.seams/seams.toml"
  printf '%s' "$repo"
}

scenario_json_contracts() {
  local repo state progress
  repo="$(make_repo)"
  state="$(cd "$repo" && PATH="$STUB_BIN:$PATH" SEAMS_NO_DAEMON=1 "$SEAMS" state --json)"
  assert_eq "$(printf '%s' "$state" | yq -p json -r '.schema')" "seams.state.v1" "state schema"
  assert_eq "$(printf '%s' "$state" | yq -p json -r '.stage')" "master_plan" "state stage"
  assert_eq "$(printf '%s' "$state" | yq -p json -r 'has("phase") and has("next_action") and has("current_seam") and has("focus")')" "true" "state v1 keys"

  progress="$(cd "$repo" && PATH="$STUB_BIN:$PATH" SEAMS_NO_DAEMON=1 "$SEAMS" progress --json)"
  assert_eq "$(printf '%s' "$progress" | yq -p json -r '.schema')" "seams.progress.v1" "progress schema"
  assert_eq "$(printf '%s' "$progress" | yq -p json -r '.seams | length')" "0" "empty progress seams"
  assert_eq "$(printf '%s' "$progress" | yq -p json -r '.counts.shipped')" "0" "progress count is numeric"
  assert_eq "$(printf '%s' "$progress" | yq -p json -r 'has("next_seam")')" "true" "progress v1 next key"

  printf '# API seam\n\nImplement the JSON edge case.\n' | (cd "$repo" && SEAMS_NO_DAEMON=1 "$SEAMS" plan \
    --seam 1 --checklist CH-001 --slug api --tier 1 --title 'API "edge"') >/dev/null
  progress="$(cd "$repo" && SEAMS_NO_DAEMON=1 "$SEAMS" progress --json)"
  assert_eq "$(printf '%s' "$progress" | yq -p json -r '.seams | length')" "1" "progress seam row"
  assert_eq "$(printf '%s' "$progress" | yq -p json -r '.seams[0].title')" 'API "edge"' "progress JSON escaping"
  assert_eq "$(printf '%s' "$progress" | yq -p json -r '.seams[0] | (has("id") and has("state") and has("stage") and has("display_status") and has("plan") and has("report"))')" "true" "progress seam v1 keys"
}

scenario_opt_out_and_publish() {
  local repo calls
  repo="$TMP_ROOT/repo"
  : >"$CALLS"
  (cd "$repo" && PATH="$STUB_BIN:$PATH" SEAMS_NO_DAEMON=1 "$SEAMS" get issue >/dev/null 2>&1)
  sleep 0.1
  [[ ! -s "$CALLS" ]] || fail "SEAMS_NO_DAEMON still invoked seamsd" "$(cat "$CALLS")"

  (cd "$repo" && PATH="$STUB_BIN:$PATH" "$SEAMS" set daemon false >/dev/null 2>&1)
  (cd "$repo" && PATH="$STUB_BIN:$PATH" "$SEAMS" get issue >/dev/null 2>&1)
  sleep 0.1
  [[ ! -s "$CALLS" ]] || fail "daemon=false still invoked seamsd" "$(cat "$CALLS")"

  cp "$repo/.seams/seams.toml" "$repo/.seams/seams.toml.valid"
  printf 'broken = [\n' >>"$repo/.seams/seams.toml"
  (cd "$repo" && PATH="$STUB_BIN:$PATH" "$SEAMS" get issue >/dev/null 2>&1)
  sleep 0.1
  [[ ! -s "$CALLS" ]] || fail "malformed opt-out config failed open" "$(cat "$CALLS")"
  mv "$repo/.seams/seams.toml.valid" "$repo/.seams/seams.toml"

  (cd "$repo" && PATH="$STUB_BIN:$PATH" "$SEAMS" set daemon true >/dev/null 2>&1)
  wait_for_calls '<set>'
  : >"$CALLS"
  (cd "$repo" && PATH="$STUB_BIN:$PATH" "$SEAMS" get issue >/dev/null 2>&1)
  wait_for_calls '<publish>'
  calls="$(cat "$CALLS")"
  assert_contains "$calls" '<--project>' "publish carries checkout"
  assert_contains "$calls" "<$repo>" "publish checkout identity"
  assert_contains "$calls" '<--main-root>' "publish carries lane identity"
  assert_contains "$calls" '<--command>' "command event carries command"
  assert_contains "$calls" '<get>' "get command published"
}

scenario_run_autostart_and_registration() {
  local repo="$TMP_ROOT/repo" calls
  mkdir -p "$repo/.pi/agents"
  cat >"$repo/.pi/agents/coordinator.md" <<'PROMPT'
---
model: test/model
thinking: low
tools: read
---
You are the test coordinator.
PROMPT
  : >"$CALLS"
  (cd "$repo" && PATH="$STUB_BIN:$PATH" "$SEAMS" run >/dev/null 2>&1)
  wait_for_calls '<start>'
  wait_for_calls '"event":"session_start"'
  calls="$(cat "$CALLS")"
  assert_contains "$calls" 'CALL <start>' "run auto-starts the daemon"
  assert_contains "$calls" '"event":"session_start"' "run registers after start"
}

scenario_worktree_and_terminal() {
  local main="$TMP_ROOT/repo" wt="$TMP_ROOT/custom-worktree" calls
  git -C "$main" worktree add -q -b feat/daemon-test "$wt"
  mkdir -p "$wt/.seams/demo"
  printf '[seams]\nissue = "demo"\ndaemon = true\n' >"$wt/.seams/seams.toml"

  : >"$CALLS"
  (cd "$wt" && PATH="$STUB_BIN:$PATH" "$SEAMS" get issue >/dev/null 2>&1)
  wait_for_calls '<publish>'
  calls="$(cat "$CALLS")"
  assert_contains "$calls" "<$wt>" "worktree project_root"
  assert_contains "$calls" "<$main>" "worktree resolves main_root"

  : >"$CALLS"
  (cd "$wt" && PATH="$STUB_BIN:$PATH" "$SEAMS" set done TRUE >/dev/null 2>&1)
  wait_for_calls '<terminal>'
  calls="$(cat "$CALLS")"
  assert_contains "$calls" '"event":"session_done"' "done emits terminal milestone"
  [[ "$(grep -c '<publish>' <<<"$calls")" -eq 1 ]] || fail "done emitted a second ordinary command publish" "$calls"

  : >"$CALLS"
  (cd "$wt" && PATH="$STUB_BIN:$PATH" "$SEAMS" set done false >/dev/null 2>&1)
  wait_for_calls '"event":"session_start"'
  calls="$(cat "$CALLS")"
  assert_contains "$calls" '<state>' "done=false emits an ordered state reopen"
}

scenario_passthrough() {
  local repo="$TMP_ROOT/repo"
  : >"$CALLS"
  (cd "$repo" && PATH="$STUB_BIN:$PATH" "$SEAMS" daemon status >/dev/null 2>&1)
  wait_for_calls '<status>'
  grep -Fq 'CALL <status>' "$CALLS" || fail "seams daemon did not exec seamsd status" "$(cat "$CALLS")"
}

scenario_json_contracts
scenario_opt_out_and_publish
scenario_run_autostart_and_registration
scenario_worktree_and_terminal
scenario_passthrough
printf 'seams daemon scenarios: ok\n'
