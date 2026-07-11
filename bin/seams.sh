#!/usr/bin/env bash
set -euo pipefail

log() { printf '[seams] %s\n' "$*" >&2; }
die() { printf '[seams] ERROR: %s\n' "$*" >&2; exit 1; }

SCRIPT_SRC="${BASH_SOURCE[0]}"
while [[ -L "$SCRIPT_SRC" ]]; do
  link_target="$(readlink "$SCRIPT_SRC")"
  case "$link_target" in
    /*) SCRIPT_SRC="$link_target" ;;
    *) SCRIPT_SRC="$(cd "$(dirname "$SCRIPT_SRC")" && pwd -P)/$link_target" ;;
  esac
done
SEAMS_HOME="${SEAMS_HOME:-$(cd "$(dirname "$SCRIPT_SRC")/.." && pwd -P)}"

# pi-subagents extension that provides the coordinator's `Agent` tool (the SEAMS
# fork adds persistent normal Pi sessions and opt-in child-safe nested agents).
# Override with SEAMS_PISUBAGENTS_SOURCE (any `pi install` source spec).
PISUBAGENTS_SOURCE="${SEAMS_PISUBAGENTS_SOURCE:-git:github.com/codesoda/pi-subagents@v0.10.4-persist-nested}"

# Version: single source of truth is the VERSION file shipped beside this script
# ($SEAMS_HOME = the clone in a local install, ~/.seams in a remote install).
# Augmented with the clone's short SHA when run from a git checkout so
# `seams --version` pins the exact code.
SEAMS_VERSION="$(cat "$SEAMS_HOME/VERSION" 2>/dev/null || true)"; SEAMS_VERSION="${SEAMS_VERSION:-0.0.0+unknown}"
version() {
  local sha; sha="$(git -C "$SEAMS_HOME" rev-parse --short HEAD 2>/dev/null || true)"
  [[ -n "$sha" ]] && printf 'seams %s (%s)\n' "$SEAMS_VERSION" "$sha" || printf 'seams %s\n' "$SEAMS_VERSION"
}

# SEAMS wordmark + version. Printed to stderr so it decorates human-facing
# commands without polluting machine/agent-facing stdout.
banner() {
  cat >&2 <<'ART'

 ▄▄▄▄▄▄▄  ▄▄▄▄▄▄▄   ▄▄▄▄   ▄▄▄      ▄▄▄  ▄▄▄▄▄▄▄
█████▀▀▀ ███▀▀▀▀▀ ▄██▀▀██▄ ████▄  ▄████ █████▀▀▀
 ▀████▄  ███▄▄    ███  ███ ███▀████▀███  ▀████▄
   ▀████ ███      ███▀▀███ ███  ▀▀  ███    ▀████
███████▀ ▀███████ ███  ███ ███      ███ ███████▀
ART
  printf '\n  Supervised Engineering via Adversarial Model Steps\n  %s\n\n' "$(version)" >&2
}

# ── Template renderer ────────────────────────────────────────────────────────
# Expands {{@...}} include markers in a prompt template.
#   {{@relative/path.md}}  resolved against the including file's dir; recursive.
#   {{@config/<name>}}     resolved against $RENDER_CONFIG_DIR; inlined RAW (no
#                          recursion). If RENDER_CONFIG_DIR is unset, the marker
#                          is left verbatim so a later (project) build expands it.
# Markers whose name has whitespace or '}' are not includes and pass through.
RENDER_CONFIG_DIR=""

render_die() { printf '[seams render] ERROR: %s\n' "$*" >&2; exit 1; }

render_canonical_file() {
  local file="$1" dir base
  [[ -f "$file" ]] || render_die "file not found: $file"
  dir="$(cd "$(dirname "$file")" && pwd -P)"
  base="$(basename "$file")"
  printf '%s/%s' "$dir" "$base"
}

render_stack_contains() {
  local needle="$1" item
  shift || true
  for item in "$@"; do [[ "$item" == "$needle" ]] && return 0; done
  return 1
}

render_cycle_die() {
  local repeated="$1" item in_cycle=0
  shift || true
  printf '[seams render] ERROR: circular include detected:\n' >&2
  for item in "$@"; do
    [[ "$item" == "$repeated" ]] && in_cycle=1
    [[ "$in_cycle" == 1 ]] && printf '  %s\n' "$item" >&2
  done
  printf '  %s\n' "$repeated" >&2
  exit 1
}

render_file() {
  local file="$1"; shift || true
  local abs dir line rest before after after_open include raw include_abs did_include
  abs="$(render_canonical_file "$file")"
  render_stack_contains "$abs" "$@" && render_cycle_die "$abs" "$@"
  dir="$(dirname "$abs")"
  while IFS= read -r line || [[ -n "$line" ]]; do
    rest="$line"; did_include=0
    while [[ "$rest" == *'{{@'* ]]; do
      before="${rest%%'{{@'*}"
      after_open="${rest#*'{{@'}"
      [[ "$after_open" == *'}}'* ]] || break
      raw="${after_open%%'}}'*}"
      raw="${raw%"${raw##*[![:space:]]}"}"   # rstrip
      if [[ -z "$raw" || "$raw" == *[[:space:]]* || "$raw" == *'}'* ]]; then
        printf '%s' "${before}{{@"; rest="$after_open"; continue
      fi
      after="${after_open#*'}}'}"
      if [[ "$raw" == config/* ]]; then
        # Config namespace: raw inline (no recursion), or defer when no config dir.
        if [[ -n "$RENDER_CONFIG_DIR" ]]; then
          [[ -f "$RENDER_CONFIG_DIR/${raw#config/}" ]] || render_die "config file not found: $RENDER_CONFIG_DIR/${raw#config/}"
          printf '%s' "$before"; cat "$RENDER_CONFIG_DIR/${raw#config/}"
          rest="$after"; did_include=1
        else
          printf '%s' "${before}{{@${raw}}}"; rest="$after"
        fi
        continue
      fi
      case "$raw" in
        /*) include="$raw" ;;
        *)  include="$dir/$raw" ;;
      esac
      include_abs="$(render_canonical_file "$include")"
      printf '%s' "$before"
      render_file "$include_abs" "$@" "$abs"
      rest="$after"; did_include=1
    done
    if [[ "$did_include" == 1 && -z "$rest" ]]; then continue; fi
    printf '%s\n' "$rest"
  done < "$abs"
}

# seams render <file> [--config <dir>] [--out <file>]
cmd_render() {
  local file="" out=""
  RENDER_CONFIG_DIR=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --config) RENDER_CONFIG_DIR="${2:-}"; [[ -n "$RENDER_CONFIG_DIR" ]] || die "--config needs a dir"; shift 2 ;;
      --out)    out="${2:-}"; [[ -n "$out" ]] || die "--out needs a path"; shift 2 ;;
      -*)       die "unknown render option: $1" ;;
      *)        [[ -z "$file" ]] || die "render takes exactly one file"; file="$1"; shift ;;
    esac
  done
  [[ -n "$file" ]] || die "usage: seams render <file> [--config <dir>] [--out <file>]"
  if [[ -n "$RENDER_CONFIG_DIR" ]]; then
    [[ -d "$RENDER_CONFIG_DIR" ]] || die "config dir not found: $RENDER_CONFIG_DIR"
    RENDER_CONFIG_DIR="$(cd "$RENDER_CONFIG_DIR" && pwd -P)"
  fi
  if [[ -n "$out" ]]; then
    mkdir -p "$(dirname "$out")"
    render_file "$file" > "$out.tmp" && mv "$out.tmp" "$out"
  else
    render_file "$file"
  fi
}

# True if $out is missing or older than its source or any config file.
agent_stale() {
  local out="$1" src="$2" cfg_dir="$3" f
  [[ -f "$out" ]] || return 0
  [[ "$src" -nt "$out" ]] && return 0
  for f in "$cfg_dir"/*; do [[ -e "$f" && "$f" -nt "$out" ]] && return 0; done
  return 1
}

# Render every built agent into $dst_dir, inlining project config. Stale-only
# unless force=1. Sets RENDER_CONFIG_DIR for render_file (dynamic scope).
bake_agents() {
  local build_dir="$1" dst_dir="$2" cfg_dir="$3" force="${4:-0}" src base out n=0
  RENDER_CONFIG_DIR="$(cd "$cfg_dir" && pwd -P)"
  mkdir -p "$dst_dir"
  for src in "$build_dir"/*.md; do
    [[ -e "$src" ]] || continue
    base="$(basename "$src")"; out="$dst_dir/$base"
    if [[ "$force" != 1 ]] && ! agent_stale "$out" "$src" "$cfg_dir"; then continue; fi
    render_file "$src" > "$out.tmp" && mv "$out.tmp" "$out"
    log "baked $(basename "$dst_dir")/$base"; n=$((n+1))
  done
  RENDER_CONFIG_DIR=""
  return 0
}

# seams build [--force]: bake ~/.seams/build agents + project config -> .pi/agents.
cmd_build() {
  local force=0 root build_dir cfg
  [[ "${1:-}" == "--force" ]] && force=1
  root="$(project_root)"
  cfg="$root/.seams/config"
  [[ -d "$cfg" ]] || die "no .seams/config in $root; run 'seams setup' first"
  build_dir="$SEAMS_HOME/build/pi/agents"
  [[ -d "$build_dir" ]] || die "no built agents at $build_dir; run build.sh in the seams clone or reinstall"
  bake_agents "$build_dir" "$root/.pi/agents" "$cfg" "$force"
  git_local_ignore_global "/.pi/agents"
}

# Top-level twin of setup's git_local_ignore (that one lives in the setup subshell).
git_local_ignore_global() {
  local pattern="$1" exclude
  exclude="$(git rev-parse --git-path info/exclude 2>/dev/null || true)"
  [[ -n "$exclude" ]] || return 0
  mkdir -p "$(dirname "$exclude")"
  grep -qxF "$pattern" "$exclude" 2>/dev/null || printf '%s\n' "$pattern" >> "$exclude"
}

# Log a top-level `seams` invocation to ./.seams/commands.jsonl (beside ask.jsonl),
# so we can reflect on how the commands are actually driven. Nested/internal calls
# pass a leading --no-log and are skipped. Never fatal.
log_invocation() {
  local cmd="${1:-run}"
  case "$cmd" in -h|--help|help|--version|version) return 0 ;; esac
  shift 2>/dev/null || true
  local root; root="$(project_root 2>/dev/null)" || return 0
  [[ -d "$root/.seams" ]] || return 0
  local logfile="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}" ts branch
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; branch="$(git -C "$root" branch --show-current 2>/dev/null || true)"
  TS="$ts" CMD="$cmd" AGENT="${AGENT:-}" ARGS="$*" CWD="$root" BRANCH="$branch" \
    yq -n -o json -I0 '{"ts":strenv(TS),"agent":strenv(AGENT),"cmd":strenv(CMD),"args":strenv(ARGS),"cwd":strenv(CWD),"branch":strenv(BRANCH)}' \
    >> "$logfile" 2>/dev/null || true
}

usage() {
  cat <<'USAGE'
Usage:
  seams                 Same as `seams run`
  seams run             Start SEAMS in the current repo; offer setup if needed
  seams setup [args]    Set up SEAMS in the current repo
  seams build [--force] Bake .pi/agents from built prompts + project config
  seams render <f>      Render a prompt template's {{@includes}} to stdout
  seams matter <f>      Print an artifact's front matter (--fields, --all, --json)
  seams progress        Cross-seam rollup: shipped / in flight / anomalies / next
  seams info <seam_id>  One seam: plan+report meta, file links, diffstat
  seams diff <id|sha>   Full diff for a seam (via its commit) or a git ref
  seams summary <id>    One-line factual summary of a seam (for handoffs)
  seams set <key> <val> Set a seams.toml field (plan|done|issue|branch_prefix)
  seams get <key>       Read a seams.toml field
  seams ask "<q>"       Log a context request; point to where to look (no lookup)
  seams gate approve    Record a structured, digest-bound approval receipt
  seams gate fail       Record a failed/cancelled human review attempt (never approves)
  seams gate digest     Print an artifact's canonical path and SHA-256 digest
  seams gate check      Validate current receipts required for an artifact
  seams state           Print the SEAMS state packet (phase + identifying config)
  seams status          Show basic SEAMS setup/session status
  seams cleanup         Remove finished session scaffolding (--force to override)
  seams --help          Show this help
  seams --version       Print the seams version (+ clone SHA when available)

Global flags (any command):
  --agent <type>        Tag the caller in .seams/commands.jsonl (optional)
  --no-log              Mark an internal/nested call; skip usage logging

Install model:
  ./install.sh has two modes (auto-detected):
    - from a cloned repo: ~/.seams/{bin/seams.sh,template,install.sh} are
      symlinks back to the clone (live editing).
    - via curl|sh: files in manifest.txt are downloaded into ~/.seams as real
      files.
  Either way ~/.local/bin/seams -> ~/.seams/bin/seams.sh. Put ~/.local/bin on
  PATH so `seams` works from any project.

Typical use:
  cd ~/projects/my-project
  seams

If .seams/ is missing, `seams run` tells you to run `seams setup` first
(add --config <dir> to also link project config + run its setup-hook).
Setup creates project-local .seams/ state and .pi/agents/ SEAMS subagent links.
After setup, `seams run` starts the parent Pi coordinator session; the
coordinator uses pi-subagents to run specialist SEAMS agents.

Dependency:
  Pi must be installed and on PATH. Install it from https://pi.dev.
USAGE
}

confirm() {
  local prompt="$1" default="${2:-n}" reply suffix
  if [[ "$default" == "y" ]]; then suffix='[Y/n]'; else suffix='[y/N]'; fi
  printf '%s %s ' "$prompt" "$suffix" >&2
  IFS= read -r reply || reply=""
  reply="$(printf '%s' "$reply" | tr '[:upper:]' '[:lower:]')"
  if [[ -z "$reply" ]]; then [[ "$default" == "y" ]]; return; fi
  [[ "$reply" == "y" || "$reply" == "yes" ]]
}

project_root() {
  git rev-parse --show-toplevel 2>/dev/null || pwd -P
}

setup() (
# Embedded project setup implementation. Invoked via `seams setup`.

usage() {
  cat <<'USAGE'
Usage:
  seams setup [--config <dir>] [--worktree-dir <dir>] [--no-worktree] [-h|--help]

One-time SEAMS setup for a consumer repo (or worktree). Normally invoked via
`seams setup` or automatically by `seams` in an uninitialized repo.

It creates a local .seams/ in the current checkout and wires it to this seams
project:

  symlinked from the seams template (shared, auto-updating):
    .seams/README.md
    .seams/config/<file>        (per file — see --config; baked into agents)

  real local files (project / checkout specific):
    .seams/seams.toml           (issue/session slug / branch_prefix / optional plan)
    .seams/<issue>/             (seam plans + reports)

  pi-subagents (baked real files: shared partials + project config inlined):
    .pi/agents/<agent>.md           (self-contained SEAMS specialist agents)
    .pi/settings.json               (project-local install of the pi-subagents
                                     extension, unless already installed; this
                                     is what gives the coordinator the Agent tool)

Options:
  --config <dir>   Per-file config override folder (e.g. docs/seams_config,
                   committed in the consumer repo). For each gating file, setup
                   links <dir>/<file> if present, else the template default;
                   extra files in <dir> are linked too. Path is relative to the
                   checkout root.
  --worktree-dir <dir>
                   Where to create the session worktree (default: .worktrees).
                   Relative to the main checkout unless it starts with '/'.
  --no-worktree    Skip the worktree prompt; set up in the current checkout.

For a fresh setup on the main checkout, setup offers to create an isolated git
worktree (recommended) and re-roots into it. When --config is omitted, setup
offers docs/seams_config if that dir exists (checkout, then main checkout). If the
chosen config provides setup-hook.sh, it runs last with SEAMS_* env for
project-specific provisioning (DB, build warmup); a hook failure fails setup.

Idempotent: re-running relinks the shared layer and preserves your seams.toml
and local config overrides.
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

# number (582), #582, PR 582, GH-582, or a github.com issue/pull URL -> GH-NNN.
# Non-numeric slugs are also allowed for plan-only / no-ticket sessions; they are
# used as-is after light sanitization because cell_id and monitor port derivation
# only need a stable session key.
normalize_issue_key() {
  local cleaned slug
  cleaned="$(trim "$1")"
  if [[ "$cleaned" =~ ^https?://[^[:space:]]*/(issues|pull)/([0-9]+) ]]; then
    printf 'GH-%s' "${BASH_REMATCH[2]}"; return
  fi
  cleaned="$(printf '%s' "$cleaned" | sed -E 's/^[Pp][Rr][[:space:]]*#?[[:space:]]*//; s/^#//')"
  if [[ "$cleaned" =~ ^[0-9]+$ ]]; then printf 'GH-%s' "$cleaned"; return; fi
  if [[ "$cleaned" =~ ^[Gg][Hh]-([A-Za-z0-9._-]+)$ ]]; then printf 'GH-%s' "${BASH_REMATCH[1]}"; return; fi
  slug="$(printf '%s' "$cleaned" | tr '[:upper:]' '[:lower:]' | sed -E 's#[^a-z0-9._/-]+#-#g; s#^[-/]+##; s#[-/]+$##; s#/#-#g')"
  [[ -n "$slug" ]] || die "Issue/session key must be a number (582, #582), a key (GH-582), a github.com issue/PR URL, or a non-empty slug"
  printf '%s' "$slug"
}

