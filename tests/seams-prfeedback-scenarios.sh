#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic scenario coverage for `seams pr-feedback` (#66): read-only capture
# of GitHub PR feedback into append-only external_feedback ledger records,
# separate feedback_triage classification records, and the state-packet
# consumption surface. Uses the same hermetic gh API stub pattern as
# tests/seams-record-scenarios.sh, extended with the feedback collection
# endpoints (reviews, review comments, issue comments, check runs, GraphQL
# review threads).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-prfeedback-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

# Lifecycle records in these scenarios use fake PRs; the capture command's own
# GitHub resolution runs against the stub with verification semantics intact.
export SEAMS_PR_VERIFY=off

GH_STUB_BIN="$TMP_ROOT/gh-stub"
mkdir -p "$GH_STUB_BIN"
cat >"$GH_STUB_BIN/gh" <<'GH'
#!/usr/bin/env bash
set -euo pipefail
[[ -n "${GH_STUB_LOG:-}" ]] && printf '%s\n' "$*" >>"$GH_STUB_LOG"

if [[ "${1:-} ${2:-}" == "repo view" ]]; then
  [[ "${GH_REPO_FAIL:-}" == 1 ]] && { printf 'gh: repository lookup failed\n' >&2; exit 1; }
  printf '%s\n' "${GH_REPO_JSON:-{\"nameWithOwner\":\"acme/x\"}}"
  exit 0
fi

[[ "${1:-}" == api ]] || exit 1
[[ "${GH_STUB_FAIL:-}" == 1 ]] && { printf 'gh: API failure (HTTP 500)\n' >&2; exit 1; }

if [[ "${2:-}" == graphql ]]; then
  [[ "${GH_GRAPHQL_FAIL:-}" == 1 ]] && { printf 'gh: graphql failure\n' >&2; exit 1; }
  if [[ -n "${GH_THREADS_FILE:-}" ]]; then cat "$GH_THREADS_FILE"
  else printf '{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[]}}}}}\n'; fi
  exit 0
fi

endpoint=""
for arg in "$@"; do case "$arg" in repos/*) endpoint="$arg" ;; esac; done
[[ -n "$endpoint" ]] || exit 1

pr_json() {
  local number="$1" state raw merged head base head_ref base_ref
  state="${GH_PR_STATE:-OPEN}"
  raw="$(printf '%s' "$state" | tr '[:upper:]' '[:lower:]')"
  merged=null
  if [[ "$state" == MERGED ]]; then raw=closed; merged='"2026-01-01T00:00:00Z"'; fi
  head="${GH_PR_HEAD:-${GH_RECORDED_COMMIT:-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}}"
  base="${GH_PR_BASE:-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb}"
  head_ref="${GH_PR_HEAD_REF:-feature/test}"; base_ref="${GH_PR_BASE_REF:-main}"
  printf '{"number":%s,"html_url":"https://github.com/acme/x/pull/%s","state":"%s","merged_at":%s,"head":{"ref":"%s","sha":"%s","repo":{"full_name":"acme/x"}},"base":{"ref":"%s","sha":"%s","repo":{"full_name":"acme/x"}}}' \
    "$number" "$number" "$raw" "$merged" "$head_ref" "$head" "$base_ref" "$base"
}

case "$endpoint" in
  repos/*/commits/*/check-runs)
    [[ "${GH_CHECKS_FAIL:-}" == 1 ]] && { printf 'gh: checks failure (HTTP 500)\n' >&2; exit 1; }
    if [[ -n "${GH_CHECK_RUNS_FILE:-}" ]]; then printf '['; cat "$GH_CHECK_RUNS_FILE"; printf ']\n'
    else printf '[{"total_count":0,"check_runs":[]}]\n'; fi
    ;;
  repos/*/pulls/*/reviews)
    if [[ -n "${GH_REVIEWS_FILE:-}" ]]; then printf '['; cat "$GH_REVIEWS_FILE"; printf ']\n'
    else printf '[[]]\n'; fi
    ;;
  repos/*/pulls/*/comments)
    if [[ -n "${GH_REVIEW_COMMENTS_FILE:-}" ]]; then printf '['; cat "$GH_REVIEW_COMMENTS_FILE"; printf ']\n'
    else printf '[[]]\n'; fi
    ;;
  repos/*/issues/*/comments)
    if [[ -n "${GH_ISSUE_COMMENTS_FILE:-}" ]]; then printf '['; cat "$GH_ISSUE_COMMENTS_FILE"; printf ']\n'
    else printf '[[]]\n'; fi
    ;;
  repos/*/commits/*/pulls)
    if [[ "${GH_COMMIT_NOT_FOUND:-}" == 1 ]]; then printf 'gh: No commit found for SHA (HTTP 422)\n' >&2; exit 1; fi
    if [[ -n "${GH_PR_LIST_NUMBER:-}" ]]; then printf '[[%s]]\n' "$(pr_json "$GH_PR_LIST_NUMBER")"
    else printf '[[]]\n'; fi
    ;;
  repos/*/pulls/*)
    number="${endpoint##*/}"
    pr_json "$number"; printf '\n'
    ;;
  repos/*/compare/*)
    range="${endpoint##*/compare/}"; from="${range%%...*}"; to="${range#*...}"
    if [[ "$to" == "${GH_PR_HEAD:-${GH_RECORDED_COMMIT:-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}}" ]]; then status="${GH_HEAD_COMPARE_STATUS:-ahead}"
    elif [[ "$to" == "${GH_PR_BASE:-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb}" ]]; then status="${GH_BASE_COMPARE_STATUS:-behind}"
    else status="diverged"; fi
    printf '{"status":"%s"}\n' "$status"
    ;;
  *) exit 1 ;;
