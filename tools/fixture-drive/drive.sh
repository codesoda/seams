#!/usr/bin/env bash
# drive.sh — launch one fixture seam drive: a headless pi session in the
# fixture that runs the saved seam workflow in the FOREGROUND, watch-dogged
# via the completion breadcrumb (the pi turn can outlive the workflow; the
# breadcrumb is truth, so we key shutdown off it).
#
# usage: drive.sh --root <scratch-root> <t1|t2> [--label <name>] [--max-seconds N]
#   t2 drives seam 0001 through seam-t2; t1 drives seam 0002 through seam-t1.
#   Re-running t2 with the same args IS the R14 relaunch/fast-forward probe.
#
# Harvested from the GH-75 exit-criteria drive (issue #80).
set -uo pipefail

ROOT=""; KIND=""; LABEL=""; MAX=3600
while [[ $# -gt 0 ]]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --label) LABEL="$2"; shift 2 ;;
    --max-seconds) MAX="$2"; shift 2 ;;
    t1|t2) KIND="$1"; shift ;;
    *) echo "usage: drive.sh --root <scratch-root> <t1|t2> [--label <name>] [--max-seconds N]" >&2; exit 1 ;;
  esac
done
[[ -n "$ROOT" && -f "$ROOT/env" && -n "$KIND" ]] || { echo "drive.sh: need --root (make-fixture.sh output) and t1|t2" >&2; exit 1; }
# shellcheck disable=SC1091
source "$ROOT/env"
[[ -n "$LABEL" ]] || LABEL="drive-$KIND-$(date -u +%Y%m%dT%H%M%SZ)"
cd "$ROOT/fixture"

if [[ "$KIND" == t2 ]]; then
  WF=seam-t2; SEAM=0001; TIER=t2
else
  WF=seam-t1; SEAM=0002; TIER=t1
fi
[[ -f ".pi/workflows/saved/$WF.json" ]] || { echo "drive.sh: $WF.json not installed (seams commit predates #75 stack?)" >&2; exit 1; }

PROMPT="Call the workflow tool now with background: false and script being exactly: export const meta = { name: 'drive_$KIND', description: 'fixture-drive $KIND', phases: [{ title: 'Drive' }] }; return await workflow('$WF', { issue: 'FIX-75', seam: '$SEAM', tier: '$TIER', packet: '' }); Print the full JSON result verbatim. Do nothing else."

WF_LOG=.seams/FIX-75/records/workflows.jsonl
BASE_COMPLETED=$(grep -c '"event":"completed"' "$WF_LOG" 2>/dev/null || echo 0)
OUT="$ROOT/$LABEL-output.log"
date -u +%FT%TZ >"$ROOT/$LABEL-times.txt"
echo "[drive] $LABEL: launching $WF for seam $SEAM (log: $OUT)" >&2
pi -p --no-session "$PROMPT" >"$OUT" 2>&1 &
PI_PID=$!
SECS=0
while kill -0 $PI_PID 2>/dev/null; do
  sleep 10; SECS=$((SECS+10))
  NOW_COMPLETED=$(grep -c '"event":"completed"' "$WF_LOG" 2>/dev/null || echo 0)
  if [[ "$NOW_COMPLETED" -gt "$BASE_COMPLETED" ]]; then
    # workflow closed out; give pi 90s to print + exit, then kill
    for _ in 1 2 3 4 5 6 7 8 9; do kill -0 $PI_PID 2>/dev/null || break; sleep 10; done
    if kill -0 $PI_PID 2>/dev/null; then
      echo "[drive] workflow completed; pi still alive after grace — killing" >>"$OUT"
      kill $PI_PID 2>/dev/null; sleep 2; kill -9 $PI_PID 2>/dev/null
    fi
    break
  fi
  if [[ $SECS -ge $MAX ]]; then
    echo "[drive] max time reached — killing pi" >>"$OUT"
    kill $PI_PID 2>/dev/null; sleep 2; kill -9 $PI_PID 2>/dev/null
    break
  fi
done
wait $PI_PID 2>/dev/null
date -u +%FT%TZ >>"$ROOT/$LABEL-times.txt"
echo "[drive] done: $LABEL (${SECS}s poll loop) — collect with: collect.sh --root $ROOT --label $LABEL" >&2