read_toml_value() {
  local key="$1" file="$2"
  [[ -f "$file" ]] || return 0
  yq -p toml -oy -r ".seams.${key} // \"\"" "$file"
}

# Legacy migration helper only: read old KEY=value .env.seams if present.
read_env_value() {
  local key="$1" file="$2"
  [[ -f "$file" ]] || return 0
  awk -F= -v k="$key" '
    $0 ~ /^[[:space:]]*#/ { next }
    $1 == k { v = substr($0, index($0, "=") + 1); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); gsub(/^"|"$/, "", v); print v; exit }
  ' "$file"
}

upsert_toml_string() {
  local key="$1" val="$2" file="$3"
  [[ -f "$file" ]] || printf '[seams]\n' > "$file"
  val="$val" yq -p toml -o toml -i ".seams.${key} = strenv(val)" "$file"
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

# Bake the self-contained agents into .pi/agents: render each built agent
# (shared partials already inlined) with this project's config inlined. Real
# files, not symlinks, so the coordinator's Agent tool loads them directly.
setup_pi_agents() {
  local build_dir="$SEAMS_HOME/build/pi/agents"
  if [[ ! -d "$build_dir" ]]; then
    log "no built agents at $build_dir; run build.sh in the seams clone (or reinstall), then 'seams build'"
    return
  fi
  log "baking .pi/agents from $build_dir (+ project config)"
  bake_agents "$build_dir" "$ROOT/.pi/agents" "$SEAMS_DIR/config"
  git_local_ignore "/.pi/agents"
}

# Ensure the pi-subagents extension is installed so the coordinator has the
# `Agent` tool to spawn the .pi/agents specialists. Installs project-local
# (.pi/settings.json in the checkout root) unless it is already installed
# project- or user-wide. Idempotent; never fatal (the coordinator will hard-fail
# later with a clear message if the tool is genuinely missing).
setup_pi_extension() {
  if [[ -n "${SEAMS_SKIP_PI_EXTENSION:-}" ]]; then
    log "SEAMS_SKIP_PI_EXTENSION set; skipping pi-subagents install"
    return 0
  fi
  if ! command -v pi >/dev/null 2>&1; then
    log "pi not on PATH; skipping pi-subagents install (install pi from https://pi.dev, then re-run 'seams setup')"
    return 0
  fi
  if (cd "$ROOT" && pi list 2>/dev/null) | grep -qi 'pi-subagents'; then
    log "pi-subagents extension already installed; leaving as-is"
    git_local_ignore "/.pi/settings.json"
    return 0
  fi
  log "installing pi-subagents extension (project-local): $PISUBAGENTS_SOURCE"
  if (cd "$ROOT" && pi install -l "$PISUBAGENTS_SOURCE" >&2); then
    log "installed pi-subagents extension"
    git_local_ignore "/.pi/settings.json"
  else
    log "WARNING: failed to install pi-subagents ($PISUBAGENTS_SOURCE)."
    log "         The coordinator needs it for the Agent tool. Install manually from $ROOT:"
    log "           pi install -l $PISUBAGENTS_SOURCE"
  fi
}

# Add a pattern to ROOT's local (uncommitted) ignore list, idempotently. Uses
# ROOT (not cwd) so it targets the right exclude after a re-root into a worktree.
git_local_ignore() {
  local pattern="$1" exclude
  exclude="$(git -C "$ROOT" rev-parse --git-path info/exclude 2>/dev/null || true)"
  [[ -n "$exclude" ]] || return 0
  case "$exclude" in /*) : ;; *) exclude="$ROOT/$exclude" ;; esac
  mkdir -p "$(dirname "$exclude")"
  grep -qxF "$pattern" "$exclude" 2>/dev/null || printf '%s\n' "$pattern" >> "$exclude"
}

# ── Args ─────────────────────────────────────────────────────────────────────
CONFIG_DIR=""
WORKTREE_DIR=".worktrees"
NO_WORKTREE=0
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --config) CONFIG_DIR="${2:-}"; [[ -n "$CONFIG_DIR" ]] || die "--config needs a directory"; shift 2 ;;
    --config=*) CONFIG_DIR="${1#*=}"; shift ;;
    --worktree-dir) WORKTREE_DIR="${2:-}"; [[ -n "$WORKTREE_DIR" ]] || die "--worktree-dir needs a path"; shift 2 ;;
    --worktree-dir=*) WORKTREE_DIR="${1#*=}"; shift ;;
    --no-worktree) NO_WORKTREE=1; shift ;;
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
SEAMS_HOME="$(cd "$(dirname "$SETUP_SRC")/.." && pwd -P)"
TEMPLATE="$SEAMS_HOME/template"
[[ -d "$TEMPLATE" ]] || die "seams template not found at $TEMPLATE"
[[ -d "$TEMPLATE/config" ]] || die "template is missing config/ at $TEMPLATE/config"
command -v yq >/dev/null 2>&1 || die "yq CLI not found in PATH (needed to read/write seams.toml)"

# ── Resolve the consumer checkout ────────────────────────────────────────────
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run setup from inside the target git checkout"
ROOT="$(resolve_existing_dir "$ROOT")"
SEAMS_DIR="$ROOT/.seams"
# Main checkout = parent of the shared git common dir; equals ROOT except in a
# linked worktree. Used to place worktrees and is passed to the project hook.
_gcd="$(git -C "$ROOT" rev-parse --git-common-dir)"
case "$_gcd" in /*) : ;; *) _gcd="$ROOT/$_gcd" ;; esac
_gcd="$(cd "$_gcd" && pwd -P)"
MAIN="$(cd "$_gcd/.." && pwd -P)"
IS_WORKTREE=0
[[ "$(git -C "$ROOT" rev-parse --absolute-git-dir)" != "$_gcd" ]] && IS_WORKTREE=1

if [[ -n "$CONFIG_DIR" ]]; then
  case "$CONFIG_DIR" in /*) : ;; *) CONFIG_DIR="$ROOT/$CONFIG_DIR" ;; esac
  [[ -d "$CONFIG_DIR" ]] || die "--config dir not found: $CONFIG_DIR"
  CONFIG_DIR="$(resolve_existing_dir "$CONFIG_DIR")"
  log "config overrides from: $CONFIG_DIR"
fi

log "checkout: $ROOT"
log "template: $TEMPLATE (config + README source)"
log "build:    $SEAMS_HOME/build (baked-agent source)"

# ── Resolve session identity (issue / branch_prefix / plan) ──────────────────
# Gather first (read existing seams.toml or prompt) so a worktree can be named
# and the toml seeded into the FINAL root. A pre-existing seams.toml (or legacy
# env) means this checkout is already a session -> stay in place, no worktree.
CONFIG_FILE="$SEAMS_DIR/seams.toml"
LEGACY_ENV_FILE="$SEAMS_DIR/.env.seams"
FRESH=1
[[ -f "$CONFIG_FILE" || -f "$LEGACY_ENV_FILE" ]] && FRESH=0

# One-way compatibility migration (legacy .env.seams -> seams.toml), in place.
if [[ ! -f "$CONFIG_FILE" && -f "$LEGACY_ENV_FILE" ]]; then
  mkdir -p "$SEAMS_DIR"
  log "migrating legacy .env.seams -> seams.toml"
  legacy_issue="$(read_env_value SEAMS_ISSUE "$LEGACY_ENV_FILE" || true)"
  legacy_prefix="$(read_env_value SEAMS_BRANCH_PREFIX "$LEGACY_ENV_FILE" || true)"
  legacy_plan="$(read_env_value SEAMS_PLAN "$LEGACY_ENV_FILE" || true)"
  legacy_done="$(read_env_value SEAMS_DONE "$LEGACY_ENV_FILE" || true)"
  [[ -n "$legacy_issue" ]]  && upsert_toml_string issue "$legacy_issue" "$CONFIG_FILE"
  [[ -n "$legacy_prefix" ]] && upsert_toml_string branch_prefix "$legacy_prefix" "$CONFIG_FILE"
  [[ -n "$legacy_plan" ]]   && upsert_toml_string plan "$legacy_plan" "$CONFIG_FILE"
  case "$(printf '%s' "$legacy_done" | tr '[:upper:]' '[:lower:]')" in
    1|true|yes|done) [[ -f "$CONFIG_FILE" ]] || printf '[seams]\n' > "$CONFIG_FILE"; yq -p toml -o toml -i '.seams.done = true' "$CONFIG_FILE" ;;
  esac
fi

ISSUE="$(read_toml_value issue "$CONFIG_FILE" || true)"
if [[ -z "$ISSUE" ]]; then
  raw="$(prompt_required "GitHub issue/PR or session slug (number, #582, GH-582, URL, or slug)")"
  ISSUE="$(normalize_issue_key "$raw")"
else
  log "issue=$ISSUE (existing)"
fi

PREFIX="$(read_toml_value branch_prefix "$CONFIG_FILE" || true)"
if [[ -z "$PREFIX" ]]; then
  issue_num="${ISSUE#GH-}"
  case "$issue_num" in
    *[!0-9]*) default_prefix="feat/$(printf '%s' "$ISSUE" | tr '[:upper:]' '[:lower:]')-" ;;
    *)        default_prefix="feat/gh${issue_num}-" ;;
  esac
  PREFIX="$(prompt_with_default "Branch prefix for seam branches" "$default_prefix")"
else
  log "branch_prefix=$PREFIX (existing)"
fi

PLAN="$(read_toml_value plan "$CONFIG_FILE" || true)"

# ── Worktree (optional, recommended) ─────────────────────────────────────────
# SEAMS runs many small branches and destructive verification; an isolated
# worktree keeps that off the main checkout. Offered only for a fresh setup on
# the main checkout. On yes, re-root the rest of setup into the worktree.
CREATED_WORKTREE=0
if [[ "$FRESH" == 1 && "$IS_WORKTREE" == 0 && "$NO_WORKTREE" == 0 ]]; then
  ans="$(prompt_with_default "Create an isolated git worktree for this session? (recommended)" "Y")"
  case "$(printf '%s' "$ans" | tr '[:upper:]' '[:lower:]')" in
    y|yes)
      wt_name="$(printf '%s' "$ISSUE" | tr '[:upper:]' '[:lower:]' | sed -E 's#[^a-z0-9._-]+#-#g; s#^-+##; s#-+$##')"
      wt_branch="$(prompt_with_default "Worktree branch name" "${PREFIX%-}")"
      case "$WORKTREE_DIR" in /*) wt_base="$WORKTREE_DIR" ;; *) wt_base="$MAIN/$WORKTREE_DIR" ;; esac
      wt_path="$wt_base/$wt_name"
      git -C "$MAIN" worktree prune >/dev/null 2>&1 || true   # clear stale 'missing but registered' worktrees
      if [[ -e "$wt_path" ]]; then
        log "worktree path already exists; reusing: $wt_path"
      else
        mkdir -p "$wt_base"
        log "creating worktree $wt_path (branch $wt_branch off origin/main)"
        git -C "$MAIN" fetch origin main >/dev/null 2>&1 || true
        if git -C "$MAIN" show-ref --verify --quiet "refs/heads/$wt_branch"; then
          git -C "$MAIN" worktree add "$wt_path" "$wt_branch" >&2 || die "failed to create worktree at $wt_path"
        else
          git -C "$MAIN" worktree add "$wt_path" -b "$wt_branch" origin/main >&2 \
            || git -C "$MAIN" worktree add "$wt_path" -b "$wt_branch" >&2 \
            || die "failed to create worktree at $wt_path"
        fi
      fi
      ROOT="$(resolve_existing_dir "$wt_path")"; SEAMS_DIR="$ROOT/.seams"; CONFIG_FILE="$SEAMS_DIR/seams.toml"; IS_WORKTREE=1; CREATED_WORKTREE=1
      # Keep the worktree dir out of the MAIN checkout's git status.
      case "$WORKTREE_DIR" in
        /*) : ;;
        *) _mex="$(git -C "$MAIN" rev-parse --git-path info/exclude 2>/dev/null || true)"
           case "$_mex" in /*) : ;; *) [[ -n "$_mex" ]] && _mex="$MAIN/$_mex" ;; esac
           if [[ -n "$_mex" ]]; then mkdir -p "$(dirname "$_mex")"; grep -qxF "/${WORKTREE_DIR%/}/" "$_mex" 2>/dev/null || printf '/%s/\n' "${WORKTREE_DIR%/}" >> "$_mex"; fi ;;
      esac
      log "re-rooted into worktree: $ROOT"
      ;;
    *) log "no worktree; setting up in the current checkout" ;;
  esac
fi

# Auto-detect project config when --config wasn't given. docs/seams_config holds
# the gating overrides + optional setup-hook.sh; it's often present only in the
# main checkout (untracked), so check the final ROOT then MAIN. Offer, don't force.
if [[ -z "$CONFIG_DIR" ]]; then
  for _cand in "$ROOT/docs/seams_config" "$MAIN/docs/seams_config"; do
    [[ -d "$_cand" ]] || continue
    _ans="$(prompt_with_default "Found project config at $_cand — use it (links config + runs its setup-hook)?" "Y")"
    case "$(printf '%s' "$_ans" | tr '[:upper:]' '[:lower:]')" in
      y|yes) CONFIG_DIR="$(resolve_existing_dir "$_cand")"; log "using project config: $CONFIG_DIR" ;;
      *)     log "skipping project config $_cand" ;;
    esac
    break
  done
fi

mkdir -p "$SEAMS_DIR"
git_local_ignore "/.seams/"

# ── Shared layer (symlinks) ──────────────────────────────────────────────────
# Shared methodology docs are baked into the agents at build time, so only the
# project README and the overridable config files are linked here.
link_shared "$TEMPLATE/README.md" "$SEAMS_DIR/README.md" "README.md"
setup_config
setup_pi_agents
setup_pi_extension

# ── seams.toml (real local file in the final root) ───────────────────────────
upsert_toml_string issue "$ISSUE" "$CONFIG_FILE"
upsert_toml_string branch_prefix "$PREFIX" "$CONFIG_FILE"
[[ -n "$PLAN" ]] && upsert_toml_string plan "$PLAN" "$CONFIG_FILE"
# Receipts are mandatory for every project created or refreshed by this release.
# Upgraded projects that have not rerun setup remain visibly legacy in `state`.
yq -p toml -o toml -i '.seams.gate_policy = "strict-v1"' "$CONFIG_FILE"
log "issue=$ISSUE  branch_prefix=$PREFIX${PLAN:+  plan=$PLAN}"

mkdir -p "$SEAMS_DIR/$ISSUE"

# ── Project setup hook (last; fatal on failure) ──────────────────────────────
# A consumer repo may provide <config dir>/setup-hook.sh for project-specific
# provisioning (DB, env, build warmup). It runs with SEAMS_* env and must exit 0
# — a failure means setup is incomplete, so it fails setup.
if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/setup-hook.sh" ]]; then
  log "running project setup hook: $CONFIG_DIR/setup-hook.sh"
  SEAMS_ROOT="$ROOT" SEAMS_MAIN="$MAIN" SEAMS_DIR="$SEAMS_DIR" \
  SEAMS_ISSUE="$ISSUE" SEAMS_BRANCH_PREFIX="$PREFIX" SEAMS_PLAN="$PLAN" \
  SEAMS_IS_WORKTREE="$IS_WORKTREE" SEAMS_WORKTREE_DIR="$WORKTREE_DIR" \
  SEAMS_CONFIG_DIR="$CONFIG_DIR" \
    bash "$CONFIG_DIR/setup-hook.sh" \
      || die "project setup hook failed (setup is incomplete): $CONFIG_DIR/setup-hook.sh"
  log "project setup hook complete"
fi

wf="master-plan-first"; [[ -n "$PLAN" && -f "$(absolute_git_path "$ROOT" "$PLAN")" ]] && wf="existing-plan"
if [[ "$CREATED_WORKTREE" == 1 ]]; then
  log "done. Next — enter the worktree, then launch SEAMS:"
  log "  cd $ROOT"
  log "  seams        ($wf workflow)"
else
  log "done. Run:  seams        ($wf workflow)"
fi
)

# Lean SEAMS state packet (phase + identifying config), derived purely from
# seams.toml + git state. The coordinator runs `seams state` to decide the stage.
# ── Front-matter helpers (shared by matter/state/progress) ────────────────────
fm_block() { awk 'NR==1{ if ($0 !~ /^---[[:space:]]*$/) exit; next } /^---[[:space:]]*$/{exit} { print }' "$1" 2>/dev/null; }
fm_get() { fm_block "$1" | yq -p yaml -oy -r "$2 // \"\"" 2>/dev/null || true; }
seams_issue() { local cf="$1/.seams/seams.toml"; [[ -f "$cf" ]] && yq -p toml -oy -r '.seams.issue // ""' "$cf" 2>/dev/null || true; }
seams_plan_path() { local cf="$1/.seams/seams.toml"; [[ -f "$cf" ]] && yq -p toml -oy -r '.seams.plan // ""' "$cf" 2>/dev/null || true; }
artifact_dir() { local i; i="$(seams_issue "$1")"; [[ -n "$i" ]] && printf '%s/.seams/%s' "$1" "$i"; return 0; }
is_committed() { local v; v="$(fm_get "$1" '.commit')"; [[ -n "$v" && "$v" != "null" ]]; }
# First matching file or nothing; always returns 0 (glob, not ls, to stay pipefail-safe).
seam_plan_file()   { local m; for m in "$1/$2"-*-plan.md;   do [[ -e "$m" ]] && { printf '%s' "$m"; return 0; }; done; return 0; }
seam_report_file() { local m; for m in "$1/$2"-*-report.md; do [[ -e "$m" ]] && { printf '%s' "$m"; return 0; }; done; return 0; }
latest_seam_id() {
  local dir="$1" f base id last=""
  for f in "$dir"/[0-9]*-*.md; do
    [[ -e "$f" ]] || continue
    base="$(basename "$f")"; id="${base%%-*}"
    [[ -z "$last" || "$id" > "$last" ]] && last="$id"
  done
  printf '%s' "$last"
}

# ── Durable approval gates ───────────────────────────────────────────────────
sha256_file() { shasum -a 256 "$1" | awk '{print $1}'; }
sha256_text() { printf '%s' "$1" | shasum -a 256 | awk '{print $1}'; }

# Print the canonical project-relative path. Symlink escapes and paths outside
# the checkout are rejected before any receipt is written.
canonical_artifact() {
  local root="$1" input="$2" abs dir canon rel
  [[ -n "$input" ]] || die "--artifact is required"
  case "$input" in /*) abs="$input" ;; *) abs="$root/$input" ;; esac
  [[ -f "$abs" ]] || die "artifact file not found: $input"
  dir="$(cd "$(dirname "$abs")" && pwd -P)"; canon="$dir/$(basename "$abs")"
  case "$canon" in "$root"/*) rel="${canon#$root/}" ;; *) die "artifact must be inside project checkout: $input" ;; esac
  printf '%s' "$rel"
}

gate_expected_role() {
  case "$1" in
    master-plan-review) printf 'master-plan-reviewer' ;;
    master-plan-human|plan-human|report-human) printf 'human' ;;
    plan-review) printf 'seam-plan-reviewer' ;;
    report-review) printf 'seam-report-reviewer' ;;
    *) return 1 ;;
  esac
}

gate_validate_artifact() {
  local root="$1" gate="$2" rel="$3" issue
  issue="$(seams_issue "$root")"
  case "$gate" in
    master-plan-*) [[ "$rel" == docs/plans/*.md ]] || die "$gate requires an artifact under docs/plans/" ;;
    plan-*) [[ "$rel" == ".seams/$issue/"*-plan.md ]] || die "$gate requires the current issue's seam plan artifact" ;;
    report-*) [[ "$rel" == ".seams/$issue/"*-report.md ]] || die "$gate requires the current issue's seam report artifact" ;;
    *) die "invalid gate: $gate" ;;
  esac
}

gate_validate_source() {
  local role="$1" source="$2"
  case "$role" in
    human) [[ "$source" =~ ^discuss-session:[A-Za-z0-9][A-Za-z0-9._:-]{2,127}$ ]] || die "human approval source must be discuss-session:<completed-session-id>" ;;
    *) [[ "$source" =~ ^agent-session:[A-Za-z0-9][A-Za-z0-9._:-]{2,127}$ ]] || die "reviewer approval source must be agent-session:<id>" ;;
  esac
}

gate_receipt_path() {
  local root="$1" gate="$2" rel="$3" key
  key="$(sha256_text "$rel")"
  printf '%s/.seams/%s/gates/%s-%s.json' "$root" "$(seams_issue "$root")" "$gate" "$key"
}

gate_failure_path() {
  local root="$1" gate="$2" rel="$3" key
  key="$(sha256_text "$rel")"
  printf '%s/.seams/%s/gates/%s-%s-failure.json' "$root" "$(seams_issue "$root")" "$gate" "$key"
}

# Validate a receipt against both its schema and the artifact's current bytes.
# No artifact front matter or PR/chat prose participates in this decision.
gate_receipt_valid() {
  local root="$1" gate="$2" rel="$3" role receipt digest
  role="$(gate_expected_role "$gate")" || return 1
  receipt="$(gate_receipt_path "$root" "$gate" "$rel")"; [[ -f "$receipt" ]] || return 1
  digest="$(sha256_file "$root/$rel")"
  [[ "$(yq -p json -r '.schema_version // 0' "$receipt" 2>/dev/null)" == 1 ]] || return 1
  [[ "$(yq -p json -r '.kind // ""' "$receipt" 2>/dev/null)" == gate_receipt ]] || return 1
  [[ "$(yq -p json -r '.issue // ""' "$receipt" 2>/dev/null)" == "$(seams_issue "$root")" ]] || return 1
  [[ "$(yq -p json -r '.artifact // ""' "$receipt" 2>/dev/null)" == "$rel" ]] || return 1
  [[ "$(yq -p json -r '.digest // ""' "$receipt" 2>/dev/null)" == "$digest" ]] || return 1
  [[ "$(yq -p json -r '.gate // ""' "$receipt" 2>/dev/null)" == "$gate" ]] || return 1
  [[ "$(yq -p json -r '.role // ""' "$receipt" 2>/dev/null)" == "$role" ]] || return 1
  [[ "$(yq -p json -r '.verdict // ""' "$receipt" 2>/dev/null)" == approved ]] || return 1
  local receipt_source; receipt_source="$(yq -p json -r '.source // ""' "$receipt" 2>/dev/null)"
  case "$role" in
    human) [[ "$receipt_source" =~ ^discuss-session:[A-Za-z0-9][A-Za-z0-9._:-]{2,127}$ ]] || return 1 ;;
    *) [[ "$receipt_source" =~ ^agent-session:[A-Za-z0-9][A-Za-z0-9._:-]{2,127}$ ]] || return 1 ;;
  esac
}

gate_failure_current() {
  local root="$1" gate="$2" rel="$3" file digest verdict role
  file="$(gate_failure_path "$root" "$gate" "$rel")"; [[ -f "$file" ]] || return 1
  digest="$(sha256_file "$root/$rel")"; role="$(gate_expected_role "$gate")" || return 1
  [[ "$role" == human ]] || return 1
  [[ "$(yq -p json -r '.schema_version // 0' "$file" 2>/dev/null)" == 1 ]] || return 1
  [[ "$(yq -p json -r '.kind // ""' "$file" 2>/dev/null)" == gate_attempt ]] || return 1
  [[ "$(yq -p json -r '.issue // ""' "$file" 2>/dev/null)" == "$(seams_issue "$root")" ]] || return 1
  [[ "$(yq -p json -r '.artifact // ""' "$file" 2>/dev/null)" == "$rel" ]] || return 1
  [[ "$(yq -p json -r '.digest // ""' "$file" 2>/dev/null)" == "$digest" ]] || return 1
  [[ "$(yq -p json -r '.gate // ""' "$file" 2>/dev/null)" == "$gate" ]] || return 1
  [[ "$(yq -p json -r '.role // ""' "$file" 2>/dev/null)" == human ]] || return 1
  [[ "$(yq -p json -r '.source // ""' "$file" 2>/dev/null)" =~ ^monitor:[A-Za-z0-9][A-Za-z0-9._:-]{2,127}$ ]] || return 1
  [[ "$(yq -p json -r '.reason_code // ""' "$file" 2>/dev/null)" =~ ^(launch_failed|launch_cancelled|session_failed|session_cancelled)$ ]] || return 1
  verdict="$(yq -p json -r '.verdict // ""' "$file" 2>/dev/null)"
  [[ "$verdict" == failed || "$verdict" == cancelled ]]
}

parse_gate_args() {
  GATE_ARTIFACT="" GATE_NAME="" GATE_ROLE="" GATE_VERDICT="" GATE_SOURCE="" GATE_DIGEST="" GATE_REASON=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --artifact) GATE_ARTIFACT="${2:-}"; shift 2 ;;
      --gate) GATE_NAME="${2:-}"; shift 2 ;;
      --role) GATE_ROLE="${2:-}"; shift 2 ;;
      --verdict) GATE_VERDICT="${2:-}"; shift 2 ;;
      --source) GATE_SOURCE="${2:-}"; shift 2 ;;
      --digest) GATE_DIGEST="${2:-}"; shift 2 ;;
      --reason-code) GATE_REASON="${2:-}"; shift 2 ;;
      *) die "unknown/free-text gate input rejected: $1" ;;
    esac
  done
}

cmd_gate_approve() {
  parse_gate_args "$@"
  local root rel expected digest receipt ts
  root="$(project_root)"; rel="$(canonical_artifact "$root" "$GATE_ARTIFACT")"
  expected="$(gate_expected_role "$GATE_NAME")" || die "invalid gate: $GATE_NAME"
  [[ -z "$GATE_REASON" ]] || die "--reason-code is not valid for approval receipts"
  gate_validate_artifact "$root" "$GATE_NAME" "$rel"
  [[ "$GATE_ROLE" == "$expected" ]] || die "invalid role '$GATE_ROLE' for $GATE_NAME (expected $expected)"
  [[ "$GATE_VERDICT" == approved ]] || die "approval verdict must be exactly 'approved'"
  gate_validate_source "$GATE_ROLE" "$GATE_SOURCE"
  digest="$(sha256_file "$root/$rel")"
  [[ "$GATE_DIGEST" =~ ^[0-9a-f]{64}$ ]] || die "--digest must be a lowercase SHA-256 digest"
  [[ "$GATE_DIGEST" == "$digest" ]] || die "digest does not match current artifact content"
  case "$GATE_NAME" in
    master-plan-human) gate_receipt_valid "$root" master-plan-review "$rel" || die "current master-plan reviewer receipt required first" ;;
    plan-human) gate_receipt_valid "$root" plan-review "$rel" || die "current seam-plan reviewer receipt required first" ;;
    report-human) gate_receipt_valid "$root" report-review "$rel" || die "current seam-report reviewer receipt required first" ;;
  esac
  receipt="$(gate_receipt_path "$root" "$GATE_NAME" "$rel")"; mkdir -p "$(dirname "$receipt")"
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  ISSUE="$(seams_issue "$root")" ARTIFACT="$rel" DIGEST="$digest" GATE="$GATE_NAME" ROLE="$GATE_ROLE" VERDICT="$GATE_VERDICT" SOURCE="$GATE_SOURCE" RECORDED_AT="$ts" \
    yq -n -o json -I2 '{"schema_version":1,"kind":"gate_receipt","issue":strenv(ISSUE),"artifact":strenv(ARTIFACT),"digest":strenv(DIGEST),"gate":strenv(GATE),"role":strenv(ROLE),"verdict":strenv(VERDICT),"source":strenv(SOURCE),"recorded_at":strenv(RECORDED_AT)}' > "$receipt.tmp"
  mv "$receipt.tmp" "$receipt"
  printf 'recorded %s approval for %s (%s)\n' "$GATE_NAME" "$rel" "$digest"
}

cmd_gate_fail() {
  parse_gate_args "$@"
  local root rel expected digest file ts
  root="$(project_root)"; rel="$(canonical_artifact "$root" "$GATE_ARTIFACT")"
  expected="$(gate_expected_role "$GATE_NAME")" || die "invalid gate: $GATE_NAME"
  gate_validate_artifact "$root" "$GATE_NAME" "$rel"
  [[ "$expected" == human && "$GATE_ROLE" == human ]] || die "gate fail records only human review attempts"
  [[ "$GATE_VERDICT" == failed || "$GATE_VERDICT" == cancelled ]] || die "failure verdict must be 'failed' or 'cancelled'"
  [[ "$GATE_SOURCE" =~ ^monitor:[A-Za-z0-9][A-Za-z0-9._:-]{2,127}$ ]] || die "failure source must be monitor:<task-or-attempt-id>"
  [[ "$GATE_REASON" =~ ^(launch_failed|launch_cancelled|session_failed|session_cancelled)$ ]] || die "invalid --reason-code"
  digest="$(sha256_file "$root/$rel")"
  [[ -z "$GATE_DIGEST" || "$GATE_DIGEST" == "$digest" ]] || die "digest does not match current artifact content"
  file="$(gate_failure_path "$root" "$GATE_NAME" "$rel")"; mkdir -p "$(dirname "$file")"; ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  ISSUE="$(seams_issue "$root")" ARTIFACT="$rel" DIGEST="$digest" GATE="$GATE_NAME" ROLE=human VERDICT="$GATE_VERDICT" SOURCE="$GATE_SOURCE" REASON="$GATE_REASON" RECORDED_AT="$ts" \
    yq -n -o json -I2 '{"schema_version":1,"kind":"gate_attempt","issue":strenv(ISSUE),"artifact":strenv(ARTIFACT),"digest":strenv(DIGEST),"gate":strenv(GATE),"role":strenv(ROLE),"verdict":strenv(VERDICT),"source":strenv(SOURCE),"reason_code":strenv(REASON),"recorded_at":strenv(RECORDED_AT)}' > "$file.tmp"
  mv "$file.tmp" "$file"
  printf 'recorded blocked %s attempt for %s; gate did not advance\n' "$GATE_VERDICT" "$rel"
}

cmd_gate_digest() {
  parse_gate_args "$@"
  [[ -z "$GATE_NAME$GATE_ROLE$GATE_VERDICT$GATE_SOURCE$GATE_DIGEST$GATE_REASON" ]] || die "gate digest accepts only --artifact"
  local root rel; root="$(project_root)"; rel="$(canonical_artifact "$root" "$GATE_ARTIFACT")"
  printf 'artifact: %s\ndigest: %s\n' "$rel" "$(sha256_file "$root/$rel")"
}

cmd_gate_check() {
  parse_gate_args "$@"
  [[ -z "$GATE_ROLE$GATE_VERDICT$GATE_SOURCE$GATE_DIGEST$GATE_REASON" ]] || die "gate check accepts only --artifact and optional --gate"
  local root rel tier
  root="$(project_root)"; rel="$(canonical_artifact "$root" "$GATE_ARTIFACT")"
  if [[ -n "$GATE_NAME" ]]; then
    gate_validate_artifact "$root" "$GATE_NAME" "$rel"; gate_receipt_valid "$root" "$GATE_NAME" "$rel" || die "missing, invalid, or stale $GATE_NAME receipt for $rel"
    printf 'valid current receipt: %s %s\n' "$GATE_NAME" "$rel"; return
  fi
  case "$rel" in
    docs/plans/*.md) gate_receipt_valid "$root" master-plan-review "$rel" && gate_receipt_valid "$root" master-plan-human "$rel" || die "master plan requires current reviewer and human receipts" ;;
    *-plan.md) gate_receipt_valid "$root" plan-review "$rel" || die "seam plan requires a current reviewer receipt"; tier="$(fm_get "$root/$rel" '.tier')"; [[ "$tier" != 3 ]] || gate_receipt_valid "$root" plan-human "$rel" || die "Tier 3 seam plan requires a current human receipt" ;;
    *-report.md) gate_receipt_valid "$root" report-review "$rel" || die "seam report requires a current reviewer receipt"; tier="$(fm_get "$root/$rel" '.tier')"; [[ "$tier" != 3 ]] || gate_receipt_valid "$root" report-human "$rel" || die "Tier 3 seam report requires a current human receipt" ;;
    *) die "unsupported artifact path" ;;
  esac
  printf 'all required receipts are valid and current for %s\n' "$rel"
}

cmd_gate() {
  local action="${1:-}"; shift || true
  case "$action" in approve) cmd_gate_approve "$@" ;; fail) cmd_gate_fail "$@" ;; digest) cmd_gate_digest "$@" ;; check) cmd_gate_check "$@" ;; *) die "usage: seams gate approve|fail|digest|check [structured options]" ;; esac
}

# seams matter [--fields a,b,c] [--all] [--json] <file...>  — front-matter accessor
cmd_matter() {
  local fields="" all=0 json=0; local -a files=()
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --fields) fields="${2:-}"; [[ -n "$fields" ]] || die "--fields needs a comma list"; shift 2 ;;
      --all) all=1; shift ;;
      --json) json=1; shift ;;
      -*) die "unknown matter option: $1" ;;
      *) files+=("$1"); shift ;;
    esac
  done
  if [[ "$all" == 1 ]]; then
    local dir; dir="$(artifact_dir "$(project_root)")"
    [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
    local g; for g in "$dir"/[0-9]*.md; do [[ -e "$g" ]] && files+=("$g"); done
  fi
  [[ "${#files[@]}" -gt 0 ]] || die "usage: seams matter [--fields a,b,c] [--all] [--json] <file...>"
  local f k fmj obj
  if [[ "$json" == 1 ]]; then
    local out="[" first=1; local -a _ks=()
    [[ -n "$fields" ]] && IFS=',' read -ra _ks <<< "$fields"
    for f in "${files[@]}"; do
      [[ -f "$f" ]] || continue
      fmj="$(fm_block "$f" | yq -p yaml -o json -I0 2>/dev/null)"; [[ -n "$fmj" ]] || fmj="{}"
      if [[ -n "$fields" ]]; then
        local expr="{\"file\":\"$f\""
        for k in "${_ks[@]}"; do k="${k// /}"; expr+=",\"$k\":(.$k)"; done
        expr+="}"
        obj="$(printf '%s' "$fmj" | yq -p json -o json -I0 "$expr" 2>/dev/null || echo '{}')"
      else
        obj="$(printf '%s' "$fmj" | yq -p json -o json -I0 "{\"file\":\"$f\",\"front_matter\":.}" 2>/dev/null || echo '{}')"
      fi
      [[ "$first" == 1 ]] || out+=","; first=0; out+="$obj"
    done
    out+="]"
    printf '%s' "$out" | yq -p json -o json 2>/dev/null || printf '%s\n' "$out"
    return
  fi
  for f in "${files[@]}"; do
    if [[ ! -f "$f" ]]; then printf '%s\n  (not found)\n' "$f"; continue; fi
    if [[ -n "$fields" ]]; then
      printf '%s\n' "$f"
      IFS=',' read -ra _ks <<< "$fields"
      for k in "${_ks[@]}"; do k="${k// /}"; printf '  %s: %s\n' "$k" "$(fm_get "$f" ".${k}")"; done
    else
      printf '# %s\n' "$f"; fm_block "$f"; printf '\n'
    fi
  done
}

# seams ask --agent <type> [--seam <id>] "<query>"  — fallback context request.
# Does NOT look anything up: it logs the request (so we can see what agents reach
# for and tune prompts/commands), then points to the real sources.
cmd_ask() {
  local agent="${AGENT:-}" seam="" query="" logfile=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam)  seam="${2:-}";  shift 2 ;;
      -*) die "unknown ask option: $1" ;;
      *) query="${query:+$query }$1"; shift ;;
    esac
  done
  [[ -n "$query" ]] || die "usage: seams ask --agent <type> [--seam <id>] \"<query>\""
  local root issue branch master_plan dir afp ts
  root="$(project_root)"; issue="$(seams_issue "$root")"
  logfile="${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}"
  branch="$(git -C "$root" branch --show-current 2>/dev/null || true)"
  master_plan="$(seams_plan_path "$root")"; dir="$(artifact_dir "$root")"
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  mkdir -p "$(dirname "$logfile")" 2>/dev/null || true
  TS="$ts" AGENT="$agent" ISSUE="$issue" SEAM="$seam" BRANCH="$branch" CWD="$root" QUERY="$query" \
    yq -n -o json -I0 '{"ts":strenv(TS),"agent":strenv(AGENT),"issue":strenv(ISSUE),"seam":strenv(SEAM),"branch":strenv(BRANCH),"cwd":strenv(CWD),"query":strenv(QUERY)}' \
    >> "$logfile" 2>/dev/null || true
  afp="<artifact_folder>/"; [[ -n "$dir" ]] && afp="${dir#$root/}/"
  cat <<EOF
No indexed context for that query.

Try, in order:
- seams progress              shipped / in flight / anomalies / next
- seams state                 phase + current seam + locations
- master plan: ${master_plan:-(none yet)}   — find the relevant section
- a seam's meta: seams matter ${afp}<NNNN>-*-plan.md   (or -report.md; read the body only if needed)
- git log --oneline -15  /  git diff --cached
EOF
}

run_state() {
  local root cf="" issue="" plan="" branch_prefix="" gate_policy="" done_value="" done_truthy=0 phase next_action dir
  root="$(project_root)"; cd "$root"
  cf="$root/.seams/seams.toml"; [[ -f "$cf" ]] || cf=""
  if [[ -n "$cf" ]]; then
    issue="$(yq -p toml -oy -r '.seams.issue // ""' "$cf" 2>/dev/null || true)"
    plan="$(yq -p toml -oy -r '.seams.plan // ""' "$cf" 2>/dev/null || true)"
    branch_prefix="$(yq -p toml -oy -r '.seams.branch_prefix // ""' "$cf" 2>/dev/null || true)"
    gate_policy="$(yq -p toml -oy -r '.seams.gate_policy // ""' "$cf" 2>/dev/null || true)"
    done_value="$(yq -p toml -oy -r '.seams.done // ""' "$cf" 2>/dev/null || true)"
  fi
  case "$(printf '%s' "$done_value" | tr '[:upper:]' '[:lower:]')" in 1|true|yes|done) done_truthy=1 ;; esac
  phase="seams_in_progress"; next_action="Carve the next narrow seam from the plan."
  if [[ -z "$cf" || -z "$issue" ]]; then
    phase="bootstrap_incomplete"; next_action="Run 'seams setup' to create .seams/seams.toml."
  elif [[ "$done_truthy" -eq 1 ]]; then
    phase="finished"; next_action="done=true; all checklist items committed. Nothing to do."
  elif [[ -z "$plan" || ! -f "$root/$plan" ]]; then
    phase="needs_master_plan"; next_action="Run the master-plan phase, then record the plan in seams.toml."
  fi
  dir="$(artifact_dir "$root")"
  local cur="" cur_plan="" cur_report="" tier="" title="" status="" src="" statusline="" inprog=0 nocur="n/a (no seams yet)"
  if [[ -n "$dir" && -d "$dir" ]]; then
    cur="$(latest_seam_id "$dir")"
    if [[ -n "$cur" ]]; then
      cur_plan="$(seam_plan_file "$dir" "$cur")"; cur_report="$(seam_report_file "$dir" "$cur")"
      src="${cur_report:-$cur_plan}"
      title="$(fm_get "$src" '.title')"; tier="$(fm_get "$src" '.tier')"; status="$(fm_get "$src" '.status')"
      if [[ -n "$cur_report" ]] && is_committed "$cur_report"; then
        nocur="none in progress — last committed $cur; next is a fresh seam (no plan yet)"
      else
        inprog=1
        if [[ -n "$cur_report" ]]; then statusline="${status:-reported} (not committed)"; else statusline="${status:-planned}"; fi
      fi
    fi
  fi

  # Strict routing is the secure default. Older configs with no policy migrate
  # implicitly (state makes that visible); setup persists strict-v1 explicitly.
  if [[ -n "$gate_policy" && "$gate_policy" != strict-v1 ]]; then
    phase="gate_policy_error"; next_action="Unsupported gate policy '$gate_policy'; run 'seams setup' to persist strict-v1."
  elif [[ "$done_truthy" -ne 1 && -n "$cf" && -n "$issue" ]]; then
    local master_rel="" gr
    if [[ -n "$plan" && -f "$root/$plan" ]]; then
      master_rel="$(canonical_artifact "$root" "$plan")"
    elif [[ -n "$dir" && -d "$dir/gates" ]]; then
      for gr in "$dir"/gates/master-plan-review-*.json; do
        [[ -f "$gr" && "$gr" != *-failure.json ]] || continue
        master_rel="$(yq -p json -r '.artifact // ""' "$gr" 2>/dev/null || true)"
      done
    fi
    if [[ -z "$master_rel" ]]; then
      phase="needs_master_plan"; next_action="Create the master plan, then record reviewer approval with 'seams gate approve'."
    elif ! gate_receipt_valid "$root" master-plan-review "$master_rel"; then
      phase="needs_master_plan_review"; next_action="Re-review $master_rel and record a current master-plan-review receipt; prose/status fields do not count."
    elif ! gate_receipt_valid "$root" master-plan-human "$master_rel"; then
      if gate_failure_current "$root" master-plan-human "$master_rel"; then
        phase="blocked_human_review"; next_action="Human /discuss launch/session failed or was cancelled. Diagnose once, make at most one retry, then stop and ask the user; record success only with 'seams gate approve'."
      else
        phase="needs_master_plan_human_review"; next_action="Complete /discuss review, then record its approved verdict with 'seams gate approve'."
      fi
    elif [[ -z "$plan" ]]; then
      phase="needs_master_plan_record"; next_action="Run 'seams set plan $master_rel'; current reviewer and human receipts are valid."
    elif [[ "$inprog" == 1 && -n "$cur_plan" ]]; then
      local plan_rel="${cur_plan#$root/}" report_rel="${cur_report#$root/}"
      if ! gate_receipt_valid "$root" plan-review "$plan_rel"; then
        phase="needs_seam_plan_review"; next_action="Re-review $plan_rel and record a current plan-review receipt."
      elif [[ "$tier" == 3 ]] && ! gate_receipt_valid "$root" plan-human "$plan_rel"; then
        if gate_failure_current "$root" plan-human "$plan_rel"; then
          phase="blocked_human_review"; next_action="Tier 3 plan /discuss failed or was cancelled. Bounded diagnostic retry only, then stop and ask the user."
        else
          phase="needs_seam_plan_human_review"; next_action="Complete Tier 3 plan /discuss and record the approved receipt."
        fi
      elif [[ -n "$cur_report" ]] && ! gate_receipt_valid "$root" report-review "$report_rel"; then
        phase="needs_seam_report_review"; next_action="Re-review $report_rel and record a current report-review receipt."
      elif [[ -n "$cur_report" && "$tier" == 3 ]] && ! gate_receipt_valid "$root" report-human "$report_rel"; then
        if gate_failure_current "$root" report-human "$report_rel"; then
          phase="blocked_human_review"; next_action="Tier 3 report /discuss failed or was cancelled. Bounded diagnostic retry only, then stop and ask the user."
        else
          phase="needs_seam_report_human_review"; next_action="Complete Tier 3 report /discuss and record the approved receipt before commit."
        fi
      elif [[ -n "$cur_report" ]]; then
        phase="ready_to_commit"; next_action="All required current receipts are valid; verify with 'seams gate check --artifact $report_rel' before commit."
      else
        phase="ready_to_implement"; next_action="All required current plan receipts are valid; implement the approved seam."
      fi
    fi
  fi

  cat <<EOF
# SEAMS State

## State
phase:        $phase
next_action:  $next_action
EOF
  if [[ "$inprog" == 1 ]]; then
    local pl="(none yet)" rp="(none yet)"
    [[ -n "$cur_plan" ]]   && pl="${cur_plan#$root/}"
    [[ -n "$cur_report" ]] && rp="${cur_report#$root/}"
    printf 'current_seam: %s\n' "$cur"
    printf '  %-8s %s\n' 'title:'  "${title:-(untitled)}"
    printf '  %-8s %s\n' 'tier:'   "${tier:-?}"
    printf '  %-8s %s\n' 'status:' "$statusline"
    printf '  %-8s %s\n' 'plan:'   "$pl"
    printf '  %-8s %s\n' 'report:' "$rp"
  else
    printf 'current_seam: %s\n' "$nocur"
  fi
  local af="(none)"; [[ -n "$dir" ]] && af="${dir#$root/}/"
  cat <<EOF

## Locations
artifact_folder:  $af
master_plan:      ${plan:-none}
checkout:         $root
branch:           $(git branch --show-current 2>/dev/null || true)
branch_prefix:    ${branch_prefix:-none}
gate_policy:      ${gate_policy:-strict-v1 (implicit legacy-config migration; run seams setup to persist)}
EOF
}

# seams progress — cross-seam rollup (shipped / in flight / where to look)
cmd_progress() {
  local root dir issue plan; root="$(project_root)"; cd "$root"
  dir="$(artifact_dir "$root")"; issue="$(seams_issue "$root")"; plan="$(seams_plan_path "$root")"
  [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
  local -a ids=(); local f base id
  for f in "$dir"/[0-9]*-*-plan.md; do [[ -e "$f" ]] || continue; base="$(basename "$f")"; ids+=("${base%%-*}"); done
  [[ "${#ids[@]}" -gt 0 ]] && IFS=$'\n' read -r -d '' -a ids < <(printf '%s\n' "${ids[@]}" | sort -u && printf '\0')
  # pass 1: highest committed id (to detect stranded earlier seams)
  local id rf commit max_committed=""
  for id in ${ids[@]+"${ids[@]}"}; do
    rf="$(seam_report_file "$dir" "$id")"; commit=""; [[ -n "$rf" ]] && commit="$(fm_get "$rf" '.commit')"
    if [[ -n "$commit" && "$commit" != "null" ]]; then [[ -z "$max_committed" || "$id" > "$max_committed" ]] && max_committed="$id"; fi
  done
  # pass 2: classify
  local shipped="" inflight="" anomalies="" next_seam="" n_ship=0 n_fly=0 n_anom=0 pf src tier title ch status stg ns plrel rprel
  for id in ${ids[@]+"${ids[@]}"}; do
    pf="$(seam_plan_file "$dir" "$id")"; rf="$(seam_report_file "$dir" "$id")"; src="${rf:-$pf}"
    title="$(fm_get "$src" '.title')"; tier="$(fm_get "$src" '.tier')"; status="$(fm_get "$src" '.status')"; ch="$(fm_get "$src" '.checklist_ids[0]')"
    commit=""; [[ -n "$rf" ]] && commit="$(fm_get "$rf" '.commit')"
    ns=""; [[ -n "$rf" ]] && ns="$(fm_get "$rf" '.next_seam')"
    [[ -n "$ns" && "$ns" != "null" ]] && next_seam="$ns"   # keep the highest seam's next_seam (loop ascends)
    plrel="(none)"; [[ -n "$pf" ]] && plrel="${pf#$root/}"
    rprel="(none)"; [[ -n "$rf" ]] && rprel="${rf#$root/}"
    if [[ -n "$commit" && "$commit" != "null" ]]; then
      shipped+="$(printf '%-6s %-9s %-5s %-11s %s' "$id" "${ch:--}" "${tier:-?}" "$commit" "$title")"$'\n'; n_ship=$((n_ship+1))
    elif [[ -n "$max_committed" && "$id" < "$max_committed" ]]; then
      anomalies+="$(printf '%s  %s  \"%s\"\n      reported but never committed while later seams are committed — likely stranded.\n      plan:    %s\n      report:  %s\n      recommended: review its report + diff, then commit it, mark it superseded, or remove the artifact; reconcile before carving new seams.' "$id" "${ch:--}" "$title" "$plrel" "$rprel")"$'\n'; n_anom=$((n_anom+1))
    else
      if [[ -z "$rf" ]]; then stg="${status:-planned} (no report yet)"; else stg="${status:-reported} (not committed)"; fi
      inflight+="$(printf '%s  %s  \"%s\"\n      tier:    %s\n      status:  %s\n      plan:    %s\n      report:  %s' "$id" "${ch:--}" "$title" "${tier:-?}" "$stg" "$plrel" "$rprel")"$'\n'; n_fly=$((n_fly+1))
    fi
  done
  [[ -n "$shipped" ]] || shipped=$'(none yet)\n'
  [[ -n "$inflight" ]] || inflight=$'(none)\n'
  printf '# SEAMS Progress  —  %s\n\n' "${issue:-?}"
  printf '## Shipped (%s committed)\n' "$n_ship"
  printf '%-6s %-9s %-5s %-11s %s\n' 'seam' 'item' 'tier' 'commit' 'title'
  printf '%s\n' "$shipped"
  printf '## In flight (%s)\n%s\n' "$n_fly" "$inflight"
  [[ "$n_anom" -gt 0 ]] && printf '## ⚠ Anomalies (%s)\n%s\n' "$n_anom" "$anomalies"
  printf '## Next\n%s\n\n' "${next_seam:-(no next_seam recorded — carve from the master plan)}"
  cat <<EOF
## Where to look
master_plan:      ${plan:-none}
artifact_folder:  ${dir#$root/}/
skim_artifact:    seams matter <file>   (add --fields a,b,c / --all)
staged_diff:      git diff --cached
EOF
}

# seams info <seam_id> — one seam: plan+report meta, file links, diffstat.
cmd_info() {
  local seam="${1:-}"
  [[ -n "$seam" ]] || die "usage: seams info <seam_id>"
  local root dir issue; root="$(project_root)"; cd "$root"
  dir="$(artifact_dir "$root")"; issue="$(seams_issue "$root")"
  [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
  [[ "$seam" =~ ^[0-9]+$ ]] && printf -v seam '%04d' "$((10#$seam))"
  local pf rf; pf="$(seam_plan_file "$dir" "$seam")"; rf="$(seam_report_file "$dir" "$seam")"
  [[ -n "$pf" || -n "$rf" ]] || die "no seam '$seam' in ${dir#$root/}/"
  local src="${rf:-$pf}" title tier status ch depends commit review verif nextseam plrel rprel cflist
  title="$(fm_get "$src" '.title')"; tier="$(fm_get "$src" '.tier')"; status="$(fm_get "$src" '.status')"
  ch="$(fm_get "$src" '.checklist_ids | join(", ")')"
  depends="$(fm_get "${pf:-$src}" '.depends_on | join(", ")')"
  if [[ -n "$rf" ]]; then
    commit="$(fm_get "$rf" '.commit')"; review="$(fm_get "$rf" '.review_verdict')"
    verif="$(fm_get "$rf" '.verification_summary')"; nextseam="$(fm_get "$rf" '.next_seam')"
  fi
  printf '# Seam %s — %s\n\n## Meta\n' "$seam" "${issue:-?}"
  printf '%-13s %s\n' 'title:'     "${title:-(none)}"
  printf '%-13s %s\n' 'checklist:' "${ch:-(none)}"
  printf '%-13s %s\n' 'tier:'      "${tier:-?}"
  printf '%-13s %s\n' 'status:'    "${status:-?}"
  [[ -n "$depends"  && "$depends"  != "null" ]] && printf '%-13s %s\n' 'depends_on:'   "$depends"
  [[ -n "$review"   && "$review"   != "null" ]] && printf '%-13s %s\n' 'review:'       "$review"
  [[ -n "$commit"   && "$commit"   != "null" ]] && printf '%-13s %s\n' 'commit:'       "$commit"
  [[ -n "$verif"    && "$verif"    != "null" ]] && printf '%-13s %s\n' 'verification:' "$verif"
  [[ -n "$nextseam" && "$nextseam" != "null" ]] && printf '%-13s %s\n' 'next_seam:'    "$nextseam"
  plrel="(none)"; [[ -n "$pf" ]] && plrel="${pf#$root/}"
  rprel="(none yet)"; [[ -n "$rf" ]] && rprel="${rf#$root/}"
  printf '\n## Files\n%-9s %s\n%-9s %s\n' 'plan:' "$plrel" 'report:' "$rprel"
  printf '\n## Diff\n'
  if [[ -n "$commit" && "$commit" != "null" ]]; then
    git -C "$root" show "$commit" --stat --date=iso \
      --format='commit %H%nAuthor:     %an <%ae>%nAuthorDate: %ad%nCommit:     %cn <%ce>%nCommitDate: %cd%n%n%w(0,2,2)%B' \
      2>/dev/null || echo "(commit $commit not found locally)"
    printf '\nfull diff: seams diff %s\n' "$seam"
  else
    cflist="$(fm_get "$src" '.changed_files | join("\n")')"
    [[ -n "$cflist" && "$cflist" != "null" ]] && { printf 'expected files (front matter):\n'; printf '%s\n' "$cflist" | sed 's/^/  /'; }
    printf '\nuncommitted — live staged diff:\n'
    git -C "$root" diff --cached --stat 2>/dev/null | tail -25 || true
    printf '(full: seams diff %s)\n' "$seam"
  fi
}

# seams diff <seam_id | commit> — full diff for a seam (resolved via its report
# commit) or any git ref. Uncommitted seam -> the staged diff.
cmd_diff() {
  local ref="${1:-}"
  [[ -n "$ref" ]] || die "usage: seams diff <seam_id | commit>"
  local root; root="$(project_root)"; cd "$root"
  if [[ "$ref" =~ ^[0-9]{1,4}$ ]]; then
    local dir seam pf rf commit
    dir="$(artifact_dir "$root")"; [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
    printf -v seam '%04d' "$((10#$ref))"
    rf="$(seam_report_file "$dir" "$seam")"; pf="$(seam_plan_file "$dir" "$seam")"
    [[ -n "$pf" || -n "$rf" ]] || die "no seam '$seam' in ${dir#$root/}/"
    commit=""; [[ -n "$rf" ]] && commit="$(fm_get "$rf" '.commit')"
    if [[ -n "$commit" && "$commit" != "null" ]]; then
      git -C "$root" show "$commit"
    else
      printf '# seam %s — not committed; staged diff:\n\n' "$seam"
      git -C "$root" diff --cached
    fi
  else
    git -C "$root" show "$ref"
  fi
}

# seams set <key> <value> — mutate seams.toml via a validated fçade so agents never
# touch toml structure. Keys: plan|done|issue|branch_prefix.
cmd_set() {
  local key="${1:-}" val="${2:-}"
  [[ -n "$key" ]] || die "usage: seams set <key> <value>   (key: plan|done|issue|branch_prefix)"
  local root cf; root="$(project_root)"; cf="$root/.seams/seams.toml"
  [[ -f "$cf" ]] || die "no .seams/seams.toml (run 'seams setup' first)"
  case "$key" in
    plan)
      [[ -n "$val" ]] || die "usage: seams set plan <path>"
      local abs policy rel; case "$val" in /*) abs="$val" ;; *) abs="$root/$val" ;; esac
      [[ -f "$abs" ]] || die "plan file not found: $val"
      rel="$(canonical_artifact "$root" "$val")"; gate_validate_artifact "$root" master-plan-review "$rel"
      policy="$(yq -p toml -oy -r '.seams.gate_policy // ""' "$cf" 2>/dev/null || true)"
      [[ -z "$policy" || "$policy" == strict-v1 ]] || die "unsupported gate policy '$policy'"
      gate_receipt_valid "$root" master-plan-review "$rel" || die "cannot set plan: current master-plan reviewer receipt required"
      gate_receipt_valid "$root" master-plan-human "$rel" || die "cannot set plan: current master-plan human receipt required"
      val="$rel" yq -p toml -o toml -i '.seams.plan = strenv(val)' "$cf"; log "plan = $rel" ;;
    done)
      local b
      case "$(printf '%s' "${val:-true}" | tr '[:upper:]' '[:lower:]')" in
        true|1|yes|done) b=true ;;
        false|0|no) b=false ;;
        *) die "done must be true/false (got: $val)" ;;
      esac
      yq -p toml -o toml -i ".seams.done = $b" "$cf"; log "done = $b" ;;
    issue|branch_prefix)
      [[ -n "$val" ]] || die "usage: seams set $key <value>"
      val="$val" yq -p toml -o toml -i ".seams.$key = strenv(val)" "$cf"; log "$key = $val" ;;
    *) die "unknown key '$key' (allowed: plan, done, issue, branch_prefix)" ;;
  esac
}

# seams get <key> — read one seams.toml field (read counterpart to set).
cmd_get() {
  local key="${1:-}"; [[ -n "$key" ]] || die "usage: seams get <key>"
  local cf; cf="$(project_root)/.seams/seams.toml"
  [[ -f "$cf" ]] || die "no .seams/seams.toml"
  yq -p toml -oy -r ".seams.${key} // \"\"" "$cf" 2>/dev/null || true
}

# seams summary <seam_id> — one-line factual summary of a seam (prose projection of
# the info data), for building handoffs.
cmd_summary() {
  local seam="${1:-}"; [[ -n "$seam" ]] || die "usage: seams summary <seam_id>"
  local root dir; root="$(project_root)"; cd "$root"; dir="$(artifact_dir "$root")"
  [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
  [[ "$seam" =~ ^[0-9]+$ ]] && printf -v seam '%04d' "$((10#$seam))"
  local pf rf src; pf="$(seam_plan_file "$dir" "$seam")"; rf="$(seam_report_file "$dir" "$seam")"
  [[ -n "$pf" || -n "$rf" ]] || die "no seam '$seam' in ${dir#$root/}/"
  src="${rf:-$pf}"
  local title tier ch status commit verif nextseam stat
  title="$(fm_get "$src" '.title')"; tier="$(fm_get "$src" '.tier')"
  ch="$(fm_get "$src" '.checklist_ids | join(",")')"; status="$(fm_get "$src" '.status')"
  commit=""; verif=""; nextseam=""
  if [[ -n "$rf" ]]; then
    commit="$(fm_get "$rf" '.commit')"; verif="$(fm_get "$rf" '.verification_summary')"; nextseam="$(fm_get "$rf" '.next_seam')"
  fi
  if [[ -n "$commit" && "$commit" != "null" ]]; then stat="committed ${commit:0:9}"; else stat="${status:-in progress}"; fi
  printf 'Seam %s · %s · T%s · %s — %s\n' "$seam" "${ch:-?}" "${tier:-?}" "$stat" "${title:-?}"
  [[ -n "$verif"    && "$verif"    != "null" ]] && printf 'Verify: %s\n' "$verif"
  [[ -n "$nextseam" && "$nextseam" != "null" ]] && printf 'Next: %s\n' "$nextseam"
  return 0
}

run_status() {
  local root seams_dir
  root="$(project_root)"
  seams_dir="$root/.seams"
  printf 'project: %s\n' "$root"
  if [[ -d "$seams_dir" ]]; then
    printf 'status: setup\n'
    [[ -f "$seams_dir/seams.toml" ]] && printf 'config: %s\n' "$seams_dir/seams.toml"
    [[ -d "$root/.pi/agents" ]] && printf 'pi agents: %s\n' "$root/.pi/agents"
  else
    printf 'status: not setup\n'
  fi
}

run_cleanup() {
  local root seams_dir force=0 dry=0 done_value="" done_truthy=0 f tgt path target
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --force|-f) force=1; shift ;;
      --dry-run|-n) dry=1; shift ;;
      -h|--help)
        cat <<'USAGE'
Usage: seams cleanup [--force] [--dry-run]

Remove the local SEAMS scaffolding in the current checkout: the .pi/agents
specialist links SEAMS created and the .seams/ directory. Refuses an unfinished
session unless --force. Leaves databases and the pi-subagents extension entry in
.pi/settings.json untouched.
USAGE
        return 0 ;;
      *) die "unknown argument: $1 (see: seams cleanup --help)" ;;
    esac
  done

  root="$(project_root)"
  seams_dir="$root/.seams"
  [[ -e "$seams_dir" ]] || { log "nothing to clean up: $seams_dir does not exist"; return 0; }

  # Refuse to nuke an unfinished session unless forced (seams.done marks completion).
  if [[ -f "$seams_dir/seams.toml" ]]; then
    done_value="$(yq -p toml -oy -r '.seams.done // ""' "$seams_dir/seams.toml" 2>/dev/null || true)"
  fi
  case "$(printf '%s' "$done_value" | tr '[:upper:]' '[:lower:]')" in
    1|true|yes|done) done_truthy=1 ;;
  esac
  if [[ "$force" != "1" && "$done_truthy" != "1" ]]; then
    die "session appears unfinished (seams.done is not true); re-run with --force after confirmation"
  fi

  do_run() {
    if [[ "$dry" == "1" ]]; then printf '[seams] dry-run: ' >&2; printf '%q ' "$@" >&2; printf '\n' >&2; else "$@"; fi
  }

  # Remove SEAMS-owned .pi/agents entries: baked real files matching a built
  # agent name, plus any legacy symlinks into the SEAMS template. Then prune the
  # dir if empty.
  if [[ -d "$root/.pi/agents" ]]; then
    local build_agents="$SEAMS_HOME/build/pi/agents" base
    for f in "$root"/.pi/agents/*.md; do
      [[ -e "$f" || -L "$f" ]] || continue
      base="$(basename "$f")"
      if [[ -e "$build_agents/$base" ]]; then
        log "removing .pi/agents/$base"; do_run rm -f "$f"; continue
      fi
      if [[ -L "$f" ]]; then
        tgt="$(readlink "$f")"
        case "$tgt" in */template/pi/agents/*) log "removing .pi/agents/$base"; do_run rm -f "$f" ;; esac
      fi
    done
    if [[ "$dry" != "1" ]]; then
      rmdir "$root/.pi/agents" 2>/dev/null || true
      rmdir "$root/.pi" 2>/dev/null || true
    fi
  fi

  # Legacy: remove any root-level symlinks that point into .seams.
  for path in "$root"/*; do
    [[ -L "$path" ]] || continue
    target="$(readlink "$path")"
    case "$target" in
      .seams/*|"$seams_dir"/*) log "removing symlink ${path#$root/}"; do_run rm -f "$path" ;;
    esac
  done

  log "removing .seams/"
  do_run rm -rf "$seams_dir"
  log "done (databases and the pi-subagents extension install were left untouched)"
}

run_coordinator() {
  local root prompt_file name fm body model thinking tools context_files kickoff
  root="$(project_root)"
  [[ -d "$root/.seams" ]] || die "no .seams directory in $root; run 'seams setup' first"
  # The coordinator is defined once as a pi-subagents agent. pi can't boot the
  # main session *as* an agent type, so we translate that one file's front
  # matter into pi flags and use its body as the (replace-mode) system prompt.
  prompt_file="$root/.pi/agents/coordinator.md"
  [[ -f "$prompt_file" ]] || die "coordinator agent not found at $prompt_file; run 'seams setup' first"
  command -v pi >/dev/null 2>&1 || die "pi not found in PATH. Install Pi first from https://pi.dev, then re-run 'seams'."

  # Split YAML front matter from the body (front matter = lines between the
  # first two '---' markers).
  fm="$(awk 'NR==1&&/^---[[:space:]]*$/{f=1;next} f&&/^---[[:space:]]*$/{exit} f{print}' "$prompt_file")"
  body="$(awk 'seen>=2{print} /^---[[:space:]]*$/{seen++}' "$prompt_file")"
  [[ -n "$body" ]] || body="$(cat "$prompt_file")"
  model="$(printf '%s' "$fm" | yq -p yaml -o yaml '.model // ""' 2>/dev/null || true)"
  thinking="$(printf '%s' "$fm" | yq -p yaml -o yaml '.thinking // ""' 2>/dev/null || true)"
  tools="$(printf '%s' "$fm" | yq -p yaml -o yaml '.tools // ""' 2>/dev/null | tr -d ' ' || true)"
  context_files="$(printf '%s' "$fm" | yq -p yaml -o yaml '.context_files // false' 2>/dev/null || true)"

  name="SEAMS coordinator: $(basename "$root")"
  # Pre-run the deterministic context so the coordinator boots already oriented,
  # saving it a startup tool round-trip. Injected into the kickoff as if it had
  # run them itself (functions, so not logged to commands.jsonl).
  local kstate kprogress
  kstate="$( run_state 2>/dev/null || true )"
  kprogress="$( cmd_progress 2>/dev/null || true )"
  kickoff="Start or resume the SEAMS workflow for this project.

Some seams context has been preloaded — output below. Only re-run after any change that affects them.

\$ seams state
${kstate:-(unavailable)}

\$ seams progress
${kprogress:-(unavailable)}"

  local -a pi_args=(--name "$name")
  [[ -n "$model" ]]    && pi_args+=(--model "$model")
  [[ -n "$thinking" ]] && pi_args+=(--thinking "$thinking")
  [[ -n "$tools" ]]    && pi_args+=(--tools "$tools")
  # The body is the coordinator's full system prompt. Also load the repo's
  # AGENTS.md/CLAUDE.md as context when the agent opts in (context_files: true).
  pi_args+=(--system-prompt "$body")
  [[ "$context_files" == "true" ]] || pi_args+=(--no-context-files)

  # Extended (1h) prompt-cache retention. The coordinator is long-lived and every
  # specialist is relaunched across seams (gaps > the default 5-min cache), so the
  # large baked system prompts only pay a cache write once per hour instead of per
  # launch. Applies to all in-process subagents too. Override by pre-setting
  # PI_CACHE_RETENTION (e.g. to "" for the 5-min default).
  export PI_CACHE_RETENTION="${PI_CACHE_RETENTION:-long}"

  # Allow headless subagent-launched shell monitors (pi-event-monitor) without a
  # prompt. Note: only affects headless (no-UI) sessions; the interactive
  # coordinator still confirms (the extension gates this behind !hasUI).
  export PI_MONITOR_ALLOW_HEADLESS_SHELL="${PI_MONITOR_ALLOW_HEADLESS_SHELL:-1}"

  log "starting coordinator parent pi session (model=${model:-default}, thinking=${thinking:-default}, cache=${PI_CACHE_RETENTION:-default})"
  cd "$root"
  exec pi "${pi_args[@]}" "$kickoff"
}

run() {
  local root
  root="$(project_root)"
  if [[ ! -d "$root/.seams" ]]; then
    log "not set up for SEAMS here: $root"
    log "Run setup first — it offers an isolated worktree, so this checkout stays clean:"
    log "  seams setup"
    log "  seams setup --config <dir>   # also link project config + run its setup-hook"
    log "                               # (e.g. --config docs/seams_config)"
    return 0
  fi
  # Re-bake any agents whose built source or project config changed since the
  # last bake, so the coordinator always launches up-to-date specialists.
  local build_dir="$SEAMS_HOME/build/pi/agents"
  [[ -d "$build_dir" && -d "$root/.seams/config" ]] && bake_agents "$build_dir" "$root/.pi/agents" "$root/.seams/config"
  run_coordinator
}

# Global flags, accepted before or after the subcommand:
#   --no-log         internal/nested call (e.g. build.sh -> seams render); skip logging
#   --agent <type>   caller identity, tagged into the usage log (optional; commands ignore it)
NOLOG=0
AGENT=""
_argv=()
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --no-log)  NOLOG=1; shift ;;
    --agent)   AGENT="${2:-}"; shift 2 ;;
    --agent=*) AGENT="${1#--agent=}"; shift ;;
    *)         _argv+=("$1"); shift ;;
  esac
done
set -- ${_argv[@]+"${_argv[@]}"}
cmd="${1:-}"
[[ "$NOLOG" == 1 ]] || log_invocation "$@"
# Human-facing commands get the SEAMS banner (stderr); machine/agent-facing ones
# stay quiet so their stdout is clean to parse.
case "$cmd" in
  state|progress|info|diff|matter|summary|set|get|ask|gate|render|-V|--version|version) ;;
  *) banner ;;
esac
case "$cmd" in
  -h|--help|help) usage ;;
  -V|--version|version) version ;;
  setup) shift; setup "$@" ;;
  run) shift; run "$@" ;;
  build) shift; cmd_build "$@" ;;
  render) shift; cmd_render "$@" ;;
  matter) shift; cmd_matter "$@" ;;
  progress) shift; cmd_progress "$@" ;;
  info) shift; cmd_info "$@" ;;
  diff) shift; cmd_diff "$@" ;;
  summary) shift; cmd_summary "$@" ;;
  set) shift; cmd_set "$@" ;;
  get) shift; cmd_get "$@" ;;
  ask) shift; cmd_ask "$@" ;;
  gate) shift; cmd_gate "$@" ;;
  state) shift; run_state "$@" ;;
  status) shift; run_status "$@" ;;
  cleanup) shift; run_cleanup "$@" ;;
  "") run ;;
  *) usage >&2; die "unknown command: $cmd" ;;
esac
