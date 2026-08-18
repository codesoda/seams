#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1 SEAMS_SKIP_PI_EXTENSION=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-cleanup-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'Assertion failed: %s\n' "$1" >&2; exit 1; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'"; }

main="$TMP_ROOT/main"
mkdir -p "$main"
git init -q "$main"
git -C "$main" config user.name "SEAMS cleanup test"
git -C "$main" config user.email "seams-cleanup@example.test"
printf '# fixture\n' >"$main/README.md"
git -C "$main" add .
git -C "$main" commit -qm seed
mkdir -p "$main/.worktrees"

make_session() {
  local name="$1" title="$2" path
  git -C "$main" worktree add -q "$main/.worktrees/$name" -b "feat/$name"
  path="$main/.worktrees/$name"
  mkdir -p "$path/.seams/$name" "$path/docs/plans"
  cat >"$path/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
done = true
plan = "docs/plans/master.md"
TOML
  cat >"$path/docs/plans/master.md" <<PLAN
---
artifact: master_plan
issue: $name
title: "$title"
---
PLAN
}

make_session cleanup-one "Remove stale imports"
make_session cleanup-two "Consolidate retry handling"

# The no-argument main-checkout form is a picker and reads purpose, progress,
# and done from each registered worktree's own scaffold.
out="$(cd "$main" && printf 'q\n' | HOME="$TMP_ROOT/home" SEAMS_HOME="$ROOT" "$SEAMS" cleanup 2>&1)"
assert_contains "$out" 'Purpose: Remove stale imports' 'picker shows first purpose'
assert_contains "$out" 'Progress: 0 shipped, 0 in flight' 'picker shows progress'
assert_contains "$out" 'Done: yes' 'picker shows done state'

# A single selection line can select multiple sessions; each then goes through
# the existing confirmation/archive/removal path.
out="$(cd "$main" && printf '1 2\ny\ny\n' | HOME="$TMP_ROOT/home" SEAMS_HOME="$ROOT" "$SEAMS" cleanup 2>&1)"
[[ ! -d "$main/.worktrees/cleanup-one" ]] || fail 'first selected worktree remains'
[[ ! -d "$main/.worktrees/cleanup-two" ]] || fail 'second selected worktree remains'
assert_contains "$out" 'archived to' 'selected sessions use archive path'

printf 'seams-cleanup-scenarios: OK\n'
