#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  bash /path/to/seams/setup.sh [--config <dir>] [--force-dispatch] [-h|--help]

One-time SEAMS setup for a consumer repo (or worktree). Run it once from inside
the target git checkout; afterwards you just run ./seams.sh.

It creates a local .seams/ in the current checkout and wires it to this seams
project:

  symlinked from the seams template (shared, auto-updating):
    .seams/prompts              .seams/seams.sh
    .seams/reconstruct-state.sh .seams/README.md
    .seams/config/<file>        (per file — see --config)

  real local files (project / checkout specific):
    .seams/dispatch.config.toml (rendered: absolute cwd + prompt paths)
    .seams/.env.seams           (SEAMS_ISSUE / SEAMS_BRANCH_PREFIX / SEAMS_PLAN)
    .seams/<issue>/             (seam plans + reports)

  convenience:
    ./seams.sh -> .seams/seams.sh   (added to .git/info/exclude so it stays out
                                     of git status)

Options:
  --config <dir>   Per-file config override folder (e.g. docs/seams_config,
                   committed in the consumer repo). For each gating file, setup
                   links <dir>/<file> if present, else the template default;
                   extra files in <dir> are linked too. The dispatch config is
                   rendered from <dir>/dispatch.config.toml if present, else the
                   template default. Path is relative to the checkout root.
  --force-dispatch Re-render .seams/dispatch.config.toml even if it already
                   exists (otherwise an existing real file is left untouched).

Idempotent: re-running relinks the shared layer, preserves your .env.seams,
local config overrides, and (unless --force-dispatch) your dispatch config.
USAGE
}

log() { printf '[seams-setup] %s\n' "$*" >&2; }
die() { printf '[seams-setup] ERROR: %s\n' "$*" >&2; exit 1; }

