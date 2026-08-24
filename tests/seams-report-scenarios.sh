#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic coverage for the generated seam report (`seams report
# --from-verification`, issue #61): deterministic assembly from ledger +
# verification packet, the per-criterion PASS/FAIL/N-A table, the binding-hash
# stamp, prose edits triggering zero re-verification, authored-section
# preservation across regeneration, N-A reason enforcement, and the
# four-point-charter flag at record time.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="${SEAMS_BIN:-$ROOT/bin/seams.sh}"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-report-scenarios.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off
export GIT_AUTHOR_DATE='2026-01-02T03:04:05Z'
export GIT_COMMITTER_DATE='2026-01-02T03:04:05Z'

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }

run() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" "$@" 2>&1); }

make_repo() {
  local name="$1" repo
  repo="$TMP_ROOT/$name"
  mkdir -p "$repo/.seams/$name" "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS report test"
  git -C "$repo" config user.email "seams-report@example.test"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
TOML
  printf '%s' "$repo"
}

approve_master() {
  local repo="$1" issue sha
  issue="$(basename "$repo")"
  cat >"$repo/docs/plans/master.md" <<MASTER
---
artifact: master_plan
issue: $issue
title: Report scenario master
---
# Master plan
MASTER
  cat >>"$repo/.seams/seams.toml" <<'TOML'
plan = "docs/plans/master.md"
TOML
  git -C "$repo" add .seams/seams.toml docs/plans/master.md
  git -C "$repo" commit -qm seed
  run "$repo" record docs/plans/master.md --outcome approved --source agent-session:master-review >/dev/null
  run "$repo" record docs/plans/master.md --outcome approved --source discuss-session:master-human >/dev/null
  run "$repo" record docs/plans/master.md --outcome committing --source agent-session:master-github >/dev/null
  git -C "$repo" commit -qm 'publish master' --allow-empty
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  run "$repo" record docs/plans/master.md --outcome committed --source "commit:$sha" >/dev/null
  run "$repo" record docs/plans/master.md --outcome complete --source pr:1 >/dev/null
}

# write_plan <repo> <seam-id> <n-slots> <check-c1> [<check-c2> ...]
write_plan() {
  local repo="$1" id="$2" n="$3"; shift 3
  local file i
  file="$repo/.seams/$(basename "$repo")/$id-CH-001-report-plan.md"
  cat >"$file" <<PLAN
---
artifact: seam_plan
issue: $(basename "$repo")
seam_id: "$id"
title: "Report seam $id"
tier: 1
checklist_ids: ["CH-001"]
requires_human_approval: false
seam_kind: implementation
commit_slots: $n
---
# Report seam

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
PLAN
  for ((i=1; i<=n; i++)); do printf '| c%s | scope %s | file%s | %s |\n' "$i" "$i" "$i" "$1" >>"$file"; shift; done
  printf '%s' "$file"
}

approve_and_start() {
  local repo="$1" rel="$2" out
  out="$(run "$repo" record "$rel" --outcome approved --source agent-session:plan-review)" || fail "plan approval" "$out"
  out="$(run "$repo" record "$rel" --outcome started --source agent-session:implementer)" || fail "plan start" "$out"
}

run_id_of() { sed -n 's/^run_id: //p' <<<"$1"; }

generate() {
  local repo="$1"; shift
  run "$repo" report --seam 1 --from-verification --checklist CH-001 --slug report --tier 1 --title "Report seam 0001" "$@"
}

packet_hash() { run "$1" diff 1 --packet --json | yq -p json -oy -r '.binding.hash'; }

