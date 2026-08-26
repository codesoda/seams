#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic scenario coverage for the consolidated durable-state command:
# `seams record` + the append-only records ledger. Each scenario uses its own
# temporary git repository. Lifecycle truth lives in the ledger; artifact front
# matter is static identity metadata and is never read for lifecycle.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-record-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

# Handoff completion is verified against live GitHub state by default. Most
# lifecycle scenarios use fake PRs and opt out explicitly; dedicated resolver
# scenarios turn verification on and use the hermetic gh API stub below.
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
[[ "${GH_STUB_FAIL:-}" == 1 || "${GH_QUERY_FAIL:-}" == 1 ]] && { printf 'gh: API failure (HTTP 500)\n' >&2; exit 1; }
[[ "${GH_GENERIC_404:-}" == 1 ]] && { printf 'gh: Not Found (HTTP 404)\n' >&2; exit 1; }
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
  printf '{"number":%s,"html_url":"https://github.com/acme/x/pull/%s","state":"%s","merged_at":%s,"head":{"ref":"%s","sha":"%s","repo":{"full_name":"%s"}},"base":{"ref":"%s","sha":"%s","repo":{"full_name":"%s"}}}' \
    "$number" "$number" "$raw" "$merged" "$head_ref" "$head" "${GH_HEAD_REPO:-acme/x}" "$base_ref" "$base" "${GH_BASE_REPO:-acme/x}"
}

case "$endpoint" in
  repos/*/commits/*/pulls)
    if [[ "${GH_COMMIT_NOT_FOUND:-}" == 1 ]]; then printf 'gh: No commit found for SHA (HTTP 422)\n' >&2; exit 1; fi
    if [[ -n "${GH_ASSOCIATED_FILE:-}" ]]; then
      printf '['; cat "$GH_ASSOCIATED_FILE"; printf ']\n'
    elif [[ -n "${GH_ASSOCIATED_JSON:-}" ]]; then
      printf '[%s]\n' "$GH_ASSOCIATED_JSON"
    elif [[ -n "${GH_PR_LIST_NUMBER:-}" ]]; then
      printf '[[%s]]\n' "$(pr_json "$GH_PR_LIST_NUMBER")"
    else
      printf '[[]]\n'
    fi
    ;;
  repos/*/pulls/*)
    number="${endpoint##*/}"
    if [[ -n "${GH_PRS_FILE:-}" ]]; then
      N="$number" yq -p json -o json -I0 '.[] | select(.number == (strenv(N) | tonumber))' "$GH_PRS_FILE"
      [[ -n "$(N="$number" yq -p json -oy -r '.[] | select(.number == (strenv(N) | tonumber)) | .number' "$GH_PRS_FILE")" ]] || exit 1
    else
      pr_json "$number"; printf '\n'
    fi
    ;;
  repos/*/compare/*)
    range="${endpoint##*/compare/}"; from="${range%%...*}"; to="${range#*...}"
    if [[ "${GH_COMPARE_FAIL_TARGET:-}" == "$to" ]]; then printf 'gh: compare failed (HTTP 500)\n' >&2; exit 1; fi
    status=""
    if [[ -n "${GH_COMPARE_FILE:-}" ]]; then
      status="$(awk -F '\t' -v f="$from" -v t="$to" '$1 == f && $2 == t { print $3; exit }' "$GH_COMPARE_FILE")"
    fi
    if [[ -z "$status" ]]; then
      if [[ "$to" == "${GH_PR_HEAD:-${GH_RECORDED_COMMIT:-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}}" ]]; then status="${GH_HEAD_COMPARE_STATUS:-ahead}"
      elif [[ "$to" == "${GH_PR_BASE:-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb}" ]]; then status="${GH_BASE_COMPARE_STATUS:-behind}"
      else status="${GH_UNKNOWN_COMPARE_STATUS:-diverged}"; fi
    fi
    printf '{"status":"%s"}\n' "$status"
    ;;
  *) exit 1 ;;
esac
GH
chmod +x "$GH_STUB_BIN/gh"

# record_verified: run `seams record` with PR verification ON and the gh stub
# on PATH.
record_verified() {
  local repo="$1" file="$2"; shift 2
  (cd "$repo" && PATH="$GH_STUB_BIN:$PATH" SEAMS_PR_VERIFY=on "$SEAMS" record "$file" "$@" 2>&1)
}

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
  # changes_requested / approved_with_notes require inline --details; happy-path
  # scenarios that don't assert on feedback get a default so they stay valid.
  local a outcome="" has_details=0
  local -a args=("$@")
  for ((i=0; i<${#args[@]}; i++)); do
    case "${args[$i]}" in
      --outcome) outcome="${args[$((i+1))]:-}" ;;
      --details) has_details=1 ;;
    esac
  done
  if [[ "$has_details" == 0 ]]; then
    case "$outcome" in
      # Review-gate findings carry a [blocker]|[note] severity (#62); the
      # default keeps happy-path scenarios legal at severity-enforced gates.
      changes_requested) args+=(--details "[blocker] default test findings\nline two") ;;
      approved_with_notes) args+=(--details "default test findings\nline two") ;;
      recorded) args+=(--details "default test tier justification") ;;   # #63: scope records carry the one-line tier justification
    esac
  fi
  (cd "$repo" && "$SEAMS" record "$file" "${args[@]}" >/dev/null)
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
  # Mirror `seams setup`: .seams/ is git-excluded in real checkouts, so ledger
  # appends and artifact prose never enter the tree the verified evidence
  # binds (issue #60).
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

approve_master() {
  local repo="$1" sha
  record "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-1
  record "$repo" docs/plans/master.md --outcome approved --source discuss-session:mp-disc-1
  # Publication: the approved plan is committed and opened as the issue-titled
  # base PR before the session reaches master_plan_approved (PR verification
  # is off in these hermetic scenarios).
  record "$repo" docs/plans/master.md --outcome committing --source agent-session:mp-gh-1
  sha="$(checkpoint_commit "$repo" 'docs: master plan (base PR)')"
  record "$repo" docs/plans/master.md --outcome committed --source "commit:$sha"
  record "$repo" docs/plans/master.md --outcome complete --source pr:1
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

write_scope() {
  local repo="$1" id="$2" tier="$3" file
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-scenario-scope.md"
  cat >"$file" <<SCOPE
---
artifact: seam_scope
issue: $(basename "$repo")
seam_id: "$id"
checklist_ids: ["CH-001"]
accomplishes: "Scope $id outcome"
boundary: "Only the focused lifecycle regression"
non_scope: ["unrelated lifecycle changes"]
provisional_tier: $tier
risk_flags: []
expected_surface:
  files: ["bin/seams.sh"]
  subsystems: ["cli-state"]
  languages: ["bash"]
known_unknowns: []
task_kind_hint: localized_implementation
---
SCOPE
  printf '%s' "$file"
}

pr_candidate_json() {
  local number="$1" state="$2" head="$3" base="$4" head_ref="${5:-feature/test}" base_ref="${6:-main}" merged=null raw
  raw="$(printf '%s' "$state" | tr '[:upper:]' '[:lower:]')"
  if [[ "$state" == MERGED ]]; then raw=closed; merged='2026-01-01T00:00:00Z'; fi
  N="$number" RAW="$raw" MERGED="$merged" HEAD="$head" BASE="$base" HEAD_REF="$head_ref" BASE_REF="$base_ref" \
    yq -n -o json -I0 '{
      "number":env(N),
      "html_url":("https://github.com/acme/x/pull/" + strenv(N)),
      "state":strenv(RAW),
      "merged_at":(strenv(MERGED) | select(. != "null") // null),
      "head":{"ref":strenv(HEAD_REF),"sha":strenv(HEAD),"repo":{"full_name":"acme/x"}},
      "base":{"ref":strenv(BASE_REF),"sha":strenv(BASE),"repo":{"full_name":"acme/x"}}
    }'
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

prepare_plan_only_handoff() {
  local repo="$1" id="${2:-0001}" rel short full
  approve_master "$repo"
  write_plan "$repo" "$id" 1 plan_only >/dev/null
  rel=".seams/$(basename "$repo")/$id-CH-001-scenario-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$rel" --outcome verified --source agent-session:planner-1
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  short="$(checkpoint_commit "$repo" "seam $id")"
  record "$repo" "$rel" --outcome committed --source "commit:$short"
  full="$(git -C "$repo" rev-parse HEAD)"
  printf '%s\t%s\n' "$rel" "$full"
}

capture_repair() {
  local repo="$1" id="${2:-0001}"
  (cd "$repo" && "$SEAMS" verify --seam "$id" --label repair -- true 2>/dev/null) |
    awk '/^run_id:/{print $2}'
}

assert_derived_arm_mapping() {
  local actual expected
  actual="$(awk '
    /^run_state\(\) \{/ { in_run=1 }
    in_run && /^}/ { in_run=0 }
    !in_run { next }
    /^[[:space:]]*[[:alnum:]_*|]+\)([[:space:]]|$)/ {
      pattern=$1; sub(/\).*/, "", pattern)
    }
    /derived_record_hint/ {
      line=$0
      sub(/^.*derived_record_hint[[:space:]]+/, "", line)
      sub(/\).*/, "", line)
      n=split(line, arg, /[[:space:]]+/)
      first=arg[1]; outcome=arg[4]
      gsub(/"/, "", first); gsub(/"/, "", outcome)
      print pattern "|" first "|" outcome
    }
  ' "$ROOT/bin/seams.sh" | sort)"
  expected="$(cat <<'MAP' | sort
apply_plan_update|$focus_rel|verified
commit|$focus_rel|committing
commit|$plan|committing
commit_reconcile|$focus_rel|committed
commit_reconcile|$plan|committed
implementation|$focus_rel|started
implementation_resume|$focus_rel|verified
implementation_resume|$focus_rel|verified
implementation_revision|$focus_rel|verified
research_active|$focus_rel|complete
research_open|$focus_rel|started
scope_open|$focus_rel|recorded
slot_blocked|$focus_rel|superseded
slot_commit|$focus_rel|committing
slot_commit_reconcile|$focus_rel|committed
t1_fix|$focus_rel|verified
MAP
)"
  [[ "$actual" == "$expected" ]] || {
    diff -u <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") >&2 || true
    fail "derived run_state arm mapping differs from the pinned 16 rows"
  }
}

printed_record_commands() {
  local text="$1"
  {
    grep -oE '`seams record [^`]+`' <<<"$text" | sed 's/^`//; s/`$//' || true
    grep '^  seams record ' <<<"$text" | sed 's/^  //' || true
  }
}

materialize_record_command() {
  local command="$1" evidence="$2" sha="$3"
  printf '%s' "$command" | sed -E \
    -e 's/<[^>]*session-id>/probe/g' \
    -e 's/<who-or-channel>/probe/g' \
    -e 's/<one-line [^>]*>/probe/g' \
    -e 's/<findings>/probe/g' \
    -e "s/<seams-verify-run-id>/$evidence/g" \
    -e 's/<base-pr-url-or-number>/1/g' \
    -e 's/<pr-url-or-number>/1/g' \
    -e "s/<sha>/$sha/g"
}

