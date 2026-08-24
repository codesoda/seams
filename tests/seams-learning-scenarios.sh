#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic scenario coverage for the GH-64 learning loop: the budgeted hint
# lifecycle (add|list|rm|merge + hard cap), the seams.reflection.v1 packet
# (deterministic ledger/usage telemetry, external feedback passthrough), and
# the mining pass (recurring-finding detection, promotion with same-change
# hint deletion, illegal-class flagging at record time).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-learning-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

export SEAMS_PR_VERIFY=off

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }
expect_fail() { local label="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$label: expected failure"; fi; }

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/.seams/$name/records" "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS learning test"
  git -C "$repo" config user.email "seams-learning@example.test"
  mkdir -p "$repo/.git/info"; printf '/.seams/\n' >>"$repo/.git/info/exclude"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
TOML
  printf '# fixture\n' >"$repo/README.md"
  git -C "$repo" add README.md
  git -C "$repo" commit -qm seed
  printf '%s' "$repo"
}

run() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" "$@" 2>&1); }
run_q() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" "$@" 2>/dev/null); }

hints_len() { yq -p toml -oy -r '(.seams.hints // []) | length' "$1/.seams/seams.toml"; }

# Append one review-verdict ledger line (reflect/mine read the ledger only).
ledger_line() {
  local repo="$1" issue art="$2" outcome="$3" details="$4" ts="$5" record="${6:-plan_review}"
  issue="$(basename "$repo")"
  I="$issue" A="$art" O="$outcome" D="$details" T="$ts" R="$record" \
  yq -n -o json -I0 '{"schema_version":1,"issue":strenv(I),"artifact":strenv(A),"digest":"d1","record":strenv(R),"role":"reviewer","outcome":strenv(O),"target":null,"source":"agent-session:x","sha":null,"details":(strenv(D) | select(. != "") // null),"evidence":null,"evidence_digest":null,"recorded_at":strenv(T)}' \
    >> "$repo/.seams/$issue/records/ledger.jsonl"
}

# ── Hint lifecycle: add format, list, rm, merge ──────────────────────────────
test_hint_lifecycle() {
  local repo out
  repo="$(make_repo hint-lifecycle)"

  # add enforces the one-line trigger -> action format.
  out="$(run "$repo" hint add "no arrow here" || true)"
  assert_contains "$out" "missing '->' separator" "hint add without arrow fails"
  expect_fail "multi-line hint rejected" bash -c 'cd "$1" && "$2" hint add "a -> b
c"' _ "$repo" "$SEAMS"

  run "$repo" hint add "reviewer cites stale run-id -> compare evidence content" >/dev/null
  run "$repo" hint add "plan exceeds tier guideline -> split before review" >/dev/null
  assert_eq "$(hints_len "$repo")" "2" "two hints stored"

  out="$(run_q "$repo" hint list)"
  assert_contains "$out" "hints: 2/12" "list shows count/cap"
  assert_contains "$out" "1. reviewer cites stale run-id -> compare evidence content" "list numbers hints"

  out="$(run_q "$repo" hint list --json)"
  printf '%s' "$out" | yq -p json -e '
    .schema == "seams.hints.v1" and .count == 2 and .cap == 12 and
    (.hints | length) == 2 and .hints[1].n == 2
  ' >/dev/null || fail "hint list --json contract" "$out"

  # merge replaces both with one line (arrow required on the merged text).
  out="$(run "$repo" hint merge 1 2 --into "no arrow merged" || true)"
  assert_contains "$out" "missing '->' separator" "merge --into requires arrow"
  run "$repo" hint merge 1 2 --into "review friction recurs -> lint before review" >/dev/null
  assert_eq "$(hints_len "$repo")" "1" "merge nets one hint"
  assert_eq "$(yq -p toml -oy -r '.seams.hints[0]' "$repo/.seams/seams.toml")" \
    "review friction recurs -> lint before review" "merged text stored"

  # rm evicts by number; out-of-range fails.
  out="$(run "$repo" hint rm 5 || true)"
  assert_contains "$out" "no hint number 5" "rm rejects out-of-range"
  run "$repo" hint rm 1 >/dev/null
  assert_eq "$(hints_len "$repo")" "0" "rm empties the buffer"

  # legacy bare-text append still works (user steering; no arrow needed).
  run "$repo" hint "Focus on the WAL path first" >/dev/null
  assert_eq "$(hints_len "$repo")" "1" "legacy append works"
  echo "ok: hint lifecycle (add format, list, merge, rm, legacy append)"
}