esac
GH
chmod +x "$GH_STUB_BIN/gh"

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf '%s\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }

state_field() {
  (cd "$1" && "$SEAMS" state 2>/dev/null) | awk -v key="$2" '$0 ~ "^" key ":[[:space:]]" { sub("^" key ":[[:space:]]*", ""); print; exit }'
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

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/docs/plans" "$repo/.seams/$name"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS test"
  git -C "$repo" config user.email "seams-prfeedback@example.test"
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
bot_apps = ["greptile"]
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
  sha="$(checkpoint_commit "$repo" 'docs: master plan (base PR)')"
  record "$repo" docs/plans/master.md --outcome committed --source "commit:$sha"
  record "$repo" docs/plans/master.md --outcome complete --source pr:1
}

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

# Build a repo whose seam 0001 (plan_only) has reached stage handoff with a
# recorded full commit SHA. Prints "rel<TAB>full-sha".
prepare_handoff_repo() {
  local name="$1" repo rel short full
  repo="$(make_repo "$name")"
  approve_master "$repo"
  write_plan "$repo" 0001 1 plan_only >/dev/null
  rel=".seams/$name/0001-CH-001-scenario-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$rel" --outcome verified --source agent-session:planner-1
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  short="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rel" --outcome committed --source "commit:$short"
  full="$(git -C "$repo" rev-parse HEAD)"
  printf '%s\t%s\t%s\n' "$repo" "$rel" "$full"
}

# Standard feedback fixtures: one human review (verdict + inline comment), one
# bot inline comment, one bot conversation comment, one allowlisted "human"
# app comment, one failed check, thread resolution for the inline comments.
write_feedback_fixtures() {
  local dir="$1"
  cat >"$dir/reviews.json" <<'JSON'
[{"id":900,"user":{"login":"alice","type":"User"},"state":"CHANGES_REQUESTED","body":"Blocking: the null check is missing.","submitted_at":"2026-08-20T10:00:00Z"}]
JSON
  cat >"$dir/review-comments.json" <<'JSON'
[{"id":101,"user":{"login":"alice","type":"User"},"path":"src/app.js","line":42,"body":"missing null check here","created_at":"2026-08-20T10:00:00Z","pull_request_review_id":900},
 {"id":102,"user":{"login":"copilot-pull-request-reviewer[bot]","type":"Bot"},"path":"src/app.js","line":7,"body":"possible off-by-one in the loop bound","created_at":"2026-08-20T11:00:00Z","pull_request_review_id":null}]
JSON
  cat >"$dir/issue-comments.json" <<'JSON'
[{"id":501,"user":{"login":"sentry-io[bot]","type":"Bot"},"body":"SENTRY-123: unhandled TypeError linked to this PR","created_at":"2026-08-21T09:00:00Z"},
 {"id":502,"user":{"login":"greptile","type":"User"},"body":"style: prefer early return","created_at":"2026-08-21T10:00:00Z"}]
JSON
  cat >"$dir/check-runs.json" <<'JSON'
{"total_count":1,"check_runs":[{"name":"CI / test","status":"completed","conclusion":"failure","completed_at":"2026-08-20T12:00:00Z"},{"name":"CI / lint","status":"completed","conclusion":"success","completed_at":"2026-08-20T12:00:00Z"}]}
JSON
  cat >"$dir/threads.json" <<'JSON'
{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[
  {"isResolved":false,"isOutdated":false,"comments":{"nodes":[{"databaseId":101}]}},
  {"isResolved":true,"isOutdated":false,"comments":{"nodes":[{"databaseId":102}]}}
]}}}}}
JSON
}