assert_printed_records_accepted() {
  local repo="$1" artifact="$2" state audit candidates count evidence i=0 copy command concrete sha next_commands legal_commands
  evidence="$(capture_repair "$repo")"
  state="$(state_out "$repo")"
  audit="$(record_out "$repo" "$artifact" --show)"
  candidates="$(printed_record_commands "$state"; printed_record_commands "$audit")"
  count="$(grep -c '^seams record ' <<<"$candidates" || true)"
  (( count >= 3 )) || fail "positive checkpoint printed fewer than three record candidates"

  next_commands="$(grep '^next_action:' <<<"$state" | grep -oE '`seams record [^`]+`' | sed 's/^`//; s/`$//' || true)"
  legal_commands="$(grep '^  seams record ' <<<"$state" | sed 's/^  //')"
  while IFS= read -r command; do
    [[ -n "$command" ]] || continue
    grep -Fxq "$command" <<<"$legal_commands" || fail "next_action command is absent from Legal Records: $command"
  done <<<"$next_commands"

  while IFS= read -r command; do
    [[ -n "$command" ]] || continue
    i=$((i + 1)); copy="$TMP_ROOT/printed-command-$i-$(basename "$repo")"
    rm -rf "$copy"; cp -a "$repo" "$copy"
    sha="$(git -C "$copy" rev-parse HEAD)"
    if [[ "$command" == *'<sha>'* ]]; then
      git -C "$copy" add -A
      git -C "$copy" commit -qm 'candidate commit' --allow-empty
      sha="$(git -C "$copy" rev-parse HEAD)"
    fi
    concrete="$(materialize_record_command "$command" "$evidence" "$sha")"
    concrete="\"$SEAMS\" ${concrete#seams }"
    (cd "$copy" && eval "$concrete" >/dev/null) || fail "printed record command was rejected: $command"
  done <<<"$candidates"
}

assert_recovery_only() {
  local repo="$1" artifact="$2" audit rejected
  audit="$(record_out "$repo" "$artifact" --show)"
  [[ -z "$(grep -oE '`seams record [^`]+`' <<<"$audit" || true)" ]] || fail "recovery audit printed a record command"
  assert_contains "$audit" 'no verified record is legal at stage' "recovery audit names verified illegality"
  rejected="$(record_out "$repo" "$artifact" --outcome approved_with_notes --source agent-session:probe --details probe || true)"
  assert_contains "$rejected" '(no records are legal for this artifact right now)' "rejection states no legal record"
  grep -Eq '^  recovery: .+' <<<"$rejected" || fail "rejection omits non-empty recovery"
}

scenario_derived_record_suggestions() {
  local repo scope srel plan prel report rrel ledger rid sha
  assert_derived_arm_mapping

  repo="$(make_repo derived-scope)"; approve_master "$repo"
  scope="$(write_scope "$repo" 0001 2)"; srel="${scope#"$repo"/}"
  assert_printed_records_accepted "$repo" "$srel"

  repo="$(make_repo derived-implementation)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 2)"; prel="${plan#"$repo"/}"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev
  assert_printed_records_accepted "$repo" "$prel"

  repo="$(make_repo derived-resume)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 2)"; prel="${plan#"$repo"/}"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev
  record "$repo" "$prel" --outcome started --source agent-session:impl
  rid="$(capture_repair "$repo")"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver --evidence "$rid"
  ledger="$repo/.seams/derived-resume/records/ledger.jsonl"
  yq -p json -o json -I0 'del(.tree_hash)' "$ledger" >"$ledger.tmp"; mv "$ledger.tmp" "$ledger"
  assert_printed_records_accepted "$repo" "$prel"

  repo="$(make_repo derived-revision)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 2)"; prel="${plan#"$repo"/}"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev
  record "$repo" "$prel" --outcome started --source agent-session:impl
  rid="$(capture_repair "$repo")"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver --evidence "$rid"
  report="$(write_report "$repo" 0001 2)"; rrel="${report#"$repo"/}"
  record "$repo" "$rrel" --outcome changes_requested --target implementation --source agent-session:report-rev
  assert_printed_records_accepted "$repo" "$rrel"

  repo="$(make_repo derived-commit)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 2)"; prel="${plan#"$repo"/}"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev
  record "$repo" "$prel" --outcome started --source agent-session:impl
  rid="$(capture_repair "$repo")"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver --evidence "$rid"
  report="$(write_report "$repo" 0001 2)"; rrel="${report#"$repo"/}"
  record "$repo" "$rrel" --outcome approved --source agent-session:report-rev
  assert_printed_records_accepted "$repo" "$rrel"

  repo="$(make_repo derived-master-commit)"
  record "$repo" docs/plans/master.md --outcome approved --source agent-session:master-rev
  record "$repo" docs/plans/master.md --outcome approved --source discuss-session:master-human
  assert_printed_records_accepted "$repo" docs/plans/master.md

  repo="$(make_repo derived-shipped-recovery)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 2)"; prel="${plan#"$repo"/}"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev
  record "$repo" "$prel" --outcome started --source agent-session:impl
  rid="$(capture_repair "$repo")"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver --evidence "$rid"
  report="$(write_report "$repo" 0001 2)"; rrel="${report#"$repo"/}"
  record "$repo" "$rrel" --outcome approved --source agent-session:report-rev
  record "$repo" "$rrel" --outcome committing --source agent-session:github
  git -C "$repo" commit -qm 'ship derived recovery' --allow-empty; sha="$(git -C "$repo" rev-parse HEAD)"
  record "$repo" "$rrel" --outcome committed --source "commit:$sha"
  record "$repo" "$rrel" --outcome complete --source pr:2
  ledger="$repo/.seams/derived-shipped-recovery/records/ledger.jsonl"
  yq -p json -o json -I0 'del(.tree_hash)' "$ledger" >"$ledger.tmp"; mv "$ledger.tmp" "$ledger"
  assert_recovery_only "$repo" "$prel"

  repo="$(make_repo derived-superseded-recovery)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 2)"; prel="${plan#"$repo"/}"
  record "$repo" "$prel" --outcome approved --source agent-session:plan-rev
  record "$repo" "$prel" --outcome started --source agent-session:impl
  rid="$(capture_repair "$repo")"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver --evidence "$rid"
  record "$repo" "$prel" --outcome superseded --source agent-session:coordinator
  ledger="$repo/.seams/derived-superseded-recovery/records/ledger.jsonl"
  yq -p json -o json -I0 'del(.tree_hash)' "$ledger" >"$ledger.tmp"; mv "$ledger.tmp" "$ledger"
  assert_recovery_only "$repo" "$prel"

  echo "ok: every derived record suggestion is legal and empty stages name recovery"
}

scenario_verify_and_evidence() {
  local repo rel rid out code
  repo="$(make_repo verify-flow)"; approve_master "$repo"
  (cd "$repo" && printf '## Plan\nx\n' | "$SEAMS" plan --seam 1 --checklist CH-001 --slug widget \
     --tier 1 --title T >/dev/null)
  rel=".seams/verify-flow/0001-CH-001-widget-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:pr1
  record "$repo" "$rel" --outcome started --source agent-session:impl1

  # verify captures output, always prints run-id + evidence path, keeps exit 0.
  out="$(cd "$repo" && "$SEAMS" verify --seam 1 --label smoke -- printf 'ok\n' 2>/dev/null)"
  assert_contains "$out" 'run_id:' "verify always prints a run-id"
  assert_contains "$out" 'evidence: .seams/verify-flow/evidence/' "verify always prints the evidence path"
  rid="$(awk '/^run_id:/{print $2}' <<<"$out")"
  [[ -n "$rid" ]] || fail "no run-id captured"
  [[ -f "$repo/.seams/verify-flow/evidence/$rid.log" ]] || fail "evidence file missing for run-id"

  # A failing command: real exit code propagates, bounded tail states shown/total.
  code=0
  out="$( (cd "$repo" && "$SEAMS" verify --label boom --tail 3 -- \
         sh -c 'for i in 1 2 3 4 5 6; do echo row$i; done; exit 4' 2>/dev/null) )" || code=$?
  assert_eq "$code" 4 "verify propagates the command's real exit code"
  assert_contains "$out" 'showing last 3 of 6 lines' "failure tail states shown-of-total"
  assert_contains "$out" 'row6' "failure tail includes the last rows"

  # Fetch rows later, by run-id, without re-running. Window over output lines.
  local rid2
  rid2="$(cd "$repo" && "$SEAMS" verify --label paging -- \
         sh -c 'for i in $(seq 1 20); do echo row$i; done' 2>/dev/null | awk '/^run_id:/{print $2}')"
  out="$(cd "$repo" && "$SEAMS" evidence "$rid2" --tail 5 2>/dev/null)"
  assert_contains "$out" 'lines 16-20 of 20' "--tail N windows the last N output lines"
  assert_contains "$out" 'row20' "--tail N includes the final row"
  out="$(cd "$repo" && "$SEAMS" evidence "$rid2" --tail 6-10 2>/dev/null)"
  assert_contains "$out" 'lines 11-15 of 20' "--tail A-B pages backward over output lines"
  assert_contains "$out" 'row11' "--tail A-B window includes the right rows"
  assert_not_contains "$out" 'row20' "--tail A-B excludes the last window"
  out="$(cd "$repo" && "$SEAMS" evidence "$rid2" --head 2 2>/dev/null)"
  assert_contains "$out" 'row1' "--head N windows the first N output lines"

  # Record verified with the run-id as evidence -> ledger stores path + digest.
  record "$repo" "$rel" --outcome verified --source verifier-session:v1 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_write "verified routes to report_write"
  out="$(tail -1 "$repo/.seams/verify-flow/records/ledger.jsonl")"
  assert_contains "$out" "\"evidence\":\".seams/verify-flow/evidence/$rid.log\"" "ledger stores the evidence path"
  assert_contains "$out" '"evidence_digest":"' "ledger stores the evidence digest"

  # `seams record --show` — evidence audit: outcomes mapped to sources, digest
  # currency, and evidence integrity. Read-only.
  out="$( (cd "$repo" && "$SEAMS" record --show "$rel") 2>/dev/null )" || fail "record --show failed"
  assert_contains "$out" "# Record audit — $rel" "audit header names the artifact"
  assert_contains "$out" 'plan_review:approved' "audit lists the review record"
  assert_contains "$out" 'implementation:verified' "audit lists the verified record"
  assert_contains "$out" 'source: verifier-session:v1' "audit maps outcome to source"
  assert_contains "$out" 'artifact digest: current' "audit marks digest-current records"
  assert_contains "$out" "evidence: .seams/verify-flow/evidence/$rid.log — resolvable, digest intact" "audit verifies the evidence file"

  # Tampering with the evidence file is visible in the audit.
  printf 'tampered\n' >>"$repo/.seams/verify-flow/evidence/$rid.log"
  out="$( (cd "$repo" && "$SEAMS" record --show "$rel") 2>/dev/null )"
  assert_contains "$out" 'TAMPERED (digest mismatch)' "audit flags tampered evidence"

  # A missing evidence file is visible too.
  rm "$repo/.seams/verify-flow/evidence/$rid.log"
  out="$( (cd "$repo" && "$SEAMS" record --show "$rel") 2>/dev/null )"
  assert_contains "$out" 'MISSING (file not found)' "audit flags missing evidence"

  # --show is strictly read-only: mixing it with record options is refused.
  expect_fail "--show with --outcome" bash -c 'cd "$1" && "$2" record --show "$3" --outcome approved --source agent-session:x' _ "$repo" "$SEAMS" "$rel"
}

