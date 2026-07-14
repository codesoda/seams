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
seams <command> — SEAMS CLI (no command = run)
  run       start/resume the SEAMS session
  setup     one-time repo setup [--config <dir>] [--no-worktree]
  build     bake .pi/agents from built prompts + config [--force]
  render    expand a template's {{@includes}} to stdout
  matter    print artifact front matter [--fields a,b] [--all] [--json]
  record    record a durable workflow outcome (the one mutating command)
  progress  rollup: shipped / in flight / anomalies / next
  info      one seam: meta, files, diffstat
  diff      full diff for a seam id or git ref
  summary   one-line seam summary for handoffs
  set       write a seams.toml key (plan|done|issue|branch_prefix)
  get       read a seams.toml key
  ask       log a context request; prints where to look
  state     durable stage + exact legal record commands [--expect <stage>]
  status    basic setup/session status
  cleanup   remove session scaffolding [--force]
Flags (any command): --agent <type>  --no-log  --version
Full prose: seams help --full    Per-command: seams <cmd> --help
USAGE
}

usage_full() {
  cat <<'USAGE'
Usage:
  seams                 Same as `seams run`
  seams run             Start SEAMS in the current repo; offer setup if needed
  seams setup [args]    Set up SEAMS in the current repo
  seams build [--force] Bake .pi/agents from built prompts + project config
  seams render <f>      Render a prompt template's {{@includes}} to stdout
  seams matter <f>      Print an artifact's front matter (--fields, --all, --json)
  seams record <artifact> --outcome <value> --source <evidence>
                        Record a durable workflow outcome (the one mutating
                        command; digest-bound, append-only records ledger)
  seams progress        Cross-seam rollup: shipped / in flight / anomalies / next
  seams info <seam_id>  One seam: plan+report meta, file links, diffstat
  seams diff <id|sha>   Full diff for a seam (via its commit) or a git ref
  seams summary <id>    One-line factual summary of a seam (for handoffs)
  seams set <key> <val> Set a seams.toml field (plan|done|issue|branch_prefix)
  seams get <key>       Read a seams.toml field
  seams ask "<q>"       Log a context request; point to where to look (no lookup)
  seams state           Print phase + durable restart stage + legal records
                        (--expect <stage> for scripted stage assertions)
  seams status          Show basic SEAMS setup/session status
  seams cleanup         Remove finished session scaffolding (--force to override)
  seams --help          Show the short command index
  seams help --full     Show this full help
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
  log "done. Dropping you into the worktree — run 'seams' to start:"
  log "  $ROOT"
  cd "$ROOT"
  exec "${SHELL:-bash}"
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

# fm_load parses a file's front matter ONCE in pure bash (zero forks, vs one
# awk+yq pipeline per field via fm_get) and fills the fixed FM_* globals below.
# It handles the flat `key: value` scalars SEAMS artifacts use (one layer of
# surrounding quotes stripped) plus the simple arrays — inline `key: [a, b]`
# and indented `- item` blocks — joined with newlines. Lifecycle facts never
# live in front matter (ledger owns those). Anything fancier: use fm_get.
FM_artifact="" FM_issue="" FM_seam_id="" FM_title="" FM_tier="" FM_seam_kind=""
FM_requires_human_approval="" FM_next_seam="" FM_verification_summary=""
FM_checklist_ids="" FM_depends_on="" FM_changed_files=""

# _fm_unquote: trim whitespace and strip one layer of matching quotes from $_fmv.
_fmv=""
_fm_unquote() {
  _fmv="${_fmv#"${_fmv%%[![:space:]]*}"}"
  _fmv="${_fmv%"${_fmv##*[![:space:]]}"}"
  case "$_fmv" in
    \"*\") _fmv="${_fmv#\"}"; _fmv="${_fmv%\"}"; _fmv="${_fmv//\\\"/\"}" ;;
    \'*\') _fmv="${_fmv#\'}"; _fmv="${_fmv%\'}" ;;
  esac
}

# _fm_append_list <key>: append $_fmv to the newline-joined list FM_<key>.
_fm_append_list() {
  local var="FM_$1" cur
  cur="${!var}"
  printf -v "$var" '%s' "${cur:+$cur$'\n'}$_fmv"
}

fm_load() {
  local file="$1" line key val rest first=1 lastkey=""
  FM_artifact="" FM_issue="" FM_seam_id="" FM_title="" FM_tier="" FM_seam_kind=""
  FM_requires_human_approval="" FM_next_seam="" FM_verification_summary=""
  FM_checklist_ids="" FM_depends_on="" FM_changed_files=""
  [[ -n "$file" && -f "$file" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$first" == 1 ]]; then
      first=0
      [[ "$line" =~ ^---[[:space:]]*$ ]] || return 0   # no front matter
      continue
    fi
    [[ "$line" =~ ^---[[:space:]]*$ ]] && break
    if [[ "$line" =~ ^[[:space:]]+-[[:space:]]+(.*)$ ]]; then
      # block-style array item under the last seen (whitelisted) array key
      [[ -n "$lastkey" ]] || continue
      _fmv="${BASH_REMATCH[1]}"; _fm_unquote
      [[ -n "$_fmv" ]] && _fm_append_list "$lastkey"
      continue
    fi
    if ! [[ "$line" =~ ^([A-Za-z0-9_]+):(.*)$ ]]; then lastkey=""; continue; fi
    key="${BASH_REMATCH[1]}"; val="${BASH_REMATCH[2]}"
    lastkey=""
    case "$key" in
      checklist_ids|depends_on|changed_files)
        _fmv="$val"; _fm_unquote; val="$_fmv"
        if [[ "$val" == \[*\] ]]; then
          # inline array: split on commas, unquote each element
          rest="${val#\[}"; rest="${rest%\]}"
          while [[ -n "$rest" ]]; do
            _fmv="${rest%%,*}"
            if [[ "$_fmv" == "$rest" ]]; then rest=""; else rest="${rest#*,}"; fi
            _fm_unquote
            [[ -n "$_fmv" ]] && _fm_append_list "$key"
          done
        elif [[ -z "$val" ]]; then
          lastkey="$key"   # block-style array follows
        fi
        ;;
      artifact|issue|seam_id|title|tier|seam_kind|requires_human_approval|next_seam|verification_summary)
        _fmv="$val"; _fm_unquote
        printf -v "FM_$key" '%s' "$_fmv"
        ;;
    esac
  done < "$file"
  return 0
}

# ── Single-read seams.toml loader ─────────────────────────────────────────────
# One yq -p toml call fills all TOML_* fields (vs one yq per field).
TOML_ISSUE="" TOML_PLAN="" TOML_PREFIX="" TOML_DONE=""
load_toml() {
  local cf="$1/.seams/seams.toml"
  TOML_ISSUE="" TOML_PLAN="" TOML_PREFIX="" TOML_DONE=""
  [[ -f "$cf" ]] || return 1
  {
    read -r TOML_ISSUE || true
    read -r TOML_PLAN || true
    read -r TOML_PREFIX || true
    read -r TOML_DONE || true
  } < <(yq -p toml -oy -r \
    '(.seams.issue // ""), (.seams.plan // ""), (.seams.branch_prefix // ""), (.seams.done // "")' \
    "$cf" 2>/dev/null) || true
  return 0
}

# ── Durable records ledger ────────────────────────────────────────────────────
# Lifecycle truth lives in an append-only JSONL ledger, never in artifact front
# matter or prose. Every record binds the artifact's canonical project-relative
# path and its SHA-256 digest at recording time, so hand-editing an approved
# artifact makes the approval stale and routes the artifact back to review.
records_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/ledger.jsonl' "$d"; return 0; }

# Single-slot digest cache: artifact_lifecycle hashes the same file several
# times per seam (stage + completeness checks). Artifact files never change
# within one CLI invocation, so consecutive repeats are safe to memoize.
_DIG_PATH="" _DIG_VAL=""

# digest_preload <dir>: hash every artifact in <dir> with ONE shasum fork and
# cache the output; sha256_file consults the cache before forking. Artifact
# files never change within one CLI invocation. Load from the main shell.
DIGEST_TSV="" DIGEST_LOADED_FOR=""
digest_preload() {
  local dir="$1" f; local -a fs=()
  [[ "$DIGEST_LOADED_FOR" == "$dir" ]] && return 0
  DIGEST_LOADED_FOR="$dir"; DIGEST_TSV=""
  for f in "$dir"/[0-9]*-*.md; do [[ -e "$f" ]] && fs+=("$f"); done
  [[ "${#fs[@]}" -gt 0 ]] || return 0
  DIGEST_TSV="$(shasum -a 256 "${fs[@]}" 2>/dev/null || true)"
  return 0
}

sha256_file() {
  local f="$1" line
  if [[ -n "$DIGEST_TSV" ]]; then
    while IFS= read -r line; do
      case "$line" in *"  $f") printf '%s' "${line%% *}"; return 0 ;; esac
    done <<< "$DIGEST_TSV"
  fi
  shasum -a 256 "$f" | awk '{print $1}'
}

# One-pass cached ledger load. LEDGER_TSV rows:
#   artifact<TAB>record<TAB>outcome<TAB>target<TAB>digest<TAB>sha<TAB>source
# ('-' marks an empty field). One yq parse per invocation instead of one per
# artifact lookup; filtering happens in bash. Cache lives in the main shell
# (load it there before reading from process substitutions) and must be
# invalidated after any append.
LEDGER_TSV="" LEDGER_LOADED_FOR=""
load_ledger() {
  local root="$1" lf
  [[ "$LEDGER_LOADED_FOR" == "$root" ]] && return 0
  LEDGER_LOADED_FOR="$root"; LEDGER_TSV=""
  lf="$(records_ledger "$root")"
  [[ -n "$lf" && -f "$lf" ]] || return 0
  LEDGER_TSV="$(yq -p json -o tsv \
    '[.artifact // "-", .record // "-", .outcome // "-", .target // "-", .digest // "-", .sha // "-", .source // "-"]' \
    "$lf" 2>/dev/null || true)"
  return 0
}
ledger_invalidate() { LEDGER_LOADED_FOR=""; LEDGER_TSV=""; _DIG_PATH=""; _DIG_VAL=""; DIGEST_TSV=""; DIGEST_LOADED_FOR=""; }

# Rows for one artifact, in ledger order: record outcome target digest sha source
# ('-' marks an empty field; TSV).
artifact_record_rows() {
  local root="$1" rel="$2" art rest
  load_ledger "$root"
  [[ -n "$LEDGER_TSV" ]] || return 0
  while IFS=$'\t' read -r art rest; do
    [[ "$art" == "$rel" ]] && printf '%s\n' "$rest"
  done <<< "$LEDGER_TSV"
  return 0
}

artifact_superseded_rel() {
  local root="$1" rel="$2" art record outcome rest
  load_ledger "$root"
  [[ -n "$LEDGER_TSV" ]] || return 1
  while IFS=$'\t' read -r art record outcome rest; do
    [[ "$art" == "$rel" && "$outcome" == "superseded" ]] && return 0
  done <<< "$LEDGER_TSV"
  return 1
}

artifact_commit_sha() {
  local root="$1" rel="$2" art record outcome target digest sha rest
  load_ledger "$root"
  [[ -n "$LEDGER_TSV" ]] || return 0
  while IFS=$'\t' read -r art record outcome target digest sha rest; do
    if [[ "$art" == "$rel" && "$outcome" == "committed" ]]; then
      [[ "$sha" == "-" ]] && sha=""
      printf '%s\n' "$sha"
      return 0
    fi
  done <<< "$LEDGER_TSV"
  return 0
}

# Reduce one artifact's ledger records, in order, into current lifecycle facts.
# Sets the LC_* globals. A digest-bound fact is *current* only while the
# artifact's bytes still match the digest recorded with it.
artifact_lifecycle() {
  local root="$1" rel="$2" record outcome target digest sha source
  LC_SUPERSEDED=0 LC_REVIEW="" LC_REVIEW_DIGEST="" LC_REVIEW_TARGET=""
  LC_HUMAN="" LC_HUMAN_DIGEST="" LC_HUMAN_TARGET="" LC_IMPL="" LC_IMPL_DIGEST=""
  LC_COMMITTING_DIGEST="" LC_COMMIT_SHA="" LC_HANDOFF="" LC_CUR_DIGEST=""
  if [[ -f "$root/$rel" ]]; then
    if [[ "$_DIG_PATH" == "$root/$rel" && -n "$_DIG_VAL" ]]; then LC_CUR_DIGEST="$_DIG_VAL"
    else
      LC_CUR_DIGEST="$(sha256_file "$root/$rel")"
      _DIG_PATH="$root/$rel"; _DIG_VAL="$LC_CUR_DIGEST"
    fi
  fi
  load_ledger "$root"   # cache in the main shell before the subshell read below
  while IFS=$'\t' read -r record outcome target digest sha source; do
    [[ -n "$record" ]] || continue
    [[ "$target" == "-" ]] && target=""
    [[ "$digest" == "-" ]] && digest=""
    [[ "$sha" == "-" ]] && sha=""
    case "$outcome" in
      approved|approved_with_notes)
        case "$record" in
          *_human) LC_HUMAN="$outcome"; LC_HUMAN_DIGEST="$digest"; LC_HUMAN_TARGET="" ;;
          *)       LC_REVIEW="$outcome"; LC_REVIEW_DIGEST="$digest"; LC_REVIEW_TARGET="" ;;
        esac ;;
      changes_requested)
        case "$record" in
          *_human) LC_HUMAN="$outcome"; LC_HUMAN_DIGEST="$digest"; LC_HUMAN_TARGET="$target" ;;
          *)       LC_REVIEW="$outcome"; LC_REVIEW_DIGEST="$digest"; LC_REVIEW_TARGET="$target" ;;
        esac
        LC_HANDOFF="" ;;   # any requested change reopens a completed handoff
      failed|cancelled) LC_HUMAN="$outcome"; LC_HUMAN_DIGEST="$digest"; LC_HUMAN_TARGET="" ;;
      started|verified) LC_IMPL="$outcome"; LC_IMPL_DIGEST="$digest" ;;
      committing) LC_COMMITTING_DIGEST="$digest" ;;
      committed) [[ -z "$LC_COMMIT_SHA" ]] && LC_COMMIT_SHA="$sha" ;;
      complete) LC_HANDOFF="complete" ;;
      superseded) LC_SUPERSEDED=1 ;;
    esac
  done < <(artifact_record_rows "$root" "$rel")
  return 0
}

