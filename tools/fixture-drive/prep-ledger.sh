#!/usr/bin/env bash
# prep-ledger.sh — drive the fixture ledger to the exact workflow launch
# states with real CLI calls (the stage machine validates every record):
#   master plan lane: approved -> committed -> complete
#   seam 0001 (t2, --shout flag): scope recorded + plan authored + approved
#   seam 0002 (t1, typo fix):     scope recorded
#
# usage: prep-ledger.sh --root <scratch-root>
# Harvested from the GH-75 exit-criteria drive (issue #80).
set -euo pipefail

ROOT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    *) echo "usage: prep-ledger.sh --root <scratch-root>" >&2; exit 1 ;;
  esac
done
[[ -n "$ROOT" && -f "$ROOT/env" ]] || { echo "prep-ledger: --root must name a make-fixture.sh output" >&2; exit 1; }
# shellcheck disable=SC1091
source "$ROOT/env"
cd "$ROOT/fixture"
run() { echo "+ $*"; "$@"; }

# ── Master plan lane (prereq for any seam) ──────────────────────────────────
run seams record docs/plans/master.md --outcome approved --source agent-session:mp-review-1
run seams record docs/plans/master.md --outcome approved --source discuss-session:mp-human-1
run seams record docs/plans/master.md --outcome committing --source agent-session:mp-github-1
sha="$(git rev-parse HEAD)"   # baseline commit already carries the plan
run seams record docs/plans/master.md --outcome committed --source "commit:$sha"
SEAMS_PR_VERIFY=off run seams record docs/plans/master.md --outcome complete --source pr:1

# ── Seam 0001 (t2): scope recorded ──────────────────────────────────────────
cat > .seams/FIX-75/0001-CH-001-shout-flag-scope.md <<'SCOPE'
---
artifact: seam_scope
issue: FIX-75
seam_id: "0001"
checklist_ids: [CH-001]
accomplishes: "Add a --shout flag to greet.py that uppercases the greeting, with a test"
boundary: "greet.py and test.sh only"
provisional_tier: 2
created_by: seam_scoper
---
SCOPE
run seams record .seams/FIX-75/0001-CH-001-shout-flag-scope.md --outcome recorded \
  --source agent-session:scoper-1 \
  --details "t2: new user-facing flag plus test - code change beyond a one-liner, single bounded surface"

# ── Seam 0001: plan lane (author + one approval round) ──────────────────────
body=$'# Plan: add --shout flag\n\n## Change\n\nAdd a `--shout` flag to `greet.py`: when passed before the name, the greeting is uppercased (`HELLO, WORLD!`). Extend `test.sh` with one case exercising `--shout`.\n\n## Bounded surface\n\n- `greet.py`: parse the optional `--shout` flag in `main`, uppercase the greeting when set.\n- `test.sh`: add one assertion for `python3 greet.py --shout World` == `HELLO, WORLD!`.\n\n## Acceptance criteria\n\n- `./test.sh` passes (both the existing case and the new --shout case).\n- `python3 greet.py World` behavior unchanged.\n\n## Verification\n\n- `./test.sh`'
echo "+ seams plan --seam 1 --checklist CH-001 --slug shout-flag --tier 2 --title 'Add --shout flag to greet.py' <<body"
printf '%s\n' "$body" | seams plan --seam 1 --checklist CH-001 --slug shout-flag --tier 2 --title 'Add --shout flag to greet.py'
run seams record .seams/FIX-75/0001-CH-001-shout-flag-plan.md --outcome approved --source agent-session:plan-rev-1

# ── Seam 0002 (t1): scope recorded (t1 launches straight off the scope) ─────
cat > .seams/FIX-75/0002-CH-002-version-typo-scope.md <<'SCOPE'
---
artifact: seam_scope
issue: FIX-75
seam_id: "0002"
checklist_ids: [CH-002]
accomplishes: "Fix the typo'd VERSION_LABEL constant in greet.py (verison -> version)"
boundary: "greet.py only, one string constant"
provisional_tier: 1
created_by: seam_scoper
---
SCOPE
run seams record .seams/FIX-75/0002-CH-002-version-typo-scope.md --outcome recorded \
  --source agent-session:scoper-1 \
  --details "t1: one-line string constant fix, no behavior surface beyond the label"

echo "── final state ──"
run seams state
