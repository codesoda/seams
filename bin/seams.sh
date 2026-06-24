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

usage() {
  cat <<'USAGE'
Usage:
  seams                 Same as `seams run`
  seams run             Start SEAMS in the current repo; offer setup if needed
  seams setup [args]    Set up SEAMS in the current repo
  seams status          Show basic SEAMS setup/session status
  seams cleanup         Run project cleanup if available
  seams --help          Show this help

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

If .seams/ is missing, `seams run` asks whether to run `seams setup` first.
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
# Embedded project setup implementation. Prefer `seams setup`; top-level setup.sh is only a compatibility shim.

usage() {
  cat <<'USAGE'
Usage:
  seams setup [--config <dir>] [--force-dispatch] [-h|--help]

One-time SEAMS setup for a consumer repo (or worktree). Normally invoked via
`seams setup` or automatically by `seams` in an uninitialized repo.

It creates a local .seams/ in the current checkout and wires it to this seams
project:

  symlinked from the seams template (shared, auto-updating):
    .seams/prompts              .seams/reconstruct-state.sh
    .seams/README.md
    .seams/config/<file>        (per file — see --config)

  real local files (project / checkout specific):
    .seams/dispatch.config.toml (legacy rendered config while migration runs)
    .seams/agents.toml          (SEAMS-native Pi RPC agent/pool definitions)
    .seams/workflow.toml        (selected source-plan-first or existing-plan workflow)
    .seams/state.toml           (durable workflow checkpoint file, initially empty)
    .seams/seams.toml           (issue/session slug / branch_prefix / optional plan)
    .seams/<issue>/             (seam plans + reports)

  pi-subagents:
    .pi/agents/<agent>.md           (SEAMS specialist agents for pi-subagents)
    .pi/settings.json               (project-local install of the pi-subagents
                                     extension, unless already installed; this
                                     is what gives the coordinator the Agent tool)

Options:
  --config <dir>   Per-file config override folder (e.g. docs/seams_config,
                   committed in the consumer repo). For each gating file, setup
                   links <dir>/<file> if present, else the template default;
                   extra files in <dir> are linked too. The dispatch config is
                   rendered from <dir>/dispatch.config.toml if present, else the
                   template default. Path is relative to the checkout root.
  --force-dispatch Re-render .seams/dispatch.config.toml even if it already
                   exists (otherwise an existing real file is left untouched).

Idempotent: re-running relinks the shared layer, preserves your seams.toml,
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

setup_pi_agents() {
  local src_dir="$TEMPLATE/pi/agents" dst_dir="$ROOT/.pi/agents" f base dst
  [[ -d "$src_dir" ]] || { log "no pi subagent definitions at $src_dir; skipping"; return; }
  mkdir -p "$dst_dir"
  for f in "$src_dir"/*.md; do
    [[ -e "$f" ]] || continue
    base="$(basename "$f")"
    dst="$dst_dir/$base"
    if [[ -e "$dst" || -L "$dst" ]]; then
      log ".pi/agents/$base exists; leaving as-is"
      continue
    fi
    ln -s "$f" "$dst"
    log "linked .pi/agents/$base -> $f"
  done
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

setup_native_runtime_files() {
  local agents_dst="$SEAMS_DIR/agents.toml" workflow_dst="$SEAMS_DIR/workflow.toml" state_dst="$SEAMS_DIR/state.toml"
  local workflow_src workflow_name

  if [[ -f "$agents_dst" ]]; then
    log "agents.toml exists; leaving as-is"
  else
    cp "$TEMPLATE/agents.toml" "$agents_dst"
    log "created agents.toml (Pi RPC defaults)"
  fi

  if [[ -n "${PLAN:-}" && -f "$PLAN" ]]; then
    workflow_src="$TEMPLATE/workflow.existing-plan-seams.toml"
    workflow_name="existing-plan-seams"
  else
    workflow_src="$TEMPLATE/workflow.source-plan-first.toml"
    workflow_name="source-plan-first"
  fi

  if [[ -f "$workflow_dst" ]]; then
    log "workflow.toml exists; leaving as-is"
  else
    sed -e "s#\${issue}#$ISSUE#g" "$workflow_src" > "$workflow_dst"
    log "created workflow.toml ($workflow_name)"
  fi

  if [[ -f "$state_dst" ]]; then
    log "state.toml exists; leaving as-is"
  else
    cat > "$state_dst" <<TOML
[workflow]
name = "$workflow_name"
current_node = ""

[checkpoints]
TOML
    log "created state.toml"
  fi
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
SEAMS_HOME="$(cd "$(dirname "$SETUP_SRC")/.." && pwd -P)"
TEMPLATE="$SEAMS_HOME/template"
[[ -d "$TEMPLATE" ]] || die "seams template not found at $TEMPLATE"
[[ -d "$TEMPLATE/prompts" ]] || die "template is missing prompts/ at $TEMPLATE/prompts"
command -v yq >/dev/null 2>&1 || die "yq CLI not found in PATH (needed to read/write seams.toml)"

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
link_shared "$TEMPLATE/reconstruct-state.sh" "$SEAMS_DIR/reconstruct-state.sh" "reconstruct-state.sh"
link_shared "$TEMPLATE/README.md"            "$SEAMS_DIR/README.md"            "README.md"
setup_config
setup_pi_agents
setup_pi_extension
setup_dispatch

# ── seams.toml bootstrap ─────────────────────────────────────────────────────
CONFIG_FILE="$SEAMS_DIR/seams.toml"
LEGACY_ENV_FILE="$SEAMS_DIR/.env.seams"

# One-way compatibility migration for existing checkouts. We leave the legacy
# file in place for user visibility, but all current scripts read seams.toml.
if [[ ! -f "$CONFIG_FILE" && -f "$LEGACY_ENV_FILE" ]]; then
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
  upsert_toml_string issue "$ISSUE" "$CONFIG_FILE"
  log "issue=$ISSUE"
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
  upsert_toml_string branch_prefix "$PREFIX" "$CONFIG_FILE"
  log "branch_prefix=$PREFIX"
else
  log "branch_prefix=$PREFIX (existing)"
fi

PLAN="$(read_toml_value plan "$CONFIG_FILE" || true)"

mkdir -p "$SEAMS_DIR/$ISSUE"
setup_native_runtime_files

if [[ -n "$PLAN" && -f "$PLAN" ]]; then
  log "done. Run:  seams        (existing-plan workflow)"
else
  log "done. Run:  seams        (source-plan-first workflow)"
fi
)

run_status() {
  local root seams_dir
  root="$(project_root)"
  seams_dir="$root/.seams"
  printf 'project: %s\n' "$root"
  if [[ -d "$seams_dir" ]]; then
    printf 'status: setup\n'
    [[ -f "$seams_dir/seams.toml" ]] && printf 'config: %s\n' "$seams_dir/seams.toml"
    [[ -f "$seams_dir/workflow.toml" ]] && printf 'workflow: %s\n' "$seams_dir/workflow.toml"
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

  # Remove SEAMS-owned .pi/agents symlinks (those pointing into the SEAMS template),
  # then prune the dir if it is left empty.
  if [[ -d "$root/.pi/agents" ]]; then
    for f in "$root"/.pi/agents/*; do
      [[ -L "$f" ]] || continue
      tgt="$(readlink "$f")"
      case "$tgt" in
        */template/pi/agents/*) log "removing .pi/agents/$(basename "$f")"; do_run rm -f "$f" ;;
      esac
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
  local root prompt_file name fm body model thinking tools prompt_mode kickoff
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
  prompt_mode="$(printf '%s' "$fm" | yq -p yaml -o yaml '.prompt_mode // "replace"' 2>/dev/null || true)"

  name="SEAMS coordinator: $(basename "$root")"
  kickoff="Start or resume the SEAMS workflow for this project: run .seams/reconstruct-state.sh, then advance the next appropriate stage as described in your role. Spawn specialist subagents from .pi/agents with the Agent tool when needed."

  local -a pi_args=(--name "$name")
  [[ -n "$model" ]]    && pi_args+=(--model "$model")
  [[ -n "$thinking" ]] && pi_args+=(--thinking "$thinking")
  [[ -n "$tools" ]]    && pi_args+=(--tools "$tools")
  # prompt_mode: replace => body is the full system prompt, no AGENTS.md/CLAUDE.md.
  pi_args+=(--system-prompt "$body")
  [[ "$prompt_mode" == "append" ]] || pi_args+=(--no-context-files)

  log "starting coordinator parent pi session (model=${model:-default}, thinking=${thinking:-default})"
  cd "$root"
  exec pi "${pi_args[@]}" "$kickoff"
}

run() {
  local root
  root="$(project_root)"
  if [[ ! -d "$root/.seams" ]]; then
    log "this repo is not set up for SEAMS: $root"
    if confirm "Run setup now?" n; then
      setup
      if confirm "Setup complete. Start SEAMS now?" y; then
        run_coordinator
      fi
    else
      log "no changes made. Run 'seams setup' when ready."
    fi
    return
  fi
  run_coordinator
}

cmd="${1:-}"
case "$cmd" in
  -h|--help|help) usage ;;
  setup) shift; setup "$@" ;;
  run) shift; run "$@" ;;
  status) shift; run_status "$@" ;;
  cleanup) shift; run_cleanup "$@" ;;
  "") run ;;
  *) usage >&2; die "unknown command: $cmd" ;;
esac
