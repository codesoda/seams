#!/usr/bin/env bash
set -euo pipefail

# Lean SEAMS state packet: the workflow phase (what seams.sh loops on and the
# coordinator acts on) plus the minimal identifying config. It deliberately does
# NOT list seam artifacts, skim front matter, dump git, or read plan/report bodies
# — the coordinator pulls that on demand (see prompts/shared/front-matter.md and
# its read allowlist). Issue identity comes ONLY from .env.seams, never guessed
# from stray .seams/GH-* directories.

ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
cd "$ROOT"

CONFIG_FILE=""
if [[ -f .seams/.env.seams ]]; then
  CONFIG_FILE=.seams/.env.seams
elif [[ -f .env.seams ]]; then
  CONFIG_FILE=.env.seams
fi

parse_config_value() {
  local key=$1
  local file=$2
  awk -F= -v key="$key" '
    $0 ~ /^[[:space:]]*#/ { next }
    $1 == key {
      value = substr($0, index($0, "=") + 1)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
      gsub(/^"|"$/, "", value)
      if (substr(value, 1, 1) == "'" && substr(value, length(value), 1) == "'") {
        value = substr(value, 2, length(value) - 2)
      }
      print value
      exit
    }
  ' "$file"
}

ISSUE=""
PLAN=""
BRANCH_PREFIX=""
DONE=""
if [[ -n "$CONFIG_FILE" ]]; then
  ISSUE=$(parse_config_value SEAMS_ISSUE "$CONFIG_FILE" || true)
  PLAN=$(parse_config_value SEAMS_PLAN "$CONFIG_FILE" || true)
  BRANCH_PREFIX=$(parse_config_value SEAMS_BRANCH_PREFIX "$CONFIG_FILE" || true)
  DONE=$(parse_config_value SEAMS_DONE "$CONFIG_FILE" || true)
fi

# Derive the workflow phase that seams.sh loops on and the coordinator acts on.
#   bootstrap_incomplete - no config file or no issue yet
#   needs_source_plan    - no SEAMS_PLAN, or the plan file is missing
#   seams_in_progress    - a plan exists and work remains
#   finished             - the coordinator set SEAMS_DONE after the last seam
case "$(printf '%s' "${DONE:-}" | tr '[:upper:]' '[:lower:]')" in
  1 | true | yes | done) DONE_TRUTHY=1 ;;
  *) DONE_TRUTHY=0 ;;
esac

PHASE="seams_in_progress"
NEXT_ACTION="Carve the next narrow seam from the plan."
if [[ -z "$CONFIG_FILE" || -z "$ISSUE" ]]; then
  PHASE="bootstrap_incomplete"
  NEXT_ACTION="Run setup.sh to create .seams/.env.seams (SEAMS_ISSUE / SEAMS_BRANCH_PREFIX)."
elif [[ "$DONE_TRUTHY" -eq 1 ]]; then
  PHASE="finished"
  NEXT_ACTION="SEAMS_DONE is set; all checklist items are committed. Nothing to do."
elif [[ -z "$PLAN" || ! -f "$PLAN" ]]; then
  PHASE="needs_source_plan"
  NEXT_ACTION="Run the source-plan phase, then record SEAMS_PLAN."
fi

cat <<EOF
# SEAMS State Packet

## Phase
phase: $PHASE
next_action: $NEXT_ACTION

## Config
config_file: ${CONFIG_FILE:-none}
issue: ${ISSUE:-none}
plan: ${PLAN:-none}
branch_prefix: ${BRANCH_PREFIX:-none}
checkout: $ROOT
branch: $(git branch --show-current 2>/dev/null || true)
EOF