pf() {
  local repo="$1"; shift
  (cd "$repo" && PATH="$GH_STUB_BIN:$PATH" "$SEAMS" pr-feedback "$@" 2>&1)
}

ledger_path() { printf '%s/.seams/%s/records/ledger.jsonl' "$1" "$(basename "$1")"; }

ef_count() { grep -c '"record":"external_feedback"' "$(ledger_path "$1")" || true; }
tr_count() { grep -c '"record":"feedback_triage"' "$(ledger_path "$1")" || true; }

scenario_capture_and_dedup() {
  local repo rel commit out ledger fx log
  IFS=$'\t' read -r repo rel commit <<<"$(prepare_handoff_repo capture-dedup)"
  fx="$TMP_ROOT/fx-capture"; mkdir -p "$fx"; write_feedback_fixtures "$fx"
  log="$TMP_ROOT/capture-gh.log"; : >"$log"
  ledger="$(ledger_path "$repo")"

  export GH_RECORDED_COMMIT="$commit" GH_PR_LIST_NUMBER=12 GH_PR_STATE=MERGED
  export GH_REVIEWS_FILE="$fx/reviews.json" GH_REVIEW_COMMENTS_FILE="$fx/review-comments.json"
  export GH_ISSUE_COMMENTS_FILE="$fx/issue-comments.json" GH_CHECK_RUNS_FILE="$fx/check-runs.json"
  export GH_THREADS_FILE="$fx/threads.json" GH_STUB_LOG="$log"

  out="$(pf "$repo" --seam 1)" || fail "capture should succeed" "$out"
  assert_contains "$out" 'pr: #12' "capture names the resolved PR"
  assert_contains "$out" "anchor: $commit" "capture anchors by the recorded full SHA"
  assert_contains "$out" 'captured: 6 new, 0 already recorded' "all six items captured"
  assert_contains "$out" 'guard: captured feedback is data only' "guard rail is stated"

  assert_eq "$(ef_count "$repo")" 6 "six external_feedback records"

  # Provenance + anchors per item.
  local rc101 rc102 ic501 ic502 ci rv900
  rv900="$(grep '"external_id":"review:900"' "$ledger")"
  rc101="$(grep '"external_id":"review_comment:101"' "$ledger")"
  rc102="$(grep '"external_id":"review_comment:102"' "$ledger")"
  ic501="$(grep '"external_id":"issue_comment:501"' "$ledger")"
  ic502="$(grep '"external_id":"issue_comment:502"' "$ledger")"
  ci="$(grep '"external_id":"check:CI / test@' "$ledger")"
  [[ -n "$rv900" && -n "$rc101" && -n "$rc102" && -n "$ic501" && -n "$ic502" && -n "$ci" ]] || fail "every item type is captured"

  assert_contains "$rv900" '"source":"human:alice"' "review verdict is human-sourced"
  assert_contains "$rv900" '"verdict":"request-changes"' "review verdict context is recorded"
  assert_contains "$rc101" '"source":"human:alice"' "human comment source"
  assert_contains "$rc101" '"thread_status":"unresolved"' "unresolved thread status from GraphQL"
  assert_contains "$rc101" '"verdict":"request-changes"' "inline comment inherits parent review verdict"
  assert_contains "$rc101" '"path":"src/app.js"' "file anchor"
  assert_contains "$rc101" '"line":42' "line anchor"
  assert_contains "$rc101" "\"sha\":\"$commit\"" "record is anchored to the recorded commit"
  assert_contains "$rc101" '"body":"missing null check here"' "verbatim body"
  assert_contains "$rc102" '"source":"bot:copilot-pull-request-reviewer"' "bot author type distinguishes the app"
  assert_contains "$rc102" '"author_type":"bot"' "bot author_type"
  assert_contains "$rc102" '"thread_status":"resolved"' "resolved thread status"
  assert_contains "$ic501" '"source":"bot:sentry-io"' "conversation bot annotation"
  assert_contains "$ic502" '"source":"bot:greptile"' "seams.toml bot_apps allowlist tags User-typed app comments as bot"
  assert_contains "$ci" '"source":"ci:CI / test"' "failed check is ci-sourced"
  assert_contains "$ci" '"author_type":"ci"' "ci author_type"
  grep -q '"external_id":"check:CI / lint@' "$ledger" && fail "successful checks are not captured"

  # Read-only: no mutating gh invocations (REST writes need --method/-X, and
  # the only -f/-F usage is the GraphQL query variables).
  grep -Eq -- '--method|-X ' "$log" && fail "capture must be read-only against GitHub"

  # Re-running adds nothing: dedup by comment id.
  out="$(pf "$repo" --seam 1)" || fail "re-capture should succeed" "$out"
  assert_contains "$out" 'captured: 0 new, 6 already recorded' "re-run captures nothing new"
  assert_eq "$(ef_count "$repo")" 6 "ledger unchanged after re-run"

  # Guard rails: capture never changes the durable stage, opens rounds, or
  # invalidates the approval (the seam is still at handoff, review approved).
  assert_eq "$(state_field "$repo" stage)" handoff "capture never moves the stage"
  (cd "$repo" && "$SEAMS" record --show "$rel" >/dev/null 2>&1) || fail "record --show still works with feedback records present"

  # JSON packet shape.
  out="$(pf "$repo" --seam 1 --json)" || fail "json capture should succeed" "$out"
  assert_eq "$(yq -p json -oy -r '.schema' <<<"$out")" seams.pr-feedback.v1 "packet schema"
  assert_eq "$(yq -p json -oy -r '.pr.number' <<<"$out")" 12 "packet PR number"
  assert_eq "$(yq -p json -oy -r '.anchor' <<<"$out")" "$commit" "packet anchor"
  assert_eq "$(yq -p json -oy -r '.new' <<<"$out")" 0 "packet new count after dedup"
  assert_eq "$(yq -p json -oy -r '.already_recorded' <<<"$out")" 6 "packet dup count"

  unset GH_RECORDED_COMMIT GH_PR_LIST_NUMBER GH_PR_STATE GH_REVIEWS_FILE GH_REVIEW_COMMENTS_FILE GH_ISSUE_COMMENTS_FILE GH_CHECK_RUNS_FILE GH_THREADS_FILE GH_STUB_LOG
  echo "ok: capture writes deduplicated, provenance-tagged external_feedback records"
}

