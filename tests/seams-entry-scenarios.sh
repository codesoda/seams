#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Scenario coverage for the URL-first universal entry point (CH-006,
# CH-011–CH-014) and session hints (CH-015/CH-016). Each scenario uses its own
# temporary git repository; GitHub access is stubbed with a fake `gh` on PATH,
# and coordinator starts are either suppressed (SEAMS_NO_RUN=1) or captured
# with a fake `pi` on PATH.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq required" >&2; exit 1; }

export SEAMS_SKIP_PI_EXTENSION=1

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-entry-scenarios.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"   # canonical: intake prints physical paths
trap 'rm -rf "$TMP_ROOT"' EXIT

STUB_BIN="$TMP_ROOT/bin"
mkdir -p "$STUB_BIN"
ln -s "$SEAMS" "$STUB_BIN/seams"

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }
assert_file() { [[ -f "$1" ]] || fail "expected file: $1"; }

toml_get() { yq -p toml -oy -r ".seams.${2} // \"\"" "$1/.seams/seams.toml"; }

# `seams work`: supervise the coordinator across session rolls.
#
# Relaunch is driven by the sentinel the session-roll extension writes, never by
# exit status — a graceful roll and a human pressing Ctrl+D both exit 0. Three
# behaviours matter: relaunch while the sentinel appears, stop the moment it
# does not, and never spin.
test_work_session_roll_loop() {
  local repo stub runs sentinel out
  repo="$TMP_ROOT/work-loop"
  mkdir -p "$repo/.seams/W-1" "$repo/.pi/agents" "$repo/stub"
  git init -q "$repo"
  git -C "$repo" config user.email t@t.t
  git -C "$repo" config user.name t
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "W-1"
branch_prefix = "feat/w1-"
TOML
  printf -- '---\nmodel: stub\n---\nbody\n' >"$repo/.pi/agents/coordinator.md"
  runs="$repo/.runs"
  sentinel="$repo/.seams/.session-roll"
  stub="$repo/stub"

  # Fake pi: writes the roll sentinel for the first ROLL_UNTIL runs, then exits
  # clean, standing in for the extension's ctx.shutdown() path.
  cat >"$stub/pi" <<'PI'
#!/usr/bin/env bash
n=$(cat "$RUNS_FILE" 2>/dev/null || echo 0)
n=$((n + 1))
printf '%s\n' "$n" >"$RUNS_FILE"
if [[ "$n" -le "${ROLL_UNTIL:-0}" ]]; then
  printf '{"reason":"test"}\n' >"$SENTINEL_FILE"
fi
exit 0
PI
  chmod +x "$stub/pi"

  # Relaunches while the sentinel keeps appearing, stops the run after it does not.
  rm -f "$runs" "$sentinel"
  out="$( cd "$repo" && PATH="$stub:$PATH" RUNS_FILE="$runs" SENTINEL_FILE="$sentinel" ROLL_UNTIL=2 \
    bash "$SEAMS" work 2>&1 )" || fail "seams work should exit clean" "$out"
  assert_eq "$(cat "$runs")" 3 "two rolls produce three coordinator sessions"
  assert_contains "$out" "session roll 1/" "first roll is announced"
  [[ -f "$sentinel" ]] && fail "sentinel must be consumed, not left behind"

  # A human quitting (no sentinel) must never be relaunched.
  rm -f "$runs" "$sentinel"
  out="$( cd "$repo" && PATH="$stub:$PATH" RUNS_FILE="$runs" SENTINEL_FILE="$sentinel" ROLL_UNTIL=0 \
    bash "$SEAMS" work 2>&1 )" || fail "seams work should exit clean on quit" "$out"
  assert_eq "$(cat "$runs")" 1 "a quit runs exactly one session"

  # A sentinel left by a crashed run must not trigger a phantom relaunch.
  rm -f "$runs"
  printf '{"stale":true}\n' >"$sentinel"
  out="$( cd "$repo" && PATH="$stub:$PATH" RUNS_FILE="$runs" SENTINEL_FILE="$sentinel" ROLL_UNTIL=0 \
    bash "$SEAMS" work 2>&1 )" || fail "seams work should tolerate a stale sentinel" "$out"
  assert_eq "$(cat "$runs")" 1 "a stale sentinel is cleared, not obeyed"

  # A session that always rolls must be stopped by the cap, never spin.
  rm -f "$runs" "$sentinel"
  out="$( cd "$repo" && PATH="$stub:$PATH" RUNS_FILE="$runs" SENTINEL_FILE="$sentinel" ROLL_UNTIL=999 \
    SEAMS_MAX_ROLLS=4 bash "$SEAMS" work 2>&1 )" || fail "capped seams work should exit clean" "$out"
  assert_eq "$(cat "$runs")" 4 "the roll cap bounds the loop"
  assert_contains "$out" "session-roll limit reached (4)" "the cap explains itself"

  # Nested supervision is refused rather than stacking loops.
  out="$( cd "$repo" && SEAMS_NO_WORK_LOOP=1 bash "$SEAMS" work 2>&1 )" \
    && fail "nested seams work should be refused" "$out"
  assert_contains "$out" "already supervising" "nested refusal explains itself"

  echo "ok: seams work relaunches on the sentinel, stops on quit, and cannot spin"
}