lc_current() { [[ -n "$2" && "$2" == "$LC_CUR_DIGEST" && -n "$LC_CUR_DIGEST" ]] && [[ -n "$1" ]]; }
lc_review_approved_current() { [[ "$LC_REVIEW" == approved || "$LC_REVIEW" == approved_with_notes ]] && lc_current "$LC_REVIEW" "$LC_REVIEW_DIGEST"; }
lc_review_changes_current()  { [[ "$LC_REVIEW" == changes_requested ]] && lc_current "$LC_REVIEW" "$LC_REVIEW_DIGEST"; }
lc_human_approved_current()  { [[ "$LC_HUMAN" == approved || "$LC_HUMAN" == approved_with_notes ]] && lc_current "$LC_HUMAN" "$LC_HUMAN_DIGEST"; }
lc_human_changes_current()   { [[ "$LC_HUMAN" == changes_requested ]] && lc_current "$LC_HUMAN" "$LC_HUMAN_DIGEST"; }
lc_human_blocked_current()   { [[ "$LC_HUMAN" == failed || "$LC_HUMAN" == cancelled ]] && lc_current "$LC_HUMAN" "$LC_HUMAN_DIGEST"; }
lc_impl_started_current()    { [[ "$LC_IMPL" == started ]] && lc_current "$LC_IMPL" "$LC_IMPL_DIGEST"; }
lc_impl_verified_current()   { [[ "$LC_IMPL" == verified ]] && lc_current "$LC_IMPL" "$LC_IMPL_DIGEST"; }
lc_committing_current()      { lc_current "x" "$LC_COMMITTING_DIGEST"; }

