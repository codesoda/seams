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
# fork adds persist_session so subagent transcripts persist to ~/.pi/sessions).
# Override with SEAMS_PISUBAGENTS_SOURCE (any `pi install` source spec).
PISUBAGENTS_SOURCE="${SEAMS_PISUBAGENTS_SOURCE:-git:github.com/codesoda/pi-subagents@v0.10.4-persist-session}"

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

# json_escape <var> <value> — set <var> to <value> escaped for use inside a
# JSON double-quoted string (backslash, quote, and common control chars).
json_escape() {
  local s="$2"
  s="${s//\\/\\\\}"; s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"; s="${s//$'\r'/\\r}"; s="${s//$'\t'/\\t}"
  printf -v "$1" '%s' "$s"
}

# UTC ISO-8601 timestamp into $UTC_NOW with minimal forking: bash >= 4.2
# formats in-process via printf %()T; older bash (macOS ships 3.2) forks date.
UTC_NOW=""
utc_now() {
  if (( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 2) )); then
    TZ=UTC printf -v UTC_NOW '%(%Y-%m-%dT%H:%M:%SZ)T' -1
  else
    UTC_NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  fi
}

# Log a top-level `seams` invocation to ./.seams/commands.jsonl (beside ask.jsonl),
# so we can reflect on how the commands are actually driven. Nested/internal calls
# pass a leading --no-log and are skipped. Never fatal. JSON is built with bash
# printf (no yq/date forks): every seams call pays this line.
log_invocation() {
  local cmd="${1:-run}"
  case "$cmd" in -h|--help|help|--version|version) return 0 ;; esac
  shift 2>/dev/null || true
  local root; root="$(project_root 2>/dev/null)" || return 0
  [[ -d "$root/.seams" ]] || return 0
  local logfile="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}" branch
  local e_agent e_cmd e_args e_cwd e_branch
  utc_now
  branch="$(git -C "$root" branch --show-current 2>/dev/null || true)"
  json_escape e_agent "${AGENT:-}"; json_escape e_cmd "$cmd"; json_escape e_args "$*"
  json_escape e_cwd "$root"; json_escape e_branch "$branch"
  printf '{"ts":"%s","agent":"%s","cmd":"%s","args":"%s","cwd":"%s","branch":"%s"}\n' \
    "$UTC_NOW" "$e_agent" "$e_cmd" "$e_args" "$e_cwd" "$e_branch" \
    >> "$logfile" 2>/dev/null || true
}

# Lean command index (default help). Full prose: `seams help --full`.
usage() {
  cat <<'USAGE'
seams <command> — SEAMS CLI (no command = run)
  run       start/resume the SEAMS session
  setup     one-time repo setup [--config <dir>] [--no-worktree]
  build     bake .pi/agents from prompts + config [--force]
  render    expand a template's {{@includes}} to stdout
  matter    print artifact front matter [--fields a,b] [--all] [--json]
  progress  rollup: shipped / in flight / anomalies / next
  brief     compact orientation block for subagent briefings
  info      one seam: meta, files, diffstat
  diff      full diff for a seam id or git ref
  summary   one-line seam summary for handoffs
  set       write a seams.toml key (plan|done|issue|branch_prefix)
  get       read a seams.toml key
  ask       log a context request; prints where to look
  state     state packet: phase + current seam + locations
  status    basic setup/session status
  cleanup   remove session scaffolding [--force] [--dry-run]
Flags: --agent <type>  --no-log  --version
Full: seams help --full   Per-command: seams <cmd> --help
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
  seams progress        Cross-seam rollup: shipped / in flight / anomalies / next
  seams brief           Compact orientation block for subagent briefings
  seams info <seam_id>  One seam: plan+report meta, file links, diffstat
  seams diff <id|sha>   Full diff for a seam (via its commit) or a git ref
  seams summary <id>    One-line factual summary of a seam (for handoffs)
  seams set <key> <val> Set a seams.toml field (plan|done|issue|branch_prefix)
  seams get <key>       Read a seams.toml field
  seams ask "<q>"       Log a context request; point to where to look (no lookup)
  seams state           Print the SEAMS state packet (phase + identifying config)
  seams status          Show basic SEAMS setup/session status
  seams cleanup         Remove finished session scaffolding (--force to override)
  seams --help          Show the lean command index (this text: seams help --full)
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

# ── Batched front-matter parser (hot path) ─────────────────────────────────
# fm_load parses a file's front matter ONCE in pure bash (zero forks, vs one yq
# per field via fm_get) and fills the fixed FM_* globals below. It handles the
# flat `key: value` scalars SEAMS artifacts use (one layer of surrounding
# quotes stripped) plus the simple arrays — inline `key: [a, b]` and indented
# `- item` blocks — joined with newlines. Anything fancier: use fm_get.
FM_title="" FM_tier="" FM_status="" FM_commit="" FM_next_seam=""
FM_review_verdict="" FM_verification_summary=""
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
  FM_title="" FM_tier="" FM_status="" FM_commit="" FM_next_seam=""
  FM_review_verdict="" FM_verification_summary=""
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
      title|tier|status|commit|next_seam|review_verdict|verification_summary)
        _fmv="$val"; _fm_unquote
        printf -v "FM_$key" '%s' "$_fmv"
        ;;
    esac
  done < "$file"
  return 0
}