# ── Scenario 1: deterministic assembly, binding stamp, criterion table ──────
scenario_generated_report_assembly() {
  local repo rel report out run2 hash fmhash body
  repo="$(make_repo assembly)"
  approve_master "$repo"
  write_plan "$repo" 0001 2 "true" "echo done" >/dev/null
  rel=".seams/assembly/0001-CH-001-report-plan.md"
  approve_and_start "$repo" "$rel"

  # slot c1: reviewed check → commit → committed record with evidence
  out="$(run "$repo" verify --seam 1 --slot c1)" || fail "slot check" "$out"
  local run1; run1="$(run_id_of "$out")"
  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:implementer >/dev/null
  echo a >"$repo/file1"; git -C "$repo" add file1; git -C "$repo" commit -qm c1
  run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$(git -C "$repo" rev-parse HEAD)" --evidence "$run1" >/dev/null

  # final slot staged; its criterion executed as a current run
  echo b >"$repo/file2"; git -C "$repo" add file2
  out="$(run "$repo" verify --seam 1 --label final -- echo done)" || fail "final check" "$out"
  run2="$(run_id_of "$out")"

  out="$(generate "$repo")" || fail "generation should succeed" "$out"
  assert_contains "$out" 'wrote .seams/assembly/0001-CH-001-report-report.md (created)' "generate output"
  assert_contains "$out" 'binding: seams-diff-binding-v1 ' "generate binding stamp"
  assert_not_contains "$out" 'warning: unresolved criteria' "no unresolved criteria"
  report="$repo/.seams/assembly/0001-CH-001-report-report.md"
  [[ -f "$report" ]] || fail "report file exists"
  body="$(cat "$report")"

  # binding hash: front matter == packet == printed stamp
  hash="$(packet_hash "$repo")"
  fmhash="$(run "$repo" matter .seams/assembly/0001-CH-001-report-report.md --fields binding_hash | sed -n 's/^  binding_hash: //p')"
  assert_eq "$fmhash" "$hash" "front-matter binding_hash matches the packet"
  assert_contains "$out" "$hash" "stamp printed at generation"
  assert_contains "$body" "generated: from_verification" "generated marker in front matter"
  assert_contains "$body" "plan_path: $rel" "plan_path stamped"

  # criterion table: recorded slot satisfied by its slot record; final PASS by current run
  assert_contains "$body" "| c1 — scope 1 | \`true\` | PASS (slot committed) | \`$run1\` |" "c1 row"
  assert_contains "$body" "| c2 — scope 2 | \`echo done\` | PASS | \`$run2\` |" "c2 row"
  assert_contains "$body" "## Diff Manifest" "diff manifest section"
  assert_contains "$body" "## Slot Records" "slot records section"
  assert_contains "$body" "ancestry in-history" "slot ancestry"
  assert_contains "$body" "## Evidence Runs" "evidence runs section"
  assert_contains "$body" "TODO (authored" "authored placeholders present"

  # deterministic: regenerating over an unchanged ledger+tree is byte-identical
  cp "$report" "$TMP_ROOT/assembly-first.md"
  out="$(generate "$repo" --overwrite)" || fail "regenerate should succeed" "$out"
  cmp -s "$TMP_ROOT/assembly-first.md" "$report" || fail "regenerated report is not byte-identical"

  # stdin is ignored in generated mode (body never comes from the stream)
  out="$( (cd "$repo" && printf 'HAND-AUTHORED BODY\n' | "$SEAMS" report --seam 1 --from-verification --checklist CH-001 --slug report --tier 1 --title "Report seam 0001" --overwrite 2>&1) )" \
    || fail "generated mode with stdin present should still succeed" "$out"
  assert_not_contains "$(cat "$report")" 'HAND-AUTHORED BODY' "stdin body never enters a generated report"

  echo "ok: generated report assembles deterministically with the packet's binding stamp and criterion table"
}