# ── Hint cap: add past the cap fails until merge/evict ───────────────────────
test_hint_cap() {
  local repo out
  repo="$(make_repo hint-cap)"
  yq -p toml -o toml -i '.seams.hints_cap = 3' "$repo/.seams/seams.toml"
  run "$repo" hint add "a -> b" >/dev/null
  run "$repo" hint add "c -> d" >/dev/null
  run "$repo" hint add "e -> f" >/dev/null
  out="$(run "$repo" hint add "g -> h" || true)"
  assert_contains "$out" "hint cap reached (3/3)" "add past cap fails"
  assert_contains "$out" "seams hint merge" "cap failure names the merge valve"
  assert_eq "$(hints_len "$repo")" "3" "cap failure leaves buffer unchanged"

  # Legacy bare-text append is capped too — the bloat guard has no side door.
  out="$(run "$repo" hint "another steering note" || true)"
  assert_contains "$out" "hint cap reached (3/3)" "legacy append is capped"

  # merge (net decrease) reopens room for add.
  run "$repo" hint merge 1 2 --into "a or c -> consolidated" >/dev/null
  run "$repo" hint add "g -> h" >/dev/null
  assert_eq "$(hints_len "$repo")" "3" "merge then add lands at cap"

  # hints_cap is clamped to the normative ceiling (15).
  yq -p toml -o toml -i '.seams.hints_cap = 99' "$repo/.seams/seams.toml"
  out="$(run_q "$repo" hint list)"
  assert_contains "$out" "hints: 3/15" "hints_cap clamps to 15"
  echo "ok: hint cap enforced (add and legacy append), merge reopens room"
}

# ── Reflection packet: deterministic ledger/usage telemetry ──────────────────
test_reflect_packet() {
  local repo out issue
  repo="$(make_repo reflect-packet)"; issue="$(basename "$repo")"
  ledger_line "$repo" ".seams/$issue/0001-CH-001-a-plan.md" changes_requested "[blocker] missing rollback step" "2026-08-24T01:00:00Z"
  ledger_line "$repo" ".seams/$issue/0001-CH-001-a-plan.md" approved "" "2026-08-24T01:30:00Z"
  ledger_line "$repo" ".seams/$issue/0002-CH-002-b-plan.md" approved "" "2026-08-24T02:00:00Z"
  # GH-66 seam: external feedback records surface separately when present.
  ledger_line "$repo" ".seams/$issue/0001-CH-001-a-plan.md" recorded "human escape: missing null check" "2026-08-24T03:00:00Z" external_feedback
  cat >> "$repo/.seams/$issue/records/usage.jsonl" <<'EOF'
{"schema":"seams.session-usage.v1","session_id":"s1","role":"seam-implementer","tokens_total":1000,"cost_total":0.5}
{"schema":"seams.session-usage.v1","session_id":"s1","role":"seam-implementer","tokens_total":2000,"cost_total":1.0}
{"schema":"seams.session-usage.v1","session_id":"s2","role":"seam-plan-reviewer","tokens_total":300,"cost_total":0.2}
EOF
  run "$repo" hint add "t -> a" >/dev/null

  out="$(run_q "$repo" reflect)"
  printf '%s' "$out" | yq -p json -e '
    .schema == "seams.reflection.v1" and
    (.artifacts | length) == 2 and
    .artifacts[0].review_rounds == 2 and
    .artifacts[0].records_detail[0].details == "[blocker] missing rollback step" and
    .artifacts[0].records_detail[1].seconds_since_previous == 1800 and
    (.artifacts[0].external_feedback | length) == 1 and
    .artifacts[0].external_feedback[0].record == "external_feedback" and
    (.artifacts[1].external_feedback | length) == 0 and
    .hints.count == 1 and
    .usage.available == true and
    (.recordable_rule | length) > 0
  ' >/dev/null || fail "reflection packet contract" "$out"

  # Usage rollup: last record per session wins, grouped per role.
  printf '%s' "$out" | yq -p json -e '
    (.usage.by_role[] | select(.role == "seam-implementer") | .cost_total) == 1 and
    (.usage.by_role[] | select(.role == "seam-implementer") | .tokens_total) == 2000 and
    (.usage.by_role[] | select(.role == "seam-plan-reviewer") | .sessions) == 1
  ' >/dev/null || fail "usage rollup takes last record per session, per role" "$out"

  # Seam-id filter narrows to one seam's artifacts.
  out="$(run_q "$repo" reflect 2)"
  printf '%s' "$out" | yq -p json -e '
    (.artifacts | length) == 1 and .artifacts[0].artifact == ".seams/reflect-packet/0002-CH-002-b-plan.md"
  ' >/dev/null || fail "reflect seam filter" "$out"
  echo "ok: reflection packet (rounds, wall clock, external feedback, usage per role, filter)"
}

