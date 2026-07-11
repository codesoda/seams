#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/seams-gate-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

fail() { printf 'Assertion failed: %s\n' "$1" >&2; exit 1; }
assert_contains() { [[ "$1" == *"$2"* ]] || fail "expected '$2' in: $1"; }
phase_of() { (cd "$REPO" && "$SEAMS" state 2>/dev/null) | awk '/^phase:/{print $2; exit}'; }
digest() { shasum -a 256 "$1" | awk '{print $1}'; }
expect_fail() {
  local label="$1"; shift
  if (cd "$REPO" && "$@" >/dev/null 2>&1); then fail "$label unexpectedly succeeded"; fi
}
approve() {
  local artifact="$1" gate="$2" role="$3" source="$4"
  (cd "$REPO" && "$SEAMS" gate approve --artifact "$artifact" --gate "$gate" --role "$role" \
    --verdict approved --source "$source" --digest "$(digest "$REPO/$artifact")" >/dev/null)
}

REPO="$TMP_DIR/repo"
mkdir -p "$REPO/docs/plans" "$REPO/.seams/GH-42"
git -C "$REPO" init -q
git -C "$REPO" config user.name Test
git -C "$REPO" config user.email test@example.com
cat >"$REPO/.seams/seams.toml" <<'TOML'
[seams]
issue = "GH-42"
branch_prefix = "feat/gh42-"
gate_policy = "strict-v1"
TOML
cat >"$REPO/docs/plans/main.md" <<'MD'
# Master plan

Strict gate test.
MD
MASTER=docs/plans/main.md
GOOD_DIGEST="$(digest "$REPO/$MASTER")"

# Free text, PR checkboxes, wrong roles/verdicts/digests, and wrong paths cannot mint receipts.
expect_fail "free-text positional input" "$SEAMS" gate approve "- [x] reviewer approved"
expect_fail "piped PR checkbox" bash -c "printf '%s\\n' '- [x] approved' | '$SEAMS' gate approve"
expect_fail "invalid reviewer source" "$SEAMS" gate approve --artifact "$MASTER" --gate master-plan-review --role master-plan-reviewer --verdict approved --source "PR #42 checkbox" --digest "$GOOD_DIGEST"
expect_fail "invalid role" "$SEAMS" gate approve --artifact "$MASTER" --gate master-plan-review --role human --verdict approved --source discuss-session:run-1 --digest "$GOOD_DIGEST"
expect_fail "invalid verdict" "$SEAMS" gate approve --artifact "$MASTER" --gate master-plan-review --role master-plan-reviewer --verdict approve --source agent-session:review-1 --digest "$GOOD_DIGEST"
expect_fail "invalid digest syntax" "$SEAMS" gate approve --artifact "$MASTER" --gate master-plan-review --role master-plan-reviewer --verdict approved --source agent-session:review-1 --digest nope
expect_fail "mismatched digest" "$SEAMS" gate approve --artifact "$MASTER" --gate master-plan-review --role master-plan-reviewer --verdict approved --source agent-session:review-1 --digest "$(printf '0%.0s' {1..64})"
expect_fail "human before reviewer" "$SEAMS" gate approve --artifact "$MASTER" --gate master-plan-human --role human --verdict approved --source discuss-session:run-1 --digest "$GOOD_DIGEST"
expect_fail "wrong artifact class" "$SEAMS" gate approve --artifact "$MASTER" --gate plan-review --role seam-plan-reviewer --verdict approved --source agent-session:review-1 --digest "$GOOD_DIGEST"

# Normal master-plan flow. A cancelled Monitor attempt is durable and blocks.
approve "$MASTER" master-plan-review master-plan-reviewer agent-session:master-review-1
expect_fail "PR URL cannot be human evidence" "$SEAMS" gate approve --artifact "$MASTER" --gate master-plan-human --role human --verdict approved --source discuss:https://github.com/example/repo/pull/42 --digest "$GOOD_DIGEST"
(cd "$REPO" && "$SEAMS" gate fail --artifact "$MASTER" --gate master-plan-human --role human \
  --verdict cancelled --source monitor:task-1 --reason-code launch_cancelled >/dev/null)
[[ "$(phase_of)" == blocked_human_review ]] || fail "cancelled master discuss did not block"
approve "$MASTER" master-plan-human human discuss-session:run-master-1
[[ "$(phase_of)" == needs_master_plan_record ]] || fail "approved master receipts did not advance to recording"
(cd "$REPO" && "$SEAMS" set plan "$MASTER" >/dev/null 2>&1)
(cd "$REPO" && "$SEAMS" gate check --artifact "$MASTER" >/dev/null)

PLAN=.seams/GH-42/0001-CH-001-gates-plan.md
cat >"$REPO/$PLAN" <<'MD'
---
artifact: seam_plan
seam_id: "0001"
title: Gate test
tier: 3
status: planned
---
# Plan
MD
approve "$PLAN" plan-review seam-plan-reviewer agent-session:plan-review-1
approve "$PLAN" plan-human human discuss-session:run-plan-1
[[ "$(phase_of)" == ready_to_implement ]] || fail "normal Tier 3 plan flow did not become ready"

# Any byte change makes both old receipts stale and routes back to reviewer.
printf '\nchanged after approval\n' >>"$REPO/$PLAN"
[[ "$(phase_of)" == needs_seam_plan_review ]] || fail "artifact modification did not invalidate approval"
expect_fail "stale receipt check" "$SEAMS" gate check --artifact "$PLAN"
approve "$PLAN" plan-review seam-plan-reviewer agent-session:plan-review-2
(cd "$REPO" && "$SEAMS" gate fail --artifact "$PLAN" --gate plan-human --role human \
  --verdict failed --source monitor:task-2 --reason-code launch_failed >/dev/null)
[[ "$(phase_of)" == blocked_human_review ]] || fail "failed Tier 3 discuss did not remain blocked"
approve "$PLAN" plan-human human discuss-session:run-plan-2

REPORT=.seams/GH-42/0001-CH-001-gates-report.md
cat >"$REPO/$REPORT" <<'MD'
---
artifact: seam_report
seam_id: "0001"
title: Gate test
tier: 3
status: reported
commit: null
---
# Report
MD
approve "$REPORT" report-review seam-report-reviewer agent-session:report-review-1
(cd "$REPO" && "$SEAMS" gate fail --artifact "$REPORT" --gate report-human --role human \
  --verdict cancelled --source monitor:task-3 --reason-code session_cancelled >/dev/null)
[[ "$(phase_of)" == blocked_human_review ]] || fail "cancelled report discuss did not block"
approve "$REPORT" report-human human discuss-session:run-report-1
(cd "$REPO" && "$SEAMS" gate check --artifact "$REPORT" >/dev/null)
[[ "$(phase_of)" == ready_to_commit ]] || fail "normal Tier 3 report flow did not become ready to commit"

printf 'seams gate scenario tests passed\n'
