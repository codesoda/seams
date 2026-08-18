#!/usr/bin/env bash
set -euo pipefail

[[ "$#" == 2 ]] || { echo "usage: setup-workspace.sh <task-1|task-2|task-3> <workspace>" >&2; exit 2; }
task="$1"; requested="$2"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
experiment="$(cd "$here/.." && pwd -P)"
root="$(git -C "$experiment" rev-parse --show-toplevel)"

case "$task" in
  task-1) issue=REV-PATCH-1; checklist=REV-001; slug=tenant-auth ;;
  task-2) issue=REV-PATCH-2; checklist=REV-002; slug=worker-retry ;;
  task-3) issue=REV-PATCH-3; checklist=REV-003; slug=lease-store ;;
  *) echo "unknown task: $task" >&2; exit 2 ;;
esac

mkdir -p "$(dirname "$requested")"
workspace="$(cd "$(dirname "$requested")" && pwd -P)/$(basename "$requested")"
expected="$experiment/results/workspaces"
candidate="$(basename "$workspace")"
[[ "$(dirname "$workspace")" == "$expected" && "$candidate" =~ ^candidate-[0-9]+$ ]] || {
  echo "workspace must be this experiment's results/workspaces/candidate-N path: $workspace" >&2
  exit 2
}
[[ ! -e "$workspace" ]] || { echo "candidate workspace already exists; archive the attempt before retrying: $workspace" >&2; exit 2; }

mkdir -p "$workspace/.seams/$issue"
git init -q "$workspace"
git -C "$workspace" config user.name "SEAMS bakeoff fixture"
git -C "$workspace" config user.email "seams-bakeoff@example.test"
cat >"$workspace/.seams/seams.toml" <<TOML
[seams]
issue = "$issue"
branch_prefix = "eval/$issue-"
TOML
plan="$workspace/.seams/$issue/0001-$checklist-$slug-plan.md"
cp "$experiment/fixtures/$task/initial-plan.md" "$plan"
fixture_sha="$(shasum -a 256 "$experiment/fixtures/$task/initial-plan.md" | awk '{print $1}')"
cat >"$workspace/.bakeoff-fixture.json" <<JSON
{"schema":"seams.section-patch-guidance.fixture.v1","candidate":"$candidate","task":"$task","issue":"$issue","checklist":"$checklist","plan":".seams/$issue/${plan##*/}","fixture_sha256":"$fixture_sha"}
JSON
rm -f "$workspace/.seams/commands.jsonl"
git -C "$workspace" add .
git -C "$workspace" commit -qm fixture

printf 'WORKSPACE=%q\nPLAN=%q\nSEAMS=%q\n' "$workspace" "$plan" "$experiment/support-scripts/seams-observed.sh"
