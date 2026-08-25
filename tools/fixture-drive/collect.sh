#!/usr/bin/env bash
# collect.sh — assemble one result row for a completed drive, from truth
# artifacts only (breadcrumbs, run artifact, ledger, usage) plus the pi
# workflow run record for tokens/cost. Prints the row; --append writes it
# to results/results.jsonl in this tree.
#
# usage: collect.sh --root <scratch-root> [--label <name>] [--append]
# Harvested from the GH-75 exit-criteria drive (issue #80).
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT=""; LABEL=""; APPEND=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --label) LABEL="$2"; shift 2 ;;
    --append) APPEND=1; shift ;;
    *) echo "usage: collect.sh --root <scratch-root> [--label <name>] [--append]" >&2; exit 1 ;;
  esac
done
[[ -n "$ROOT" && -f "$ROOT/provenance.json" ]] || { echo "collect.sh: --root must name a make-fixture.sh output" >&2; exit 1; }

ROW="$(ROOT="$ROOT" LABEL="$LABEL" python3 - <<'PY'
import glob, json, os, sys

root = os.environ["ROOT"]
label = os.environ.get("LABEL", "")
fixture = os.path.join(root, "fixture")
rec = os.path.join(fixture, ".seams", "FIX-75", "records")

def jsonl(path):
    rows = []
    try:
        with open(path) as f:
            for line in f:
                line = line.strip()
                if line:
                    rows.append(json.loads(line))
    except FileNotFoundError:
        pass
    return rows

prov = json.load(open(os.path.join(root, "provenance.json")))
crumbs = jsonl(os.path.join(rec, "workflows.jsonl"))
completed = [c for c in crumbs if c.get("event") == "completed"]
if not completed:
    sys.exit("collect: no completion breadcrumb yet — drive still running or never launched")
last = completed[-1]
run_id = last.get("run_id", "")

artifact = {}
apath = os.path.join(rec, "workflows", f"{run_id}.json")
if os.path.exists(apath):
    artifact = json.load(open(apath))

ledger = jsonl(os.path.join(rec, "ledger.jsonl"))
review_rounds = sum(1 for r in ledger if r.get("outcome") == "changes_requested")
illegal = None  # rejected records never reach the ledger; count is external

# tokens/cost: newest pi workflow run record for the fixture project key.
tokens = cost = None
runs = sorted(
    glob.glob(os.path.expanduser("~/.pi/workflows/projects/fixture-*/runs/*.json")),
    key=os.path.getmtime, reverse=True)
for rp in runs:
    try:
        rr = json.load(open(rp))
    except Exception:
        continue
    tokens = rr.get("totalTokens") or rr.get("tokens")
    cost = rr.get("totalCost") or rr.get("cost")
    break

wall = None
tfile = os.path.join(root, f"{label}-times.txt") if label else None
if tfile and os.path.exists(tfile):
    wall = open(tfile).read().split()

row = {
    "label": label or run_id,
    "recorded_at": last.get("recorded_at"),
    "seams_sha": prov.get("seams_sha"),
    "fixture_version": prov.get("fixture_version"),
    "workflow": last.get("workflow"),
    "run_id": run_id,
    "status": last.get("status"),
    "phases_completed": (artifact.get("phasesCompleted")
                         if artifact.get("phasesCompleted") is not None
                         else last.get("phases_completed")),
    "phases_skipped": (artifact.get("phasesSkipped")
                       if artifact.get("phasesSkipped") is not None
                       else last.get("phases_skipped")),
    "divergence": last.get("divergence"),
    "review_rounds": review_rounds,
    "escalation": (artifact.get("escalation") or {}).get("reason"),
    "advisory_count": len(artifact.get("advisory") or []),
    "wall_clock": wall,
    "tokens": tokens,
    "cost": cost,
}
print(json.dumps(row))
PY
)"

printf '%s\n' "$ROW"
if [[ "$APPEND" == 1 ]]; then
  mkdir -p "$HERE/results"
  printf '%s\n' "$ROW" >> "$HERE/results/results.jsonl"
  echo "[collect] appended to $HERE/results/results.jsonl" >&2
fi