scenario_digest_and_staleness() {
  local repo rel out d1 d2
  repo="$(make_repo digest-flow)"; approve_master "$repo"
  rel=".seams/digest-flow/0001-CH-001-widget-plan.md"
  (cd "$repo" && printf '## Discovery\nv1\n' | "$SEAMS" plan --seam 1 --checklist CH-001 \
     --slug widget --tier 2 --title 'Widget' >/dev/null)

  # info surfaces the current digest (same sha256 the ledger binds records to).
  out="$(cd "$repo" && "$SEAMS" info 0001 2>/dev/null)"
  assert_contains "$out" 'digest:' "info surfaces current digest"
  d1="$(awk '/^digest:/{print $2}' <<<"$out")"
  [[ -n "$d1" ]] || fail "digest value missing from info"
  # No review recorded yet -> staleness flag is absent.
  assert_not_contains "$out" 'unchanged_since_review:' "no staleness flag before any review"

  # After a review, unchanged bytes read as unchanged_since_review: yes.
  record "$repo" "$rel" --outcome changes_requested --source agent-session:pr-1 --details '[blocker] fix it'
  out="$(cd "$repo" && "$SEAMS" info 0001 2>/dev/null)"
  assert_contains "$out" 'unchanged_since_review: yes' "unedited artifact matches its review digest"

  # A validated section patch flips the digest and reopens review.
  (cd "$repo" && printf '## Discovery\nv2 revised\n' | "$SEAMS" plan --seam 1 \
     --patch --section '## Discovery' >/dev/null)
  out="$(cd "$repo" && "$SEAMS" info 0001 2>/dev/null)"
  d2="$(awk '/^digest:/{print $2}' <<<"$out")"
  [[ "$d2" != "$d1" ]] || fail "digest did not change after patch"
  assert_contains "$out" 'unchanged_since_review: no' "patched artifact no longer matches its review digest"
  assert_eq "$(state_field "$repo" stage)" plan_review "patch reopens plan review"
}

scenario_author_plan_and_report() {
  local repo out plan_rel
  repo="$(make_repo author-flow)"; approve_master "$repo"
  plan_rel=".seams/author-flow/0009-CH-006-decommission-plan.md"

  # Author a plan in one pass: FM from args, body from stdin. Lands at review.
  out="$( (cd "$repo" && "$SEAMS" plan --seam 9 --checklist CH-006 --slug decommission \
      --tier 3 --title 'Decommission prod_readonly' --seam-kind implementation \
      --set plan_path=docs/plans/master.md \
      --list changed_files=infra/main.tf --list changed_files=infra/variables.tf <<'BODY'
## What changes
Remove the machinery.
BODY
  ) 2>&1 )"
  assert_contains "$out" "wrote $plan_rel (created)" "plan authored to canonical path"
  assert_contains "$out" 'stage: plan_review' "authored plan lands at plan_review"
  [[ -f "$repo/$plan_rel" ]] || fail "authored plan file missing"
  # Front matter is valid + composed from args (arrays for repeated --list).
  assert_contains "$(cat "$repo/$plan_rel")" 'seam_id: "0009"' "seam_id emitted as a quoted string"
  assert_contains "$(cat "$repo/$plan_rel")" 'tier: 3' "tier emitted as a bare int"
  assert_contains "$(cat "$repo/$plan_rel")" 'infra/variables.tf' "repeated --list built an array"
  assert_eq "$(state_field "$repo" stage)" plan_review "stage derives from authored artifact"

  # Existing file needs --overwrite.
  out="$( (cd "$repo" && printf 'x\n' | "$SEAMS" plan --seam 9 --checklist CH-006 --slug decommission --tier 3 --title T 2>&1) || true)"
  assert_contains "$out" 'already exists' "re-author without --overwrite is refused"
  assert_contains "$out" '--overwrite' "refusal names the --overwrite fix"
  # Overwrite succeeds and reopens review via the digest change.
  out="$( (cd "$repo" && printf '## New\nrevised\n' | "$SEAMS" plan --seam 9 --checklist CH-006 --slug decommission --tier 3 --title T --overwrite 2>&1) || true)"
  assert_contains "$out" 'overwritten' "--overwrite replaces the artifact"

  # Length gate: a body over the tier guideline warns (soft — file still
  # written); a body within it stays silent.
  assert_not_contains "$out" 'warning: body is' "short body gets no length warning"
  out="$( (cd "$repo" && { printf '## Long\n'; for i in $(seq 1 260); do printf 'line %d of load-bearing detail\n' "$i"; done; } | \
      "$SEAMS" plan --seam 9 --checklist CH-006 --slug decommission --tier 3 --title T --overwrite 2>&1) || true)"
  assert_contains "$out" 'warning: body is 261 nonblank lines; Tier 3 guideline is ~250' "over-guideline body warns with count and guideline"
  assert_contains "$out" 'overwritten' "length warning does not block the write"

  # Hard cap at 2x the guideline: over 500 nonblank lines (Tier 3) is refused
  # without --allow-long, and the existing artifact is left untouched.
  local before_digest; before_digest="$(shasum -a 256 "$repo/$plan_rel" | awk '{print $1}')"
  out="$( (cd "$repo" && { printf '## Huge\n'; for i in $(seq 1 520); do printf 'line %d\n' "$i"; done; } | \
      "$SEAMS" plan --seam 9 --checklist CH-006 --slug decommission --tier 3 --title T --overwrite 2>&1) || true)"
  assert_contains "$out" 'more than 2x the Tier 3 guideline' "over-hard-cap body is refused"
  assert_contains "$out" '--allow-long' "refusal names the --allow-long escape hatch"
  assert_eq "$(shasum -a 256 "$repo/$plan_rel" | awk '{print $1}')" "$before_digest" "refused write leaves the existing artifact untouched"
  # --allow-long with a reason accepts it, warns, and records the waiver.
  out="$( (cd "$repo" && { printf '## Huge\n'; for i in $(seq 1 520); do printf 'line %d\n' "$i"; done; } | \
      "$SEAMS" plan --seam 9 --checklist CH-006 --slug decommission --tier 3 --title T --overwrite --allow-long 'risk matrix spans 14 endpoints' 2>&1) || true)"
  assert_contains "$out" 'overwritten' "--allow-long permits the over-cap write"
  assert_contains "$out" 'length_waiver recorded' "over-cap accept still warns and names the waiver"
  assert_contains "$(cat "$repo/$plan_rel")" 'length_waiver: risk matrix spans 14 endpoints' "waiver reason lands in front matter"
  # An empty --allow-long reason is rejected.
  out="$( (cd "$repo" && printf 'x\n' | "$SEAMS" plan --seam 9 --checklist CH-006 --slug decommission --tier 3 --title T --overwrite --allow-long '  ' 2>&1) || true)"
  assert_contains "$out" 'non-empty reason' "blank --allow-long reason is refused"

  # Stale authoring drafts are surfaced by `seams state` and disappear when
  # cleaned up.
  : > "$repo/.seams/author-flow/.draft-0010-plan.md"
  out="$(cd "$repo" && "$SEAMS" state 2>&1)"
  assert_contains "$out" 'Stale Drafts' "stale draft section appears in state"
  assert_contains "$out" '.draft-0010-plan.md' "stale draft path listed"
  rm "$repo/.seams/author-flow/.draft-0010-plan.md"
  out="$(cd "$repo" && "$SEAMS" state 2>&1)"
  assert_not_contains "$out" 'Stale Drafts' "no stale-draft section when clean"

  # Forking a second differently-named plan for the same seam is refused.
  out="$( (cd "$repo" && printf 'x\n' | "$SEAMS" plan --seam 9 --checklist CH-006 --slug other --tier 3 --title T --overwrite 2>&1) || true)"
  assert_contains "$out" 'already has a plan' "second differently-named plan refused"

  # Invalid args are rejected before anything is written.
  out="$( (cd "$repo" && printf 'x\n' | "$SEAMS" plan --seam 9 --checklist CH-006 --slug s --tier 9 --title T 2>&1) || true)"
  assert_contains "$out" 'tier must be' "bad tier rejected"
  out="$( (cd "$repo" && printf '' | "$SEAMS" plan --seam 7 --checklist CH-002 --slug s --tier 1 --title T 2>&1) || true)"
  assert_contains "$out" 'body is empty' "empty stdin body rejected"

  # Report authoring reaches the report artifact once implementation verifies.
  ready_implementation_plan "$repo" "$plan_rel" 3
  assert_eq "$(state_field "$repo" stage)" report_write "verified plan awaits report"
  out="$( (cd "$repo" && "$SEAMS" report --seam 9 --checklist CH-006 --slug decommission \
      --tier 3 --title 'Decommission report' <<'BODY'
## What changed
Done.
BODY
  ) 2>&1 )"
  assert_contains "$out" 'wrote .seams/author-flow/0009-CH-006-decommission-report.md (created)' "report authored"
  assert_contains "$out" 'stage: report_review' "authored report lands at report_review"
}