# ── Single-read seams.toml loader ───────────────────────────────────────────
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

# Phase decision shared by `seams state` and `seams brief`. Reads TOML_*
# (call load_toml first) and sets PHASE / NEXT_ACTION.
PHASE="" NEXT_ACTION=""
compute_phase() {
  local root="$1" done_truthy=0
  case "$(printf '%s' "$TOML_DONE" | tr '[:upper:]' '[:lower:]')" in 1|true|yes|done) done_truthy=1 ;; esac
  PHASE="seams_in_progress"; NEXT_ACTION="Carve the next narrow seam from the plan."
  if [[ ! -f "$root/.seams/seams.toml" || -z "$TOML_ISSUE" ]]; then
    PHASE="bootstrap_incomplete"; NEXT_ACTION="Run 'seams setup' to create .seams/seams.toml."
  elif [[ "$done_truthy" -eq 1 ]]; then
    PHASE="finished"; NEXT_ACTION="done=true; all checklist items committed. Nothing to do."
  elif [[ -z "$TOML_PLAN" || ! -f "$root/$TOML_PLAN" ]]; then
    PHASE="needs_master_plan"; NEXT_ACTION="Run the master-plan phase, then record the plan in seams.toml."
  fi
}

# One pass over the artifact dir: a single front-matter parse per seam fills
# the parallel SCAN_* arrays (ascending seam id). Shared by progress + brief.
SCAN_MAX_COMMITTED=""
scan_seams() {
  local dir="$1" f base id pf rf ch c ns
  SCAN_IDS=(); SCAN_TITLES=(); SCAN_TIERS=(); SCAN_STATUSES=(); SCAN_CHS=()
  SCAN_COMMITS=(); SCAN_NEXTS=(); SCAN_PFS=(); SCAN_RFS=(); SCAN_MAX_COMMITTED=""
  local -a ids=()
  for f in "$dir"/[0-9]*-*-plan.md "$dir"/[0-9]*-*-report.md; do
    [[ -e "$f" ]] || continue
    base="$(basename "$f")"; ids+=("${base%%-*}")
  done
  [[ "${#ids[@]}" -gt 0 ]] || return 0
  IFS=$'\n' read -r -d '' -a ids < <(printf '%s\n' "${ids[@]}" | sort -u && printf '\0')
  for id in ${ids[@]+"${ids[@]}"}; do
    pf="$(seam_plan_file "$dir" "$id")"; rf="$(seam_report_file "$dir" "$id")"
    fm_load "${rf:-$pf}"
    ch="${FM_checklist_ids%%$'\n'*}"
    c=""; ns=""
    if [[ -n "$rf" ]]; then
      c="$FM_commit"; ns="$FM_next_seam"
      if [[ -n "$c" && "$c" != "null" ]]; then
        [[ -z "$SCAN_MAX_COMMITTED" || "$id" > "$SCAN_MAX_COMMITTED" ]] && SCAN_MAX_COMMITTED="$id"
      fi
    fi
    SCAN_IDS+=("$id"); SCAN_PFS+=("$pf"); SCAN_RFS+=("$rf")
    SCAN_TITLES+=("$FM_title"); SCAN_TIERS+=("$FM_tier"); SCAN_STATUSES+=("$FM_status"); SCAN_CHS+=("$ch")
    SCAN_COMMITS+=("$c"); SCAN_NEXTS+=("$ns")
  done
  return 0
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
  local root issue="" plan="" branch_prefix="" phase next_action dir=""
  root="$(project_root)"; cd "$root"
  load_toml "$root" || true
  issue="$TOML_ISSUE"; plan="$TOML_PLAN"; branch_prefix="$TOML_PREFIX"
  compute_phase "$root"
  phase="$PHASE"; next_action="$NEXT_ACTION"
  [[ -n "$issue" ]] && dir="$root/.seams/$issue"
  local cur="" cur_plan="" cur_report="" tier="" title="" status="" statusline="" inprog=0 nocur="n/a (no seams yet)"
  if [[ -n "$dir" && -d "$dir" ]]; then
    cur="$(latest_seam_id "$dir")"
    if [[ -n "$cur" ]]; then
      cur_plan="$(seam_plan_file "$dir" "$cur")"; cur_report="$(seam_report_file "$dir" "$cur")"
      fm_load "${cur_report:-$cur_plan}"
      title="$FM_title"; tier="$FM_tier"; status="$FM_status"
      if [[ -n "$cur_report" && -n "$FM_commit" && "$FM_commit" != "null" ]]; then
        nocur="none in progress — last committed $cur; next is a fresh seam (no plan yet)"
      else
        inprog=1
        if [[ -n "$cur_report" ]]; then statusline="${status:-reported} (not committed)"; else statusline="${status:-planned}"; fi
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
EOF
}