scenario_post_merge_and_since() {
  local repo rel commit out
  IFS=$'\t' read -r repo rel commit <<<"$(prepare_handoff_repo post-merge)"
  local fx="$TMP_ROOT/fx-postmerge"; mkdir -p "$fx"; write_feedback_fixtures "$fx"

  # Ship the seam: stage complete. On-demand post-merge capture must still
  # resolve the PR from the immutable recorded commit.
  record "$repo" "$rel" --outcome complete --source pr:12
  assert_eq "$(state_field "$repo" stage)" fresh_seam "seam is shipped"

  export GH_RECORDED_COMMIT="$commit" GH_PR_LIST_NUMBER=12 GH_PR_STATE=MERGED
  export GH_REVIEWS_FILE="$fx/reviews.json" GH_REVIEW_COMMENTS_FILE="$fx/review-comments.json"
  export GH_ISSUE_COMMENTS_FILE="$fx/issue-comments.json" GH_CHECK_RUNS_FILE="$fx/check-runs.json"
  export GH_THREADS_FILE="$fx/threads.json"

  # --since filters by item timestamp: only the 2026-08-21 conversation
  # comments survive.
  out="$(pf "$repo" --seam 1 --since 2026-08-21T00:00:00Z)" || fail "post-merge capture should succeed" "$out"
  assert_contains "$out" 'captured: 2 new' "--since filters older items"
  assert_contains "$out" 'before --since' "skip count is reported"
  assert_eq "$(ef_count "$repo")" 2 "only two records written"

  # Full sweep afterwards captures the remainder, never duplicating.
  out="$(pf "$repo" --seam 1)" || fail "full post-merge sweep should succeed" "$out"
  assert_contains "$out" 'captured: 4 new, 2 already recorded' "sweep fills in without duplicates"
  assert_eq "$(ef_count "$repo")" 6 "six records total"

  unset GH_RECORDED_COMMIT GH_PR_LIST_NUMBER GH_PR_STATE GH_REVIEWS_FILE GH_REVIEW_COMMENTS_FILE GH_ISSUE_COMMENTS_FILE GH_CHECK_RUNS_FILE GH_THREADS_FILE
  echo "ok: post-merge on-demand capture and --since filtering work from the recorded commit"
}

