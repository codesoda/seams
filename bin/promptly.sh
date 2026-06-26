#!/usr/bin/env bash
set -euo pipefail

VERSION="0.1.0"

usage() {
  cat <<'USAGE'
Usage:
  promptly <file.md>
  promptly render <file.md>
  promptly --help
  promptly --version

Render a Markdown prompt template to stdout.

Includes:
  {{@relative/path.md}}

Include paths are resolved relative to the file that contains the include.
Includes are recursive. Circular includes are rejected by tracking the active
include stack.

Examples:
  promptly agent.md > .pi/agents/agent.md
  promptly render templates/seam-planner.md > template/pi/agents/seam-planner.md
USAGE
}

die() { printf 'promptly: ERROR: %s\n' "$*" >&2; exit 1; }

canonical_file() {
  local file="$1" dir base
  [[ -f "$file" ]] || die "file not found: $file"
  dir="$(cd "$(dirname "$file")" && pwd -P)"
  base="$(basename "$file")"
  printf '%s/%s' "$dir" "$base"
}

stack_contains() {
  local needle="$1" item
  shift || true
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

print_cycle_and_die() {
  local repeated="$1" item in_cycle=0
  shift || true
  printf 'promptly: ERROR: circular include detected:\n' >&2
  for item in "$@"; do
    if [[ "$item" == "$repeated" ]]; then in_cycle=1; fi
    if [[ "$in_cycle" == "1" ]]; then printf '  %s\n' "$item" >&2; fi
  done
  printf '  %s\n' "$repeated" >&2
  exit 1
}

render_file() {
  local file="$1"
  shift || true
  local abs dir line rest before after after_open include raw include_abs did_include

  abs="$(canonical_file "$file")"
  if stack_contains "$abs" "$@"; then
    print_cycle_and_die "$abs" "$@"
  fi

  dir="$(dirname "$abs")"

  while IFS= read -r line || [[ -n "$line" ]]; do
    rest="$line"
    did_include=0
    # Expand each {{@...}} marker left to right. Match the FIRST marker via
    # parameter expansion (a greedy regex would skip earlier markers on lines
    # with more than one include).
    while [[ "$rest" == *'{{@'* ]]; do
      before="${rest%%'{{@'*}"
      after_open="${rest#*'{{@'}"
      # No closing }} on this line: leave the remainder untouched and stop.
      [[ "$after_open" == *'}}'* ]] || break
      raw="${after_open%%'}}'*}"
      # Strip optional trailing whitespace the original regex allowed before }}.
      raw="${raw%"${raw##*[![:space:]]}"}"
      # A valid marker name has no whitespace and no '}' (the original [^}\ ]+
      # charset). Anything else is not an include: emit the literal "{{@" and
      # keep scanning the rest of the line for real markers.
      if [[ -z "$raw" || "$raw" == *[[:space:]]* || "$raw" == *'}'* ]]; then
        printf '%s' "${before}{{@"
        rest="$after_open"
        continue
      fi
      after="${after_open#*'}}'}"
      printf '%s' "$before"
      case "$raw" in
        /*) include="$raw" ;;
        *)  include="$dir/$raw" ;;
      esac
      include_abs="$(canonical_file "$include")"
      render_file "$include_abs" "$@" "$abs"
      rest="$after"
      did_include=1
    done
    # When an include fully consumed the line, the rendered file already
    # supplied the trailing newline -- don't add a second (blank) one.
    if [[ "$did_include" == 1 && -z "$rest" ]]; then
      continue
    fi
    printf '%s\n' "$rest"
  done < "$abs"
}

main() {
  local cmd file
  cmd="${1:-}"
  case "$cmd" in
    -h|--help|help) usage; exit 0 ;;
    --version|version) printf '%s\n' "$VERSION"; exit 0 ;;
    render)
      file="${2:-}"
      [[ -n "$file" ]] || die "missing file"
      [[ $# -eq 2 ]] || die "render accepts exactly one file"
      render_file "$file"
      ;;
    "") usage >&2; exit 2 ;;
    *)
      [[ $# -eq 1 ]] || die "expected one file, or use: promptly render <file.md>"
      render_file "$cmd"
      ;;
  esac
}

main "$@"