# A report may advance only against a live, fully approved, verified
# implementation seam plan (all facts digest-current).
plan_supports_report() {
  local root="$1" plan_rel="$2" tier rha kind req=0
  [[ -n "$plan_rel" && -f "$root/$plan_rel" ]] || return 1
  artifact_lifecycle "$root" "$plan_rel"
  [[ "$LC_SUPERSEDED" == 0 ]] || return 1
  lc_review_approved_current || return 1
  fm_load "$root/$plan_rel"
  tier="$FM_tier"; rha="$FM_requires_human_approval"
  [[ "$tier" == "3" || "$rha" == "true" ]] && req=1
  if [[ "$req" == 1 ]]; then lc_human_approved_current || return 1; fi
  kind="${FM_seam_kind:-implementation}"
  [[ "$kind" == "implementation" ]] || return 1
  lc_impl_verified_current
}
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

front_matter_is_closed() {
  awk '
    NR == 1 { first = ($0 ~ /^---[[:space:]]*$/); if (!first) exit 1; next }
    /^---[[:space:]]*$/ { closed = 1; exit }
    END { if (!first || !closed) exit 1 }
  ' "$1" >/dev/null 2>&1
}

canonical_regular_file() {
  local f="$1" d b
  [[ -f "$f" && ! -L "$f" ]] || return 1
  d="$(cd "$(dirname "$f")" 2>/dev/null && pwd -P)" || return 1
  b="$(basename "$f")"
  printf '%s/%s' "$d" "$b"
}

# Static identity validation only. Lifecycle facts live in the records ledger,
# never in front matter, so no lifecycle fields are read (or accepted) here.
validate_record_artifact() {
  local f="$1" artifact tier kind required
  front_matter_is_closed "$f" || die "artifact must have valid closed YAML front matter: $f"
  fm_block "$f" | yq -p yaml -e 'tag == "!!map"' >/dev/null 2>&1 || die "invalid YAML front matter: $f"
  artifact="$(fm_get "$f" '.artifact')"
  case "$artifact" in master_plan|seam_plan|seam_report) ;; *) die "unsupported artifact type '$artifact'" ;; esac
  required="$(fm_get "$f" '.requires_human_approval')"
  case "$required" in ""|true|false) ;; *) die "requires_human_approval must be boolean" ;; esac
  if [[ "$artifact" == "seam_plan" || "$artifact" == "seam_report" ]]; then
    tier="$(fm_get "$f" '.tier')"; case "$tier" in 1|2|3) ;; *) die "invalid or missing tier '$tier'" ;; esac
    [[ -n "$(fm_get "$f" '.seam_id')" ]] || die "seam artifacts must declare seam_id"
  fi
  if [[ "$artifact" == "seam_plan" ]]; then
    kind="$(fm_get "$f" '.seam_kind')"
    case "$kind" in ""|implementation|plan_only) ;; *) die "invalid seam_kind '$kind'" ;; esac
  fi
}

# artifact_stage <root> <rel>: compute one artifact's durable stage from the
# ledger. Leaves lifecycle facts in LC_* and sets ART_KIND, ART_TIER,
# ART_REQ_HUMAN, PLAN_KIND, RELATED_PLAN_REL, RELATED_REPORT_REL, STAGE.
artifact_stage() {
  local root="$1" rel="$2" file dir seam_id report_ok=0 rfile pfile
  file="$root/$rel"; dir="$(artifact_dir "$root")"
  fm_load "$file"   # one parse; capture before any nested fm_load clobbers FM_*
  ART_KIND="$FM_artifact"
  ART_TIER="$FM_tier"
  PLAN_KIND="${FM_seam_kind:-implementation}"
  seam_id="$FM_seam_id"
  ART_REQ_HUMAN=0
  if [[ "$ART_KIND" == "master_plan" ]]; then ART_REQ_HUMAN=1
  elif [[ "$ART_TIER" == "3" || "$FM_requires_human_approval" == "true" ]]; then ART_REQ_HUMAN=1; fi
  RELATED_PLAN_REL=""; RELATED_REPORT_REL=""
  if [[ "$ART_KIND" == "seam_plan" && -n "$seam_id" && -n "$dir" ]]; then
    rfile="$(seam_report_file "$dir" "$seam_id")"
    if [[ -n "$rfile" ]] && ! artifact_superseded_rel "$root" "${rfile#"$root"/}"; then RELATED_REPORT_REL="${rfile#"$root"/}"; fi
  fi
  if [[ "$ART_KIND" == "seam_report" && -n "$seam_id" && -n "$dir" ]]; then
    pfile="$(seam_plan_file "$dir" "$seam_id")"
    [[ -n "$pfile" ]] && RELATED_PLAN_REL="${pfile#"$root"/}"
    plan_supports_report "$root" "$RELATED_PLAN_REL" && report_ok=1
  fi
  artifact_lifecycle "$root" "$rel"
  STAGE=""
  case "$ART_KIND" in
    master_plan)
      if ! lc_review_approved_current; then
        if lc_review_changes_current; then STAGE=master_plan_revision; else STAGE=master_plan_review; fi
      elif ! lc_human_approved_current; then
        if lc_human_blocked_current; then STAGE=master_plan_human_blocked
        elif lc_human_changes_current; then STAGE=master_plan_revision
        else STAGE=master_plan_human_review; fi
      else STAGE=master_plan_approved; fi ;;
    seam_plan)
      if [[ "$LC_SUPERSEDED" == 1 ]]; then STAGE=superseded
      elif [[ -n "$RELATED_REPORT_REL" ]]; then STAGE=plan_locked
      elif ! lc_review_approved_current; then
        if lc_review_changes_current; then STAGE=plan_revision; else STAGE=plan_review; fi
      elif [[ "$ART_REQ_HUMAN" == 1 ]] && ! lc_human_approved_current; then
        if lc_human_blocked_current; then STAGE=plan_human_blocked
        elif lc_human_changes_current; then STAGE=plan_revision
        else STAGE=plan_human_review; fi
      elif [[ "$PLAN_KIND" == "plan_only" ]]; then
        if ! lc_impl_verified_current; then STAGE=apply_plan_update
        elif [[ -z "$LC_COMMIT_SHA" ]]; then
          if lc_committing_current; then STAGE=commit_reconcile; else STAGE=commit; fi
        elif [[ "$LC_HANDOFF" != "complete" ]]; then STAGE=handoff
        else STAGE=complete; fi
      else
        if lc_impl_verified_current; then STAGE=report_write
        elif lc_impl_started_current; then STAGE=implementation_resume
        else STAGE=implementation; fi
      fi ;;
    seam_report)
      if [[ "$LC_SUPERSEDED" == 1 ]]; then STAGE=superseded
      elif [[ "$report_ok" != 1 ]]; then STAGE=report_blocked
      elif ! lc_review_approved_current; then
        if lc_review_changes_current; then
          if [[ "$LC_REVIEW_TARGET" == "implementation" ]]; then STAGE=implementation_revision; else STAGE=report_revision; fi
        else STAGE=report_review; fi
      elif [[ "$ART_REQ_HUMAN" == 1 ]] && ! lc_human_approved_current; then
        if lc_human_blocked_current; then STAGE=report_human_blocked
        elif lc_human_changes_current; then
          if [[ "$LC_HUMAN_TARGET" == "implementation" ]]; then STAGE=implementation_revision; else STAGE=report_revision; fi
        else STAGE=report_human_review; fi
      elif [[ -z "$LC_COMMIT_SHA" ]]; then
        if lc_committing_current; then STAGE=commit_reconcile; else STAGE=commit; fi
      elif [[ "$LC_HANDOFF" != "complete" ]]; then STAGE=handoff
      else STAGE=complete; fi ;;
    *) die "unsupported artifact type '$ART_KIND'" ;;
  esac
}