# ── Mining pass: the GH-89 triple-fired finding fixture ──────────────────────
test_mine_gh89_fixture() {
  local repo out key issue
  repo="$(make_repo mine-gh89)"; issue="$(basename "$repo")"
  # The same finding fired as a review round on three report artifacts —
  # GH-89's measured waste. One artifact also carries a unique finding that
  # must NOT recur.
  local finding="[blocker] report claims reviewer approval that does not exist yet"
  ledger_line "$repo" ".seams/$issue/0001-CH-001-a-report.md" changes_requested "$finding" "2026-08-24T01:00:00Z" report_review
  ledger_line "$repo" ".seams/$issue/0004-CH-004-b-report.md" changes_requested "$finding" "2026-08-24T02:00:00Z" report_review
  ledger_line "$repo" ".seams/$issue/0007-CH-007-c-report.md" changes_requested "$finding" "2026-08-24T03:00:00Z" report_review
  ledger_line "$repo" ".seams/$issue/0001-CH-001-a-report.md" changes_requested "[blocker] wrong SHA cited in evidence table" "2026-08-24T04:00:00Z" report_review

  # Exactly ONE recurring finding proposed (the unique one stays out).
  out="$(run_q "$repo" mine --json)"
  printf '%s' "$out" | yq -p json -e '
    .schema == "seams.mining.v1" and
    (.recurring_findings | length) == 1 and
    .recurring_findings[0].status == "proposed" and
    (.recurring_findings[0].artifacts | length) == 3
  ' >/dev/null || fail "mine proposes exactly one template fix for GH-89" "$out"
  key="$(printf '%s' "$out" | yq -p json -oy -r '.recurring_findings[0].key')"

  out="$(run_q "$repo" mine)"
  assert_contains "$out" "presumptively a template/lint defect" "text scan proposes promotion"
  assert_contains "$out" "seams mine --promote $key" "text scan prints the promote command"

  # A hint quoting the finding class rides the buffer; promotion must delete
  # it in the same change.
  run "$repo" hint add "report claims reviewer approval that does not exist yet -> fix the report template" >/dev/null
  assert_eq "$(hints_len "$repo")" "1" "source hint staged"

  # Promoting a non-recurring key fails.
  out="$(run "$repo" mine --promote ffffffffffff --fix "x" || true)"
  assert_contains "$out" "no recurring finding with key" "promote requires a recurring finding"
  out="$(run "$repo" mine --promote "$key" || true)"
  assert_contains "$out" "--promote requires --fix" "promote requires --fix"

  out="$(run "$repo" mine --promote "$key" --fix "template/shared/seam-report-template.md: drop premature approval claim")"
  assert_contains "$out" "ILLEGAL as a review finding" "promotion marks the class illegal"
  assert_contains "$out" "hints deleted in the same change: 1" "promotion deletes the source hint"
  assert_contains "$out" "reviewed PR" "promotion never edits templates itself"
  assert_eq "$(hints_len "$repo")" "0" "source hint gone from the buffer"

  # The promotion record is durable and complete.
  yq -p json -oy -e '
    .schema == "seams.promotion.v1" and .status == "illegal_as_review_finding" and
    (.artifacts | length) == 3 and (.hints_deleted | length) == 1 and (.fix | length) > 0
  ' "$repo/.seams/promotions.jsonl" >/dev/null || fail "promotions.jsonl contract" "$(cat "$repo/.seams/promotions.jsonl")"

  # Re-promotion is rejected; re-scan reports the class as promoted/illegal.
  out="$(run "$repo" mine --promote "$key" --fix "x" || true)"
  assert_contains "$out" "already promoted" "double promotion rejected"
  out="$(run_q "$repo" mine)"
  assert_contains "$out" "status: PROMOTED — illegal as a review finding" "scan flags the promoted class"
  out="$(run_q "$repo" mine --json)"
  printf '%s' "$out" | yq -p json -e '.recurring_findings[0].status == "promoted_illegal"' >/dev/null \
    || fail "json scan flags the promoted class" "$out"
  echo "ok: GH-89 triple-fired finding -> one proposed fix, promotion deletes hint + marks class illegal"
}