make_repo() {
  local repo="$TMP_ROOT/$1"
  mkdir -p "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS entry test"
  git -C "$repo" config user.email "seams-entry@example.test"
  # Mirror `seams setup`: .seams/ is git-excluded in real checkouts, so ledger
  # appends and artifact prose never enter the tree verified evidence binds.
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
  printf '# fixture\n' >"$repo/README.md"
  git -C "$repo" add .
  git -C "$repo" commit -qm seed
  printf '%s' "$repo"
}

# Fake gh: intake payloads plus the commit-range API used by kickoff handoff
# preloading. Every call can be logged to prove non-handoff startup stays local.
write_gh_stub() {
  cat >"$STUB_BIN/gh" <<'GH'
#!/usr/bin/env bash
set -euo pipefail
[[ -n "${GH_STUB_LOG:-}" ]] && printf '%s\n' "$*" >>"$GH_STUB_LOG"
case "${1:-} ${2:-}" in
  "auth status") exit 0 ;;
  "issue view") printf '%s' "${GH_ISSUE_JSON:-{}}"; exit 0 ;;
  "pr view") printf '%s\n' "${GH_PR_HEAD:-}"; exit 0 ;;
  "repo view")
    [[ "${GH_HANDOFF_MODE:-resolved}" == error ]] && { printf 'gh: repository unavailable\n' >&2; exit 1; }
    printf '{"nameWithOwner":"acme/x"}\n'; exit 0 ;;
esac
[[ "${1:-}" == api ]] || exit 1
[[ "${GH_HANDOFF_MODE:-resolved}" == error ]] && { printf 'gh: API unavailable (HTTP 500)\n' >&2; exit 1; }
endpoint=""; for arg in "$@"; do case "$arg" in repos/*) endpoint="$arg" ;; esac; done
head="${GH_HANDOFF_HEAD:-dddddddddddddddddddddddddddddddddddddddd}"
base="${GH_HANDOFF_BASE:-eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee}"
case "$endpoint" in
  repos/*/commits/*/pulls)
    if [[ "${GH_HANDOFF_MODE:-resolved}" == none ]]; then printf '[[]]\n'
    else
      printf '[[{"number":1340,"html_url":"https://github.com/acme/x/pull/1340","state":"open","merged_at":null,"head":{"ref":"feature/handoff","sha":"%s","repo":{"full_name":"acme/fork"}},"base":{"ref":"main","sha":"%s","repo":{"full_name":"acme/x"}}}]]\n' "$head" "$base"
    fi
    ;;
  repos/*/compare/*)
    range="${endpoint##*/compare/}"; to="${range#*...}"
    if [[ "$to" == "$head" ]]; then printf '{"status":"ahead"}\n'
    elif [[ "$to" == "$base" ]]; then printf '{"status":"behind"}\n'
    else printf '{"status":"diverged"}\n'; fi
    ;;
  *) exit 1 ;;
esac
GH
  chmod +x "$STUB_BIN/gh"
}

# Fake pi: records its full argv (one arg per line) and exits.
write_pi_stub() {
  cat >"$STUB_BIN/pi" <<'PI'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then exit 0; fi
printf '%s\n---ARG---\n' "$@" > "${PI_ARGS_OUT:?}"
exit 0
PI
  chmod +x "$STUB_BIN/pi"
}

seams() { PATH="$STUB_BIN:$PATH" "$SEAMS" "$@"; }

make_coordinator_repo() {
  local name="$1" repo
  repo="$TMP_ROOT/$name"
  mkdir -p "$repo/docs/plans" "$repo/.seams/$name" "$repo/.pi/agents"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS kickoff test"
  git -C "$repo" config user.email "seams-kickoff@example.test"
  # Mirror `seams setup`: .seams/ is git-excluded in real checkouts.
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
  cat >"$repo/docs/plans/master.md" <<MASTER
---
artifact: master_plan
issue: $name
title: "Kickoff $name"
created_by: master_planner
---
# Master plan

- [ ] CH-001 kickoff
MASTER
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
plan = "docs/plans/master.md"
[tools]
required = ["seams"]
TOML
  printf -- '---\nmodel: stub\n---\n# Coordinator test prompt\n' >"$repo/.pi/agents/coordinator.md"
  git -C "$repo" add .
  git -C "$repo" commit -qm seed
  printf '%s' "$repo"
}

entry_record() {
  local repo="$1" artifact="$2"; shift 2
  (cd "$repo" && SEAMS_PR_VERIFY=off "$SEAMS" record "$artifact" "$@" >/dev/null)
}

advance_base_to_handoff() {
  local repo="$1" sha
  entry_record "$repo" docs/plans/master.md --outcome approved --source agent-session:reviewer
  entry_record "$repo" docs/plans/master.md --outcome approved --source discuss-session:human
  entry_record "$repo" docs/plans/master.md --outcome committing --source agent-session:github
  git -C "$repo" add -A; git -C "$repo" commit -qm 'base plan commit' --allow-empty
  sha="$(git -C "$repo" rev-parse HEAD)"
  entry_record "$repo" docs/plans/master.md --outcome committed --source "commit:$sha"
}

