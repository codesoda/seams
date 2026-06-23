#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  ./seams.sh [--once] [-h|--help]

Drives a SEAMS session. Run setup.sh once first (it creates .seams/, the local
dispatch config, and seams.toml); after that this is the only command you run.

Each loop it runs .seams/reconstruct-state.sh to compute a phase, then launches a
fresh foreground coordinator that advances exactly one stage and exits:

  needs_source_plan  -> source-plan phase, records plan in seams.toml
  seams_in_progress  -> carve + ship one seam (plan -> ... -> commit -> PR)
  finished           -> done=true; nothing left to do

  --once   advance a single stage, then stop.

The coordinator is launched as an interactive `claude` session so /discuss and
Monitor stay attached to your terminal. Override the launch with
SEAMS_COORDINATOR_CMD (it receives DISPATCH_CONFIG_PATH and SEAMS_SEED).
USAGE
}

log() { printf '[seams] %s\n' "$*" >&2; }
die() { printf '[seams] ERROR: %s\n' "$*" >&2; exit 1; }

BROKER_PID=""
cleanup() {
  if [[ -n "$BROKER_PID" ]] && kill -0 "$BROKER_PID" 2>/dev/null; then
    log "stopping broker (pid $BROKER_PID)"
    kill "$BROKER_PID" 2>/dev/null || true
  fi
}

seams_issue() {
  if [[ -f "$SEAMS_DIR/seams.toml" ]]; then
    yq -p toml -oy -r '.seams.issue // ""' "$SEAMS_DIR/seams.toml"
  elif [[ -f "$SEAMS_DIR/.env.seams" ]]; then
    awk -F= '/^SEAMS_ISSUE[[:space:]]*=/{gsub(/[[:space:]]/, "", $2); print $2; exit}' "$SEAMS_DIR/.env.seams"
  fi
}

patch_cell_id() {
  # Derive a session-unique cell_id from seams.toml's issue so concurrent
  # sessions (main checkout + worktrees) don't share the same broker namespace.
  local issue_key current_cell desired_cell
  issue_key="$(seams_issue 2>/dev/null || true)"
  [[ -n "$issue_key" ]] || return 0  # no issue yet → leave config alone

  desired_cell="seams-$(printf '%s' "$issue_key" | tr '[:upper:]' '[:lower:]')"
  current_cell="$(awk -F'"' '/^cell_id[[:space:]]*=/{print $2; exit}' "$DISPATCH_CONFIG_PATH" 2>/dev/null || true)"

  # Patch if empty (new template default) or still the generic "seams" (existing configs).
  if [[ "$current_cell" == "$desired_cell" ]]; then
    return 0
  fi
  if [[ -z "$current_cell" || "$current_cell" == "seams" ]]; then
    log "patching dispatch cell_id: '${current_cell:-<empty>}' → '${desired_cell}'"
    sed -i.bak "s/^cell_id = .*/cell_id = \"${desired_cell}\"/" "$DISPATCH_CONFIG_PATH" \
      && rm -f "${DISPATCH_CONFIG_PATH}.bak"
  else
    log "WARNING: dispatch cell_id is '${current_cell}' (not empty or 'seams'); leaving as-is"
  fi
}

# Band for the monitor (web UI) port: above privileged ports, below the OS
# ephemeral range. Each concurrent session claims its own port in here.
MONITOR_PORT_BASE=8385
MONITOR_PORT_SPAN=400

monitor_port() {
  # Derive a session-unique monitor port from seams.toml's issue — the same seed
  # as cell_id — so concurrent brokers don't fight over one port. Only `dispatch
  # serve` reads this (no agent does), so we pass it as a flag rather than
  # patching the config.
  local issue_key num preferred
  issue_key="$(seams_issue 2>/dev/null || true)"
  num="${issue_key#GH-}"
  if [[ "$num" =~ ^[0-9]+$ ]]; then
    preferred=$(( MONITOR_PORT_BASE + num % MONITOR_PORT_SPAN ))   # sequential issues → sequential ports
  elif [[ -n "$issue_key" ]]; then
    preferred=$(( MONITOR_PORT_BASE + $(printf '%s' "$issue_key" | cksum | cut -d' ' -f1) % MONITOR_PORT_SPAN ))
  else
    preferred=$MONITOR_PORT_BASE
  fi

  # Skip a port already in use (two issues hashing to the same bucket, or a
  # stray broker), wrapping within the band. Degrades to the deterministic port
  # if lsof is unavailable (a failed probe reads as "free").
  local p="$preferred" n=0
  while lsof -nP -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1; do
    p=$(( MONITOR_PORT_BASE + (p - MONITOR_PORT_BASE + 1) % MONITOR_PORT_SPAN ))
    (( ++n >= MONITOR_PORT_SPAN )) && die "no free monitor port in ${MONITOR_PORT_BASE}-$(( MONITOR_PORT_BASE + MONITOR_PORT_SPAN - 1 ))"
  done
  printf '%s' "$p"
}