trim() {
  local value="$*"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

prompt_required() {
  local label="$1" value=""
  while [[ -z "$value" ]]; do
    printf '%s: ' "$label" >&2
    IFS= read -r value || value=""
    value="$(trim "$value")"
  done
  printf '%s' "$value"
}

prompt_with_default() {
  local label="$1" default="$2" value=""
  printf '%s [%s]: ' "$label" "$default" >&2
  IFS= read -r value || value=""
  value="$(trim "$value")"
  [[ -z "$value" ]] && value="$default"
  printf '%s' "$value"
}

# number (582), #582, PR 582, GH-582, or a github.com issue/pull URL -> GH-NNN
normalize_issue_key() {
  local cleaned
  cleaned="$(trim "$1")"
  if [[ "$cleaned" =~ ^https?://[^[:space:]]*/(issues|pull)/([0-9]+) ]]; then
    printf 'GH-%s' "${BASH_REMATCH[2]}"; return
  fi
  cleaned="$(printf '%s' "$cleaned" | sed -E 's/^[Pp][Rr][[:space:]]*#?[[:space:]]*//; s/^#//')"
  if [[ "$cleaned" =~ ^[0-9]+$ ]]; then printf 'GH-%s' "$cleaned"; return; fi
  if [[ "$cleaned" =~ ^[Gg][Hh]-([A-Za-z0-9._-]+)$ ]]; then printf 'GH-%s' "${BASH_REMATCH[1]}"; return; fi
  die "Issue must be a number (582, #582), a key (GH-582), or a github.com issue/PR URL"
}

read_env_value() {
  local key="$1" file="$2"
  [[ -f "$file" ]] || return 0
  awk -F= -v k="$key" '
    $0 ~ /^[[:space:]]*#/ { next }
    $1 == k { v = substr($0, index($0, "=") + 1); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); gsub(/^"|"$/, "", v); print v; exit }
  ' "$file"
}

upsert_env_value() {
  local key="$1" val="$2" file="$3" tmp
  tmp="${file}.tmp.$$"
  if [[ -f "$file" ]]; then
    awk -v k="$key" -v v="$val" '
      BEGIN { done = 0 }
      $0 ~ "^" k "=" { print k "=" v; done = 1; next }
      { print }
      END { if (!done) print k "=" v }
    ' "$file" > "$tmp"
  else
    printf '%s=%s\n' "$key" "$val" > "$tmp"
  fi
  mv "$tmp" "$file"
}

resolve_existing_dir() { (cd "$1" && pwd -P); }

absolute_git_path() {
  local root="$1" path="$2"
  case "$path" in
    /*) printf '%s' "$path" ;;
    *)  printf '%s/%s' "$root" "$path" ;;
  esac
}

# Symlink a shared (template-owned) component. Re-points if it already targets a
# different template path; leaves a real local file in place as an override.
link_shared() {
  local target="$1" link="$2" label="$3"
  if [[ -L "$link" ]]; then
    local cur; cur="$(readlink "$link")"
    [[ "$cur" == "$target" ]] && { log "$label already linked"; return; }
    rm -f "$link"; ln -s "$target" "$link"; log "re-linked $label -> $target"; return
  fi
  [[ -e "$link" ]] && { log "$label exists locally; leaving as override"; return; }
  [[ -e "$target" ]] || die "template is missing $label at $target"
  ln -s "$target" "$link"; log "linked $label -> $target"
}

# Symlink a single config file only if nothing local exists there (so manual
# overrides — real files or hand-placed symlinks — are never clobbered).
link_config_file() {
  local target="$1" link="$2" label="$3"
  [[ -e "$link" || -L "$link" ]] && { log "$label exists; leaving as-is"; return; }
  [[ -e "$target" ]] || return 0
  ln -s "$target" "$link"; log "linked $label -> $target"
}

setup_config() {
  mkdir -p "$SEAMS_DIR/config"
  local f base src
  if [[ -d "$TEMPLATE/config" ]]; then
    for f in "$TEMPLATE"/config/*.md; do
      [[ -e "$f" ]] || continue
      base="$(basename "$f")"
      if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/$base" ]]; then src="$CONFIG_DIR/$base"; else src="$f"; fi
      link_config_file "$src" "$SEAMS_DIR/config/$base" "config/$base"
    done
  fi
  # Project-only config files that have no template counterpart.
  if [[ -n "$CONFIG_DIR" && -d "$CONFIG_DIR" ]]; then
    for f in "$CONFIG_DIR"/*.md; do
      [[ -e "$f" ]] || continue
      base="$(basename "$f")"
      [[ -f "$TEMPLATE/config/$base" ]] && continue
      link_config_file "$f" "$SEAMS_DIR/config/$base" "config/$base"
    done
  fi
}

# Render a real local dispatch config: absolute cwd (this checkout) and absolute
# prompt paths (through this checkout's .seams/prompts symlink). Making it a real
# local file is what lets every checkout — main or worktree — share one template
# without the cwd resolving to the wrong repo.
setup_dispatch() {
  local dst="$SEAMS_DIR/dispatch.config.toml" src
  if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/dispatch.config.toml" ]]; then
    src="$CONFIG_DIR/dispatch.config.toml"
  else
    src="$TEMPLATE/dispatch.config.toml"
  fi
  [[ -f "$src" ]] || die "no dispatch.config.toml template at $src"
  [[ -L "$dst" ]] && rm -f "$dst"
  if [[ -f "$dst" && "$FORCE_DISPATCH" != "1" ]]; then
    log "dispatch.config.toml exists; leaving as-is (--force-dispatch to re-render)"
    return
  fi
  sed -E \
    -e "s#^cwd[[:space:]]*=.*#cwd = \"$ROOT\"#" \
    -e "s#^prompt_file[[:space:]]*=[[:space:]]*\"prompts/#prompt_file = \"$ROOT/.seams/prompts/#" \
    "$src" > "$dst"
  log "rendered dispatch.config.toml (cwd=$ROOT, source=$src)"
}

# Add a pattern to this repo's local (uncommitted) ignore list, idempotently.
git_local_ignore() {
  local pattern="$1" exclude
  exclude="$(git rev-parse --git-path info/exclude 2>/dev/null || true)"
  [[ -n "$exclude" ]] || return 0
  mkdir -p "$(dirname "$exclude")"
  grep -qxF "$pattern" "$exclude" 2>/dev/null || printf '%s\n' "$pattern" >> "$exclude"
}

# ── Args ─────────────────────────────────────────────────────────────────────
CONFIG_DIR=""
FORCE_DISPATCH=0
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --config) CONFIG_DIR="${2:-}"; [[ -n "$CONFIG_DIR" ]] || die "--config needs a directory"; shift 2 ;;
    --config=*) CONFIG_DIR="${1#*=}"; shift ;;
    --force-dispatch) FORCE_DISPATCH=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown argument: $1" ;;
  esac
done

# ── Resolve the seams template (where this script lives) ─────────────────────
SETUP_SRC="${BASH_SOURCE[0]}"
while [[ -L "$SETUP_SRC" ]]; do
  link_target="$(readlink "$SETUP_SRC")"
  case "$link_target" in
    /*) SETUP_SRC="$link_target" ;;
    *)  SETUP_SRC="$(cd "$(dirname "$SETUP_SRC")" && pwd -P)/$link_target" ;;
  esac
done
SEAMS_HOME="$(cd "$(dirname "$SETUP_SRC")" && pwd -P)"
TEMPLATE="$SEAMS_HOME/template"
[[ -d "$TEMPLATE" ]] || die "seams template not found at $TEMPLATE"
[[ -d "$TEMPLATE/prompts" ]] || die "template is missing prompts/ at $TEMPLATE/prompts"

# ── Resolve the consumer checkout ────────────────────────────────────────────
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run setup from inside the target git checkout"
ROOT="$(resolve_existing_dir "$ROOT")"
SEAMS_DIR="$ROOT/.seams"

if [[ -n "$CONFIG_DIR" ]]; then
  case "$CONFIG_DIR" in /*) : ;; *) CONFIG_DIR="$ROOT/$CONFIG_DIR" ;; esac
  [[ -d "$CONFIG_DIR" ]] || die "--config dir not found: $CONFIG_DIR"
  CONFIG_DIR="$(resolve_existing_dir "$CONFIG_DIR")"
  log "config overrides from: $CONFIG_DIR"
fi

log "checkout: $ROOT"
log "template: $TEMPLATE"
mkdir -p "$SEAMS_DIR"

# ── Shared layer (symlinks) ──────────────────────────────────────────────────
link_shared "$TEMPLATE/prompts"              "$SEAMS_DIR/prompts"              "prompts"
link_shared "$TEMPLATE/seams.sh"             "$SEAMS_DIR/seams.sh"             "seams.sh"
link_shared "$TEMPLATE/reconstruct-state.sh" "$SEAMS_DIR/reconstruct-state.sh" "reconstruct-state.sh"
link_shared "$TEMPLATE/README.md"            "$SEAMS_DIR/README.md"            "README.md"
setup_config
setup_dispatch

# ── .env.seams bootstrap ─────────────────────────────────────────────────────
ENV_FILE="$SEAMS_DIR/.env.seams"
ISSUE="$(read_env_value SEAMS_ISSUE "$ENV_FILE" || true)"
if [[ -z "$ISSUE" ]]; then
  raw="$(prompt_required "GitHub issue/PR (number, #582, GH-582, or URL)")"
  ISSUE="$(normalize_issue_key "$raw")"
  upsert_env_value SEAMS_ISSUE "$ISSUE" "$ENV_FILE"
  log "SEAMS_ISSUE=$ISSUE"
else
  log "SEAMS_ISSUE=$ISSUE (existing)"
fi

PREFIX="$(read_env_value SEAMS_BRANCH_PREFIX "$ENV_FILE" || true)"
if [[ -z "$PREFIX" ]]; then
  issue_num="${ISSUE#GH-}"
  case "$issue_num" in
    *[!0-9]*) default_prefix="feat/$(printf '%s' "$ISSUE" | tr '[:upper:]' '[:lower:]')-" ;;
    *)        default_prefix="feat/gh${issue_num}-" ;;
  esac
  PREFIX="$(prompt_with_default "Branch prefix for seam branches" "$default_prefix")"
  upsert_env_value SEAMS_BRANCH_PREFIX "$PREFIX" "$ENV_FILE"
  log "SEAMS_BRANCH_PREFIX=$PREFIX"
else
  log "SEAMS_BRANCH_PREFIX=$PREFIX (existing)"
fi

mkdir -p "$SEAMS_DIR/$ISSUE"

# ── ./seams.sh convenience entrypoint ────────────────────────────────────────
ROOT_LINK="$ROOT/seams.sh"
if [[ -e "$ROOT_LINK" || -L "$ROOT_LINK" ]]; then
  log "./seams.sh exists; leaving as-is"
else
  ln -s ".seams/seams.sh" "$ROOT_LINK"
  git_local_ignore "/seams.sh"
  log "linked ./seams.sh -> .seams/seams.sh"
fi

log "done. Run:  ./seams.sh        (loop to completion)"
log "      or:  ./seams.sh --once  (advance one stage)"