advance_seam_to_handoff() {
  local repo="$1" name="$(basename "$1")" rel sha
  advance_base_to_handoff "$repo"
  entry_record "$repo" docs/plans/master.md --outcome complete --source pr:1
  rel=".seams/$name/0001-CH-001-kickoff-plan.md"
  cat >"$repo/$rel" <<PLAN
---
artifact: seam_plan
issue: $name
seam_id: "0001"
title: "Kickoff seam"
tier: 1
checklist_ids: ["CH-001"]
seam_kind: plan_only
requires_human_approval: false
created_by: seam_planner
---
# Plan-only kickoff seam
PLAN
  entry_record "$repo" "$rel" --outcome approved --source agent-session:reviewer
  entry_record "$repo" "$rel" --outcome verified --source agent-session:planner
  entry_record "$repo" "$rel" --outcome committing --source agent-session:github
  git -C "$repo" add -A; git -C "$repo" commit -qm 'kickoff seam commit' --allow-empty
  sha="$(git -C "$repo" rev-parse HEAD)"
  entry_record "$repo" "$rel" --outcome committed --source "commit:$sha"
}

# ── CH-006: plain text routes to a spike session ─────────────────────────────
test_spike_intake() {
  local repo out today plan_rel
  repo="$(make_repo spike-intake)"
  today="$(date +%Y-%m-%d)"
  plan_rel="docs/plans/$today-memory-leak-in-flusher.md"

  # Decline first: zero side effects.
  out="$( (cd "$repo" && printf 'n\n' | SEAMS_NO_RUN=1 seams "memory leak in flusher") 2>&1 )" || fail "declined spike intake must exit 0" "$out"
  [[ -e "$repo/.seams" ]] && fail "declined intake created .seams/" "$out"
  [[ -e "$repo/$plan_rel" ]] && fail "declined intake created plan stub" "$out"

  # Accept with a hint.
  out="$( (cd "$repo" && printf 'y\nFocus on the WAL path first\n' | SEAMS_NO_RUN=1 seams "memory leak in flusher") 2>&1 )" \
    || fail "spike intake failed" "$out"
  assert_contains "$out" "Question:  memory leak in flusher" "confirmation screen shows the question"
  assert_eq "$(toml_get "$repo" issue)" "memory-leak-in-flusher" "spike slug derived from question"
  assert_eq "$(toml_get "$repo" workflow)" "spike-first" "spike marker set"
  assert_eq "$(toml_get "$repo" plan)" "$plan_rel" "draft plan stub recorded"
  assert_eq "$(yq -p toml -oy -r '.seams.hints[0]' "$repo/.seams/seams.toml")" "Focus on the WAL path first" "intake hint persisted"
  assert_file "$repo/$plan_rel"
  grep -q 'CH-001 — Spike: memory leak in flusher' "$repo/$plan_rel" || fail "plan stub carries CH-001 spike item"
  grep -q 'never its goal' "$repo/$plan_rel" || fail "plan stub names the no-plan exit as legitimate"
  assert_file "$repo/.pi/agents/coordinator.md"
  (cd "$repo" && "$SEAMS" state --expect plan_draft >/dev/null 2>&1) || fail "spike session boots into plan_draft"

  # Re-entry with text while a session exists is refused with guidance.
  out="$( (cd "$repo" && printf 'y\n' | SEAMS_NO_RUN=1 seams "another question") 2>&1 || true )"
  assert_contains "$out" "already hosts SEAMS session" "second intake in same checkout refused"
}

# ── CH-011: no-arg with no config prints first-use guidance (non-tty) ────────
test_first_use_guidance() {
  local repo out
  repo="$(make_repo first-use)"
  out="$( (cd "$repo" && seams </dev/null) 2>&1 )" || fail "no-arg no-config must exit 0" "$out"
  assert_contains "$out" "seams <github issue/PR url>" "guidance names URL entry"
  assert_contains "$out" "escape hatch for scripts/CI" "guidance demotes setup"
  [[ -e "$repo/.seams" ]] && fail "no-arg no-config created state" "$out"
  return 0
}

# ── CH-012: GitHub issue intake ───────────────────────────────────────────────
test_issue_intake() {
  local repo out wt
  repo="$(make_repo issue-intake)"
  write_gh_stub
  export GH_ISSUE_JSON='{"title":"Flusher drops writes","labels":[{"name":"needs-decision"}],"comments":[{"body":"blocked on unresolved product decision from PM"}]}'

  out="$( (cd "$repo" && printf 'y\n\n' | SEAMS_NO_RUN=1 seams https://github.com/acme/x/issues/605) 2>&1 )" \
    || fail "issue intake failed" "$out"
  assert_contains "$out" "GH-605 — Flusher drops writes" "confirmation screen shows fetched title"
  assert_contains "$out" "spike [recommended — unresolved decision detected]" "blocker recommends spike"
  assert_contains "$out" "label 'needs-decision' looks unresolved" "blocker signal surfaced before provisioning"
  wt="$repo/.worktrees/gh-605"
  [[ -d "$wt" ]] || fail "worktree not created" "$out"
  assert_eq "$(git -C "$wt" branch --show-current)" "feat/gh605" "derived branch"
  assert_eq "$(toml_get "$wt" issue)" "GH-605" "issue key seeded"
  assert_eq "$(toml_get "$wt" branch_prefix)" "feat/gh605-" "branch prefix seeded"
  assert_eq "$(toml_get "$wt" workflow)" "spike-first" "blocker routes session to spike-first"
  assert_file "$wt/.pi/agents/coordinator.md"
  assert_contains "$out" "session ready at $wt" "handoff names the created path"

  # Resume-first: same URL again offers the existing session, creates nothing.
  out="$( (cd "$repo" && printf 'y\n' | SEAMS_NO_RUN=1 seams https://github.com/acme/x/issues/605) 2>&1 )" \
    || fail "issue re-intake failed" "$out"
  assert_contains "$out" "Found existing session for GH-605 at $wt" "resume offered before new session"
  assert_contains "$out" "session ready at $wt" "resume hands off to existing session"

  # Declining intake before provisioning leaves zero side effects.
  export GH_ISSUE_JSON='{"title":"Small fix","labels":[],"comments":[]}'
  out="$( (cd "$repo" && printf 'n\n' | SEAMS_NO_RUN=1 seams https://github.com/acme/x/issues/606) 2>&1 )" || fail "declined issue intake must exit 0" "$out"
  assert_contains "$out" "cancelled — nothing created" "decline exits cleanly"
  [[ -d "$repo/.worktrees/gh-606" ]] && fail "declined intake created a worktree" "$out"
  assert_not_contains "$out" "spike [recommended" "no blocker signal without labels/comments"
  unset GH_ISSUE_JSON
}

