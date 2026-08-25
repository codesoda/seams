#!/usr/bin/env bash
# babysit.sh — launch a babysitter session for a live SEAMS run.
# Seams-author instrument; see PROMPT.md for the full contract.
#
# PROMPT.md carries front matter (model / thinking / session_name) in the
# same style as template/pi/agents/*.md; this script parses it, strips it,
# and launches pi the same way run_coordinator boots the coordinator:
# the body is the FULL system prompt (replace mode), model and thinking
# become their own flags. Environment overrides:
#   BABYSIT_MODEL     overrides front-matter model (e.g. "anthropic/claude-opus-5")
#   BABYSIT_THINKING  overrides front-matter thinking (off|minimal|low|medium|high|xhigh)
#
# usage: tools/babysitter/babysit.sh [worktree-path]
#   With a path: the babysitter attaches immediately.
#   Without: it asks where the seams project is running.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
PROMPT_FILE="$HERE/PROMPT.md"
[[ -f "$PROMPT_FILE" ]] || { echo "babysit: PROMPT.md missing next to this script" >&2; exit 1; }
command -v pi >/dev/null || { echo "babysit: pi not found on PATH" >&2; exit 1; }

# ── Parse front matter (first '---' ... '---' block, key: value lines) ──────
fm_get() { # <key> — value from front matter, empty if absent
  awk -v key="$1" '
    NR==1 && $0=="---" { infm=1; next }
    infm && $0=="---" { exit }
    infm {
      idx = index($0, ":")
      if (idx > 0) {
        k = substr($0, 1, idx-1); gsub(/^[ \t]+|[ \t]+$/, "", k)
        if (k == key) {
          v = substr($0, idx+1); gsub(/^[ \t]+|[ \t]+$/, "", v)
          print v; exit
        }
      }
    }' "$PROMPT_FILE"
}

MODEL="${BABYSIT_MODEL:-$(fm_get model)}"
THINKING="${BABYSIT_THINKING:-$(fm_get thinking)}"
NAME="$(fm_get session_name)"; NAME="${NAME:-babysitter}"

# ── Strip front matter; the remainder is the system prompt ──────────────────
PROMPT_BODY="$(awk '
  NR==1 && $0=="---" { infm=1; next }
  infm && $0=="---" { infm=0; body=1; next }
  body || (NR==1 && $0!="---") { print }
  NR>1 && !infm && !body { print }' "$PROMPT_FILE")"
[[ -n "$PROMPT_BODY" ]] || { echo "babysit: PROMPT.md body is empty after front matter" >&2; exit 1; }

# Same conventions as run_coordinator (bin/seams.sh): replace-mode system
# prompt, per-flag model/thinking, long cache retention for a long-lived
# session with a large stable prompt.
ARGS=(--name "$NAME" --system-prompt "$PROMPT_BODY")
[[ -n "$MODEL" ]] && ARGS+=(--model "$MODEL")
[[ -n "$THINKING" ]] && ARGS+=(--thinking "$THINKING")
export PI_CACHE_RETENTION="${PI_CACHE_RETENTION:-long}"

if [[ $# -ge 1 ]]; then
  target="$(cd "$1" && pwd)" || { echo "babysit: bad path: $1" >&2; exit 1; }
  exec pi "${ARGS[@]}" "Babysit the seams project running at $target"
else
  exec pi "${ARGS[@]}"
fi