scenario_details_required_and_surfaced() {
  local repo master out
  repo="$(make_repo details-req)"; master="$repo/docs/plans/master.md"

  # changes_requested without --details is rejected, and the error is self-
  # correcting (prints the required form so a calling agent can adapt).
  out="$(record_out "$repo" docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-1 || true)"
  assert_contains "$out" 'requires --details' "changes_requested without details is rejected"
  assert_contains "$out" '--details "<findings>"' "rejection prints the required --details form"
  assert_eq "$(state_field "$repo" stage)" master_plan_review "rejected record did not mutate state"

  # approved_with_notes is equally gated on details.
  out="$(record_out "$repo" docs/plans/master.md --outcome approved_with_notes --source agent-session:mp-rev-1 || true)"
  assert_contains "$out" 'requires --details' "approved_with_notes without details is rejected"

  # state's legal-records templates advertise the --details placeholder.
  out="$(state_out "$repo")"
  assert_contains "$out" '--outcome changes_requested --source agent-session:<reviewer-session-id> --details "<findings>"' "state template carries --details"
  assert_contains "$out" 'the notes bind the NEXT stage, never edits to this artifact' "legal records carry the notes-scope semantic"

  # With multiline details, the record stores them and state surfaces them
  # verbatim (real newlines) under Recorded Feedback.
  (cd "$repo" && "$SEAMS" record docs/plans/master.md --outcome changes_requested \
     --source agent-session:mp-rev-1 \
     --details '[blocker] Issue 1: scope too broad\n  - fix: narrow it\nIssue 2: add rationale' >/dev/null)
  out="$(state_out "$repo")"
  assert_contains "$out" '## Recorded Feedback' "state shows Recorded Feedback heading"
  assert_contains "$out" 'Issue 1: scope too broad' "feedback line 1 surfaced"
  assert_contains "$out" '  - fix: narrow it' "feedback indented line surfaced verbatim"
  assert_contains "$out" 'Issue 2: add rationale' "feedback line 3 surfaced"
  # Stored as a real multiline JSON string (escaped newline in the JSONL).
  assert_contains "$(cat "$repo/.seams/details-req/records/ledger.jsonl")" '"details":"[blocker] Issue 1: scope too broad\n  - fix: narrow it\nIssue 2: add rationale"' "ledger stores details as JSON string"

  # A clean approved takes no details and is accepted as-is.
  printf '\nRevised.\n' >>"$master"
  out="$(record_out "$repo" docs/plans/master.md --outcome approved_with_notes --source agent-session:mp-rev-2 --details 'minor: tighten wording')" \
    || fail "approved_with_notes with details should record" "$out"
  # Defined semantic: the notes bind the NEXT stage, never the approved artifact.
  assert_contains "$out" 'notes bind the NEXT stage owner' "record prints the notes-scope semantic"
  assert_contains "$out" 'should have been changes_requested' "record names the correct verdict for artifact edits"
  out="$(state_out "$repo")"
  assert_contains "$out" 'minor: tighten wording' "latest feedback replaces prior in Recorded Feedback"

  # --details - streams the feedback body from stdin (heredoc), one pass.
  printf '\nRevised again.\n' >>"$master"
  (cd "$repo" && "$SEAMS" record docs/plans/master.md --outcome changes_requested \
     --source agent-session:mp-rev-3 --details - >/dev/null <<'DETAILS'
[blocker] Streamed finding A
  nested detail: keep verbatim
[blocker] Streamed finding B
DETAILS
)
  out="$(state_out "$repo")"
  assert_contains "$out" 'Streamed finding A' "stdin details captured (line 1)"
  assert_contains "$out" '  nested detail: keep verbatim' "stdin details preserve indentation"
  assert_contains "$out" 'Streamed finding B' "stdin details captured (line 3)"

  # `seams feedback` returns the FULL round history — state shows only the
  # latest round, feedback shows every prior round with verbatim details.
  assert_not_contains "$out" 'Issue 1: scope too broad' "state shows only the latest round"
  out="$( (cd "$repo" && "$SEAMS" feedback docs/plans/master.md) 2>/dev/null )" || fail "seams feedback failed"
  assert_contains "$out" 'rounds: 3 (changes_requested, approved_with_notes, changes_requested)' "feedback counts every round"
  assert_contains "$out" 'Issue 1: scope too broad' "round 1 details preserved"
  assert_contains "$out" 'minor: tighten wording' "round 2 details preserved"
  assert_contains "$out" 'Streamed finding A' "round 3 details preserved"
  assert_contains "$out" '## Round 1 — changes_requested (master-plan-reviewer' "rounds carry role attribution"
  assert_contains "$out" 'artifact-at-recording: earlier revision' "stale rounds marked as earlier revisions"
  assert_contains "$out" 'artifact-at-recording: current bytes' "the current round is marked digest-current"

  # Artifacts with no verdicts yet report that plainly.
  out="$( (cd "$repo" && "$SEAMS" feedback .seams/details-req/../../docs/plans/master.md) 2>&1 )" || fail "feedback path canonicalization failed"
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

  # Publication gate: the approved plan routes to the base-PR lifecycle —
  # commit the plan document, then open the issue-titled base PR.
  assert_eq "$(state_field "$repo" phase)" base_pr "approved master routes to base-PR publication"
  assert_eq "$(state_field "$repo" stage)" commit "approved master awaits the plan commit"
  out="$(state_out "$repo")"
  assert_contains "$out" "base PR" "next action names the base PR"
  assert_contains "$out" "master-plan (base PR) commit" "legal records use master-plan commit wording"
  record "$repo" docs/plans/master.md --outcome committing --source agent-session:gh-0
  assert_eq "$(state_field "$repo" stage)" commit_reconcile "master-plan commit intent is durable"
  checksum="$(checkpoint_commit "$repo" 'docs: master plan')"
  record "$repo" docs/plans/master.md --outcome committed --source "commit:$checksum"
  assert_eq "$(state_field "$repo" stage)" handoff "recorded master-plan commit routes base-PR handoff"
  out="$(state_out "$repo")"
  assert_contains "$out" "issue-titled base PR" "handoff next action names the issue-titled base PR"
  record "$repo" docs/plans/master.md --outcome complete --source pr:1
  assert_eq "$(state_field "$repo" phase)" seams_in_progress "published master phase"
  assert_eq "$(state_field "$repo" stage)" fresh_seam "published master fresh seam"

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

  # Smuggled lifecycle fields also make the artifact lint-dirty, and review
  # verdicts at the gate require a lint-clean artifact (#62).
  expect_record_fail "review verdict on lint-dirty artifact" "$repo" docs/plans/master.md \
    --outcome approved --source agent-session:mp-rev-9
  yq --front-matter=process -i 'del(.review_verdict) | del(.human_approval) | del(.status)' "$repo/docs/plans/master.md"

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
  assert_eq "$(state_field "$repo" stage)" implementation_revision "report edit alone no longer reopens review (FR-15)"
  expect_record_fail "re-review blocked before repair verification" "$repo" "$rel" --outcome approved --source agent-session:rr-2
  expect_record_fail "repair verified requires evidence" "$repo" "$rel" --outcome verified --source verifier-session:ver-2
  local rid; rid="$(capture_repair "$repo")"
  expect_record_fail "repair verified requires verifier source" "$repo" "$rel" --outcome verified --source agent-session:x --evidence "$rid"
  record "$repo" "$rel" --outcome verified --source verifier-session:ver-2 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "fresh verified re-legalizes review"
  out="$(tail -1 "$repo/.seams/report-flow/records/ledger.jsonl")"
  assert_contains "$out" '"record":"implementation"' "repair verification ledger record"
  assert_contains "$out" "\"evidence\":\".seams/report-flow/evidence/$rid.log\"" "repair verification evidence path"
  assert_contains "$out" '"evidence_digest":"' "repair verification evidence digest"
  assert_contains "$out" '"role":"seam-verifier"' "repair verification role"
  record "$repo" "$rel" --outcome changes_requested --target report --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" report_revision "report target routes reporter"
  # Split digest binding (issue #60): a report-only prose edit re-enters review
  # but never stales the repair verification — verified binds the code tree.
  printf '\nReport-only fix.\n' >>"$report"
  assert_eq "$(state_field "$repo" stage)" report_review "in-round report edit re-enters review without re-staling the repair verification (#60)"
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
  expect_record_fail "post-commit re-review blocked before verification" "$repo" "$rel" --outcome approved --source agent-session:rr-1
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:ver-4 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "post-commit repair verified returns to review"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-1
  expect_record_fail "handoff needs structured pr evidence" "$repo" "$rel" --outcome complete --source "all checks green"
  record "$repo" "$rel" --outcome complete --source pr:https://github.com/acme/x/pull/99
  assert_eq "$(state_field "$repo" stage)" fresh_seam "complete handoff ships seam"
  out="$(progress "$repo")"; assert_contains "$out" '## Shipped (1 committed)' "complete handoff shipped"
  expect_record_fail "supersede completed handoff" "$repo" "$rel" --outcome superseded --source agent-session:coord-1

  # A shipped seam can be reopened only by an explicit changes_requested record.
  record "$repo" "$rel" --outcome changes_requested --target implementation --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" implementation_revision "reopened shipped seam"
  out="$(progress "$repo")"; assert_contains "$out" '(reopened post-handoff)' "progress marks post-handoff rework"
  out="$(cd "$repo" && "$SEAMS" info 0001 2>/dev/null)"
  assert_contains "$out" 'reopened:' "info surfaces the post-handoff reopen"
  expect_record_fail "shipped re-review blocked before verification" "$repo" "$rel" --outcome approved --source agent-session:rr-1
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:ver-5 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "shipped repair verified returns to review"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-1
  record "$repo" "$rel" --outcome complete --source pr:99

  # Post-handoff HUMAN rework: a gh:-sourced PR review reopens the shipped seam
  # as a post_handoff_review record attributed to a human — previously this
  # rework had no record type and was invisible to progress.
  out="$(record_out "$repo" "$rel" --outcome started --source agent-session:x || true)"
  assert_contains "$out" 'gh:<pr-review-url>' "complete stage offers the human post-handoff record"
  record "$repo" "$rel" --outcome changes_requested --target implementation \
    --source gh:https://github.com/acme/x/pull/99#pullrequestreview-7 --details 'human: retry loop drops the last attempt'
  assert_eq "$(state_field "$repo" stage)" implementation_revision "gh review reopens the shipped seam"
  out="$(tail -1 "$repo/.seams/report-flow/records/ledger.jsonl")"
  assert_contains "$out" '"record":"post_handoff_review"' "ledger stores the post-handoff record type"
  assert_contains "$out" '"role":"human"' "post-handoff review is attributed to the human"
  out="$(progress "$repo")"; assert_contains "$out" '(reopened post-handoff)' "human rework is visible in progress"
  expect_record_fail "human post-handoff re-review blocked before verification" "$repo" "$rel" --outcome approved --source agent-session:rr-1
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:ver-6 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "human post-handoff repair verified returns to review"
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

scenario_report_blocked_recovery() {
  local repo report rel prel rid
  repo="$(make_repo report-unblock)"; approve_master "$repo"
  write_plan "$repo" 0001 1 >/dev/null; prel=".seams/report-unblock/0001-CH-001-scenario-plan.md"
  ready_implementation_plan "$repo" "$prel" 1
  report="$(write_report "$repo" 0001 1)"; rel=".seams/report-unblock/0001-CH-001-scenario-report.md"
  assert_eq "$(state_field "$repo" stage)" report_review "healthy seam sits at report review"

  # Issue #82 occurrence 2: any staged code change during report review stales
  # every verified record. Before the fix this stranded the seam — the report
  # offered only supersede while the plan sat plan_locked with zero legal
  # records, so record --show's own remediation (record a fresh verified) was
  # unreachable and the report artifact path had to be burned.
  printf 'fn added_after_review() {}\n' >"$repo/extra.rs"
  git -C "$repo" add extra.rs
  assert_eq "$(state_field "$repo" stage)" report_blocked "tree change during report review blocks the report"
  expect_record_fail "blocked report refuses review verdicts" "$repo" "$rel" --outcome approved --source agent-session:rr-9

  # The escape hatch is fresh evidence on the plan: unsupported report ⇒ plan
  # unlocked (one hinge), so the fresh tree-bound verified is legal exactly
  # where record --show points.
  rid="$(capture_repair "$repo")"
  record "$repo" "$prel" --outcome verified --source verifier-session:ver-82 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "fresh verified returns the report to review, history intact"

  # Supported report ⇒ plan locked again; the seam proceeds normally.
  expect_record_fail "recovered report re-locks plan" "$repo" "$prel" --outcome changes_requested --source agent-session:pr-9
  record "$repo" "$rel" --outcome approved --source agent-session:rr-9
  assert_eq "$(state_field "$repo" stage)" commit "recovered seam proceeds to commit"
}

scenario_fr15_repair_reverification() {
  local repo plan report rel prel out rid rid2 ledger n before after commit_sha

  # Tier 1: the blocked stage advertises only fresh verified (+ evidence) and supersede.
  repo="$(make_repo fr15-gate)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; prel=".seams/fr15-gate/0001-CH-001-scenario-plan.md"
  ready_implementation_plan "$repo" "$prel" 1
  report="$(write_report "$repo" 0001 1)"; rel=".seams/fr15-gate/0001-CH-001-scenario-report.md"
  ledger="$repo/.seams/fr15-gate/records/ledger.jsonl"
  record "$repo" "$rel" --outcome changes_requested --target implementation \
    --source agent-session:rr-1 --details 'impl finding r1'
  assert_eq "$(state_field "$repo" stage)" implementation_revision "FR-15 round 1 blocks review"
  expect_record_fail "blocked approved" "$repo" "$rel" --outcome approved --source agent-session:rr-2
  expect_record_fail "blocked approved_with_notes" "$repo" "$rel" --outcome approved_with_notes \
    --source agent-session:rr-2 --details 'notes for the next stage'
  expect_record_fail "blocked implementation finding retry" "$repo" "$rel" --outcome changes_requested \
    --target implementation --source agent-session:rr-2 --details 'second impl finding while blocked'
  expect_record_fail "blocked report finding" "$repo" "$rel" --outcome changes_requested \
    --target report --source agent-session:rr-2 --details 'report wording nit'
  out="$(record_out "$repo" "$rel" --outcome approved --source agent-session:rr-2 || true)"
  assert_eq "$(grep -c '^  seams record ' <<<"$out")" 2 "blocked stage exact legal record count"
  grep -Fxq "  seams record $rel --outcome verified --source verifier-session:<verifier-session-id> --evidence <seams-verify-run-id>" <<<"$out" \
    || fail "blocked stage missing exact repair verification command"
  grep -Fxq "  seams record $rel --outcome superseded --source agent-session:<coordinator-session-id>" <<<"$out" \
    || fail "blocked stage missing exact supersede command"
  assert_contains "$(state_out "$repo")" 'records a fresh verified with --evidence on the report' "FR-15 next action"

  # Round 2 must append both a new finding and a new verified fact even though
  # the round-1 report digest and implementation fact remain current.
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:v1 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "round 1 fresh verification opens review"
  n="$(wc -l <"$ledger" | tr -d ' ')"
  record "$repo" "$rel" --outcome changes_requested --target implementation \
    --source agent-session:rr-3 --details 'impl finding r2'
  assert_eq "$(wc -l <"$ledger" | tr -d ' ')" "$((n + 1))" "round 2 finding appends"
  assert_eq "$(state_field "$repo" stage)" implementation_revision "round 2 reopens verification gate"
  n="$(wc -l <"$ledger" | tr -d ' ')"; rid2="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:v2 --evidence "$rid2"
  assert_eq "$(wc -l <"$ledger" | tr -d ' ')" "$((n + 1))" "round 2 verification appends"
  assert_eq "$(state_field "$repo" stage)" report_review "round 2 verification returns to review"

  # A genuinely new report finding appends during the fresh phase; its exact
  # retry remains the ordinary restart-safe no-op because no replay fact changes.
  n="$(wc -l <"$ledger" | tr -d ' ')"
  record "$repo" "$rel" --outcome changes_requested --target report \
    --source agent-session:rr-nop --details 'wording nit'
  assert_eq "$(state_field "$repo" stage)" report_revision "fresh-phase report finding routes reporter"
  assert_eq "$(wc -l <"$ledger" | tr -d ' ')" "$((n + 1))" "new fresh-phase report finding appends"
  n="$(wc -l <"$ledger" | tr -d ' ')"
  out="$(record_out "$repo" "$rel" --outcome changes_requested --target report \
    --source agent-session:rr-nop --details 'wording nit')"
  assert_contains "$out" 'already recorded' "fresh-phase exact report finding retry no-ops"
  assert_eq "$(wc -l <"$ledger" | tr -d ' ')" "$n" "fresh-phase exact retry leaves ledger unchanged"

  # Tier 3 human-triggered repair always restarts the full reviewer→human chain.
  repo="$(make_repo fr15-tier-three)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 3)"; prel=".seams/fr15-tier-three/0001-CH-001-scenario-plan.md"
  ready_implementation_plan "$repo" "$prel" 3
  report="$(write_report "$repo" 0001 3)"; rel=".seams/fr15-tier-three/0001-CH-001-scenario-report.md"
  ledger="$repo/.seams/fr15-tier-three/records/ledger.jsonl"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-t3
  assert_eq "$(state_field "$repo" stage)" report_human_review "Tier 3 reaches initial human gate"
  record "$repo" "$rel" --outcome changes_requested --target implementation \
    --source discuss-session:d1 --details 'human impl finding'
  assert_eq "$(state_field "$repo" stage)" implementation_revision "human implementation finding blocks review"
  expect_record_fail "stale prior reviewer approval cannot bypass repair gate" "$repo" "$rel" \
    --outcome approved --source agent-session:rr-t3
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:t3-v1 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "human-triggered repair returns to fresh reviewer"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-t4
  assert_eq "$(state_field "$repo" stage)" report_human_review "fresh reviewer retirement re-gates human"
  n="$(wc -l <"$ledger" | tr -d ' ')"
  record "$repo" "$rel" --outcome changes_requested --target implementation \
    --source discuss-session:d2 --details 'human finding r2'
  assert_eq "$(wc -l <"$ledger" | tr -d ' ')" "$((n + 1))" "second human implementation finding appends"
  assert_eq "$(state_field "$repo" stage)" implementation_revision "second human finding reopens gate"
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:t3-v2 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "second human repair returns to reviewer"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-t5
  assert_eq "$(state_field "$repo" stage)" report_human_review "second fresh reviewer approval reaches human"
  record "$repo" "$rel" --outcome approved --source discuss-session:d3
  assert_eq "$(state_field "$repo" stage)" commit "second fresh human approval reaches commit"
  record "$repo" "$rel" --outcome committing --source agent-session:gh-t3
  commit_sha="$(checkpoint_commit "$repo" 'fr15 tier 3')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  assert_eq "$(state_field "$repo" stage)" handoff "Tier 3 repair commit reaches handoff"

  # Retirement prevents later report-only edits from spuriously re-firing FR-15.
  record "$repo" "$rel" --outcome changes_requested --target report \
    --source agent-session:rr-t6 --details 'report wording only'
  assert_eq "$(state_field "$repo" stage)" report_revision "retired repair permits report-only revision"
  printf '\nLater report wording fix.\n' >>"$report"
  assert_eq "$(state_field "$repo" stage)" report_review "retired repair ignores stale verification"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-t7
  assert_eq "$(state_field "$repo" stage)" report_human_review "later report edit re-gates human"
  record "$repo" "$rel" --outcome approved --source discuss-session:d4
  assert_eq "$(state_field "$repo" stage)" handoff "later report-only round returns to handoff"

  # Reviewer-triggered repair after a prior human approval must clear that old
  # human fact when the fresh reviewer approval retires the repair round.
  record "$repo" "$rel" --outcome changes_requested --target implementation \
    --source agent-session:rr-t8 --details 'reviewer impl finding after human approval'
  assert_eq "$(state_field "$repo" stage)" implementation_revision "reviewer repair after human approval blocks"
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:t3-v3 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "reviewer-triggered repair returns to reviewer"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-t9
  assert_eq "$(state_field "$repo" stage)" report_human_review "fresh retirement invalidates prior human approval"
  n="$(wc -l <"$ledger" | tr -d ' ')"
  record "$repo" "$rel" --outcome approved --source discuss-session:d5
  assert_eq "$(wc -l <"$ledger" | tr -d ' ')" "$((n + 1))" "fresh human approval appends after reset"
  assert_eq "$(state_field "$repo" stage)" handoff "fresh human approval returns repaired seam to handoff"

  # Both reviewer approval outcomes retire an open fresh round.
  repo="$TMP_ROOT/fr15-gate"; rel=".seams/fr15-gate/0001-CH-001-scenario-report.md"
  report="$repo/$rel"; ledger="$repo/.seams/fr15-gate/records/ledger.jsonl"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-1
  assert_eq "$(state_field "$repo" stage)" commit "approved retires repair round"
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  commit_sha="$(checkpoint_commit "$repo" 'fr15 tier 1')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  assert_eq "$(state_field "$repo" stage)" handoff "approved retirement commits before report follow-up"
  record "$repo" "$rel" --outcome changes_requested --target report \
    --source agent-session:rr-4 --details 'report wording'
  assert_eq "$(state_field "$repo" stage)" report_revision "approved retirement keeps report follow-up out of FR-15"
  printf '\nRetired-round report fix.\n' >>"$report"
  assert_eq "$(state_field "$repo" stage)" report_review "retired-round edit returns to review"
  record "$repo" "$rel" --outcome approved --source agent-session:rr-4
  assert_eq "$(state_field "$repo" stage)" handoff "post-commit report approval returns to handoff"

  record "$repo" "$rel" --outcome changes_requested --target implementation \
    --source agent-session:rr-5 --details 'post-commit impl finding'
  assert_eq "$(state_field "$repo" stage)" implementation_revision "approved_with_notes path opens FR-15"
  rid="$(capture_repair "$repo")"
  record "$repo" "$rel" --outcome verified --source verifier-session:v3 --evidence "$rid"
  assert_eq "$(state_field "$repo" stage)" report_review "approved_with_notes path reaches review"
  record "$repo" "$rel" --outcome approved_with_notes --source agent-session:rr-5 \
    --details 'notes bind the github stage'
  assert_eq "$(state_field "$repo" stage)" handoff "approved_with_notes retires repair round"
  record "$repo" "$rel" --outcome changes_requested --target report \
    --source agent-session:rr-6 --details 'more wording'
  assert_eq "$(state_field "$repo" stage)" report_revision "approved_with_notes retirement keeps report follow-up out of FR-15"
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

# `seams matter --check` — validate-only front-matter lint (issue #7 ask.jsonl:
# 'How can I validate required seam-plan front matter without writing it?').
# Mechanical/format bounces become a lint run instead of a review round.
scenario_matter_check() {
  local repo out plan
  repo="$(make_repo matter-check)"

  # A CLI-authored plan and the fixture master plan both lint clean.
  plan="$(write_plan "$repo" 0001 1)"
  out="$( (cd "$repo" && "$SEAMS" matter --check docs/plans/master.md "$plan") 2>&1 )" || fail "clean artifacts must pass --check" "$out"
  assert_contains "$out" "ok" "clean artifact reports ok"
  assert_not_contains "$out" "FAIL" "clean artifacts produce no findings"

  # Unclosed front matter fails.
  printf -- '---\nartifact: seam_plan\n# no closing fence\n' >"$repo/.seams/matter-check/0002-CH-001-broken-plan.md"
  out="$( (cd "$repo" && "$SEAMS" matter --check .seams/matter-check/0002-CH-001-broken-plan.md) 2>&1 )" && fail "unclosed front matter must fail --check"
  assert_contains "$out" "close with a matching" "unclosed fence is named"

  # Missing/invalid identity fields fail with one finding each.
  cat >"$repo/.seams/matter-check/0003-CH-001-bad-plan.md" <<'BAD'
---
artifact: seam_plan
issue: matter-check
seam_id: "12"
title: "Bad plan"
tier: 9
checklist_ids: ["bogus id"]
seam_kind: exploratory
---
# Bad
BAD
  out="$( (cd "$repo" && "$SEAMS" matter --check .seams/matter-check/0003-CH-001-bad-plan.md) 2>&1 )" && fail "invalid identity fields must fail --check"
  assert_contains "$out" "invalid or missing tier '9'" "tier finding"
  assert_contains "$out" "seam_id must be a zero-padded 4-digit id" "seam_id finding"
  assert_contains "$out" "must look like CH-001" "checklist id finding"
  assert_contains "$out" "invalid seam_kind 'exploratory'" "seam_kind finding"

  # Lifecycle fields smuggled into front matter are flagged.
  yq --front-matter=process -i '.status = "approved" | .review_verdict = "approve"' "$plan"
  out="$( (cd "$repo" && "$SEAMS" matter --check "$plan") 2>&1 )" && fail "lifecycle fields must fail --check"
  assert_contains "$out" "lifecycle field 'status:'" "status flagged"
  assert_contains "$out" "lifecycle field 'review_verdict:'" "review_verdict flagged"

  # The lint never writes: bytes identical before/after a failing check.
  local sum_before sum_after
  sum_before="$(shasum "$plan")"
  ( (cd "$repo" && "$SEAMS" matter --check "$plan") >/dev/null 2>&1 || true )
  sum_after="$(shasum "$plan")"
  assert_eq "$sum_after" "$sum_before" "--check never mutates the artifact"
}

# Handoff completion is bound to the live PR head (issue #7: 'Handoff evidence
# is syntactic'). With verification on, `complete --source pr:N` must resolve
# to an OPEN/MERGED PR whose head contains the recorded seam commit; the
# observed head SHA is stored in the record. Unverified (SEAMS_PR_VERIFY=off)
# completions are visible as a null sha.
# `seams roll-check`: is now an interruption-free moment to end the coordinator
# session so `seams work` can relaunch it with a fresh context?
#
# The safe point is a pushed seam whose PR is open (stage: handoff). There the
# code is committed, every specialist has finished, and the only outstanding
# work is a CI wait the coordinator already recovers on a cold start. Every
# other state must fail closed: rolling at a human gate would strand a live
# /discuss session, which has no recovery path.
scenario_roll_check() {
  local repo plan rel commit_sha out
  repo="$(make_repo roll-check)"

  # roll-check exits 1 when it is not safe, which is a normal result here, so
  # both helpers must swallow it or `set -e` aborts the suite.
  roll() { (cd "$repo" && PATH="$GH_STUB_BIN:$PATH" "$SEAMS" roll-check --json "$@" 2>/dev/null) || true; }
  roll_rc() {
    local rc=0
    (cd "$repo" && PATH="$GH_STUB_BIN:$PATH" "$SEAMS" roll-check >/dev/null 2>&1) || rc=$?
    printf '%s' "$rc"
  }
  roll_field() { yq -p json -oy -r ".$2" <<<"$1"; }

  # Before the master plan is approved there is no seam work to resume.
  out="$(roll)"
  assert_eq "$(roll_field "$out" safe)" false "roll-check refuses outside seams_in_progress"
  assert_contains "$out" "not seams_in_progress" "refusal names the phase"
  assert_eq "$(roll_rc)" 1 "unsafe roll-check exits non-zero"

  approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1 plan_only)"; rel=".seams/roll-check/0001-CH-001-scenario-plan.md"

  # Mid-seam, before the code is committed: nothing is recoverable yet.
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  out="$(roll)"
  assert_eq "$(roll_field "$out" safe)" false "roll-check refuses mid-seam"
  assert_contains "$out" "not handoff" "mid-seam refusal names the stage"

  record "$repo" "$rel" --outcome verified --source agent-session:planner-1
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  commit_sha="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  assert_eq "$(state_field "$repo" stage)" handoff "seam reaches handoff"

  # At handoff but the PR is not open yet: a cold start could not find it, so
  # rolling here would strand the seam. This is the push/PR window.
  out="$(GH_PR_LIST_NUMBER= roll)"
  assert_eq "$(roll_field "$out" safe)" false "roll-check refuses at handoff before the PR exists"
  assert_contains "$out" "no associated PR" "pre-PR refusal names the cause"

  # Handoff with the PR open: the one safe point.
  out="$(GH_PR_LIST_NUMBER=77 roll)"
  assert_eq "$(roll_field "$out" safe)" true "roll-check allows handoff with an open PR"
  assert_eq "$(roll_field "$out" pr)" 77 "payload carries the PR number"
  assert_eq "$(roll_field "$out" stage)" handoff "payload carries the stage"
  assert_eq "$(roll_field "$out" sentinel)" .seams/.session-roll "payload carries the sentinel path"
  assert_eq "$(GH_PR_LIST_NUMBER=77 roll_rc)" 0 "safe roll-check exits zero"

  # Once the handoff completes the seam is shipped and the stage leaves handoff;
  # the next safe point is the next seam's, not this one.
  record "$repo" "$rel" --outcome complete --source pr:77
  assert_eq "$(state_field "$repo" stage)" fresh_seam "handoff completes"
  out="$(GH_PR_LIST_NUMBER=77 roll)"
  assert_eq "$(roll_field "$out" safe)" false "roll-check refuses after the handoff completes"
  assert_contains "$out" "not handoff" "post-handoff refusal names the stage"

  # A finished session must not be relaunched. `set done=true` is refused while
  # a seam is incomplete, so this is only reachable once the seam has shipped.
  (cd "$repo" && "$SEAMS" set done true >/dev/null 2>&1) \
    || fail "set done true should succeed once the seam has shipped"
  out="$(GH_PR_LIST_NUMBER=77 roll)"
  assert_eq "$(roll_field "$out" safe)" false "roll-check refuses once the session is done"
  assert_contains "$out" "done" "done refusal names the cause"

  unset -f roll roll_rc roll_field
  echo "ok: roll-check allows only a pushed seam with an open PR"
}

scenario_handoff_pr_binding() {
  local repo plan rel out commit_sha head ledger
  repo="$(make_repo pr-binding)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1 plan_only)"; rel=".seams/pr-binding/0001-CH-001-scenario-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$rel" --outcome verified --source agent-session:planner-1
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  commit_sha="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  assert_eq "$(state_field "$repo" stage)" handoff "binding scenario reaches handoff"
  commit_sha="$(git -C "$repo" rev-parse HEAD)"

  # Unresolvable PR: recording must fail.
  out="$(GH_STUB_FAIL=1 GH_PR_STATE=OPEN GH_PR_HEAD="$commit_sha" record_verified "$repo" "$rel" --outcome complete --source pr:77)" \
    && fail "handoff with unresolvable PR must fail"
  assert_contains "$out" "cannot verify" "unresolvable PR names the failure"

  # Closed PR: recording must fail.
  out="$(GH_PR_STATE=CLOSED GH_PR_HEAD="$commit_sha" record_verified "$repo" "$rel" --outcome complete --source pr:77)" \
    && fail "handoff against a CLOSED PR must fail"
  assert_contains "$out" "closed_only" "closed PR names the failure"

  # PR head that does not contain the recorded seam commit: remote range proof
  # fails even though no local fetch of that head is required.
  out="$(GH_PR_STATE=OPEN GH_PR_HEAD=0123456789abcdef0123456789abcdef01234567 GH_HEAD_COMPARE_STATUS=diverged record_verified "$repo" "$rel" --outcome complete --source pr:77)" \
    && fail "handoff against a foreign PR head must fail"
  assert_contains "$out" "no_matching_pr_range" "foreign head names the range-proof failure"

  # PR head == recorded commit: succeeds and the record stores the head SHA.
  out="$(GH_PR_STATE=OPEN GH_PR_HEAD="$commit_sha" record_verified "$repo" "$rel" --outcome complete --source pr:77)" \
    || fail "verified handoff should succeed" 
  assert_eq "$(state_field "$repo" stage)" fresh_seam "verified handoff ships the seam"
  ledger="$repo/.seams/pr-binding/records/ledger.jsonl"
  assert_eq "$(tail -1 "$ledger" | yq -p json -oy -r '.sha')" "$commit_sha" "handoff record is bound to the PR head SHA"

  # PR head *descends from* the recorded commit (fixup pushed after commit).
  repo="$(make_repo pr-binding-descend)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1 plan_only)"; rel=".seams/pr-binding-descend/0001-CH-001-scenario-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$rel" --outcome verified --source agent-session:planner-1
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  commit_sha="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  git -C "$repo" commit -q --allow-empty -m 'ci fixup'
  head="$(git -C "$repo" rev-parse HEAD)"
  GH_PR_STATE=OPEN GH_PR_HEAD="$head" record_verified "$repo" "$rel" --outcome complete --source pr:78 >/dev/null \
    || fail "handoff with a descendant PR head should succeed"
  ledger="$repo/.seams/pr-binding-descend/records/ledger.jsonl"
  assert_eq "$(tail -1 "$ledger" | yq -p json -oy -r '.sha')" "$head" "descendant handoff stores the observed head"

  # Unverified completion (SEAMS_PR_VERIFY=off) is visible: sha is null.
  repo="$(make_repo pr-binding-off)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1 plan_only)"; rel=".seams/pr-binding-off/0001-CH-001-scenario-plan.md"
  record "$repo" "$rel" --outcome approved --source agent-session:plan-rev-1
  record "$repo" "$rel" --outcome verified --source agent-session:planner-1
  record "$repo" "$rel" --outcome committing --source agent-session:gh-1
  commit_sha="$(checkpoint_commit "$repo" 'seam 0001')"
  record "$repo" "$rel" --outcome committed --source "commit:$commit_sha"
  record "$repo" "$rel" --outcome complete --source pr:79
  ledger="$repo/.seams/pr-binding-off/records/ledger.jsonl"
  assert_eq "$(tail -1 "$ledger" | yq -p json -oy -r '.sha')" "null" "unverified handoff is visible as a null sha"
}

# Commit-anchored handoff resolution. The principal regression is a checkout
# branch that would lead `gh pr list --head` to stale/base PR #1339 while the
# recorded seam commit is actually owned by PR #1340. Discovery must use the
# commit endpoint and immutable head/base compare ranges, never the branch.
scenario_handoff_resolver() {
  local repo rel commit head stale base owner_base inherited_head inherited_base branch
  local prs associated compare log out rc ledger_before ledger_after text

  repo="$(make_repo handoff-resolver)"
  IFS=$'\t' read -r rel commit <<<"$(prepare_plan_only_handoff "$repo")"
  branch="$(git -C "$repo" branch --show-current)"
  stale=1111111111111111111111111111111111111111
  head=2222222222222222222222222222222222222222
  base=3333333333333333333333333333333333333333
  owner_base=4444444444444444444444444444444444444444
  prs="$TMP_ROOT/handoff-prs.json"; associated="$TMP_ROOT/handoff-associated.json"
  compare="$TMP_ROOT/handoff-compare.tsv"; log="$TMP_ROOT/handoff-gh.log"
  printf '[%s,%s]\n' \
    "$(pr_candidate_json 1339 OPEN "$stale" "$base" "$branch" main)" \
    "$(pr_candidate_json 1340 OPEN "$head" "$owner_base" "$branch" main)" >"$prs"
  printf '[%s]\n' "$(pr_candidate_json 1340 OPEN "$head" "$owner_base" "$branch" main)" >"$associated"
  printf '%s\t%s\t%s\n' "$commit" "$stale" diverged >"$compare"
  printf '%s\t%s\t%s\n' "$commit" "$head" ahead >>"$compare"
  printf '%s\t%s\t%s\n' "$commit" "$owner_base" behind >>"$compare"
  : >"$log"

  rc=0
  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_COMMIT_NOT_FOUND=1 "$SEAMS" handoff --json 2>/dev/null)" || rc=$?
  assert_eq "$rc" 1 "confirmed unpublished commit exits 1"
  assert_eq "$(yq -p json -oy -r '.reason_code' <<<"$out")" commit_not_published "explicit missing-commit diagnostic routes publication"
  assert_eq "$(yq -p json -oy -r '.publication_required' <<<"$out")" true "unpublished commit requires publication"
  rc=0
  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_GENERIC_404=1 "$SEAMS" handoff --json 2>/dev/null)" || rc=$?
  assert_eq "$rc" 1 "generic 404 exits 1"
  assert_eq "$(yq -p json -oy -r '.routing_status' <<<"$out")" resolution_unavailable "generic 404 may conceal auth and stays unknown"
  assert_eq "$(yq -p json -oy -r '.publication_required' <<<"$out")" false "generic 404 never routes publication"

  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" GH_STUB_LOG="$log" "$SEAMS" handoff --json 2>/dev/null)" \
    || fail "range-owning PR should resolve" "$out"
  assert_eq "$(yq -p json -oy -r '.schema' <<<"$out")" seams.handoff.v1 "handoff schema"
  assert_eq "$(yq -p json -oy -r '.routing_status' <<<"$out")" watch_ready "seam OPEN route"
  assert_eq "$(yq -p json -oy -r '.pr.number' <<<"$out")" 1340 "stale branch PR is not selected"
  assert_eq "$(yq -p json -oy -r '.recorded_commit' <<<"$out")" "$commit" "full ledger SHA is identity"
  assert_eq "$(yq -p json -oy -r '.watch_ready' <<<"$out")" true "seam is watch-ready"
  assert_eq "$(yq -p json -oy -r '.record_ready' <<<"$out")" false "seam is not base record-ready"
  assert_eq "$(yq -p json -oy -r '.roll_safe' <<<"$out")" true "open seam owner is roll-safe"
  printf '%s' "$out" | yq -p json -e '
    (keys | length == 20) and
    (.schema | tag == "!!str") and (.resolved | tag == "!!bool") and
    (.reason_code | tag == "!!str") and (.reason | tag == "!!str") and
    (.routing_status | tag == "!!str") and (.phase | tag == "!!str") and
    (.stage | tag == "!!str") and (.seam | tag == "!!str") and
    (.artifact | tag == "!!str") and (.artifact_kind | tag == "!!str") and
    (.recorded_commit | test("^[0-9a-f]{40}$")) and
    (.checkout_branch | tag == "!!str") and
    (.publication_required | tag == "!!bool") and (.watch_ready | tag == "!!bool") and
    (.record_ready | tag == "!!bool") and (.roll_safe | tag == "!!bool") and
    (.pr.number | tag == "!!int") and (.candidates | tag == "!!seq") and
    (.next_action | tag == "!!str") and (.record_command | tag == "!!str")
  ' >/dev/null || fail "seams.handoff.v1 key/type contract changed" "$out"
  assert_contains "$(cat "$log")" "repos/acme/x/commits/$commit/pulls" "discovery uses commit association endpoint"
  assert_not_contains "$(cat "$log")" "pr list --head" "handoff never performs branch PR discovery"

  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" "$SEAMS" roll-check --json 2>/dev/null)" \
    || fail "range-proven owner should make roll safe" "$out"
  assert_eq "$(yq -p json -oy -r '.safe' <<<"$out")" true "roll-check shares resolver"
  assert_eq "$(yq -p json -oy -r '.pr' <<<"$out")" 1340 "roll-check selects owner, not stale branch PR"
  printf '%s' "$out" | yq -p json -e '
    .schema == "seams.roll-check.v1" and (.safe | tag == "!!bool") and
    (.reason | tag == "!!str") and (.phase | tag == "!!str") and
    (.stage | tag == "!!str") and (.seam | tag == "!!str") and
    (.branch | tag == "!!str") and (.pr | tag == "!!str") and
    (.sentinel | tag == "!!str")
  ' >/dev/null || fail "roll-check v1 field types changed" "$out"

  ledger_before="$(grep -c '"record":"handoff"' "$repo/.seams/handoff-resolver/records/ledger.jsonl")"
  out="$(GH_PRS_FILE="$prs" GH_COMPARE_FILE="$compare" record_verified "$repo" "$rel" --outcome complete --source pr:1339)" \
    && fail "explicit stale/base PR must fail range ownership"
  assert_contains "$out" no_matching_pr_range "explicit stale PR failure is range-based"
  ledger_after="$(grep -c '"record":"handoff"' "$repo/.seams/handoff-resolver/records/ledger.jsonl")"
  assert_eq "$ledger_after" "$ledger_before" "rejected explicit PR appends no handoff row"
  GH_PRS_FILE="$prs" GH_COMPARE_FILE="$compare" record_verified "$repo" "$rel" --outcome complete --source pr:1340 >/dev/null \
    || fail "explicit range-owning descendant PR should record"
  assert_eq "$(tail -1 "$repo/.seams/handoff-resolver/records/ledger.jsonl" | yq -p json -oy -r '.sha')" "$head" "record binds remote descendant head without local fetch"

  # A later stacked PR inherits the seam commit through its base. Its head
  # contains C, but its base also contains C, so it must not create ambiguity.
  repo="$(make_repo handoff-stacked)"
  IFS=$'\t' read -r rel commit <<<"$(prepare_plan_only_handoff "$repo")"
  head=5555555555555555555555555555555555555555
  owner_base=6666666666666666666666666666666666666666
  inherited_head=7777777777777777777777777777777777777777
  inherited_base="$head"
  prs="$TMP_ROOT/stacked-prs.json"; associated="$TMP_ROOT/stacked-associated.json"; compare="$TMP_ROOT/stacked-compare.tsv"
  printf '[%s,%s]\n' \
    "$(pr_candidate_json 1340 OPEN "$head" "$owner_base")" \
    "$(pr_candidate_json 1341 OPEN "$inherited_head" "$inherited_base")" >"$prs"
  cp "$prs" "$associated"
  printf '%s\t%s\t%s\n' "$commit" "$head" ahead >"$compare"
  printf '%s\t%s\t%s\n' "$commit" "$owner_base" behind >>"$compare"
  printf '%s\t%s\t%s\n' "$commit" "$inherited_head" ahead >>"$compare"
  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" "$SEAMS" handoff --json 2>/dev/null)" \
    || fail "owner plus inherited stack PR should resolve owner" "$out"
  assert_eq "$(yq -p json -oy -r '.pr.number' <<<"$out")" 1340 "base-containing stacked PR rejected"
  assert_eq "$(yq -p json -oy -r '.candidates[] | select(.number == 1341) | .range_match' <<<"$out")" false "inherited candidate diagnostic"

  # Change only the later PR base to one that excludes C: now both ranges own
  # C and the result must fail closed as truly ambiguous.
  inherited_base=8888888888888888888888888888888888888888
  printf '[%s,%s]\n' \
    "$(pr_candidate_json 1340 OPEN "$head" "$owner_base")" \
    "$(pr_candidate_json 1341 OPEN "$inherited_head" "$inherited_base")" >"$associated"
  printf '%s\t%s\t%s\n' "$commit" "$inherited_base" behind >>"$compare"
  rc=0
  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" "$SEAMS" handoff --json 2>/dev/null)" || rc=$?
  assert_eq "$rc" 1 "ambiguous handoff exits 1"
  assert_eq "$(yq -p json -oy -r '.routing_status' <<<"$out")" disambiguation_required "ambiguous route"
  assert_eq "$(yq -p json -oy -r '.pr' <<<"$out")" null "ambiguity selects no PR"
  assert_eq "$(yq -p json -oy -r '[.candidates[] | select(.range_match == true)] | length' <<<"$out")" 2 "both owning ranges diagnosed"
  rc=0
  (cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" "$SEAMS" roll-check --json >/dev/null 2>&1) || rc=$?
  assert_eq "$rc" 1 "ambiguity is never roll-safe"
  text="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" "$SEAMS" handoff 2>/dev/null || true)"
  assert_eq "$(tail -1 <<<"$text")" "guard: Do not watch or record any PR; repair or disambiguate first." "unresolved text ends with mandatory guard"

  # Base-plan handoff has no current seam. Its OPEN owner is record-ready, not
  # watch-ready or roll-safe; a MERGED owner routes to reconciliation.
  repo="$(make_repo handoff-base)"
  record "$repo" docs/plans/master.md --outcome approved --source agent-session:mp-rev-1
  record "$repo" docs/plans/master.md --outcome approved --source discuss-session:mp-disc-1
  record "$repo" docs/plans/master.md --outcome committing --source agent-session:mp-gh-1
  head="$(checkpoint_commit "$repo" 'docs: master base handoff')"
  record "$repo" docs/plans/master.md --outcome committed --source "commit:$head"
  commit="$(git -C "$repo" rev-parse HEAD)"; head=9999999999999999999999999999999999999999; base=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  associated="$TMP_ROOT/base-associated.json"; compare="$TMP_ROOT/base-compare.tsv"
  printf '[%s]\n' "$(pr_candidate_json 200 OPEN "$head" "$base" feat/base main)" >"$associated"
  printf '%s\t%s\t%s\n%s\t%s\t%s\n' "$commit" "$head" ahead "$commit" "$base" behind >"$compare"
  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" "$SEAMS" handoff --json 2>/dev/null)" \
    || fail "base owner should resolve" "$out"
  assert_eq "$(yq -p json -oy -r '.phase' <<<"$out")" base_pr "base phase"
  assert_eq "$(yq -p json -oy -r '.seam' <<<"$out")" null "base handoff seam is null"
  assert_eq "$(yq -p json -oy -r '.routing_status' <<<"$out")" record_ready "base OPEN route"
  assert_eq "$(yq -p json -oy -r '.watch_ready' <<<"$out")" false "base is not watch-ready"
  assert_eq "$(yq -p json -oy -r '.roll_safe' <<<"$out")" false "base handoff is never roll-safe"
  printf '[%s]\n' "$(pr_candidate_json 200 MERGED "$head" "$base" feat/base main)" >"$associated"
  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_ASSOCIATED_FILE="$associated" GH_COMPARE_FILE="$compare" "$SEAMS" handoff --json 2>/dev/null)" \
    || fail "MERGED owner still resolves" "$out"
  assert_eq "$(yq -p json -oy -r '.routing_status' <<<"$out")" reconcile_required "MERGED route"
  assert_eq "$(yq -p json -oy -r '.roll_safe' <<<"$out")" false "MERGED never roll-safe"

  # Non-handoff state gates before repository lookup.
  repo="$(make_repo handoff-local-gate)"; log="$TMP_ROOT/handoff-local-gate.log"; : >"$log"
  rc=0
  out="$(cd "$repo" && PATH="$GH_STUB_BIN:$PATH" GH_STUB_LOG="$log" "$SEAMS" handoff --json 2>/dev/null)" || rc=$?
  assert_eq "$rc" 1 "non-handoff status exits 1"
  assert_eq "$(yq -p json -oy -r '.routing_status' <<<"$out")" not_handoff "non-handoff route"
  assert_eq "$(wc -l <"$log" | tr -d ' ')" 0 "non-handoff status makes no GitHub call"

  echo "ok: handoff resolver is commit-anchored, stack-aware, focused, and fail-closed"
}