# ── Scenario 2: unresolved criteria (MISSING/FAIL) and N-A enforcement ──────
scenario_unresolved_and_na() {
  local repo rel out body
  repo="$(make_repo unresolved)"
  approve_master "$repo"
  write_plan "$repo" 0001 2 "false" "test -f nope" >/dev/null
  rel=".seams/unresolved/0001-CH-001-report-plan.md"
  approve_and_start "$repo" "$rel"
  echo x >"$repo/file1"; git -C "$repo" add file1

  # No evidence at all → every criterion MISSING, generation warns
  out="$(generate "$repo")" || fail "generation with missing evidence still writes" "$out"
  assert_contains "$out" 'warning: unresolved criteria: c1=MISSING c2=MISSING' "missing warning"
  body="$(cat "$repo/.seams/unresolved/0001-CH-001-report-report.md")"
  assert_contains "$body" '| c1 — scope 1 | `false` | MISSING | — |' "c1 MISSING row"

  # A current failing run → FAIL (exit 1), routed to the implementer
  out="$(run "$repo" verify --seam 1 --label c1fail -- false || true)"
  assert_contains "$out" 'verify: exit 1' "failing run captured"
  out="$(generate "$repo" --overwrite)" || fail "regeneration with FAIL row still writes" "$out"
  assert_contains "$out" 'warning: unresolved criteria: c1=FAIL c2=MISSING' "fail warning"
  assert_contains "$out" 'a FAIL row routes directly to the implementer' "implementer routing hint"
  body="$(cat "$repo/.seams/unresolved/0001-CH-001-report-report.md")"
  assert_contains "$body" 'FAIL (exit 1)' "FAIL row carries the exit code"

  # N-A requires a stated reason; unexplained/unknown N-A is refused
  out="$(generate "$repo" --overwrite --na 'c2=covered by the c1 suite')" || fail "reasoned N-A accepted" "$out"
  body="$(cat "$repo/.seams/unresolved/0001-CH-001-report-report.md")"
  assert_contains "$body" 'N-A — covered by the c1 suite' "N-A row carries its reason"
  assert_not_contains "$out" 'c2=MISSING' "N-A criterion is no longer unresolved"
  if out="$(generate "$repo" --overwrite --na 'c2=  ')"; then fail "empty N-A reason must be refused" "$out"; fi
  assert_contains "$out" 'an unexplained N-A is illegal output' "empty reason error"
  if out="$(generate "$repo" --overwrite --na 'c9=not a row')"; then fail "unknown N-A slot must be refused" "$out"; fi
  assert_contains "$out" 'does not match a criterion row' "unknown slot error"

  # flag misuse
  if out="$(run "$repo" report --seam 1 --checklist CH-001 --slug report --tier 1 --title T --na 'c1=x' </dev/null)"; then
    fail "--na without --from-verification must be refused" "$out"
  fi
  assert_contains "$out" '--na requires --from-verification' "na flag misuse error"
  if out="$(run "$repo" plan --seam 2 --from-verification --checklist CH-002 --slug x --tier 1 --title T </dev/null)"; then
    fail "--from-verification on a plan must be refused" "$out"
  fi
  assert_contains "$out" '--from-verification applies to seam reports only' "plan misuse error"

  echo "ok: unresolved criteria warn with routing; N-A demands a stated reason on a real criterion"
}

# ── Scenario 3: prose edits trigger zero re-verification; sections survive ──
scenario_prose_zero_reverify() {
  local repo rel out before after body
  repo="$(make_repo prose)"
  approve_master "$repo"
  write_plan "$repo" 0001 1 "echo done" >/dev/null
  rel=".seams/prose/0001-CH-001-report-plan.md"
  approve_and_start "$repo" "$rel"
  echo x >"$repo/file1"; git -C "$repo" add file1
  out="$(run "$repo" verify --seam 1 --label c1 -- echo done)" || fail "check" "$out"
  generate "$repo" >/dev/null || fail "generation"

  before="$(packet_hash "$repo")"
  out="$(run "$repo" report --seam 1 --patch --section '## Human Summary' <<'MD'
## Human Summary

Shipped the report seam per plan. All criteria pass.
MD
)" || fail "summary patch" "$out"
  after="$(packet_hash "$repo")"
  assert_eq "$after" "$before" "authoring the Human Summary never flips the binding hash"
  out="$(run "$repo" diff 1 --packet)"
  assert_contains "$out" 'currency: current' "evidence stays current after the prose edit"

  # regeneration preserves the authored sections and says so
  out="$(generate "$repo" --overwrite)" || fail "regenerate after authoring" "$out"
  assert_contains "$out" 'authored section(s) preserved from the existing report (Human Summary)' "preservation note"
  body="$(cat "$repo/.seams/prose/0001-CH-001-report-report.md")"
  assert_contains "$body" 'Shipped the report seam per plan.' "summary survived regeneration"
  assert_contains "$body" 'TODO (authored): replace via' "unfilled section keeps its placeholder"

  echo "ok: prose edits trigger zero re-verification and authored sections survive regeneration"
}