# ── Explicit --hint eviction rides the promotion ─────────────────────────────
test_mine_promote_explicit_hint() {
  local repo out key issue
  repo="$(make_repo mine-hint-pick)"; issue="$(basename "$repo")"
  ledger_line "$repo" ".seams/$issue/0001-a-plan.md" changes_requested "[blocker] plan omits verification commands" "2026-08-24T01:00:00Z"
  ledger_line "$repo" ".seams/$issue/0002-b-plan.md" changes_requested "[blocker] plan omits verification commands" "2026-08-24T02:00:00Z"
  # Paraphrased hint — no textual overlap, so it needs the explicit pick.
  run "$repo" hint add "planners forget checks -> remind about commands" >/dev/null
  run "$repo" hint add "unrelated -> keep me" >/dev/null
  key="$(run_q "$repo" mine --json | yq -p json -oy -r '.recurring_findings[0].key')"
  out="$(run "$repo" mine --promote "$key" --fix "template fix" --hint 1)"
  assert_contains "$out" "hints deleted in the same change: 1" "--hint evicts the paraphrased hint"
  assert_eq "$(hints_len "$repo")" "1" "unpicked hint survives"
  assert_eq "$(yq -p toml -oy -r '.seams.hints[0]' "$repo/.seams/seams.toml")" "unrelated -> keep me" "right hint survived"
  echo "ok: promotion --hint <n> evicts a paraphrased source hint in the same change"
}

# ── Record-time flag: a promoted class is illegal as a review finding ────────
test_record_warns_on_promoted_class() {
  local repo out rel
  repo="$(make_repo promoted-record)"
  cat >"$repo/docs/plans/master.md" <<'MASTER'
---
artifact: master_plan
issue: promoted-record
title: "Scenario master plan"
created_by: master_planner
---
# Master plan body

Checklist:
- [ ] CH-001 scenario work
MASTER
  yq -p toml -o toml -i '.seams.plan = "docs/plans/master.md"' "$repo/.seams/seams.toml"
  git -C "$repo" add docs/plans/master.md && git -C "$repo" commit -qm plan
  # Pre-existing promotion (as if a prior mining pass retired the class).
  cat >"$repo/.seams/promotions.jsonl" <<'EOF'
{"schema":"seams.promotion.v1","key":"abcabcabcabc","finding":"report claims reviewer approval that does not exist yet","norm":"report claims reviewer approval that does not exist yet","fix":"template/shared/seam-report-template.md fix","status":"illegal_as_review_finding","artifacts":[],"hints_deleted":[],"issue":"old","promoted_at":"2026-08-20T00:00:00Z"}
EOF
  out="$(run "$repo" record docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-1 --details '[blocker] report claims reviewer approval that does not exist yet')"
  assert_contains "$out" "matches promoted class abcabcabcabc" "record flags the promoted class"
  assert_contains "$out" "ILLEGAL as a review finding" "record names the illegality"
  # A non-matching finding stays silent.
  out="$(run "$repo" record docs/plans/master.md --outcome changes_requested --source agent-session:mp-rev-2 --details '[blocker] something entirely different is wrong')"
  assert_not_contains "$out" "promoted class" "unrelated finding not flagged"
  echo "ok: seams record warns when a changes_requested matches a promoted (illegal) class"
}

test_hint_lifecycle
test_hint_cap
test_reflect_packet
test_mine_gh89_fixture
test_mine_promote_explicit_hint
test_record_warns_on_promoted_class
echo "All learning-loop scenarios passed."
