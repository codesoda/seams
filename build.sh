#!/usr/bin/env bash
# Stage 1 (dist build): render every pi agent source into build/, expanding
# shared `{{@...}}` partials and leaving `{{@config/...}}` markers for the
# per-project `seams build` step. Output is committed so curl installs ship
# fully shared-rendered agents without needing to render on the user's machine.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
SRC_DIR="$ROOT/template/pi/agents"
OUT_DIR="$ROOT/build/pi/agents"

log() { printf '[seams build.sh] %s\n' "$*" >&2; }

[[ -d "$SRC_DIR" ]] || { printf 'no agent sources at %s\n' "$SRC_DIR" >&2; exit 1; }

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

count=0
for src in "$SRC_DIR"/*.md; do
  [[ -e "$src" ]] || continue
  base="$(basename "$src")"
  # No --config: shared partials inline; {{@config/...}} markers pass through.
  # --no-log: this is an internal build call, not a top-level invocation.
  bash "$SEAMS" --no-log render "$src" --out "$OUT_DIR/$base"
  count=$((count + 1))
done

log "rendered $count agents -> ${OUT_DIR#"$ROOT"/}"