# ── CH-013: GitHub PR continuation (four branches) ────────────────────────────
test_pr_intake() {
  local repo out wt
  write_gh_stub

  # Branch 1: worktree WITH .seams and master_plan set → resume immediately.
  repo="$(make_repo pr-resume)"
  export GH_PR_HEAD="feat/gh123"
  git -C "$repo" worktree add -q -b feat/gh123 "$repo/.worktrees/gh-123" >/dev/null 2>&1
  wt="$repo/.worktrees/gh-123"
  mkdir -p "$wt/.seams"
  printf '[seams]\nissue = "GH-123"\nbranch_prefix = "feat/gh123-"\nplan = "docs/plans/x.md"\n' >"$wt/.seams/seams.toml"
  out="$( (cd "$repo" && SEAMS_NO_RUN=1 seams https://github.com/acme/x/pull/123 </dev/null) 2>&1 )" \
    || fail "pr resume failed" "$out"
  assert_contains "$out" "recorded plan — resuming at $wt" "PR with plan resumes immediately"
  assert_contains "$out" "session ready at $wt" "PR resume handoff"

  # Branch 2: worktree WITH .seams but no plan → prompt to continue setup.
  repo="$(make_repo pr-no-plan)"
  export GH_PR_HEAD="feat/gh124"
  git -C "$repo" worktree add -q -b feat/gh124 "$repo/.worktrees/gh-124" >/dev/null 2>&1
  wt="$repo/.worktrees/gh-124"
  mkdir -p "$wt/.seams"
  printf '[seams]\nissue = "GH-124"\nbranch_prefix = "feat/gh124-"\n' >"$wt/.seams/seams.toml"
  out="$( (cd "$repo" && printf 'y\n' | SEAMS_NO_RUN=1 seams https://github.com/acme/x/pull/124) 2>&1 )" \
    || fail "pr continue-setup failed" "$out"
  assert_contains "$out" "no master plan yet — continue setup?" "no-plan branch prompts"
  assert_file "$wt/.pi/agents/coordinator.md"

  # Branch 3: worktree WITHOUT .seams → adoption prompt.
  repo="$(make_repo pr-adopt)"
  export GH_PR_HEAD="feat/gh125"
  git -C "$repo" worktree add -q -b feat/gh125 "$repo/.worktrees/gh-125" >/dev/null 2>&1
  wt="$repo/.worktrees/gh-125"
  out="$( (cd "$repo" && printf 'y\n\n' | SEAMS_NO_RUN=1 seams https://github.com/acme/x/pull/125) 2>&1 )" \
    || fail "pr adoption failed" "$out"
  assert_contains "$out" "adopt this PR into SEAMS?" "adoption branch prompts"
  assert_eq "$(toml_get "$wt" issue)" "GH-125" "adoption seeds issue key"
  assert_file "$wt/.pi/agents/coordinator.md"

  # Branch 4: PR branch not found locally → offer worktree for discovery.
  repo="$(make_repo pr-discover)"
  export GH_PR_HEAD="feat/gh126"
  git -C "$repo" branch feat/gh126 >/dev/null 2>&1   # exists as a ref, checked out nowhere
  out="$( (cd "$repo" && printf 'y\n' | SEAMS_NO_RUN=1 seams https://github.com/acme/x/pull/126) 2>&1 )" \
    || fail "pr discovery failed" "$out"
  assert_contains "$out" "not found locally — create a worktree for read-only discovery?" "discovery branch prompts"
  wt="$repo/.worktrees/gh-126"
  [[ -d "$wt" ]] || fail "discovery worktree not created" "$out"
  assert_eq "$(toml_get "$wt" issue)" "GH-126" "discovery seeds issue key"
  assert_eq "$(toml_get "$wt" workflow)" "spike-first" "discovery session is spike-first"
  unset GH_PR_HEAD
}

# ── CH-014: unknown URL falls through to the catch-all intake ─────────────────
test_catchall_intake() {
  local repo out slug
  repo="$(make_repo catchall)"
  slug="linear-app-acme-issue-abc-1"
  out="$( (cd "$repo" && printf 'y\n\n' | SEAMS_NO_RUN=1 seams https://linear.app/acme/issue/ABC-1) 2>&1 )" \
    || fail "catch-all intake failed" "$out"
  assert_contains "$out" "unrecognised URL type — routing to the general intake" "catch-all routing announced"
  assert_eq "$(toml_get "$repo" issue)" "$slug" "catch-all slug derived from URL"
  assert_file "$repo/.seams/$slug/intake-note.md"
  grep -q 'https://linear.app/acme/issue/ABC-1' "$repo/.seams/$slug/intake-note.md" || fail "intake note records the URL"
  assert_contains "$out" "Session created at $repo — run 'seams' to continue." "specific handoff message names the path"
}

