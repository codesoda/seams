#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Guards template/ and build/ against five stale pre-slot process phrases.
# "before commit\b" deliberately excludes procedural "before committing" text.
# The seven slot-aware exemptions are content anchors, never path:line pins;
# dead-anchor diagnostics keep that allowlist self-pruning when wording changes.
# The four SIZING anchors came from the 3647030/cfbce23 de-biasing: they argue
# *for* multi-slot seams, so they must say "one commit" to name the thing they
# are arguing against. Rewording them to "a single commit" would evade the
# pattern without earning the exemption — declare them instead.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-template-guard-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() {
  printf 'Assertion failed: %s\n' "$1" >&2
  [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2
  exit 1
}
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { ! grep -Fq -e "$2" <<<"$1" || fail "$3: unexpectedly found '$2'" "$1"; }

ANCHOR_ONE_COMMIT_LANDS='lands as one commit understood and verified on its own'
ANCHOR_ONE_COMMIT_DEFAULT='one commit by default, or the declared Planned Commits sequence'
ANCHOR_ONE_SEAM_PR="Usually one seam = one PR; its branch carries the seam's single commit"
ANCHOR_ONE_COMMIT_SIZING_CEREMONY="A boundary drawn below one commit's"
ANCHOR_ONE_COMMIT_SIZING_LEGIT='genuinely one commit is a legitimate single-commit seam'
ANCHOR_ONE_COMMIT_SIZING_SELFCHECK='more than one commit, does it declare'
ANCHOR_ONE_COMMIT_SIZING_UNDERSCOPE="for a fraction of one commit's work"

run_guard() {
  [[ "$#" -gt 0 ]] || { printf 'guard requires at least one scan root\n' >&2; return 2; }

  # Parallel arrays are the family table: each family has one ERE pattern.
  local -a families=(
    'one-commit'
    'one-seam-one-pr'
    'staged-review'
    'before-commit-gate'
    'never-runs-verification'
  )
  local -a patterns=(
    'one commit'
    'one seam = one PR'
    '[Ss]taged review before commit'
    'before commit\b'
    'never runs verification'
  )
  # Anchor rows are family|exact-content. Families absent here allow no matches.
  local -a anchor_rows=(
    "one-commit|$ANCHOR_ONE_COMMIT_LANDS"
    "one-commit|$ANCHOR_ONE_COMMIT_DEFAULT"
    "one-commit|$ANCHOR_ONE_COMMIT_SIZING_CEREMONY"
    "one-commit|$ANCHOR_ONE_COMMIT_SIZING_LEGIT"
    "one-commit|$ANCHOR_ONE_COMMIT_SIZING_SELFCHECK"
    "one-commit|$ANCHOR_ONE_COMMIT_SIZING_UNDERSCOPE"
    "one-seam-one-pr|$ANCHOR_ONE_SEAM_PR"
  )

  local failed=0
  local i family pattern matches filtered grep_status row anchor_family anchor line
  for ((i = 0; i < ${#families[@]}; i++)); do
    family="${families[$i]}"
    pattern="${patterns[$i]}"
    matches=''
    grep_status=0
    matches="$(grep -rInE -I -- "$pattern" "$@")" || grep_status=$?
    if ((grep_status > 1)); then
      printf 'guard grep failed for family %s (status %s)\n' "$family" "$grep_status" >&2
      return "$grep_status"
    fi

    filtered="$matches"
    for row in "${anchor_rows[@]}"; do
      anchor_family="${row%%|*}"
      anchor="${row#*|}"
      if [[ "$anchor_family" == "$family" ]]; then
        filtered="$(printf '%s\n' "$filtered" | grep -Fv -- "$anchor" || true)"
      fi
    done
    if [[ -n "$filtered" ]]; then
      while IFS= read -r line; do
        printf 'STALE[%s]: %s\n' "$family" "$line" >&2
      done <<<"$filtered"
      failed=1
    fi

    for row in "${anchor_rows[@]}"; do
      anchor_family="${row%%|*}"
      anchor="${row#*|}"
      if [[ "$anchor_family" == "$family" ]] && ! grep -Fq -- "$anchor" <<<"$matches"; then
        printf 'DEAD-ANCHOR[%s]: %s\n' "$family" "$anchor" >&2
        failed=1
      fi
    done
  done

  return "$failed"
}

# 1. The real repository scan must be stale-phrase clean with all anchors live.
out=''
out="$(cd "$ROOT" && run_guard template build 2>&1)" || fail 'real template/build guard scan failed' "$out"
printf 'PASS repo scan\n'

# 2. All anchors are live, so only the planted stale-review branch may fail.
stale_fixture="$TMP_ROOT/stale-phrase"
mkdir -p "$stale_fixture"
# The planted stale phrase stays on line 4 — the diagnostic below pins it there,
# so every added anchor appends after it.
printf '%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n' \
  "$ANCHOR_ONE_COMMIT_LANDS" \
  "$ANCHOR_ONE_COMMIT_DEFAULT" \
  "$ANCHOR_ONE_SEAM_PR" \
  'staged review before commit' \
  "$ANCHOR_ONE_COMMIT_SIZING_CEREMONY" \
  "$ANCHOR_ONE_COMMIT_SIZING_LEGIT" \
  "$ANCHOR_ONE_COMMIT_SIZING_SELFCHECK" \
  "$ANCHOR_ONE_COMMIT_SIZING_UNDERSCOPE" >"$stale_fixture/stale.md"
out=''
if out="$(run_guard "$stale_fixture" 2>&1)"; then
  fail 'stale-phrase fixture unexpectedly passed' "$out"
fi
stale_diagnostic="STALE[staged-review]: $stale_fixture/stale.md:4:staged review before commit"
assert_contains "$out" 'STALE[staged-review]:' 'stale fixture diagnostic family'
assert_contains "$out" "$stale_diagnostic" 'stale fixture diagnostic path and line'
assert_not_contains "$out" 'DEAD-ANCHOR' 'stale fixture branch isolation'
printf '%s\n' "$out"
printf 'PASS stale-phrase rejection\n'

# 3. Omit exactly the second one-commit anchor; no stale residual may exist.
dead_fixture="$TMP_ROOT/dead-anchor"
mkdir -p "$dead_fixture"
printf '%s\n%s\n%s\n%s\n%s\n%s\n' \
  "$ANCHOR_ONE_COMMIT_LANDS" \
  "$ANCHOR_ONE_SEAM_PR" \
  "$ANCHOR_ONE_COMMIT_SIZING_CEREMONY" \
  "$ANCHOR_ONE_COMMIT_SIZING_LEGIT" \
  "$ANCHOR_ONE_COMMIT_SIZING_SELFCHECK" \
  "$ANCHOR_ONE_COMMIT_SIZING_UNDERSCOPE" >"$dead_fixture/anchors.md"
out=''
if out="$(run_guard "$dead_fixture" 2>&1)"; then
  fail 'dead-anchor fixture unexpectedly passed' "$out"
fi
dead_diagnostic="DEAD-ANCHOR[one-commit]: $ANCHOR_ONE_COMMIT_DEFAULT"
assert_contains "$out" "$dead_diagnostic" 'dead-anchor fixture diagnostic'
assert_not_contains "$out" 'STALE[' 'dead-anchor fixture branch isolation'
printf '%s\n' "$out"
printf 'PASS dead-anchor rejection\n'