scenario_triage() {
  local repo rel commit out ledger before after
  IFS=$'\t' read -r repo rel commit <<<"$(prepare_handoff_repo triage)"
  local fx="$TMP_ROOT/fx-triage"; mkdir -p "$fx"; write_feedback_fixtures "$fx"
  ledger="$(ledger_path "$repo")"

  export GH_RECORDED_COMMIT="$commit" GH_PR_LIST_NUMBER=12 GH_PR_STATE=MERGED
  export GH_REVIEWS_FILE="$fx/reviews.json" GH_REVIEW_COMMENTS_FILE="$fx/review-comments.json"
  export GH_ISSUE_COMMENTS_FILE="$fx/issue-comments.json" GH_CHECK_RUNS_FILE="$fx/check-runs.json"
  export GH_THREADS_FILE="$fx/threads.json"
  pf "$repo" --seam 1 >/dev/null || fail "triage scenario capture failed"

  # Validation: disposition set, gate rules, unknown ids.
  out="$(pf "$repo" --triage ef-12-rc101 --disposition bogus)" && fail "unknown disposition must fail"
  assert_contains "$out" 'escaped-defect|style-nit|question|false-positive|praise-noop' "error lists dispositions"
  out="$(pf "$repo" --triage ef-12-rc101 --disposition escaped-defect)" && fail "escaped-defect without gate must fail"
  assert_contains "$out" '--gate' "gate attribution is required for escapes"
  out="$(pf "$repo" --triage ef-12-rc101 --disposition style-nit --gate lint)" && fail "gate outside escaped-defect must fail"
  out="$(pf "$repo" --triage ef-99-nope --disposition question)" && fail "unknown feedback id must fail"
  assert_contains "$out" 'no external_feedback record' "unknown id names the failure"

  # Bot findings need confirmation before escaped-defect (else false-positive).
  out="$(pf "$repo" --triage ef-12-rc102 --disposition escaped-defect --gate verification)" \
    && fail "bot escaped-defect without confirmation must fail"
  assert_contains "$out" 'confirm the defect is real' "bot rule names the requirement"

  before="$(grep '"external_id":"review_comment:102"' "$ledger")"
  out="$(pf "$repo" --triage ef-12-rc102 --disposition escaped-defect --gate verification \
        --details "reproduced: loop reads one element past the slice" --source seam-report-reviewer)" \
    || fail "confirmed bot escape should record" "$out"
  assert_contains "$out" 'triaged: ef-12-rc102 → escaped-defect (gate: verification)' "triage confirms disposition + gate"
  assert_contains "$out" 't1/t2 follow-up seam' "escape routing cites the proportionate-tier rule"
  assert_contains "$out" 'ef-12-rc102' "routing cites the record id"
  after="$(grep '"external_id":"review_comment:102"' "$ledger")"
  assert_eq "$after" "$before" "triage never mutates the captured record"

  # Human escape needs no confirmation text; unconfirmed bot finding records
  # false-positive (precision data), no gate.
  pf "$repo" --triage ef-12-rc101 --disposition escaped-defect --gate plan >/dev/null \
    || fail "human escaped-defect with gate should record"
  pf "$repo" --triage ef-12-ic501 --disposition false-positive >/dev/null \
    || fail "false-positive triage should record"
  pf "$repo" --triage ef-12-ic502 --disposition style-nit >/dev/null || fail "style-nit triage should record"
  assert_eq "$(tr_count "$repo")" 4 "four triage records"

  # Re-triage appends; latest wins on read; captured facts stay untouched.
  pf "$repo" --triage ef-12-ic501 --disposition question >/dev/null || fail "re-triage should append"
  assert_eq "$(tr_count "$repo")" 5 "re-triage appends a fifth record"
  out="$(pf "$repo" --list)"
  assert_contains "$out" 'ef-12-ic501' "list shows the item"
  out_line="$(grep 'ef-12-ic501' <<<"$out")"
  assert_contains "$out_line" 'question' "latest triage wins"
  assert_not_contains "$out_line" 'false-positive' "superseded disposition not shown"
  out="$(pf "$repo" --list)"
  assert_contains "$out" 'ef-12-rc102 bot:copilot-pull-request-reviewer' "list carries provenance"
  assert_contains "$out" 'gate=verification' "list carries gate attribution"
  out="$(pf "$repo" --list --json)"
  assert_eq "$(yq -p json -oy -r '.schema' <<<"$out")" seams.pr-feedback-list.v1 "list packet schema"
  assert_eq "$(yq -p json -oy -r '[.items[] | select(.id == "ef-12-rc102")] | .[0].disposition' <<<"$out")" escaped-defect "json list disposition"
  assert_eq "$(yq -p json -oy -r '[.items[] | select(.id == "ef-12-rc102")] | .[0].gate' <<<"$out")" verification "json list gate"

  # Untriaged remainder still counted.
  out="$(pf "$repo" --list)"
  assert_contains "$out" 'untriaged' "untriaged items visible in list"

  unset GH_RECORDED_COMMIT GH_PR_LIST_NUMBER GH_PR_STATE GH_REVIEWS_FILE GH_REVIEW_COMMENTS_FILE GH_ISSUE_COMMENTS_FILE GH_CHECK_RUNS_FILE GH_THREADS_FILE
  echo "ok: triage classifies without rewriting captured facts; bot escapes need confirmation"
}