ensure_broker() {
  command -v dispatch >/dev/null 2>&1 || die "dispatch CLI not found in PATH"
  if dispatch --config "$DISPATCH_CONFIG_PATH" team >/dev/null 2>&1; then
    log "dispatch broker already running"
    return
  fi
  local mport
  mport="$(monitor_port)" || die "could not allocate a monitor port"
  log "starting dispatch broker (serve — broker only, agents start on demand); monitor on :${mport}…"
  dispatch --config "$DISPATCH_CONFIG_PATH" serve --monitor "$mport" >"$SEAMS_DIR/broker.log" 2>&1 &
  BROKER_PID=$!
  trap cleanup EXIT
  local _
  for _ in $(seq 1 30); do
    if dispatch --config "$DISPATCH_CONFIG_PATH" team >/dev/null 2>&1; then
      log "broker up (pid $BROKER_PID) — monitor: http://localhost:${mport}"
      return
    fi
    sleep 0.5
  done
  die "broker did not come up — see $SEAMS_DIR/broker.log"
}

launch_coordinator() {
  local phase="$1" seed
  seed="Act as the SEAMS coordinator. Read .seams/prompts/agents/coordinator.md and follow it exactly. Run .seams/reconstruct-state.sh, then advance EXACTLY ONE stage of the workflow to its natural stopping point (current phase: ${phase}). Do not begin a second stage — when this stage converges, summarize what happened and stop."

  if [[ -n "${SEAMS_COORDINATOR_CMD:-}" ]]; then
    log "launching coordinator via SEAMS_COORDINATOR_CMD"
    DISPATCH_CONFIG_PATH="$DISPATCH_CONFIG_PATH" SEAMS_SEED="$seed" bash -c "$SEAMS_COORDINATOR_CMD"
    return
  fi
  command -v claude >/dev/null 2>&1 \
    || die "claude CLI not found; set SEAMS_COORDINATOR_CMD to customize the coordinator launch"

  # Read extra_args for co-ordinator from dispatch config so the model and flags
  # are not hardcoded here — change them once in dispatch.config.toml.
  local coordinator_args=()
  while IFS= read -r arg; do
    coordinator_args+=("$arg")
  done < <(yq -p toml -oy '.agents[] | select(.name == "co-ordinator") | .extra_args[]' \
    "$DISPATCH_CONFIG_PATH" 2>/dev/null)
  if [[ ${#coordinator_args[@]} -eq 0 ]]; then
    log "WARNING: could not read co-ordinator extra_args from dispatch config; falling back to --dangerously-skip-permissions"
    coordinator_args=("--dangerously-skip-permissions")
  fi

  log "launching coordinator (foreground, one stage; Ctrl-D when it finishes to continue)…"
  DISPATCH_CONFIG_PATH="$DISPATCH_CONFIG_PATH" \
    claude "${coordinator_args[@]}" "$seed"
}

run_loop() {
  while true; do
    local state phase next_action
    state="$("$SEAMS_DIR/reconstruct-state.sh" 2>/dev/null || true)"
    phase="$(awk '/^phase:[[:space:]]/{print $2; exit}' <<<"$state")"
    next_action="$(awk '/^next_action:[[:space:]]/{sub(/^next_action:[[:space:]]*/,""); print; exit}' <<<"$state")"
    log "phase: ${phase:-unknown} — ${next_action:-}"

    case "$phase" in
      finished)
        log "All checklist items committed (done=true). Done."
        break
        ;;
      bootstrap_incomplete)
        die "phase is bootstrap_incomplete — run setup.sh to finish seams.toml"
        ;;
      needs_source_plan|seams_in_progress)
        launch_coordinator "$phase"
        ;;
      *)
        die "unrecognized phase '${phase:-}' from reconstruct-state.sh"
        ;;
    esac

    [[ "$ONCE" == "1" ]] && { log "--once: stopping after one iteration"; break; }
  done
}

# ── Args ─────────────────────────────────────────────────────────────────────
ONCE=0
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --once) ONCE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown argument: $1" ;;
  esac
done

# ── Resolve checkout + require setup ─────────────────────────────────────────
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run from inside a git repository"
ROOT="$(cd "$ROOT" && pwd -P)"
cd "$ROOT"
SEAMS_DIR="$ROOT/.seams"

SETUP_HINT="run the seams setup.sh from this checkout first"
[[ -f "$SEAMS_DIR/dispatch.config.toml" ]] || die "no .seams/dispatch.config.toml — $SETUP_HINT"
[[ -f "$SEAMS_DIR/seams.toml" || -f "$SEAMS_DIR/.env.seams" ]] || die "no .seams/seams.toml — $SETUP_HINT"
[[ -x "$SEAMS_DIR/reconstruct-state.sh" ]] || die "no .seams/reconstruct-state.sh — $SETUP_HINT"

DISPATCH_CONFIG_PATH="$SEAMS_DIR/dispatch.config.toml"
export DISPATCH_CONFIG_PATH

patch_cell_id
ensure_broker
run_loop