# The single routing function: every legal `seams record` invocation for a
# stage. All read surfaces (`seams state`, rejection messages) and the write
# surface (`seams record` legality) consume this one function, so the agent
# never composes a record command from memory and the surfaces cannot diverge.
# Output lines: record_type|outcome|target|source-hint|use when
legal_records() {
  local stage="$1" kind="$2" rev_rec="" hum_rec=""
  case "$kind" in
    master_plan) rev_rec=master_plan_review hum_rec=master_plan_human ;;
    seam_plan)   rev_rec=plan_review        hum_rec=plan_human ;;
    seam_report) rev_rec=report_review      hum_rec=report_human ;;
  esac
  case "$stage" in
    master_plan_review|master_plan_revision|plan_review|plan_revision)
      printf '%s|approved||agent-session:<reviewer-session-id>|the reviewer approves the artifact as-is\n' "$rev_rec"
      printf '%s|approved_with_notes||agent-session:<reviewer-session-id>|the reviewer approves with non-blocking notes\n' "$rev_rec"
      printf '%s|changes_requested||agent-session:<reviewer-session-id>|the reviewer requires another revision\n' "$rev_rec"
      ;;
    report_review|report_revision|implementation_revision)
      printf '%s|approved||agent-session:<reviewer-session-id>|the report reviewer approves the report as-is\n' "$rev_rec"
      printf '%s|approved_with_notes||agent-session:<reviewer-session-id>|the report reviewer approves with non-blocking notes\n' "$rev_rec"
      printf '%s|changes_requested|implementation|agent-session:<reviewer-session-id>|a code/test/behavior fix is required; reopens implementation\n' "$rev_rec"
      printf '%s|changes_requested|report|agent-session:<reviewer-session-id>|only the report document needs revision\n' "$rev_rec"
      ;;
    master_plan_human_review|master_plan_human_blocked|plan_human_review|plan_human_blocked)
      printf '%s|approved||discuss-session:<completed-session-id>|the completed /discuss session verdict is approved\n' "$hum_rec"
      printf '%s|changes_requested||discuss-session:<completed-session-id>|the completed /discuss session verdict requests changes\n' "$hum_rec"
      printf '%s|failed||monitor:<monitor-id>|the /discuss launch or session failed; never advances the artifact\n' "$hum_rec"
      printf '%s|cancelled||monitor:<monitor-id>|the /discuss launch or session was cancelled; never advances the artifact\n' "$hum_rec"
      ;;
    report_human_review|report_human_blocked)
      printf '%s|approved||discuss-session:<completed-session-id>|the completed /discuss session verdict is approved\n' "$hum_rec"
      printf '%s|changes_requested|implementation|discuss-session:<completed-session-id>|the human requires a code/test/behavior fix; reopens implementation\n' "$hum_rec"
      printf '%s|changes_requested|report|discuss-session:<completed-session-id>|the human requires only report revisions\n' "$hum_rec"
      printf '%s|failed||monitor:<monitor-id>|the /discuss launch or session failed; never advances the artifact\n' "$hum_rec"
      printf '%s|cancelled||monitor:<monitor-id>|the /discuss launch or session was cancelled; never advances the artifact\n' "$hum_rec"
      ;;
    implementation)
      printf 'implementation|started||agent-session:<implementer-session-id>|implementation work on the approved plan is beginning\n'
      ;;
    implementation_resume)
      printf 'implementation|verified||verifier-session:<verifier-session-id>|verification passed for the implemented seam\n'
      ;;
    apply_plan_update)
      printf 'implementation|verified||agent-session:<planner-session-id>|the reviewed plan-only update has been applied and checked\n'
      ;;
    commit)
      printf 'commit|committing||agent-session:<github-session-id>|a seam commit is about to be created (restart-safe intent)\n'
      printf 'commit|committed||commit:<sha>|the seam commit exists; record its SHA\n'
      ;;
    commit_reconcile)
      printf 'commit|committed||commit:<sha>|reconcile the in-progress commit by recording its SHA\n'
      ;;
    handoff)
      printf 'handoff|complete||pr:<pr-url-or-number>|required PR, CI, and automated review are all-clear\n'
      if [[ "$kind" == "seam_report" ]]; then
        printf '%s|changes_requested|implementation|agent-session:<reviewer-session-id>|CI/review feedback requires a code fix; reopens implementation\n' "$rev_rec"
        printf '%s|changes_requested|report|agent-session:<reviewer-session-id>|CI/review feedback requires only report revisions\n' "$rev_rec"
      else
        printf '%s|changes_requested||agent-session:<reviewer-session-id>|CI/review feedback reopens this plan-only seam\n' "$rev_rec"
      fi
      ;;
    complete)
      if [[ "$kind" == "seam_report" ]]; then
        printf '%s|changes_requested|implementation|agent-session:<reviewer-session-id>|a post-handoff finding requires a code fix; reopens the shipped seam\n' "$rev_rec"
        printf '%s|changes_requested|report|agent-session:<reviewer-session-id>|a post-handoff finding requires only report revisions\n' "$rev_rec"
      fi
      ;;
    report_blocked|plan_locked|superseded|master_plan_approved|report_write) ;;
  esac
  # Superseding stays legal for seam artifacts until handoff completes.
  case "$kind" in
    seam_plan|seam_report)
      case "$stage" in
        complete|superseded|plan_locked) ;;
        *) printf 'supersede|superseded||agent-session:<coordinator-session-id>|abandon this artifact (terminal)\n' ;;
      esac ;;
  esac
}

print_legal_records() {
  local rel="$1" stage="$2" kind="$3" any=0 rtype outcome target src use
  while IFS='|' read -r rtype outcome target src use; do
    [[ -n "$rtype" ]] || continue
    any=1
    printf '  seams record %s --outcome %s%s --source %s\n      use when: %s\n' \
      "$rel" "$outcome" "${target:+ --target $target}" "$src" "$use"
  done < <(legal_records "$stage" "$kind")
  [[ "$any" == 1 ]] || printf '  (no records are legal for this artifact right now)\n'
}

record_role_for() {
  local rtype="$1" outcome="$2" kind="$3"
  case "$rtype" in
    master_plan_review) printf 'master-plan-reviewer' ;;
    plan_review) printf 'seam-plan-reviewer' ;;
    report_review) printf 'seam-report-reviewer' ;;
    *_human) printf 'human' ;;
    implementation)
      if [[ "$outcome" == "started" ]]; then printf 'seam-implementer'
      elif [[ "$kind" == "seam_plan" && "$(printf '%s' "$PLAN_KIND")" == "plan_only" ]]; then printf 'master-planner'
      else printf 'seam-verifier'; fi ;;
    commit|handoff) printf 'seam-github' ;;
    supersede) printf 'coordinator' ;;
    *) printf 'unknown' ;;
  esac
}