scenario_state_surface() {
  local repo rel commit out
  IFS=$'\t' read -r repo rel commit <<<"$(prepare_handoff_repo state-surface)"

  # No feedback captured: no section, no JSON key (schema stays lean).
  out="$(cd "$repo" && "$SEAMS" state 2>/dev/null)"
  assert_not_contains "$out" 'External PR Feedback' "no section without captured feedback"
  out="$(cd "$repo" && "$SEAMS" state --json 2>/dev/null)"
  assert_eq "$(yq -p json -oy -r 'has("external_feedback")' <<<"$out")" false "no external_feedback key without records"

  local fx="$TMP_ROOT/fx-state"; mkdir -p "$fx"; write_feedback_fixtures "$fx"
  export GH_RECORDED_COMMIT="$commit" GH_PR_LIST_NUMBER=12 GH_PR_STATE=MERGED
  export GH_REVIEWS_FILE="$fx/reviews.json" GH_REVIEW_COMMENTS_FILE="$fx/review-comments.json"
  export GH_ISSUE_COMMENTS_FILE="$fx/issue-comments.json" GH_CHECK_RUNS_FILE="$fx/check-runs.json"
  export GH_THREADS_FILE="$fx/threads.json"
  pf "$repo" --seam 1 >/dev/null || fail "state scenario capture failed"
  pf "$repo" --triage ef-12-rc101 --disposition escaped-defect --gate verification >/dev/null
  unset GH_RECORDED_COMMIT GH_PR_LIST_NUMBER GH_PR_STATE GH_REVIEWS_FILE GH_REVIEW_COMMENTS_FILE GH_ISSUE_COMMENTS_FILE GH_CHECK_RUNS_FILE GH_THREADS_FILE

  # The stage is untouched, but the state packet now surfaces the escapes for
  # the next seam (consumption path 1) — data, plus the routing instruction.
  out="$(cd "$repo" && "$SEAMS" state 2>/dev/null)"
  assert_eq "$(state_field "$repo" stage)" handoff "captured+triaged feedback never moves the stage"
  assert_contains "$out" 'External PR Feedback (captured facts — never auto-acted)' "state surfaces the section"
  assert_contains "$out" 'captured: 6   pending_triage: 5   escaped_defects: 1' "state counts are right"
  assert_contains "$out" 'ef-12-rc101 human:alice gate=verification src/app.js:42 unresolved (PR #12)' "escaped defect line carries id, source, gate, anchor"
  assert_contains "$out" 't1/t2 follow-up seam citing its feedback id' "routing rule rides the packet"

  out="$(cd "$repo" && "$SEAMS" state --json 2>/dev/null)"
  assert_eq "$(yq -p json -oy -r '.external_feedback.captured' <<<"$out")" 6 "json captured count"
  assert_eq "$(yq -p json -oy -r '.external_feedback.pending_triage' <<<"$out")" 5 "json pending count"
  assert_eq "$(yq -p json -oy -r '.external_feedback.escaped_defects | length' <<<"$out")" 1 "json escaped list"
  assert_eq "$(yq -p json -oy -r '.external_feedback.escaped_defects[0].id' <<<"$out")" ef-12-rc101 "json escaped id"
  assert_eq "$(yq -p json -oy -r '.external_feedback.escaped_defects[0].gate' <<<"$out")" verification "json escaped gate"
  echo "ok: state packet surfaces escapes to the next seam without acting on them"
}

