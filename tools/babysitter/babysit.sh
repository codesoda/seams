#!/usr/bin/env bash
# babysit.sh — launch a babysitter session for a live SEAMS run.
# Seams-author instrument; see PROMPT.md for the full contract.
#
# usage: tools/babysitter/babysit.sh [worktree-path]
#   With a path: the babysitter attaches immediately.
#   Without: it asks where the seams project is running.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
PROMPT="$HERE/PROMPT.md"
[[ -f "$PROMPT" ]] || { echo "babysit: PROMPT.md missing next to this script" >&2; exit 1; }
command -v pi >/dev/null || { echo "babysit: pi not found on PATH" >&2; exit 1; }

if [[ $# -ge 1 ]]; then
  target="$(cd "$1" && pwd)" || { echo "babysit: bad path: $1" >&2; exit 1; }
  exec pi -n babysitter --append-system-prompt "$PROMPT" "Babysit the seams project running at $target"
else
  exec pi -n babysitter --append-system-prompt "$PROMPT"
fi
