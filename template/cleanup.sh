#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  .seams/cleanup.sh [--force] [--dry-run] [-h|--help]

Tear down the local SEAMS scaffolding in the current git checkout:
- stop any dispatch broker whose cwd is this checkout's .seams directory
- remove root symlinks that point into .seams (for example ./seams.sh)
- remove .seams/

By default this refuses to remove an unfinished session. Use --force only after
human confirmation (for example from /seams cleanup). This does not drop databases;
run the project worktree DB cleanup separately when needed.
USAGE
}

log() { printf '[seams-cleanup] %s\n' "$*" >&2; }
die() { printf '[seams-cleanup] ERROR: %s\n' "$*" >&2; exit 1; }

FORCE=0
DRY_RUN=0
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --force|-f) FORCE=1; shift ;;
    --dry-run|-n) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown argument: $1" ;;
  esac
done

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run from inside the checkout to clean up"
ROOT="$(cd "$ROOT" && pwd -P)"
SEAMS_DIR="$ROOT/.seams"

if [[ ! -e "$SEAMS_DIR" ]]; then
  log "nothing to clean up: $SEAMS_DIR does not exist"
  exit 0
fi

phase="unknown"
if [[ -x "$SEAMS_DIR/reconstruct-state.sh" ]]; then
  phase="$((cd "$ROOT" && "$SEAMS_DIR/reconstruct-state.sh") 2>/dev/null | awk '/^phase:[[:space:]]/{print $2; exit}' || true)"
fi

done_value=""
if [[ -f "$SEAMS_DIR/seams.toml" ]]; then
  done_value="$(yq -p toml -oy -r '.seams.done // ""' "$SEAMS_DIR/seams.toml")"
elif [[ -f "$SEAMS_DIR/.env.seams" ]]; then
  done_value="$(awk -F= '$1 == "SEAMS_DONE" { v = substr($0, index($0, "=") + 1); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v; exit }' "$SEAMS_DIR/.env.seams")"
fi
case "$(printf '%s' "$done_value" | tr '[:upper:]' '[:lower:]')" in
  1|true|yes|done) done_truthy=1 ;;
  *) done_truthy=0 ;;
esac

if [[ "$FORCE" != "1" && "$phase" != "finished" && "$done_truthy" != "1" ]]; then
  die "session appears unfinished (phase: ${phase:-unknown}); re-run with --force only after confirmation"
fi

run() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '[seams-cleanup] dry-run: '
    printf '%q ' "$@"
    printf '\n'
  else
    "$@"
  fi
}

# Stop only brokers rooted in this checkout's .seams directory. Other worktrees may
# have their own dispatch brokers and must not be touched.
if command -v pgrep >/dev/null 2>&1 && command -v lsof >/dev/null 2>&1; then
  while IFS= read -r pid; do
    [[ -n "$pid" ]] || continue
    cwd="$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' || true)"
    case "$cwd" in
      "$SEAMS_DIR"|"$SEAMS_DIR"/*)
        log "stopping dispatch broker $pid (cwd=$cwd)"
        run kill "$pid" || true
        ;;
    esac
  done < <(pgrep -f 'dispatch .*serve' 2>/dev/null || true)
else
  log "pgrep/lsof unavailable; skipping broker lookup"
fi

# Remove root-level convenience symlinks that point into .seams. This intentionally
# scans only direct children of the checkout root.
for path in "$ROOT"/*; do
  [[ -L "$path" ]] || continue
  target="$(readlink "$path")"
  case "$target" in
    .seams/*|"$SEAMS_DIR"/*)
      log "removing symlink ${path#$ROOT/} -> $target"
      run rm -f "$path"
      ;;
  esac
done

log "removing .seams/"
run rm -rf "$SEAMS_DIR"
log "done (database/env cleanup, if any, is project-specific and was not run)"