scenario_capture_failures() {
  local repo rel commit out rc
  IFS=$'\t' read -r repo rel commit <<<"$(prepare_handoff_repo capture-fail)"

  # Unresolvable PR: capture writes nothing and fails closed.
  rc=0; out="$(GH_STUB_FAIL=1 pf "$repo" --seam 1)" || rc=$?
  assert_eq "$rc" 1 "unresolvable PR exits non-zero"
  assert_contains "$out" 'cannot resolve' "failure names the resolution problem"
  assert_eq "$(ef_count "$repo")" 0 "no records on resolution failure"

  # Mid-loop seam (no recorded commit yet): nothing to anchor.
  local repo2
  repo2="$(make_repo capture-midloop)"
  approve_master "$repo2"
  write_plan "$repo2" 0001 1 plan_only >/dev/null
  record "$repo2" ".seams/capture-midloop/0001-CH-001-scenario-plan.md" --outcome approved --source agent-session:pr1
  rc=0; out="$(GH_PR_LIST_NUMBER=12 pf "$repo2" --seam 1)" || rc=$?
  assert_eq "$rc" 1 "seam without a recorded commit fails"
  assert_contains "$out" 'not_handoff' "pre-commit failure names the stage rule"

  # GraphQL degradation: threads unknown, capture still lands.
  local fx="$TMP_ROOT/fx-degrade"; mkdir -p "$fx"; write_feedback_fixtures "$fx"
  export GH_RECORDED_COMMIT="$commit" GH_PR_LIST_NUMBER=12 GH_PR_STATE=OPEN
  export GH_REVIEW_COMMENTS_FILE="$fx/review-comments.json" GH_GRAPHQL_FAIL=1
  out="$(pf "$repo" --seam 1)" || fail "capture should degrade, not fail, without thread resolution" "$out"
  assert_contains "$out" 'thread resolution unavailable' "degradation is reported"
  grep -q '"thread_status":"unknown"' "$(ledger_path "$repo")" || fail "threads degrade to unknown"
  unset GH_RECORDED_COMMIT GH_PR_LIST_NUMBER GH_PR_STATE GH_REVIEW_COMMENTS_FILE GH_GRAPHQL_FAIL
  echo "ok: capture fails closed on resolution and degrades gracefully on thread queries"
}

scenario_capture_and_dedup
scenario_post_merge_and_since
scenario_triage
scenario_state_surface
scenario_capture_failures
echo "All pr-feedback scenarios passed."