scenario_superseded_and_done() {
  local repo scope plan report srel rel prel out
  repo="$(make_repo superseded)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; prel=".seams/superseded/0001-CH-001-scenario-plan.md"
  expect_fail "done with pending plan" bash -c 'cd "$1" && "$2" set done true' _ "$repo" "$SEAMS"
  record "$repo" "$prel" --outcome superseded --source agent-session:coord-1
  record "$repo" "$prel" --outcome superseded --source agent-session:coord-1   # idempotent
  expect_record_fail "record on superseded artifact" "$repo" "$prel" --outcome approved --source agent-session:r1
  out="$(progress "$repo")"; assert_contains "$out" 'superseded' "superseded rollup"
  (cd "$repo" && "$SEAMS" set done true >/dev/null)
  (cd "$repo" && "$SEAMS" set done false >/dev/null)

  # Effective-source precedence falls back report -> plan -> scope, ignoring
  # each superseded candidate; only superseding all three closes the seam.
  # (Tier 2 scope: a tier-1 scope would fall back into the t1 fixer lane, #63.)
  repo="$(make_repo superseded-report)"; approve_master "$repo"
  scope="$(write_scope "$repo" 0001 2)"; srel="${scope#$repo/}"
  record "$repo" "$srel" --outcome recorded --source agent-session:planner-scope-1
  plan="$(write_plan "$repo" 0001 1)"; prel=".seams/superseded-report/0001-CH-001-scenario-plan.md"
  ready_implementation_plan "$repo" "$prel" 1
  report="$(write_report "$repo" 0001 1)"; rel=".seams/superseded-report/0001-CH-001-scenario-report.md"
  record "$repo" "$rel" --outcome superseded --source agent-session:coord-1
  assert_eq "$(state_field "$repo" stage)" report_write "superseded report falls back to verified plan"
  record "$repo" "$prel" --outcome superseded --source agent-session:coord-1
  assert_eq "$(state_field "$repo" stage)" scope_recorded "superseded plan falls back to active scope"
  record "$repo" "$srel" --outcome superseded --source agent-session:coord-1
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

scenario_rebuild_setting_and_state_bake() {
  local repo out
  repo="$(make_repo rebuild-flow)"
  # Key round-trip + validation.
  out="$(cd "$repo" && "$SEAMS" set rebuild true 2>&1)" || fail "set rebuild true" "$out"
  assert_contains "$out" 'rebuild = true' "set rebuild logs the value"
  assert_eq "$(cd "$repo" && "$SEAMS" get rebuild)" 'true' "get rebuild reads back true"
  out="$( (cd "$repo" && "$SEAMS" set rebuild sideways 2>&1) || true)"
  assert_contains "$out" 'rebuild must be true/false' "bad rebuild value rejected"
  # rebuild=true + a config dir: `seams state` re-bakes project agent prompts
  # from the installed build (SEAMS_HOME resolves to this checkout in tests).
  mkdir -p "$repo/.seams/config"
  cp "$ROOT"/template/config/*.md "$repo/.seams/config/" 2>/dev/null || true
  out="$(cd "$repo" && "$SEAMS" state 2>&1)" || fail "state with rebuild=true" "$out"
  assert_contains "$out" 'baked agents/coordinator.md' "state re-bakes stale prompts when rebuild=true"
  [[ -f "$repo/.pi/agents/coordinator.md" ]] || fail "baked coordinator prompt exists"
  # Second run: nothing stale, no bake lines.
  out="$(cd "$repo" && "$SEAMS" state 2>&1)" || fail "second state" "$out"
  if grep -q 'baked agents/' <<<"$out"; then fail "idempotent state should not re-bake" "$out"; fi
  # rebuild=false: no baking even with a config dir present.
  rm -rf "$repo/.pi/agents"
  out="$(cd "$repo" && "$SEAMS" set rebuild false 2>&1)" || fail "set rebuild false" "$out"
  out="$(cd "$repo" && "$SEAMS" state 2>&1)" || fail "state with rebuild=false" "$out"
  [[ -d "$repo/.pi/agents" ]] && fail "rebuild=false must not bake" "$out"
  # --ifset <key>: falsy/absent key skips the command with exit 0; truthy runs it.
  out="$(cd "$repo" && "$SEAMS" --ifset rebuild get issue 2>&1)" || fail "--ifset falsy must exit 0" "$out"
  assert_contains "$out" "--ifset rebuild: not set — skipping 'get'" "--ifset falsy skips with a log line"
  (cd "$repo" && "$SEAMS" set rebuild true >/dev/null 2>&1) || fail "re-enable rebuild"
  assert_eq "$(cd "$repo" && "$SEAMS" --ifset rebuild get issue 2>/dev/null)" 'rebuild-flow' "--ifset truthy runs the command"
  out="$( (cd "$repo" && "$SEAMS" --ifset 'x;y' get issue 2>&1) || true)"
  assert_contains "$out" 'bare identifier' "--ifset rejects non-identifier keys"
  echo "ok: rebuild key round-trips, gates the seams-state prompt re-bake, and --ifset guards commands"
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

# A scope is durable seam state before its plan exists. Recording advances its
# own stage; adding the same-id plan then takes precedence without deleting the
# routing input.
scenario_scope_only_lifecycle() {
  local repo scope srel plan prel out state_json progress_json mermaid
  repo="$(make_repo scope-only-lifecycle)"
  approve_master "$repo"
  scope="$(write_scope "$repo" 0001 2)"
  srel="${scope#$repo/}"

  # The just-authored scope is already the current seam and remains recordable.
  out="$(state_out "$repo")"
  assert_eq "$(state_field "$repo" stage)" scope_open "unrecorded scope is current"
  assert_contains "$out" "seams record $srel --outcome recorded" "scope_open tells the user to record the exact scope"
  assert_contains "$out" "scope:   $srel" "scope_open state displays the scope path"
  state_json="$(cd "$repo" && "$SEAMS" state --json 2>/dev/null)"
  assert_eq "$(yq -p json -oy -r '.current_seam.title' <<<"$state_json")" "Scope 0001 outcome" "scope title falls back to accomplishes"
  assert_eq "$(yq -p json -oy -r '.current_seam.tier' <<<"$state_json")" 2 "scope tier falls back to provisional_tier"
  assert_eq "$(yq -p json -oy -r '.focus.artifact' <<<"$state_json")" "$srel" "scope_open JSON focus path"
  assert_eq "$(yq -p json -oy -r '.focus.kind' <<<"$state_json")" seam_scope "scope_open JSON focus kind"

  record "$repo" "$srel" --outcome recorded --source agent-session:planner-scope-1
  expect_fail "done with active scope" bash -c 'cd "$1" && "$2" set done true' _ "$repo" "$SEAMS"

  out="$(state_out "$repo")"
  assert_eq "$(state_field "$repo" stage)" scope_recorded "recorded scope remains current"
  assert_contains "$out" "Launch the seam planner for seam 0001 using scope $srel" "scope_recorded routes the exact seam and scope"
  assert_contains "$out" "scope:   $srel" "scope_recorded state displays the scope path"
  state_json="$(cd "$repo" && "$SEAMS" state --json 2>/dev/null)"
  assert_eq "$(yq -p json -oy -r '.stage' <<<"$state_json")" scope_recorded "recorded scope JSON stage"
  assert_eq "$(yq -p json -oy -r '.current_seam.display_status' <<<"$state_json")" scope_recorded "recorded scope JSON display status"
  assert_eq "$(yq -p json -oy -r '.focus.artifact' <<<"$state_json")" "$srel" "recorded scope JSON focus"

  out="$(progress "$repo")"
  assert_contains "$out" "## In flight (1)" "scope-only seam is in flight"
  assert_contains "$out" '0001  CH-001  "Scope 0001 outcome"' "progress uses scope accomplishes"
  assert_contains "$out" "tier:    2" "progress uses provisional tier"
  assert_contains "$out" "status:  scope_recorded" "progress displays recorded scope stage"
  assert_contains "$out" "scope:   $srel" "progress displays scope path"
  progress_json="$(cd "$repo" && "$SEAMS" progress --json 2>/dev/null)"
  assert_eq "$(yq -p json -oy -r '.counts.in_flight' <<<"$progress_json")" 1 "scope-only progress JSON count"
  assert_eq "$(yq -p json -oy -r '.seams[0].state' <<<"$progress_json")" in_flight "scope-only progress JSON disposition"
  assert_eq "$(yq -p json -oy -r '.seams[0].stage' <<<"$progress_json")" scope_recorded "scope-only progress JSON stage"
  assert_eq "$(yq -p json -oy -r '.seams[0].display_status' <<<"$progress_json")" scope_recorded "scope-only progress JSON display status"
  assert_eq "$(yq -p json -oy -r '.seams[0].title' <<<"$progress_json")" "Scope 0001 outcome" "scope-only progress JSON title"
  assert_eq "$(yq -p json -oy -r '.seams[0].tier' <<<"$progress_json")" 2 "scope-only progress JSON tier"
  assert_eq "$(yq -p json -oy -r '.seams[0].scope' <<<"$progress_json")" "$srel" "scope-only progress JSON path"
  mermaid="$(cd "$repo" && "$SEAMS" progress --mermaid 2>/dev/null)"
  assert_contains "$mermaid" "0001 · T2 · Scope 0001 outcome" "scope-only Mermaid node label"
  assert_contains "$mermaid" "scope_recorded" "scope-only Mermaid status"
  assert_contains "$mermaid" "class s0001 pending" "scope-only Mermaid pending class"

  plan="$(write_plan "$repo" 0001 2)"
  prel="${plan#$repo/}"
  assert_eq "$(state_field "$repo" stage)" plan_review "same-id active plan replaces scope lifecycle state"
  state_json="$(cd "$repo" && "$SEAMS" state --json 2>/dev/null)"
  assert_eq "$(yq -p json -oy -r '.current_seam.title' <<<"$state_json")" "Plan 0001" "plan title replaces scope accomplishes"
  assert_eq "$(yq -p json -oy -r '.focus.artifact' <<<"$state_json")" "$prel" "plan becomes JSON focus"
  assert_eq "$(yq -p json -oy -r '.focus.kind' <<<"$state_json")" seam_plan "plan becomes JSON focus kind"
  echo "ok: scope-only lifecycle is current/pending and transitions to same-id plan review"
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

scenario_projected_binding_surfaces() {
  local repo plan rel ledger out audit feedback master_line count
  repo="$(make_repo projected-surfaces)"; approve_master "$repo"
  plan="$(write_plan "$repo" 0001 1)"; rel=".seams/projected-surfaces/0001-CH-001-scenario-plan.md"
  sed -i.bak '/^seam_kind:/a\
commit_slots: 1
' "$plan"; rm -f "$plan.bak"
  cat >>"$plan" <<'TABLE'

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | scope | file | true |
TABLE
  record "$repo" "$rel" --outcome approved --source agent-session:projected-review
  ledger="$repo/.seams/projected-surfaces/records/ledger.jsonl"
  out="$(ART="$rel" yq ea -p json -o json -I0 'select(.artifact == strenv(ART) and .record == "plan_review")' "$ledger")"
  assert_contains "$out" '"binding_scheme":"seams-plan-review-v1"' "slot approval carries scheme"
  audit="$(cd "$repo" && "$SEAMS" record --show "$rel")"
  assert_contains "$audit" 'gate binding: seams-plan-review-v1 — current (gate contract unchanged)' "audit current gate contract"
  sed -i.bak 's/| c1 | scope | file |/| c1 | changed | other |/' "$plan"; rm -f "$plan.bak"
  audit="$(cd "$repo" && "$SEAMS" record --show "$rel")"
  assert_contains "$audit" 'artifact digest: stale (artifact edited since)' "audit keeps byte digest state"
  assert_contains "$audit" 'gate binding: seams-plan-review-v1 — current (gate contract unchanged)' "table edit leaves gate current"
  feedback="$(cd "$repo" && "$SEAMS" feedback "$rel")"
  assert_contains "$feedback" 'artifact-at-recording: current gate contract (seams-plan-review-v1)' "feedback current gate label"
  sed -i.bak 's/| c1 | changed | other | true |/| c1 | changed | other | false |/' "$plan"; rm -f "$plan.bak"
  audit="$(cd "$repo" && "$SEAMS" record --show "$rel")"
  assert_contains "$audit" 'gate binding: seams-plan-review-v1 — stale (gate contract changed since)' "audit stale gate contract"
  feedback="$(cd "$repo" && "$SEAMS" feedback "$rel")"
  assert_contains "$feedback" 'artifact-at-recording: earlier gate contract (seams-plan-review-v1)' "feedback stale gate label"

  # Non-slot approval and master approval remain legacy-shaped; slot
  # changes_requested also carries no binding fields.
  plan="$(write_plan "$repo" 0002 1)"; record "$repo" .seams/projected-surfaces/0002-CH-001-scenario-plan.md --outcome approved --source agent-session:legacy-approve
  out="$(tail -n1 "$ledger")"; assert_not_contains "$out" 'binding_scheme' "non-slot approval has no binding"
  plan="$(write_plan "$repo" 0003 1)"; sed -i.bak '/^seam_kind:/a\
commit_slots: 1
' "$plan"; rm -f "$plan.bak"
  cat >>"$plan" <<'SLOT'

## Planned Commits
| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | scope | file | true |
SLOT
  record "$repo" .seams/projected-surfaces/0003-CH-001-scenario-plan.md --outcome changes_requested --source agent-session:slot-change
  out="$(tail -n1 "$ledger")"; assert_not_contains "$out" 'binding_scheme' "slot changes_requested has no binding"
  master_line="$(ART='docs/plans/master.md' yq ea -p json -o json -I0 'select(.artifact == strenv(ART) and .record == "master_plan_review")' "$ledger" | head -n1)"
  assert_not_contains "$master_line" 'binding_scheme' "master approval has no binding"
  count="$(grep -Fc 'gate binding:' <<<"$(cd "$repo" && "$SEAMS" record --show .seams/projected-surfaces/0002-CH-001-scenario-plan.md)" || true)"; assert_eq "$count" 0 "legacy audit has no gate line"
  feedback="$(cd "$repo" && "$SEAMS" feedback .seams/projected-surfaces/0002-CH-001-scenario-plan.md)"; assert_contains "$feedback" 'artifact-at-recording: current bytes' "legacy feedback label unchanged"
  echo "ok: binding ledger shape and binding-aware audit/feedback preserve legacy output"
}

scenario_author_plan_and_report
scenario_derived_record_suggestions
scenario_verify_and_evidence
scenario_projected_binding_surfaces
scenario_digest_and_staleness
scenario_details_required_and_surfaced
scenario_master_gates_and_digest
scenario_false_approval_rejected
scenario_invalid_inputs
scenario_set_plan_ordering
scenario_plan_gates_and_implementation
scenario_report_flow
scenario_report_blocked_recovery
scenario_fr15_repair_reverification
scenario_plan_only
scenario_matter_check
scenario_roll_check
scenario_handoff_pr_binding
scenario_handoff_resolver
scenario_superseded_and_done
scenario_ledger_derivation_and_expect
scenario_scope_only_lifecycle
scenario_spike_first_burn_up
scenario_plan_first_unchanged_by_spike_work
scenario_rebuild_setting_and_state_bake
scenario_prompts_have_no_obsolete_commands

echo "seams-record-scenarios: OK"