# seams progress — cross-seam rollup (shipped / in flight / where to look)
cmd_progress() {
  local root dir="" issue plan; root="$(project_root)"; cd "$root"
  load_toml "$root" || true
  issue="$TOML_ISSUE"; plan="$TOML_PLAN"
  [[ -n "$issue" ]] && dir="$root/.seams/$issue"
  [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
  scan_seams "$dir"
  local i id rf pf commit shipped="" inflight="" anomalies="" next_seam="" n_ship=0 n_fly=0 n_anom=0 tier title ch status stg plrel rprel
  for (( i=0; i<${#SCAN_IDS[@]}; i++ )); do
    id="${SCAN_IDS[$i]}"; pf="${SCAN_PFS[$i]}"; rf="${SCAN_RFS[$i]}"
    title="${SCAN_TITLES[$i]}"; tier="${SCAN_TIERS[$i]}"; status="${SCAN_STATUSES[$i]}"
    ch="${SCAN_CHS[$i]}"; commit="${SCAN_COMMITS[$i]}"
    [[ -n "${SCAN_NEXTS[$i]}" && "${SCAN_NEXTS[$i]}" != "null" ]] && next_seam="${SCAN_NEXTS[$i]}"   # keep the highest seam's next_seam (loop ascends)
    plrel="(none)"; [[ -n "$pf" ]] && plrel="${pf#$root/}"
    rprel="(none)"; [[ -n "$rf" ]] && rprel="${rf#$root/}"
    if [[ -n "$commit" && "$commit" != "null" ]]; then
      shipped+="$(printf '%-6s %-9s %-5s %-11s %s' "$id" "${ch:--}" "${tier:-?}" "$commit" "$title")"$'\n'; n_ship=$((n_ship+1))
    elif [[ -n "$SCAN_MAX_COMMITTED" && "$id" < "$SCAN_MAX_COMMITTED" ]]; then
      anomalies+="$(printf '%s  %s  \"%s\"\n      reported but never committed while later seams are committed (stranded)\n      plan:    %s\n      report:  %s' "$id" "${ch:--}" "$title" "$plrel" "$rprel")"$'\n'; n_anom=$((n_anom+1))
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
EOF
}

# seams brief — compact, byte-stable orientation block the coordinator pastes
# into subagent briefings. Flat key: value lines, relative paths only (output
# is identical across checkouts of the same repo state), no hints, no markdown.
cmd_brief() {
  [[ "$#" -eq 0 ]] || die "usage: seams brief"
  local root dir="" branch
  root="$(project_root)"; cd "$root"
  load_toml "$root" || true
  compute_phase "$root"
  [[ -n "$TOML_ISSUE" ]] && dir="$root/.seams/$TOML_ISSUE"
  local n_ship=0 n_fly=0 n_anom=0 anomaly_lines="" i id ch commit
  local seam="(none)" title="(none)" tier="(none)" status="(none)"
  if [[ -n "$dir" && -d "$dir" ]]; then
    scan_seams "$dir"
    for (( i=0; i<${#SCAN_IDS[@]}; i++ )); do
      id="${SCAN_IDS[$i]}"; ch="${SCAN_CHS[$i]}"; commit="${SCAN_COMMITS[$i]}"
      if [[ -n "$commit" && "$commit" != "null" ]]; then
        n_ship=$((n_ship+1))
      elif [[ -n "$SCAN_MAX_COMMITTED" && "$id" < "$SCAN_MAX_COMMITTED" ]]; then
        n_anom=$((n_anom+1))
        anomaly_lines+="anomaly: $id ${ch:--} \"${SCAN_TITLES[$i]}\" reported-but-not-committed (stranded)"$'\n'
      else
        n_fly=$((n_fly+1))
      fi
    done
    local cur cur_plan cur_report
    cur="$(latest_seam_id "$dir")"
    if [[ -n "$cur" ]]; then
      cur_plan="$(seam_plan_file "$dir" "$cur")"; cur_report="$(seam_report_file "$dir" "$cur")"
      fm_load "${cur_report:-$cur_plan}"
      if ! [[ -n "$cur_report" && -n "$FM_commit" && "$FM_commit" != "null" ]]; then
        seam="$cur"; title="${FM_title:-(untitled)}"; tier="${FM_tier:-?}"
        if [[ -n "$cur_report" ]]; then status="${FM_status:-reported} (not committed)"; else status="${FM_status:-planned}"; fi
      fi
    fi
  fi
  local af="(none)"; [[ -n "$dir" ]] && af="${dir#$root/}/"
  branch="$(git -C "$root" branch --show-current 2>/dev/null || true)"
  printf 'phase: %s\n' "$PHASE"
  printf 'next_action: %s\n' "$NEXT_ACTION"
  printf 'issue: %s\n' "${TOML_ISSUE:-(none)}"
  printf 'seam: %s\n' "$seam"
  printf 'title: %s\n' "$title"
  printf 'tier: %s\n' "$tier"
  printf 'status: %s\n' "$status"
  printf 'artifact_folder: %s\n' "$af"
  printf 'master_plan: %s\n' "${TOML_PLAN:-(none)}"
  printf 'branch: %s\n' "${branch:-(none)}"
  printf 'branch_prefix: %s\n' "${TOML_PREFIX:-(none)}"
  printf 'shipped: %s\n' "$n_ship"
  printf 'in_flight: %s\n' "$n_fly"
  printf 'anomalies: %s\n' "$n_anom"
  [[ -n "$anomaly_lines" ]] && printf '%s' "$anomaly_lines"
  return 0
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
  local src="${rf:-$pf}" title tier status ch depends commit="" review="" verif="" nextseam="" plrel rprel cflist
  if [[ -n "$pf" && -n "$rf" ]]; then
    fm_load "$pf"; depends="${FM_depends_on//$'\n'/, }"
    fm_load "$rf"
  else
    fm_load "$src"; depends="${FM_depends_on//$'\n'/, }"
  fi
  title="$FM_title"; tier="$FM_tier"; status="$FM_status"
  ch="${FM_checklist_ids//$'\n'/, }"
  cflist="$FM_changed_files"
  if [[ -n "$rf" ]]; then
    commit="$FM_commit"; review="$FM_review_verdict"
    verif="$FM_verification_summary"; nextseam="$FM_next_seam"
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
      local abs; case "$val" in /*) abs="$val" ;; *) abs="$root/$val" ;; esac
      [[ -f "$abs" ]] || die "plan file not found: $val"
      val="$val" yq -p toml -o toml -i '.seams.plan = strenv(val)' "$cf"; log "plan = $val" ;;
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
  state|progress|brief|info|diff|matter|summary|set|get|ask|render|-V|--version|version|-h|--help|help) ;;
  *) banner ;;
esac
case "$cmd" in
  -h|--help) usage ;;
  help) shift; if [[ "${1:-}" == "--full" ]]; then usage_full; else usage; fi ;;
  -V|--version|version) version ;;
  setup) shift; setup "$@" ;;
  run) shift; run "$@" ;;
  build) shift; cmd_build "$@" ;;
  render) shift; cmd_render "$@" ;;
  matter) shift; cmd_matter "$@" ;;
  progress) shift; cmd_progress "$@" ;;
  brief) shift; cmd_brief "$@" ;;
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