# ── Scenario 4: four-point charter flag at record time ──────────────────────
scenario_charter_flag() {
  local repo rel report out run1
  repo="$(make_repo charter)"
  approve_master "$repo"
  write_plan "$repo" 0001 1 "echo done" >/dev/null
  rel=".seams/charter/0001-CH-001-report-plan.md"
  approve_and_start "$repo" "$rel"
  echo x >"$repo/file1"; git -C "$repo" add file1
  out="$(run "$repo" verify --seam 1 --label c1 -- echo done)" || fail "check" "$out"
  run1="$(run_id_of "$out")"
  run "$repo" record "$rel" --outcome verified --source verifier-session:v1 --evidence "$run1" >/dev/null
  generate "$repo" >/dev/null || fail "generation"
  report=".seams/charter/0001-CH-001-report-report.md"

  # Severity is enforced at this gate (#62): a finding without [blocker]|[note]
  # is rejected outright.
  out="$(run "$repo" record "$report" --outcome changes_requested --target report --source agent-session:reviewer \
    --details '1. the summary wording is too terse\n2. [summary] the summary claims a criterion that is N-A' 2>&1)" \
    && fail "severity-untagged findings must be rejected" "$out"
  assert_contains "$out" 'requires a severity on every finding' "severity rejection names the rule"

  out="$(run "$repo" record "$report" --outcome changes_requested --target report --source agent-session:reviewer \
    --details '1. [blocker] the summary wording is too terse\n2. [summary][blocker] the summary claims a criterion that is N-A')" \
    || fail "charter-untagged findings still record" "$out"
  assert_contains "$out" 'warning: 1 finding(s) carry no charter tag' "untagged finding flagged"
  assert_contains "$out" 'lint territory (seams matter --check)' "lint pointer in the flag"
  assert_contains "$out" 'lint-shaped' "wording finding flagged as lint-shaped (#62)"

  # digest change reopens review; round 2 exceeds the tier-1 cap and needs the
  # human escalation (#62); a fully charter-tagged verdict is not charter-flagged
  out="$(run "$repo" report --seam 1 --patch --section '## Human Summary' <<'MD'
## Human Summary

Accurate now.
MD
)" || fail "reopen via patch" "$out"
  out="$(run "$repo" record "$report" --outcome changes_requested --target implementation --source agent-session:reviewer \
    --details '1. [scope][blocker] diff adds file2 outside the approved slice' 2>&1)" \
    && fail "over-cap round without --escalate must be rejected" "$out"
  assert_contains "$out" 'Escalation packet' "cap rejection prints the escalation packet"
  out="$(run "$repo" record "$report" --outcome changes_requested --target implementation --source agent-session:reviewer \
    --escalate 'human authorized one more round' \
    --details '1. [scope][blocker] diff adds file2 outside the approved slice')" || fail "escalated round records" "$out"
  assert_contains "$out" 'escalation: round 2 exceeds the tier-1 cap' "escalated record names the over-cap round"
  assert_not_contains "$out" 'carry no charter tag' "tagged findings are not flagged"

  echo "ok: severity + charter tags are enforced/flagged on a generated report and over-cap rounds need --escalate"
}

scenario_generated_report_assembly
scenario_unresolved_and_na
scenario_prose_zero_reverify
scenario_charter_flag
echo "seams report scenario tests passed"
