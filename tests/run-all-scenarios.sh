#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# Never leak a resident per-user daemon from hermetic scenario runs. The
# dedicated daemon suite explicitly unsets this while using a stub binary.
export SEAMS_NO_DAEMON=1

# Hermetic git identity. Most suites build throwaway repos and commit in them;
# only three (author, cleanup, daemon) set a per-repo identity, so the rest
# silently inherited whatever ambient `git config --global` the host happened to
# have. That is not hermetic: it passed on dev machines and macOS CI images and
# failed on ubuntu-latest with "fatal: empty ident name". Exporting the identity
# here covers every suite without each having to remember, and keeps the run
# independent of host git config. Suites that set their own identity still win,
# since per-repo config overrides these.
export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-SEAMS scenario runner}"
export GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-scenarios@seams.invalid}"
export GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-SEAMS scenario runner}"
export GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-scenarios@seams.invalid}"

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
