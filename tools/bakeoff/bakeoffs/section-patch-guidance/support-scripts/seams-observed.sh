#!/usr/bin/env bash
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
root="$(git -C "$here" rev-parse --show-toplevel)"
workspace="$(pwd -P)"
metadata="$workspace/.bakeoff-fixture.json"
[[ -f "$metadata" ]] || { echo "observed seams wrapper must run from an assigned candidate workspace" >&2; exit 2; }
plan_rel="$(yq -p json -oy -r '.plan' "$metadata")"
candidate="$(yq -p json -oy -r '.candidate' "$metadata")"
plan="$workspace/$plan_rel"
chain="$workspace/.bakeoff-command-chain.jsonl"
sha_file() { [[ -f "$1" ]] && shasum -a 256 "$1" | awk '{print $1}' || true; }
before="$(sha_file "$plan")"
started="$(date -u +%s)"
set +e
SEAMS_NO_DAEMON=1 "$root/bin/seams.sh" "$@"
rc=$?
set -e
after="$(sha_file "$plan")"
finished="$(date -u +%s)"
python3 - "$chain" "$candidate" "$before" "$after" "$rc" "$started" "$finished" "$@" <<'PY'
import json
from pathlib import Path
import sys
chain, candidate, before, after, rc, started, finished, *args = sys.argv[1:]
row = {
    "schema": "seams.section-patch-guidance.command-chain.v1",
    "candidate": candidate,
    "before_sha256": before or None,
    "after_sha256": after or None,
    "exit": int(rc),
    "started_epoch": int(started),
    "finished_epoch": int(finished),
    "argv": args,
}
with Path(chain).open("a") as handle:
    handle.write(json.dumps(row, separators=(",", ":")) + "\n")
PY
exit "$rc"