# ── CH-015: hints round-trip into the coordinator bootstrap ───────────────────
test_hint_injection() {
  local repo out args
  repo="$(make_repo hint-injection)"
  write_pi_stub
  # Provision a session via spike intake (no hint at the screen).
  (cd "$repo" && printf 'y\n\n' | SEAMS_NO_RUN=1 seams "does the cache stampede") >/dev/null 2>&1 \
    || fail "spike intake for hint test failed"

  # Empty hints: no tag, no log line.
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-empty.txt"
  out="$( (cd "$repo" && seams run </dev/null) 2>&1 )" || fail "seams run with pi stub failed" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_not_contains "$args" "<user-message>" "no hint tag when hints absent"
  assert_not_contains "$out" "injecting" "no injection log line when hints absent"

  # Round-trip: add two hints, bootstrap carries both tags in order.
  (cd "$repo" && "$SEAMS" hint "Focus on TeamDetail surface first") >/dev/null 2>&1
  (cd "$repo" && "$SEAMS" hint "Schema from GH-582 is the relevant prior work") >/dev/null 2>&1
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-hints.txt"
  out="$( (cd "$repo" && seams run </dev/null) 2>&1 )" || fail "seams run with hints failed" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_contains "$out" "[seams] injecting 2 user hint(s)" "injection log line"
  assert_contains "$args" "In addition to your instructions, the user has also said:" "hint preamble present"
  assert_contains "$args" "<user-message>Focus on TeamDetail surface first</user-message>" "first hint tag"
  assert_contains "$args" "<user-message>Schema from GH-582 is the relevant prior work</user-message>" "second hint tag"
  # Append order: later hints appear lower (take precedence).
  local first second
  first="$(grep -n 'TeamDetail surface first' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  second="$(grep -n 'GH-582' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  [[ "$first" -lt "$second" ]] || fail "hints must inject in append order"
  unset PI_ARGS_OUT
}

# Coordinator kickoff preloads one volatile handoff packet only when the initial
# durable stage is handoff. A failed resolver still injects its guard and never
# aborts the Pi launch; all other stages remain offline.
test_handoff_kickoff_injection() {
  local repo out args log commit state_line progress_line tools_line handoff_line
  write_gh_stub; write_pi_stub

  repo="$(make_coordinator_repo kickoff-local)"; log="$TMP_ROOT/kickoff-local-gh.log"; : >"$log"
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-local.txt"
  out="$(cd "$repo" && GH_STUB_LOG="$log" seams run </dev/null 2>&1)" \
    || fail "non-handoff coordinator kickoff failed" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_contains "$args" '$ seams state' "state is preloaded"
  assert_contains "$args" '$ seams progress' "progress is preloaded"
  assert_eq "$(grep -cF '$ seams tools' "$PI_ARGS_OUT")" 1 "non-handoff kickoff injects tools exactly once"
  assert_contains "$args" "seams: available $STUB_BIN/seams" "baseline SEAMS capability is preloaded"
  assert_not_contains "$args" '$ seams handoff' "non-handoff kickoff has no live packet"
  state_line="$(grep -nF '$ seams state' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  progress_line="$(grep -nF '$ seams progress' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  tools_line="$(grep -nF '$ seams tools' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  [[ "$state_line" -lt "$progress_line" && "$progress_line" -lt "$tools_line" ]] \
    || fail "non-handoff kickoff order must be state, progress, tools" "$args"
  assert_eq "$(wc -l <"$log" | tr -d ' ')" 0 "non-handoff kickoff makes no GitHub call"

  # A session_start hook mutation is captured in the packet generated after it.
  cat >"$repo/.seams/hooks.toml" <<'TOML'
[[hook]]
event = "session_start"
run = ["seams tool add hook-helper"]
TOML
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-hook-tool.txt"
  out="$(cd "$repo" && GH_STUB_LOG="$log" seams run </dev/null 2>&1)" \
    || fail "hook tool coordinator kickoff failed" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_contains "$args" 'hook-helper: unavailable' "session_start tool addition reaches snapshot"
  assert_eq "$(grep -cF '$ seams tools' "$PI_ARGS_OUT")" 1 "hook kickoff still injects one tools packet"

  # A fail-hard session hook aborts startup but still removes its temporary
  # literal-seams launcher.
  local hook_tmp="$TMP_ROOT/session-hook-tmp"; mkdir -p "$hook_tmp"
  cat >"$repo/.seams/hooks.toml" <<'TOML'
[[hook]]
event = "session_start"
run = ["false"]
on_fail = "fail"
TOML
  if (cd "$repo" && TMPDIR="$hook_tmp" seams run </dev/null >/dev/null 2>&1); then
    fail "fail-hard session hook should abort coordinator startup"
  fi
  [[ -z "$(find "$hook_tmp" -maxdepth 1 -type d -name 'seams-session-bin.*' -print -quit)" ]] \
    || fail "failed session hook leaked a temporary seams launcher"

  # Regression: durable master_plan_human_review routes entirely from state plus
  # the declared discuss capability, without a handoff or improvised git/tool
  # orientation probe in the coordinator kickoff.
  repo="$(make_coordinator_repo kickoff-master-human-review)"
  entry_record "$repo" docs/plans/master.md --outcome approved --source agent-session:reviewer
  yq -p toml -o toml -i '.tools.optional = ["discuss"]' "$repo/.seams/seams.toml"
  log="$TMP_ROOT/kickoff-master-human-review-gh.log"; : >"$log"
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-master-human-review.txt"
  out="$(cd "$repo" && GH_STUB_LOG="$log" seams run </dev/null 2>&1)" \
    || fail "master-plan human-review kickoff failed" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_contains "$args" 'stage:        master_plan_human_review' "durable human-review stage is preloaded"
  assert_contains "$args" 'discuss: ' "declared discuss capability is preloaded"
  assert_not_contains "$args" '$ seams handoff' "human-review startup has no handoff packet"
  assert_not_contains "$args" 'command -v discuss' "human-review kickoff has no discuss re-probe"
  assert_not_contains "$args" 'git status --short' "human-review kickoff has no generic status probe"
  assert_not_contains "$args" 'git log --oneline' "human-review kickoff has no generic log probe"
  assert_eq "$(wc -l <"$log" | tr -d ' ')" 0 "human-review startup makes no GitHub call"

  repo="$(make_coordinator_repo kickoff-base)"; advance_base_to_handoff "$repo"
  commit="$(git -C "$repo" rev-parse HEAD)"; log="$TMP_ROOT/kickoff-base-gh.log"; : >"$log"
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-base.txt"
  out="$(cd "$repo" && GH_STUB_LOG="$log" GH_HANDOFF_MODE=resolved seams run </dev/null 2>&1)" \
    || fail "base handoff kickoff failed" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_eq "$(grep -cF '$ seams handoff' "$PI_ARGS_OUT")" 1 "base kickoff injects handoff exactly once"
  assert_contains "$args" "routing_status: record_ready" "base packet is record-ready"
  assert_contains "$args" "recorded_commit: $commit" "base packet carries full ledger commit"
  assert_contains "$args" "pr: #1340 https://github.com/acme/x/pull/1340" "base packet carries proven PR"
  state_line="$(grep -nF '$ seams state' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  progress_line="$(grep -nF '$ seams progress' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  tools_line="$(grep -nF '$ seams tools' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  handoff_line="$(grep -nF '$ seams handoff' "$PI_ARGS_OUT" | head -1 | cut -d: -f1)"
  [[ "$state_line" -lt "$progress_line" && "$progress_line" -lt "$tools_line" && "$tools_line" -lt "$handoff_line" ]] \
    || fail "kickoff order must be state, progress, tools, handoff" "$args"
  assert_contains "$(cat "$log")" "repos/acme/x/commits/$commit/pulls" "base kickoff uses commit resolver"

  repo="$(make_coordinator_repo kickoff-seam)"; advance_seam_to_handoff "$repo"
  commit="$(git -C "$repo" rev-parse HEAD)"
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-seam.txt"
  out="$(cd "$repo" && GH_HANDOFF_MODE=resolved seams run </dev/null 2>&1)" \
    || fail "seam handoff kickoff failed" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_eq "$(grep -cF '$ seams handoff' "$PI_ARGS_OUT")" 1 "seam kickoff injects handoff exactly once"
  assert_contains "$args" "routing_status: watch_ready" "seam packet is watch-ready"
  assert_contains "$args" "recorded_commit: $commit" "seam packet carries full ledger commit"
  assert_contains "$args" "pr: #1340 https://github.com/acme/x/pull/1340" "seam packet carries proven PR"

  # Resolver/API failure exits 1 internally, but the same coordinator startup
  # continues and receives the mandatory fail-closed guard.
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-error.txt"
  out="$(cd "$repo" && GH_HANDOFF_MODE=error seams run </dev/null 2>&1)" \
    || fail "unresolved handoff must not abort coordinator startup" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_eq "$(grep -cF '$ seams handoff' "$PI_ARGS_OUT")" 1 "unresolved packet injected exactly once"
  assert_contains "$args" "routing_status: resolution_unavailable" "API failure route is injected"
  assert_contains "$args" "guard: Do not watch or record any PR; repair or disambiguate first." "unresolved guard reaches coordinator"

  # Nonzero tools packets remain visible and never abort the Pi launch.
  repo="$(make_coordinator_repo kickoff-tools-missing)"
  yq -p toml -o toml -i '.tools.required += ["missing-required-helper"]' "$repo/.seams/seams.toml"
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-tools-missing.txt"
  out="$(cd "$repo" && seams run </dev/null 2>&1)" \
    || fail "missing required tool must not abort coordinator startup" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_contains "$args" 'Missing required: missing-required-helper' "exit-1 tools packet reaches coordinator"
  assert_eq "$(grep -cF '$ seams tools' "$PI_ARGS_OUT")" 1 "missing-required packet injected exactly once"

  repo="$(make_coordinator_repo kickoff-tools-invalid)"
  yq -p toml -o toml -i '.tools.optional = ["bad;name"]' "$repo/.seams/seams.toml"
  export PI_ARGS_OUT="$TMP_ROOT/pi-args-kickoff-tools-invalid.txt"
  out="$(cd "$repo" && seams run </dev/null 2>&1)" \
    || fail "invalid tools config must not abort coordinator startup" "$out"
  args="$(cat "$PI_ARGS_OUT")"
  assert_contains "$args" '# SEAMS Tools' "invalid tools packet heading reaches coordinator"
  assert_contains "$args" 'ERROR: invalid tool name' "exit-2 tools packet reaches coordinator"
  unset PI_ARGS_OUT

  echo "ok: coordinator preloads tools before the separate focused handoff packet"
}

# ── CH-016: interactive hint manager (add / remove / cancel) ──────────────────
test_hint_manager() {
  local repo out before
  repo="$(make_repo hint-manager)"
  mkdir -p "$repo/.seams"
  printf '[seams]\nissue = "hint-manager"\n' >"$repo/.seams/seams.toml"

  # Add via manager: 'a', text, enter to apply.
  (cd "$repo" && printf 'a\nCheck the retry path\n\n' | "$SEAMS" hint) >/dev/null 2>&1 || fail "manager add failed"
  assert_eq "$(yq -p toml -oy -r '.seams.hints[0]' "$repo/.seams/seams.toml")" "Check the retry path" "manager add persists"

  (cd "$repo" && "$SEAMS" hint "Second hint") >/dev/null 2>&1

  # Cancel: toggle a mark then quit — file must be byte-identical.
  before="$(cat "$repo/.seams/seams.toml")"
  (cd "$repo" && printf '1\nq\n' | "$SEAMS" hint) >/dev/null 2>&1 || fail "manager cancel failed"
  assert_eq "$(cat "$repo/.seams/seams.toml")" "$before" "cancel leaves seams.toml byte-identical"

  # Remove: mark #1, apply — only the second hint survives.
  (cd "$repo" && printf '1\n\n' | "$SEAMS" hint) >/dev/null 2>&1 || fail "manager remove failed"
  assert_eq "$(yq -p toml -oy -r '.seams.hints | length' "$repo/.seams/seams.toml")" "1" "one hint left after removal"
  assert_eq "$(yq -p toml -oy -r '.seams.hints[0]' "$repo/.seams/seams.toml")" "Second hint" "unmarked hint survives in order"
}

# Bake prunes SEAMS-owned baked agents that a newer build no longer ships,
# without touching project-added agents.
test_prune_orphaned_baked_agents() {
  local home repo
  home="$TMP_ROOT/prune-home"; repo="$(make_repo prune-repo)"
  mkdir -p "$home/build/pi/agents" "$repo/.seams/config"
  printf -- '---\ndescription: A\n---\n# Agent A\n' >"$home/build/pi/agents/alpha.md"
  printf -- '---\ndescription: B\n---\n# Agent B\n' >"$home/build/pi/agents/beta.md"

  # Bake #1 — both baked, manifest records ownership of both.
  (cd "$repo" && SEAMS_HOME="$home" "$SEAMS" --no-log build) >/dev/null 2>&1 || fail "bake #1 failed"
  assert_file "$repo/.pi/agents/alpha.md"; assert_file "$repo/.pi/agents/beta.md"
  assert_contains "$(cat "$repo/.pi/agents/.seams-owned")" "beta.md" "manifest records baked agents"

  # A newer build drops beta; the project adds its own agent.
  rm "$home/build/pi/agents/beta.md"
  printf -- '---\ndescription: custom\n---\n# Project Agent\n' >"$repo/.pi/agents/custom.md"

  # Bake #2 — beta (orphaned SEAMS agent) is pruned; alpha + custom survive.
  (cd "$repo" && SEAMS_HOME="$home" "$SEAMS" --no-log build) >/dev/null 2>&1 || fail "bake #2 failed"
  [[ ! -e "$repo/.pi/agents/beta.md" ]] || fail "orphaned SEAMS agent beta.md was not pruned"
  assert_file "$repo/.pi/agents/alpha.md"
  assert_file "$repo/.pi/agents/custom.md"   # project-added agent must survive
  assert_not_contains "$(cat "$repo/.pi/agents/.seams-owned")" "beta.md" "manifest drops the pruned agent"
}

# ── commands.jsonl carries measurement fields: exit, duration_ms, version ───
# Issue #7: the usage log recorded invocation but not outcome, duration, or
# provenance, and the agent column was blank unless --agent was remembered.
test_command_log_measurement() {
  local repo log row
  repo="$(make_repo cmd-log)"
  (cd "$repo" && printf 'GH-9\n\n' | seams setup --no-worktree) >/dev/null 2>&1 || fail "setup for cmd-log failed"
  log="$repo/.seams/commands.jsonl"
  : >"$log"   # measure only the calls below

  (cd "$repo" && seams --agent coordinator get issue) >/dev/null 2>&1 || fail "seams get failed"
  (cd "$repo" && SEAMS_AGENT=seam-verifier seams get issue) >/dev/null 2>&1 || fail "seams get (env agent) failed"
  (cd "$repo" && seams get) >/dev/null 2>&1 && fail "seams get with no key must fail"

  [[ "$(grep -c . "$log")" == 3 ]] || fail "expected 3 usage rows, got $(grep -c . "$log")" "$(cat "$log")"

  row="$(sed -n 1p "$log")"
  assert_eq "$(yq -p json -oy -r '.agent' <<<"$row")" "coordinator" "--agent tags the row"
  assert_eq "$(yq -p json -oy -r '.exit' <<<"$row")" "0" "success records exit 0"
  [[ "$(yq -p json -oy -r '.duration_ms' <<<"$row")" =~ ^[0-9]+$ ]] || fail "duration_ms must be a number" "$row"
  assert_contains "$(yq -p json -oy -r '.version' <<<"$row")" "$(cat "$ROOT/VERSION")" "row carries version provenance"

  row="$(sed -n 2p "$log")"
  assert_eq "$(yq -p json -oy -r '.agent' <<<"$row")" "seam-verifier" "SEAMS_AGENT env fallback tags the row"

  row="$(sed -n 3p "$log")"
  assert_eq "$(yq -p json -oy -r '.exit' <<<"$row")" "1" "failure records its exit code"
  assert_eq "$(yq -p json -oy -r '.cmd' <<<"$row")" "get" "failed row still carries the command"
}

# ── Setup hook runs in strict mode: mid-script failures fail setup ──────────
# Regression for the gh-1047 warmup false success: a hook whose internal step
# fails but which still prints a final "done" line must fail `seams setup`.
test_setup_hook_strict_mode() {
  local repo out cfg

  # Failing mid-script command (no set -e in the hook itself) must fail setup.
  repo="$(make_repo hook-strict-fail)"
  cfg="$repo/docs/seams_config"; mkdir -p "$cfg"
  cat >"$cfg/setup-hook.sh" <<'HOOK'
echo "== warmup start =="
false   # simulated failing provisioning step (e.g. disk-full build)
echo "== warmup done =="
HOOK
  out="$( (cd "$repo" && printf 'GH-1\n\n' | seams setup --config docs/seams_config --no-worktree) 2>&1 || true )"
  assert_contains "$out" "project setup hook failed" "failing hook step fails setup"
  assert_not_contains "$out" "warmup done" "hook aborts at the failing step"
  if (cd "$repo" && printf 'GH-1\n\n' | seams setup --config docs/seams_config --no-worktree) >/dev/null 2>&1; then
    fail "setup with a failing hook must exit non-zero"
  fi

  # Failing tail of a pipeline must also fail setup (pipefail).
  repo="$(make_repo hook-strict-pipefail)"
  cfg="$repo/docs/seams_config"; mkdir -p "$cfg"
  printf 'true | false\necho "== warmup done =="\n' >"$cfg/setup-hook.sh"
  if (cd "$repo" && printf 'GH-2\n\n' | seams setup --config docs/seams_config --no-worktree) >/dev/null 2>&1; then
    fail "setup with a failing pipeline in the hook must exit non-zero"
  fi

  # Control: a healthy hook still completes setup.
  repo="$(make_repo hook-strict-ok)"
  cfg="$repo/docs/seams_config"; mkdir -p "$cfg"
  printf 'echo "== warmup done =="\n' >"$cfg/setup-hook.sh"
  out="$( (cd "$repo" && printf 'GH-3\n\n' | seams setup --config docs/seams_config --no-worktree) 2>&1 )" \
    || fail "healthy hook must not fail setup" "$out"
  assert_contains "$out" "project setup hook complete" "healthy hook completes"
}

# ── Routing registry delivery: _routing.toml links like prose config ────────
# Phase 2 of gh-11: the template default lands in .seams/config, and a
# project override in docs/seams_config wins (same flow as *.md partials).
test_routing_config_linking() {
  local repo cfg

  # Template default is linked when no project override exists.
  repo="$(make_repo routing-toml-default)"
  (cd "$repo" && printf 'GH-1\n\n' | seams setup --no-worktree) >/dev/null 2>&1 \
    || fail "setup must succeed for routing default scenario"
  [[ -L "$repo/.seams/config/_routing.toml" ]] || fail "_routing.toml not linked from template"
  grep -q 'enabled = "off"' "$repo/.seams/config/_routing.toml" \
    || fail "template _routing.toml must ship disabled"

  # Project override wins over the template default.
  repo="$(make_repo routing-toml-override)"
  cfg="$repo/docs/seams_config"; mkdir -p "$cfg"
  sed 's/enabled = "off"/enabled = "shadow"/' "$ROOT/template/config/_routing.toml" >"$cfg/_routing.toml"
  (cd "$repo" && printf 'GH-2\n\n' | seams setup --config docs/seams_config --no-worktree) >/dev/null 2>&1 \
    || fail "setup must succeed for routing override scenario"
  grep -q 'enabled = "shadow"' "$repo/.seams/config/_routing.toml" \
    || fail "project _routing.toml override must win over the template default"

  # Project-only toml with no template counterpart is linked too.
  repo="$(make_repo routing-toml-project-only)"
  cfg="$repo/docs/seams_config"; mkdir -p "$cfg"
  printf 'answer = 42\n' >"$cfg/_extra.toml"
  (cd "$repo" && printf 'GH-3\n\n' | seams setup --config docs/seams_config --no-worktree) >/dev/null 2>&1 \
    || fail "setup must succeed for project-only toml scenario"
  grep -q 'answer = 42' "$repo/.seams/config/_extra.toml" \
    || fail "project-only toml must be linked into .seams/config"
}

test_spike_intake
test_first_use_guidance
test_issue_intake
test_pr_intake
test_catchall_intake
test_hint_injection
test_handoff_kickoff_injection
test_hint_manager
test_prune_orphaned_baked_agents
test_setup_hook_strict_mode
test_routing_config_linking
test_command_log_measurement
test_work_session_roll_loop

echo "seams-entry-scenarios: OK"