record_append() {
  local root="$1" rel="$2" rtype="$3" role="$4" outcome="$5" target="$6" source="$7" sha="$8" digest="$9"
  local lf ts issue
  lf="$(records_ledger "$root")"; [[ -n "$lf" ]] || die "no issue configured; run 'seams setup' first"
  mkdir -p "$(dirname "$lf")"
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; issue="$(seams_issue "$root")"
  ISSUE="$issue" ARTIFACT="$rel" DIGEST="$digest" RECORD="$rtype" ROLE="$role" OUTCOME="$outcome" TARGET="$target" SOURCE="$source" SHA="$sha" TS="$ts" \
  yq -n -o json -I0 '{"schema_version":1,"issue":strenv(ISSUE),"artifact":strenv(ARTIFACT),"digest":strenv(DIGEST),"record":strenv(RECORD),"role":strenv(ROLE),"outcome":strenv(OUTCOME),"target":(strenv(TARGET) | select(. != "") // null),"source":strenv(SOURCE),"sha":(strenv(SHA) | select(. != "") // null),"recorded_at":strenv(TS)}' >> "$lf" \
    || die "failed to append record to ledger"
  ledger_invalidate   # the cached LEDGER_TSV is stale the moment we append
}

# seams record <artifact> --outcome <value> --source <structured-evidence>
# The one mutating durable-state command. The CLI infers the record type from
# the artifact and its current ledger stage; it rejects any outcome/source
# combination that is not legal right now and prints the commands that are.
cmd_record() {
  local requested="" outcome="" target="" source=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --outcome) outcome="${2:-}"; shift 2 ;;
      --target)  target="${2:-}"; shift 2 ;;
      --source)  source="${2:-}"; shift 2 ;;
      --agent)   shift 2 ;;   # usage-log tag; accepted everywhere
      -*) die "unknown record option: $1" ;;
      *) [[ -z "$requested" ]] || die "record takes exactly one artifact"; requested="$1"; shift ;;
    esac
  done
  [[ -n "$requested" && -n "$outcome" && -n "$source" ]] || die "usage: seams record <artifact> --outcome <value> [--target implementation|report] --source <structured-evidence>"
  case "$target" in ""|implementation|report) ;; *) die "--target must be implementation|report" ;; esac

  local root dir plan configured_abs file file_dir rel
  root="$(project_root)"; dir="$(artifact_dir "$root")"; plan="$(seams_plan_path "$root")"
  local done_value; done_value="$([[ -f "$root/.seams/seams.toml" ]] && yq -p toml -oy -r '.seams.done // ""' "$root/.seams/seams.toml" 2>/dev/null || true)"
  case "$(printf '%s' "$done_value" | tr '[:upper:]' '[:lower:]')" in 1|true|yes|done) die "session is done; run 'seams set done false' before recording on an artifact" ;; esac
  file="$(canonical_regular_file "$requested")" || die "artifact must be a regular non-symlink file: $requested"
  file_dir="$(dirname "$file")"
  configured_abs=""
  if [[ -n "$plan" ]]; then
    case "$plan" in /*) configured_abs="$plan" ;; *) configured_abs="$root/$plan" ;; esac
    configured_abs="$(canonical_regular_file "$configured_abs" 2>/dev/null || true)"
  fi
  local allowed=0 canonical_dir="" canonical_root
  canonical_root="$(cd "$root" && pwd -P)"
  [[ -n "$configured_abs" && "$configured_abs" == "$canonical_root"/docs/plans/* && "$file" == "$configured_abs" ]] && allowed=1
  if [[ -n "$dir" && -d "$dir" ]]; then
    canonical_dir="$(cd "$dir" && pwd -P)"
    if [[ "$canonical_dir" == "$canonical_root"/.seams/* && "$file_dir" == "$canonical_dir" ]]; then allowed=1; fi
  fi
  [[ "$allowed" == 1 ]] || die "artifact is outside the configured master plan and current artifact folder"
  validate_record_artifact "$file"
  local artifact_kind; artifact_kind="$(fm_get "$file" '.artifact')"
  if [[ "$artifact_kind" == "master_plan" ]]; then
    [[ -n "$configured_abs" && "$file" == "$configured_abs" ]] || die "master_plan must be the configured master plan (run 'seams set plan <path>' first)"
  else
    [[ -n "$canonical_dir" && "$file_dir" == "$canonical_dir" ]] || die "seam artifacts must be in the current artifact folder"
  fi
  rel="${file#"$canonical_root"/}"

  artifact_stage "$root" "$rel"

  # Commit re-records: when a commit is already recorded, resolve the SHA and
  # handle idempotent/conflicting repeats deterministically across restarts.
  local sha="" src_val=""
  resolve_commit_source() {
    [[ "$source" == commit:* ]] || die "committed requires --source commit:<sha>"
    src_val="${source#commit:}"
    [[ "$src_val" =~ ^[0-9a-fA-F]{7,40}$ ]] || die "committed requires --source commit:<7-40 hex sha>"
    sha="$(git -C "$root" rev-parse --verify "$src_val^{commit}" 2>/dev/null || true)"
    [[ -n "$sha" && "$sha" == "$src_val"* ]] || die "commit SHA is not a commit in this repository"
    git -C "$root" merge-base --is-ancestor "$sha" HEAD 2>/dev/null || die "commit SHA is not reachable from HEAD"
  }
  if [[ "$outcome" == "committed" && -n "$LC_COMMIT_SHA" ]]; then
    resolve_commit_source
    [[ "$LC_COMMIT_SHA" == "$sha" ]] && { printf 'already recorded: committed %s for %s\n' "${sha:0:9}" "$rel"; return 0; }
    die "conflicting commit already recorded: ${LC_COMMIT_SHA:0:9}"
  fi

  # Idempotency: re-recording an already-current fact is a restart-safe no-op.
  local noop=0
  case "$outcome" in
    approved|approved_with_notes|changes_requested)
      case "$source" in
        discuss-session:*)
          [[ "$LC_HUMAN" == "$outcome" && "$LC_HUMAN_TARGET" == "$target" ]] && lc_current "$LC_HUMAN" "$LC_HUMAN_DIGEST" && noop=1 ;;
        agent-session:*)
          [[ "$LC_REVIEW" == "$outcome" && "$LC_REVIEW_TARGET" == "$target" ]] && lc_current "$LC_REVIEW" "$LC_REVIEW_DIGEST" && noop=1 ;;
      esac ;;
    started|verified) [[ "$LC_IMPL" == "$outcome" ]] && lc_current "$LC_IMPL" "$LC_IMPL_DIGEST" && noop=1 ;;
    committing) lc_committing_current && noop=1 ;;
    complete) [[ "$LC_HANDOFF" == "complete" ]] && noop=1 ;;
    superseded) [[ "$LC_SUPERSEDED" == 1 ]] && noop=1 ;;
  esac
  if [[ "$noop" == 1 ]]; then printf 'already recorded: %s for %s\n' "$outcome" "$rel"; return 0; fi

  # Legality: the outcome/target pair must be in the routing function's legal
  # set for this artifact at this stage.
  local rtype="" src_hint="" l_rtype l_outcome l_target l_src _l_use
  while IFS='|' read -r l_rtype l_outcome l_target l_src _l_use; do
    [[ -n "$l_rtype" ]] || continue
    [[ "$l_outcome" == "$outcome" && "$l_target" == "$target" ]] || continue
    rtype="$l_rtype"; src_hint="$l_src"; break
  done < <(legal_records "$STAGE" "$ART_KIND")
  if [[ -z "$rtype" ]]; then
    {
      printf '[seams] ERROR: '\''%s'\'' is not a legal record for %s at stage '\''%s'\''.\n' "${outcome}${target:+ --target $target}" "$rel" "$STAGE"
      printf 'The only legal records right now are:\n'
      print_legal_records "$rel" "$STAGE" "$ART_KIND"
    } >&2
    exit 1
  fi

  # Source: structured evidence with the exact prefix this record requires.
  # PR prose, checkboxes, chat sentences, and front-matter fields all fail here.
  local prefix="${src_hint%%:*}" value="${source#*:}"
  [[ "$source" == "$prefix":* ]] || die "outcome '$outcome' at stage '$STAGE' requires --source $src_hint (got '$source')"
  [[ "$value" =~ ^[A-Za-z0-9][A-Za-z0-9._/:@#?=-]{0,199}$ ]] || die "source evidence must be a structured identifier (1-200 chars, no spaces or free text): $source"
  [[ "$outcome" == "committed" ]] && resolve_commit_source

  local role; role="$(record_role_for "$rtype" "$outcome" "$ART_KIND")"
  record_append "$root" "$rel" "$rtype" "$role" "$outcome" "$target" "$source" "$sha" "$LC_CUR_DIGEST"
  artifact_stage "$root" "$rel"
  printf 'recorded %s:%s for %s\nstage: %s\n' "$rtype" "$outcome" "$rel" "$STAGE"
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
- seams state                 phase + durable stage + current seam + locations
- master plan: ${master_plan:-(none yet)}   — find the relevant section
- a seam's meta: seams matter ${afp}<NNNN>-*-plan.md   (or -report.md; read the body only if needed)
- git log --oneline -15  /  git diff --cached
EOF
}

seam_effective_source() {
  local root="$1" dir="$2" id="$3" pf rf
  pf="$(seam_plan_file "$dir" "$id")"; rf="$(seam_report_file "$dir" "$id")"
  # The later artifact wins while active. Superseding only a report falls back
  # to its still-active plan; abandoning the whole seam requires superseding both.
  if [[ -n "$rf" ]] && ! artifact_superseded_rel "$root" "${rf#"$root"/}"; then printf '%s' "$rf"; return; fi
  if [[ -n "$pf" ]] && ! artifact_superseded_rel "$root" "${pf#"$root"/}"; then printf '%s' "$pf"; return; fi
}

seam_is_complete() {
  local root="$1" dir="$2" id="$3" src rel artifact
  src="$(seam_effective_source "$root" "$dir" "$id")"; [[ -z "$src" ]] && return 0
  rel="${src#"$root"/}"
  fm_load "$src"
  artifact="$FM_artifact"
  case "$artifact" in
    seam_report) ;;
    seam_plan) [[ "$FM_seam_kind" == "plan_only" ]] || return 1 ;;
    *) return 1 ;;
  esac
  artifact_lifecycle "$root" "$rel"
  [[ -n "$LC_COMMIT_SHA" && "$LC_HANDOFF" == "complete" ]]
}

latest_incomplete_seam_id() {
  local root="$1" dir="$2" f base id last="" seen=" "
  for f in "$dir"/[0-9]*-*.md; do
    [[ -e "$f" ]] || continue
    base="$(basename "$f")"; id="${base%%-*}"
    [[ "$seen" == *" $id "* ]] && continue
    seen+="$id "
    seam_is_complete "$root" "$dir" "$id" && continue
    [[ -z "$last" || "$id" > "$last" ]] && last="$id"
  done
  printf '%s' "$last"
}

run_state() {
  local expect=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --expect) expect="${2:-}"; [[ -n "$expect" ]] || die "--expect requires a stage name"; shift 2 ;;
      --agent) shift 2 ;;
      *) die "unknown state option: $1" ;;
    esac
  done
  local root cf="" issue="" plan="" plan_abs="" branch_prefix="" done_value="" done_truthy=0
  local phase="seams_in_progress" stage="fresh_seam" next_action="Carve the next narrow seam from the approved master plan." dir
  local focus_rel="" focus_kind=""
  root="$(project_root)"; cd "$root"
  cf="$root/.seams/seams.toml"; [[ -f "$cf" ]] || cf=""
  if [[ -n "$cf" ]]; then
    load_toml "$root" || true
    issue="$TOML_ISSUE"; plan="$TOML_PLAN"; branch_prefix="$TOML_PREFIX"; done_value="$TOML_DONE"
  fi
  case "$(printf '%s' "$done_value" | tr '[:upper:]' '[:lower:]')" in 1|true|yes|done) done_truthy=1 ;; esac
  dir=""; [[ -n "$issue" ]] && dir="$root/.seams/$issue"

  if [[ -z "$cf" || -z "$issue" ]]; then
    phase="bootstrap_incomplete"; stage="setup"; next_action="Run 'seams setup' to create .seams/seams.toml."
  elif [[ "$done_truthy" -eq 1 ]]; then
    phase="finished"; stage="finished"; next_action="done=true; the session is complete."
  elif [[ -z "$plan" ]]; then
    local candidate="" candidate_count=0 f
    for f in "$root"/docs/plans/*.md; do
      [[ -f "$f" && ! -L "$f" ]] || continue
      front_matter_is_closed "$f" || continue
      fm_load "$f"
      [[ "$FM_artifact" == "master_plan" ]] || continue
      [[ "$FM_issue" == "$issue" ]] || continue
      candidate="$f"; candidate_count=$((candidate_count + 1))
    done
    phase="needs_master_plan"
    if [[ "$candidate_count" -eq 1 ]]; then
      plan="${candidate#"$root"/}"; stage="master_plan_unrecorded"
      next_action="Record the existing master-plan draft with 'seams set plan $plan'; do not recreate or re-review it yet."
    elif [[ "$candidate_count" -gt 1 ]]; then
      stage="master_plan_selection"; next_action="Choose the intended existing master-plan draft and record it with 'seams set plan <path>'; do not create another."
    else
      stage="master_plan"; next_action="Write the master plan, then record it with 'seams set plan <path>'."
    fi
  else
    case "$plan" in /*) plan_abs="$plan" ;; *) plan_abs="$root/$plan" ;; esac
    fm_load "$plan_abs"
    if [[ ! -f "$plan_abs" ]]; then
      phase="needs_master_plan"; stage="master_plan"; next_action="Create the configured master plan at $plan."
    elif ! front_matter_is_closed "$plan_abs" || [[ "$FM_artifact" != "master_plan" ]]; then
      phase="needs_master_plan"; stage="master_plan_invalid"; next_action="Repair the configured master plan's closed YAML front matter and artifact type (artifact: master_plan)."
    else
      artifact_stage "$root" "${plan_abs#"$root"/}"
      case "$STAGE" in
        master_plan_review)
          phase="needs_master_plan"; stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          next_action="Launch the master-plan reviewer for $plan; the reviewer records its own verdict as its final act." ;;
        master_plan_revision)
          phase="needs_master_plan"; stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          next_action="Revise the master plan per the recorded findings; editing the file automatically reopens review." ;;
        master_plan_human_review)
          phase="needs_master_plan"; stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          next_action="Open /discuss for $plan, then record the completed session verdict." ;;
        master_plan_human_blocked)
          phase="needs_master_plan"; stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          next_action="The last /discuss attempt failed or was cancelled. Diagnose once, retry at most once, then stop and ask the user; only a completed /discuss verdict advances this gate." ;;
        master_plan_approved) ;;
      esac
    fi
  fi

  local cur="" cur_plan="" cur_report="" active_plan="" active_report="" tier="" title="" status="" src="" inprog=0 nocur="n/a (no seams yet)" commit_disp=""
  if [[ "$phase" == "seams_in_progress" && -n "$dir" && -d "$dir" ]]; then
    cur="$(latest_incomplete_seam_id "$root" "$dir")"
    if [[ -n "$cur" ]]; then
      cur_plan="$(seam_plan_file "$dir" "$cur")"; cur_report="$(seam_report_file "$dir" "$cur")"
      [[ -n "$cur_plan" ]] && ! artifact_superseded_rel "$root" "${cur_plan#"$root"/}" && active_plan="$cur_plan"
      [[ -n "$cur_report" ]] && ! artifact_superseded_rel "$root" "${cur_report#"$root"/}" && active_report="$cur_report"
      src="${active_report:-$active_plan}"; inprog=1
      fm_load "$src"; title="$FM_title"; tier="$FM_tier"
      focus_rel="${src#"$root"/}"
      artifact_stage "$root" "$focus_rel"
      stage="$STAGE"; status="$STAGE"; focus_kind="$ART_KIND"
      [[ -n "$LC_COMMIT_SHA" ]] && commit_disp="${LC_COMMIT_SHA:0:9}"
      case "$STAGE" in
        plan_review) next_action="Launch the seam-plan reviewer for $focus_rel; the reviewer records its own verdict as its final act." ;;
        plan_revision) next_action="Resume the seam planner with the recorded findings; editing the plan file automatically reopens review." ;;
        plan_human_review) next_action="Open /discuss for the Tier 3 seam plan, then record the completed session verdict." ;;
        plan_human_blocked) next_action="The last /discuss attempt failed or was cancelled. Diagnose once, retry at most once, then stop and ask the user; only a completed /discuss verdict advances this gate." ;;
        implementation) next_action="Launch the seam implementer for the approved plan; it records started as its first act." ;;
        implementation_resume) next_action="Resume implementation, then run the seam verifier; the verifier records verified when checks pass." ;;
        apply_plan_update) next_action="Apply the reviewed plan-only update to the master plan, then record verified." ;;
        report_write) next_action="Write the seam report for the verified implementation." ;;
        report_blocked) next_action="Repair or complete the matching approved, verified seam plan before this report can advance." ;;
        report_review) next_action="Launch the seam-report reviewer for $focus_rel; the reviewer records its own verdict (changes always carry --target)." ;;
        report_revision) next_action="Revise the seam report per the recorded findings; editing the report automatically reopens review." ;;
        implementation_revision) next_action="Route the recorded findings to the implementer; re-verify, update the report, and re-run report review." ;;
        report_human_review) next_action="Open /discuss for the Tier 3 seam report, then record the completed session verdict." ;;
        report_human_blocked) next_action="The last /discuss attempt failed or was cancelled. Diagnose once, retry at most once, then stop and ask the user; only a completed /discuss verdict advances this gate." ;;
        commit) next_action="Record commit intent, create the seam commit, then record its SHA." ;;
        commit_reconcile) next_action="Inspect HEAD and the index to recover the in-progress commit, then record its SHA." ;;
        handoff) next_action="Complete the PR/CI/automated-review handoff, then record complete." ;;
        *) next_action="Follow the legal records below for $focus_rel." ;;
      esac
    else
      local last; last="$(latest_seam_id "$dir")"
      [[ -n "$last" ]] && nocur="none in progress — last seam $last is shipped or superseded; next is a fresh seam"
    fi
  fi

  if [[ -n "$expect" ]]; then
    [[ "$stage" == "$expect" ]] || die "expected stage '$expect' but the durable stage is '$stage'"
    printf 'stage: %s\n' "$stage"
    return 0
  fi

  cat <<EOF
# SEAMS State

## State
phase:        $phase
stage:        $stage
next_action:  $next_action
EOF
  if [[ "$inprog" == 1 ]]; then
    local pl="(none yet)" rp="(none yet)"
    [[ -n "$active_plan" ]] && pl="${active_plan#$root/}"
    [[ -n "$active_report" ]] && rp="${active_report#$root/}"
    printf 'current_seam: %s\n' "$cur"
    printf '  %-8s %s\n' 'title:' "${title:-(untitled)}"
    printf '  %-8s %s\n' 'tier:' "${tier:-?}"
    printf '  %-8s %s\n' 'status:' "${status:-?}"
    [[ -n "$commit_disp" ]] && printf '  %-8s %s\n' 'commit:' "$commit_disp"
    printf '  %-8s %s\n' 'plan:' "$pl"
    printf '  %-8s %s\n' 'report:' "$rp"
  else
    printf 'current_seam: %s\n' "$nocur"
  fi
  if [[ -n "$focus_rel" && -n "$focus_kind" ]]; then
    printf '\n## Legal Records (the only mutations allowed right now)\n'
    print_legal_records "$focus_rel" "$stage" "$focus_kind"
  fi
  local af="(none)"; [[ -n "$dir" ]] && af="${dir#$root/}/"
  cat <<EOF

## Locations
artifact_folder:  $af
master_plan:      ${plan:-none}
checkout:         $root
branch:           $(git branch --show-current 2>/dev/null || true)
branch_prefix:    ${branch_prefix:-none}
EOF
}

# seams progress — cross-seam rollup (shipped / in flight / where to look)
cmd_progress() {
  local root dir issue plan; root="$(project_root)"; cd "$root"
  load_toml "$root" || true
  issue="$TOML_ISSUE"; plan="$TOML_PLAN"
  dir=""; [[ -n "$issue" ]] && dir="$root/.seams/$issue"
  [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
  load_ledger "$root"; digest_preload "$dir"   # batch: one yq + one shasum for the whole dir
  local -a ids=(); local f base id
  for f in "$dir"/[0-9]*-*.md; do [[ -e "$f" ]] || continue; base="$(basename "$f")"; ids+=("${base%%-*}"); done
  [[ "${#ids[@]}" -gt 0 ]] && IFS=$'\n' read -r -d '' -a ids < <(printf '%s\n' "${ids[@]}" | sort -u && printf '\0')
  local max_shipped="" src
  for id in ${ids[@]+"${ids[@]}"}; do
    src="$(seam_effective_source "$root" "$dir" "$id")"; [[ -n "$src" ]] || continue
    if seam_is_complete "$root" "$dir" "$id"; then [[ -z "$max_shipped" || "$id" > "$max_shipped" ]] && max_shipped="$id"; fi
  done
  local shipped="" inflight="" anomalies="" superseded="" next_seam="" n_ship=0 n_fly=0 n_anom=0 n_super=0
  local pf rf commit tier title ch stg ns plrel rprel
  for id in ${ids[@]+"${ids[@]}"}; do
    pf="$(seam_plan_file "$dir" "$id")"; rf="$(seam_report_file "$dir" "$id")"; src="$(seam_effective_source "$root" "$dir" "$id")"
    if [[ -z "$src" ]]; then superseded+="$(printf '%s  superseded' "$id")"$'\n'; n_super=$((n_super+1)); continue; fi
    fm_load "$src"   # one parse; capture before artifact_stage re-parses
    title="$FM_title"; tier="$FM_tier"; ch="${FM_checklist_ids%%$'\n'*}"
    ns="$FM_next_seam"
    [[ -n "$ns" && "$ns" != "null" ]] && next_seam="$ns"
    # Lifecycle facts come from the records ledger, never from front matter.
    artifact_stage "$root" "${src#"$root"/}"
    commit=""; [[ -n "$LC_COMMIT_SHA" ]] && commit="${LC_COMMIT_SHA:0:9}"
    plrel="(none)"; [[ -n "$pf" ]] && plrel="${pf#$root/}"
    rprel="(none)"; [[ -n "$rf" ]] && rprel="${rf#$root/}"
    if seam_is_complete "$root" "$dir" "$id"; then
      shipped+="$(printf '%-6s %-9s %-5s %-11s %s' "$id" "${ch:--}" "${tier:-?}" "$commit" "$title")"$'\n'; n_ship=$((n_ship+1))
    elif [[ -n "$max_shipped" && "$id" < "$max_shipped" ]]; then
      anomalies+="$(printf '%s  %s  \"%s\"\n      incomplete while a later seam is shipped — reconcile review, commit, or handoff state.\n      plan:    %s\n      report:  %s' "$id" "${ch:--}" "$title" "$plrel" "$rprel")"$'\n'; n_anom=$((n_anom+1))
    else
      stg="$STAGE"; [[ -n "$commit" && "$LC_HANDOFF" != "complete" ]] && stg="committed (handoff pending)"
      inflight+="$(printf '%s  %s  \"%s\"\n      tier:    %s\n      status:  %s\n      plan:    %s\n      report:  %s' "$id" "${ch:--}" "$title" "${tier:-?}" "$stg" "$plrel" "$rprel")"$'\n'; n_fly=$((n_fly+1))
    fi
  done
  [[ -n "$shipped" ]] || shipped=$'(none yet)\n'; [[ -n "$inflight" ]] || inflight=$'(none)\n'
  printf '# SEAMS Progress  —  %s\n\n' "${issue:-?}"
  printf '## Shipped (%s committed)\n' "$n_ship"
  printf '%-6s %-9s %-5s %-11s %s\n' 'seam' 'item' 'tier' 'commit' 'title'; printf '%s\n' "$shipped"
  printf '## In flight (%s)\n%s\n' "$n_fly" "$inflight"
  [[ "$n_anom" -gt 0 ]] && printf '## ⚠ Anomalies (%s)\n%s\n' "$n_anom" "$anomalies"
  [[ "$n_super" -gt 0 ]] && printf '## Superseded (%s)\n%s\n' "$n_super" "$superseded"
  printf '## Next\n%s\n\n' "${next_seam:-(no next_seam recorded — carve from the master plan)}"
  cat <<EOF
## Where to look
master_plan:      ${plan:-none}
artifact_folder:  ${dir#$root/}/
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
  local src; src="$(seam_effective_source "$root" "$dir" "$seam")"; src="${src:-${rf:-$pf}}"
  local title tier status ch depends commit review verif nextseam handoff disposition plrel rprel cflist
  fm_load "${pf:-$src}"; depends="${FM_depends_on//$'\n'/, }"
  fm_load "$src"   # capture before artifact_stage re-parses other files
  title="$FM_title"; tier="$FM_tier"; ch="${FM_checklist_ids//$'\n'/, }"
  verif="$FM_verification_summary"; nextseam="$FM_next_seam"; cflist="$FM_changed_files"
  # Lifecycle facts come from the records ledger, never from front matter.
  artifact_stage "$root" "${src#"$root"/}"
  status="$STAGE"; review="$LC_REVIEW"; handoff="$LC_HANDOFF"
  commit=""; [[ -n "$LC_COMMIT_SHA" ]] && commit="${LC_COMMIT_SHA:0:9}"
  if artifact_superseded_rel "$root" "${src#"$root"/}"; then disposition="superseded"; elif seam_is_complete "$root" "$dir" "$seam"; then disposition="shipped"; else disposition="in_flight"; fi
  printf '# Seam %s — %s\n\n## Meta\n' "$seam" "${issue:-?}"
  printf '%-13s %s\n' 'title:'     "${title:-(none)}"
  printf '%-13s %s\n' 'checklist:' "${ch:-(none)}"
  printf '%-13s %s\n' 'tier:'      "${tier:-?}"
  printf '%-13s %s\n' 'status:'    "${status:-?}"
  printf '%-13s %s\n' 'disposition:' "$disposition"
  [[ -n "$depends"  && "$depends"  != "null" ]] && printf '%-13s %s\n' 'depends_on:'   "$depends"
  [[ -n "$review"   && "$review"   != "null" ]] && printf '%-13s %s\n' 'review:'       "$review"
  [[ -n "$commit"   && "$commit"   != "null" ]] && printf '%-13s %s\n' 'commit:'       "$commit"
  [[ -n "$handoff"  && "$handoff"  != "null" ]] && printf '%-13s %s\n' 'handoff:'      "$handoff"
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
    local diff_src; diff_src="${rf:-$pf}"
    commit="$(artifact_commit_sha "$root" "${diff_src#"$root"/}")"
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

all_non_superseded_seams_complete() {
  local root="$1" dir f base id seen=" "
  dir="$(artifact_dir "$root")"; [[ -z "$dir" || ! -d "$dir" ]] && return 0
  for f in "$dir"/[0-9]*-*.md; do
    [[ -e "$f" ]] || continue
    base="$(basename "$f")"; id="${base%%-*}"
    [[ "$seen" == *" $id "* ]] && continue
    seen+="$id "
    seam_is_complete "$root" "$dir" "$id" || return 1
  done
  return 0
}

# seams set <key> <value> — mutate seams.toml via a validated facade so agents never
# touch toml structure. Keys: plan|done|issue|branch_prefix.
cmd_set() {
  local key="${1:-}" val="${2:-}"
  [[ -n "$key" ]] || die "usage: seams set <key> <value>   (key: plan|done|issue|branch_prefix)"
  local root cf; root="$(project_root)"; cf="$root/.seams/seams.toml"
  [[ -f "$cf" ]] || die "no .seams/seams.toml (run 'seams setup' first)"
  case "$key" in
    plan)
      [[ -n "$val" ]] || die "usage: seams set plan <path>"
      local abs canonical_root canonical_plan
      case "$val" in /*) abs="$val" ;; *) abs="$root/$val" ;; esac
      canonical_root="$(cd "$root" && pwd -P)"
      canonical_plan="$(canonical_regular_file "$abs")" || die "plan must be a regular non-symlink file: $val"
      [[ "$canonical_plan" == "$canonical_root"/docs/plans/* ]] || die "plan must be inside docs/plans/"
      val="${canonical_plan#"$canonical_root"/}"
      val="$val" yq -p toml -o toml -i '.seams.plan = strenv(val)' "$cf"; log "plan = $val" ;;
    done)
      local b
      case "$(printf '%s' "${val:-true}" | tr '[:upper:]' '[:lower:]')" in
        true|1|yes|done) b=true ;;
        false|0|no) b=false ;;
        *) die "done must be true/false (got: $val)" ;;
      esac
      if [[ "$b" == "true" ]] && ! all_non_superseded_seams_complete "$root"; then
        die "cannot set done=true while a non-superseded seam is incomplete"
      fi
      yq -p toml -o toml -i ".seams.done = $b" "$cf"; log "done = $b" ;;
    issue)
      [[ -n "$val" ]] || die "usage: seams set issue <value>"
      [[ "$val" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "$val" != "." && "$val" != ".." ]] || die "issue must be one safe path component"
      val="$val" yq -p toml -o toml -i '.seams.issue = strenv(val)' "$cf"; log "issue = $val" ;;
    branch_prefix)
      [[ -n "$val" ]] || die "usage: seams set branch_prefix <value>"
      val="$val" yq -p toml -o toml -i '.seams.branch_prefix = strenv(val)' "$cf"; log "branch_prefix = $val" ;;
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
  src="$(seam_effective_source "$root" "$dir" "$seam")"; src="${src:-${rf:-$pf}}"
  local title tier ch status commit verif nextseam stat
  fm_load "$src"   # capture before artifact_stage re-parses other files
  title="$FM_title"; tier="$FM_tier"; ch="${FM_checklist_ids//$'\n'/,}"
  verif="$FM_verification_summary"; nextseam="$FM_next_seam"
  # Lifecycle facts come from the records ledger, never from front matter.
  artifact_stage "$root" "${src#"$root"/}"
  status="$STAGE"; commit="$LC_COMMIT_SHA"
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
  state|progress|info|diff|matter|record|summary|set|get|ask|render|-h|--help|help|-V|--version|version) ;;
  *) banner ;;
esac
case "$cmd" in
  -h|--help) usage ;;
  help) shift; case "${1:-}" in --full|full) usage_full ;; *) usage ;; esac ;;
  -V|--version|version) version ;;
  setup) shift; setup "$@" ;;
  run) shift; run "$@" ;;
  build) shift; cmd_build "$@" ;;
  render) shift; cmd_render "$@" ;;
  matter) shift; cmd_matter "$@" ;;
  record) shift; cmd_record "$@" ;;
  progress) shift; cmd_progress "$@" ;;
  info) shift; cmd_info "$@" ;;
  diff) shift; cmd_diff "$@" ;;
  summary) shift; cmd_summary "$@" ;;
  set) shift; cmd_set "$@" ;;
  get) shift; cmd_get "$@" ;;
  ask) shift; cmd_ask "$@" ;;
  state) shift; run_state "$@" ;;
  status) shift; run_status "$@" ;;
  cleanup) shift; run_cleanup "$@" ;;
  "") run ;;
  *) usage >&2; die "unknown command: $cmd" ;;
esac
