#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# Never leak a resident per-user daemon from hermetic scenario runs. The
# dedicated daemon suite explicitly unsets this while using a stub binary.
export SEAMS_NO_DAEMON=1
shopt -s nullglob
suites=("$ROOT"/tests/seams-*-scenarios.sh)
count="${#suites[@]}"

printf 'suites discovered: %s\n' "$count"
if [[ "$count" -eq 0 ]]; then
  echo 'no scenario suites discovered' >&2
  exit 1
fi

names=()
statuses=()
durations=()
failed=0
for suite in "${suites[@]}"; do
  name="$(basename "$suite")"
  started="$(date +%s)"
  printf '\n==> %s\n' "$name"
  bash "$suite"
  status=$?
  finished="$(date +%s)"
  names+=("$name")
  statuses+=("$status")
  durations+=("$((finished - started))")
  [[ "$status" -eq 0 ]] || failed=1
done

printf '\n%-40s %6s %8s\n' 'suite' 'exit' 'seconds'
printf '%-40s %6s %8s\n' '----------------------------------------' '------' '--------'
for ((i=0; i<count; i++)); do
  printf '%-40s %6s %8s\n' "${names[$i]}" "${statuses[$i]}" "${durations[$i]}"
done

exit "$failed"
