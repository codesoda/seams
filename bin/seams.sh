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
PISUBAGENTS_SOURCE="${SEAMS_PISUBAGENTS_SOURCE:-git:github.com/codesoda/pi-subagents@v0.10.4-seams-session-lineage}"

# Version: single source of truth is the VERSION file shipped beside this script
# ($SEAMS_HOME = the clone in a local install, ~/.seams in a remote install).
# Augmented with the clone's short SHA when run from a git checkout so
# `seams --version` pins the exact code.
SEAMS_VERSION=""; IFS= read -r SEAMS_VERSION <"$SEAMS_HOME/VERSION" 2>/dev/null || true
SEAMS_VERSION="${SEAMS_VERSION:-0.0.0+unknown}"
# version_string: machine form ("0.4.0+g1a2b3c4") — the provenance stamp used
# in the usage log so before/after cohorts can be joined to the exact code.
version_string() {
  local sha; sha="$(git -C "$SEAMS_HOME" rev-parse --short HEAD 2>/dev/null || true)"
  printf '%s%s' "$SEAMS_VERSION" "${sha:++g$sha}"
}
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

  # Prune orphaned SEAMS-owned baked agents. bake only adds/updates, so a baked
  # copy of an agent that a newer seams version renamed or removed would linger
  # forever (no source to compare mtimes against). We track what we baked in a
  # sidecar manifest; an orphan is a name we owned on a prior bake that the
  # current build no longer ships. Project-added agents are never in the
  # manifest, so are never touched. Runs every bake, independent of staleness.
  local manifest="$dst_dir/.seams-owned" prev
  if [[ -f "$manifest" ]]; then
    while IFS= read -r prev; do
      [[ -n "$prev" ]] || continue
      [[ -e "$build_dir/$prev" ]] && continue        # still shipped — keep
      if [[ -e "$dst_dir/$prev" ]]; then
        rm -f "$dst_dir/$prev" && log "pruned orphaned agent $(basename "$dst_dir")/$prev"
      fi
    done < "$manifest"
  fi
  { for src in "$build_dir"/*.md; do [[ -e "$src" ]] && basename "$src"; done; } > "$manifest" 2>/dev/null || true
  return 0
}

# Install shipped saved workflows (template/workflows/*.json) into the
# project's .pi/workflows/saved/ — the same local-install path that produces
# .pi/agents. Plain copy: workflow JSON carries no config markers to render.
# Stale-only unless force=1; orphans (a workflow a newer seams version renamed
# or removed) are pruned via the same sidecar-manifest pattern as bake_agents;
# project-added workflows are never in the manifest, so never touched.
bake_workflows() {
  local src_dir="$1" dst_dir="$2" force="${3:-0}" src base out n=0
  [[ -d "$src_dir" ]] || return 0
  mkdir -p "$dst_dir"
  for src in "$src_dir"/*.json; do
    [[ -e "$src" ]] || continue
    base="$(basename "$src")"; out="$dst_dir/$base"
    # settings.json is workflow *settings*, not a saved workflow — installed
    # separately by bake_workflow_settings (GH-84), never into saved/.
    [[ "$base" == "settings.json" ]] && continue
    if [[ "$force" != 1 && -f "$out" && ! "$src" -nt "$out" ]]; then continue; fi
    cp "$src" "$out.tmp" && mv "$out.tmp" "$out"
    log "installed workflow $(basename "$dst_dir")/$base"; n=$((n+1))
  done
  local manifest="$dst_dir/.seams-owned" prev
  if [[ -f "$manifest" ]]; then
    while IFS= read -r prev; do
      [[ -n "$prev" ]] || continue
      [[ -e "$src_dir/$prev" ]] && continue        # still shipped — keep
      if [[ -e "$dst_dir/$prev" ]]; then
        rm -f "$dst_dir/$prev" && log "pruned orphaned workflow $(basename "$dst_dir")/$prev"
      fi
    done < "$manifest"
  fi
  { for src in "$src_dir"/*.json; do [[ -e "$src" && "$(basename "$src")" != "settings.json" ]] && basename "$src"; done; } > "$manifest" 2>/dev/null || true
  return 0
}

# Install shipped workflow settings defaults -> .pi/workflows/settings.json
# (read project-locally by pi-dynamic-workflows; ships persistAgentSessions
# so workflow specialist transcripts stay joinable from the ledger — GH-84,
# #75 R8). Set-when-absent: written only when the project has no settings
# file, so a user's explicit values (e.g. persistAgentSessions: false) are
# never overwritten by a rebuild.
bake_workflow_settings() {
  local src="$1" dst="$2"
  [[ -f "$src" ]] || return 0
  [[ -f "$dst" ]] && return 0
  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst.tmp" && mv "$dst.tmp" "$dst"
  log "installed workflow settings $(basename "$(dirname "$dst")")/$(basename "$dst")"
  return 0
}

# seams build [--force]: bake ~/.seams/build agents + project config -> .pi/agents,
# and install shipped saved workflows -> .pi/workflows/saved.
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
  if [[ -d "$SEAMS_HOME/template/workflows" ]]; then
    bake_workflows "$SEAMS_HOME/template/workflows" "$root/.pi/workflows/saved" "$force"
    bake_workflow_settings "$SEAMS_HOME/template/workflows/settings.json" "$root/.pi/workflows/settings.json"
    git_local_ignore_global "/.pi/workflows"
  fi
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
# so we can reflect on how the commands are actually driven — and measure it.
# Each row carries the invocation (ts/agent/cmd/args/cwd/branch) plus the
# measurement fields issue #7 requires: exit code, wall-clock duration_ms, and
# the seams version+SHA provenance stamp. The row is appended once, at process
# exit (EXIT trap), so outcome and duration are real, not guesses. Commands
# that exec away (run → pi, setup → worktree shell) flush explicitly first
# with exit=0: the CLI's own work succeeded and handed off. Nested/internal
# calls pass a leading --no-log and are skipped. Never fatal.
LOG_ARMED=0 LOG_TS="" LOG_CMD="" LOG_ARGS="" LOG_CWD="" LOG_BRANCH="" LOG_FILE="" LOG_START_US="" LOG_TERMINAL_EMITTED=0
LOG_AUTHOR_ARTIFACT="" LOG_AUTHOR_MODE="" LOG_AUTHOR_INPUT_BYTES="" LOG_AUTHOR_SECTION=""
LOG_AUTHOR_TEMP_1="" LOG_AUTHOR_TEMP_2=""

# Microsecond wall clock: EPOCHREALTIME (bash 5+; always six decimals), else
# whole seconds. Either way the math below yields milliseconds.
now_us() {
  local t="${EPOCHREALTIME:-}"
  if [[ -n "$t" ]]; then printf '%s' "${t/[.,]/}"; else printf '%s000000' "$(date +%s)"; fi
}

log_invocation() {
  local cmd="${1:-run}"
  case "$cmd" in -h|--help|help|--version|version|tools) return 0 ;; esac
  shift 2>/dev/null || true
  local root canonical_root canonical_state
  root="$(project_root 2>/dev/null)" || return 0
  [[ -d "$root/.seams" && ! -L "$root/.seams" ]] || return 0
  canonical_root="$(cd "$root" 2>/dev/null && pwd -P)" || return 0
  canonical_state="$(cd "$root/.seams" 2>/dev/null && pwd -P)" || return 0
  [[ "$canonical_state" == "$canonical_root/.seams" ]] || return 0
  LOG_FILE="${SEAMS_CMD_LOG:-$canonical_state/commands.jsonl}"
  LOG_TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  LOG_BRANCH="$(git -C "$root" branch --show-current 2>/dev/null || true)"
  LOG_CMD="$cmd" LOG_ARGS="$*" LOG_CWD="$root" LOG_START_US="$(now_us)"
  LOG_ARMED=1
  trap 'log_invocation_flush "$?"' EXIT
}

log_invocation_flush() {
  local code="${1:-0}"
  rm -f -- "${LOG_AUTHOR_TEMP_1:-}" "${LOG_AUTHOR_TEMP_2:-}" 2>/dev/null || true
  LOG_AUTHOR_TEMP_1="" LOG_AUTHOR_TEMP_2=""
  [[ "$LOG_ARMED" == 1 ]] || return 0
  LOG_ARMED=0
  local end_us dur_ms version row seam="" logged=0
  end_us="$(now_us)"
  dur_ms=$(( (end_us - LOG_START_US) / 1000 )); [[ "$dur_ms" -lt 0 ]] && dur_ms=0
  version="$(version_string 2>/dev/null || true)"
  row="$(TS="$LOG_TS" CMD="$LOG_CMD" AGENT="${AGENT:-}" ARGS="$LOG_ARGS" CWD="$LOG_CWD" BRANCH="$LOG_BRANCH" \
    CODE="$code" DUR="$dur_ms" VER="$version" \
    yq -n -o json -I0 '{"ts":strenv(TS),"agent":strenv(AGENT),"cmd":strenv(CMD),"args":strenv(ARGS),"cwd":strenv(CWD),"branch":strenv(BRANCH),"exit":env(CODE),"duration_ms":env(DUR),"version":strenv(VER)}' \
    2>/dev/null || true)"
  if [[ -n "$row" && -n "$LOG_AUTHOR_ARTIFACT" ]]; then
    row="$(ARTIFACT="$LOG_AUTHOR_ARTIFACT" AUTHOR_MODE="$LOG_AUTHOR_MODE" INPUT_BYTES="${LOG_AUTHOR_INPUT_BYTES:-0}" SECTION="$LOG_AUTHOR_SECTION" \
      yq -p json -o json -I0 '. + {"artifact":strenv(ARTIFACT),"author_mode":strenv(AUTHOR_MODE),"input_bytes":(strenv(INPUT_BYTES) | tonumber)}' <<<"$row" 2>/dev/null || true)"
    if [[ -n "$row" && "$LOG_AUTHOR_MODE" == patch ]]; then
      row="$(SECTION="$LOG_AUTHOR_SECTION" yq -p json -o json -I0 '. + {"section":strenv(SECTION)}' <<<"$row" 2>/dev/null || true)"
    fi
  fi
  if [[ -n "$row" ]] && { printf '%s\n' "$row" >> "$LOG_FILE"; } 2>/dev/null; then logged=1; fi

  # The command log is also the daemon heartbeat stream. Publishing is always
  # best-effort and detached; a missing or unhealthy optional daemon can never
  # delay or fail the command. done/cleanup emit authoritative terminal events
  # at their mutation sites, so do not follow those with an ordinary command
  # event (which would correctly be interpreted as a new session).
  if [[ "$logged" == 1 && "$LOG_TERMINAL_EMITTED" != 1 ]]; then
    if [[ "$LOG_ARGS" =~ (^|[[:space:]])--seam(=|[[:space:]])([0-9]+) ]]; then seam="${BASH_REMATCH[3]}"; fi
    daemon_publish command "$LOG_CWD" "$LOG_CMD" "$seam" "$row" async || true
  fi
  return 0
}

usage() {
  cat <<'USAGE'
seams <command|url|"question"> — SEAMS CLI (no argument = run)
  <url>     GitHub/other URL — fetch, confirm, provision
  "text"    question — spike session (burn-up, draft plan)
  run       start/resume the SEAMS session
  setup     scripted repo setup (scripts/CI — prefer `seams` directly)
  build     bake .pi/agents + .pi/workflows/saved from the install [--force]
  render    expand a template's {{@includes}} to stdout
  matter    print/lint artifact front matter [--fields|--all|--json|--check]
  record    record a workflow outcome (--show: audit)
  route     record a shadow routing decision for a dispatch
  usage     record model+thinking+tokens actually used by a dispatch
  sessions  recorded sessions + lineage
  feedback  all review rounds for one artifact
  plan|report  author or patch a validated artifact
  verify    run a command, capture output to evidence, keep exit code
  evidence  peek captured evidence by run-id [--tail|--head N|A-B]
  ci-watch  wait for PR CI; one CI_RESULT line
  pr-feedback  capture PR review/bot/CI feedback facts [--triage|--list]
  tools     PATH-only SEAMS + configured tool snapshot [--json]
  tool add  idempotently add one optional tool
  progress  rollup: shipped / in flight / next
  info      one seam: meta, files, diffstat
  diff      full diff for a seam id or ref (--packet)
  workflow  workflow-run breadcrumbs, run artifacts, R14 fast-forward checks
  summary   one-line seam summary
  set       write a seams.toml key (plan|done|issue|branch_prefix|workflow|rebuild|daemon)
  get       read a seams.toml key
  hint      hints: add|list|rm|merge (hard-capped staging buffer)
  reflect   post-seam reflection packet (ledger/usage telemetry)
  mine      mining pass; --promote retires recurring findings
  ask       log a context request; prints where to look
  state     durable stage + legal record commands [--expect]
  handoff   read-only focused handoff PR resolver/status [--json]
  status    basic setup/session status
  cleanup   archive artifacts, remove scaffolding [--force] [-y]
  daemon    control the optional local observability daemon
Flags (any command): --agent <type>  --no-log  --version  --ifset <key>
Full prose: seams help --full    Per-command: seams <cmd> --help
USAGE
}

usage_full() {
  cat <<'USAGE'
Usage:
  seams                 Same as `seams run` (inside a session: resume, zero prompts)
  seams <issue-url>     GitHub issue intake: fetch context, surface blockers,
                        confirm one screen, provision worktree + session, start
  seams <pr-url>        PR continuation: resume/adopt the PR's local worktree,
                        or create one for read-only discovery
  seams <other-url>     Catch-all intake: scaffold a session + intake note
  seams "<question>"    Spike session: draft plan stub, burn-up research seams
                        (phase plan_draft; the findings are the deliverable)
  seams run             Start SEAMS in the current repo
  seams setup [args]    Scripted setup — escape hatch for scripts/CI; prefer
                        passing a URL or question to `seams` directly
  seams hint ["text"]   Append a durable session hint (injected at every
                        coordinator start); with no argument opens the manager.
                        Lifecycle subcommands (GH-64): `add "trigger -> action"`
                        (one line, hard-capped — fails at the cap until merge/
                        evict), `list [--json]`, `rm <n>...`, `merge <n> <n>
                        --into "..."`. Hints are a staging buffer: `seams mine`
                        deletes them on promotion
  seams reflect [<id>]  seams.reflection.v1 packet: deterministic ledger/usage
                        telemetry for the post-seam reflector (batch over all
                        artifacts by default; never blocks the pipeline)
  seams mine [--json]   Mining pass: review findings recurring across >=2
                        artifacts (presumptive template/lint defects);
                        --promote <key> --fix "<ref>" records the promotion,
                        marks the class illegal as a review finding, and
                        deletes matching hints in the same change
  seams build [--force] Bake .pi/agents from built prompts + project config,
                        and install shipped saved workflows into .pi/workflows/saved
  seams render <f>      Render a prompt template's {{@includes}} to stdout
  seams matter <f>      Print an artifact's front matter (--fields, --all, --json);
                        --check lints it without writing (exit 1 on findings) —
                        run before submitting for review so format problems
                        cost a lint run, not a review round
  seams feedback <f>    Full review-round history for one artifact: every
                        recorded verdict, oldest first, with verbatim details
                        (state shows only the most recent round)
  seams record <artifact> --outcome <value> [--slot c<k>] --source <evidence> [--details <text>]
                        Record a durable workflow outcome (the one mutating
                        command; digest-bound, append-only records ledger).
                        --details is required for changes_requested and
                        approved_with_notes: inline feedback (\n for line
                        breaks) the next agent acts on, stored in the record.
                        Review-gate changes_requested findings carry a
                        [blocker]|[note] severity; rounds are tier-capped and
                        an over-cap round records only with --escalate
                        "<human authorization>"
                        Tier changes (#63): --outcome escalated --target <2|3>
                        is free for any agent; --outcome deescalated --target
                        <1|2> requires the human (--source human:<who>).
                        A Tier 1 seam's whole lifecycle (verified with
                        --evidence, commit, handoff) records on its scope
  seams record --show <artifact>
                        Read-only evidence audit: every record for the
                        artifact with its source, digest currency, bound SHA,
                        and evidence-file integrity (resolvable / tampered)
  seams plan|report --seam <id> --checklist <ID> --slug <s> --tier <1|2|3>
                    --title <t> [--seam-kind ..] [--commit-slots <N> (plan only)]
                    [--set k=v] [--list k=v] [--overwrite] [--allow-long <reason>]
                        Create or overwrite a fully validated artifact from stdin.
                        Bodies over 2x the tier guideline need --allow-long.
  seams plan|report --seam <id> --patch --section "## Exact heading"
                        Replace exactly one unfenced H2 section from stdin while
                        preserving front matter and all other sections. The input
                        must include that H2 heading and no second unfenced H2.
                        Patch mode re-runs full artifact, lint, slot, and length
                        validation and is exclusive with all authoring flags.
  seams report --seam <id> --from-verification [--na c<k>="<reason>"]
               --checklist <ID> --slug <s> --tier <1|2|3> --title <t>
                        Generate the evidence-first seam report
                        deterministically from the ledger + verification
                        packet (no stdin body): binding stamp, per-criterion
                        table (criterion | check command | PASS/FAIL/N-A |
                        evidence run-id), diff manifest, slot records,
                        evidence runs — byte-reproducible, stamped with the
                        packet's binding hash. Only Human Summary and Risk
                        Notes are authored; patch them via --patch. --na marks
                        a criterion N-A with its mandatory reason. Regenerate
                        with --overwrite (authored sections are preserved).
  seams verify [--seam <id>] [--slot c<k>] [--label <name>] [--tail N] -- <command...>
                        Capture command evidence; --slot executes the reviewed row command
  seams ci-watch <pr> [--interval N] [--timeout N] [--repo o/r] [--required]
                        Block until PR CI is terminal; print one CI_RESULT line
                        (exit 0 green, 1 failing, 2 timeout, 3 error)
  seams pr-feedback [--seam <id>] [--since <ts>] [--json]
                        Read-only capture of GitHub PR feedback (review
                        comments/threads, bot findings, failed checks) into
                        append-only external_feedback ledger records —
                        anchored by the seam's recorded commit SHA (same
                        proof as handoff; also works post-merge), dedup'd by
                        comment id. Never opens rounds, never invalidates
                        approvals, never triggers work.
  seams pr-feedback --list [--json] [--seam <id>]
                        Captured feedback with latest triage disposition
  seams pr-feedback --triage <id> --disposition <d> [--gate <g>] [--details <t>]
                        Append a feedback_triage classification (separate
                        record; captured facts are never rewritten).
                        Dispositions: escaped-defect|style-nit|question|
                        false-positive|praise-noop; escaped-defect requires
                        --gate plan|verification|adversarial-pass|lint|none;
                        a bot/CI escaped-defect requires --details confirming
                        the defect is real
  seams tools [--json]  Read-only PATH snapshot for SEAMS + configured tools.
                        Never invokes tools or checks auth/version/network state.
  seams tool add <name> Idempotently append a validated name to [tools].optional
  seams sessions [--seam <id>] [--role <role>] [--last] [--json]
                        Query the latest record per Pi session. Agent IDs are
                        process-local resume handles; durable parent/root lineage
                        is reported only when explicitly persisted by pi-subagents.
  seams progress [--mermaid|--json]
                        Cross-seam rollup: shipped / in flight / anomalies /
                        next. --json emits the stable seams.progress.v1 API;
                        --mermaid emits a fenced status-board flowchart
                        (one node per seam, depends_on edges, state classes)
  seams info <seam_id> [--mermaid]
                        One seam: plan+report meta, file links, diffstat.
                        --mermaid emits a fenced flowchart of the slot chain
                        with ledger state (committed SHAs, review, handoff) —
                        derived, never stored; paste into /discuss or a PR body
  seams diff <id|sha> [--packet [--json]]
                        Full diff for a seam (via its commit) or a git ref.
                        --packet emits the verification packet (schema
                        seams.packet.v1): the ledger-resolved reviewable diff,
                        its binding hash (currency token), plan binding, slot
                        records, every verify run with a computed currency
                        flag (current/stale/tampered), and review-history refs
                        — machine-recorded facts only, byte-reproducible for a
                        given ledger + tree (generated_at is envelope-only)
  seams workflow launched [--run-id <id>] --name <wf> --phases <p1,p2,...>
                        Append a workflow-run launch breadcrumb (flight plan:
                        run id, workflow name, declared phases) to the
                        append-only sibling log
                        .seams/<issue>/records/workflows.jsonl; prints run_id
                        (generated when omitted). Identical re-record = no-op;
                        conflicting breadcrumb for the same run id = exit 1.
  seams workflow result --run-id <id> <payload.json | ->
                        Copy the run's returned JSON payload into truth at
                        .seams/<issue>/records/workflows/<run-id>.json
                        (rejects traversal-shaped run ids and non-JSON input)
  seams workflow completed --run-id <id> --status <gate-ready|escalation|budget-blown|aborted>
                        [--phases-completed <csv>] [--phases-skipped <csv>]
                        [--result <payload.json | ->]
                        Append the completion/divergence breadcrumb: status,
                        phases completed vs skipped (fast-forwarded), phases
                        never entered, and the run-artifact reference
  seams workflow ff --seam <id> --phase <implement|verify|report|review|handoff>
                        Read-only R14 phase-entry fast-forward check: one
                        stable JSON answer (seams.workflow-ff.v1) — recorded?
                        current against the binding hash? fast_forward=true
                        means cite the ledger, don't re-execute
  seams summary <id>    One-line factual summary of a seam (for handoffs)
  seams set <key> <val> Set a seams.toml field (plan|done|issue|branch_prefix|workflow|rebuild|daemon;
                        rebuild=true re-bakes project agent prompts on every
                        'seams state', so installed prompt upgrades reach the
                        next specialist launch mid-session)
  seams get <key>       Read a seams.toml field
  seams ask "<q>"       Log a context request; point to where to look (no lookup)
  seams state [--json]  Print phase + durable restart stage + legal records.
                        --json emits the stable seams.state.v1 API
                        (--expect <stage> for scripted stage assertions)
  seams handoff [--json]
                        Read-only focused handoff PR resolver/status. Uses the
                        ledger's full commit and immutable GitHub compare ranges;
                        checkout branch is diagnostic only. JSON schema:
                        seams.handoff.v1. Exit 0 only for one proven OPEN/MERGED PR.
  seams status          Show basic SEAMS setup/session status
  seams work            Run the coordinator, relaunching it after each session
                        roll until the plan is done (SEAMS_MAX_ROLLS caps it)
  seams roll-check      Is now a safe point to end the session? Exit 0 = yes.
                        --json emits the stable seams.roll-check.v1 API
  seams cleanup [<wt>]  Archive artifacts to ~/.seams/archive, then remove scaffolding (--force, -y); no args from main opens a picker
  seams daemon <args>   Delegate to seamsd (start|open|stop|status|publish|logs)
  seams --help          Show the short command index
  seams help --full     Show this full help
  seams --version       Print the seams version (+ clone SHA when available)

Global flags (any command):
  --ifset <key>         Run the command only if seams.toml has a truthy <key>
                        (else exit 0 quietly) — safe to hard-code conditional
                        steps, e.g. 'seams --ifset rebuild build'
  --agent <type>        Tag the caller in .seams/commands.jsonl (optional;
                        falls back to the SEAMS_AGENT environment variable)
  --no-log              Mark an internal/nested call; skip usage logging

Environment:
  SEAMS_NO_RUN=1        Intake stops after provisioning instead of starting the
                        coordinator (for scripts and tests)
  SEAMS_NO_DAEMON=1     Disable daemon start/publishes (required in CI/tests).
                        Projects may also set `daemon = false` in seams.toml.

Lifecycle hooks (.seams/hooks.toml):
  Optional [[hook]] entries bind shell-command lists to lifecycle events:
    setup_start, setup_complete   around 'seams setup'
    session_start                 every coordinator launch
    seam_start                    a seam plan is approved (implementation begins)
    seam_end                      handoff complete, or the seam superseded
    pre_verify                    before each 'seams verify' capture
    session_done                  'seams set done true' succeeds
  Setup provisions the file: a hooks.toml in the project config dir takes
  precedence (linked); otherwise the commented template is copied. Commands
  run from the repo root with SEAMS_* env. Hook STDOUT is injected into the
  firing seams command's output (capped at 30 lines/command; silence or trim
  with '>/dev/null' or '| tail -1'); STDERR is never injected. Each fire's
  full transcript: .seams/hooks/{datetime}-{event}.log, mirrored into the
  aggregate .seams/hooks.log.
  Per entry: on_fail = "warn" (default) | "fail", timeout = <seconds>.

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

# ── Tool capability registry ──────────────────────────────────────────────────
# Tool declarations live in the optional top-level [tools] table in
# .seams/seams.toml. This loader is deliberately stricter than load_toml(): a
# capability packet must never turn malformed or hostile input into commands.
TOOLS_REQUIRED=()
TOOLS_OPTIONAL=()
TOOLS_ERROR=""
TOOLS_HAS_TABLE=0

_tool_list_contains() {
  local needle="$1" item
  shift || true
  for item in "$@"; do [[ "$item" == "$needle" ]] && return 0; done
  return 1
}

tool_name_valid() {
  local name="$1"
  [[ "$name" =~ ^[A-Za-z0-9._+][A-Za-z0-9._+-]*$ ]] && [[ "$name" != "." && "$name" != ".." ]]
}

# tools_load_file <toml-file>
# Populates TOOLS_REQUIRED / TOOLS_OPTIONAL and returns 2 with TOOLS_ERROR on
# malformed input. Names are safe executable basenames before any PATH lookup.
tools_load_file() {
  local file="$1" json item
  TOOLS_REQUIRED=(); TOOLS_OPTIONAL=(); TOOLS_ERROR=""; TOOLS_HAS_TABLE=0
  if [[ ! -f "$file" ]]; then
    TOOLS_ERROR="session config not found: $file"
    return 2
  fi
  if ! json="$(yq -p toml -o json -I0 '.' "$file" 2>/dev/null)"; then
    TOOLS_ERROR="malformed TOML in $file"
    return 2
  fi
  if ! printf '%s' "$json" | yq -p json -e '
    tag == "!!map" and
    ((has("tools") | not) or (
      ((.tools | tag) == "!!map") and
      ([.tools | keys | .[] | select(. != "required" and . != "optional")] | length == 0) and
      ((.tools | has("required") | not) or (
        ((.tools.required | tag) == "!!seq") and
        ([.tools.required[] | tag == "!!str"] | all)
      )) and
      ((.tools | has("optional") | not) or (
        ((.tools.optional | tag) == "!!seq") and
        ([.tools.optional[] | tag == "!!str"] | all)
      ))
    ))' >/dev/null 2>&1; then
    TOOLS_ERROR="invalid [tools] in $file: only required and optional arrays of strings are allowed"
    return 2
  fi
  if [[ "$(printf '%s' "$json" | yq -p json -r 'has("tools")')" != "true" ]]; then
    return 0
  fi
  if ! printf '%s' "$json" | yq -p json -e '
    [((.tools.required // []) + (.tools.optional // []))[] |
      (. != "." and . != ".." and test("^[A-Za-z0-9._+][A-Za-z0-9._+-]*$"))] | all' \
      >/dev/null 2>&1; then
    TOOLS_ERROR="invalid tool name in $file: expected an executable basename using letters, digits, ., _, +, or -"
    return 2
  fi
  TOOLS_HAS_TABLE=1
  while IFS= read -r item; do
    [[ -n "$item" ]] || { TOOLS_ERROR="invalid empty tool name in $file"; return 2; }
    if ! tool_name_valid "$item"; then
      TOOLS_ERROR="invalid tool name '$item' in $file: expected an executable basename using letters, digits, ., _, +, or -"
      return 2
    fi
    if _tool_list_contains "$item" ${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}; then
      TOOLS_ERROR="duplicate required tool '$item' in $file"
      return 2
    fi
    TOOLS_REQUIRED+=("$item")
  done < <(printf '%s' "$json" | yq -p json -r '.tools.required[]?' 2>/dev/null)
  while IFS= read -r item; do
    [[ -n "$item" ]] || { TOOLS_ERROR="invalid empty tool name in $file"; return 2; }
    if ! tool_name_valid "$item"; then
      TOOLS_ERROR="invalid tool name '$item' in $file: expected an executable basename using letters, digits, ., _, +, or -"
      return 2
    fi
    if _tool_list_contains "$item" ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"}; then
      TOOLS_ERROR="duplicate optional tool '$item' in $file"
      return 2
    fi
    if _tool_list_contains "$item" ${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}; then
      TOOLS_ERROR="tool '$item' is declared both required and optional in $file"
      return 2
    fi
    TOOLS_OPTIONAL+=("$item")
  done < <(printf '%s' "$json" | yq -p json -r '.tools.optional[]?' 2>/dev/null)
  return 0
}

# Read-only packet parsing must not execute a configured name (including git or
# yq). The packet therefore locates and parses its tiny TOML subtree in pure
# Bash; setup/mutation paths still use yq for lossless general TOML rewrites.
_toml_strip_comment() {
  local s="$1" out="" ch quote="" escaped=0 i
  for ((i=0; i<${#s}; i++)); do
    ch="${s:i:1}"
    if [[ -n "$quote" ]]; then
      out+="$ch"
      if [[ "$quote" == '"' && "$escaped" == 1 ]]; then escaped=0; continue; fi
      if [[ "$quote" == '"' && "$ch" == $'\\' ]]; then escaped=1; continue; fi
      [[ "$ch" == "$quote" ]] && quote=""
      continue
    fi
    case "$ch" in
      '"'|"'") quote="$ch"; out+="$ch" ;;
      '#') break ;;
      *) out+="$ch" ;;
    esac
  done
  TOML_CLEAN="$out"
}

_toml_trim() {
  TOML_TRIMMED="$1"
  TOML_TRIMMED="${TOML_TRIMMED#"${TOML_TRIMMED%%[![:space:]]*}"}"
  TOML_TRIMMED="${TOML_TRIMMED%"${TOML_TRIMMED##*[![:space:]]}"}"
}

# 0 = complete array, 1 = incomplete, 2 = malformed/not an array.
_toml_array_state() {
  local s="$1" ch quote="" escaped=0 comment=0 depth=0 saw=0 i
  for ((i=0; i<${#s}; i++)); do
    ch="${s:i:1}"
    if [[ "$comment" == 1 ]]; then [[ "$ch" == $'\n' ]] && comment=0; continue; fi
    if [[ -n "$quote" ]]; then
      if [[ "$quote" == '"' && "$escaped" == 1 ]]; then escaped=0; continue; fi
      if [[ "$quote" == '"' && "$ch" == $'\\' ]]; then escaped=1; continue; fi
      [[ "$ch" == "$quote" ]] && quote=""
      continue
    fi
    case "$ch" in
      '#') comment=1 ;;
      '"'|"'") quote="$ch" ;;
      '[') depth=$((depth + 1)); saw=1 ;;
      ']') depth=$((depth - 1)); [[ "$depth" -lt 0 ]] && return 2 ;;
    esac
  done
  [[ "$saw" == 1 && -z "$quote" ]] || return 2
  [[ "$depth" == 0 ]] && return 0
  return 1
}

_toml_scalar_balanced() {
  local s="$1" ch quote="" escaped=0 braces=0 i
  for ((i=0; i<${#s}; i++)); do
    ch="${s:i:1}"
    if [[ -n "$quote" ]]; then
      if [[ "$quote" == '"' && "$escaped" == 1 ]]; then escaped=0; continue; fi
      if [[ "$quote" == '"' && "$ch" == $'\\' ]]; then escaped=1; continue; fi
      [[ "$ch" == "$quote" ]] && quote=""
      continue
    fi
    case "$ch" in
      '"'|"'") quote="$ch" ;;
      '{') braces=$((braces + 1)) ;;
      '}') braces=$((braces - 1)); [[ "$braces" -lt 0 ]] && return 1 ;;
    esac
  done
  [[ -z "$quote" && "$escaped" == 0 && "$braces" == 0 ]]
}

# Conservative scalar validation for the pure-Bash portability path. The
# standard-library parser below owns the complete TOML grammar when available;
# this fallback still rejects arbitrary bare words instead of treating balance
# alone as validity.
_toml_scalar_valid() {
  local s="$1"
  _toml_scalar_balanced "$s" || return 1
  case "$s" in
    true|false|inf|+inf|-inf|nan|+nan|-nan) return 0 ;;
    \{*\}) return 0 ;;
    \"*\") [[ "${s: -1}" == '"' ]] && return 0 ;;
    \'*\') [[ "${s: -1}" == "'" ]] && return 0 ;;
  esac
  [[ "$s" =~ ^[+-]?(0|[1-9][0-9_]*)(\.[0-9][0-9_]*)?([eE][+-]?[0-9][0-9_]*)?$ ]] && return 0
  [[ "$s" =~ ^0[xX][0-9A-Fa-f][0-9A-Fa-f_]*$ ]] && return 0
  [[ "$s" =~ ^0[oO][0-7][0-7_]*$ ]] && return 0
  [[ "$s" =~ ^0[bB][01][01_]*$ ]] && return 0
  [[ "$s" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}([Tt\ ][0-9:.+-]+([Zz]|[+-][0-9]{2}:[0-9]{2})?)?$ ]] && return 0
  [[ "$s" =~ ^[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?$ ]]
}

# Parse one required/optional TOML array. Basic-string escapes are decoded as
# TOML data before basename validation; they are never evaluated by the shell.
_tools_parse_raw_array() {
  local raw="$1" requirement="$2" file="$3" ch quote="" item="" state=expect_open comment=0 i
  local esc hex code decoded
  local -a parsed=()
  for ((i=0; i<${#raw}; i++)); do
    ch="${raw:i:1}"
    if [[ -n "$quote" ]]; then
      if [[ "$ch" == "$quote" ]]; then
        quote=""; state=after_item
        if ! tool_name_valid "$item"; then
          TOOLS_ERROR="invalid tool name in $file: expected an executable basename using letters, digits, ., _, +, or -"
          return 2
        fi
        parsed+=("$item"); item=""
      elif [[ "$ch" == $'\\' && "$quote" == '"' ]]; then
        i=$((i + 1)); [[ "$i" -lt "${#raw}" ]] || { TOOLS_ERROR="invalid basic-string escape in $file"; return 2; }
        esc="${raw:i:1}"
        case "$esc" in
          b) item+=$'\b' ;; t) item+=$'\t' ;; n) item+=$'\n' ;; f) item+=$'\f' ;; r) item+=$'\r' ;;
          '"') item+='"' ;; $'\\') item+=$'\\' ;;
          u|U)
            if [[ "$esc" == u ]]; then code=4; else code=8; fi
            hex="${raw:i+1:code}"
            [[ "${#hex}" == "$code" && "$hex" =~ ^[0-9A-Fa-f]+$ ]] \
              || { TOOLS_ERROR="invalid Unicode escape in $file"; return 2; }
            i=$((i + code)); code=$((16#$hex))
            [[ "$code" -le 1114111 && !( "$code" -ge 55296 && "$code" -le 57343 ) ]] \
              || { TOOLS_ERROR="invalid Unicode escape in $file"; return 2; }
            if [[ "$code" -le 127 ]]; then
              printf -v decoded '%b' "\\$(printf '%03o' "$code")"
              item+="$decoded"
            else
              item+=$'\200'
            fi
            ;;
          *) TOOLS_ERROR="invalid basic-string escape in $file"; return 2 ;;
        esac
      else
        item+="$ch"
      fi
      continue
    fi
    if [[ "$comment" == 1 ]]; then [[ "$ch" == $'\n' ]] && comment=0; continue; fi
    case "$ch" in
      ' '|$'\t'|$'\r'|$'\n') continue ;;
      '#') comment=1 ;;
      '[') [[ "$state" == expect_open ]] || { TOOLS_ERROR="invalid $requirement tool array in $file"; return 2; }; state=between ;;
      '"'|"'") [[ "$state" == between ]] || { TOOLS_ERROR="invalid $requirement tool array in $file"; return 2; }; quote="$ch"; item="" ;;
      ',') [[ "$state" == after_item ]] || { TOOLS_ERROR="invalid $requirement tool array in $file"; return 2; }; state=between ;;
      ']')
        [[ "$state" == between || "$state" == after_item ]] || { TOOLS_ERROR="invalid $requirement tool array in $file"; return 2; }
        state=complete
        ;;
      *) TOOLS_ERROR="invalid $requirement tool array in $file"; return 2 ;;
    esac
    [[ "$state" == complete ]] && {
      local rest="${raw:i+1}"
      _toml_strip_comment "$rest"; _toml_trim "$TOML_CLEAN"
      [[ -z "$TOML_TRIMMED" ]] || { TOOLS_ERROR="invalid trailing data in $requirement tool array in $file"; return 2; }
      break
    }
  done
  [[ "$state" == complete && -z "$quote" ]] || { TOOLS_ERROR="unterminated $requirement tool array in $file"; return 2; }
  for item in ${parsed[@]+"${parsed[@]}"}; do
    if [[ "$requirement" == required ]]; then
      if _tool_list_contains "$item" ${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}; then
        TOOLS_ERROR="duplicate required tool '$item' in $file"; return 2
      fi
      if _tool_list_contains "$item" ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"}; then
        TOOLS_ERROR="tool '$item' is declared both required and optional in $file"; return 2
      fi
      TOOLS_REQUIRED+=("$item")
    else
      if _tool_list_contains "$item" ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"}; then
        TOOLS_ERROR="duplicate optional tool '$item' in $file"; return 2
      fi
      if _tool_list_contains "$item" ${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}; then
        TOOLS_ERROR="tool '$item' is declared both required and optional in $file"; return 2
      fi
      TOOLS_OPTIONAL+=("$item")
    fi
  done
  return 0
}

tools_locate_config() {
  local dir parent checkout_root=""
  dir="$(pwd -P)" || return 1

  # Find the nearest checkout marker without executing git: `seams tools` is a
  # PATH-presence surface and must not invoke a configured executable merely to
  # locate its config. A directory or file marker covers main checkouts, linked
  # worktrees, and submodules.
  while :; do
    if [[ -d "$dir/.git" || -f "$dir/.git" ]]; then checkout_root="$dir"; break; fi
    [[ "$dir" == / ]] && break
    parent="${dir%/*}"; [[ -n "$parent" ]] || parent=/
    [[ "$parent" != "$dir" ]] || break
    dir="$parent"
  done
  [[ -n "$checkout_root" ]] || return 1

  # Search only within that checkout. In particular, a nested repository with
  # no session config must not inherit an outer repository's explicit tools.
  dir="$(pwd -P)" || return 1
  while :; do
    if [[ -f "$dir/.seams/seams.toml" ]]; then printf '%s/.seams/seams.toml' "$dir"; return 0; fi
    [[ "$dir" == "$checkout_root" ]] && break
    parent="${dir%/*}"; [[ -n "$parent" ]] || parent=/
    [[ "$parent" != "$dir" ]] || break
    dir="$parent"
  done
  return 1
}

tools_load_file_path_only_fallback() {
  local file="$1" line clean section="" key rhs path pending_key="" pending_raw="" other_pending=0 state seen_tools=0 seen_required=0 seen_optional=0 array_table=0
  local -a seen_keys=() seen_tables=()
  TOOLS_REQUIRED=(); TOOLS_OPTIONAL=(); TOOLS_ERROR=""; TOOLS_HAS_TABLE=0
  [[ -f "$file" && -r "$file" ]] || { TOOLS_ERROR="session config not found or unreadable: $file"; return 2; }
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ -n "$pending_key" ]]; then
      pending_raw+=$'\n'"$line"
      state=0; _toml_array_state "$pending_raw" || state=$?
      [[ "$state" == 1 ]] && continue
      [[ "$state" == 0 ]] || { TOOLS_ERROR="malformed TOML in $file"; return 2; }
      _tools_parse_raw_array "$pending_raw" "$pending_key" "$file" || return $?
      pending_key=""; pending_raw=""
      continue
    fi
    if [[ "$other_pending" == 1 ]]; then
      pending_raw+=$'\n'"$line"
      state=0; _toml_array_state "$pending_raw" || state=$?
      [[ "$state" == 1 ]] && continue
      [[ "$state" == 0 ]] || { TOOLS_ERROR="malformed TOML in $file"; return 2; }
      other_pending=0; pending_raw=""
      continue
    fi

    _toml_strip_comment "$line"; _toml_trim "$TOML_CLEAN"; clean="$TOML_TRIMMED"
    [[ -n "$clean" ]] || continue
    if [[ "$clean" == \[* ]]; then
      array_table=0
      if [[ "$clean" =~ ^\[\[([^][]+)\]\]$ ]]; then section="${BASH_REMATCH[1]}"; array_table=1
      elif [[ "$clean" =~ ^\[([^][]+)\]$ ]]; then section="${BASH_REMATCH[1]}"
      else TOOLS_ERROR="malformed TOML table in $file"; return 2
      fi
      _toml_trim "$section"; section="$TOML_TRIMMED"
      if [[ "$array_table" == 0 ]]; then
        _tool_list_contains "$section" ${seen_tables[@]+"${seen_tables[@]}"} \
          && { TOOLS_ERROR="duplicate TOML table [$section] in $file"; return 2; }
        seen_tables+=("$section")
      fi
      if [[ "$array_table" == 1 && ( "$section" == tools || "$section" == tools.* ) ]]; then
        TOOLS_ERROR="invalid [tools] in $file: tools must be a table, not an array of tables"; return 2
      elif [[ "$section" == tools ]]; then
        [[ "$seen_tools" == 0 ]] || { TOOLS_ERROR="duplicate [tools] table in $file"; return 2; }
        seen_tools=1; TOOLS_HAS_TABLE=1
      elif [[ "$section" == tools.* ]]; then
        TOOLS_ERROR="invalid [tools] in $file: nested tool tables are not allowed"; return 2
      fi
      continue
    fi
    [[ "$clean" == *=* ]] || { TOOLS_ERROR="malformed TOML in $file"; return 2; }
    key="${clean%%=*}"; rhs="${clean#*=}"; _toml_trim "$key"; key="$TOML_TRIMMED"; _toml_trim "$rhs"; rhs="$TOML_TRIMMED"
    [[ -n "$key" && -n "$rhs" ]] || { TOOLS_ERROR="malformed TOML assignment in $file"; return 2; }
    path="${section:+$section.}$key"
    _tool_list_contains "$path" ${seen_keys[@]+"${seen_keys[@]}"} \
      && { TOOLS_ERROR="duplicate TOML key '$path' in $file"; return 2; }
    seen_keys+=("$path")
    if [[ "$section" == tools ]]; then
      case "$key" in
        required) [[ "$seen_required" == 0 ]] || { TOOLS_ERROR="duplicate required key in [tools] in $file"; return 2; }; seen_required=1 ;;
        optional) [[ "$seen_optional" == 0 ]] || { TOOLS_ERROR="duplicate optional key in [tools] in $file"; return 2; }; seen_optional=1 ;;
        *) TOOLS_ERROR="invalid [tools] key '$key' in $file"; return 2 ;;
      esac
      [[ "$rhs" == \[* ]] || { TOOLS_ERROR="invalid [tools] in $file: $key must be an array of strings"; return 2; }
      state=0; _toml_array_state "$rhs" || state=$?
      if [[ "$state" == 1 ]]; then pending_key="$key"; pending_raw="$rhs"; continue; fi
      [[ "$state" == 0 ]] || { TOOLS_ERROR="malformed $key tool array in $file"; return 2; }
      _tools_parse_raw_array "$rhs" "$key" "$file" || return $?
    elif [[ "$key" == tools.* ]]; then
      TOOLS_ERROR="invalid tools declaration outside [tools] in $file"; return 2
    elif [[ "$rhs" == \[* ]]; then
      state=0; _toml_array_state "$rhs" || state=$?
      if [[ "$state" == 1 ]]; then other_pending=1; pending_raw="$rhs"; continue; fi
      [[ "$state" == 0 ]] || { TOOLS_ERROR="malformed TOML in $file"; return 2; }
    elif ! _toml_scalar_valid "$rhs"; then
      TOOLS_ERROR="malformed TOML value in $file"; return 2
    fi
  done < "$file"
  [[ -z "$pending_key" && "$other_pending" == 0 ]] || { TOOLS_ERROR="malformed TOML in $file"; return 2; }
  return 0
}

# `seams tools` cannot use yq, Python, or any other parser executable: any of
# them may itself be a configured tool, and this read surface promises PATH
# lookup only. Keep parsing inside the current Bash process.
tools_load_file_path_only() {
  local file="$1"
  [[ -f "$file" && -r "$file" ]] || { TOOLS_ERROR="session config not found or unreadable: $file"; return 2; }
  tools_load_file_path_only_fallback "$file"
}

_json_quote() {
  local s="$1" ch code i
  printf '"'
  for ((i=0; i<${#s}; i++)); do
    ch="${s:i:1}"
    case "$ch" in
      '"') printf '\\"' ;;
      '\\') printf '\\\\' ;;
      $'\b') printf '\\b' ;;
      $'\f') printf '\\f' ;;
      $'\n') printf '\\n' ;;
      $'\r') printf '\\r' ;;
      $'\t') printf '\\t' ;;
      *)
        printf -v code '%d' "'$ch"
        if [[ "$code" -lt 32 ]]; then printf '\\u%04x' "$code"; else printf '%s' "$ch"; fi
        ;;
    esac
  done
  printf '"'
}

_tools_lines() {
  local item
  for item in "$@"; do printf '%s\n' "$item"; done
}

# Write complete tools arrays through a same-directory temporary file. Callers
# skip this helper when no semantic change is needed, preserving byte identity.
tools_write_arrays() {
  local file="$1"; shift
  local req_count="$1"; shift
  local -a req=() opt=()
  local i tmp req_lines opt_lines
  for ((i=0; i<req_count; i++)); do req+=("$1"); shift; done
  opt=("$@")
  tmp="$(mktemp "${file}.tmp.XXXXXX")" || { TOOLS_ERROR="could not create an atomic tools update beside $file"; return 1; }
  if ! cp -p "$file" "$tmp"; then rm -f "$tmp"; TOOLS_ERROR="could not stage tools update for $file"; return 1; fi
  req_lines="$(_tools_lines ${req[@]+"${req[@]}"})"
  opt_lines="$(_tools_lines ${opt[@]+"${opt[@]}"})"
  if ! REQUIRED_TOOLS="$req_lines" OPTIONAL_TOOLS="$opt_lines" \
    yq -p toml -o toml -i \
      '.tools.required = (strenv(REQUIRED_TOOLS) | split("\n") | map(select(length > 0))) |
       .tools.optional = (strenv(OPTIONAL_TOOLS) | split("\n") | map(select(length > 0)))' \
      "$tmp" >/dev/null 2>&1; then
    rm -f "$tmp"; TOOLS_ERROR="could not encode tools update for $file"; return 1
  fi
  if ! tools_load_file "$tmp"; then
    rm -f "$tmp"; return 1
  fi
  if ! mv "$tmp" "$file"; then rm -f "$tmp"; TOOLS_ERROR="could not install tools update for $file"; return 1; fi
  return 0
}

TOOL_LOCK_DIR=""
tool_lock_acquire() {
  local file="$1" lock owner attempt
  lock="${file}.tools.lock"
  TOOL_LOCK_DIR=""
  for ((attempt=0; attempt<400; attempt++)); do
    if mkdir "$lock" 2>/dev/null; then
      printf '%s\n' "$$" >"$lock/pid"
      TOOL_LOCK_DIR="$lock"
      return 0
    fi
    owner=""; [[ -r "$lock/pid" ]] && IFS= read -r owner <"$lock/pid" || true
    if [[ "$owner" =~ ^[0-9]+$ ]] && ! kill -0 "$owner" 2>/dev/null; then
      rm -rf "$lock" 2>/dev/null || true
      continue
    fi
    sleep 0.01
  done
  TOOLS_ERROR="timed out waiting for concurrent tools update: $file"
  return 1
}

tool_lock_release() {
  [[ -n "$TOOL_LOCK_DIR" ]] && rm -rf "$TOOL_LOCK_DIR" 2>/dev/null || true
  TOOL_LOCK_DIR=""
}

# Merge only [tools] from a custom config's seams.toml. Destination entries win
# by position, same-class overlap is deduplicated, and classification conflicts
# fail instead of silently changing requiredness.
_merge_tools_config_locked() {
  local dest="$1" source="$2" item changed=0
  local -a dest_req=() dest_opt=() src_req=() src_opt=() merged_req=() merged_opt=()
  tools_load_file "$dest" || return $?
  dest_req=(${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}); dest_opt=(${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"})
  tools_load_file "$source" || return $?
  [[ "$TOOLS_HAS_TABLE" == 1 ]] || return 0
  src_req=(${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}); src_opt=(${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"})
  merged_req=(${dest_req[@]+"${dest_req[@]}"}); merged_opt=(${dest_opt[@]+"${dest_opt[@]}"})

  for item in ${src_req[@]+"${src_req[@]}"}; do
    if _tool_list_contains "$item" ${merged_opt[@]+"${merged_opt[@]}"}; then
      TOOLS_ERROR="tool '$item' is required by $source but optional in $dest"
      return 2
    fi
    if ! _tool_list_contains "$item" ${merged_req[@]+"${merged_req[@]}"}; then merged_req+=("$item"); changed=1; fi
  done
  for item in ${src_opt[@]+"${src_opt[@]}"}; do
    if _tool_list_contains "$item" ${merged_req[@]+"${merged_req[@]}"}; then
      TOOLS_ERROR="tool '$item' is optional in $source but required in $dest"
      return 2
    fi
    if ! _tool_list_contains "$item" ${merged_opt[@]+"${merged_opt[@]}"}; then merged_opt+=("$item"); changed=1; fi
  done
  [[ "$changed" == 1 ]] || return 0
  tools_write_arrays "$dest" "${#merged_req[@]}" ${merged_req[@]+"${merged_req[@]}"} ${merged_opt[@]+"${merged_opt[@]}"}
}

merge_tools_config() {
  local dest="$1" source="$2" rc=0
  tool_lock_acquire "$dest" || return 1
  _merge_tools_config_locked "$dest" "$source" || rc=$?
  tool_lock_release
  return "$rc"
}

# `seams` is the one baseline capability. Keep it first and required so every
# coordinator can pass that availability nudge to every specialist; all other
# tools remain explicit additions from hooks or custom config. Older sessions
# that registered seams as optional are migrated to the baseline classification.
_ensure_baseline_tool_locked() {
  local cf="$1" item changed=0
  local -a required=(seams) optional=()
  tools_load_file "$cf" || return $?
  if _tool_list_contains seams ${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}; then
    required=(${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"})
  else
    required+=(${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}); changed=1
  fi
  for item in ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"}; do
    if [[ "$item" == seams ]]; then changed=1; else optional+=("$item"); fi
  done
  [[ "$changed" == 1 ]] || return 0
  tools_write_arrays "$cf" "${#required[@]}" \
    ${required[@]+"${required[@]}"} ${optional[@]+"${optional[@]}"}
}

ensure_baseline_tool() {
  local cf="$1" rc=0
  tool_lock_acquire "$cf" || return 1
  _ensure_baseline_tool_locked "$cf" || rc=$?
  tool_lock_release
  return "$rc"
}

# Default optional tools every session declares at setup. These are the
# external executables the shipped agent prompts lean on: `discuss` conducts
# every human gate (plan/report approvals record discuss-session sources),
# `gh` powers the handoff resolver, PR creation, ci-watch, and pr-feedback.
# Seeding is idempotent via the same add path as `seams tool add` (a name
# already in required or optional is left alone); a config profile's own
# [tools] merge runs first and wins. Note: re-running setup re-seeds these —
# a project that genuinely lacks one should leave it unconfigured on PATH
# (tools snapshots report availability, they do not gate).
SEAMS_DEFAULT_OPTIONAL_TOOLS=(discuss gh)

seed_default_optional_tools() {
  local cf="$1" name rc=0
  tool_lock_acquire "$cf" || return 1
  for name in "${SEAMS_DEFAULT_OPTIONAL_TOOLS[@]}"; do
    _tool_add_locked "$cf" "$name" || { rc=$?; break; }
  done
  tool_lock_release
  return "$rc"
}

_tools_error_packet() {
  local json="$1" code="$2" message="$3"
  if [[ "$json" == 1 ]]; then
    printf '{"schema":"seams.tools.v1","ok":false,"error":{"code":'
    _json_quote "$code"
    printf ',"message":'
    _json_quote "$message"
    printf '}}\n'
  else
    printf '# SEAMS Tools\nERROR: %s\n' "$message"
  fi
}

_tools_help() {
  cat <<'EOF'
Usage: seams tools [--json]

Print the required SEAMS CLI and configured external executables found on PATH.
This performs PATH lookup only; it never invokes a tool or checks auth, versions,
or network state.
EOF
}

cmd_tools() {
  local json=0 cf item requirement path available required_available=true rc=0
  local missing_text="" i
  local -a names=() requirements=() paths=() statuses=()
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --json) json=1; shift ;;
      -h|--help) _tools_help; return 0 ;;
      *) _tools_error_packet "$json" usage "usage: seams tools [--json]"; return 2 ;;
    esac
  done
  if ! cf="$(tools_locate_config)"; then
    cf="$(pwd -P)/.seams/seams.toml"
    _tools_error_packet "$json" not_setup "session config not found: $cf"
    return 2
  fi
  if ! tools_load_file_path_only "$cf"; then
    local code=invalid_config
    [[ -f "$cf" && -r "$cf" ]] || code=not_setup
    _tools_error_packet "$json" "$code" "$TOOLS_ERROR"
    return 2
  fi

  for requirement in required optional; do
    local -a current=()
    if [[ "$requirement" == required ]]; then current=(${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}); else current=(${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"}); fi
    for item in ${current[@]+"${current[@]}"}; do
      path=""; available=false
      # Exactly one lookup per configured name. Requiring an executable regular
      # file path excludes shell functions, aliases, keywords, and builtins.
      if path="$(command -v -- "$item" 2>/dev/null)" && [[ -n "$path" && "$path" == */* && -f "$path" && -x "$path" ]]; then
        available=true
      else
        path=""
      fi
      names+=("$item"); requirements+=("$requirement"); paths+=("$path"); statuses+=("$available")
      if [[ "$requirement" == required && "$available" != true ]]; then
        required_available=false; rc=1
        missing_text+="${missing_text:+, }$item"
      fi
    done
  done

  if [[ "$json" == 1 ]]; then
    printf '{"schema":"seams.tools.v1","ok":true,"required_available":%s,"tools":[' "$required_available"
    for ((i=0; i<${#names[@]}; i++)); do
      [[ "$i" -gt 0 ]] && printf ','
      printf '{"name":'; _json_quote "${names[$i]}"
      printf ',"requirement":'; _json_quote "${requirements[$i]}"
      printf ',"available":%s,"path":' "${statuses[$i]}"
      if [[ "${statuses[$i]}" == true ]]; then _json_quote "${paths[$i]}"; else printf 'null'; fi
      printf '}'
    done
    printf '],"missing_required":['
    local missing_i=0
    for ((i=0; i<${#names[@]}; i++)); do
      [[ "${requirements[$i]}" == required && "${statuses[$i]}" != true ]] || continue
      [[ "$missing_i" -gt 0 ]] && printf ','
      _json_quote "${names[$i]}"; missing_i=$((missing_i + 1))
    done
    printf ']}\n'
    return "$rc"
  fi

  printf '# SEAMS Tools\n'
  printf 'scope: PATH-only snapshot; no auth, version, or network checks\n'
  if [[ "${#names[@]}" -eq 0 ]]; then
    printf 'No tools configured.\n'
    return 0
  fi
  [[ -n "$missing_text" ]] && printf 'Missing required: %s\n' "$missing_text"
  for requirement in required optional; do
    [[ "$requirement" == required ]] && printf '\n## Required\n' || printf '\n## Optional\n'
    local shown=0
    for ((i=0; i<${#names[@]}; i++)); do
      [[ "${requirements[$i]}" == "$requirement" ]] || continue
      shown=1
      if [[ "${statuses[$i]}" == true ]]; then
        printf '%s: available %s\n' "${names[$i]}" "${paths[$i]}"
      else
        printf '%s: unavailable\n' "${names[$i]}"
      fi
    done
    [[ "$shown" == 1 ]] || printf '(none)\n'
  done
  return "$rc"
}

_tool_help() {
  cat <<'EOF'
Usage: seams tool add <name>

Idempotently add one validated executable basename to [tools].optional.
`seams` is baseline required; other required tools come from custom config.
EOF
}

_tool_add_locked() {
  local cf="$1" name="$2"
  if ! tools_load_file "$cf"; then return 2; fi
  if _tool_list_contains "$name" ${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"}; then
    TOOL_ADD_RESULT=required
    return 0
  fi
  if _tool_list_contains "$name" ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"}; then
    TOOL_ADD_RESULT=optional
    return 0
  fi
  TOOLS_OPTIONAL+=("$name")
  tools_write_arrays "$cf" "${#TOOLS_REQUIRED[@]}" \
    ${TOOLS_REQUIRED[@]+"${TOOLS_REQUIRED[@]}"} ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"} \
    || return $?
  TOOL_ADD_RESULT=added
}

cmd_tool() {
  local sub="${1:-}" name="" root cf rc=0
  case "$sub" in
    -h|--help) _tool_help; return 0 ;;
    add)
      shift
      if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then _tool_help; return 0; fi
      [[ "$#" -eq 1 ]] || { log "ERROR: usage: seams tool add <name>"; return 2; }
      name="$1"
      ;;
    "") log "ERROR: usage: seams tool add <name>"; return 2 ;;
    *) log "ERROR: unknown tool subcommand '$sub' (usage: seams tool add <name>)"; return 2 ;;
  esac
  if ! tool_name_valid "$name"; then
    log "ERROR: invalid tool name '$name': expected an executable basename using letters, digits, ., _, +, or -"
    return 2
  fi

  root="$(project_root)"; cf="$root/.seams/seams.toml"
  if [[ ! -f "$cf" || ! -r "$cf" ]]; then log "ERROR: session config not found or unreadable: $cf"; return 2; fi
  TOOL_ADD_RESULT=""
  if ! tool_lock_acquire "$cf"; then log "ERROR: $TOOLS_ERROR"; return 1; fi
  _tool_add_locked "$cf" "$name" || rc=$?
  tool_lock_release
  if [[ "$rc" -ne 0 ]]; then
    log "ERROR: $TOOLS_ERROR"
    [[ "$rc" -eq 2 ]] && return 2
    return 1
  fi
  case "$TOOL_ADD_RESULT" in
    required) log "tool '$name' already configured as required; unchanged" ;;
    optional) log "tool '$name' already configured as optional; unchanged" ;;
    added) log "added optional tool '$name'" ;;
  esac
}

# ── Optional seamsd observability daemon ─────────────────────────────────────
# The shell side intentionally stays dumb: it resolves checkout identity and
# emits bounded best-effort events. The daemon owns inference, retention,
# persistence, and git enrichment. SEAMS_NO_DAEMON and seams.daemon=false are
# hard opt-outs so tests/CI never create a resident user process.
seamsd_path() {
  if [[ -x "$SEAMS_HOME/bin/seamsd" ]]; then printf '%s' "$SEAMS_HOME/bin/seamsd"
  else command -v seamsd 2>/dev/null || return 1
  fi
}

daemon_allowed() {
  local root="${1:-}" enabled="true"
  [[ -z "${SEAMS_NO_DAEMON:-}" ]] || return 1
  seamsd_path >/dev/null || return 1
  if [[ -n "$root" && -f "$root/.seams/seams.toml" ]]; then
    # A malformed/unreadable config must fail closed: an explicit opt-out may
    # be present even when an unrelated TOML line is broken.
    enabled="$(yq -p toml -oy -r '.seams.daemon' "$root/.seams/seams.toml" 2>/dev/null)" || return 1
  fi
  case "$(printf '%s' "$enabled" | tr '[:upper:]' '[:lower:]')" in 0|false|no|off) return 1 ;; esac
  return 0
}

daemon_main_root() {
  local root="$1" common
  common="$(git -C "$root" rev-parse --git-common-dir 2>/dev/null || true)"
  [[ -n "$common" ]] || { printf '%s' "$root"; return 0; }
  case "$common" in /*) : ;; *) common="$root/$common" ;; esac
  common="$(cd "$common" 2>/dev/null && pwd -P || true)"
  [[ -n "$common" ]] && dirname "$common" || printf '%s' "$root"
}

daemon_snapshot() {
  local root="$1" state_json progress_json
  state_json="$(cd "$root" && run_state --json 2>/dev/null || printf '{}')"
  progress_json="$(cd "$root" && cmd_progress --json 2>/dev/null || printf '{}')"
  STATE_JSON="$state_json" PROGRESS_JSON="$progress_json" yq -n -o json -I0 \
    '(strenv(STATE_JSON) | from_json) * {"progress":(strenv(PROGRESS_JSON) | from_json),"seams":(strenv(PROGRESS_JSON) | from_json | .seams)}' \
    2>/dev/null || printf '%s' "$state_json"
}

# daemon_publish <kind> <project_root> <event> <seam> <detail-json> <async|sync>
# The master plan's front-matter title, memoized per process and per root. It is
# lane metadata like the project name, not event detail: a lane must be able to
# show what the session is *for* even when the only traffic is command
# heartbeats, whose payload carries no state snapshot.
DAEMON_PLAN_TITLE_ROOT=""
DAEMON_PLAN_TITLE=""
daemon_plan_title() {
  local root="$1" plan
  if [[ "$root" != "$DAEMON_PLAN_TITLE_ROOT" ]]; then
    DAEMON_PLAN_TITLE_ROOT="$root"
    DAEMON_PLAN_TITLE=""
    plan="$(seams_plan_path "$root" 2>/dev/null || true)"
    [[ -n "$plan" && -f "$root/$plan" ]] && DAEMON_PLAN_TITLE="$(fm_get "$root/$plan" '.title' 2>/dev/null || true)"
  fi
  printf '%s' "$DAEMON_PLAN_TITLE"
}

daemon_publish() {
  local kind="$1" root="$2" event="${3:-}" seam="${4:-}" detail="${5:-}" mode="${6:-async}"
  [[ -n "$detail" ]] || detail='{}'
  daemon_allowed "$root" || return 0
  local main name payload version daemon_bin title; main="$(daemon_main_root "$root")"; name="$(basename "$main")"
  version="$(version_string 2>/dev/null || true)"; daemon_bin="$(seamsd_path)"
  title="$(daemon_plan_title "$root" 2>/dev/null || true)"
  payload="$(EVENT="$event" DETAIL="$detail" yq -n -o json -I0 \
    '{"event":strenv(EVENT)} * (strenv(DETAIL) | from_json)' 2>/dev/null || printf '{"event":"%s"}' "$event")"
  local -a pub=("$daemon_bin" publish --project "$root" --main-root "$main" --project-name "$name" \
    --seams-version "$version" --event "$kind" --json "$payload")
  [[ -n "$title" ]] && pub+=(--plan-title "$title")
  [[ -n "$seam" ]] && pub+=(--seam "$seam")
  [[ "$kind" == "command" ]] && pub+=(--command "$event" --agent "${AGENT:-}")
  if [[ "$mode" == "sync" ]]; then
    "${pub[@]}" </dev/null >/dev/null 2>&1 || true
  else
    ( "${pub[@]}" </dev/null >/dev/null 2>&1 || true ) &
  fi
  return 0
}

daemon_auto_start() {
  local root="$1" daemon_bin
  daemon_allowed "$root" || return 0
  daemon_bin="$(seamsd_path)"
  # Serialize start then registration inside the detached helper so the first
  # session_start cannot race runtime-file/port discovery. The coordinator
  # itself proceeds immediately and remains independent of daemon health.
  (
    "$daemon_bin" start </dev/null >/dev/null 2>&1 || exit 0
    local snapshot="{}"
    snapshot="$(daemon_snapshot "$root")"
    daemon_publish hook "$root" session_start "" "$snapshot" sync || true
  ) &
}

cmd_daemon() {
  local daemon_bin; daemon_bin="$(seamsd_path 2>/dev/null || true)"
  [[ -n "$daemon_bin" ]] || die "seamsd is not installed; reinstall SEAMS with Rust/cargo available or build seamsd manually"
  log_invocation_flush 0
  exec "$daemon_bin" "$@"
}

# ── Lifecycle hooks (.seams/hooks.toml) ──────────────────────────────────────
# run_hooks <event> <root> [seam_id] [artifact_rel] [stage]
# Reads [[hook]] entries whose .event matches and runs each entry's `run`
# command list in order, from <root>, with SEAMS_* env.
#
# Output contract: STDOUT is the feedback channel — it is collected into
# HOOKS_FEEDBACK and injected into the output of the seams command that fired
# the event (so a hook can influence the process, e.g. "3GB free — prefer
# incremental builds"). A hook silences or trims itself by piping
# (`... >/dev/null`, `... | tail -1`). STDERR goes only to the logs, so noisy
# tools can't pollute agent context by accident. Injection is capped at the
# last 30 lines per command. A warn-level failure injects a one-line notice so
# the process learns about it instead of it dying silently in a log.
#
# Logging: each fire writes a full transcript (headers, stdout, stderr, exit
# codes) to .seams/hooks/{datetime}-{event}.log, which is then appended to the
# chronological aggregate .seams/hooks.log.
#
# Failure policy per entry: on_fail = "warn" (default: log and continue) or
# "fail" (abort the calling seams command). timeout <secs> is best-effort
# (needs a `timeout` binary). Missing file or no matching entries is a silent
# no-op, so every fire site is safe to hard-code. SEAMS_HOOKS_FILE overrides
# the file location (tests). Callers surface HOOKS_FEEDBACK via
# emit_hooks_feedback (or splice it, e.g. into the coordinator kickoff).
HOOKS_FEEDBACK=""
run_hooks() {
  local event="$1" root="$2" seam_id="${3:-}" artifact="${4:-}" stage="${5:-}"
  local hf="${SEAMS_HOOKS_FILE:-$root/.seams/hooks.toml}"
  HOOKS_FEEDBACK=""

  # Lifecycle events are authoritative daemon milestones even when the project
  # has no user hooks configured. Rich state is computed only here (never by a
  # daemon timer), because `seams state` may intentionally re-bake prompts.
  if [[ "$event" != "session_start" ]] && daemon_allowed "$root"; then
    local snapshot="{}" daemon_kind="hook" daemon_mode="sync"
    snapshot="$(daemon_snapshot "$root")"
    [[ "$event" == "session_done" ]] && daemon_kind="terminal"
    daemon_publish "$daemon_kind" "$root" "$event" "$seam_id" "$snapshot" "$daemon_mode" || true
  fi

  [[ -f "$hf" ]] || return 0
  local matches n i cn j c on_fail tmo rc ts issue out_tmp out_lines
  matches="$(EV="$event" yq -p toml -o json -I0 '[.hook // [] | .[] | select(.event == strenv(EV))]' "$hf" 2>/dev/null || printf '[]')"
  n="$(printf '%s' "$matches" | yq -p json -oy -r 'length' 2>/dev/null || printf 0)"
  [[ "$n" =~ ^[0-9]+$ && "$n" -gt 0 ]] || return 0
  local logf runlog runlog_rel
  logf="$root/.seams/hooks.log"; mkdir -p "$root/.seams/hooks"
  runlog="$root/.seams/hooks/$(date -u +%Y%m%dT%H%M%SZ)-${event}.log"
  runlog_rel="${runlog#"$root"/}"
  issue="$(seams_issue "$root")"
  for ((i=0; i<n; i++)); do
    on_fail="$(printf '%s' "$matches" | yq -p json -oy -r ".[$i].on_fail // \"warn\"")"
    case "$on_fail" in warn|fail) ;; *) log "WARNING: hook[$i] for $event has invalid on_fail '$on_fail'; treating as warn"; on_fail=warn ;; esac
    tmo="$(printf '%s' "$matches" | yq -p json -oy -r ".[$i].timeout // \"\"")"
    cn="$(printf '%s' "$matches" | yq -p json -oy -r ".[$i].run // [] | length")"
    for ((j=0; j<cn; j++)); do
      c="$(printf '%s' "$matches" | yq -p json -oy -r ".[$i].run[$j] // \"\"")"
      [[ -n "$c" ]] || continue
      ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      printf -- '── %s %s: %s\n' "$ts" "$event" "$c" >> "$runlog"
      local -a runner=(bash -c "$c")
      [[ "$tmo" =~ ^[0-9]+$ && "$tmo" -gt 0 ]] && command -v timeout >/dev/null 2>&1 && runner=(timeout "$tmo" bash -c "$c")
      out_tmp="$(mktemp "${TMPDIR:-/tmp}/seams-hook.XXXXXX")" || die "failed to create hook capture buffer"
      if ( cd "$root" && SEAMS_EVENT="$event" SEAMS_ROOT="$root" SEAMS_ISSUE="$issue" \
             SEAMS_SEAM_ID="$seam_id" SEAMS_ARTIFACT="$artifact" SEAMS_STAGE="$stage" \
             "${runner[@]}" ) >"$out_tmp" 2>>"$runlog"; then rc=0; else rc=$?; fi
      cat "$out_tmp" >> "$runlog"
      printf -- '── exit %d\n' "$rc" >> "$runlog"
      if [[ -s "$out_tmp" ]]; then
        out_lines="$(wc -l <"$out_tmp" | tr -d ' ')"
        HOOKS_FEEDBACK+="${HOOKS_FEEDBACK:+$'\n'}── hook ($event): $c"$'\n'
        if [[ "$out_lines" -gt 30 ]]; then
          HOOKS_FEEDBACK+="[showing last 30 of $out_lines lines — full output: $runlog_rel]"$'\n'
        fi
        HOOKS_FEEDBACK+="$(tail -n 30 "$out_tmp")"
      fi
      rm -f "$out_tmp"
      if [[ "$rc" != 0 ]]; then
        if [[ "$on_fail" == "fail" ]]; then
          cat "$runlog" >> "$logf"
          printf '[seams] ERROR: hook failed (event=%s, exit %s, on_fail=fail): %s — see %s\n' \
            "$event" "$rc" "$c" "$runlog_rel" >&2
          return 1
        fi
        log "WARNING: hook failed (event=$event, exit $rc): $c — see $runlog_rel"
        HOOKS_FEEDBACK+="${HOOKS_FEEDBACK:+$'\n'}── hook ($event) FAILED (exit $rc): $c — full output: $runlog_rel"
      fi
    done
  done
  # Mirror the per-fire transcript into the chronological aggregate.
  [[ -f "$runlog" ]] && cat "$runlog" >> "$logf"
  return 0
}

# Print collected hook feedback into the calling command's stdout (no-op when
# the fired hooks produced nothing).
emit_hooks_feedback() {
  [[ -n "${HOOKS_FEEDBACK:-}" ]] && printf '%s\n' "$HOOKS_FEEDBACK"
  return 0
}

setup() (
# Embedded project setup implementation. Invoked via `seams setup`.

usage() {
  cat <<'USAGE'
Usage:
  seams setup [--config <dir>] [--worktree-dir <dir>] [--no-worktree] [-h|--help]

One-time SEAMS setup for a consumer repo (or worktree). This is the escape
hatch for scripts and CI — for interactive use, prefer `seams` directly with
a GitHub URL or a plain-text question; it gathers context first, confirms one
screen, and derives all of these parameters itself.

It creates a local .seams/ in the current checkout and wires it to this seams
project:

  symlinked from the seams template (shared, auto-updating):
    .seams/README.md
    .seams/config/<file>        (per file — see --config; baked into agents)

  real local files (project / checkout specific):
    .seams/seams.toml           (issue/session state + optional [tools] registry)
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
                   extra files in <dir> are linked too. A seams.toml in this dir
                   contributes only its [tools] declarations. Path is relative
                   to the checkout root.
  --worktree-dir <dir>
                   Where to create the session worktree (default: .worktrees).
                   Relative to the main checkout unless it starts with '/'.
  --no-worktree    Skip the worktree prompt; set up in the current checkout.

For a fresh setup on the main checkout, setup offers to create an isolated git
worktree (recommended) and re-roots into it. When --config is omitted, setup
offers docs/seams_config if that dir exists (checkout, then main checkout). If the
chosen config provides setup-hook.sh, it runs last with SEAMS_* env for
project-specific provisioning (DB, build warmup). The hook runs under
`bash -e -o pipefail`, so any failing command inside it fails setup — a hook
cannot swallow a mid-script failure and still report success.

Idempotent: re-running relinks the shared layer and preserves your seams.toml,
project-added tools, and local config overrides.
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
    for f in "$TEMPLATE"/config/*.md "$TEMPLATE"/config/*.toml; do
      [[ -e "$f" ]] || continue
      base="$(basename "$f")"
      [[ "$base" == "seams.toml" ]] && continue   # setup control input; merged into session state below
      if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/$base" ]]; then src="$CONFIG_DIR/$base"; else src="$f"; fi
      link_config_file "$src" "$SEAMS_DIR/config/$base" "config/$base"
    done
  fi
  # Project-only config files that have no template counterpart.
  if [[ -n "$CONFIG_DIR" && -d "$CONFIG_DIR" ]]; then
    for f in "$CONFIG_DIR"/*.md "$CONFIG_DIR"/*.toml; do
      [[ -e "$f" ]] || continue
      base="$(basename "$f")"
      [[ "$base" == "hooks.toml" ]] && continue   # provisioned to .seams/hooks.toml by setup_hooks
      [[ "$base" == "seams.toml" ]] && continue   # setup control input; never linked under .seams/config
      [[ -f "$TEMPLATE/config/$base" ]] && continue
      link_config_file "$f" "$SEAMS_DIR/config/$base" "config/$base"
    done
  fi
}

# Provision .seams/hooks.toml (lifecycle hooks). Precedence: a hooks.toml in
# the project config dir wins and is symlinked (the committed file stays the
# source of truth, like other config); otherwise the template's fully
# commented example file is COPIED as a real, editable local file. An existing
# local file is never clobbered.
setup_hooks() {
  local link="$SEAMS_DIR/hooks.toml"
  if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/hooks.toml" ]]; then
    link_config_file "$CONFIG_DIR/hooks.toml" "$link" "hooks.toml"
  elif [[ -e "$link" || -L "$link" ]]; then
    log "hooks.toml exists; leaving as-is"
  elif [[ -f "$TEMPLATE/hooks.toml" ]]; then
    cp "$TEMPLATE/hooks.toml" "$link"
    log "copied hooks.toml template (all hooks commented out — edit .seams/hooks.toml to enable)"
  fi
}

# Bake the self-contained agents into .pi/agents: render each built agent
# (shared partials already inlined) with this project's config inlined. Real
# files, not symlinks, so the coordinator's Agent tool loads them directly.
setup_pi_agents() {
  # Shipped saved workflows install independently of the agent build dir.
  if [[ -d "$SEAMS_HOME/template/workflows" ]]; then
    log "installing saved workflows -> .pi/workflows/saved"
    bake_workflows "$SEAMS_HOME/template/workflows" "$ROOT/.pi/workflows/saved"
    git_local_ignore "/.pi/workflows"
  fi
  local build_dir="$SEAMS_HOME/build/pi/agents"
  if [[ ! -d "$build_dir" ]]; then
    log "no built agents at $build_dir; run build.sh in the seams clone (or reinstall), then 'seams build'"
    return
  fi
  log "baking .pi/agents from $build_dir (+ project config)"
  bake_agents "$build_dir" "$ROOT/.pi/agents" "$SEAMS_DIR/config"
  git_local_ignore "/.pi/agents"
}

# Ensure the required pi-subagents fork ref is installed so the coordinator has
# the compatible `Agent` tool used by the baked prompts. Installs project-local
# (.pi/settings.json in the checkout root); an exact user-wide install also
# satisfies the requirement. A different ref is replaced project-locally, which
# overrides the stale user/project package without mutating user settings.
# Idempotent; never fatal (the coordinator will hard-fail later with a clear
# message if the tool is genuinely missing).
# The session-roll extension ships with SEAMS itself, so it installs from the
# local $SEAMS_HOME rather than a remote source. Project-local (-l) like
# pi-subagents: it is only meaningful inside a SEAMS checkout.
setup_session_roll_extension() {
  if [[ -n "${SEAMS_SKIP_PI_EXTENSION:-}" ]]; then
    log "SEAMS_SKIP_PI_EXTENSION set; skipping session-roll install"
    return 0
  fi
  local src="$SEAMS_HOME/extension"
  if [[ ! -f "$src/package.json" ]]; then
    log "session-roll extension not found at $src; skipping (roll requires it, 'seams work' still runs single sessions)"
    return 0
  fi
  command -v pi >/dev/null 2>&1 || return 0
  if (cd "$ROOT" && pi list 2>/dev/null) | grep -Fqi -- "pi-seams-session-roll"; then
    log "session-roll extension already installed"
    return 0
  fi
  log "installing session-roll extension (project-local): $src"
  if (cd "$ROOT" && pi install -l "$src" >&2); then
    log "installed session-roll extension"
    git_local_ignore "/.pi/settings.json"
  else
    log "WARNING: failed to install the session-roll extension from $src."
    log "         'seams work' will still run, but sessions will not roll. Install manually:"
    log "           pi install -l $src"
  fi
}

setup_pi_extension() {
  if [[ -n "${SEAMS_SKIP_PI_EXTENSION:-}" ]]; then
    log "SEAMS_SKIP_PI_EXTENSION set; skipping pi-subagents install"
    return 0
  fi
  if ! command -v pi >/dev/null 2>&1; then
    log "pi not on PATH; skipping pi-subagents install (install pi from https://pi.dev, then re-run 'seams setup')"
    return 0
  fi
  if (cd "$ROOT" && pi list 2>/dev/null) | grep -Fqi -- "$PISUBAGENTS_SOURCE"; then
    log "required pi-subagents extension already installed: $PISUBAGENTS_SOURCE"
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

# Auto-detect project config when --config wasn't given. This must happen before
# any fresh worktree/branch creation so a selected seams.toml can be rejected
# without leaving partial Git state behind.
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

# Preflight a selected custom config before the setup point of no return. The
# destination is validated again after any re-root, under the normal merge path.
if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/seams.toml" ]]; then
  tools_load_file "$CONFIG_DIR/seams.toml" || die "$TOOLS_ERROR"
  _tool_list_contains seams ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"} \
    && die "tool 'seams' is a baseline required capability and cannot be optional in $CONFIG_DIR/seams.toml"
fi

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

mkdir -p "$SEAMS_DIR"
git_local_ignore "/.seams/"

# Validate every existing or selected tool declaration before setup writes.
# The later merge reloads both files under its mutation lock.
if [[ -f "$CONFIG_FILE" ]]; then
  tools_load_file "$CONFIG_FILE" || die "$TOOLS_ERROR"
fi
if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/seams.toml" ]]; then
  tools_load_file "$CONFIG_DIR/seams.toml" || die "$TOOLS_ERROR"
  _tool_list_contains seams ${TOOLS_OPTIONAL[@]+"${TOOLS_OPTIONAL[@]}"} \
    && die "tool 'seams' is a baseline required capability and cannot be optional in $CONFIG_DIR/seams.toml"
fi

# ── seams.toml (real local file in the final root) ───────────────────────────
# Seed identity before either setup hook fires. Hooks may safely use the public
# `seams tool add` facade against the final checkout.
upsert_toml_string issue "$ISSUE" "$CONFIG_FILE"
upsert_toml_string branch_prefix "$PREFIX" "$CONFIG_FILE"
[[ -n "$PLAN" ]] && upsert_toml_string plan "$PLAN" "$CONFIG_FILE"
ensure_baseline_tool "$CONFIG_FILE" || die "could not seed required seams tool: $TOOLS_ERROR"
if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/seams.toml" ]]; then
  merge_tools_config "$CONFIG_FILE" "$CONFIG_DIR/seams.toml" \
    || die "could not merge tools from $CONFIG_DIR/seams.toml: $TOOLS_ERROR"
fi
seed_default_optional_tools "$CONFIG_FILE" || die "could not seed default optional tools: $TOOLS_ERROR"
log "issue=$ISSUE  branch_prefix=$PREFIX${PLAN:+  plan=$PLAN}"

mkdir -p "$SEAMS_DIR/$ISSUE"

# Setup hooks use the literal public command even when setup itself was invoked
# as `bash /path/bin/seams.sh setup` and no installed launcher is on PATH.
SETUP_TOOL_BIN="$(mktemp -d "${TMPDIR:-/tmp}/seams-setup-bin.XXXXXX")" \
  || die "could not create setup tool launcher"
setup_launcher_cleanup() { [[ -n "${SETUP_TOOL_BIN:-}" ]] && rm -rf "$SETUP_TOOL_BIN"; SETUP_TOOL_BIN=""; }
trap setup_launcher_cleanup EXIT
ln -s "$SEAMS_HOME/bin/seams.sh" "$SETUP_TOOL_BIN/seams" \
  || die "could not create setup tool launcher"
SETUP_PATH="$SETUP_TOOL_BIN:$PATH"

# ── Shared layer (symlinks) ──────────────────────────────────────────────────
# Shared methodology docs are baked into the agents at build time, so only the
# project README and the overridable config files are linked here.
link_shared "$TEMPLATE/README.md" "$SEAMS_DIR/README.md" "README.md"
setup_config
setup_hooks
PATH="$SETUP_PATH" run_hooks setup_start "$ROOT"
emit_hooks_feedback
setup_pi_agents
setup_pi_extension
setup_session_roll_extension

# ── Project setup hook (last; fatal on failure) ──────────────────────────────
# A consumer repo may provide <config dir>/setup-hook.sh for project-specific
# provisioning (DB, env, build warmup). It runs with SEAMS_* env and must exit 0
# — a failure means setup is incomplete, so it fails setup. The hook is forced
# into strict mode (bash -e -o pipefail) so an internal command failure (e.g.
# a disk-full build step) propagates instead of the hook printing a final
# "done" line and masking it (observed live: gh-1047 warmup logged 6× ENOSPC
# yet exited 0).
if [[ -n "$CONFIG_DIR" && -f "$CONFIG_DIR/setup-hook.sh" ]]; then
  log "running project setup hook (strict mode): $CONFIG_DIR/setup-hook.sh"
  ( cd "$ROOT" && \
    PATH="$SETUP_PATH" \
    SEAMS_ROOT="$ROOT" SEAMS_MAIN="$MAIN" SEAMS_DIR="$SEAMS_DIR" \
    SEAMS_ISSUE="$ISSUE" SEAMS_BRANCH_PREFIX="$PREFIX" SEAMS_PLAN="$PLAN" \
    SEAMS_IS_WORKTREE="$IS_WORKTREE" SEAMS_WORKTREE_DIR="$WORKTREE_DIR" \
    SEAMS_CONFIG_DIR="$CONFIG_DIR" \
      bash -e -o pipefail "$CONFIG_DIR/setup-hook.sh" ) \
        || die "project setup hook failed (setup is incomplete): $CONFIG_DIR/setup-hook.sh"
  log "project setup hook complete"
fi

PATH="$SETUP_PATH" run_hooks setup_complete "$ROOT"
emit_hooks_feedback

wf="master-plan-first"; [[ -n "$PLAN" && -f "$(absolute_git_path "$ROOT" "$PLAN")" ]] && wf="existing-plan"
if [[ "$CREATED_WORKTREE" == 1 ]]; then
  log "done. Dropping you into the worktree — run 'seams' to start:"
  log "  $ROOT"
  cd "$ROOT"
  setup_launcher_cleanup
  log_invocation_flush 0   # exec never returns; the CLI's own work succeeded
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
FM_artifact="" FM_issue="" FM_seam_id="" FM_title="" FM_accomplishes="" FM_tier="" FM_seam_kind="" FM_commit_slots=""
FM_requires_human_approval="" FM_next_seam="" FM_verification_summary=""
FM_checklist_ids="" FM_depends_on="" FM_changed_files="" FM_provisional_tier=""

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
  FM_artifact="" FM_issue="" FM_seam_id="" FM_title="" FM_accomplishes="" FM_tier="" FM_seam_kind="" FM_commit_slots=""
  FM_requires_human_approval="" FM_next_seam="" FM_verification_summary=""
  FM_checklist_ids="" FM_depends_on="" FM_changed_files="" FM_provisional_tier=""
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
      artifact|issue|seam_id|title|accomplishes|tier|seam_kind|commit_slots|requires_human_approval|next_seam|verification_summary|provisional_tier)
        _fmv="$val"; _fm_unquote
        printf -v "FM_$key" '%s' "$_fmv"
        ;;
    esac
  done < "$file"
  return 0
}

# ── Single-read seams.toml loader ─────────────────────────────────────────────
# One yq -p toml call fills all TOML_* fields (vs one yq per field).
TOML_ISSUE="" TOML_PLAN="" TOML_PREFIX="" TOML_DONE="" TOML_WORKFLOW="" TOML_REBUILD="" TOML_DAEMON=""
load_toml() {
  local cf="$1/.seams/seams.toml"
  TOML_ISSUE="" TOML_PLAN="" TOML_PREFIX="" TOML_DONE="" TOML_WORKFLOW="" TOML_REBUILD="" TOML_DAEMON=""
  [[ -f "$cf" ]] || return 1
  {
    read -r TOML_ISSUE || true
    read -r TOML_PLAN || true
    read -r TOML_PREFIX || true
    read -r TOML_DONE || true
    read -r TOML_WORKFLOW || true
    read -r TOML_REBUILD || true
    read -r TOML_DAEMON || true
  } < <(yq -p toml -oy -r \
    '(.seams.issue // ""), (.seams.plan // ""), (.seams.branch_prefix // ""), (.seams.done // ""), (.seams.workflow // ""), (.seams.rebuild // ""), ((.seams.daemon | tostring) // "true")' \
    "$cf" 2>/dev/null) || true
  return 0
}

# ── Durable records ledger ────────────────────────────────────────────────────
# Lifecycle truth lives in an append-only JSONL ledger, never in artifact front
# matter or prose. Every record binds the artifact's canonical project-relative
# path and its SHA-256 digest at recording time, so hand-editing an approved
# artifact makes the approval stale and routes the artifact back to review.
records_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/ledger.jsonl' "$d"; return 0; }

# Workflow-run breadcrumbs (#75 R7 v1). D1 decided at implementation time:
# breadcrumbs are a SIBLING append-only log next to the ledger, NOT a
# first-class ledger record type. The stage machine derives artifact legality
# from records/ledger.jsonl (legal_records is a stage×kind matrix and
# artifact_lifecycle folds every ledger row for an artifact), so a run-scoped
# record with no artifact would have to be threaded through every stage's
# legal set and every ledger consumer. A sibling file cannot corrupt
# stage-machine legality by construction; seamsd observes it the same way it
# observes the ledger — through truth, never through the workflow runtime.
workflows_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/workflows.jsonl' "$d"; return 0; }

# Single-slot digest cache: artifact_lifecycle hashes the same file several
# times per seam (stage + completeness checks). Artifact files never change
# within one CLI invocation, so consecutive repeats are safe to memoize.
_DIG_PATH="" _DIG_VAL=""
_BIND_PATH="" _BIND_REVIEW="" _BIND_HUMAN=""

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

# ---------------------------------------------------------------------------
# Tree/diff binding hash (issue #60; shared with the verification packet's
# binding hash, issue #59 — keep this the single implementation).
#
# Two integrity guarantees, two bindings:
#   - execution integrity: `verified` evidence binds the TREE HASH of the
#     staged/cumulative change (the git tree the ledger-resolved reviewable
#     diff produces) — report/plan prose edits never stale executed evidence;
#   - approval integrity: review approvals keep binding the artifact's
#     content digest exactly as before.
#
# staged_tree_hash: the tree `git commit` would create right now (index
# snapshot). Cached per invocation — the CLI never mutates the index. Empty
# on failure (unmerged index, no repo): fail closed.
_TREE_STAGED="" _TREE_STAGED_FOR=""
staged_tree_hash() {
  local root="$1"
  if [[ "$_TREE_STAGED_FOR" != "$root" ]]; then
    _TREE_STAGED_FOR="$root"
    _TREE_STAGED="$(git -C "$root" write-tree 2>/dev/null || true)"
  fi
  printf '%s' "$_TREE_STAGED"
  return 0
}

# commit_tree_hash <root> <sha>: the tree of a recorded commit ('' on failure).
commit_tree_hash() {
  git -C "$1" rev-parse --verify "$2^{tree}" 2>/dev/null || true
  return 0
}

# seam_commit_sha_for <root> <rel>: the seam's recorded FINAL commit SHA,
# resolved across the seam's artifacts (the final commit is recorded on the
# report for implementation seams, on the plan for plan-only seams). Empty
# when the seam has not committed.
seam_commit_sha_for() {
  local root="$1" rel="$2" sha dir seam base cand
  sha="$(artifact_commit_sha "$root" "$rel")"
  if [[ -z "$sha" ]]; then
    base="${rel##*/}"; seam="${base%%-*}"
    if [[ "$seam" =~ ^[0-9]{4}$ ]]; then
      dir="$(artifact_dir "$root")"
      if [[ -n "$dir" && -d "$dir" ]]; then
        for cand in "$(seam_plan_file "$dir" "$seam")" "$(seam_report_file "$dir" "$seam")"; do
          [[ -n "$cand" && "${cand#"$root"/}" != "$rel" ]] || continue
          sha="$(artifact_commit_sha "$root" "${cand#"$root"/}")"
          [[ -n "$sha" ]] && break
        done
      fi
    fi
  fi
  printf '%s' "$sha"
  return 0
}

# seam_tree_hash <root> <rel>: the current binding tree hash for the seam that
# owns <rel>, resolved from the ledger exactly like `seams diff` resolves the
# reviewable diff — the recorded final commit's tree when one exists (identity
# frozen at commit), else the staged index tree. Empty on failure.
seam_tree_hash() {
  local root="$1" rel="$2" sha
  sha="$(seam_commit_sha_for "$root" "$rel")"
  if [[ -n "$sha" ]]; then commit_tree_hash "$root" "$sha"
  else staged_tree_hash "$root"; fi
  return 0
}

# One-pass cached ledger load. LEDGER_TSV rows:
#   artifact<TAB>record<TAB>outcome<TAB>target<TAB>digest<TAB>sha<TAB>source<TAB>slot<TAB>binding_scheme<TAB>binding_digest<TAB>tree_hash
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
    '[.artifact // "-", .record // "-", .outcome // "-", .target // "-", .digest // "-", .sha // "-", .source // "-", .slot // "-", .binding_scheme // "-", .binding_digest // "-", .tree_hash // "-"]' \
    "$lf" 2>/dev/null || true)"
  return 0
}
ledger_invalidate() { LEDGER_LOADED_FOR=""; LEDGER_TSV=""; _DIG_PATH=""; _DIG_VAL=""; _BIND_PATH=""; _BIND_REVIEW=""; _BIND_HUMAN=""; DIGEST_TSV=""; DIGEST_LOADED_FOR=""; _TREE_STAGED=""; _TREE_STAGED_FOR=""; }

# The inline feedback (details) from the most recent changes_requested /
# approved_with_notes record for one artifact. Read straight from the JSONL
# ledger (never the TSV cache) so multiline free text survives intact. Empty
# when no such record carries details.
latest_record_details() {
  local root="$1" rel="$2" lf
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  # `reverse | .[0]` takes the most recent match while staying safe on an empty
  # array (`.[-1]` errors on no match in some yq builds). Always return 0 — this
  # is display-only and must never break its caller (seams state / info run
  # under set -e).
  ART="$rel" yq ea -p json -oy \
    '[.] | map(select(.artifact == strenv(ART) and (.outcome == "changes_requested" or .outcome == "approved_with_notes") and (.details // "") != "")) | reverse | (.[0].details // "")' \
    "$lf" 2>/dev/null || true
}

# The evidence path from the most recent record that carries one (a verified
# outcome with --evidence). Display-only; always returns 0.
latest_record_evidence() {
  local root="$1" rel="$2" lf
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  ART="$rel" yq ea -p json -oy \
    '[.] | map(select(.artifact == strenv(ART) and (.evidence // "") != "")) | reverse | (.[0].evidence // "")' \
    "$lf" 2>/dev/null || true
}

# resolve_artifact_rel <root> <path>: canonicalize a user-supplied artifact
# path to its root-relative form (introspection commands accept any path the
# way `record` does, without record's placement legality).
resolve_artifact_rel() {
  local root="$1" requested="$2" file canonical_root
  file="$(canonical_regular_file "$requested")" || die "artifact must be a regular non-symlink file: $requested"
  canonical_root="$(cd "$root" && pwd -P)"
  case "$file" in
    "$canonical_root"/*) printf '%s' "${file#"$canonical_root"/}" ;;
    *) die "artifact is outside this checkout: $requested" ;;
  esac
}

# seams feedback <artifact> — the FULL review-round history for one artifact,
# oldest first, with each round's verbatim recorded details. `seams state`
# deliberately surfaces only the most recent feedback; a reviewer doing a
# delta re-review needs every prior round (what was found, what was already
# fixed) without re-deriving it — the exact drip-feed gap mined from
# ask.jsonl in issue #7.
cmd_feedback() {
  local requested=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --agent) shift 2 ;;
      -*) die "unknown feedback option: $1" ;;
      *) [[ -z "$requested" ]] || die "feedback takes exactly one artifact"; requested="$1"; shift ;;
    esac
  done
  [[ -n "$requested" ]] || die "usage: seams feedback <artifact>"
  local root rel lf cur rounds n i outcome role target ts source digest details verdicts
  local bscheme bdigest gate_digest artifact_state review_gate="" human_gate="" review_gate_set=0 human_gate_set=0
  root="$(project_root)"
  rel="$(resolve_artifact_rel "$root" "$requested")"
  lf="$(records_ledger "$root")"
  [[ -n "$lf" && -f "$lf" ]] || { printf '# Review history — %s\n\nNo records ledger yet — no review rounds recorded.\n' "$rel"; return 0; }
  cur="$(sha256_file "$root/$rel" 2>/dev/null || true)"
  # Verdict records only, in ledger (chronological) order. Read from the JSONL
  # (never the TSV cache) so multiline details survive verbatim.
  rounds="$(ART="$rel" yq ea -p json -o json -I0 \
    '[.] | map(select(.artifact == strenv(ART) and (.outcome == "approved" or .outcome == "approved_with_notes" or .outcome == "changes_requested" or .outcome == "failed" or .outcome == "cancelled")))' \
    "$lf" 2>/dev/null || printf '[]')"
  n="$(printf '%s' "$rounds" | yq -p json 'length' 2>/dev/null || printf 0)"
  printf '# Review history — %s\n\n' "$rel"
  if [[ "$n" -eq 0 ]]; then printf 'No review rounds recorded.\n'; return 0; fi
  verdicts="$(printf '%s' "$rounds" | yq -p json -oy -r '[.[].outcome] | join(", ")' 2>/dev/null || true)"
  printf 'rounds: %s (%s)\n' "$n" "$verdicts"
  for ((i=0; i<n; i++)); do
    outcome="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].outcome // \"\"")"
    role="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].role // \"\"")"
    target="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].target // \"\"")"
    ts="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].recorded_at // \"\"")"
    source="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].source // \"\"")"
    digest="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].digest // \"\"")"
    bscheme="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].binding_scheme // \"\"")"
    bdigest="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].binding_digest // \"\"")"
    details="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].details // \"\"")"
    if [[ -n "$bscheme" ]]; then
      gate_digest=""
      case "$bscheme" in
        seams-plan-review-v1)
          if [[ "$review_gate_set" == 0 ]]; then review_gate="$(plan_binding_digest "$root/$rel" "$bscheme" 2>/dev/null || true)"; review_gate_set=1; fi
          gate_digest="$review_gate" ;;
        seams-plan-human-v1)
          if [[ "$human_gate_set" == 0 ]]; then human_gate="$(plan_binding_digest "$root/$rel" "$bscheme" 2>/dev/null || true)"; human_gate_set=1; fi
          gate_digest="$human_gate" ;;
      esac
      if [[ -n "$bdigest" && -n "$gate_digest" && "$bdigest" == "$gate_digest" ]]; then artifact_state="current gate contract ($bscheme)"
      else artifact_state="earlier gate contract ($bscheme)"; fi
    elif [[ -n "$digest" && "$digest" == "$cur" ]]; then artifact_state="current bytes"
    else artifact_state="earlier revision"; fi
    printf '\n## Round %d — %s%s (%s, %s)\n' "$((i + 1))" "$outcome" "${target:+ --target $target}" "${role:-?}" "${ts:-?}"
    printf '   source: %s   artifact-at-recording: %s\n' "$source" "$artifact_state"
    if [[ -n "$details" ]]; then printf '%s\n' "$details" | sed 's/^/   /'; else printf '   (no recorded details)\n'; fi
  done
  return 0
}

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
  local root="$1" rel="$2" art record outcome target digest sha source slot _bs _bd
  load_ledger "$root"
  [[ -n "$LEDGER_TSV" ]] || return 0
  while IFS=$'\t' read -r art record outcome target digest sha source slot _bs _bd; do
    if [[ "$art" == "$rel" && "$outcome" == "committed" && ( "$slot" == "-" || -z "$slot" ) ]]; then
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
  local root="$1" rel="$2" record outcome target digest sha source slot bscheme bdigest tree
  LC_SUPERSEDED=0 LC_REVIEW="" LC_REVIEW_DIGEST="" LC_REVIEW_TARGET=""
  LC_REVIEW_BSCHEME="" LC_REVIEW_BDIGEST="" LC_HUMAN_BSCHEME="" LC_HUMAN_BDIGEST=""
  LC_CUR_REVIEW_BINDING="" LC_CUR_HUMAN_BINDING=""
  LC_HUMAN="" LC_HUMAN_DIGEST="" LC_HUMAN_TARGET="" LC_IMPL="" LC_IMPL_DIGEST=""
  LC_IMPL_TREE="" LC_IMPL_AFTER_COMMIT=0 LC_CUR_TREE="" LC_SEAM_COMMIT=""
  LC_COMMITTING_DIGEST="" LC_COMMIT_SHA="" LC_HANDOFF="" LC_CUR_DIGEST="" LC_REOPENED=0
  LC_SLOTS="" LC_SLOT_INTENT="" LC_SLOT_INTENT_DIGEST="" LC_REPAIR=0 LC_REPAIR_FRESH=0 LC_TIER=""
  if [[ -f "$root/$rel" ]]; then
    if [[ "$_DIG_PATH" == "$root/$rel" && -n "$_DIG_VAL" ]]; then LC_CUR_DIGEST="$_DIG_VAL"
    else
      LC_CUR_DIGEST="$(sha256_file "$root/$rel")"
      _DIG_PATH="$root/$rel"; _DIG_VAL="$LC_CUR_DIGEST"
    fi
  fi
  load_ledger "$root"   # cache in the main shell before the subshell read below
  while IFS=$'\t' read -r record outcome target digest sha source slot bscheme bdigest tree; do
    [[ -n "$record" ]] || continue
    [[ "$target" == "-" ]] && target=""
    [[ "$digest" == "-" ]] && digest=""
    [[ "$sha" == "-" ]] && sha=""
    [[ "$slot" == "-" ]] && slot=""
    [[ "$bscheme" == "-" ]] && bscheme=""
    [[ "$bdigest" == "-" ]] && bdigest=""
    [[ "$tree" == "-" ]] && tree=""
    case "$outcome" in
      approved|approved_with_notes)
        case "$record" in
          *_human)
            LC_HUMAN="$outcome"; LC_HUMAN_DIGEST="$digest"; LC_HUMAN_TARGET=""
            LC_HUMAN_BSCHEME="$bscheme"; LC_HUMAN_BDIGEST="$bdigest" ;;
          *)
            if [[ "$LC_REPAIR" == 1 && "$LC_REPAIR_FRESH" == 1 ]]; then
              LC_HUMAN=""; LC_HUMAN_DIGEST=""; LC_HUMAN_TARGET=""
              LC_HUMAN_BSCHEME=""; LC_HUMAN_BDIGEST=""
            fi
            LC_REPAIR=0
            LC_REVIEW="$outcome"; LC_REVIEW_DIGEST="$digest"; LC_REVIEW_TARGET=""
            LC_REVIEW_BSCHEME="$bscheme"; LC_REVIEW_BDIGEST="$bdigest" ;;
        esac ;;
      changes_requested)
        case "$record" in
          *_human)
            LC_HUMAN="$outcome"; LC_HUMAN_DIGEST="$digest"; LC_HUMAN_TARGET="$target"
            LC_HUMAN_BSCHEME=""; LC_HUMAN_BDIGEST="" ;;
          *)
            LC_REVIEW="$outcome"; LC_REVIEW_DIGEST="$digest"; LC_REVIEW_TARGET="$target"
            LC_REVIEW_BSCHEME=""; LC_REVIEW_BDIGEST="" ;;
        esac
        [[ "$target" == "implementation" ]] && { LC_REPAIR=1; LC_REPAIR_FRESH=0; }
        # A change requested against a completed handoff reopens a SHIPPED seam
        # — remember that durably so progress/info can show the rework as
        # post-handoff instead of silently re-listing the seam as in flight.
        [[ "$LC_HANDOFF" == "complete" ]] && LC_REOPENED=1
        LC_HANDOFF="" ;;   # any requested change reopens a completed handoff
      failed|cancelled)
        LC_HUMAN="$outcome"; LC_HUMAN_DIGEST="$digest"; LC_HUMAN_TARGET=""
        LC_HUMAN_BSCHEME=""; LC_HUMAN_BDIGEST="" ;;
      started|verified|recorded)
        LC_IMPL="$outcome"; LC_IMPL_DIGEST="$digest"
        # Execution integrity (issue #60): verified binds the tree hash of the
        # staged/cumulative change, never artifact bytes. A verified recorded
        # AFTER the seam's final commit (post-handoff reopen repair) binds the
        # live staged tree, not the frozen commit tree.
        if [[ "$outcome" == verified ]]; then
          LC_IMPL_TREE="$tree"; LC_REPAIR_FRESH=1
          LC_IMPL_AFTER_COMMIT=0; [[ -n "$LC_COMMIT_SHA" ]] && LC_IMPL_AFTER_COMMIT=1
        else
          LC_IMPL_TREE=""; LC_IMPL_AFTER_COMMIT=0
        fi ;;
      committing)
        if [[ -n "$slot" ]]; then LC_SLOT_INTENT="$slot"; LC_SLOT_INTENT_DIGEST="$digest"
        else LC_COMMITTING_DIGEST="$digest"; fi ;;
      committed)
        if [[ -n "$slot" ]]; then
          lc_slot_recorded "$slot" || LC_SLOTS="${LC_SLOTS:+$LC_SLOTS }$slot=$sha"
          if [[ "$LC_SLOT_INTENT" == "$slot" ]]; then LC_SLOT_INTENT=""; LC_SLOT_INTENT_DIGEST=""; fi
        else
          [[ -z "$LC_COMMIT_SHA" ]] && LC_COMMIT_SHA="$sha"
        fi ;;
      complete) LC_HANDOFF="complete" ;;
      # Tiered ceremony (#63): a recorded tier change overrides the artifact's
      # front-matter tier from that point on. Escalation is free and
      # unilateral; the de-escalation record itself required the human.
      escalated|deescalated) LC_TIER="$target" ;;
      superseded) LC_SUPERSEDED=1 ;;
    esac
  done < <(artifact_record_rows "$root" "$rel")
  # Current binding tree for verified currency: the seam's recorded final
  # commit freezes the tree (shipped seams never go stale as later seams stage
  # work); until then — and for reopen-repair verifieds — the staged index tree
  # is the tree being committed.
  if [[ "$LC_IMPL" == "verified" ]]; then
    if [[ "$LC_IMPL_AFTER_COMMIT" == 1 ]]; then
      LC_CUR_TREE="$(staged_tree_hash "$root")"
    else
      LC_SEAM_COMMIT="$(seam_commit_sha_for "$root" "$rel")"
      if [[ -n "$LC_SEAM_COMMIT" ]]; then LC_CUR_TREE="$(commit_tree_hash "$root" "$LC_SEAM_COMMIT")"
      else LC_CUR_TREE="$(staged_tree_hash "$root")"; fi
    fi
  fi
  if [[ -n "$LC_REVIEW_BSCHEME$LC_HUMAN_BSCHEME" && -f "$root/$rel" ]]; then
    if [[ "$_BIND_PATH" == "$root/$rel" ]]; then
      LC_CUR_REVIEW_BINDING="$_BIND_REVIEW"; LC_CUR_HUMAN_BINDING="$_BIND_HUMAN"
    else
      LC_CUR_REVIEW_BINDING="$(plan_binding_digest "$root/$rel" seams-plan-review-v1 2>/dev/null || true)"
      LC_CUR_HUMAN_BINDING="$(plan_binding_digest "$root/$rel" seams-plan-human-v1 2>/dev/null || true)"
      _BIND_PATH="$root/$rel"; _BIND_REVIEW="$LC_CUR_REVIEW_BINDING"; _BIND_HUMAN="$LC_CUR_HUMAN_BINDING"
    fi
  fi
  return 0
}

lc_current() { [[ -n "$2" && "$2" == "$LC_CUR_DIGEST" && -n "$LC_CUR_DIGEST" ]] && [[ -n "$1" ]]; }
# A recorded gate binding is current only while the recomputed projection of
# the artifact's current bytes matches it. Unknown schemes and uncomputable
# projections compare stale — fail closed.
lc_binding_current() {
  case "$1" in
    seams-plan-review-v1) [[ -n "$2" && -n "$LC_CUR_REVIEW_BINDING" && "$2" == "$LC_CUR_REVIEW_BINDING" ]] ;;
    seams-plan-human-v1)  [[ -n "$2" && -n "$LC_CUR_HUMAN_BINDING"  && "$2" == "$LC_CUR_HUMAN_BINDING"  ]] ;;
    *) return 1 ;;
  esac
}
lc_review_fact_current() { if [[ -n "$LC_REVIEW_BSCHEME" ]]; then lc_binding_current "$LC_REVIEW_BSCHEME" "$LC_REVIEW_BDIGEST"; else lc_current "$LC_REVIEW" "$LC_REVIEW_DIGEST"; fi; }
lc_human_fact_current()  { if [[ -n "$LC_HUMAN_BSCHEME"  ]]; then lc_binding_current "$LC_HUMAN_BSCHEME"  "$LC_HUMAN_BDIGEST";  else lc_current "$LC_HUMAN" "$LC_HUMAN_DIGEST"; fi; }
lc_review_approved_current() { [[ "$LC_REVIEW" == approved || "$LC_REVIEW" == approved_with_notes ]] && lc_review_fact_current; }
lc_review_changes_current()  { [[ "$LC_REVIEW" == changes_requested ]] && lc_current "$LC_REVIEW" "$LC_REVIEW_DIGEST"; }
lc_human_approved_current()  { [[ "$LC_HUMAN" == approved || "$LC_HUMAN" == approved_with_notes ]] && lc_human_fact_current; }
lc_human_changes_current()   { [[ "$LC_HUMAN" == changes_requested ]] && lc_current "$LC_HUMAN" "$LC_HUMAN_DIGEST"; }
lc_human_blocked_current()   { [[ "$LC_HUMAN" == failed || "$LC_HUMAN" == cancelled ]] && lc_current "$LC_HUMAN" "$LC_HUMAN_DIGEST"; }
lc_impl_started_current()    { [[ "$LC_IMPL" == started ]] && lc_current "$LC_IMPL" "$LC_IMPL_DIGEST"; }
# Execution integrity (issue #60): a verified record is current iff its
# recorded tree hash equals the current staged/cumulative tree hash — report
# and plan prose edits have NO effect on verified currency. Migration: legacy
# verified records without a tree hash are stale in flight (one fresh verify
# per in-flight seam at upgrade); once the seam's final commit is recorded the
# pre-split byte-digest rule keeps already-shipped seams intact.
lc_impl_verified_current() {
  [[ "$LC_IMPL" == verified ]] || return 1
  if [[ -n "$LC_IMPL_TREE" ]]; then
    [[ -n "$LC_CUR_TREE" && "$LC_IMPL_TREE" == "$LC_CUR_TREE" ]]
  else
    [[ -n "$LC_SEAM_COMMIT" ]] && lc_current "$LC_IMPL" "$LC_IMPL_DIGEST"
  fi
}
lc_repair_blocked()          { [[ "$LC_REPAIR" == 1 ]] || return 1; [[ "$LC_REPAIR_FRESH" == 0 ]] || ! lc_impl_verified_current; }
lc_committing_current()      { lc_current "x" "$LC_COMMITTING_DIGEST"; }
lc_slot_count() { local entry n=0; for entry in $LC_SLOTS; do n=$((n + 1)); done; printf '%s' "$n"; }
lc_slot_recorded() { local wanted="$1" entry; for entry in $LC_SLOTS; do [[ "$entry" == "$wanted="* ]] && return 0; done; return 1; }
lc_slot_sha() { local wanted="$1" entry; for entry in $LC_SLOTS; do [[ "$entry" == "$wanted="* ]] && { printf '%s' "${entry#*=}"; return 0; }; done; return 1; }
lc_slot_intent_current() { [[ -n "$LC_SLOT_INTENT" ]] && lc_current "x" "$LC_SLOT_INTENT_DIGEST"; }

# Evidence resolves by COVERAGE, not identity (issue #60): the seam's
# execution integrity holds iff SOME verified record on its plan or report
# binds the current seam tree — an FR-15 repair verified on the report keeps
# the seam's support live even though the plan's own (older-tree) verified
# went stale, regardless of run-id vintage. Clobbers the LC_* globals.
seam_verified_current() {
  local root="$1" rel="$2" dir seam base rf
  artifact_lifecycle "$root" "$rel"
  [[ "$LC_IMPL" == "verified" ]] || return 1
  lc_impl_verified_current && return 0
  base="${rel##*/}"; seam="${base%%-*}"
  [[ "$seam" =~ ^[0-9]{4}$ ]] || return 1
  dir="$(artifact_dir "$root")"; [[ -n "$dir" && -d "$dir" ]] || return 1
  rf="$(seam_report_file "$dir" "$seam")"
  [[ -n "$rf" && "${rf#"$root"/}" != "$rel" ]] || return 1
  artifact_lifecycle "$root" "${rf#"$root"/}"
  lc_impl_verified_current && return 0
  # An open FR-15 repair round owns the fresh-verify demand: staging the fix
  # changes the tree (correctly staling the older verifieds), but the seam
  # stays supported so the report routes to implementation_revision — whose
  # gate (lc_repair_blocked) requires the fresh tree-bound verified.
  [[ "$LC_REPAIR" == 1 ]]
}

# seam_verified_for_tree <root> <rel> <tree>: true iff any verified record on
# the seam's plan or report binds exactly <tree> — the commit gate's coverage
# check. Run-id vintage is irrelevant; legacy records (no tree hash) never
# match.
seam_verified_for_tree() {
  local root="$1" rel="$2" want="$3" dir seam base cand r
  [[ -n "$want" ]] || return 1
  local -a rels=("$rel")
  base="${rel##*/}"; seam="${base%%-*}"
  if [[ "$seam" =~ ^[0-9]{4}$ ]]; then
    dir="$(artifact_dir "$root")"
    if [[ -n "$dir" && -d "$dir" ]]; then
      for cand in "$(seam_plan_file "$dir" "$seam")" "$(seam_report_file "$dir" "$seam")"; do
        [[ -n "$cand" && "${cand#"$root"/}" != "$rel" ]] && rels+=("${cand#"$root"/}")
      done
    fi
  fi
  local record outcome target digest sha source slot bscheme bdigest tree
  for r in "${rels[@]}"; do
    while IFS=$'\t' read -r record outcome target digest sha source slot bscheme bdigest tree; do
      [[ "$outcome" == "verified" ]] || continue
      [[ -n "$tree" && "$tree" != "-" && "$tree" == "$want" ]] && return 0
    done < <(artifact_record_rows "$root" "$r")
  done
  return 1
}

# "citation satisfied by run <id>" (issue #60): the newest verified record on
# the seam's plan or report whose tree hash matches the current seam tree.
# Prints the satisfying run-id (evidence basename) or record source; empty
# when no coverage. Display-only; always returns 0.
seam_verified_citation() {
  local root="$1" prel="$2" rrel="$3" want lf out
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  want="$(seam_tree_hash "$root" "${prel:-$rrel}")"; [[ -n "$want" ]] || return 0
  out="$(PREL="$prel" RREL="$rrel" TREE="$want" yq ea -p json -oy -r \
    '[.] | map(select((.artifact == strenv(PREL) or .artifact == strenv(RREL)) and .outcome == "verified" and (.tree_hash // "") == strenv(TREE))) | reverse | (.[0].evidence // .[0].source // "")' \
    "$lf" 2>/dev/null || true)"
  [[ -n "$out" && "$out" != "null" ]] || return 0
  out="${out##*/}"; out="${out%.log}"
  printf '%s' "$out"
  return 0
}

# ── Tiered ceremony (#63): tiers select which stages EXIST ──────────────────
# Single source of truth for the tier → stage-existence/caps matrix. Keep
# every tier-dependent value here, table-driven: #62 (decidable gates) reads
# the round caps and severity-floor strictness from this table, so the
# branches merge cleanly. Tiers drop documents and judgment, never execution
# and records — the t1 floor (ledger records + one executed verification with
# captured evidence) is non-negotiable.
#   t1 fixer:   one-line scope record, no plan doc, no plan review, no report
#               doc, no adversarial pass, no human gate.
#   t2 minimal: brief plan (decidable criteria), 1 plan-review round max,
#               generated report without Human Summary, 1 blockers-only pass,
#               no human gate.
#   t3 full:    full plan, ≤2 review rounds, generated report + hand-authored
#               Human Summary, /discuss human gate.
tier_cap() {
  local tier="$1" key="$2"
  case "$key" in
    plan_doc)          case "$tier" in 1) printf 'none' ;; 2) printf 'brief' ;; *) printf 'full' ;; esac ;;
    plan_rounds_max)   case "$tier" in 1) printf 0 ;; 2) printf 1 ;; *) printf 2 ;; esac ;;
    report_rounds_max) case "$tier" in 1) printf 0 ;; 2) printf 1 ;; *) printf 2 ;; esac ;;
    human_gate)        case "$tier" in 3) printf 1 ;; *) printf 0 ;; esac ;;
    human_summary)     case "$tier" in 3) printf 1 ;; *) printf 0 ;; esac ;;
    *) printf '' ;;
  esac
  return 0
}

# A report may advance only against a live, fully approved, verified
# implementation seam plan (approvals digest-current; verification tree-covered).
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
  seam_verified_current "$root" "$plan_rel"
}
# First matching file or nothing; always returns 0 (glob, not ls, to stay pipefail-safe).
seam_plan_file()   { local m; for m in "$1/$2"-*-plan.md;   do [[ -e "$m" ]] && { printf '%s' "$m"; return 0; }; done; return 0; }
seam_report_file() { local m; for m in "$1/$2"-*-report.md; do [[ -e "$m" ]] && { printf '%s' "$m"; return 0; }; done; return 0; }
seam_scope_file()  { local m; for m in "$1/$2"-*-scope.md;  do [[ -e "$m" ]] && { printf '%s' "$m"; return 0; }; done; return 0; }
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

path_identity() {
  stat -f '%d:%i' "$1" 2>/dev/null || stat -c '%d:%i' "$1" 2>/dev/null
}

file_permission_mode() {
  stat -f '%Lp' "$1" 2>/dev/null || stat -c '%a' "$1" 2>/dev/null
}

# Count exact Planned Commits section headings in the body. This intentionally
# does no row parsing: legacy plans pay only this cheap probe.
plan_slot_heading_count() {
  awk '
    NR == 1 && /^---[[:space:]]*$/ { in_fm = 1; next }
    in_fm && /^---[[:space:]]*$/ { in_fm = 0; next }
    in_fm { next }
    /^## Planned Commits[[:space:]]*$/ { count++ }
    END { print count + 0 }
  ' "$1"
}

# Emit the first Planned Commits table as canonical TSV. Header, separator,
# and data rows all use the same tokenizer; output is buffered until the whole
# section has passed sentinel and framing validation.
plan_slot_table() {
  awk '
    function trim(s) {
      sub(/^[[:space:]]+/, "", s)
      sub(/[[:space:]]+$/, "", s)
      return s
    }
    function tokenize(line, cells, s, n, i) {
      for (i in cells) delete cells[i]
      s = trim(line)
      gsub(/\\[|]/, SOH, s)
      sub(/^\|/, "", s)
      sub(/\|$/, "", s)
      n = split(s, cells, /\|/)
      for (i = 1; i <= n; i++) {
        cells[i] = trim(cells[i])
        gsub(TAB, " ", cells[i])
        if (length(cells[i]) >= 2 && substr(cells[i], 1, 1) == "`" && substr(cells[i], length(cells[i]), 1) == "`") {
          cells[i] = substr(cells[i], 2, length(cells[i]) - 2)
        }
        gsub(SOH, "|", cells[i])
      }
      return n
    }
    BEGIN { SOH = sprintf("%c", 1); TAB = sprintf("%c", 9) }
    NR == 1 && /^---[[:space:]]*$/ { in_fm = 1; next }
    in_fm && /^---[[:space:]]*$/ { in_fm = 0; next }
    in_fm { next }
    !found && /^## Planned Commits[[:space:]]*$/ { found = 1; in_section = 1; next }
    in_section && /^## / { in_section = 0; done = 1; next }
    done || !in_section { next }
    {
      if (index($0, SOH)) control = 1
      section[++section_count] = $0
      if ($0 ~ /^[[:space:]]*\|/) pipe[++pipe_count] = $0
    }
    END {
      if (!found) exit 1
      if (control) exit 3
      if (pipe_count < 2) exit 2

      for (row = 1; row <= pipe_count; row++) {
        count = tokenize(pipe[row], cell)
        if (row == 1) {
          if (count != 4) exit 2
          continue
        }
        if (row == 2) {
          if (count != 4) exit 2
          for (col = 1; col <= 4; col++) {
            if (cell[col] !~ /^:?-+:?$/) exit 2
          }
          continue
        }
        line = cell[1]
        for (col = 2; col <= count; col++) line = line TAB cell[col]
        output = output line "\n"
      }
      printf "%s", output
    }
  ' "$1"
}

# Backstop only. The prompts carry no slot number on purpose: a planner counts
# commits by coherence, not against a target. This ceiling catches a runaway
# slice, and its message nudges toward re-carving without publishing a figure to
# design against.
SLOT_HARD_MAX=10

# Session-roll sentinel (repo-relative). The coordinator's pi session is
# long-lived and grows expensive; the session-roll extension ends it at a safe
# point and `seams work` relaunches. Exit code cannot carry that intent — a
# graceful `ctx.shutdown()` and a human pressing Ctrl+D both exit cleanly — so
# the extension writes this file immediately before requesting shutdown and the
# supervisor consumes it. No sentinel means the human quit: never relaunch.
SEAMS_ROLL_SENTINEL=".seams/.session-roll"
SEAMS_MAX_ROLLS_DEFAULT=25

slots_declared_n() {
  [[ "${1:-}" =~ ^[0-9]+$ ]] && printf '%s' "$((10#$1))" || printf '0'
}

slot_row_from() {
  local table="$1" wanted="$2"
  awk -F '\t' -v wanted="$wanted" '$1 == wanted { print; found=1; exit } END { exit !found }' <<<"$table"
}

slot_row_hash() {
  printf '%s' "$1" | shasum -a 256 | awk '{print $1}'
}

# Emit the plan's v1 approval-binding base projection: original bytes minus
# the commit_slots front-matter line and the single Planned Commits section.
# Any ambiguous framing fails closed rather than guessing which bytes bind.
plan_base_projection() {
  awk '
    NR == 1 { if ($0 !~ /^---[[:space:]]*$/) { bad = 1; exit } fm = 1; print; next }
    fm && /^---[[:space:]]*$/ { fm = 0; fm_closed = 1; print; next }
    fm { if ($0 ~ /^commit_slots:/) { slots++; next } print; next }
    /^## Planned Commits[[:space:]]*$/ { headings++; skip = 1; next }
    skip && /^## / { skip = 0 }
    skip { next }
    { print }
    END { if (bad || !fm_closed || slots != 1 || headings != 1) exit 1 }
  ' "$1"
}

sha256_stdin() { shasum -a 256 | awk '{print $1}'; }

# plan_binding_digest <file> <scheme>: compute one versioned, domain-separated
# gate contract. Unknown schemes and malformed declarations/tables fail closed.
plan_binding_digest() {
  local file="$1" scheme="$2" base base_digest table cmd_hashes cmd
  base="$(plan_base_projection "$file")" || return 1
  base_digest="$(printf '%s' "$base" | sha256_stdin)"
  case "$scheme" in
    seams-plan-human-v1)
      printf '%s\n%s\n' "$scheme" "$base_digest" | sha256_stdin ;;
    seams-plan-review-v1)
      table="$(plan_slot_table "$file")" || return 1
      cmd_hashes="$(awk -F '\t' '{ print $4 }' <<<"$table" \
        | while IFS= read -r cmd; do printf '%s' "$cmd" | sha256_stdin; done \
        | LC_ALL=C sort)"
      printf '%s\n%s\n%s\n' "$scheme" "$base_digest" "$cmd_hashes" | sha256_stdin ;;
    *) return 1 ;;
  esac
}

slot_row_snapshot() {
  local root="$1" rel="$2" slot="$3" lf
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  ART="$rel" SLOT="$slot" yq ea -p json -oy -r \
    '[.] | map(select(.artifact == strenv(ART) and .outcome == "committed" and (.slot // "") == strenv(SLOT))) | (.[0].slot_row // "")' \
    "$lf" 2>/dev/null || true
}

slot_committed_rows() {
  local root="$1" rel="$2" art record outcome target digest sha source slot _bs _bd
  load_ledger "$root"
  [[ -n "$LEDGER_TSV" ]] || return 0
  while IFS=$'\t' read -r art record outcome target digest sha source slot _bs _bd; do
    if [[ "$art" == "$rel" && "$outcome" == "committed" && "$slot" != "-" && -n "$slot" ]]; then
      [[ "$sha" == "-" ]] && sha=""
      printf '%s\t%s\n' "$slot" "$sha"
    fi
  done <<<"$LEDGER_TSV"
  return 0
}

# Display label for the slot loop stages; empty otherwise (legacy surfaces
# then render exactly the raw stage token — byte-compat by construction).
slot_stage_label() {
  case "$STAGE" in
    slot_commit)           printf 'implementing (c%s/c%s committed)' "$SLOT_DONE" "$SLOT_TOTAL" ;;
    slot_commit_reconcile) printf 'implementing (c%s/c%s committed; %s intent pending)' "$SLOT_DONE" "$SLOT_TOTAL" "$SLOT_NEXT" ;;
    implementation_resume)
      if [[ -n "$SLOT_TOTAL" ]]; then printf 'implementing (c%s/c%s committed; final slot %s pending)' "$SLOT_DONE" "$SLOT_TOTAL" "$SLOT_NEXT"; fi ;;
  esac
}

# Evidence path from a slot's committed record ('' if none). Display-only and
# deliberately independent of lifecycle reduction.
slot_evidence_ref() {
  local root="$1" rel="$2" slot="$3" lf
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  ART="$rel" SLOT="$slot" yq ea -p json -oy -r \
    '[.] | map(select(.artifact == strenv(ART) and .outcome == "committed" and (.slot // "") == strenv(SLOT))) | (.[0].evidence // "")' \
    "$lf" 2>/dev/null || true
}

# slot_row_print <indent> <canonical row TSV>: labeled snapshot sublines.
slot_row_print() {
  printf '%s' "$2" | awk -F '\t' -v ind="$1" \
    '{ printf "%sscope:        %s\n%sfiles:        %s\n%sverification: %s\n", ind, $2, ind, $3, ind, $4 }'
}

# ADVISORY. The Planned Commits table is the planner's intent; the ledger
# slot_row snapshot is the record of what actually happened, and it is
# self-contained -- it already carries the row the commit was made against.
# Requiring the two to keep agreeing would freeze intent against the moment of
# most information (an implementer in the code, re-cutting unrecorded slots),
# which is exactly what the plan approval no longer covers. Divergence is
# reported and explained in the seam report, never repaired.
slot_drift_findings() {
  local root="$1" rel="$2" plan_file="$3" table="" slot sha current snapshot
  if table="$(plan_slot_table "$plan_file")"; then :; else table=""; fi
  while IFS=$'\t' read -r slot sha; do
    [[ -n "$slot" ]] || continue
    if current="$(slot_row_from "$table" "$slot" 2>/dev/null)"; then
      snapshot="$(slot_row_snapshot "$root" "$rel" "$slot")"
      if [[ "$current" != "$snapshot" ]]; then
        printf "recorded slot %s's current table row does not match its ledger snapshot\n" "$slot"
      fi
    else
      printf 'recorded slot %s has no row in the current Planned Commits table\n' "$slot"
    fi
  done < <(slot_committed_rows "$root" "$rel")
  return 0
}

# BLOCKING. Declaring fewer slots than are already committed would orphan a
# recorded commit. That is ledger integrity, not intent, so it stays fatal.
slot_floor_findings() {
  local root="$1" rel="$2" slots_n="$3" slot sha count=0
  while IFS=$'\t' read -r slot sha; do
    [[ -n "$slot" ]] || continue
    count=$((count + 1))
  done < <(slot_committed_rows "$root" "$rel")
  if (( slots_n < count + 1 )); then
    printf 'commit_slots: %s is below the floor (%s slots recorded; commit_slots must be >= %s)\n' "$slots_n" "$count" "$((count + 1))"
  fi
  return 0
}

# Only structural invalidity (lint) and the recorded-slot floor may block. Row
# drift is advisory and routes to slot_drift_findings.
slot_block_findings() {
  local root="$1" rel="$2" plan_file="$3" slots_n="$4" lint="" floor=""
  if lint="$(slot_lint_findings "$plan_file")"; then :; fi
  floor="$(slot_floor_findings "$root" "$rel" "$slots_n")"
  { [[ -n "$lint" ]] && printf '%s\n' "$lint"; [[ -n "$floor" ]] && printf '%s\n' "$floor"; } | sed '/^$/d'
  return 0
}

slot_evidence_findings() {
  local snapshot="$1" expected_seam="$2" expected_slot="$3" expected_hash="$4"
  local prefix first raw good exit_value seam_value slot_value hash_value malformed=0 provenance_missing=0
  first="$(sed -n '1p' "$snapshot" 2>/dev/null || true)"
  if [[ "$first" != '# seams verify' ]] || ! grep -q '^# ---$' "$snapshot" 2>/dev/null; then
    printf '%s\n' 'evidence is not a seams verify capture'
    return 0
  fi
  prefix="$(awk '/^# ---$/{found=1; exit} {print} END{exit !found}' "$snapshot" 2>/dev/null || true)"

  raw="$(grep -Ec '^# exit:' <<<"$prefix" || true)"
  good="$(grep -Ec '^# exit:[[:space:]]+[0-9]+ \([0-9]+s\)$' <<<"$prefix" || true)"
  if [[ "$raw" != 1 || "$good" != 1 ]]; then printf "%s\n" "evidence capture header is malformed (expected exactly one well-formed '# exit:' line)"; malformed=1
  else exit_value="$(sed -n 's/^# exit:[[:space:]]*\([0-9][0-9]*\).*/\1/p' <<<"$prefix")"; fi

  raw="$(grep -Ec '^# seam:' <<<"$prefix" || true)"
  good="$(grep -Ec '^# seam:[[:space:]]+[0-9]{4}$' <<<"$prefix" || true)"
  if [[ "$raw" != 1 || "$good" != 1 ]]; then printf "%s\n" "evidence capture header is malformed (expected exactly one well-formed '# seam:' line)"; malformed=1
  else seam_value="$(sed -n 's/^# seam:[[:space:]]*\([0-9][0-9][0-9][0-9]\)$/\1/p' <<<"$prefix")"; fi

  raw="$(grep -Ec '^# slot:' <<<"$prefix" || true)"
  good="$(grep -Ec '^# slot:[[:space:]]+c[1-9][0-9]*$' <<<"$prefix" || true)"
  if [[ "$raw" == 0 ]]; then printf '%s\n' 'evidence capture carries no slot provenance (made without --slot)'; malformed=1; provenance_missing=1
  elif [[ "$raw" != 1 || "$good" != 1 ]]; then printf "%s\n" "evidence capture header is malformed (expected exactly one well-formed '# slot:' line)"; malformed=1
  else slot_value="$(sed -n 's/^# slot:[[:space:]]*\(c[1-9][0-9]*\)$/\1/p' <<<"$prefix")"; fi

  raw="$(grep -Ec '^# slot_row_hash:' <<<"$prefix" || true)"
  good="$(grep -Ec '^# slot_row_hash: [0-9a-f]{64}$' <<<"$prefix" || true)"
  if [[ "$raw" == 0 ]]; then [[ "$provenance_missing" == 1 ]] || printf '%s\n' 'evidence capture carries no slot provenance (made without --slot)'; malformed=1
  elif [[ "$raw" != 1 || "$good" != 1 ]]; then printf "%s\n" "evidence capture header is malformed (expected exactly one well-formed '# slot_row_hash:' line)"; malformed=1
  else hash_value="${prefix##*$'# slot_row_hash: '}"; hash_value="${hash_value%%$'\n'*}"; fi

  [[ "$malformed" == 0 ]] || return 0
  [[ "$exit_value" == 0 ]] || printf 'evidence capture records exit %s, not 0\n' "$exit_value"
  [[ "$seam_value" == "$expected_seam" ]] || printf 'evidence capture is for seam %s, not %s\n' "$seam_value" "$expected_seam"
  [[ "$slot_value" == "$expected_slot" ]] || printf 'evidence capture is for slot %s, not %s\n' "$slot_value" "$expected_slot"
  if [[ "$hash_value" != "$expected_hash" ]]; then
    printf 'evidence slot_row_hash does not match the current row for %s — the row changed since the capture; re-run seams verify --slot %s\n' "$expected_slot" "$expected_slot"
  fi
  return 0
}

verified_evidence_findings() {
  local snapshot="$1" expected_seam="$2"
  local prefix first raw good exit_value seam_value malformed=0
  if grep -Eq '^# (slot|slot_row_hash):' "$snapshot" 2>/dev/null; then
    printf 'evidence carries slot provenance (made with --slot) — slot smoke runs never satisfy the verifier-owned extended pass; re-run seams verify --seam %s -- <command>\n' "$expected_seam"
    return 0
  fi

  first="$(sed -n '1p' "$snapshot" 2>/dev/null || true)"
  [[ "$first" == '# seams verify' ]] || return 0
  if ! grep -q '^# ---$' "$snapshot" 2>/dev/null; then
    printf "%s\n" "evidence claims capture form but is truncated (no '# ---' delimiter)"
    return 0
  fi
  prefix="$(awk '/^# ---$/{found=1; exit} {print} END{exit !found}' "$snapshot" 2>/dev/null || true)"

  raw="$(grep -Ec '^# exit:' <<<"$prefix" || true)"
  good="$(grep -Ec '^# exit:[[:space:]]+[0-9]+ \([0-9]+s\)$' <<<"$prefix" || true)"
  if [[ "$raw" != 1 || "$good" != 1 ]]; then printf "%s\n" "evidence capture header is malformed (expected exactly one well-formed '# exit:' line)"; malformed=1
  else exit_value="$(sed -n 's/^# exit:[[:space:]]*\([0-9][0-9]*\).*/\1/p' <<<"$prefix")"; fi

  raw="$(grep -Ec '^# seam:' <<<"$prefix" || true)"
  good="$(grep -Ec '^# seam:[[:space:]]+[0-9]{4}$' <<<"$prefix" || true)"
  if [[ "$raw" != 1 || "$good" != 1 ]]; then printf "%s\n" "evidence capture header is malformed (expected exactly one well-formed '# seam:' line)"; malformed=1
  else seam_value="$(sed -n 's/^# seam:[[:space:]]*\([0-9][0-9][0-9][0-9]\)$/\1/p' <<<"$prefix")"; fi

  [[ "$malformed" == 0 ]] || return 0
  [[ "$exit_value" == 0 ]] || printf 'evidence capture records exit %s, not 0\n' "$exit_value"
  [[ "$seam_value" == "$expected_seam" ]] || printf 'evidence capture is for seam %s, not %s\n' "$seam_value" "$expected_seam"
  return 0
}

EV_ABS="" EV_SNAP="" EV_SNAP_DIGEST=""
slot_evidence_pin() {
  local root="$1" token="$2"
  EV_ABS="$(resolve_evidence "$root" "$token")"
  EV_ABS="$(canonical_regular_file "$EV_ABS" 2>/dev/null || true)"
  [[ -n "$EV_ABS" ]] || return 1
  EV_SNAP="$(mktemp "${TMPDIR:-/tmp}/seams-slotev.XXXXXX")" || return 1
  cp "$EV_ABS" "$EV_SNAP" || { rm -f "$EV_SNAP"; EV_SNAP=""; return 1; }
  EV_SNAP_DIGEST="$(sha256_file "$EV_SNAP")"
}

slot_evidence_adopt() {
  local root="$1" dir evdir canon_evdir ev_dir_now adopted canonical_root
  dir="$(artifact_dir "$root")"; evdir="$dir/evidence"; canonical_root="$(cd "$root" && pwd -P)"
  mkdir -p "$evdir"; canon_evdir="$(cd "$evdir" && pwd -P)"
  ev_dir_now="$(cd "$(dirname "$EV_ABS")" && pwd -P)"
  if [[ "$ev_dir_now" != "$canon_evdir" ]]; then
    adopted="verify-$(date -u +%Y%m%dT%H%M%SZ)-$(printf '%04x' "$((RANDOM % 65536))").log"
    cp "$EV_SNAP" "$evdir/$adopted" || return 1
    EV_ABS="$canon_evdir/$adopted"
  elif [[ "$(sha256_file "$EV_ABS" 2>/dev/null || true)" != "$EV_SNAP_DIGEST" ]]; then
    printf 'evidence file changed between validation and recording — re-run seams verify%s\n' "${slot_opt:+ --slot $slot_opt}"
    return 1
  fi
  evidence="${EV_ABS#"$canonical_root"/}"
  evidence_digest="$EV_SNAP_DIGEST"
}

# Print one structural slot-contract finding per line. Both record-time
# validation and matter --check consume this function so the rules cannot drift.
slot_lint_findings() {
  local f="$1" artifact has_field=0 headings tag value valid_n="" table rc row_findings bad=0
  artifact="$(fm_get "$f" '.artifact')"
  if fm_block "$f" | yq -p yaml -e 'has("commit_slots")' >/dev/null 2>&1; then
    has_field=1
  fi

  if [[ "$artifact" != "seam_plan" ]]; then
    if [[ "$has_field" == 1 ]]; then
      printf '%s\n' "'commit_slots' belongs only in seam plans"
      return 1
    fi
    return 0
  fi

  headings="$(plan_slot_heading_count "$f")"
  if [[ "$has_field" == 0 && "$headings" == 0 ]]; then
    return 0
  fi

  if [[ "$has_field" == 1 ]]; then
    tag="$(fm_block "$f" | yq -p yaml -oy -r '.commit_slots | tag' 2>/dev/null || true)"
    value="$(fm_block "$f" | yq -p yaml -oy -r '.commit_slots' 2>/dev/null || true)"
    if [[ "$tag" != "!!int" ]]; then
      printf 'commit_slots must be an unquoted YAML integer >= 1 (got tag '\''%s'\'')\n' "$tag"
      bad=1
    elif ! fm_block "$f" | yq -p yaml -e '.commit_slots >= 1' >/dev/null 2>&1; then
      printf 'commit_slots must be >= 1 (got '\''%s'\'')\n' "$value"
      bad=1
    elif [[ ! "$value" =~ ^[0-9]+$ ]]; then
      printf 'commit_slots must be a plain decimal integer (got '\''%s'\'')\n' "$value"
      bad=1
    elif (( 10#$value > SLOT_HARD_MAX )); then
      printf 'commit_slots: %s is more slots than one seam can carry — reconsider whether this is a single reviewable outcome, or carve it smaller\n' "$value"
      bad=1
    else
      valid_n="$((10#$value))"
    fi
  fi

  if [[ "$headings" -gt 1 ]]; then
    printf '%s\n' "multiple '## Planned Commits' sections"
    bad=1
  fi
  if [[ "$has_field" == 1 && "$headings" == 0 ]]; then
    printf "commit_slots: %s declared but the body has no '## Planned Commits' table\n" "$value"
    return 1
  fi
  if [[ "$has_field" == 0 ]]; then
    printf '%s\n' 'Planned Commits table present but front matter has no commit_slots field'
    bad=1
  fi

  if table="$(plan_slot_table "$f")"; then
    rc=0
  else
    rc=$?
  fi
  case "$rc" in
    0) ;;
    3)
      printf '%s\n' 'Planned Commits section contains a raw 0x01 control byte'
      return 1 ;;
    *)
      printf '%s\n' "Planned Commits table must open with a 4-column header row and a '---' separator row"
      return 1 ;;
  esac

  row_findings="$(printf '%s' "$table" | awk -F '\t' -v expected="$valid_n" '
    BEGIN {
      label[2] = "scope"
      label[3] = "files"
      label[4] = "verification"
    }
    {
      row++
      if (NF != 4) {
        printf "Planned Commits row %d: expected 4 columns (slot, scope, files, verification), got %d\n", row, NF
        next
      }
      wanted = "c" row
      if ($1 != wanted) {
        printf "Planned Commits row %d: expected slot id '\''%s'\'', got '\''%s'\''\n", row, wanted, $1
      }
      for (col = 2; col <= 4; col++) {
        if ($col == "") printf "Planned Commits row %d: empty %s cell\n", row, label[col]
      }
    }
    END {
      if (expected != "" && (row "") != expected) {
        printf "Planned Commits table has %d rows but commit_slots is %s\n", row, expected
      }
    }
  ')"
  if [[ -n "$row_findings" ]]; then
    printf '%s\n' "$row_findings"
    bad=1
  fi

  [[ "$bad" == 0 ]]
}

# Emit a seam plan's body (front matter stripped, fenced code blocks dropped).
# Code fences are contracts (signatures, SQL, schemas) and must never be linted
# as prose — a migration that legitimately says "DROP COLUMN" is not a claim.
plan_prose_body() {
  awk '
    NR == 1 && /^---[[:space:]]*$/ { in_fm = 1; next }
    in_fm && /^---[[:space:]]*$/ { in_fm = 0; next }
    in_fm { next }
    /^[[:space:]]*```/ { in_fence = !in_fence; next }
    in_fence { next }
    { print }
  ' "$1"
}

# Count non-blank words inside a given "## <heading>" section of the body.
plan_section_words() {
  plan_prose_body "$1" | awk -v want="## $2" '
    $0 == want { in_sec = 1; next }
    in_sec && /^## / { in_sec = 0 }
    in_sec { n += NF }
    END { print n + 0 }
  '
}

# NB: counts rather than `grep -q`. Under this script's `set -o pipefail`, a
# `grep -q` short-circuits and SIGPIPEs the upstream awk, so the pipeline
# reports failure even on a match — which would report every compliant plan as
# missing its required section. `grep -c` consumes all input, so it cannot.
plan_has_section() {
  local n
  n="$(plan_prose_body "$1" | grep -cE "^## $2[[:space:]]*$" || true)"
  [[ "${n:-0}" -gt 0 ]]
}

# ── Plan body lint: the mechanically-checkable half of plan review ────────────
# Every check here was a repeat finding in a real 33-seam review corpus, where
# plan review averaged 2.4 rounds per seam and ~38% of the 213 objections were
# mechanical. A model round-trip is 40-70 minutes of wall clock; these are
# milliseconds, and unlike a reviewer they never miss and never disagree.
# Deliberately NOT here: "is this claim about the code true" (the largest single
# category at 29%). That one is not decidable from the document — it is a
# grounding duty in the planner prompt plus the support-claim-challenger pass,
# and a heuristic gate for it measured ~70% false positives on the same corpus.
plan_lint_findings() {
  local f="$1" bad=0 artifact
  artifact="$(fm_get "$f" '.artifact')"
  [[ "$artifact" == "seam_plan" ]] || return 0

  # Deliberately NOT checked: "this plan_only seam promises a report gate it can
  # never reach" — a real repeat finding (0002/0013/0025 of the source corpus),
  # but not decidable from the text. A plan_only seam is almost always a
  # master-plan amendment whose body is mostly *quoted* proposed plan text about
  # other seams, which legitimately discusses their reports. Every phrasing that
  # separated the seam's own claims from its quoted payload still produced false
  # positives on edit-instruction prose, and the corpus holds only corrected
  # artifacts, so no true positive was demonstrable. It stays a reviewer's call.

  # A. Slot Verification cells must be commands `seams verify --slot` can run
  # verbatim, not prose labels or cross-references to another slot.
  #
  # The `TODO ...` cells that `seams plan --commit-slots N` scaffolds when the
  # body has no Planned Commits table are exempt: that scaffold is a deliberate
  # authoring affordance (see tests/seams-slot-scenarios.sh scenario_authoring),
  # and failing it here would make the flag unusable. Filling it stays the
  # author's job and the reviewer's check.
  local verify_findings
  verify_findings="$(plan_slot_table "$f" 2>/dev/null | awk -F '\t' '
    {
      row++
      if (NF != 4) next
      cmd = $4
      if (cmd == "") next
      if (cmd ~ /^TODO( |$)/) next   # CLI-generated scaffold, not authored prose
      # Strip leading VAR=value environment assignments before judging the head.
      probe = cmd
      while (match(probe, /^[A-Za-z_][A-Za-z0-9_]*=([^ "]*|"[^"]*")[[:space:]]+/)) {
        probe = substr(probe, RSTART + RLENGTH)
      }
      split(probe, tok, /[[:space:]]+/)
      head = tok[1]
      # Deliberately no token-count rule: `true` and `:` are single-token
      # runnable commands (and appear as fixtures), while the single-token
      # failures that matter are already caught by the label and prose rules
      # below. On 32 real plans a token-count rule caught nothing the others
      # missed, so it was pure false-positive surface.
      if (head ~ /^[Vv][0-9]+$/) {
        printf "Planned Commits row %d: verification %s references a verification label instead of giving the command — `seams verify --slot` runs this cell verbatim\n", row, "'\''" cmd "'\''"
        next
      }
      # Bare leading run/rerun/verify is prose ("run the db suite"). Real
      # commands lead with the tool — `cargo run`, `pnpm run`, `./run` — so
      # none of those are affected.
      if (tolower(head) ~ /^(see|same|as|per|repeat|then|and|also|all|both|each|the|a|an|use|using|run|rerun|verify|confirm|ensure|check|manual|manually|tbd|todo|n\/a|na|none)$/) {
        printf "Planned Commits row %d: verification %s reads as prose, not a command — `seams verify --slot` runs this cell verbatim\n", row, "'\''" cmd "'\''"
        next
      }
      if (head !~ /^[A-Za-z_.\/~][A-Za-z0-9_.\/+-]*$/) {
        printf "Planned Commits row %d: verification %s does not start with a command or path\n", row, "'\''" cmd "'\''"
      }
    }
  ')"
  if [[ -n "$verify_findings" ]]; then
    printf '%s\n' "$verify_findings"
    bad=1
  fi

  # B. A dependency-manifest edit without its lockfile is an incomplete file
  # list: the implementer lands a lockfile churn nobody planned, and CI is where
  # that gets discovered.
  local ef lock_findings=""
  # NB: `[]?` alone. `// empty` is jq syntax that mikefarah/yq rejects at lex
  # time, and with stderr discarded the failure is invisible: $ef comes back
  # empty and the check silently never fires.
  ef="$(fm_block "$f" | yq -p yaml -oy -r '.expected_files[]?' 2>/dev/null || true)"
  if [[ -n "$ef" ]]; then
    local manifest lockfile
    while IFS='|' read -r manifest lockfile; do
      [[ -n "$manifest" ]] || continue
      if grep -qE "(^|/)${manifest//./\\.}\$" <<<"$ef" && ! grep -qE "(^|/)${lockfile//./\\.}\$" <<<"$ef"; then
        lock_findings+="expected_files changes $manifest but omits its companion $lockfile"$'\n'
      fi
    done <<'MANIFESTS'
Cargo.toml|Cargo.lock
package.json|pnpm-lock.yaml
MANIFESTS
  fi
  if [[ -n "$lock_findings" ]]; then
    printf '%s' "$lock_findings"
    bad=1
  fi

  [[ "$bad" == 0 ]]
}

# Advisory plan checks: printed at author time, never fatal.
#
# The Human Summary is a real template contract (seam-plan-template.md) and a
# real review cost — 19 of 213 objections in the source corpus. But the half a
# document can be checked for is only *presence*, and presence self-corrected:
# seams 0001-0006 of that project lacked the section; all 26 seams from 0007 on
# had it. The expensive half — a summary that contradicts the design it
# summarizes — is not decidable here at all. So this warns (cheap when wrong)
# and the planner's grounding self-review plus the reviewer own the rest.
plan_lint_warnings() {
  local f="$1" artifact tier seam_kind hs_words
  artifact="$(fm_get "$f" '.artifact')"
  [[ "$artifact" == "seam_plan" ]] || return 0
  tier="$(fm_get "$f" '.tier')"
  seam_kind="$(fm_get "$f" '.seam_kind')"
  [[ "$tier" == "3" || "$seam_kind" == "plan_only" ]] || return 0

  if ! plan_has_section "$f" 'Human Summary'; then
    printf "warning: no '## Human Summary' section — the human gate reads it standalone, and a '## Tier 3 Callout'-style rename does not satisfy it\n"
    return 0
  fi
  hs_words="$(plan_section_words "$f" 'Human Summary')"
  if (( hs_words < 40 )); then
    printf "warning: '## Human Summary' is only %s words — a human should be able to read it alone and understand what ships and why it is (or is not) risky\n" "$hs_words"
  fi
  return 0
}

# Static identity validation only. Lifecycle facts live in the records ledger,
# never in front matter, so no lifecycle fields are read (or accepted) here.
validate_record_artifact() {
  local f="$1" artifact tier kind required
  front_matter_is_closed "$f" || die "artifact must have valid closed YAML front matter: $f"
  fm_block "$f" | yq -p yaml -e 'tag == "!!map"' >/dev/null 2>&1 || die "invalid YAML front matter: $f"
  artifact="$(fm_get "$f" '.artifact')"
  case "$artifact" in master_plan|seam_plan|seam_report|seam_scope) ;; *) die "unsupported artifact type '$artifact'" ;; esac
  if [[ "$artifact" == "seam_scope" ]]; then
    tier="$(fm_get "$f" '.provisional_tier')"; case "$tier" in 1|2|3) ;; *) die "invalid or missing provisional_tier '$tier'" ;; esac
    [[ -n "$(fm_get "$f" '.seam_id')" ]] || die "seam_scope must declare seam_id"
    return 0
  fi
  required="$(fm_get "$f" '.requires_human_approval')"
  case "$required" in ""|true|false) ;; *) die "requires_human_approval must be boolean" ;; esac
  if [[ "$artifact" == "seam_plan" || "$artifact" == "seam_report" ]]; then
    tier="$(fm_get "$f" '.tier')"; case "$tier" in 1|2|3) ;; *) die "invalid or missing tier '$tier'" ;; esac
    [[ -n "$(fm_get "$f" '.seam_id')" ]] || die "seam artifacts must declare seam_id"
  fi
  if [[ "$artifact" == "seam_plan" ]]; then
    kind="$(fm_get "$f" '.seam_kind')"
    case "$kind" in ""|implementation|plan_only) ;; *) die "invalid seam_kind '$kind'" ;; esac
  elif [[ "$artifact" == "seam_report" ]]; then
    kind="$(fm_get "$f" '.seam_kind')"
    case "$kind" in ""|research) ;; *) die "invalid seam_kind '$kind' for seam_report (only 'research' is allowed)" ;; esac
  fi
  local findings
  if [[ "$artifact" != "seam_plan" ]] && ! findings="$(slot_lint_findings "$f")"; then
    die "slot contract violation(s) in $f:"$'\n'"$findings"
  fi
}

# artifact_stage <root> <rel>: compute one artifact's durable stage from the
# ledger. Leaves lifecycle facts in LC_* and sets ART_KIND, ART_TIER,
# ART_REQ_HUMAN, PLAN_KIND, RELATED_PLAN_REL, RELATED_REPORT_REL, STAGE.
artifact_stage() {
  local root="$1" rel="$2" file dir seam_id plan_slots slots_n report_ok=0 rfile pfile fm_req_human plan_supported
  file="$root/$rel"; dir="$(artifact_dir "$root")"
  fm_load "$file"   # one parse; capture before any nested fm_load clobbers FM_*
  ART_KIND="$FM_artifact"
  ART_TIER="$FM_tier"
  fm_req_human="$FM_requires_human_approval"
  [[ "$ART_KIND" == "seam_scope" && -z "$ART_TIER" ]] && ART_TIER="$FM_provisional_tier"
  PLAN_KIND="${FM_seam_kind:-implementation}"
  [[ "$ART_KIND" == "seam_report" ]] && PLAN_KIND="${FM_seam_kind:-}"
  seam_id="$FM_seam_id"
  plan_slots="$FM_commit_slots"
  slots_n="$(slots_declared_n "$plan_slots")"
  ART_REQ_HUMAN=0
  if [[ "$ART_KIND" == "master_plan" ]]; then ART_REQ_HUMAN=1
  elif [[ "$ART_TIER" == "3" || "$FM_requires_human_approval" == "true" ]]; then ART_REQ_HUMAN=1; fi
  RELATED_PLAN_REL=""; RELATED_REPORT_REL=""; SLOT_NEXT=""; SLOT_DONE=""; SLOT_TOTAL=""; SLOT_BLOCK_FINDINGS=""; SLOT_DRIFT_FINDINGS=""
  if [[ "$ART_KIND" == "seam_plan" && -n "$seam_id" && -n "$dir" ]]; then
    rfile="$(seam_report_file "$dir" "$seam_id")"
    if [[ -n "$rfile" ]] && ! artifact_superseded_rel "$root" "${rfile#"$root"/}"; then RELATED_REPORT_REL="${rfile#"$root"/}"; fi
  fi
  if [[ "$ART_KIND" == "seam_report" && "$FM_seam_kind" != "research" && -n "$seam_id" && -n "$dir" ]]; then
    pfile="$(seam_plan_file "$dir" "$seam_id")"
    [[ -n "$pfile" ]] && RELATED_PLAN_REL="${pfile#"$root"/}"
    plan_supports_report "$root" "$RELATED_PLAN_REL" && report_ok=1
  fi
  artifact_lifecycle "$root" "$rel"
  # Tiered ceremony (#63): a recorded tier change (escalation is free;
  # de-escalation carried the human's record) overrides the front-matter tier
  # for this artifact, including the Tier 3 human-gate requirement.
  if [[ -n "$LC_TIER" && "$ART_KIND" != "master_plan" ]]; then
    ART_TIER="$LC_TIER"
    ART_REQ_HUMAN=0
    [[ "$ART_TIER" == "3" || "$fm_req_human" == "true" ]] && ART_REQ_HUMAN=1
  fi
  STAGE=""
  case "$ART_KIND" in
    master_plan)
      if ! lc_review_approved_current; then
        if lc_review_changes_current; then STAGE=master_plan_revision; else STAGE=master_plan_review; fi
      elif ! lc_human_approved_current; then
        if lc_human_blocked_current; then STAGE=master_plan_human_blocked
        elif lc_human_changes_current; then STAGE=master_plan_revision
        else STAGE=master_plan_human_review; fi
      # Publication: the approved plan is committed and opened as the
      # issue-titled BASE PR before seams begin — every seam PR stacks on it,
      # and the base PR carries the full stack list. Once recorded, later plan
      # edits reopen review (digest binding) but never re-demand a base PR.
      elif [[ -z "$LC_COMMIT_SHA" ]]; then
        if lc_committing_current; then STAGE=commit_reconcile; else STAGE=commit; fi
      elif [[ "$LC_HANDOFF" != "complete" ]]; then STAGE=handoff
      else STAGE=master_plan_approved; fi ;;
    seam_plan)
      # Advisory, so it is computed for every stage and never gates one.
      if [[ -n "$(slot_committed_rows "$root" "$rel")" ]]; then
        SLOT_DRIFT_FINDINGS="$(slot_drift_findings "$root" "$rel" "$file")"
      fi
      if [[ "$LC_SUPERSEDED" == 1 ]]; then STAGE=superseded
      elif [[ -n "$(slot_committed_rows "$root" "$rel")" ]] && \
           SLOT_BLOCK_FINDINGS="$(slot_block_findings "$root" "$rel" "$file" "$slots_n")" && \
           [[ -n "$SLOT_BLOCK_FINDINGS" ]]; then STAGE=slot_blocked
      # An active report owns the seam lifecycle, so the plan locks — but
      # only while its verification still supports that report (issue #82).
      # plan_locked and report_blocked are one hinge: when the tree moves (or
      # a legacy pre-binding verified stales) after the report exists, the
      # report computes report_blocked and its designed escape hatch is FRESH
      # EVIDENCE — which rides this plan. Falling through to the #60 resume
      # loop makes a fresh tree-bound `verified` legal again; recording it
      # re-locks the plan and returns the report to review, history intact.
      # seam_verified_current is the same coverage predicate the report's
      # report_ok uses (plan-or-report verified, open repair rounds keep
      # support); it clobbers LC_*, so reload this plan's lifecycle before
      # the verdict either way.
      elif [[ -n "$RELATED_REPORT_REL" ]] && {
             plan_supported=0
             seam_verified_current "$root" "$rel" && plan_supported=1
             artifact_lifecycle "$root" "$rel"
             [[ "$plan_supported" == 1 ]]
           }; then STAGE=plan_locked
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
        # A tree-stale verified (issue #60: staged code changed since the run)
        # resumes the implementation loop for a fresh verify — the work exists;
        # only the evidence is behind the tree.
        elif lc_impl_started_current || [[ "$LC_IMPL" == verified ]]; then
          if (( slots_n > 1 )) && (( $(lc_slot_count) < slots_n - 1 )); then
            SLOT_DONE="$(lc_slot_count)"; SLOT_TOTAL="$slots_n"
            if lc_slot_intent_current; then STAGE=slot_commit_reconcile; SLOT_NEXT="$LC_SLOT_INTENT"
            else STAGE=slot_commit; SLOT_NEXT="c$(( $(lc_slot_count) + 1 ))"; fi
          else
            if (( slots_n > 1 )); then SLOT_DONE="$(lc_slot_count)"; SLOT_TOTAL="$slots_n"; SLOT_NEXT="c$slots_n"; fi
            STAGE=implementation_resume
          fi
        else STAGE=implementation; fi
      fi ;;
    seam_report)
      # Research seams are report-only: opened with `started` (the question),
      # closed with `complete` (the findings). The report accretes after
      # `started`, so digest staleness on `started` is deliberately harmless.
      if [[ "$PLAN_KIND" == "research" ]]; then
        if [[ "$LC_SUPERSEDED" == 1 ]]; then STAGE=superseded
        elif [[ "$LC_HANDOFF" == "complete" ]]; then STAGE=complete
        elif [[ "$LC_IMPL" == "started" ]]; then STAGE=research_active
        else STAGE=research_open; fi
      elif [[ "$LC_SUPERSEDED" == 1 ]]; then STAGE=superseded
      elif [[ "$report_ok" != 1 ]]; then STAGE=report_blocked
      elif lc_repair_blocked; then STAGE=implementation_revision
      elif [[ "$LC_REPAIR" == 1 ]] || ! lc_review_approved_current; then
        if lc_review_changes_current && [[ "$LC_REVIEW_TARGET" != "implementation" ]]; then STAGE=report_revision
        else STAGE=report_review; fi
      elif [[ "$ART_REQ_HUMAN" == 1 ]] && ! lc_human_approved_current; then
        if lc_human_blocked_current; then STAGE=report_human_blocked
        elif lc_human_changes_current && [[ "$LC_HUMAN_TARGET" != "implementation" ]]; then STAGE=report_revision
        else STAGE=report_human_review; fi
      elif [[ -z "$LC_COMMIT_SHA" ]]; then
        if lc_committing_current; then STAGE=commit_reconcile; else STAGE=commit; fi
      elif [[ "$LC_HANDOFF" != "complete" ]]; then STAGE=handoff
      else STAGE=complete; fi ;;
    seam_scope)
      # Scopes are single-shot routing inputs: written by the scope-only
      # planner launch, recorded once (digest-bound), superseded on re-carve.
      # For a Tier 1 (fixer) seam the whole lifecycle rides the scope artifact
      # (#63): no plan or report documents exist — fix, one executed
      # verification (the non-negotiable floor), commit, handoff — and every
      # step is a ledger record so the seam stays resumable.
      if [[ "$LC_SUPERSEDED" == 1 ]]; then STAGE=superseded
      elif [[ "$ART_TIER" == "1" && -n "$LC_IMPL" ]]; then
        if [[ "$LC_HANDOFF" == "complete" ]]; then STAGE=complete
        elif [[ -n "$LC_COMMIT_SHA" ]]; then STAGE=handoff
        elif lc_committing_current; then STAGE=commit_reconcile
        elif lc_impl_verified_current; then STAGE=commit
        elif [[ "$LC_IMPL" == "recorded" ]] && ! lc_current "$LC_IMPL" "$LC_IMPL_DIGEST"; then STAGE=scope_open
        else STAGE=t1_fix; fi
      elif [[ "$LC_IMPL" == "recorded" ]]; then
        if lc_current "$LC_IMPL" "$LC_IMPL_DIGEST"; then STAGE=scope_recorded; else STAGE=scope_open; fi
      elif [[ -n "$LC_IMPL" ]]; then STAGE=scope_recorded   # t1 work exists but the seam escalated: plan next
      else STAGE=scope_open; fi ;;
    *) die "unsupported artifact type '$ART_KIND'" ;;
  esac
}

# Live handoff resolution is intentionally separate from durable lifecycle
# derivation. The ledger's full committed SHA is the identity; checkout branch
# names are diagnostic only. Every caller (handoff status, roll-check, and
# verified handoff recording) uses this resolver so they cannot disagree about
# which PR owns an artifact commit.
HANDOFF_RESOLVED=0
HANDOFF_REASON_CODE=""
HANDOFF_REASON=""
HANDOFF_REPO=""
HANDOFF_RECORDED_COMMIT=""
HANDOFF_PR_NUMBER=""
HANDOFF_PR_URL=""
HANDOFF_PR_STATE=""
HANDOFF_PR_HEAD_REF=""
HANDOFF_PR_HEAD_OID=""
HANDOFF_PR_BASE_REF=""
HANDOFF_PR_BASE_OID=""
HANDOFF_CANDIDATES_JSON="[]"
HANDOFF_CANDIDATES_TSV=""

handoff_reset() {
  HANDOFF_RESOLVED=0
  HANDOFF_REASON_CODE=""
  HANDOFF_REASON=""
  HANDOFF_REPO=""
  HANDOFF_RECORDED_COMMIT=""
  HANDOFF_PR_NUMBER=""
  HANDOFF_PR_URL=""
  HANDOFF_PR_STATE=""
  HANDOFF_PR_HEAD_REF=""
  HANDOFF_PR_HEAD_OID=""
  HANDOFF_PR_BASE_REF=""
  HANDOFF_PR_BASE_OID=""
  HANDOFF_CANDIDATES_JSON="[]"
  HANDOFF_CANDIDATES_TSV=""
}

handoff_fail() {
  HANDOFF_RESOLVED=0
  HANDOFF_REASON_CODE="$1"
  HANDOFF_REASON="$2"
  return 1
}

handoff_gh() {
  GH_PROMPT_DISABLED=1 GH_PAGER=cat PAGER=cat gh "$@"
}

handoff_stderr_is_not_found() {
  # GitHub may conceal authorization failures as a generic 404. Only the
  # endpoint's explicit missing-commit diagnostic confirms non-publication;
  # every generic 404 remains unavailable/unknown and therefore fail-closed.
  grep -Eiq 'no commit found for sha' "$1" 2>/dev/null
}

handoff_add_candidate() {
  local number="$1" url="$2" state="$3" range_match="$4" reason_code="$5" row
  HANDOFF_CANDIDATES_JSON="$(CANDIDATES="$HANDOFF_CANDIDATES_JSON" NUMBER="$number" URL_VALUE="$url" STATE_VALUE="$state" RANGE_MATCH="$range_match" REASON_CODE="$reason_code" \
    yq -n -o json -I0 '(strenv(CANDIDATES) | from_json) + [{"number":(strenv(NUMBER) | tonumber),"url":strenv(URL_VALUE),"state":strenv(STATE_VALUE),"range_match":(strenv(RANGE_MATCH) == "true"),"reason_code":strenv(REASON_CODE)}]')"
  row="${number}"$'\t'"${url}"$'\t'"${state}"$'\t'"${range_match}"$'\t'"${reason_code}"
  HANDOFF_CANDIDATES_TSV+="${HANDOFF_CANDIDATES_TSV:+$'\n'}${row}"
}

# resolve_handoff_pr <project-root> <artifact-rel> [<explicit-pr-number-or-url>]
#
# Discovery asks GitHub which PRs are associated with the immutable recorded
# commit, then proves ownership with two immutable compare ranges:
#   recorded...head = ahead|identical   (head contains the commit)
#   recorded...base = behind|diverged   (base does not contain the commit)
# The second clause rejects a later stacked PR that merely inherits the commit
# from its base. Any unknown API/compare result fails closed for the whole
# resolution because it could hide another eligible range.
resolve_handoff_pr() {
  local root="$1" rel="${2:-}" explicit="${3:-}" explicit_number="" explicit_url_repo=""
  local repo_json api_json candidate_lines="" err_file repo_lower explicit_repo_lower
  local candidate count=0 eligible_count=0 eligible_row="" closed_count=0 open_merged_count=0 foreign_count=0
  local number url url_repo url_number raw_state merged_at state head_ref head_oid head_repo base_ref base_oid base_repo
  local compare_json head_status base_status range_match candidate_reason

  handoff_reset

  if [[ -z "$rel" || ! -f "$root/$rel" ]]; then
    handoff_fail focus_missing "The focused handoff artifact is missing; repair the focused state before selecting a PR."
    return 1
  fi

  # Derive lifecycle here rather than trusting a caller-provided stage or SHA.
  # HANDOFF_ALLOW_COMPLETE=1 (set by `seams pr-feedback` for post-merge feedback
  # capture, #66) additionally accepts stage `complete`: a shipped seam still
  # has its immutable recorded commit as PR identity.
  artifact_stage "$root" "$rel"
  if [[ "$STAGE" != "handoff" && ! ( "${HANDOFF_ALLOW_COMPLETE:-0}" == 1 && "$STAGE" == "complete" ) ]]; then
    handoff_fail not_handoff "Focused artifact '$rel' is at stage '${STAGE:-unknown}', not handoff."
    return 1
  fi
  if [[ -z "$LC_COMMIT_SHA" || "$LC_COMMIT_SHA" == "null" ]]; then
    handoff_fail recorded_commit_missing "The focused handoff has no recorded commit; repair the ledger before resolving a PR."
    return 1
  fi
  if [[ ! "$LC_COMMIT_SHA" =~ ^[0-9a-fA-F]{40}$ ]]; then
    handoff_fail recorded_commit_invalid "The focused handoff's recorded commit is not a full 40-character SHA; repair the ledger."
    return 1
  fi
  HANDOFF_RECORDED_COMMIT="$LC_COMMIT_SHA"

  # Reject malformed explicit selectors locally. Repository equality for a URL
  # is checked after the current repository is known.
  if [[ -n "$explicit" ]]; then
    if [[ "$explicit" =~ ^[0-9]+$ ]] && [[ "$explicit" != 0 ]]; then
      explicit_number="$explicit"
    elif [[ "$explicit" =~ ^https://github\.com/([^/]+)/([^/]+)/pull/([0-9]+)/?$ ]] && [[ "${BASH_REMATCH[3]}" != 0 ]]; then
      explicit_url_repo="${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"
      explicit_number="${BASH_REMATCH[3]}"
    else
      handoff_fail explicit_pr_invalid "Explicit PR must be a positive decimal number or a canonical https://github.com/<owner>/<repo>/pull/<number> URL."
      return 1
    fi
  fi

  if ! command -v gh >/dev/null 2>&1; then
    handoff_fail gh_unavailable "The gh CLI is unavailable, so live handoff ownership cannot be proven."
    return 1
  fi

  err_file="$(mktemp "${TMPDIR:-/tmp}/seams-handoff-gh.XXXXXX")" || {
    handoff_fail repository_lookup_failed "Could not create a buffer for GitHub repository lookup."
    return 1
  }
  if ! repo_json="$(handoff_gh repo view --json nameWithOwner 2>"$err_file")"; then
    rm -f "$err_file"
    handoff_fail repository_lookup_failed "Could not resolve the current GitHub repository; check gh authentication and network access."
    return 1
  fi
  if ! printf '%s' "$repo_json" | yq -p json -e 'tag == "!!map" and (has("nameWithOwner")) and (.nameWithOwner | tag == "!!str") and (.nameWithOwner | test("^[^/[:space:]]+/[^/[:space:]]+$"))' >/dev/null 2>&1; then
    rm -f "$err_file"
    handoff_fail github_response_invalid "GitHub repository lookup returned malformed JSON."
    return 1
  fi
  HANDOFF_REPO="$(printf '%s' "$repo_json" | yq -p json -oy -r '.nameWithOwner')"
  repo_lower="$(printf '%s' "$HANDOFF_REPO" | tr '[:upper:]' '[:lower:]')"
  if [[ -n "$explicit_url_repo" ]]; then
    explicit_repo_lower="$(printf '%s' "$explicit_url_repo" | tr '[:upper:]' '[:lower:]')"
    if [[ "$explicit_repo_lower" != "$repo_lower" ]]; then
      rm -f "$err_file"
      handoff_fail foreign_repository "Explicit PR URL belongs to '$explicit_url_repo', not the current repository '$HANDOFF_REPO'."
      return 1
    fi
  fi

  : >"$err_file"
  if [[ -n "$explicit_number" ]]; then
    if ! api_json="$(handoff_gh api -H 'Accept: application/vnd.github+json' "repos/$HANDOFF_REPO/pulls/$explicit_number" 2>"$err_file")"; then
      rm -f "$err_file"
      handoff_fail github_query_failed "Could not fetch explicit PR #$explicit_number from '$HANDOFF_REPO'; no PR was selected."
      return 1
    fi
    if ! candidate_lines="$(printf '%s' "$api_json" | yq -p json -oy -r '@json' 2>/dev/null)" || [[ -z "$candidate_lines" ]]; then
      rm -f "$err_file"
      handoff_fail github_response_invalid "GitHub returned malformed JSON for explicit PR #$explicit_number."
      return 1
    fi
  else
    if ! api_json="$(handoff_gh api --paginate --slurp -H 'Accept: application/vnd.github+json' "repos/$HANDOFF_REPO/commits/$HANDOFF_RECORDED_COMMIT/pulls" 2>"$err_file")"; then
      if handoff_stderr_is_not_found "$err_file"; then
        rm -f "$err_file"
        handoff_fail commit_not_published "Recorded commit $HANDOFF_RECORDED_COMMIT is not published in '$HANDOFF_REPO'; push it before opening or selecting a PR."
      else
        rm -f "$err_file"
        handoff_fail github_query_failed "GitHub could not query PRs associated with recorded commit $HANDOFF_RECORDED_COMMIT; no PR was selected."
      fi
      return 1
    fi
    if ! printf '%s' "$api_json" | yq -p json -e 'tag == "!!seq" and ([.[] | tag == "!!seq"] | all)' >/dev/null 2>&1; then
      rm -f "$err_file"
      handoff_fail github_response_invalid "GitHub's paginated commit-associated PR response was malformed."
      return 1
    fi
    candidate_lines="$(printf '%s' "$api_json" | yq -p json -oy -r '.[] | .[] | @json' 2>/dev/null)" || {
      rm -f "$err_file"
      handoff_fail github_response_invalid "GitHub's commit-associated PR response could not be decoded."
      return 1
    }
    if [[ -z "$candidate_lines" ]]; then
      rm -f "$err_file"
      handoff_fail no_associated_pr "Recorded commit $HANDOFF_RECORDED_COMMIT is published but GitHub reports no associated PR; open the artifact PR."
      return 1
    fi
  fi

  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] || continue
    count=$((count + 1))
    if ! printf '%s' "$candidate" | yq -p json -e '
      tag == "!!map" and
      (has("number")) and (.number | tag == "!!int") and (.number > 0) and
      (has("html_url")) and (.html_url | tag == "!!str") and (.html_url | length > 0) and
      (has("state")) and (.state | tag == "!!str") and (.state == "open" or .state == "closed") and
      (has("merged_at")) and ((.merged_at | tag) == "!!null" or ((.merged_at | tag) == "!!str" and (.merged_at | length > 0))) and
      (.head | tag == "!!map") and (.head.ref | tag == "!!str") and (.head.ref | length > 0) and
      (.head.sha | tag == "!!str") and (.head.sha | test("^[0-9a-fA-F]{40}$")) and
      (.head.repo | tag == "!!map") and (.head.repo.full_name | tag == "!!str") and (.head.repo.full_name | test("^[^/[:space:]]+/[^/[:space:]]+$")) and
      (.base | tag == "!!map") and (.base.ref | tag == "!!str") and (.base.ref | length > 0) and
      (.base.sha | tag == "!!str") and (.base.sha | test("^[0-9a-fA-F]{40}$")) and
      (.base.repo | tag == "!!map") and (.base.repo.full_name | tag == "!!str") and (.base.repo.full_name | test("^[^/[:space:]]+/[^/[:space:]]+$"))
    ' >/dev/null 2>&1; then
      rm -f "$err_file"
      handoff_fail github_response_invalid "GitHub returned a PR candidate with missing or malformed identity fields."
      return 1
    fi

    number="$(printf '%s' "$candidate" | yq -p json -oy -r '.number')"
    url="$(printf '%s' "$candidate" | yq -p json -oy -r '.html_url')"
    raw_state="$(printf '%s' "$candidate" | yq -p json -oy -r '.state')"
    merged_at="$(printf '%s' "$candidate" | yq -p json -oy -r '.merged_at // ""')"
    head_ref="$(printf '%s' "$candidate" | yq -p json -oy -r '.head.ref')"
    head_oid="$(printf '%s' "$candidate" | yq -p json -oy -r '.head.sha')"
    head_repo="$(printf '%s' "$candidate" | yq -p json -oy -r '.head.repo.full_name')"
    base_ref="$(printf '%s' "$candidate" | yq -p json -oy -r '.base.ref')"
    base_oid="$(printf '%s' "$candidate" | yq -p json -oy -r '.base.sha')"
    base_repo="$(printf '%s' "$candidate" | yq -p json -oy -r '.base.repo.full_name')"
    if [[ "$url" =~ ^https?://[^/]+/([^/]+)/([^/]+)/pull/([0-9]+)/?$ ]]; then
      url_repo="${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"; url_number="${BASH_REMATCH[3]}"
    else
      rm -f "$err_file"
      handoff_fail github_response_invalid "GitHub returned malformed PR URL '$url' for candidate #$number."
      return 1
    fi
    if [[ "$(printf '%s' "$url_repo" | tr '[:upper:]' '[:lower:]')" != "$(printf '%s' "$base_repo" | tr '[:upper:]' '[:lower:]')" || \
          "$(printf '%s' "$url_number" | sed 's/^0*//')" != "$(printf '%s' "$number" | sed 's/^0*//')" ]]; then
      rm -f "$err_file"
      handoff_fail github_response_invalid "GitHub returned inconsistent repository/number fields for PR candidate #$number."
      return 1
    fi

    [[ -n "$merged_at" ]] && state="MERGED" || { [[ "$raw_state" == "open" ]] && state="OPEN" || state="CLOSED"; }
    [[ "$state" == "OPEN" || "$state" == "MERGED" ]] && open_merged_count=$((open_merged_count + 1)) || closed_count=$((closed_count + 1))

    if [[ "$(printf '%s' "$base_repo" | tr '[:upper:]' '[:lower:]')" != "$repo_lower" ]]; then
      foreign_count=$((foreign_count + 1))
      handoff_add_candidate "$number" "$url" "$state" false foreign_repository
      continue
    fi
    if [[ -n "$explicit_number" ]]; then
      local explicit_canonical api_canonical
      explicit_canonical="$(printf '%s' "$explicit_number" | sed 's/^0*//')"; explicit_canonical="${explicit_canonical:-0}"
      api_canonical="$(printf '%s' "$number" | sed 's/^0*//')"; api_canonical="${api_canonical:-0}"
      if [[ "$explicit_canonical" != "$api_canonical" ]]; then
        rm -f "$err_file"
        handoff_fail github_response_invalid "GitHub returned PR #$number for explicit selector #$explicit_number."
        return 1
      fi
    fi

    : >"$err_file"
    if ! compare_json="$(handoff_gh api -H 'Accept: application/vnd.github+json' "repos/$HANDOFF_REPO/compare/$HANDOFF_RECORDED_COMMIT...$head_oid" 2>"$err_file")"; then
      handoff_add_candidate "$number" "$url" "$state" false ancestry_query_failed
      rm -f "$err_file"
      handoff_fail ancestry_query_failed "Could not prove whether PR #$number head $head_oid contains recorded commit $HANDOFF_RECORDED_COMMIT."
      return 1
    fi
    if ! printf '%s' "$compare_json" | yq -p json -e 'tag == "!!map" and (.status | tag == "!!str") and (.status == "ahead" or .status == "behind" or .status == "diverged" or .status == "identical")' >/dev/null 2>&1; then
      handoff_add_candidate "$number" "$url" "$state" false ancestry_query_failed
      rm -f "$err_file"
      handoff_fail ancestry_query_failed "GitHub returned an unknown or malformed compare status for PR #$number head ownership."
      return 1
    fi
    head_status="$(printf '%s' "$compare_json" | yq -p json -oy -r '.status')"
    range_match=false
    candidate_reason=no_matching_pr_range
    if [[ "$head_status" == "ahead" || "$head_status" == "identical" ]]; then
      : >"$err_file"
      if ! compare_json="$(handoff_gh api -H 'Accept: application/vnd.github+json' "repos/$HANDOFF_REPO/compare/$HANDOFF_RECORDED_COMMIT...$base_oid" 2>"$err_file")"; then
        handoff_add_candidate "$number" "$url" "$state" false ancestry_query_failed
        rm -f "$err_file"
        handoff_fail ancestry_query_failed "Could not prove that PR #$number base $base_oid excludes recorded commit $HANDOFF_RECORDED_COMMIT."
        return 1
      fi
      if ! printf '%s' "$compare_json" | yq -p json -e 'tag == "!!map" and (.status | tag == "!!str") and (.status == "ahead" or .status == "behind" or .status == "diverged" or .status == "identical")' >/dev/null 2>&1; then
        handoff_add_candidate "$number" "$url" "$state" false ancestry_query_failed
        rm -f "$err_file"
        handoff_fail ancestry_query_failed "GitHub returned an unknown or malformed compare status for PR #$number base exclusion."
        return 1
      fi
      base_status="$(printf '%s' "$compare_json" | yq -p json -oy -r '.status')"
      if [[ "$base_status" == "behind" || "$base_status" == "diverged" ]]; then
        range_match=true
        case "$state" in
          OPEN) candidate_reason=resolved_open ;;
          MERGED) candidate_reason=resolved_merged ;;
          CLOSED) candidate_reason=closed_only ;;
        esac
      fi
    fi

    handoff_add_candidate "$number" "$url" "$state" "$range_match" "$candidate_reason"
    if [[ "$range_match" == true && ( "$state" == "OPEN" || "$state" == "MERGED" ) ]]; then
      eligible_count=$((eligible_count + 1))
      eligible_row="${number}"$'\t'"${url}"$'\t'"${state}"$'\t'"${head_ref}"$'\t'"${head_oid}"$'\t'"${base_ref}"$'\t'"${base_oid}"
    fi
  done <<<"$candidate_lines"
  rm -f "$err_file"

  if [[ "$eligible_count" -gt 1 ]]; then
    handoff_fail ambiguous "More than one OPEN or MERGED PR owns recorded commit $HANDOFF_RECORDED_COMMIT; disambiguate explicitly before watching or recording."
    return 1
  fi
  if [[ "$eligible_count" -eq 1 ]]; then
    IFS=$'\t' read -r HANDOFF_PR_NUMBER HANDOFF_PR_URL HANDOFF_PR_STATE HANDOFF_PR_HEAD_REF HANDOFF_PR_HEAD_OID HANDOFF_PR_BASE_REF HANDOFF_PR_BASE_OID <<<"$eligible_row"
    HANDOFF_RESOLVED=1
    if [[ "$HANDOFF_PR_STATE" == "OPEN" ]]; then
      HANDOFF_REASON_CODE=resolved_open
      HANDOFF_REASON="PR #$HANDOFF_PR_NUMBER is OPEN and its immutable diff range owns recorded commit $HANDOFF_RECORDED_COMMIT."
    else
      HANDOFF_REASON_CODE=resolved_merged
      HANDOFF_REASON="PR #$HANDOFF_PR_NUMBER is MERGED and its immutable diff range owns recorded commit $HANDOFF_RECORDED_COMMIT."
    fi
    return 0
  fi

  if [[ "$foreign_count" -gt 0 && "$foreign_count" -eq "$count" ]]; then
    handoff_fail foreign_repository "Associated PR candidates do not target the current repository '$HANDOFF_REPO'; no PR was selected."
  elif [[ "$closed_count" -gt 0 && "$open_merged_count" -eq 0 ]]; then
    handoff_fail closed_only "Only CLOSED associated PRs exist for recorded commit $HANDOFF_RECORDED_COMMIT; reopen one or publish a replacement."
  else
    handoff_fail no_matching_pr_range "No OPEN or MERGED associated PR has a diff range that owns recorded commit $HANDOFF_RECORDED_COMMIT; push/open the correct artifact PR."
  fi
  return 1
}

handoff_derive_route() {
  local phase="$1" stage="$2" artifact_kind="$3"
  HANDOFF_ROUTING_STATUS="resolution_unavailable"
  if [[ "$HANDOFF_REASON_CODE" == "not_handoff" ]]; then
    HANDOFF_ROUTING_STATUS="not_handoff"
  elif [[ "$HANDOFF_RESOLVED" == 1 && "$HANDOFF_PR_STATE" == "OPEN" ]]; then
    if [[ "$artifact_kind" == "master_plan" ]]; then HANDOFF_ROUTING_STATUS="record_ready"
    else HANDOFF_ROUTING_STATUS="watch_ready"; fi
  elif [[ "$HANDOFF_RESOLVED" == 1 && "$HANDOFF_PR_STATE" == "MERGED" ]]; then
    HANDOFF_ROUTING_STATUS="reconcile_required"
  else
    case "$HANDOFF_REASON_CODE" in
      no_associated_pr|commit_not_published|no_matching_pr_range|closed_only)
        HANDOFF_ROUTING_STATUS="publication_required" ;;
      ambiguous) HANDOFF_ROUTING_STATUS="disambiguation_required" ;;
      recorded_commit_missing|recorded_commit_invalid) HANDOFF_ROUTING_STATUS="ledger_repair_required" ;;
      not_handoff) HANDOFF_ROUTING_STATUS="not_handoff" ;;
      *) HANDOFF_ROUTING_STATUS="resolution_unavailable" ;;
    esac
  fi

  HANDOFF_PUBLICATION_REQUIRED=0
  HANDOFF_WATCH_READY=0
  HANDOFF_RECORD_READY=0
  HANDOFF_ROLL_SAFE=0
  [[ "$HANDOFF_ROUTING_STATUS" == "publication_required" ]] && HANDOFF_PUBLICATION_REQUIRED=1
  [[ "$HANDOFF_ROUTING_STATUS" == "watch_ready" ]] && HANDOFF_WATCH_READY=1
  [[ "$HANDOFF_ROUTING_STATUS" == "record_ready" ]] && HANDOFF_RECORD_READY=1
  [[ "$phase" == "seams_in_progress" && "$stage" == "handoff" && "$HANDOFF_ROUTING_STATUS" == "watch_ready" ]] && HANDOFF_ROLL_SAFE=1
  return 0
}

# The single routing function: every legal `seams record` invocation for a
# stage. All read surfaces (`seams state`, rejection messages) and the write
# surface (`seams record` legality) consume this one function, so the agent
# never composes a record command from memory and the surfaces cannot diverge.
# Output lines: record_type|outcome|target|source-hint|use when
# ── Decidable review gates (#62) ─────────────────────────────────────────────
# Tier-scaled changes_requested round caps for the three pre-commit review
# gates (master plan review, seam plan review, and the evidence-first pass on
# a generated report, #61). Table-driven in this one function so the
# tiered-ceremony issue (#63) can re-source the values per tier/config without
# touching enforcement.
review_round_cap() {
  case "$1" in
    1) printf '1' ;;   # t1 review gates dissolve entirely under #63
    2) printf '1' ;;
    3) printf '2' ;;
    *) printf '2' ;;   # unknown/absent tier (the master plan): widest cap
  esac
}

# changes_requested rounds in the CURRENT review loop: consecutive CR records
# of this review type since its last approval. An approval closes the loop; a
# later reopen starts counting from zero.
review_cr_rounds() {
  local root="$1" rel="$2" rtype="$3" count=0 r_record r_outcome _rest
  while IFS=$'\t' read -r r_record r_outcome _rest; do
    [[ "$r_record" == "$rtype" ]] || continue
    case "$r_outcome" in
      changes_requested) count=$((count + 1)) ;;
      approved|approved_with_notes) count=0 ;;
    esac
  done < <(artifact_record_rows "$root" "$rel")
  printf '%s' "$count"
}

# Severity scan: count numbered findings in review details and their
# [blocker]/[note] tags (a 'severity: blocker|note' line inside the finding
# also counts). With no numbered findings the whole details text is one
# finding. Output: "<findings> <blockers> <notes> <untagged>".
details_severity_scan() {
  printf '%s\n' "$1" | awk '
    function flush() {
      if (initem) { if (b) blockers++; else if (nt) notes++; else untagged++ }
      initem = 0; b = 0; nt = 0
    }
    {
      l = tolower($0)
      if ($0 ~ /^[[:space:]]*[0-9]+[.)]/) { flush(); initem = 1; findings++ }
      hasb = (l ~ /\[blocker\]/ || l ~ /(^|[[:space:]])severity:[[:space:]]*blocker/)
      hasn = (l ~ /\[note\]/ || l ~ /(^|[[:space:]])severity:[[:space:]]*note/)
      if (hasb) { gb = 1; if (initem) b = 1 }
      if (hasn) { gn = 1; if (initem) nt = 1 }
    }
    END {
      flush()
      if (findings == 0) { findings = 1; if (gb) blockers = 1; else if (gn) notes = 1; else untagged = 1 }
      printf "%d %d %d %d", findings + 0, blockers + 0, notes + 0, untagged + 0
    }
  '
}

# Lint-not-review: findings a lint could express are illegal review findings.
# The pattern surface mirrors what `seams matter --check` covers — body length
# vs tier guideline, required/forbidden sections, Human Summary constraints,
# comment tense, citation shape, front-matter schema. Advisory count only; the
# hard guarantee is the lint-clean precondition on review verdicts.
details_lint_shaped_count() {
  printf '%s\n' "$1" | awk '
    function lintish(l) {
      if (l ~ /[0-9]+ (nonblank )?lines/ && l ~ /(guideline|cap|limit|length|long)/) return 1
      if (l ~ /(too long|body length|line count|word count|length guideline)/) return 1
      if (l ~ /front[- ]matter/) return 1
      if (l ~ /(missing|absent|renamed).*(section|heading)/) return 1
      if (l ~ /(section|heading).*(missing|absent|renamed)/) return 1
      if (l ~ /(wording|phrasing|typo|reword|rephrase)/) return 1
      if (l ~ /(past|present)[- ]tense/) return 1
      if (l ~ /citation (format|shape|style)/) return 1
      return 0
    }
    {
      l = tolower($0)
      if ($0 ~ /^[[:space:]]*[0-9]+[.)]/) { if (initem && hit) count++; initem = 1; hit = 0; findings++ }
      if (lintish(l)) { ghit = 1; if (initem) hit = 1 }
    }
    END {
      if (initem && hit) count++
      if (findings == 0 && ghit) count = 1
      printf "%d", count + 0
    }
  '
}

# Loop-spiral escalation packet: the compact human-facing summary printed when
# a changes_requested would exceed the gate's round cap. A round this deep is
# an anomaly, not routine — the human decides, never the loop.
escalation_packet() {
  local root="$1" rel="$2" rtype="$3" tier="$4" cap="$5" prior="$6"
  local lf rounds n i start ts det counts _f b nt _u first
  lf="$(records_ledger "$root")"
  printf 'Escalation packet — %s\n' "$rel"
  printf '  gate: %s   tier: %s   round cap: %s   changes_requested rounds this loop: %s\n' "$rtype" "$tier" "$cap" "$prior"
  if [[ -n "$lf" && -f "$lf" ]]; then
    rounds="$(ART="$rel" RT="$rtype" yq ea -p json -o json -I0 \
      '[.] | map(select(.artifact == strenv(ART) and .record == strenv(RT) and .outcome == "changes_requested"))' \
      "$lf" 2>/dev/null || printf '[]')"
    n="$(printf '%s' "$rounds" | yq -p json 'length' 2>/dev/null || printf 0)"
    start=$(( n - prior )); (( start < 0 )) && start=0
    for ((i = start; i < n; i++)); do
      ts="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].recorded_at // \"\"")"
      det="$(printf '%s' "$rounds" | yq -p json -oy -r ".[$i].details // \"\"")"
      counts="$(details_severity_scan "$det")"; read -r _f b nt _u <<<"$counts"
      first="$(printf '%s\n' "$det" | sed -n '1s/^[[:space:]]*//p' | cut -c1-100)"
      printf '  round %d (%s): %s blocker(s), %s note(s) — %s\n' "$((i - start + 1))" "${ts:-?}" "$b" "$nt" "${first:-no details}"
    done
  fi
  printf '  what changed between rounds: seams feedback %s (verbatim findings, digest currency per round)\n' "$rel"
  printf '  remediation cost so far: %s recorded round(s) plus their re-verification cascades; seams summary for session cost\n' "$prior"
  printf 'Human options (choose one):\n'
  printf '  accept-with-notes  the remaining findings ride as notes: record approved_with_notes --details "<notes>"\n'
  printf '  one more round     the human authorizes it: re-run this exact record with --escalate "<who authorized / why>"\n'
  printf '  re-scope           the slice is too large or the spec is ambiguous: record superseded and re-carve smaller\n'
  printf '  swap perspective   brief a differently-primed reviewer (different vendor/lens) for ONE round instead of another round of the same reviewer, then record its verdict with --escalate\n'
}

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
      printf '%s|approved_with_notes||agent-session:<reviewer-session-id>|approves; the notes bind the NEXT stage, never edits to this artifact (artifact edits need changes_requested)\n' "$rev_rec"
      printf '%s|changes_requested||agent-session:<reviewer-session-id>|the reviewer requires another revision\n' "$rev_rec"
      ;;
    report_review|report_revision)
      printf '%s|approved||agent-session:<reviewer-session-id>|the report reviewer approves the report as-is\n' "$rev_rec"
      printf '%s|approved_with_notes||agent-session:<reviewer-session-id>|approves; the notes bind the NEXT stage, never edits to this artifact (artifact edits need changes_requested)\n' "$rev_rec"
      printf '%s|changes_requested|implementation|agent-session:<reviewer-session-id>|a code/test/behavior fix is required; reopens implementation\n' "$rev_rec"
      printf '%s|changes_requested|report|agent-session:<reviewer-session-id>|only the report document needs revision\n' "$rev_rec"
      ;;
    implementation_revision)
      printf 'implementation|verified||verifier-session:<verifier-session-id>|the repair is re-verified: a fresh digest-current verified on the report re-legalizes review (requires --evidence <seams-verify-run-id>) (FR-15)\n'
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
    t1_fix)
      printf 'implementation|verified||agent-session:<fixer-session-id>|the t1 fix is implemented and ONE verification executed — bind the capture with --evidence <seams-verify-run-id> (the non-negotiable t1 floor, #63)\n'
      ;;
    research_open)
      printf 'research|started||agent-session:<coordinator-session-id>|the inquiry is opened; the report declares the question\n'
      ;;
    research_active)
      printf 'research|complete||agent-session:<coordinator-session-id>|the inquiry is answered; the report carries the findings\n'
      ;;
    slot_commit)
      printf 'slot_commit|committing||agent-session:<implementer-session-id>|slot %s is next: record the restart-safe intent before creating its commit (one record, one slot)\n' "${SLOT_NEXT:-c?}"
      ;;
    slot_commit_reconcile)
      printf 'slot_commit|committed||commit:<sha>|slot %s intent is pending: inspect HEAD and record the already-created slot commit (requires --evidence <seams-verify-run-id>)\n' "${SLOT_NEXT:-c?}"
      ;;
    implementation_resume)
      if [[ -n "$SLOT_TOTAL" ]]; then
        printf 'implementation|verified||verifier-session:<verifier-session-id>|verification passed; bind the non-slot extended-pass run-id with --evidence (slot smoke captures are rejected)\n'
      else
        printf 'implementation|verified||verifier-session:<verifier-session-id>|verification passed for the implemented seam\n'
      fi
      ;;
    apply_plan_update)
      printf 'implementation|verified||agent-session:<planner-session-id>|the reviewed plan-only update has been applied and checked\n'
      ;;
    commit)
      if [[ "$kind" == "master_plan" ]]; then
        printf 'commit|committing||agent-session:<github-session-id>|the master-plan (base PR) commit is about to be created (restart-safe intent)\n'
        printf 'commit|committed||commit:<sha>|the master-plan commit exists on the base branch; record its SHA\n'
      else
        printf 'commit|committing||agent-session:<github-session-id>|a seam commit is about to be created (restart-safe intent)\n'
        printf 'commit|committed||commit:<sha>|the seam commit exists; record its SHA\n'
      fi
      ;;
    commit_reconcile)
      printf 'commit|committed||commit:<sha>|reconcile the in-progress commit by recording its SHA\n'
      ;;
    handoff)
      if [[ "$kind" == "master_plan" ]]; then
        printf 'handoff|complete||pr:<base-pr-url-or-number>|the issue-titled base PR from the master-plan commit is open (verified live via gh; the record binds to the PR head)\n'
        printf '%s|changes_requested||agent-session:<reviewer-session-id>|review feedback reopens the master plan\n' "$rev_rec"
      elif [[ "$kind" == "seam_report" ]]; then
        printf 'handoff|complete||pr:<pr-url-or-number>|required PR, CI, and automated review are all-clear (verified live via gh; the record binds to the PR head)\n'
        printf '%s|changes_requested|implementation|agent-session:<reviewer-session-id>|CI/review feedback requires a code fix; reopens implementation\n' "$rev_rec"
        printf '%s|changes_requested|report|agent-session:<reviewer-session-id>|CI/review feedback requires only report revisions\n' "$rev_rec"
      else
        printf 'handoff|complete||pr:<pr-url-or-number>|required PR, CI, and automated review are all-clear (verified live via gh; the record binds to the PR head)\n'
        # A t1 scope has no review record type; CI/review feedback on a t1
        # seam escalates the seam (tier record below) instead of reopening a
        # review loop that does not exist (#63).
        if [[ -n "$rev_rec" ]]; then
          printf '%s|changes_requested||agent-session:<reviewer-session-id>|CI/review feedback reopens this plan-only seam\n' "$rev_rec"
        fi
      fi
      ;;
    complete)
      if [[ "$kind" == "seam_report" ]]; then
        printf '%s|changes_requested|implementation|agent-session:<reviewer-session-id>|a post-handoff finding requires a code fix; reopens the shipped seam\n' "$rev_rec"
        printf '%s|changes_requested|report|agent-session:<reviewer-session-id>|a post-handoff finding requires only report revisions\n' "$rev_rec"
        # Human PR-review feedback after handoff:complete — without this record
        # the rework is invisible to seams progress (issue #7 §11: the ledger
        # had no record type for it).
        printf 'post_handoff_review|changes_requested|implementation|gh:<pr-review-url>|a human PR review after handoff requires a code fix; reopens the shipped seam\n'
        printf 'post_handoff_review|changes_requested|report|gh:<pr-review-url>|a human PR review after handoff requires only report revisions\n'
      fi
      ;;
    scope_open)
      printf 'scope|recorded||agent-session:<planner-session-id>|the seam scope is complete; --details carries the one-line tier justification (#63) and the fields become the routing input for downstream dispatches\n'
      ;;
    scope_recorded) ;;
    # A broken recorded-slot contract permits only the trailing supersede row.
    slot_blocked|report_blocked|plan_locked|superseded|master_plan_approved|report_write) ;;
  esac
  # Tiered ceremony (#63): escalation (t1→t2→t3) is free and unilateral — any
  # working agent records it and continues under the higher tier from that
  # point. De-escalation requires the human (source human:<attribution>).
  # Asymmetric friction is the design; the tier decision itself is never a
  # review surface.
  # Blocked stages (FR-15 repair, broken slot contracts, unsupported reports)
  # stay fail-closed and tight: their escape hatches are fresh evidence or
  # supersede, never a tier change.
  local tc_t tc_cur="${ART_TIER:-}"
  case "$kind" in
    seam_scope|seam_plan|seam_report)
      case "$stage" in
        superseded|complete|plan_locked|implementation_revision|slot_blocked|report_blocked) ;;
        *)
          if [[ "$tc_cur" == 1 || "$tc_cur" == 2 || "$tc_cur" == 3 ]]; then
            for tc_t in 2 3; do
              if (( tc_t > tc_cur )); then
                printf 'tier|escalated|%s|agent-session:<session-id>|mid-seam complexity: promote this seam to t%s and continue under the higher tier (free and unilateral; no approval needed)\n' "$tc_t" "$tc_t"
              fi
            done
            for tc_t in 1 2; do
              if (( tc_t < tc_cur )); then
                printf 'tier|deescalated|%s|human:<who-or-channel>|the HUMAN lowered this seam to t%s — agents never de-escalate; --details carries the human'\''s instruction\n' "$tc_t" "$tc_t"
              fi
            done
          fi ;;
      esac ;;
  esac
  # Superseding stays legal for seam artifacts until handoff completes.
  case "$kind" in
    seam_scope)
      case "$stage" in
        superseded|complete) ;;
        *) printf 'supersede|superseded||agent-session:<coordinator-session-id>|abandon this scope (terminal; re-carve writes a fresh one)\n' ;;
      esac ;;
    seam_plan|seam_report)
      case "$stage" in
        complete|superseded|plan_locked) ;;
        *) printf 'supersede|superseded||agent-session:<coordinator-session-id>|abandon this artifact (terminal)\n' ;;
      esac ;;
  esac
  return 0
}

# Outcomes whose entire purpose is to hand feedback to the next agent must
# carry that feedback inline, so a restart or context loss never strands the
# findings. Clean approvals and lifecycle transitions do not.
record_requires_details() {
  # recorded: the scope record carries the one-line tier justification (#63).
  # escalated/deescalated: the tier change carries its one-line reason (#63).
  case "$1" in changes_requested|approved_with_notes|recorded|escalated|deescalated) return 0 ;; *) return 1 ;; esac
}

format_legal_record() {
  local rel="$1" kind="$2" rtype="$3" outcome="$4" target="$5" src="$6" det=""
  if record_requires_details "$outcome"; then
    case "$outcome" in
      recorded) det=' --details "<one-line tier justification>"' ;;
      escalated|deescalated) det=' --details "<one-line reason>"' ;;
      *) det=' --details "<findings>"' ;;
    esac
  fi
  if [[ "$rtype" == "slot_commit" ]]; then
    printf 'seams record %s --outcome %s --slot %s%s --source %s%s%s' \
      "$rel" "$outcome" "${SLOT_NEXT:-c?}" "${target:+ --target $target}" "$src" \
      "$([[ "$outcome" == committed ]] && printf ' --evidence <seams-verify-run-id>')" "$det"
  else
    printf 'seams record %s --outcome %s%s --source %s%s%s' \
      "$rel" "$outcome" "${target:+ --target $target}" "$src" \
      "$([[ "$rtype" == implementation && "$outcome" == verified ]] && { [[ "$kind" == seam_report || "$kind" == seam_scope ]] || [[ "$kind" == seam_plan && -n "$SLOT_TOTAL" ]]; } && printf ' --evidence <seams-verify-run-id>')" "$det"
  fi
}

derived_record_hint() {
  local rel="$1" stage="$2" kind="$3" wanted="${4:-}" rtype outcome target src use
  while IFS='|' read -r rtype outcome target src use; do
    [[ -n "$rtype" ]] || continue
    if [[ -z "$wanted" || "$outcome" == "$wanted" ]]; then
      format_legal_record "$rel" "$kind" "$rtype" "$outcome" "$target" "$src"
      return 0
    fi
  done < <(legal_records "$stage" "$kind")
  return 1
}

no_legal_records_recovery() {
  local stage="$1" kind="$2"
  case "$stage" in
    plan_locked) printf "act on the matching report; run 'seams state' for its next action" ;;
    superseded) printf 'carve a fresh seam; this artifact is terminal' ;;
    complete) printf 'carve a fresh seam; this artifact is complete' ;;
    master_plan_approved) printf 'carve the next seam from the approved master plan' ;;
    *) printf "run 'seams state' for the next action" ;;
  esac
}

record_show_verified_remediation() {
  local rel="$1" stage="$2" kind="$3" binding_state="$4" hint
  if hint="$(derived_record_hint "$rel" "$stage" "$kind" verified)"; then
    case "$binding_state" in
      legacy)
        # TODO @agent: CH-002 will replace this hint with the one-step legacy-binding refresh step.
        printf 'stale; record a fresh verified: `%s`' "$hint"
        ;;
      stale) printf 'record a fresh verified after re-running verification: `%s`' "$hint" ;;
      *) return 1 ;;
    esac
  else
    printf 'no verified record is legal at stage %s — %s' "$stage" "$(no_legal_records_recovery "$stage" "$kind")"
  fi
}

print_legal_records() {
  local rel="$1" stage="$2" kind="$3" any=0 rtype outcome target src use command
  while IFS='|' read -r rtype outcome target src use; do
    [[ -n "$rtype" ]] || continue
    any=1
    command="$(format_legal_record "$rel" "$kind" "$rtype" "$outcome" "$target" "$src")"
    printf '  %s\n      use when: %s\n' "$command" "$use"
  done < <(legal_records "$stage" "$kind")
  if [[ "$any" != 1 ]]; then
    printf '  (no records are legal for this artifact right now)\n'
    printf '  recovery: %s\n' "$(no_legal_records_recovery "$stage" "$kind")"
  fi
}

record_role_for() {
  local rtype="$1" outcome="$2" kind="$3"
  case "$rtype" in
    master_plan_review) printf 'master-plan-reviewer' ;;
    plan_review) printf 'seam-plan-reviewer' ;;
    report_review) printf 'seam-report-reviewer' ;;
    post_handoff_review) printf 'human' ;;
    *_human) printf 'human' ;;
    implementation)
      if [[ "$outcome" == "started" ]]; then printf 'seam-implementer'
      elif [[ "$kind" == "seam_plan" && "$(printf '%s' "$PLAN_KIND")" == "plan_only" ]]; then printf 'master-planner'
      else printf 'seam-verifier'; fi ;;
    slot_commit) printf 'seam-implementer' ;;
    commit|handoff) printf 'seam-github' ;;
    research) printf 'coordinator' ;;
    tier) if [[ "$outcome" == "deescalated" ]]; then printf 'human'; else printf 'agent'; fi ;;
    supersede) printf 'coordinator' ;;
    *) printf 'unknown' ;;
  esac
}

record_append() {
  local root="$1" rel="$2" rtype="$3" role="$4" outcome="$5" target="$6" source="$7" sha="$8" digest="$9" details="${10:-}" evidence="${11:-}" evidence_digest="${12:-}" slot="${13:-}" slot_row="${14:-}" bscheme="${15:-}" bdigest="${16:-}" tree_hash="${17:-}" escalation="${18:-}"
  local lf ts issue
  lf="$(records_ledger "$root")"; [[ -n "$lf" ]] || die "no issue configured; run 'seams setup' first"
  mkdir -p "$(dirname "$lf")"
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; issue="$(seams_issue "$root")"
  ISSUE="$issue" ARTIFACT="$rel" DIGEST="$digest" RECORD="$rtype" ROLE="$role" OUTCOME="$outcome" TARGET="$target" SOURCE="$source" SHA="$sha" DETAILS="$details" EVIDENCE="$evidence" EVIDIGEST="$evidence_digest" SLOT="$slot" SLOTROW="$slot_row" BSCHEME="$bscheme" BDIGEST="$bdigest" TREEHASH="$tree_hash" ESCALATION="$escalation" TS="$ts" \
  yq -n -o json -I0 '{"schema_version":1,"issue":strenv(ISSUE),"artifact":strenv(ARTIFACT),"digest":strenv(DIGEST),"record":strenv(RECORD),"role":strenv(ROLE),"outcome":strenv(OUTCOME),"target":(strenv(TARGET) | select(. != "") // null),"source":strenv(SOURCE),"sha":(strenv(SHA) | select(. != "") // null),"details":(strenv(DETAILS) | select(. != "") // null),"evidence":(strenv(EVIDENCE) | select(. != "") // null),"evidence_digest":(strenv(EVIDIGEST) | select(. != "") // null),"recorded_at":strenv(TS)} | with(select(strenv(SLOT) != ""); .slot = strenv(SLOT) | .slot_row = strenv(SLOTROW)) | with(select(strenv(BSCHEME) != ""); .binding_scheme = strenv(BSCHEME) | .binding_digest = strenv(BDIGEST)) | with(select(strenv(TREEHASH) != ""); .tree_hash = strenv(TREEHASH)) | with(select(strenv(ESCALATION) != ""); .escalation = strenv(ESCALATION))' >> "$lf" \
    || die "failed to append record to ledger"
  ledger_invalidate   # the cached LEDGER_TSV is stale the moment we append
}

# seams record --show <artifact> — the evidence-audit view: every ledger
# record for one artifact mapped to its source, digest currency, bound SHA,
# and evidence file (resolvable? digest still matching?). Issue #7 ask.jsonl
# (GH-909): a reviewer verifying recorded approvals and their claimed evidence
# had no query surface — records existed but nothing mapped outcomes to their
# sources. Read-only.
cmd_record_show() {
  local requested="$1" root rel lf cur recs n i
  [[ -n "$requested" ]] || die "usage: seams record --show <artifact>"
  root="$(project_root)"
  rel="$(resolve_artifact_rel "$root" "$requested")"
  lf="$(records_ledger "$root")"
  [[ -n "$lf" && -f "$lf" ]] || { printf '# Record audit — %s\n\nNo records ledger yet.\n' "$rel"; return 0; }
  cur="$(sha256_file "$root/$rel" 2>/dev/null || true)"
  recs="$(ART="$rel" yq ea -p json -o json -I0 '[.] | map(select(.artifact == strenv(ART)))' "$lf" 2>/dev/null || printf '[]')"
  n="$(printf '%s' "$recs" | yq -p json 'length' 2>/dev/null || printf 0)"
  printf '# Record audit — %s\n\nrecords: %s   ledger: %s\n' "$rel" "$n" "${lf#"$root"/}"
  [[ "$n" -eq 0 ]] && return 0
  local ts record role outcome target source sha digest evidence evdigest details slot slot_row dstate estate
  local bscheme bdigest current_binding bstate rtree tstate cur_tree="" audit_stage audit_kind
  artifact_stage "$root" "$rel"
  audit_stage="$STAGE"; audit_kind="$ART_KIND"
  cur_tree="$(seam_tree_hash "$root" "$rel")"
  for ((i=0; i<n; i++)); do
    ts="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].recorded_at // \"\"")"
    record="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].record // \"\"")"
    role="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].role // \"\"")"
    outcome="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].outcome // \"\"")"
    target="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].target // \"\"")"
    source="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].source // \"\"")"
    sha="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].sha // \"\"")"
    digest="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].digest // \"\"")"
    bscheme="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].binding_scheme // \"\"")"
    bdigest="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].binding_digest // \"\"")"
    evidence="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].evidence // \"\"")"
    evdigest="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].evidence_digest // \"\"")"
    details="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].details // \"\" | length")"
    slot="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].slot // \"\"")"
    slot_row="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].slot_row // \"\"")"
    rtree="$(printf '%s' "$recs" | yq -p json -oy -r ".[$i].tree_hash // \"\"")"
    dstate="stale (artifact edited since)"
    [[ -n "$digest" && "$digest" == "$cur" ]] && dstate="current"
    printf '\n%2d. %s  %s:%s%s%s\n' "$((i + 1))" "${ts:-?}" "$record" "$outcome" "${target:+ (target: $target)}" "${slot:+ (slot: $slot)}"
    printf '    role: %-22s source: %s\n' "$role" "$source"
    printf '    artifact digest: %s\n' "$dstate"
    # Execution integrity (issue #60): verified currency is the tree binding,
    # never the artifact digest — prose edits cannot stale executed evidence.
    if [[ "$outcome" == "verified" ]]; then
      if [[ -z "$rtree" || "$rtree" == "null" ]]; then
        tstate="legacy (no tree hash) — $(record_show_verified_remediation "$rel" "$audit_stage" "$audit_kind" legacy)"
      elif [[ -n "$cur_tree" && "$rtree" == "$cur_tree" ]]; then
        tstate="current (staged/cumulative tree unchanged; prose edits never stale it)"
      else
        tstate="stale (staged/cumulative tree changed since this run) — $(record_show_verified_remediation "$rel" "$audit_stage" "$audit_kind" stale)"
      fi
      printf '    tree binding: %s\n' "$tstate"
    fi
    if [[ -n "$bscheme" ]]; then
      current_binding="$(plan_binding_digest "$root/$rel" "$bscheme" 2>/dev/null || true)"
      bstate="stale (gate contract changed since)"
      [[ -n "$bdigest" && -n "$current_binding" && "$bdigest" == "$current_binding" ]] && bstate="current (gate contract unchanged)"
      printf '    gate binding: %s — %s\n' "$bscheme" "$bstate"
    fi
    [[ -n "$sha" && "$sha" != "null" ]] && printf '    bound sha: %s\n' "$sha"
    if [[ -n "$evidence" && "$evidence" != "null" ]]; then
      if [[ ! -f "$root/$evidence" ]]; then estate="MISSING (file not found)"
      elif [[ -n "$evdigest" && "$evdigest" != "null" && "$(sha256_file "$root/$evidence" 2>/dev/null)" != "$evdigest" ]]; then estate="TAMPERED (digest mismatch)"
      else estate="resolvable, digest intact"; fi
      printf '    evidence: %s — %s\n' "$evidence" "$estate"
    fi
    [[ -n "$details" && "$details" != "0" ]] && printf '    details: %s chars (read them with: seams feedback %s)\n' "$details" "$rel"
    if [[ -n "$slot_row" && "$slot_row" != "null" ]]; then
      printf '    slot_row (reviewed row snapshot):\n'
      slot_row_print '      ' "$slot_row"
    fi
  done
  return 0
}

# seams record <artifact> --outcome <value> --source <structured-evidence>
# The one mutating durable-state command. The CLI infers the record type from
# the artifact and its current ledger stage; it rejects any outcome/source
# combination that is not legal right now and prints the commands that are.
cmd_record() {
  local requested="" outcome="" target="" source="" details="" evidence="" evidence_digest="" slot_opt="" slot_row="" slot_ev_done="" escalate="" show=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --show) show=1; shift ;;
      --outcome) outcome="${2:-}"; shift 2 ;;
      --target)  target="${2:-}"; shift 2 ;;
      --source)  source="${2:-}"; shift 2 ;;
      --details) details="${2:-}"; shift 2 ;;   # inline feedback for the next agent
      --evidence) evidence="${2:-}"; shift 2 ;;  # verify run-id or path; bulk proof by reference
      --escalate) escalate="${2:-}"; shift 2
        [[ "$escalate" == *[![:space:]]* ]] || die "--escalate requires the human authorization as its value (who authorized the over-cap round / why)" ;;
      --slot)    slot_opt="${2:-}"; shift 2 ;;
      --agent)   shift 2 ;;   # usage-log tag; accepted everywhere
      -*) die "unknown record option: $1" ;;
      *) [[ -z "$requested" ]] || die "record takes exactly one artifact"; requested="$1"; shift ;;
    esac
  done
  if [[ "$show" == 1 ]]; then
    [[ -z "$outcome$target$source$details$evidence$slot_opt$escalate" ]] || die "--show is read-only and takes no other record options"
    cmd_record_show "$requested"; return 0
  fi
  [[ -n "$requested" && -n "$outcome" && -n "$source" ]] || die "usage: seams record <artifact> --outcome <value> [--target implementation|report|1|2|3] [--slot c<k>] --source <structured-evidence> [--escalate <human-authorization>]"
  case "$target" in ""|implementation|report|1|2|3) ;; *) die "--target must be implementation|report (or the tier 1|2|3 for a tier record, #63)" ;; esac

  local root dir plan configured_abs file file_dir rel
  root="$(project_root)"; dir="$(artifact_dir "$root")"; plan="$(seams_plan_path "$root")"
  load_toml "$root" || true
  case "$(printf '%s' "$TOML_DONE" | tr '[:upper:]' '[:lower:]')" in 1|true|yes|done) die "session is done; run 'seams set done false' before recording on an artifact" ;; esac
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

  # Spike-first carving gate: while the master plan is a draft (not approved,
  # digest-current), only research seams may record. Implementation work still
  # requires the approved plan; approval is the key that unlocks writing code.
  # Scope records themselves (recorded/superseded/tier changes) are carving
  # acts and stay legal while the plan is a draft; a Tier 1 fixer lifecycle on
  # the scope (#63: verified/commit/handoff) is implementation work and stays
  # behind the approved master plan like every other implementation record.
  local spike_scope_exempt=0
  if [[ "$artifact_kind" == "seam_scope" ]]; then
    case "$outcome" in recorded|superseded|escalated|deescalated) spike_scope_exempt=1 ;; esac
  fi
  if [[ "$TOML_WORKFLOW" == "spike-first" && "$artifact_kind" != "master_plan" \
        && "$spike_scope_exempt" == 0 \
        && "$(fm_get "$file" '.seam_kind')" != "research" ]]; then
    local mp_approved=0 mp_stage=""
    if [[ -n "$configured_abs" ]]; then
      artifact_stage "$root" "${configured_abs#"$canonical_root"/}"
      mp_stage="$STAGE"
      [[ "$STAGE" == "master_plan_approved" ]] && mp_approved=1
    fi
    if [[ "$mp_approved" != 1 ]]; then
      case "$mp_stage" in
        commit|commit_reconcile|handoff) die "the master plan is approved but not yet published: commit it and open the issue-titled base PR (run 'seams state' for the exact records) before implementation seams" ;;
        *) die "the draft master plan hosts research seams only; implementation seams need the approved master plan (submit the draft for review first)" ;;
      esac
    fi
  fi

  artifact_stage "$root" "$rel"

  slot_record_reject() {
    {
      printf '[seams] ERROR: %s\n' "$1"
      printf 'The only legal records right now are:\n'
      print_legal_records "$rel" "$STAGE" "$ART_KIND"
    } >&2
    exit 1
  }

  # Seam plans are linted before their first slot record. Once a slot exists,
  # artifact_stage owns the complete fail-closed contract via slot_blocked.
  if [[ "$artifact_kind" == "seam_plan" && -z "$(slot_committed_rows "$root" "$rel")" ]]; then
    local record_slot_findings
    if ! record_slot_findings="$(slot_lint_findings "$file")"; then
      die "slot contract violation(s) in $file:"$'\n'"$record_slot_findings"
    fi
  fi
  if [[ -n "$slot_opt" && ! "$slot_opt" =~ ^c[1-9][0-9]*$ ]]; then
    slot_record_reject "--slot takes exactly one slot id like c2 (got '$slot_opt'); there is no range form — one record, one slot"
  fi
  if [[ "$STAGE" == "slot_blocked" && "$outcome" != "superseded" ]]; then
    {
      printf '[seams] ERROR: the recorded slot contract for %s is blocked:\n%s\n' "$rel" "$SLOT_BLOCK_FINDINGS"
      printf 'restore the plan bytes exactly (byte-exact restoration restores the approved digest and resumes the loop), or record superseded; the sanctioned repair lane ships with FR-15\n'
      printf 'The only legal records right now are:\n'
      print_legal_records "$rel" "$STAGE" "$ART_KIND"
    } >&2
    exit 1
  fi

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
  # Handoff evidence is live, not syntactic. Verified completion reuses the
  # same immutable commit-range proof as `seams handoff` and `roll-check`; the
  # observed remote head OID is stored even when it is a fixup descendant that
  # is not present locally. SEAMS_PR_VERIFY=off is the sole explicit bypass and
  # leaves sha null so the unverified action remains visible.
  if [[ "$outcome" == "committed" && -n "$slot_opt" ]] && lc_slot_recorded "$slot_opt"; then
    resolve_commit_source
    local recorded_slot_sha; recorded_slot_sha="$(lc_slot_sha "$slot_opt")"
    [[ "$recorded_slot_sha" == "$sha" ]] && { printf 'already recorded: committed --slot %s %s for %s\n' "$slot_opt" "${sha:0:9}" "$rel"; return 0; }
    die "conflicting commit already recorded for slot $slot_opt: ${recorded_slot_sha:0:9}"
  fi
  if [[ "$outcome" == "committing" && -n "$slot_opt" && "$LC_SLOT_INTENT" == "$slot_opt" ]] && lc_slot_intent_current; then
    printf 'already recorded: committing --slot %s for %s\n' "$slot_opt" "$rel"
    return 0
  fi
  if [[ -n "$slot_opt" && "$STAGE" != "slot_commit" && "$STAGE" != "slot_commit_reconcile" ]]; then
    slot_record_reject "--slot is not a legal option for $rel at stage '$STAGE'"
  fi
  if [[ "$STAGE" == "slot_commit" || "$STAGE" == "slot_commit_reconcile" ]]; then
    if [[ -n "$slot_opt" && "$slot_opt" != "$SLOT_NEXT" ]]; then
      slot_record_reject "slot records close slots in order; the only recordable slot right now is $SLOT_NEXT"
    fi
    if [[ -z "$slot_opt" && ( "$outcome" == "committing" || "$outcome" == "committed" ) ]]; then
      slot_record_reject "slot records must name their slot: --slot $SLOT_NEXT"
    fi
  fi
  if [[ "$outcome" == "committed" && -z "$slot_opt" && -n "$LC_COMMIT_SHA" ]]; then
    resolve_commit_source
    [[ "$LC_COMMIT_SHA" == "$sha" ]] && { printf 'already recorded: committed %s for %s\n' "${sha:0:9}" "$rel"; return 0; }
    die "conflicting commit already recorded: ${LC_COMMIT_SHA:0:9}"
  fi

  # Idempotency: re-recording an already-current fact is a restart-safe no-op.
  local noop=0
  case "$outcome" in
    approved|approved_with_notes|changes_requested)
      if [[ "$ART_KIND" == "seam_report" ]] && { \
           [[ "$outcome" == "changes_requested" && "$target" == "implementation" ]] || \
           [[ "$LC_REPAIR" == 1 && "$LC_REPAIR_FRESH" == 0 ]] || \
           [[ "$LC_REPAIR" == 1 && "$outcome" != "changes_requested" ]]; }; then
        : # FR-15: findings that open a round, blocked review outcomes, and
          # fresh-round approvals must reach legality or append replay facts.
      else
        case "$source" in
          discuss-session:*)
            [[ "$LC_HUMAN" == "$outcome" && "$LC_HUMAN_TARGET" == "$target" ]] && lc_human_fact_current && noop=1 ;;
          agent-session:*)
            [[ "$LC_REVIEW" == "$outcome" && "$LC_REVIEW_TARGET" == "$target" ]] && lc_review_fact_current && noop=1 ;;
        esac
      fi ;;
    started|verified|recorded)
      if [[ "$outcome" == "verified" && "$LC_REPAIR" == 1 && "$LC_REPAIR_FRESH" == 0 ]]; then
        : # Round-N verification appends instead of no-op'ing on round N-1.
      elif [[ "$outcome" == "verified" ]]; then
        # Tree-bound currency (issue #60): re-recording verified for the same
        # staged/cumulative tree is a restart-safe no-op.
        lc_impl_verified_current && noop=1
      else
        [[ "$LC_IMPL" == "$outcome" ]] && lc_current "$LC_IMPL" "$LC_IMPL_DIGEST" && noop=1
      fi ;;
    committing) lc_committing_current && noop=1 ;;
    complete) [[ "$LC_HANDOFF" == "complete" ]] && noop=1 ;;
    # Tier changes (#63): re-recording the tier the seam already carries is a
    # restart-safe no-op.
    escalated|deescalated) [[ -n "$LC_TIER" && "$LC_TIER" == "$target" ]] && noop=1 ;;
    superseded) [[ "$LC_SUPERSEDED" == 1 ]] && noop=1 ;;
  esac
  if [[ "$noop" == 1 ]]; then printf 'already recorded: %s for %s\n' "$outcome" "$rel"; return 0; fi

  # Legality: the outcome/target pair must be in the routing function's legal
  # set for this artifact at this stage. Several rows may share an outcome and
  # target while requiring different evidence (e.g. a reviewer-relayed
  # agent-session finding vs a human gh: PR review post-handoff) — prefer the
  # row whose evidence prefix matches the provided source, falling back to the
  # first outcome/target match so the error message still shows a valid form.
  local rtype="" src_hint="" l_rtype l_outcome l_target l_src _l_use first_rtype="" first_src=""
  while IFS='|' read -r l_rtype l_outcome l_target l_src _l_use; do
    [[ -n "$l_rtype" ]] || continue
    [[ "$l_outcome" == "$outcome" && "$l_target" == "$target" ]] || continue
    [[ -n "$first_rtype" ]] || { first_rtype="$l_rtype"; first_src="$l_src"; }
    if [[ "$source" == "${l_src%%:*}":* ]]; then rtype="$l_rtype"; src_hint="$l_src"; break; fi
  done < <(legal_records "$STAGE" "$ART_KIND")
  [[ -z "$rtype" && -n "$first_rtype" ]] && { rtype="$first_rtype"; src_hint="$first_src"; }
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
  if [[ "$rtype" == "implementation" && "$outcome" == "verified" ]]; then
    if [[ "$ART_KIND" == "seam_report" && -z "$evidence" ]]; then
      slot_record_reject "repair verified requires --evidence <seams-verify-run-id> — the fresh extended-pass capture (FR-15)"
    fi
    if [[ "$ART_KIND" == "seam_scope" && -z "$evidence" ]]; then
      slot_record_reject "t1 verified requires --evidence <seams-verify-run-id> — the tier-1 floor is one executed verification with captured evidence (#63)"
    fi
    if [[ "$ART_KIND" == "seam_plan" && "$STAGE" == "implementation_resume" && -n "$SLOT_TOTAL" && -z "$evidence" ]]; then
      slot_record_reject "multi-slot verified requires --evidence <seams-verify-run-id> — the verifier's non-slot extended-pass capture (or authorized e2e report path)"
    fi
    if [[ -n "$evidence" && ( "$ART_KIND" == "seam_report" || "$ART_KIND" == "seam_scope" || "$STAGE" == "implementation_resume" ) ]]; then
      local vev_findings vev_adopt_tmp
      if ! slot_evidence_pin "$root" "$evidence"; then
        [[ -n "$EV_SNAP" ]] && rm -f "$EV_SNAP"
        slot_record_reject "--evidence must resolve to a regular file (a 'seams verify' run-id or a path): $evidence"
      fi
      vev_findings="$(verified_evidence_findings "$EV_SNAP" "$(fm_get "$file" '.seam_id')")"
      if [[ -n "$vev_findings" ]]; then rm -f "$EV_SNAP"; EV_SNAP=""; slot_record_reject "$vev_findings"; fi
      vev_adopt_tmp="$(mktemp "${TMPDIR:-/tmp}/seams-verifiedadopt.XXXXXX")" || { rm -f "$EV_SNAP"; die "failed to create evidence adoption buffer"; }
      if slot_evidence_adopt "$root" >"$vev_adopt_tmp"; then
        rm -f "$vev_adopt_tmp"
      else
        vev_findings="$(cat "$vev_adopt_tmp")"; rm -f "$vev_adopt_tmp" "$EV_SNAP"; EV_SNAP=""
        slot_record_reject "${vev_findings:-failed to adopt validated verified evidence}"
      fi
      rm -f "$EV_SNAP"; EV_SNAP=""; slot_ev_done=1
    fi
  fi
  [[ "$outcome" == "committed" ]] && resolve_commit_source

  # Execution-integrity commit gate (issue #60): committing/committed on a
  # verified-gated artifact require a verified record whose tree hash equals
  # the tree being committed — direct tree equality, not a digest chain
  # through prose. Legacy verified records without a tree hash never satisfy
  # this gate; they demand one fresh verify.
  if [[ -z "$slot_opt" && ( "$outcome" == "committed" || "$outcome" == "committing" ) ]]; then
    local gate_verified=0 gate_tree="" gate_desc=""
    if [[ "$ART_KIND" == "seam_report" && "$PLAN_KIND" != "research" ]]; then gate_verified=1
    elif [[ "$ART_KIND" == "seam_plan" && "$PLAN_KIND" == "plan_only" ]]; then gate_verified=1
    # A t1 scope commit carries the same execution-integrity gate (#63): the
    # floor is one executed verification bound to the exact tree committed.
    elif [[ "$ART_KIND" == "seam_scope" ]]; then gate_verified=1; fi
    if [[ "$gate_verified" == 1 ]]; then
      if [[ "$outcome" == "committed" ]]; then
        gate_tree="$(commit_tree_hash "$root" "$sha")"; gate_desc="the tree of commit ${sha:0:9}"
      else
        gate_tree="$(staged_tree_hash "$root")"; gate_desc="the staged tree about to be committed"
      fi
      [[ -n "$gate_tree" ]] || die "cannot resolve $gate_desc — fix the repository/index state and retry"
      seam_verified_for_tree "$root" "$rel" "$gate_tree" || \
        die "'$outcome' requires verified evidence for the exact tree being committed: no verified record binds tree ${gate_tree:0:12}. Run the verifier against this change (seams verify … then record verified with its run-id) and retry; a verified bound to an earlier tree — or a legacy record without a tree hash — never satisfies the commit gate."
    fi
  fi

  if [[ "$rtype" == "handoff" && "$outcome" == "complete" ]]; then
    if [[ "${SEAMS_PR_VERIFY:-on}" == "off" ]]; then
      log "SEAMS_PR_VERIFY=off — recording handoff WITHOUT verifying $source against GitHub"
    else
      if resolve_handoff_pr "$root" "$rel" "${source#pr:}"; then
        sha="$HANDOFF_PR_HEAD_OID"
      else
        die "cannot verify '$source' for handoff completion (${HANDOFF_REASON_CODE}): $HANDOFF_REASON"
      fi
    fi
  fi

  # A report's final commit must retain every already-recorded slot commit.
  if [[ "$artifact_kind" == "seam_report" && "$outcome" == "committed" && -n "$RELATED_PLAN_REL" ]]; then
    local ancestor_slot ancestor_sha
    while IFS=$'\t' read -r ancestor_slot ancestor_sha; do
      [[ -n "$ancestor_slot" ]] || continue
      git -C "$root" merge-base --is-ancestor "$ancestor_sha" "$sha" 2>/dev/null || \
        die "recorded slot $ancestor_slot commit ${ancestor_sha:0:9} is not an ancestor of final commit ${sha:0:9} — slot history was rebased or dropped; restore it or supersede the seam"
    done < <(slot_committed_rows "$root" "$RELATED_PLAN_REL")
  fi

  # Slot completion evidence is validated, adopted, and digest-bound from one
  # immutable snapshot. The authoritative row capture also feeds persistence.
  if [[ "$outcome" == "committed" && -n "$slot_opt" ]]; then
    [[ -n "$evidence" ]] || slot_record_reject "slot committed requires --evidence <seams-verify-run-id> — the validated capture from seams verify --slot $slot_opt"
    local plan_table expected_hash evidence_findings adopt_tmp expected_seam
    if plan_table="$(plan_slot_table "$file")"; then :; else
      slot_record_reject "the plan's Planned Commits table is missing or malformed"
    fi
    if slot_row="$(slot_row_from "$plan_table" "$slot_opt")"; then :; else
      slot_record_reject "slot $slot_opt is not in the plan's Planned Commits table"
    fi
    expected_hash="$(slot_row_hash "$slot_row")"
    if ! slot_evidence_pin "$root" "$evidence"; then
      [[ -n "$EV_SNAP" ]] && rm -f "$EV_SNAP"
      slot_record_reject "--evidence must resolve to a regular file (a 'seams verify' run-id or a path): $evidence"
    fi
    expected_seam="$(fm_get "$file" '.seam_id')"
    evidence_findings="$(slot_evidence_findings "$EV_SNAP" "$expected_seam" "$slot_opt" "$expected_hash")"
    if [[ -n "$evidence_findings" ]]; then
      rm -f "$EV_SNAP"; EV_SNAP=""
      slot_record_reject "$evidence_findings"
    fi
    adopt_tmp="$(mktemp "${TMPDIR:-/tmp}/seams-slotadopt.XXXXXX")" || { rm -f "$EV_SNAP"; die "failed to create evidence adoption buffer"; }
    if slot_evidence_adopt "$root" >"$adopt_tmp"; then
      rm -f "$adopt_tmp"
    else
      evidence_findings="$(cat "$adopt_tmp")"; rm -f "$adopt_tmp" "$EV_SNAP"; EV_SNAP=""
      slot_record_reject "${evidence_findings:-failed to adopt validated slot evidence}"
    fi
    rm -f "$EV_SNAP"; EV_SNAP=""; slot_ev_done=1
  fi

  # Inline feedback: outcomes that exist to route findings to the next agent
  # must carry them durably in the record (never only in ephemeral chat/context).
  # Details is free text; escaped newlines are decoded so \n renders as line
  # breaks. It is stored verbatim in the JSONL record, never in the TSV cache.
  # Resolve --details before the requirement check. '-' streams the body from
  # stdin (no arg-length limit, no shell escaping) and is read only here — after
  # every arg/legality/source check passed — so bad args exit non-zero without
  # consuming input (validate first, stream second). An inline value instead has
  # its \n/\t escapes decoded so a one-line command can still carry line breaks.
  if [[ "$details" == "-" ]]; then
    [[ -t 0 ]] && die "--details - reads the feedback body from stdin; pipe it or use a heredoc"
    details="$(cat)"
  elif [[ -n "$details" ]]; then
    details="$(printf '%b' "$details")"
  fi
  [[ "${#details}" -le 20000 ]] || die "--details is too long (${#details} chars; max 20000) — summarize the findings"
  if record_requires_details "$outcome" && [[ -z "$details" ]]; then
    {
      printf '[seams] ERROR: '\''%s'\'' requires --details "<findings>" (or --details - to stream from stdin) — inline feedback the next agent acts on. It is stored in the ledger so a restart never loses it.\n' "${outcome}${target:+ --target $target}"
      printf 'Re-run with the details, e.g.:\n'
      print_legal_records "$rel" "$STAGE" "$ART_KIND"
    } >&2
    exit 1
  fi

  # ── Decidable review gates (#62) ───────────────────────────────────────
  # The three pre-commit review gates terminate by construction: review
  # verdicts require a lint-clean artifact (format problems cost a lint run,
  # never a review round), every finding carries a blocker|note severity,
  # only blockers open a round, rounds are capped per tier
  # (review_round_cap; #63 parameterizes), and a cap-exceeding round exists
  # only as an explicit human escalation (--escalate). Gate detection is
  # stage-scoped so post-handoff reopens and relayed CI findings are never
  # round-capped, and hand-authored (research/legacy) report reviews stay on
  # the pre-#61 contract.
  local gate_capped=0 gate_tier=""
  case "$rtype" in
    master_plan_review)
      # The master plan has no tier field; it gates whole-project scope, so
      # it takes the widest cap (tier-3 semantics).
      case "$STAGE" in master_plan_review|master_plan_revision) gate_capped=1; gate_tier=3 ;; esac ;;
    plan_review)
      case "$STAGE" in plan_review|plan_revision) gate_capped=1; gate_tier="$(fm_get "$file" '.tier')" ;; esac ;;
    report_review)
      # The evidence-first pass (#61): only generated reports carry it.
      case "$STAGE" in
        report_review|report_revision)
          if [[ "$(fm_get "$file" '.generated')" == "from_verification" ]]; then
            gate_capped=1; gate_tier="$(fm_get "$file" '.tier')"
          fi ;;
      esac ;;
  esac
  if [[ -n "$escalate" ]] && [[ "$gate_capped" != 1 || "$outcome" != "changes_requested" ]]; then
    die "--escalate applies only to changes_requested at a round-capped review gate (master plan review, seam plan review, the generated-report pass)"
  fi
  if [[ "$gate_capped" == 1 ]]; then
    local gate_lint_findings
    if ! gate_lint_findings="$(matter_check_file "$file")"; then
      {
        printf '[seams] ERROR: %s fails lint — a lint-clean artifact is the precondition for review verdicts at this gate.\n' "$rel"
        printf '%s\n' "$gate_lint_findings"
        printf 'The author fixes these before any review round (seams matter --check %s); a finding a lint could have expressed is an illegal review finding.\n' "$rel"
      } >&2
      exit 1
    fi
  fi
  if [[ "$gate_capped" == 1 && "$outcome" == "changes_requested" ]]; then
    # Severity floor: every finding is [blocker] or [note]. A blocker names a
    # concrete defect; only blockers may open a new round.
    local sev_counts sev_findings sev_blockers sev_notes sev_untagged
    sev_counts="$(details_severity_scan "$details")"
    read -r sev_findings sev_blockers sev_notes sev_untagged <<<"$sev_counts"
    if [[ "$sev_untagged" -gt 0 ]]; then
      die "changes_requested requires a severity on every finding — tag each numbered finding [blocker] or [note] (or give it a 'severity: blocker|note' line): $sev_untagged of $sev_findings finding(s) carry none. A blocker names a concrete defect (wrong behavior, false claim, scope violation, missing/faked verification); 'could be cleaner/shorter/differently worded' is definitionally a note."
    fi
    if [[ "$sev_blockers" -eq 0 ]]; then
      die "all $sev_findings finding(s) are notes — only blockers open a review round. Record approved_with_notes with these findings as the notes instead (notes bind the next stage owner, and the loop terminates)."
    fi
    # Round cap: this record would open round prior+1 of the current loop.
    local gate_cap gate_prior
    gate_cap="$(review_round_cap "$gate_tier")"
    gate_prior="$(review_cr_rounds "$root" "$rel" "$rtype")"
    if (( gate_prior + 1 > gate_cap )); then
      if [[ -z "$escalate" ]]; then
        {
          printf '[seams] ERROR: changes_requested would open review round %d for %s — past the tier-%s cap of %s round(s) at this gate. A round this deep is an anomaly, not routine: stop the loop and surface it to the human.\n\n' "$((gate_prior + 1))" "$rel" "${gate_tier:-3}" "$gate_cap"
          escalation_packet "$root" "$rel" "$rtype" "${gate_tier:-3}" "$gate_cap" "$gate_prior"
        } >&2
        exit 1
      fi
      printf 'escalation: round %d exceeds the tier-%s cap of %s — recorded only because --escalate carries the human authorization\n' "$((gate_prior + 1))" "${gate_tier:-3}" "$gate_cap"
    fi
  fi

  # Evidence by reference: --evidence is a `seams verify` run-id (or a path) to a
  # captured transcript. The CLI — deterministically, with zero agent context
  # cost — takes ownership of the file (copying it under .seams/{issue}/evidence/
  # if it lives elsewhere) and digest-binds it in the record. The bulk output
  # never routes through a context window.
  if [[ -n "$evidence" && -z "${slot_ev_done:-}" ]]; then
    local ev_abs evdir="$dir/evidence" canon_evdir ev_dir_now
    ev_abs="$(resolve_evidence "$root" "$evidence")"
    ev_abs="$(canonical_regular_file "$ev_abs" 2>/dev/null || true)"
    [[ -n "$ev_abs" ]] || die "--evidence must resolve to a regular file (a 'seams verify' run-id or a path): $evidence"
    mkdir -p "$evdir"; canon_evdir="$(cd "$evdir" && pwd -P)"
    ev_dir_now="$(cd "$(dirname "$ev_abs")" && pwd -P)"
    if [[ "$ev_dir_now" != "$canon_evdir" ]]; then
      local adopted="verify-$(date -u +%Y%m%dT%H%M%SZ)-$(printf '%04x' "$((RANDOM % 65536))").log"
      cp "$ev_abs" "$evdir/$adopted" || die "failed to adopt evidence file into $evdir"
      ev_abs="$canon_evdir/$adopted"
    fi
    evidence="${ev_abs#"$canonical_root"/}"
    evidence_digest="$(sha256_file "$ev_abs" 2>/dev/null || true)"
  fi

  local role; role="$(record_role_for "$rtype" "$outcome" "$ART_KIND")"
  # Execution integrity (issue #60): verified records bind the tree hash of
  # the staged/cumulative change (shared with the verification packet's
  # binding hash, issue #59) — never the artifact's prose bytes.
  local tree_hash=""
  if [[ "$rtype" == "implementation" && "$outcome" == "verified" ]]; then
    tree_hash="$(seam_tree_hash "$root" "$rel")"
    [[ -n "$tree_hash" ]] || die "cannot compute the staged tree hash for the verified record (git write-tree failed) — resolve the index state and retry"
  fi
  local binding_scheme="" binding_digest=""
  if [[ "$ART_KIND" == "seam_plan" && ( "$outcome" == "approved" || "$outcome" == "approved_with_notes" ) ]] \
     && [[ "$rtype" == "plan_review" || "$rtype" == "plan_human" ]] \
     && fm_block "$file" | yq -p yaml -e 'has("commit_slots")' >/dev/null 2>&1; then
    binding_scheme="seams-plan-review-v1"
    [[ "$rtype" == "plan_human" ]] && binding_scheme="seams-plan-human-v1"
    binding_digest="$(plan_binding_digest "$file" "$binding_scheme")" \
      || die "cannot compute $binding_scheme binding for $rel — fix the slot declaration (seams matter --check $rel)"
  fi
  record_append "$root" "$rel" "$rtype" "$role" "$outcome" "$target" "$source" "$sha" "$LC_CUR_DIGEST" "$details" "$evidence" "$evidence_digest" "$slot_opt" "$slot_row" "$binding_scheme" "$binding_digest" "$tree_hash" "$escalate"
  usage_autocollect "$root"   # every lifecycle transition sweeps session usage
  artifact_stage "$root" "$rel"
  # Record transitions carry a rich state snapshot, still strictly
  # event-triggered (never daemon-polled). This gives the drawer durable stage
  # and current-seam facts even when command/agent inference is ambiguous.
  if daemon_allowed "$root"; then
    local record_snapshot record_detail record_seam
    record_snapshot="$(daemon_snapshot "$root")"
    record_seam="$(fm_get "$file" '.seam_id')"
    record_detail="$(SNAPSHOT="$record_snapshot" RECORD_TYPE="$rtype" OUTCOME="$outcome" TARGET="$target" ARTIFACT_REL="$rel" \
      yq -n -o json -I0 '(strenv(SNAPSHOT) | from_json) * {"record":strenv(RECORD_TYPE),"outcome":strenv(OUTCOME),"target":strenv(TARGET),"artifact":strenv(ARTIFACT_REL)}')"
    daemon_publish state "$root" record "$record_seam" "$record_detail" sync || true
  fi
  printf 'recorded %s:%s for %s\nstage: %s\n' "$rtype" "$outcome" "$rel" "$STAGE"
  # Defined semantic (issue #7): approved_with_notes is an APPROVAL whose notes
  # bind the next stage's owner. Notes that would edit the approved artifact
  # collide with digest binding — following them would invalidate this very
  # approval — so that feedback must be recorded as changes_requested instead.
  if [[ "$outcome" == "approved_with_notes" ]]; then
    printf 'note: the notes bind the NEXT stage owner; editing %s now would make this approval stale and reopen review. If the notes require edits to the artifact itself, that verdict should have been changes_requested.\n' "${rel##*/}"
  fi
  [[ -n "$evidence" ]] && printf 'evidence: %s\n' "$evidence"
  if [[ -n "$details" ]]; then
    printf 'feedback: %d chars recorded (surfaced by seams state / seams info %s)\n' "${#details}" "${rel##*/}"
  fi
  # Four-point charter flag (#61): the single adversarial pass on a generated
  # report is blockers-only inside an enumerated charter — findings should be
  # tagged [evidence] (authenticity), [coverage] (criteria), [scope] (blast
  # radius), or [summary] (Human Summary accuracy). Charter-class tags stay
  # advisory; the blocker|note severity itself is enforced above (#62).
  # Format/length/front-matter findings are lint territory
  # (`seams matter --check`), never review findings.
  if [[ "$ART_KIND" == "seam_report" && "$outcome" == "changes_requested" && -n "$details" ]] \
     && [[ "$(fm_get "$file" '.generated')" == "from_verification" ]]; then
    local charter_untagged
    charter_untagged="$(printf '%s\n' "$details" | awk '
      /^[[:space:]]*[0-9]+[.)]/ { findings++; if ($0 !~ /\[(evidence|coverage|scope|summary)\]/) untagged++ }
      END { if (findings == 0) print "none"; else print untagged + 0 }')"
    if [[ "$charter_untagged" == "none" ]]; then
      if grep -Eq '\[(evidence|coverage|scope|summary)\]' <<<"$details"; then charter_untagged=0; else charter_untagged=1; fi
    fi
    if [[ "$charter_untagged" != 0 ]]; then
      printf 'warning: %s finding(s) carry no charter tag — the single pass on a generated report is blockers-only within [evidence] authenticity, [coverage] of criteria, [scope]/blast radius, [summary] accuracy. Findings outside the charter are illegal; format/length/front-matter issues are lint territory (seams matter --check), not review findings.\n' "$charter_untagged"
    fi
  fi
  # Lint-not-review flag (#62): the artifact passed lint before this verdict
  # could record, so a lint-shaped finding is definitionally ritual. Advisory
  # — the pattern match cannot prove the finding is not substantive.
  if [[ "$gate_capped" == 1 && "$outcome" == "changes_requested" && -n "$details" ]]; then
    local lint_shaped
    lint_shaped="$(details_lint_shaped_count "$details")"
    if [[ "${lint_shaped:-0}" != 0 ]]; then
      printf 'warning: %s finding(s) look lint-shaped (length/format/sections/front-matter/wording/tense/citation shape) — a finding a lint could express is an illegal review finding; it costs a lint run (seams matter --check), never a review round\n' "$lint_shaped"
    fi
  fi
  # Severity-contradiction flag (#62): a [blocker]-tagged note inside an
  # approval is a category error — blockers are defects that must be fixed.
  if [[ "$gate_capped" == 1 && "$outcome" == "approved_with_notes" && -n "$details" ]] \
     && grep -Eqi '\[blocker\]|(^|[[:space:]])severity:[[:space:]]*blocker' <<<"$details"; then
    printf 'warning: approved_with_notes carries a [blocker]-tagged finding — a blocker is a defect that must be fixed, which is changes_requested territory; notes never reopen this artifact\n'
  fi
  # Promoted-finding flag (#64): a finding class the mining pass promoted
  # upstream is illegal as a review finding — the defect belongs to the
  # template/lint fix it was promoted into. Advisory (prose matching cannot
  # prove identity): the round still records, but the reviewer is told the
  # class was retired and where the fix lives.
  if [[ "$outcome" == "changes_requested" && -n "$details" && -f "$(promotions_file "$root")" ]]; then
    local prom_key prom_norm prom_fix prom_dnorm
    prom_dnorm="$(finding_norm "$details")"
    while IFS=$'\t' read -r prom_key prom_norm prom_fix; do
      [[ -n "$prom_norm" && "$prom_norm" != "-" ]] || continue
      if [[ "$prom_dnorm" == *"$prom_norm"* ]]; then
        printf 'warning: finding matches promoted class %s — promoted upstream (%s) and ILLEGAL as a review finding; if the defect is real, the promoted template/lint fix regressed — file it there, not as another review round (seams mine)\n' "$prom_key" "$prom_fix"
        break
      fi
    done < <(promotions_rows "$root")
  fi
  # Lifecycle hooks, anchored to the durable ledger transitions so they fire
  # deterministically (idempotent no-op re-records above return early and do
  # NOT re-fire). seam_start: a seam plan approval means implementation is
  # about to begin. seam_end: the handoff completed or the seam was superseded.
  local hook_seam; hook_seam="$(fm_get "$file" '.seam_id')"
  if [[ "$ART_KIND" == "seam_plan" && "$rtype" == "plan_review" && ( "$outcome" == "approved" || "$outcome" == "approved_with_notes" ) ]]; then
    run_hooks seam_start "$root" "$hook_seam" "$rel" "$STAGE"
  elif [[ "$rtype" == "handoff" && "$outcome" == "complete" ]] || [[ "$rtype" == "supersede" ]]; then
    run_hooks seam_end "$root" "$hook_seam" "$rel" "$STAGE"
  fi
  emit_hooks_feedback
  return 0
}

# Count unfenced H2 headings and report whether the body fence state is
# balanced. Exact headings travel through ENVIRON so awk cannot reinterpret
# their backslashes. A closing fence must match the opening character and
# width, and may contain only trailing whitespace.
markdown_h2_scan() {
  local file="$1" exact="${2:-}"
  EXACT="$exact" awk '
    BEGIN { exact=ENVIRON["EXACT"] }
    function fence(line,    s,c,n,spaces,rest) {
      s=line; spaces=0
      while (spaces < 3 && substr(s,1,1) == " ") { s=substr(s,2); spaces++ }
      c=substr(s,1,1); if (c != "`" && c != "~") return 0
      n=0; while (substr(s,n+1,1)==c) n++
      if (n < 3) return 0
      rest=substr(s,n+1)
      if (!infence) { infence=1; fc=c; fw=n; return 1 }
      if (c==fc && n>=fw && rest ~ /^[[:space:]]*$/) { infence=0; fc=""; fw=0; return 1 }
      return 0
    }
    NR==1 && /^---[[:space:]]*$/ { infm=1; next }
    infm && /^---[[:space:]]*$/ { infm=0; next }
    infm { next }
    { if (fence($0)) next; if (!infence && $0 ~ /^##[[:space:]]+/ && (exact=="" || $0==exact)) count++ }
    END { printf "%d\t%s\n", count+0, (infence ? "unbalanced" : "balanced") }
  ' "$file"
}

# Replace one exact unfenced H2 section. Caller proves source and fragment each
# contain one target heading and have balanced fences. Output is a candidate
# artifact, never the target. Fragment paths and headings travel through
# ENVIRON so awk cannot reinterpret their backslashes.
markdown_patch_h2() {
  local source="$1" fragment="$2" heading="$3" output="$4"
  HEADING="$heading" FRAGMENT="$fragment" awk '
    BEGIN { heading=ENVIRON["HEADING"]; fragment=ENVIRON["FRAGMENT"] }
    function fence(line,    s,c,n,spaces,rest) {
      s=line; spaces=0
      while (spaces < 3 && substr(s,1,1) == " ") { s=substr(s,2); spaces++ }
      c=substr(s,1,1); if (c != "`" && c != "~") return 0
      n=0; while (substr(s,n+1,1)==c) n++
      if (n < 3) return 0
      rest=substr(s,n+1)
      if (!infence) { infence=1; fc=c; fw=n; return 1 }
      if (c==fc && n>=fw && rest ~ /^[[:space:]]*$/) { infence=0; fc=""; fw=0; return 1 }
      return 0
    }
    function emit_fragment(    line) {
      while ((getline line < fragment) > 0) print line
      close(fragment)
    }
    {
      if (NR==1 && $0 ~ /^---[[:space:]]*$/) infm=1
      else if (infm && $0 ~ /^---[[:space:]]*$/) infm=0
      isf=0
      if (!infm) isf=fence($0)
      ish2=(!infm && !isf && !infence && $0 ~ /^##[[:space:]]+/)
      if (!skip && ish2 && $0==heading) { emit_fragment(); skip=1; next }
      if (skip && ish2) skip=0
      if (!skip) print
    }
  ' "$source" >"$output"
}

cmd_author_patch() {
  local artifact_kind="$1" suffix="$2" seam="$3" section="$4" root="$5" dir="$6" issue="$7"
  local -a matches=()
  local candidate="" input="" target="" target_lookup="" rel tier guideline hard_cap body_lines waiver digest findings vkind count
  local scan fence_state canonical_root canonical_parent parent_identity target_identity original_digest target_mode
  local current_target current_parent current_digest current_parent_identity current_target_identity
  trap 'rm -f -- "${input:-}" "${candidate:-}"' RETURN
  [[ -t 0 ]] && die "the replacement section comes from stdin (include the exact '$section' heading)"
  input="$(mktemp "$dir/.patch-input.XXXXXX")" || die "failed to create patch input"
  LOG_AUTHOR_TEMP_1="$input"
  [[ "$LOG_ARMED" == 1 ]] || trap 'rm -f -- "${LOG_AUTHOR_TEMP_1:-}" "${LOG_AUTHOR_TEMP_2:-}" 2>/dev/null || true' EXIT
  cat >"$input"
  LOG_AUTHOR_INPUT_BYTES="$(wc -c <"$input" | tr -d ' ')"
  shopt -s nullglob
  matches=("$dir/$seam"-*-${suffix}.md)
  shopt -u nullglob
  (( ${#matches[@]} == 1 )) || {
    if (( ${#matches[@]} == 0 )); then die "seam $seam has no existing $suffix to patch"; fi
    die "seam $seam has multiple $suffix targets; patch requires exactly one existing artifact"
  }
  target_lookup="${matches[0]}"; rel=".seams/$issue/${target_lookup##*/}"
  target="$(canonical_regular_file "$target_lookup" 2>/dev/null || true)"
  [[ -n "$target" ]] || die "patch target is not a regular non-symlink file: $rel"
  canonical_root="$(cd "$root" && pwd -P)"
  canonical_parent="$(cd "$(dirname "$target_lookup")" 2>/dev/null && pwd -P)" || die "cannot resolve patch target parent: $rel"
  [[ "$target" == "$canonical_root"/* && "$canonical_parent" == "$dir" ]] || die "patch target resolves outside the canonical project artifact directory: $rel"
  parent_identity="$(path_identity "$canonical_parent")" || die "cannot identify patch target parent: $rel"
  target_identity="$(path_identity "$target")" || die "cannot identify patch target: $rel"
  original_digest="$(sha256_file "$target")" || die "cannot digest patch target: $rel"
  target_mode="$(file_permission_mode "$target")" || die "cannot read patch target permissions: $rel"
  candidate="$(mktemp "$dir/.author.XXXXXX")" || die "failed to create patch candidate"
  LOG_AUTHOR_TEMP_2="$candidate"
  grep -q '[^[:space:]]' "$input" || die "the streamed patch section is empty"
  [[ "$(sed -n '1p' "$input")" == "$section" ]] || die "the streamed patch must start with the exact --section heading: $section"
  awk 'NR > 1 && /[^[:space:]]/ { found=1 } END { exit !found }' "$input" || die "the streamed patch section content is empty; include content after the heading"
  scan="$(markdown_h2_scan "$input")"; count="${scan%%$'\t'*}"; fence_state="${scan#*$'\t'}"
  [[ "$fence_state" == balanced ]] || die "the streamed patch section has an unclosed or mismatched fenced code block"
  [[ "$count" == 1 ]] || die "the streamed patch must contain exactly one unfenced H2 section (found $count)"
  scan="$(markdown_h2_scan "$input" "$section")"; count="${scan%%$'\t'*}"
  [[ "$count" == 1 ]] || die "the streamed patch heading does not equal --section: $section"
  scan="$(markdown_h2_scan "$target" "$section")"; count="${scan%%$'\t'*}"; fence_state="${scan#*$'\t'}"
  [[ "$fence_state" == balanced ]] || die "patch target has an unclosed or mismatched fenced code block; section matching is ambiguous"
  [[ "$count" == 1 ]] || {
    [[ "$count" == 0 ]] && die "target section not found: $section"
    die "target section is duplicated ($count matches): $section"
  }
  markdown_patch_h2 "$target" "$input" "$section" "$candidate"
  validate_record_artifact "$candidate"
  vkind="$(fm_get "$candidate" '.artifact')"
  [[ "$vkind" == "$artifact_kind" ]] || die "patch target type '$vkind' != expected '$artifact_kind'"
  tier="$(fm_get "$candidate" '.tier')"
  case "$tier" in 1) guideline=60 ;; 2) guideline=150 ;; 3) guideline=250 ;; *) die "patch target has invalid tier: $tier" ;; esac
  hard_cap=$((guideline * 2))
  body_lines="$(awk 'NR==1 && /^---[[:space:]]*$/ {fm=1; next} fm && /^---[[:space:]]*$/ {fm=0; body=1; next} body && $0 !~ /^[[:space:]]*$/ {n++} END {print n+0}' "$candidate")"
  waiver="$(fm_get "$candidate" '.length_waiver')"
  if (( body_lines > hard_cap )) && [[ -z "$waiver" ]]; then
    die "patched body would be $body_lines nonblank lines — more than 2x the Tier $tier guideline (hard cap $hard_cap) without an existing length_waiver. Patch a shorter section, or use a reviewed full rewrite with --overwrite --allow-long \"<reason>\". Target is unchanged."
  fi
  if [[ "$artifact_kind" == seam_plan ]]; then
    if ! findings="$(slot_lint_findings "$candidate")"; then die "slot contract violation(s) in patched artifact:"$'\n'"$findings"; fi
    if ! findings="$(plan_lint_findings "$candidate")"; then die "plan lint finding(s) — fix the patch before review (target is unchanged):"$'\n'"$findings"; fi
  fi
  if ! findings="$(matter_check_file "$candidate")"; then
    die "artifact metadata lint finding(s) — fix the target metadata before patching (target is unchanged):"$'\n'"$findings"
  fi
  chmod "$target_mode" "$candidate" || die "failed to preserve patch target permissions: $rel"
  current_parent="$(cd "$(dirname "$target_lookup")" 2>/dev/null && pwd -P)" || die "patch target parent changed during validation: $rel"
  current_target="$(canonical_regular_file "$target_lookup" 2>/dev/null || true)"
  current_parent_identity="$(path_identity "$current_parent" 2>/dev/null || true)"
  current_target_identity="$(path_identity "$current_target" 2>/dev/null || true)"
  current_digest="$(sha256_file "$current_target" 2>/dev/null || true)"
  [[ "$current_parent" == "$canonical_parent" && "$current_parent_identity" == "$parent_identity" &&
     "$current_target" == "$target" && "$current_target_identity" == "$target_identity" &&
     "$current_digest" == "$original_digest" ]] || die "patch target or parent changed during validation; target is unchanged by this command: $rel"
  mv -f "$candidate" "$target"
  candidate=""; LOG_AUTHOR_TEMP_2=""
  ledger_invalidate
  digest="$(sha256_file "$target" 2>/dev/null || true)"
  artifact_stage "$root" "$rel"
  printf 'wrote %s (patched %s)\n' "$rel" "$section"
  if (( body_lines > hard_cap )); then
    printf 'warning: body is %d nonblank lines — over the %d-line hard cap for Tier %s; existing length_waiver remains in force\n' "$body_lines" "$hard_cap" "$tier"
  elif (( body_lines > guideline )); then
    printf 'warning: body is %d nonblank lines; Tier %s guideline is ~%d (Writing Style) — cut non-load-bearing detail before review\n' "$body_lines" "$tier" "$guideline"
  fi
  [[ "$artifact_kind" == seam_plan ]] && plan_lint_warnings "$target"
  [[ -n "$digest" ]] && printf 'digest: %s\n' "$digest"
  printf 'stage: %s\n' "$STAGE"
}

# seams plan|report — author a seam artifact in one pass: front matter is
# composed and validated from typed args, the markdown body streams from stdin
# (heredoc). The CLI owns front-matter correctness (closed fences, required
# fields, valid enums) so an agent can never write a malformed artifact that
# corrupts stage derivation. Identity/required fields are first-class flags;
# the evolving long tail rides --set key=value (scalar) and a repeatable
# --list key=value (appends to an array), mirroring helm/gh conventions.
# Existing artifacts may be revised either by a full --overwrite or by the
# validated --patch path, which replaces one exact unfenced H2 section.
cmd_author() {
  local artifact_kind="$1"; shift
  local suffix seam="" slug="" tier="" title="" seam_kind="" commit_slots="" commit_slots_set=0 overwrite=0 req_human=0 allow_long=""
  local patch=0 section="" create_flags=0 from_verification=0
  local -a checklists=() set_keys=() set_vals=() list_keys=() list_vals=() na_specs=()
  case "$artifact_kind" in
    seam_plan)   suffix=plan ;;
    seam_report) suffix=report ;;
    *) die "cmd_author: unknown artifact kind '$artifact_kind'" ;;
  esac
  LOG_AUTHOR_ARTIFACT="$suffix"; LOG_AUTHOR_MODE="create"
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam)       seam="${2:-}"; shift 2 ;;
      --patch)      patch=1; LOG_AUTHOR_MODE=patch; shift ;;
      --section)
        [[ "$#" -ge 2 && "$2" != --* ]] || die "--section requires a value such as \"## Exact heading\""
        section="$2"; LOG_AUTHOR_SECTION="$section"; shift 2 ;;
      --checklist)  checklists+=("${2:-}"); create_flags=1; shift 2 ;;
      --slug)       slug="${2:-}"; create_flags=1; shift 2 ;;
      --tier)       tier="${2:-}"; create_flags=1; shift 2 ;;
      --title)      title="${2:-}"; create_flags=1; shift 2 ;;
      --seam-kind)  seam_kind="${2:-}"; create_flags=1; shift 2 ;;
      --commit-slots)
        commit_slots="${2:-}"; commit_slots_set=1; create_flags=1
        if [[ "$#" -ge 2 ]]; then shift 2; else shift; fi ;;
      --requires-human) req_human=1; create_flags=1; shift ;;
      --from-verification) from_verification=1; create_flags=1; shift ;;
      --na)
        [[ "$#" -ge 2 && "$2" != --* ]] || die "--na requires c<k>=\"<reason>\""
        na_specs+=("$2"); create_flags=1; shift 2 ;;
      --allow-long)
        allow_long="${2:-}"; create_flags=1; shift 2
        [[ "$allow_long" == *[![:space:]]* ]] || die "--allow-long requires a non-empty reason explaining why this artifact must exceed 2x the tier length guideline" ;;
      --overwrite)  overwrite=1; LOG_AUTHOR_MODE=overwrite; shift ;;
      --set)
        local pair="${2:-}"; shift 2; create_flags=1
        [[ "$pair" == *=* ]] || die "--set expects key=value (got '$pair')"
        [[ "${pair%%=*}" != "commit_slots" ]] || die "use --commit-slots <N>"
        set_keys+=("${pair%%=*}"); set_vals+=("${pair#*=}") ;;
      --list)
        local lpair="${2:-}"; shift 2; create_flags=1
        [[ "$lpair" == *=* ]] || die "--list expects key=value (got '$lpair')"
        [[ "${lpair%%=*}" != "commit_slots" ]] || die "use --commit-slots <N>"
        list_keys+=("${lpair%%=*}"); list_vals+=("${lpair#*=}") ;;
      --agent) shift 2 ;;
      -h|--help)
        printf 'Usage: seams %s --seam <id> --checklist <ID> --slug <s> --tier <1|2|3> --title <t>\n       [--seam-kind <kind>] [--commit-slots <N> (plan only)] [--requires-human]\n       [--set k=v] [--list k=v] [--allow-long <reason>] [--overwrite] < body.md\n       seams %s --seam <id> --patch --section "## Exact heading" < section.md\n' "$suffix" "$suffix"
        [[ "$suffix" == report ]] && printf '       seams report --seam <id> --from-verification [--na c<k>="<reason>"] --checklist <ID> --slug <s> --tier <1|2|3> --title <t>\n         generate the evidence-first report deterministically from the ledger + verification packet (no stdin body); authored sections are patched afterwards\n'
        return 0 ;;
      -*) die "unknown $suffix option: $1" ;;
      *) die "$suffix takes no positional args (body comes from stdin); unexpected: $1" ;;
    esac
  done

  [[ "$patch" == 1 ]] && LOG_AUTHOR_MODE=patch
  # Generated report mode (#61): the body is assembled deterministically from
  # the ledger + verification packet, never streamed from stdin.
  if [[ "$from_verification" == 1 ]]; then
    [[ "$artifact_kind" == "seam_report" ]] || die "--from-verification applies to seam reports only"
    [[ "$patch" == 0 ]] || die "--from-verification is mutually exclusive with --patch (patch the authored sections instead)"
    [[ -z "$seam_kind" ]] || die "--from-verification generates an implementation-seam report; research reports stay hand-authored"
  else
    [[ "${#na_specs[@]}" -eq 0 ]] || die "--na requires --from-verification"
  fi
  [[ -n "$seam" ]] || die "--seam <id> is required"
  [[ "$seam" =~ ^[0-9]+$ ]] && printf -v seam '%04d' "$((10#$seam))"
  [[ "$seam" =~ ^[0-9]{4}$ ]] || die "--seam must be a numeric id (e.g. 9 or 0009)"
  if [[ "$patch" == 1 ]]; then
    [[ "$overwrite" == 0 && "$create_flags" == 0 ]] || die "--patch is mutually exclusive with --overwrite and create/front-matter flags"
    [[ -n "$section" ]] || die "--patch requires --section \"## Exact heading\""
    [[ "$section" =~ ^##[[:space:]]+[^#[:space:]].*$ && "$section" != *$'\n'* ]] || die "--section must be one exact H2 heading, including its '## Heading' line"
  else
    [[ -z "$section" ]] || die "--section requires --patch"
    [[ "${#checklists[@]}" -gt 0 ]] || die "at least one --checklist <ID> is required"
  fi
  if [[ "$patch" == 0 ]]; then
    local c; for c in "${checklists[@]}"; do
      [[ "$c" =~ ^[A-Za-z0-9]+-[A-Za-z0-9]+$ ]] || die "--checklist must look like CH-001 (got '$c')"
    done
    [[ -n "$slug" ]] || die "--slug <short-slug> is required"
    [[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || die "--slug must be lowercase words joined by hyphens (got '$slug')"
    case "$tier" in 1|2|3) ;; *) die "--tier must be 1, 2, or 3" ;; esac
    [[ -n "$title" ]] || die "--title <text> is required"
    if [[ "$commit_slots_set" == 1 ]]; then
      [[ "$artifact_kind" == "seam_plan" ]] || die "--commit-slots applies to seam plans only"
      [[ "$commit_slots" =~ ^[1-9][0-9]*$ ]] || die "--commit-slots must be an integer >= 1"
      (( 10#$commit_slots <= SLOT_HARD_MAX )) || die "--commit-slots $commit_slots is more slots than one seam can carry — reconsider whether this is a single reviewable outcome, or carve it smaller"
    fi
    if [[ "$artifact_kind" == "seam_plan" ]]; then
      case "$seam_kind" in ""|implementation|plan_only) ;; *) die "--seam-kind must be implementation or plan_only" ;; esac
    else
      case "$seam_kind" in ""|research) ;; *) die "--seam-kind for a report may only be research" ;; esac
    fi
  fi

  local root dir issue canonical_root
  root="$(project_root)"; cd "$root"
  load_toml "$root" || true
  case "$(printf '%s' "$TOML_DONE" | tr '[:upper:]' '[:lower:]')" in 1|true|yes|done) die "session is done; run 'seams set done false' before authoring" ;; esac
  dir="$(artifact_dir "$root")"; [[ -n "$dir" ]] || die "no issue configured; run 'seams setup' first"
  issue="$(seams_issue "$root")"
  canonical_root="$(cd "$root" && pwd -P)"
  [[ "$issue" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "$issue" != "." && "$issue" != ".." ]] || die "configured issue must be one safe path component"
  local canonical_state canonical_dir
  [[ -d "$root/.seams" && ! -L "$root/.seams" ]] || die "project .seams state directory must be a real directory inside the checkout"
  canonical_state="$(cd "$root/.seams" 2>/dev/null && pwd -P)" || die "cannot resolve project .seams state directory"
  [[ "$canonical_state" == "$canonical_root/.seams" ]] || die "project .seams state directory resolves outside the canonical project root"
  mkdir -p "$dir"
  canonical_dir="$(cd "$dir" 2>/dev/null && pwd -P)" || die "cannot resolve artifact directory"
  [[ "$canonical_dir" == "$canonical_root/.seams/$issue" ]] || die "artifact directory resolves outside the canonical project root: $dir"
  dir="$canonical_dir"
  if [[ "$patch" == 1 ]]; then
    cmd_author_patch "$artifact_kind" "$suffix" "$seam" "$section" "$root" "$dir" "$issue"
    return 0
  fi

  # Canonical filename: NNNN-{checklist ids}-{slug}-{plan|report}.md
  local ids; ids="$(IFS=-; printf '%s' "${checklists[*]}")"
  local fname="${seam}-${ids}-${slug}-${suffix}.md"
  local path="$dir/$fname" rel=".seams/$issue/$fname"

  # One artifact per seam per kind: refuse to fork a second differently-named file.
  local existing; existing="$(seam_${suffix}_file "$dir" "$seam")"
  if [[ -n "$existing" && "$existing" != "$path" ]]; then
    die "seam $seam already has a $suffix at ${existing#"$canonical_root"/}; reuse its exact ids/slug (or remove it) rather than forking a second $suffix"
  fi
  if [[ -e "$path" && "$overwrite" != 1 ]]; then
    die "$rel already exists — pass --overwrite to replace it (a revision round reopens review automatically via the digest change), or edit the file directly for a surgical change"
  fi

  # Read the markdown body from stdin (validate args first, then stream) —
  # or, for --from-verification, assemble it deterministically (#61).
  local body_input body
  if [[ "$from_verification" == 1 ]]; then
    report_from_verification "$root" "$dir" "$seam" "$title" "$existing" ${na_specs[@]+"${na_specs[@]}"}
    body="$RFV_BODY"
    LOG_AUTHOR_INPUT_BYTES="${#body}"
    set_keys+=("generated" "binding_scheme" "binding_hash" "plan_path")
    set_vals+=("from_verification" "$SEAMS_DIFF_BINDING_SCHEME" "$RFV_BHASH" "$RFV_PLAN_REL")
  else
  [[ -t 0 ]] && die "the markdown body comes from stdin — author it section-by-section into a draft file, then redirect it (e.g. seams $suffix ... < .seams/{issue}/.draft-NNNN-$suffix.md && rm <draft>)"
  body_input="$(mktemp "$dir/.author-input.XXXXXX")" || die "failed to create author input"
  LOG_AUTHOR_TEMP_1="$body_input"
  [[ "$LOG_ARMED" == 1 ]] || trap 'rm -f -- "${LOG_AUTHOR_TEMP_1:-}" "${LOG_AUTHOR_TEMP_2:-}" 2>/dev/null || true' EXIT
  trap 'rm -f -- "${body_input:-}"' RETURN
  cat >"$body_input"
  LOG_AUTHOR_INPUT_BYTES="$(wc -c <"$body_input" | tr -d ' ')"
  body="$(cat "$body_input")"
  rm -f "$body_input"
  LOG_AUTHOR_TEMP_1=""
  [[ "$body" == *[![:space:]]* ]] || die "the streamed body is empty; provide the $suffix markdown on stdin"
  fi
  if [[ "$commit_slots_set" == 1 ]] && [[ "$(plan_slot_heading_count <(printf -- '---\n---\n\n%s\n' "$body"))" == 0 ]]; then
    body+=$'\n\n## Planned Commits\n\n| Slot | Scope | Files | Verification |\n| --- | --- | --- | --- |'
    local slot
    for ((slot = 1; slot <= 10#$commit_slots; slot++)); do
      body+=$'\n'"| c$slot | TODO scope | TODO files/symbols | TODO verification command |"
    done
  fi

  # Length gate (issue #34, hardened after corpus data): bodies over the tier
  # guideline warn; bodies over 2x the guideline are refused unless the author
  # passes --allow-long "<reason>" (recorded in front matter as length_waiver so
  # reviewers see it). Data basis: a 1,806-line seam plan (7x the Tier 3
  # guideline) alone consumed 47% of all implementer context across a project —
  # the warn-only gate did not bend length. The refusal is cheap: the draft file
  # survives (`seams plan ... < draft && rm draft` only removes it on success).
  local guideline hard_cap body_lines
  case "$tier" in 1) guideline=60 ;; 2) guideline=150 ;; *) guideline=250 ;; esac
  hard_cap=$(( guideline * 2 ))
  body_lines="$(printf '%s\n' "$body" | grep -cv '^[[:space:]]*$' || true)"
  # A generated report is exempt: its mechanical sections are derived facts
  # sized by the diff/ledger, not authored prose; the two authored sections
  # are bounded by the report format instead (#61).
  if (( body_lines > hard_cap )) && [[ "$from_verification" == 0 ]]; then
    if [[ -z "$allow_long" ]]; then
      die "body is $body_lines nonblank lines — more than 2x the Tier $tier guideline (~$guideline, hard cap $hard_cap). Cut non-load-bearing detail (pin decisions, not instructions) or, if the risk-carrying sections genuinely demand the length, re-run with --allow-long \"<reason>\". Your draft file is untouched."
    fi
    set_keys+=("length_waiver"); set_vals+=("$allow_long")
  fi

  # Compose validated front matter with yq (guarantees valid, closed YAML).
  # Optional boilerplate fields are defaulted per artifact kind so a reviewer
  # never bounces an artifact for a missing `risk_flags: []`-style field;
  # --set/--list and the dedicated flags override the defaults below.
  local fm today; today="$(date -u +%F)"
  if [[ "$artifact_kind" == "seam_plan" ]]; then
    # Tier 3 plans always carry the human gate; make front matter say so.
    [[ "$tier" == 3 ]] && req_human=1
    fm="$(ARTIFACT="$artifact_kind" ISSUE="$issue" SEAM="$seam" TITLE="$title" TIER="$tier" TODAY="$today" \
      yq -n -oy '{"artifact": strenv(ARTIFACT), "issue": strenv(ISSUE), "seam_id": strenv(SEAM), "title": strenv(TITLE), "tier": (strenv(TIER) | tonumber), "checklist_ids": [], "seam_pr_shape": null, "depends_on": [], "expected_files": [], "risk_flags": [], "requires_human_approval": false, "seam_kind": "implementation", "created_by": "seam_planner", "created_at": strenv(TODAY)}')" || die "failed to compose front matter"
  else
    fm="$(ARTIFACT="$artifact_kind" ISSUE="$issue" SEAM="$seam" TITLE="$title" TIER="$tier" TODAY="$today" \
      yq -n -oy '{"artifact": strenv(ARTIFACT), "issue": strenv(ISSUE), "seam_id": strenv(SEAM), "title": strenv(TITLE), "tier": (strenv(TIER) | tonumber), "checklist_ids": [], "seam_pr_shape": null, "changed_files": [], "followups": [], "next_seam": null, "created_by": "seam_reporter", "created_at": strenv(TODAY)}')" || die "failed to compose front matter"
  fi
  for c in "${checklists[@]}"; do
    fm="$(C="$c" yq -oy '.checklist_ids += [strenv(C)]' <<<"$fm")" || die "failed to add checklist id"
  done
  [[ -n "$seam_kind" ]] && fm="$(K="$seam_kind" yq -oy '.seam_kind = strenv(K)' <<<"$fm")"
  [[ "$req_human" == 1 ]] && fm="$(yq -oy '.requires_human_approval = true' <<<"$fm")"
  [[ "$commit_slots_set" == 1 ]] && fm="$(N="$commit_slots" yq -oy '.commit_slots = (strenv(N) | tonumber)' <<<"$fm")"
  # Long tail: --set key=value sets a scalar; --list key=value appends to an
  # array (repeatable). Both use dynamic-key assignment with env interpolation.
  local i k v
  for ((i=0; i<${#set_keys[@]}; i++)); do
    k="${set_keys[$i]}"; v="${set_vals[$i]}"
    [[ "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "--set key must be a bare identifier (got '$k')"
    fm="$(K="$k" V="$v" yq -oy '.[strenv(K)] = strenv(V)' <<<"$fm")" || die "failed to apply --set $k"
  done
  for ((i=0; i<${#list_keys[@]}; i++)); do
    k="${list_keys[$i]}"; v="${list_vals[$i]}"
    [[ "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "--list key must be a bare identifier (got '$k')"
    fm="$(K="$k" V="$v" yq -oy '.[strenv(K)] += [strenv(V)]' <<<"$fm")" || die "failed to apply --list $k"
  done

  # Assemble, validate as a real artifact, then place atomically.
  local tmp; tmp="$(mktemp "$dir/.author.XXXXXX")" || die "failed to create temp file"
  LOG_AUTHOR_TEMP_2="$tmp"
  trap 'rm -f -- "${tmp:-}"' RETURN
  { printf -- '---\n%s\n---\n\n%s\n' "$fm" "$body"; } >"$tmp"
  validate_record_artifact "$tmp"
  if [[ "$artifact_kind" == "seam_plan" ]]; then
    local author_slot_findings
    if ! author_slot_findings="$(slot_lint_findings "$tmp")"; then
      die "slot contract violation(s) in $tmp:"$'\n'"$author_slot_findings"
    fi
    # Mechanical plan-review findings, refused here rather than 40-70 minutes
    # later in a review round. Every one is deterministic and locally fixable;
    # the draft file survives, so the fix is an edit and a re-run.
    local author_plan_findings
    if ! author_plan_findings="$(plan_lint_findings "$tmp")"; then
      die "plan lint finding(s) — fix these before review (your draft file is untouched):"$'\n'"$author_plan_findings"
    fi
  fi
  local author_matter_findings
  if ! author_matter_findings="$(matter_check_file "$tmp")"; then
    die "artifact metadata lint finding(s) — fix these before review (your draft file is untouched):"$'\n'"$author_matter_findings"
  fi
  local vkind; vkind="$(fm_get "$tmp" '.artifact')"
  [[ "$vkind" == "$artifact_kind" ]] || die "composed artifact type '$vkind' != expected '$artifact_kind'"
  mv -f "$tmp" "$path"
  tmp=""; LOG_AUTHOR_TEMP_2=""
  if [[ "$overwrite" == 1 && -n "$existing" ]]; then LOG_AUTHOR_MODE=overwrite; else LOG_AUTHOR_MODE=create; fi
  ledger_invalidate

  local digest; digest="$(sha256_file "$path" 2>/dev/null || true)"
  artifact_stage "$root" "$rel"
  printf 'wrote %s (%s)\n' "$rel" "$([[ "$overwrite" == 1 && -n "$existing" ]] && printf 'overwritten' || printf 'created')"
  # Soft band of the length gate: between the guideline and the 2x hard cap the
  # write succeeds with a warning that lands in the author's context at the
  # moment it can still act. (Over the hard cap was refused above unless
  # --allow-long was given, in which case front matter carries length_waiver.)
  if [[ "$from_verification" == 1 ]]; then
    printf 'binding: %s %s\n' "$SEAMS_DIFF_BINDING_SCHEME" "$RFV_BHASH"
    [[ -n "$RFV_PRESERVED" ]] && printf 'note: authored section(s) preserved from the existing report (%s) — re-check them against the regenerated facts\n' "$RFV_PRESERVED"
    if [[ -n "$RFV_UNRESOLVED" ]]; then
      printf 'warning: unresolved criteria: %s — a FAIL row routes directly to the implementer; a MISSING row needs `seams verify --seam %s --slot c<k>` (or the exact check command via `seams verify --seam %s -- <command>`), then regenerate with --overwrite\n' "$RFV_UNRESOLVED" "$seam" "$seam"
    elif [[ "$(tier_cap "$tier" human_summary)" == 1 ]]; then
      printf 'authored sections: fill "%s" and "%s" via seams report --seam %s --patch --section "## <heading>"\n' "${RFV_SUMMARY_HEADING#\#\# }" "${RFV_RISK_HEADING#\#\# }" "$seam"
    else
      printf 'authored sections: fill "%s" via seams report --seam %s --patch --section "## <heading>" — t%s ships no Human Summary (tiers select which stages exist, #63)\n' "${RFV_RISK_HEADING#\#\# }" "$seam" "$tier"
    fi
  elif (( body_lines > hard_cap )); then
    printf 'warning: body is %d nonblank lines — over the %d-line hard cap for Tier %s; accepted only because of --allow-long (length_waiver recorded for reviewers)\n' "$body_lines" "$hard_cap" "$tier"
  elif (( body_lines > guideline )); then
    printf 'warning: body is %d nonblank lines; Tier %s guideline is ~%d (Writing Style) — cut non-load-bearing detail before review\n' "$body_lines" "$tier" "$guideline"
  fi
  # Advisory plan checks land in the author's context at the moment it can still
  # act, same as the length soft band above.
  [[ "$artifact_kind" == "seam_plan" ]] && plan_lint_warnings "$path"
  [[ -n "$digest" ]] && printf 'digest: %s\n' "$digest"
  printf 'stage: %s\n' "$STAGE"
  return 0
}

# seams handoff [--json]: focused, read-only live PR resolution. Durable state
# remains in seams.state.v1 / the ledger; this packet is deliberately volatile
# and is valid only for the currently focused artifact at stage handoff.
cmd_handoff() {
  local json=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --json) json=1; shift ;;
      --agent) shift 2 ;;
      -h|--help)
        printf 'Usage: seams handoff [--json]\n\nRead-only focused handoff PR resolver/status. Live GitHub range proof; no polling or mutation.\n'
        return 0 ;;
      -*) die "unknown handoff option: $1" ;;
      *) die "handoff takes no positional args" ;;
    esac
  done

  local root st phase stage artifact artifact_kind branch seam="" record_command="" next_action="" record_guard="" state_ok=1 artifact_shell=""
  local pr_json="null" candidate_number candidate_url candidate_state candidate_match candidate_reason
  root="$(project_root)"; cd "$root"
  if ! st="$(run_state --json 2>/dev/null)"; then state_ok=0; st='{}'; fi
  phase="$(printf '%s' "$st" | yq -p json -oy -r '.phase // ""' 2>/dev/null || true)"
  stage="$(printf '%s' "$st" | yq -p json -oy -r '.stage // ""' 2>/dev/null || true)"
  artifact="$(printf '%s' "$st" | yq -p json -oy -r '.focus.artifact // ""' 2>/dev/null || true)"
  artifact_kind="$(printf '%s' "$st" | yq -p json -oy -r '.focus.kind // ""' 2>/dev/null || true)"
  branch="$(printf '%s' "$st" | yq -p json -oy -r '.branch // ""' 2>/dev/null || true)"

  handoff_reset
  if [[ "$state_ok" != 1 ]]; then
    HANDOFF_REASON_CODE=focus_missing
    HANDOFF_REASON="Durable focused state could not be derived; repair local state before resolving a PR. No GitHub query was made."
  elif [[ "$stage" != "handoff" ]]; then
    HANDOFF_REASON_CODE=not_handoff
    HANDOFF_REASON="Focused durable stage is '${stage:-unknown}', not handoff; no GitHub query was made."
  else
    if resolve_handoff_pr "$root" "$artifact"; then :; else :; fi
    [[ -n "$artifact_kind" ]] || artifact_kind="${ART_KIND:-}"
  fi
  if [[ -n "$artifact" && -f "$root/$artifact" ]]; then
    seam="$(fm_get "$root/$artifact" '.seam_id')"
  fi
  [[ "$artifact_kind" == "master_plan" ]] && seam=""

  handoff_derive_route "$phase" "$stage" "$artifact_kind"
  if [[ "$HANDOFF_RESOLVED" == 1 ]]; then
    printf -v artifact_shell '%q' "$artifact"
    record_command="seams record $artifact_shell --outcome complete --source pr:$HANDOFF_PR_NUMBER"
    pr_json="$(PR_NUMBER="$HANDOFF_PR_NUMBER" PR_URL="$HANDOFF_PR_URL" PR_STATE="$HANDOFF_PR_STATE" HEAD_REF="$HANDOFF_PR_HEAD_REF" HEAD_OID="$HANDOFF_PR_HEAD_OID" BASE_REF="$HANDOFF_PR_BASE_REF" BASE_OID="$HANDOFF_PR_BASE_OID" \
      yq -n -o json -I0 '{"number":(strenv(PR_NUMBER) | tonumber),"url":strenv(PR_URL),"state":strenv(PR_STATE),"head_ref":strenv(HEAD_REF),"head_oid":strenv(HEAD_OID),"base_ref":strenv(BASE_REF),"base_oid":strenv(BASE_OID)}')"
  fi

  case "$HANDOFF_ROUTING_STATUS" in
    watch_ready)
      next_action="Resume seam-github in CI-watch mode for PR #$HANDOFF_PR_NUMBER; do not create or select another PR"
      record_guard="Do not run '$record_command' until required CI and automated review are all-clear." ;;
    record_ready)
      next_action="Record the base handoff with '$record_command'."
      record_guard="This range-proven OPEN base-plan PR satisfies publication; run only the exact record command shown." ;;
    reconcile_required)
      next_action="PR #$HANDOFF_PR_NUMBER is already MERGED; reconcile the stage-specific CI and automated-review requirements before recording handoff completion, and capture merge-time review/bot/CI feedback with 'seams pr-feedback' (data only; it never blocks the record)."
      record_guard="Do not run '$record_command' until the stage-specific CI and automated-review requirements have been reconciled." ;;
    publication_required)
      case "$HANDOFF_REASON_CODE" in
        closed_only) next_action="Reopen the range-owning PR or push/open a replacement PR for the recorded artifact commit." ;;
        commit_not_published) next_action="Push the recorded artifact commit, then open its PR; do not select a branch-matching PR." ;;
        *) next_action="Push if needed and open the PR whose diff range owns the recorded artifact commit; do not watch a branch-matching PR." ;;
      esac ;;
    disambiguation_required)
      next_action="Disambiguate the multiple range-owning PRs, then rerun seams handoff; do not choose by branch or recency." ;;
    ledger_repair_required)
      next_action="Repair the focused artifact's committed ledger record with its full canonical SHA, then rerun seams handoff." ;;
    not_handoff)
      next_action="Follow seams state until the focused durable stage reaches handoff." ;;
    *)
      next_action="Restore gh authentication/network/API access or repair the malformed response, then rerun seams handoff." ;;
  esac

  if [[ "$json" == 1 ]]; then
    SCHEMA=seams.handoff.v1 RESOLVED="$HANDOFF_RESOLVED" REASON_CODE="$HANDOFF_REASON_CODE" REASON_VALUE="$HANDOFF_REASON" ROUTING_STATUS="$HANDOFF_ROUTING_STATUS" \
    PHASE_VALUE="$phase" STAGE_VALUE="$stage" SEAM_VALUE="$seam" ARTIFACT_VALUE="$artifact" KIND_VALUE="$artifact_kind" COMMIT_VALUE="$HANDOFF_RECORDED_COMMIT" \
    BRANCH_VALUE="$branch" PUBLICATION_REQUIRED="$HANDOFF_PUBLICATION_REQUIRED" WATCH_READY="$HANDOFF_WATCH_READY" RECORD_READY="$HANDOFF_RECORD_READY" ROLL_SAFE="$HANDOFF_ROLL_SAFE" \
    PR_JSON="$pr_json" CANDIDATES_JSON="$HANDOFF_CANDIDATES_JSON" NEXT_ACTION="$next_action" RECORD_COMMAND="$record_command" \
      yq -n -o json -I0 '{
        "schema":strenv(SCHEMA),
        "resolved":(strenv(RESOLVED) == "1"),
        "reason_code":strenv(REASON_CODE),
        "reason":strenv(REASON_VALUE),
        "routing_status":strenv(ROUTING_STATUS),
        "phase":strenv(PHASE_VALUE),
        "stage":strenv(STAGE_VALUE),
        "seam":(strenv(SEAM_VALUE) | select(. != "") // null),
        "artifact":(strenv(ARTIFACT_VALUE) | select(. != "") // null),
        "artifact_kind":(strenv(KIND_VALUE) | select(. != "") // null),
        "recorded_commit":(strenv(COMMIT_VALUE) | select(. != "") // null),
        "checkout_branch":strenv(BRANCH_VALUE),
        "publication_required":(strenv(PUBLICATION_REQUIRED) == "1"),
        "watch_ready":(strenv(WATCH_READY) == "1"),
        "record_ready":(strenv(RECORD_READY) == "1"),
        "roll_safe":(strenv(ROLL_SAFE) == "1"),
        "pr":(strenv(PR_JSON) | from_json),
        "candidates":(strenv(CANDIDATES_JSON) | from_json),
        "next_action":strenv(NEXT_ACTION),
        "record_command":(strenv(RECORD_COMMAND) | select(. != "") // null)
      }'
  else
    printf '# SEAMS Handoff\n'
    printf 'routing_status: %s\n' "$HANDOFF_ROUTING_STATUS"
    printf 'reason: %s\n' "$HANDOFF_REASON"
    printf 'phase: %s\n' "${phase:-null}"
    printf 'stage: %s\n' "${stage:-null}"
    printf 'seam: %s\n' "${seam:-null}"
    printf 'artifact: %s\n' "${artifact:-null}"
    printf 'artifact_kind: %s\n' "${artifact_kind:-null}"
    printf 'recorded_commit: %s\n' "${HANDOFF_RECORDED_COMMIT:-null}"
    printf 'checkout_branch: %s\n' "$branch"
    printf 'checkout_branch_note: diagnostic only; never use it to select a handoff PR\n'
    if [[ "$HANDOFF_RESOLVED" == 1 ]]; then
      printf 'pr: #%s %s\n' "$HANDOFF_PR_NUMBER" "$HANDOFF_PR_URL"
      printf 'pr_state: %s\n' "$HANDOFF_PR_STATE"
      printf 'pr_head: %s %s\n' "$HANDOFF_PR_HEAD_REF" "$HANDOFF_PR_HEAD_OID"
      printf 'pr_base: %s %s\n' "$HANDOFF_PR_BASE_REF" "$HANDOFF_PR_BASE_OID"
      printf 'next_action: %s\n' "$next_action"
      printf 'record_command: %s\n' "$record_command"
      printf 'record_guard: %s\n' "$record_guard"
    else
      if [[ -n "$HANDOFF_CANDIDATES_TSV" ]]; then
        while IFS=$'\t' read -r candidate_number candidate_url candidate_state candidate_match candidate_reason; do
          printf 'candidate: #%s %s state=%s range_match=%s reason_code=%s\n' "$candidate_number" "$candidate_url" "$candidate_state" "$candidate_match" "$candidate_reason"
        done <<<"$HANDOFF_CANDIDATES_TSV"
      fi
      printf 'next_action: %s\n' "$next_action"
      printf 'guard: Do not watch or record any PR; repair or disambiguate first.\n'
    fi
  fi
  [[ "$HANDOFF_RESOLVED" == 1 ]]
}

# seams roll-check [--json]: is this a safe moment to end the coordinator's pi
# session and let `seams work` relaunch it? The safe predicate reuses the same
# commit-range resolver as `seams handoff`; branch is retained only as v1
# diagnostic metadata. Exit 0 = safe, 1 = unsafe, including JSON on exit 1.
cmd_roll_check() {
  local json=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --json) json=1; shift ;;
      --agent) shift 2 ;;
      -*) die "unknown roll-check option: $1" ;;
      *) die "roll-check takes no positional args" ;;
    esac
  done

  local root; root="$(project_root)"; cd "$root"
  local st; st="$(run_state --json 2>/dev/null || printf '{}')"
  local phase stage done_v branch seam pr="" artifact artifact_kind
  local safe=0 reason="" reason_code=not_handoff routing_status=not_handoff pr_url="" pr_head_oid="" commit=""
  phase="$(yq -p json -oy -r '.phase // ""' <<<"$st" 2>/dev/null || true)"
  stage="$(yq -p json -oy -r '.stage // ""' <<<"$st" 2>/dev/null || true)"
  done_v="$(yq -p json -oy -r '.done // false' <<<"$st" 2>/dev/null || true)"
  branch="$(yq -p json -oy -r '.branch // ""' <<<"$st" 2>/dev/null || true)"
  seam="$(yq -p json -oy -r '.current_seam.id // ""' <<<"$st" 2>/dev/null || true)"
  artifact="$(yq -p json -oy -r '.focus.artifact // ""' <<<"$st" 2>/dev/null || true)"
  artifact_kind="$(yq -p json -oy -r '.focus.kind // ""' <<<"$st" 2>/dev/null || true)"

  if [[ "$done_v" == "true" ]]; then
    reason="session is done; nothing to relaunch for"
  elif [[ "$phase" != "seams_in_progress" ]]; then
    reason="phase is '${phase:-unknown}', not seams_in_progress"
  elif [[ "$stage" != "handoff" ]]; then
    reason="stage is '${stage:-unknown}', not handoff (only a range-proven OPEN seam PR is interruption-free)"
  else
    if resolve_handoff_pr "$root" "$artifact"; then :; else :; fi
    handoff_derive_route "$phase" "$stage" "$artifact_kind"
    reason="$HANDOFF_REASON"
    reason_code="$HANDOFF_REASON_CODE"
    routing_status="$HANDOFF_ROUTING_STATUS"
    commit="$HANDOFF_RECORDED_COMMIT"
    if [[ "$HANDOFF_RESOLVED" == 1 ]]; then
      pr="$HANDOFF_PR_NUMBER"
      pr_url="$HANDOFF_PR_URL"
      pr_head_oid="$HANDOFF_PR_HEAD_OID"
    fi
    if [[ "$HANDOFF_ROLL_SAFE" == 1 ]]; then
      safe=1
      reason="handoff with range-proven OPEN PR #$pr; a fresh session can resume its CI/review watch without branch-based discovery"
    fi
  fi

  if [[ "$json" == 1 ]]; then
    SAFE="$safe" REASON="$reason" REASON_CODE="$reason_code" ROUTING_STATUS="$routing_status" STAGE_V="$stage" PHASE_V="$phase" SEAM="$seam" BRANCH_V="$branch" PR="$pr" SENTINEL="$SEAMS_ROLL_SENTINEL" \
    ARTIFACT_VALUE="$artifact" COMMIT_VALUE="$commit" PR_URL="$pr_url" PR_HEAD_OID="$pr_head_oid" \
      yq -n -o json -I0 '{
        "schema":"seams.roll-check.v1",
        "safe":(strenv(SAFE) == "1"),
        "reason":strenv(REASON),
        "phase":strenv(PHASE_V),
        "stage":strenv(STAGE_V),
        "seam":strenv(SEAM),
        "branch":strenv(BRANCH_V),
        "pr":(strenv(PR) | select(. != "") // null),
        "sentinel":strenv(SENTINEL),
        "reason_code":strenv(REASON_CODE),
        "routing_status":strenv(ROUTING_STATUS),
        "artifact":(strenv(ARTIFACT_VALUE) | select(. != "") // null),
        "commit":(strenv(COMMIT_VALUE) | select(. != "") // null),
        "pr_url":(strenv(PR_URL) | select(. != "") // null),
        "pr_head_oid":(strenv(PR_HEAD_OID) | select(. != "") // null)
      }'
  else
    [[ "$safe" == 1 ]] && printf 'safe: %s\n' "$reason" || printf 'not safe: %s\n' "$reason"
  fi
  [[ "$safe" == 1 ]]
}

# Resolve an --evidence token to an absolute path. A bare token (no slash, not a
# .log) is a `seams verify` run-id -> .seams/{issue}/evidence/<run-id>.log;
# anything with a slash or .log suffix is treated as a path (abs or root-rel).
resolve_evidence() {
  local root="$1" token="$2" dir
  dir="$(artifact_dir "$root")"
  if [[ "$token" == */* || "$token" == *.log ]]; then
    case "$token" in /*) printf '%s' "$token" ;; *) printf '%s/%s' "$root" "$token" ;; esac
  else
    printf '%s/evidence/%s.log' "$dir" "$token"
  fi
}

# seams verify [--seam <id>] [--slot c<k>] [--label <name>] [--tail <n>] -- <command...>
# Faithful, stack-agnostic evidence capture: run the command verbatim, redirect
# its combined stdout+stderr to a run-id-named file under .seams/{issue}/evidence/,
# and exit with the command's real exit code (redirect, not pipe, so $? is the
# command's). The ONLY thing printed to stdout — the sole content that enters an
# agent's context — is a compact summary: run-id, path, size, digest, and a
# bounded failure tail. The full transcript stays on disk, ready to feed
# `seams record --outcome verified --evidence <run-id>` without re-reading.
cmd_verify() {
  local seam="" slot="" label="" tail_n=30 row="" row_hash="" row_cmd=""; local -a cmd=()
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam)  seam="${2:-}"; shift 2 ;;
      --slot)  slot="${2:-}"; shift 2 ;;
      --label) label="${2:-}"; shift 2 ;;
      --tail)  tail_n="${2:-}"; shift 2 ;;
      --agent) shift 2 ;;
      --) shift; cmd=("$@"); break ;;
      -*) die "unknown verify option: $1 (put the command after --)" ;;
      *)  cmd=("$@"); break ;;
    esac
  done
  if [[ -n "$slot" ]]; then
    [[ "${#cmd[@]}" -eq 0 ]] || die "--slot executes the plan's reviewed row command; it cannot be combined with a supplied command"
  else
    [[ "${#cmd[@]}" -gt 0 ]] || die "usage: seams verify [--seam <id>] [--slot c<k>] [--label <name>] [--tail N] -- <command...>"
  fi
  [[ "$tail_n" =~ ^[0-9]+$ ]] || die "--tail must be a non-negative integer"
  local root dir issue canonical_root; root="$(project_root)"; cd "$root"
  dir="$(artifact_dir "$root")"; [[ -n "$dir" ]] || die "no issue configured; run 'seams setup' first"
  issue="$(seams_issue "$root")"; canonical_root="$(cd "$root" && pwd -P)"
  [[ -n "$seam" && "$seam" =~ ^[0-9]+$ ]] && printf -v seam '%04d' "$((10#$seam))"
  if [[ -n "$slot" ]]; then
    [[ -n "$seam" ]] || die "--slot requires --seam <id>"
    [[ "$slot" =~ ^c[1-9][0-9]*$ ]] || die "--slot takes exactly one slot id like c2 (got '$slot')"
    local plan_abs table
    plan_abs="$(seam_plan_file "$dir" "$seam")"
    [[ -n "$plan_abs" ]] || die "no seam plan found for seam $seam"
    if table="$(plan_slot_table "$plan_abs")"; then :; else die "the plan has no Planned Commits table"; fi
    if row="$(slot_row_from "$table" "$slot")"; then :; else die "slot $slot is not in the plan's Planned Commits table"; fi
    row_hash="$(slot_row_hash "$row")"
    row_cmd="$(awk -F '\t' '{print $4}' <<<"$row")"
    cmd=(bash -c "$row_cmd")
  fi
  # Sanitize label (default: slot id in slot mode, otherwise first command token).
  local raw_label="${label:-${slot:-${cmd[0]##*/}}}"
  label="$(printf '%s' "$raw_label" | tr -c 'A-Za-z0-9' '-' | sed 's/--*/-/g; s/^-//; s/-$//')"
  [[ -n "$label" ]] || label=verify
  local evdir="$dir/evidence"; mkdir -p "$evdir"
  # Verify-time currency stamp (#59): record the reviewable-diff binding hash
  # in the evidence provenance header so the verification packet can compute
  # each run's currency (current/stale) against the packet's binding hash.
  # Best-effort telemetry in a subshell — absent when the seam has no
  # artifacts yet or the diff base is unresolvable; never blocks the capture.
  local run_binding=""
  if [[ -n "$seam" ]]; then
    run_binding="$( (seam_binding_hash "$root" "$dir" "$seam") 2>/dev/null || true )"
  fi
  local ts run_id evfile rel
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  run_id="${seam:+$seam-}${label}-${ts}-$(printf '%04x' "$((RANDOM % 65536))")"
  evfile="$evdir/$run_id.log"; rel="${evfile#"$canonical_root"/}"

  # Capture the pure transcript to a temp file first so line counts are honest
  # (the on-disk evidence file adds a provenance header). Redirect, not pipe, so
  # $? is the command's real exit code.
  run_hooks pre_verify "$root" "$seam"
  emit_hooks_feedback

  local start end code dur tmp_out out_lines
  tmp_out="$(mktemp "${TMPDIR:-/tmp}/seams-verify.XXXXXX")" || die "failed to create capture buffer"
  start="$(date +%s)"
  if "${cmd[@]}" >"$tmp_out" 2>&1; then code=0; else code=$?; fi
  end="$(date +%s)"; dur=$((end - start))
  out_lines="$(wc -l <"$tmp_out" | tr -d ' ')"

  { printf '# seams verify\n# issue:    %s\n' "$issue"
    [[ -n "$seam" ]] && printf '# seam:     %s\n' "$seam"
    [[ -n "$run_binding" ]] && printf '# binding:  %s %s\n' "$SEAMS_DIFF_BINDING_SCHEME" "$run_binding"
    if [[ -n "$slot" ]]; then
      printf '# slot:     %s\n# slot_row_hash: %s\n' "$slot" "$row_hash"
    fi
    printf '# run_id:   %s\n# executed: ' "$run_id"
    if [[ -n "$slot" ]]; then printf '%s' "$row_cmd"; else printf '%q ' "${cmd[@]}"; fi
    printf '\n# started:  %s\n# exit:     %s (%ss)\n# output:   %s lines\n# ---\n' "$ts" "$code" "$dur" "$out_lines"
    cat "$tmp_out"
  } >"$evfile"

  local bytes digest
  bytes="$(wc -c <"$evfile" | tr -d ' ')"
  digest="$(sha256_file "$evfile" 2>/dev/null || true)"
  printf 'verify: exit %s in %ss\n' "$code" "$dur"
  printf 'run_id: %s\n' "$run_id"
  printf 'evidence: %s (%s output lines, %s bytes)\n' "$rel" "$out_lines" "$bytes"
  [[ -n "$digest" ]] && printf 'digest: %s\n' "$digest"
  if [[ "$code" != 0 ]]; then
    if [[ "$tail_n" -gt 0 && "$out_lines" -gt 0 ]]; then
      local show=$(( tail_n < out_lines ? tail_n : out_lines ))
      printf -- '-- showing last %s of %s lines (run_id %s — full log: seams evidence %s) --\n' "$show" "$out_lines" "$run_id" "$run_id"
      tail -n "$tail_n" "$tmp_out"
    fi
    # Consecutive-failure guard: count trailing failed runs of this same check
    # (same seam+label evidence prefix, newest first) and warn the caller out
    # of a retry loop. Evidence headers carry '# exit:' so no extra state is
    # needed; the timestamp in the filename makes lexicographic = chronological
    # (1s resolution — same-second ties may over-count; advisory only, so the
    # guard errs toward warning).
    local cf_prev cf_exit cf_fails=1
    while IFS= read -r cf_prev; do
      [[ "$cf_prev" == "$evfile" ]] && continue
      cf_exit="$(sed -n 's/^# exit:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$cf_prev" | head -1)"
      [[ "$cf_exit" =~ ^[0-9]+$ ]] || break
      [[ "$cf_exit" != 0 ]] || break
      cf_fails=$((cf_fails + 1))
    done < <(printf '%s\n' "$evdir/${seam:+$seam-}${label}-"????????T??????Z-????.log | sort -r)
    if (( cf_fails >= 2 )); then
      printf 'warning: this check has failed %s consecutive times — do not rerun it as-is. Diagnose first (seams evidence <run-id>), fix the underlying precondition/scope/code issue with the smallest change, then rerun once; if it still fails, stop and report the failure with the run-ids instead of retrying.\n' "$cf_fails"
    fi
  else
    if [[ -n "$slot" ]]; then
      local lint_out="" lint_rc=0 declared_n plan_rel
      plan_rel="${plan_abs#"$canonical_root"/}"
      if lint_out="$(slot_lint_findings "$plan_abs")"; then :; else lint_rc=$?; fi
      if [[ "$lint_rc" != 0 || -n "$lint_out" ]]; then
        printf 'plan slot contract is invalid (run: seams matter --check %s) — fix the plan before acting on any closing hint\n' "$plan_rel"
      else
        declared_n="$(slots_declared_n "$(fm_get "$plan_abs" '.commit_slots')")"
        if (( ${slot#c} == declared_n )); then
          printf 'final slot %s: no slot record — this row check is a verifier-side smoke step only; verified binds evidence from a separate non-slot run (seams verify --seam %s -- <command>), never from this capture\n' "$slot" "$seam"
        else
          printf 'close the slot: record committing --slot %s, create the commit, then seams record <plan-rel> --outcome committed --slot %s --source commit:<sha> --evidence %s\n' "$slot" "$slot" "$run_id"
        fi
      fi
    else
      printf 'record it: copy the verified legal command from seams state — first pass targets the seam plan; FR-15 repair targets the seam report — and bind --evidence %s\n' "$run_id"
    fi
  fi
  if daemon_allowed "$root"; then
    local verify_tail verify_detail
    verify_tail="$(tail -n 30 "$tmp_out" 2>/dev/null || true)"
    verify_detail="$(RUN_ID="$run_id" EXIT_CODE="$code" DURATION="$dur" EVIDENCE_REL="$rel" \
      DIGEST_VALUE="$digest" OUTPUT_LINES="$out_lines" OUTPUT_TAIL="$verify_tail" \
      yq -n -o json -I0 '{"stage":"verifying","run_id":strenv(RUN_ID),"exit":env(EXIT_CODE),"duration_secs":env(DURATION),"evidence":strenv(EVIDENCE_REL),"digest":strenv(DIGEST_VALUE),"output_lines":env(OUTPUT_LINES),"output_tail":strenv(OUTPUT_TAIL)}')"
    daemon_publish state "$root" verify "$seam" "$verify_detail" sync || true
  fi
  rm -f "$tmp_out"
  return "$code"
}

# seams ci-watch <pr> — block until the PR's CI reaches a terminal state, then
# print exactly ONE machine-parseable CI_RESULT line and exit. Built for agents:
# a single blocking call replaces sleep/poll loops (no tokens burn while a tool
# call runs). Deadline-bounded so it can never hang a session.
#   exit 0 = green, 1 = failing, 2 = timeout, 3 = error/usage
cmd_ci_watch() {
  local pr="" interval=60 timeout_s=2400 repo="" required=0 grace=300
  local -a await_logins=()
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --interval) interval="${2:-}"; shift 2 ;;
      --timeout)  timeout_s="${2:-}"; shift 2 ;;
      --repo)     repo="${2:-}"; shift 2 ;;
      --required) required=1; shift ;;
      --await-review) [[ -n "${2:-}" ]] || die "--await-review takes a login"; await_logins+=("$2"); shift 2 ;;
      --agent) shift 2 ;;
      -h|--help)
        cat <<'EOF'
Usage: seams ci-watch <pr-number> [--interval N] [--timeout N] [--repo owner/repo] [--required] [--await-review <login>]...

Blocks until the PR's CI checks reach a terminal state (all pass, any fail, or
deadline), then prints exactly one line and exits:

  CI_RESULT pr=<n> status=<green|failing|timeout|error> elapsed=<s>s [failed="name1; name2"] [pending="..."] [pending_reviews="..."]

--await-review <login> (repeatable) additionally requires each named login
(e.g. an automated review bot) to have submitted a PR review or comment before
reporting green. NOTE: review bots do not run on draft PRs — `gh pr ready <pr>`
first, or this will wait until the deadline.

Exit codes: 0 green, 1 failing, 2 timeout, 3 error.
Defaults: --interval 60s, --timeout 2400s (40 min). --required watches only
required checks. Checks not yet registered right after a push count as pending
for the first 300s, then as an error.
EOF
        return 0 ;;
      -*) die "unknown ci-watch option: $1" ;;
      *) [[ -z "$pr" ]] || die "ci-watch takes one PR number"; pr="$1"; shift ;;
    esac
  done
  [[ "$pr" =~ ^[0-9]+$ ]] || { printf 'CI_RESULT pr=%s status=error elapsed=0s detail="usage: seams ci-watch <pr-number>"\n' "${pr:-?}"; return 3; }
  [[ "$interval" =~ ^[0-9]+$ && "$interval" -ge 5 ]] || die "--interval must be an integer >= 5"
  [[ "$timeout_s" =~ ^[0-9]+$ && "$timeout_s" -ge "$interval" ]] || die "--timeout must be an integer >= interval"
  command -v gh >/dev/null 2>&1 || { printf 'CI_RESULT pr=%s status=error elapsed=0s detail="gh CLI not found"\n' "$pr"; return 3; }

  local -a gh_args=(pr checks "$pr")
  [[ -n "$repo" ]] && gh_args+=(--repo "$repo")
  [[ "$required" == 1 ]] && gh_args+=(--required)

  local start now elapsed out rc failed pending seen missing l
  start="$(date +%s)"
  while :; do
    if out="$(gh "${gh_args[@]}" 2>&1)"; then rc=0; else rc=$?; fi
    now="$(date +%s)"; elapsed=$((now - start))
    # gh pr checks TSV: name<TAB>state<TAB>elapsed<TAB>url  (state: pass|fail|pending|skipping)
    failed="$(awk -F'\t' 'tolower($2)=="fail"{printf "%s%s", sep, $1; sep="; "}' <<<"$out")"
    pending="$(awk -F'\t' 'tolower($2)=="pending"||tolower($2)=="queued"{printf "%s%s", sep, $1; sep="; "}' <<<"$out")"
    if [[ "$rc" -eq 0 && -z "$pending" ]]; then
      missing=""
      if [[ "${#await_logins[@]}" -gt 0 ]]; then
        # Checks are green; also require each awaited login to have reported
        # via a PR review or comment. Draft PRs suppress review bots — the
        # caller must `gh pr ready` first.
        seen="$(gh pr view "$pr" ${repo:+--repo "$repo"} \
          --json reviews,comments \
          --jq '[(.reviews // [])[].author.login, (.comments // [])[].author.login] | unique | .[]' 2>/dev/null || true)"
        for l in "${await_logins[@]}"; do
          grep -qxF "$l" <<<"$seen" || missing="${missing:+$missing; }$l"
        done
      fi
      if [[ -z "$missing" ]]; then
        printf 'CI_RESULT pr=%s status=green elapsed=%ss\n' "$pr" "$elapsed"
        return 0
      fi
      if [[ $((elapsed + interval)) -gt "$timeout_s" ]]; then
        printf 'CI_RESULT pr=%s status=timeout elapsed=%ss pending_reviews="%s"\n' "$pr" "$elapsed" "$missing"
        return 2
      fi
      sleep "$interval"
      continue
    fi
    if [[ -n "$failed" ]]; then
      printf 'CI_RESULT pr=%s status=failing elapsed=%ss failed="%s"\n' "$pr" "$elapsed" "$failed"
      return 1
    fi
    if [[ "$rc" -ne 0 && "$rc" -ne 8 && -z "$pending" ]]; then
      # rc 8 = checks still pending. Anything else with no parsed pending rows:
      # right after a push, checks may not be registered yet — tolerate inside
      # the grace window, otherwise surface the gh error.
      if [[ "$elapsed" -ge "$grace" ]]; then
        printf 'CI_RESULT pr=%s status=error elapsed=%ss detail="%s"\n' "$pr" "$elapsed" "$(head -1 <<<"$out" | tr '\t"' ' -')"
        return 3
      fi
    fi
    if [[ $((elapsed + interval)) -gt "$timeout_s" ]]; then
      printf 'CI_RESULT pr=%s status=timeout elapsed=%ss pending="%s"\n' "$pr" "$elapsed" "${pending:-unknown}"
      return 2
    fi
    sleep "$interval"
  done
}

# ── External PR feedback (#66) ───────────────────────────────────────────────
# GitHub PR feedback — human review comments, bot findings (Copilot, Sentry,
# …), and CI failures on a seam's PR — is captured into the ledger as
# append-only `external_feedback` facts and classified afterwards by separate
# `feedback_triage` records. Guard rails (normative, #66 §4): captured
# feedback NEVER auto-opens review rounds, NEVER auto-invalidates approvals,
# NEVER auto-triggers work. It is data with provenance; the coordinator
# triages it, and follow-up work is created explicitly via #63 t1/t2 routing.
# Capture is read-only against GitHub (GET/query endpoints only) and anchors
# PR identity exactly like `seams handoff`: by the ledger's recorded full
# commit SHA, never by branch name.
#
# external_feedback record schema (v1) — the #64 reflector consumes these
# records as escape-analysis ground truth; keep this block and the CHANGELOG
# entry in sync when it changes:
#   {"schema_version":1, "issue", "artifact":<handoff artifact rel>,
#    "record":"external_feedback", "role":"github", "outcome":"captured",
#    "seam":<seam id|null>, "pr":<number>,
#    "sha":<40-hex recorded-commit anchor>,
#    "source":"human:<login>" | "bot:<app>" | "ci:<check>",
#    "author_type":"human"|"bot"|"ci",
#    "feedback_id":"ef-<pr>-<key>"      (stable, citable — scope lines and
#                                        triage records reference this),
#    "external_id":"review_comment:<id>" | "issue_comment:<id>" |
#                  "review:<id>" | "check:<name>@<head-sha>",
#    "path":<file|null>, "line":<n|null>, "body":<verbatim text>,
#    "thread_status":"resolved"|"unresolved"|"outdated"|"none"|"unknown",
#    "verdict":"approve"|"request-changes"|"comment"|<review state>|null,
#    "submitted_at":<ts|null>, "recorded_at":<ts>}
#   Dedup: at most one record per external_id, ever — re-running capture
#   appends nothing for already-captured items.
#
# feedback_triage record schema (v1) — separate record so re-triage appends
# (latest per feedback_ref wins) and captured facts are never rewritten:
#   {"schema_version":1, "issue", "artifact", "record":"feedback_triage",
#    "role":<triager>, "outcome":"triaged", "feedback_ref":<feedback_id>,
#    "disposition":"escaped-defect"|"style-nit"|"question"|"false-positive"|
#                  "praise-noop",
#    "gate":"plan"|"verification"|"adversarial-pass"|"lint"|"none"|null
#          (required iff disposition is escaped-defect: which gate should
#           have caught it),
#    "details":<confirmation/reasoning|null>, "recorded_at":<ts>}
# Neither record type carries a lifecycle outcome, so artifact_lifecycle and
# stage derivation ignore them by construction (outcomes `captured` and
# `triaged` are not lifecycle verbs).

PR_FEEDBACK_DISPOSITIONS="escaped-defect style-nit question false-positive praise-noop"
PR_FEEDBACK_GATES="plan verification adversarial-pass lint none"

# All external_ids already captured (any artifact) — the dedup set.
pr_feedback_existing_ids() {
  local root="$1" lf
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  yq -p json -oy -r 'select(.record == "external_feedback") | .external_id' "$lf" 2>/dev/null || true
  return 0
}

# Known bot app logins from seams.toml (`bot_apps` under [seams]) so app
# comments whose API author type degrades to User are still tagged bot:<app>.
pr_feedback_bot_apps() {
  local cf="$1/.seams/seams.toml"
  [[ -f "$cf" ]] || return 0
  yq -p toml -oy -r '.seams.bot_apps // [] | .[]' "$cf" 2>/dev/null || true
  return 0
}

# pr_feedback_source <login> <api-user-type> <allowlist> → PF_SOURCE PF_ATYPE
pr_feedback_source() {
  local login="$1" utype="$2" allow="$3" app lower
  app="${login%\[bot\]}"
  lower="$(printf '%s' "$app" | tr '[:upper:]' '[:lower:]')"
  if [[ "$utype" == "Bot" ]] || grep -qxF "$lower" <<<"$allow" 2>/dev/null; then
    PF_SOURCE="bot:$lower"; PF_ATYPE=bot
  else
    PF_SOURCE="human:$login"; PF_ATYPE=human
  fi
}

# Append one external_feedback fact. Args:
#   root rel seam pr sha feedback_id external_id source author_type
#   path line body_b64 thread_status verdict submitted_at
pr_feedback_append() {
  local root="$1" rel="$2" seam="$3" pr="$4" sha="$5" fid="$6" extid="$7" source="$8" atype="$9"
  local fpath="${10}" fline="${11}" body_b64="${12}" tstatus="${13}" verdict="${14}" submitted="${15}"
  local lf ts issue
  lf="$(records_ledger "$root")"; [[ -n "$lf" ]] || die "no issue configured; run 'seams setup' first"
  mkdir -p "$(dirname "$lf")"
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; issue="$(seams_issue "$root")"
  ISSUE="$issue" ARTIFACT="$rel" SEAM="$seam" PR="$pr" SHA="$sha" FID="$fid" EXTID="$extid" SRC="$source" ATYPE="$atype" \
  FPATH="$fpath" FLINE="$fline" BODY64="$body_b64" TSTATUS="$tstatus" VERDICT="$verdict" SUBMITTED="$submitted" TS="$ts" \
  yq -n -o json -I0 '{
    "schema_version":1,
    "issue":strenv(ISSUE),
    "artifact":strenv(ARTIFACT),
    "record":"external_feedback",
    "role":"github",
    "outcome":"captured",
    "seam":(strenv(SEAM) | select(. != "") // null),
    "pr":(strenv(PR) | tonumber),
    "sha":strenv(SHA),
    "source":strenv(SRC),
    "author_type":strenv(ATYPE),
    "feedback_id":strenv(FID),
    "external_id":strenv(EXTID),
    "path":(strenv(FPATH) | select(. != "") // null),
    "line":(strenv(FLINE) | (select(. != "") | tonumber) // null),
    "body":(strenv(BODY64) | @base64d),
    "thread_status":strenv(TSTATUS),
    "verdict":(strenv(VERDICT) | select(. != "") // null),
    "submitted_at":(strenv(SUBMITTED) | select(. != "") // null),
    "recorded_at":strenv(TS)
  }' >> "$lf" || die "failed to append external_feedback record to ledger"
  ledger_invalidate
}

# Append one feedback_triage classification (append-only; never rewrites the
# captured fact — latest triage per feedback_ref wins on read).
pr_feedback_triage_append() {
  local root="$1" rel="$2" role="$3" fref="$4" disposition="$5" gate="$6" details="$7"
  local lf ts issue
  lf="$(records_ledger "$root")"; [[ -n "$lf" ]] || die "no issue configured; run 'seams setup' first"
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; issue="$(seams_issue "$root")"
  ISSUE="$issue" ARTIFACT="$rel" ROLE="$role" FREF="$fref" DISPOSITION="$disposition" GATE="$gate" DETAILS="$details" TS="$ts" \
  yq -n -o json -I0 '{
    "schema_version":1,
    "issue":strenv(ISSUE),
    "artifact":strenv(ARTIFACT),
    "record":"feedback_triage",
    "role":strenv(ROLE),
    "outcome":"triaged",
    "feedback_ref":strenv(FREF),
    "disposition":strenv(DISPOSITION),
    "gate":(strenv(GATE) | select(. != "") // null),
    "details":(strenv(DETAILS) | select(. != "") // null),
    "recorded_at":strenv(TS)
  }' >> "$lf" || die "failed to append feedback_triage record to ledger"
  ledger_invalidate
}

# GraphQL review-thread resolution map: one "databaseId<TAB>status" line per
# inline review comment (status: resolved | unresolved | outdated). Best
# effort — a failed query degrades every thread to "unknown", never blocks
# capture.
pr_feedback_thread_map() {
  local repo="$1" number="$2" owner name resp
  owner="${repo%%/*}"; name="${repo##*/}"
  resp="$(handoff_gh api graphql \
    -f query='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){pullRequest(number:$number){reviewThreads(first:100){nodes{isResolved isOutdated comments(first:100){nodes{databaseId}}}}}}}' \
    -f owner="$owner" -f name="$name" -F number="$number" 2>/dev/null)" || return 1
  printf '%s' "$resp" | yq -p json -o tsv \
    '.data.repository.pullRequest.reviewThreads.nodes[] | ((.isResolved // false) | tostring) as $r | ((.isOutdated // false) | tostring) as $o | .comments.nodes[] | [(.databaseId // "-"), $r + ":" + $o]' 2>/dev/null \
    | awk -F'\t' '{
        status = "unresolved"
        if ($2 ~ /^true:/) status = "resolved"
        else if ($2 == "false:true") status = "outdated"
        print $1 "\t" status
      }'
  return 0
}

# One paginated read-only collection, flattened to per-item TSV rows.
#   pr_feedback_api_rows <endpoint> <yq flatten+row expression>
pr_feedback_api_rows() {
  local endpoint="$1" expr="$2" out
  out="$(handoff_gh api --paginate --slurp -H 'Accept: application/vnd.github+json' "$endpoint" 2>/dev/null)" || return 1
  printf '%s' "$out" | yq -p json -o tsv "$expr" 2>/dev/null
  return 0
}

# Latest triage per feedback_ref: "feedback_ref<TAB>disposition<TAB>gate".
pr_feedback_latest_triage() {
  local root="$1" lf
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  yq -p json -o tsv 'select(.record == "feedback_triage") | [.feedback_ref // "-", .disposition // "-", .gate // "-"]' "$lf" 2>/dev/null \
    | awk -F'\t' '{ latest[$1] = $0 } END { for (k in latest) print latest[k] }'
  return 0
}

# Session-wide external-feedback rollup for `seams state` (#66 consumption
# path 1: unresolved escapes surface to the next seam through the state
# packet, never through auto-opened work). Sets EF_CAPTURED, EF_PENDING,
# EF_ESCAPED, EF_LINES (one display line per escaped defect), EF_JSON.
pr_feedback_state_summary() {
  local root="$1" lf fb tr fid src fpath fline tstatus pr disposition gate row trow line_disp
  EF_CAPTURED=0 EF_PENDING=0 EF_ESCAPED=0 EF_LINES="" EF_JSON=null
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || return 0
  grep -q '"record":"external_feedback"' "$lf" 2>/dev/null || return 0
  fb="$(yq -p json -o tsv 'select(.record == "external_feedback") | [.feedback_id // "-", .source // "-", .path // "-", .line // "-", .thread_status // "-", .pr // "-"]' "$lf" 2>/dev/null || true)"
  [[ -n "$fb" ]] || return 0
  tr="$(pr_feedback_latest_triage "$root")"
  local escaped_json="[]"
  while IFS=$'\t' read -r fid src fpath fline tstatus pr; do
    [[ -n "$fid" && "$fid" != "-" ]] || continue
    EF_CAPTURED=$((EF_CAPTURED + 1))
    trow="$(awk -F'\t' -v id="$fid" '$1 == id { print; exit }' <<<"$tr")"
    if [[ -z "$trow" ]]; then
      EF_PENDING=$((EF_PENDING + 1))
      continue
    fi
    IFS=$'\t' read -r _ disposition gate <<<"$trow"
    if [[ "$disposition" == "escaped-defect" ]]; then
      EF_ESCAPED=$((EF_ESCAPED + 1))
      line_disp="$fid $src"
      [[ -n "$gate" && "$gate" != "-" ]] && line_disp+=" gate=$gate"
      [[ -n "$fpath" && "$fpath" != "-" ]] && { line_disp+=" $fpath"; [[ -n "$fline" && "$fline" != "-" ]] && line_disp+=":$fline"; }
      line_disp+=" $tstatus (PR #$pr)"
      EF_LINES+="${EF_LINES:+$'\n'}$line_disp"
      escaped_json="$(ACC="$escaped_json" FID="$fid" SRC="$src" GATE="$gate" FPATH="$fpath" FLINE="$fline" TSTATUS="$tstatus" PR="$pr" \
        yq -n -o json -I0 '(strenv(ACC) | from_json) + [{
          "id":strenv(FID),
          "source":strenv(SRC),
          "gate":(strenv(GATE) | select(. != "-" and . != "") // null),
          "path":(strenv(FPATH) | select(. != "-" and . != "") // null),
          "line":(strenv(FLINE) | (select(. != "-" and . != "") | tonumber) // null),
          "thread_status":strenv(TSTATUS),
          "pr":(strenv(PR) | tonumber)
        }]')"
    fi
  done <<<"$fb"
  EF_JSON="$(CAPTURED="$EF_CAPTURED" PENDING="$EF_PENDING" ESCAPED_JSON="$escaped_json" \
    yq -n -o json -I0 '{"captured":(strenv(CAPTURED) | tonumber),"pending_triage":(strenv(PENDING) | tonumber),"escaped_defects":(strenv(ESCAPED_JSON) | from_json)}')"
  return 0
}

cmd_pr_feedback() {
  local seam="" since="" json=0 list=0 triage="" disposition="" gate="" details="" tsource="coordinator"
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam)        seam="${2:-}"; shift 2 ;;
      --since)       since="${2:-}"; shift 2 ;;
      --json)        json=1; shift ;;
      --list)        list=1; shift ;;
      --triage)      triage="${2:-}"; shift 2 ;;
      --disposition) disposition="${2:-}"; shift 2 ;;
      --gate)        gate="${2:-}"; shift 2 ;;
      --details)     details="${2:-}"; shift 2 ;;
      --source)      tsource="${2:-}"; shift 2 ;;
      --agent) shift 2 ;;
      -h|--help)
        cat <<'USAGE'
Usage:
  seams pr-feedback [--seam <id>] [--since <ts>] [--json]
      Read-only capture of GitHub PR feedback (review comments/threads, bot
      findings, failed checks, review verdicts) into append-only
      external_feedback ledger records. PR identity is anchored by the seam's
      recorded full commit SHA (same proof as `seams handoff`; works at stage
      handoff and post-merge at stage complete). Items are deduplicated by
      comment id — re-running adds nothing. Guard rails: captured feedback
      never opens review rounds, never invalidates approvals, never triggers
      work; posting replies/resolutions stays with the handoff flow.
  seams pr-feedback --list [--json] [--seam <id>]
      Captured feedback with the latest triage disposition per item.
  seams pr-feedback --triage <feedback-id> --disposition <d> [--gate <g>]
                    [--details <text>] [--source <triager>]
      Append a feedback_triage classification (separate record — captured
      facts are never rewritten; re-triage appends and the latest wins).
      Dispositions: escaped-defect | style-nit | question | false-positive |
      praise-noop. --gate (required iff escaped-defect) attributes which gate
      should have caught it: plan | verification | adversarial-pass | lint |
      none. A bot/CI finding triaged escaped-defect requires --details
      confirming the defect is real (else record it false-positive).
USAGE
        return 0 ;;
      -*) die "unknown pr-feedback option: $1" ;;
      *) die "pr-feedback takes no positional args" ;;
    esac
  done
  local root; root="$(project_root)"; cd "$root"

  if [[ -n "$triage" ]]; then
    pr_feedback_do_triage "$root" "$triage" "$disposition" "$gate" "$details" "$tsource"
    return 0
  fi
  if [[ "$list" == 1 ]]; then
    pr_feedback_do_list "$root" "$seam" "$json"
    return 0
  fi
  pr_feedback_do_capture "$root" "$seam" "$since" "$json"
}

pr_feedback_do_triage() {
  local root="$1" fid="$2" disposition="$3" gate="$4" details="$5" tsource="$6"
  local lf row rel src pr
  case " $PR_FEEDBACK_DISPOSITIONS " in
    *" $disposition "*) ;;
    *) die "--disposition must be one of: ${PR_FEEDBACK_DISPOSITIONS// /|} (got '${disposition:-none}')" ;;
  esac
  if [[ "$disposition" == "escaped-defect" ]]; then
    case " $PR_FEEDBACK_GATES " in
      *" $gate "*) ;;
      *) die "escaped-defect requires --gate <${PR_FEEDBACK_GATES// /|}>: which gate should have caught it" ;;
    esac
  else
    [[ -z "$gate" ]] || die "--gate is only legal with --disposition escaped-defect"
  fi
  lf="$(records_ledger "$root")"; [[ -n "$lf" && -f "$lf" ]] || die "no records ledger; nothing captured yet"
  row="$(FID="$fid" yq -p json -o tsv 'select(.record == "external_feedback" and .feedback_id == strenv(FID)) | [.artifact // "-", .source // "-", .pr // "-"]' "$lf" 2>/dev/null | head -n1)"
  [[ -n "$row" ]] || die "no external_feedback record with feedback_id '$fid' (see 'seams pr-feedback --list')"
  IFS=$'\t' read -r rel src pr <<<"$row"
  # Bot findings get the same skeptical treatment as internal reviewers (#62's
  # evidence rule): an escaped-defect disposition for a bot/CI finding needs
  # the triager's confirmation that the defect is real.
  if [[ "$disposition" == "escaped-defect" ]]; then
    case "$src" in
      bot:*|ci:*)
        [[ -n "$details" ]] || die "bot/CI finding: confirm the defect is real with --details \"<how it was confirmed>\" — an unconfirmed bot finding records --disposition false-positive (itself valuable precision data)" ;;
    esac
  fi
  pr_feedback_triage_append "$root" "$rel" "$tsource" "$fid" "$disposition" "$gate" "$details"
  printf 'triaged: %s → %s%s\n' "$fid" "$disposition" "${gate:+ (gate: $gate)}"
  if [[ "$disposition" == "escaped-defect" ]]; then
    printf 'route: an actionable escaped defect spawns a t1/t2 follow-up seam (never t3 by default) whose scope line cites %s; the PR thread gets the fix commit SHA. Nothing is auto-opened — create the seam explicitly.\n' "$fid"
  fi
}

pr_feedback_do_list() {
  local root="$1" seam="$2" json="$3" lf fb tr seam_padded="" items_json="[]"
  local fid src fpath fline tstatus pr fseam trow disposition gate line_disp
  lf="$(records_ledger "$root")"
  if [[ -z "$lf" || ! -f "$lf" ]] || ! grep -q '"record":"external_feedback"' "$lf" 2>/dev/null; then
    if [[ "$json" == 1 ]]; then printf '{"schema":"seams.pr-feedback-list.v1","items":[]}\n'; else printf 'no external feedback captured yet\n'; fi
    return 0
  fi
  [[ -n "$seam" ]] && printf -v seam_padded '%04d' "$((10#$seam))"
  fb="$(yq -p json -o tsv 'select(.record == "external_feedback") | [.feedback_id // "-", .seam // "-", .source // "-", .path // "-", .line // "-", .thread_status // "-", .pr // "-", .verdict // "-"]' "$lf" 2>/dev/null || true)"
  tr="$(pr_feedback_latest_triage "$root")"
  local shown=0
  [[ "$json" == 1 ]] || printf '# SEAMS PR Feedback — captured items (facts; triage classifies, never rewrites)\n'
  while IFS=$'\t' read -r fid fseam src fpath fline tstatus pr verdict; do
    [[ -n "$fid" && "$fid" != "-" ]] || continue
    [[ -n "$seam_padded" && "$fseam" != "$seam_padded" ]] && continue
    shown=$((shown + 1))
    disposition=untriaged; gate="-"
    trow="$(awk -F'\t' -v id="$fid" '$1 == id { print; exit }' <<<"$tr")"
    [[ -n "$trow" ]] && IFS=$'\t' read -r _ disposition gate <<<"$trow"
    if [[ "$json" == 1 ]]; then
      items_json="$(ACC="$items_json" FID="$fid" FSEAM="$fseam" SRC="$src" FPATH="$fpath" FLINE="$fline" TSTATUS="$tstatus" PR="$pr" VERDICT="$verdict" DISPOSITION="$disposition" GATE="$gate" \
        yq -n -o json -I0 '(strenv(ACC) | from_json) + [{
          "id":strenv(FID),
          "seam":(strenv(FSEAM) | select(. != "-") // null),
          "source":strenv(SRC),
          "path":(strenv(FPATH) | select(. != "-") // null),
          "line":(strenv(FLINE) | (select(. != "-") | tonumber) // null),
          "thread_status":strenv(TSTATUS),
          "pr":(strenv(PR) | tonumber),
          "verdict":(strenv(VERDICT) | select(. != "-") // null),
          "disposition":strenv(DISPOSITION),
          "gate":(strenv(GATE) | select(. != "-" and . != "") // null)
        }]')"
    else
      line_disp="  $fid $src"
      [[ "$fpath" != "-" ]] && { line_disp+=" $fpath"; [[ "$fline" != "-" ]] && line_disp+=":$fline"; }
      line_disp+=" $tstatus"
      [[ "$verdict" != "-" ]] && line_disp+=" verdict=$verdict"
      line_disp+=" — $disposition"
      [[ "$gate" != "-" && -n "$gate" ]] && line_disp+=" gate=$gate"
      printf '%s\n' "$line_disp"
    fi
  done <<<"$fb"
  if [[ "$json" == 1 ]]; then
    ITEMS="$items_json" yq -n -o json -I0 '{"schema":"seams.pr-feedback-list.v1","items":(strenv(ITEMS) | from_json)}'
  else
    [[ "$shown" -gt 0 ]] || printf '  (none%s)\n' "${seam_padded:+ for seam $seam_padded}"
    printf 'triage: seams pr-feedback --triage <id> --disposition <d> [--gate <g>] [--details <text>]\n'
  fi
}

pr_feedback_do_capture() {
  local root="$1" seam="$2" since="$3" json="$4"
  local dir rel="" src_abs st seam_id="" existing new_items=0 dup_items=0 skipped=0 notes=""
  local allow thread_map reviews review_comments issue_comments check_runs
  local items_json="[]" captured_lines=""

  if [[ -n "$seam" ]]; then
    dir="$(artifact_dir "$root")"; [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
    seam_diff_resolve "$root" "$dir" "$seam" || die "no seam '$SD_SEAM' in ${dir#$root/}/"
    src_abs="${SD_REPORT_ABS:-${SD_PLAN_ABS:-$SD_SCOPE_ABS}}"
    rel="${src_abs#"$root"/}"
  else
    st="$(run_state --json 2>/dev/null || printf '{}')"
    rel="$(printf '%s' "$st" | yq -p json -oy -r '.focus.artifact // ""' 2>/dev/null || true)"
    [[ -n "$rel" ]] || die "no focused artifact; pass --seam <id> to capture feedback for a specific (possibly shipped) seam"
  fi

  # Same anchoring as `seams handoff`: PR identity is proven from the ledger's
  # recorded full commit SHA. HANDOFF_ALLOW_COMPLETE also admits shipped seams
  # (post-merge sweep). Read-only: resolution + collection are GET/query only.
  HANDOFF_ALLOW_COMPLETE=1
  if ! resolve_handoff_pr "$root" "$rel"; then
    HANDOFF_ALLOW_COMPLETE=0
    die "cannot resolve the seam's PR ($HANDOFF_REASON_CODE): $HANDOFF_REASON"
  fi
  HANDOFF_ALLOW_COMPLETE=0
  seam_id="$(fm_get "$root/$rel" '.seam_id')"; [[ "$seam_id" == "null" ]] && seam_id=""

  existing="$(pr_feedback_existing_ids "$root")"
  allow="$(pr_feedback_bot_apps "$root")"
  thread_map="$(pr_feedback_thread_map "$HANDOFF_REPO" "$HANDOFF_PR_NUMBER")" || { thread_map=""; notes+="${notes:+; }thread resolution unavailable (threads recorded as unknown)"; }

  reviews="$(pr_feedback_api_rows "repos/$HANDOFF_REPO/pulls/$HANDOFF_PR_NUMBER/reviews" \
    '.[] | .[] | [.id // "-", .user.login // "-", .user.type // "-", ((.state // "") | downcase | select(. != "") // "-"), ((.body // "") | @base64 | select(. != "") // "-"), .submitted_at // "-"]')" \
    || die "could not fetch PR reviews for #$HANDOFF_PR_NUMBER; no records were written"
  review_comments="$(pr_feedback_api_rows "repos/$HANDOFF_REPO/pulls/$HANDOFF_PR_NUMBER/comments" \
    '.[] | .[] | [.id // "-", .user.login // "-", .user.type // "-", .path // "-", (.line // .original_line // "-"), ((.body // "") | @base64 | select(. != "") // "-"), .created_at // "-", .pull_request_review_id // "-"]')" \
    || die "could not fetch PR review comments for #$HANDOFF_PR_NUMBER; no records were written"
  issue_comments="$(pr_feedback_api_rows "repos/$HANDOFF_REPO/issues/$HANDOFF_PR_NUMBER/comments" \
    '.[] | .[] | [.id // "-", .user.login // "-", .user.type // "-", ((.body // "") | @base64 | select(. != "") // "-"), .created_at // "-"]')" \
    || die "could not fetch PR conversation comments for #$HANDOFF_PR_NUMBER; no records were written"
  if ! check_runs="$(pr_feedback_api_rows "repos/$HANDOFF_REPO/commits/$HANDOFF_PR_HEAD_OID/check-runs" \
    '.[] | .check_runs[] | [.name // "-", .status // "-", .conclusion // "-", .completed_at // "-"]')"; then
    check_runs=""; notes+="${notes:+; }check-run query unavailable (CI outcomes skipped)"
  fi

  # capture_item <feedback_id> <external_id> <source> <atype> <path> <line> <body_b64> <thread_status> <verdict> <submitted>
  capture_item() {
    local fid="$1" extid="$2" src="$3" atype="$4" fpath="$5" fline="$6" body64="$7" tstatus="$8" verdict="$9" submitted="${10}"
    if [[ -n "$since" && -n "$submitted" && "$submitted" < "$since" ]]; then skipped=$((skipped + 1)); return 0; fi
    if grep -qxF "$extid" <<<"$existing" 2>/dev/null; then dup_items=$((dup_items + 1)); return 0; fi
    [[ "$body64" == "-" ]] && body64=""
    pr_feedback_append "$root" "$rel" "$seam_id" "$HANDOFF_PR_NUMBER" "$HANDOFF_RECORDED_COMMIT" \
      "$fid" "$extid" "$src" "$atype" "$fpath" "$fline" "$body64" "$tstatus" "$verdict" "$submitted"
    existing+="${existing:+$'\n'}$extid"
    new_items=$((new_items + 1))
    local disp="  $fid $src"
    [[ -n "$fpath" ]] && { disp+=" $fpath"; [[ -n "$fline" ]] && disp+=":$fline"; }
    disp+=" $tstatus"
    [[ -n "$verdict" ]] && disp+=" verdict=$verdict"
    captured_lines+="${captured_lines:+$'\n'}$disp"
    items_json="$(ACC="$items_json" FID="$fid" EXTID="$extid" SRC="$src" FPATH="$fpath" FLINE="$fline" TSTATUS="$tstatus" VERDICT="$verdict" \
      yq -n -o json -I0 '(strenv(ACC) | from_json) + [{
        "id":strenv(FID),
        "external_id":strenv(EXTID),
        "source":strenv(SRC),
        "path":(strenv(FPATH) | select(. != "") // null),
        "line":(strenv(FLINE) | (select(. != "") | tonumber) // null),
        "thread_status":strenv(TSTATUS),
        "verdict":(strenv(VERDICT) | select(. != "") // null)
      }]')"
  }

  local rid login utype rstate body64 submitted cpath cline created prid tstatus verdict cname cstatus conclusion completed slug

  # Review verdicts with prose bodies (approve / request-changes context).
  while IFS=$'\t' read -r rid login utype rstate body64 submitted; do
    [[ -n "$rid" && "$rid" != "-" ]] || continue
    [[ "$body64" != "-" ]] || continue   # verdict-only reviews carry no feedback text
    pr_feedback_source "$login" "$utype" "$allow"
    case "$rstate" in
      approved) verdict=approve ;;
      changes_requested) verdict=request-changes ;;
      commented) verdict=comment ;;
      *) verdict="$rstate"; [[ "$verdict" == "-" ]] && verdict="" ;;
    esac
    [[ "$submitted" == "-" ]] && submitted=""
    capture_item "ef-$HANDOFF_PR_NUMBER-rv$rid" "review:$rid" "$PF_SOURCE" "$PF_ATYPE" "" "" "$body64" "none" "$verdict" "$submitted"
  done <<<"$reviews"

  # Inline review comments (threads), with GraphQL resolution status and the
  # parent review's verdict as context.
  while IFS=$'\t' read -r rid login utype cpath cline body64 created prid; do
    [[ -n "$rid" && "$rid" != "-" ]] || continue
    pr_feedback_source "$login" "$utype" "$allow"
    tstatus="$(awk -F'\t' -v id="$rid" '$1 == id { print $2; exit }' <<<"$thread_map")"
    [[ -n "$tstatus" ]] || tstatus=unknown
    verdict=""
    if [[ "$prid" != "-" && -n "$prid" ]]; then
      verdict="$(awk -F'\t' -v id="$prid" '$1 == id { print $4; exit }' <<<"$reviews")"
      case "$verdict" in
        approved) verdict=approve ;;
        changes_requested) verdict=request-changes ;;
        commented) verdict=comment ;;
        -) verdict="" ;;
      esac
    fi
    [[ "$cpath" == "-" ]] && cpath=""
    [[ "$cline" == "-" ]] && cline=""
    [[ "$created" == "-" ]] && created=""
    capture_item "ef-$HANDOFF_PR_NUMBER-rc$rid" "review_comment:$rid" "$PF_SOURCE" "$PF_ATYPE" "$cpath" "$cline" "$body64" "$tstatus" "$verdict" "$created"
  done <<<"$review_comments"

  # PR conversation comments (where app annotations like Sentry usually land).
  while IFS=$'\t' read -r rid login utype body64 created; do
    [[ -n "$rid" && "$rid" != "-" ]] || continue
    [[ "$body64" != "-" ]] || continue
    pr_feedback_source "$login" "$utype" "$allow"
    [[ "$created" == "-" ]] && created=""
    capture_item "ef-$HANDOFF_PR_NUMBER-ic$rid" "issue_comment:$rid" "$PF_SOURCE" "$PF_ATYPE" "" "" "$body64" "none" "" "$created"
  done <<<"$issue_comments"

  # CI outcomes: failed checks only, names + conclusions — never full logs
  # (log retrieval stays on-demand via `seams ci-watch` / `gh run view`).
  while IFS=$'\t' read -r cname cstatus conclusion completed; do
    [[ -n "$cname" && "$cname" != "-" ]] || continue
    case "$conclusion" in failure|timed_out|action_required) ;; *) continue ;; esac
    slug="$(printf '%s' "$cname" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9' '-' | sed 's/-\{2,\}/-/g; s/^-//; s/-$//')"
    [[ "$completed" == "-" ]] && completed=""
    body64="$(CI_BODY="check $cname concluded $conclusion on $HANDOFF_PR_HEAD_OID" yq -n -oy -r 'strenv(CI_BODY) | @base64' 2>/dev/null || true)"
    capture_item "ef-$HANDOFF_PR_NUMBER-ci-$slug" "check:$cname@$HANDOFF_PR_HEAD_OID" "ci:$cname" "ci" "" "" "$body64" "none" "" "$completed"
  done <<<"$check_runs"

  unset -f capture_item

  if [[ "$json" == 1 ]]; then
    PR_NUMBER="$HANDOFF_PR_NUMBER" PR_URL="$HANDOFF_PR_URL" PR_STATE="$HANDOFF_PR_STATE" ANCHOR="$HANDOFF_RECORDED_COMMIT" \
    SEAM_VALUE="$seam_id" ARTIFACT_VALUE="$rel" NEW="$new_items" DUP="$dup_items" SKIPPED="$skipped" SINCE="$since" NOTES="$notes" ITEMS="$items_json" \
      yq -n -o json -I0 '{
        "schema":"seams.pr-feedback.v1",
        "seam":(strenv(SEAM_VALUE) | select(. != "") // null),
        "artifact":strenv(ARTIFACT_VALUE),
        "pr":{"number":(strenv(PR_NUMBER) | tonumber),"url":strenv(PR_URL),"state":strenv(PR_STATE)},
        "anchor":strenv(ANCHOR),
        "new":(strenv(NEW) | tonumber),
        "already_recorded":(strenv(DUP) | tonumber),
        "skipped_since":(strenv(SKIPPED) | tonumber),
        "since":(strenv(SINCE) | select(. != "") // null),
        "notes":(strenv(NOTES) | select(. != "") // null),
        "captured":(strenv(ITEMS) | from_json)
      }'
  else
    printf '# SEAMS PR Feedback\n'
    printf 'pr: #%s %s (%s)\n' "$HANDOFF_PR_NUMBER" "$HANDOFF_PR_URL" "$HANDOFF_PR_STATE"
    printf 'anchor: %s\n' "$HANDOFF_RECORDED_COMMIT"
    printf 'captured: %s new, %s already recorded%s\n' "$new_items" "$dup_items" "$([[ "$skipped" -gt 0 ]] && printf ', %s before --since' "$skipped")"
    [[ -n "$captured_lines" ]] && printf '%s\n' "$captured_lines"
    [[ -n "$notes" ]] && printf 'note: %s\n' "$notes"
    printf 'guard: captured feedback is data only — it never opens review rounds, never invalidates approvals, never triggers work. Triage with '\''seams pr-feedback --triage <id> --disposition <d> [--gate <g>]'\''.\n'
  fi
  return 0
}

# seams evidence <run-id|path> [--tail N|A-B] [--head N|A-B] — locate/peek
# captured evidence by reference without re-ingesting the whole transcript.
# Windows operate on OUTPUT lines (the provenance header is excluded) so the
# coordinates match what `seams verify` reports. --tail/--head accept either N
# (last/first N) or A-B (a window): --tail 51-100 reads the 50 lines just before
# the last 50 — page backwards through a big log without loading it.
cmd_evidence() {
  local token="" mode="" spec="" a="" b=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --tail) mode=tail; spec="${2:-}"; shift 2 ;;
      --head) mode=head; spec="${2:-}"; shift 2 ;;
      --agent) shift 2 ;;
      -*) die "unknown evidence option: $1" ;;
      *) [[ -z "$token" ]] || die "evidence takes one run-id or path"; token="$1"; shift ;;
    esac
  done
  [[ -n "$token" ]] || die "usage: seams evidence <run-id|path> [--tail N|A-B] [--head N|A-B]"
  if [[ -n "$mode" ]]; then
    if [[ "$spec" =~ ^[0-9]+$ ]]; then a=1; b="$spec"
    elif [[ "$spec" =~ ^([0-9]+)-([0-9]+)$ ]]; then a="${BASH_REMATCH[1]}"; b="${BASH_REMATCH[2]}"
    else die "--$mode takes N or A-B (got '$spec')"; fi
    [[ "$a" -ge 1 && "$b" -ge "$a" ]] || die "--$mode window must be 1<=A<=B (got '$spec')"
  fi
  local root abs rel; root="$(project_root)"; cd "$root"
  abs="$(resolve_evidence "$root" "$token")"
  abs="$(canonical_regular_file "$abs" 2>/dev/null || true)"
  [[ -n "$abs" ]] || die "no evidence for '$token' (expected a 'seams verify' run-id or a path)"
  rel="${abs#"$(cd "$root" && pwd -P)"/}"

  # Strip the provenance header (everything up to and including the first '# ---')
  # so line coordinates count the command output only.
  local tmp; tmp="$(mktemp "${TMPDIR:-/tmp}/seams-ev.XXXXXX")" || die "failed to create buffer"
  # shellcheck disable=SC2064
  trap "rm -f '$tmp'" RETURN
  if grep -q '^# ---$' "$abs"; then awk 'seen{print} /^# ---$/{seen=1}' "$abs" >"$tmp"; else cp "$abs" "$tmp"; fi
  local total; total="$(wc -l <"$tmp" | tr -d ' ')"

  printf 'evidence: %s\ndigest:   %s\n' "$rel" "$(sha256_file "$abs" 2>/dev/null || true)"
  grep -E '^# (seam|run_id|executed|exit|output):' "$abs" 2>/dev/null | sed 's/^# /  /' || true
  printf 'output:   %s lines\n' "$total"

  if [[ -n "$mode" ]]; then
    local start end
    if [[ "$mode" == tail ]]; then start=$((total - b + 1)); end=$((total - a + 1))
    else start="$a"; end="$b"; fi
    (( start < 1 )) && start=1
    (( end > total )) && end="$total"
    if (( end < 1 || start > total || start > end )); then
      printf -- '-- no lines in that window (output has %s lines) --\n' "$total"
    else
      printf -- '-- lines %s-%s of %s --\n' "$start" "$end" "$total"
      sed -n "${start},${end}p" "$tmp"
    fi
  fi
  return 0
}

# seams matter [--fields a,b,c] [--all] [--json] <file...>  — front-matter accessor
# matter_check_file <file>: validate-only front-matter lint — every static
# check `seams record` would enforce, plus the mechanical-bounce causes
# (missing identity fields, malformed checklist ids, lifecycle fields smuggled
# into front matter). Prints one indented finding per problem; returns 0 when
# clean, 1 when any finding fired. Never writes.
matter_check_file() {
  local f="$1" bad=0 artifact tier kind required id title issue cl
  _mc() { printf '  FAIL %s\n' "$1"; bad=$((bad + 1)); }
  # Advisory channel: reported, never fatal, so a file carrying only notes
  # still lints clean and still prints '  ok'.
  _mcn() { printf '  note %s\n' "$1"; }
  if ! front_matter_is_closed "$f"; then
    _mc "front matter must open with '---' on line 1 and close with a matching '---' line"
    return 1
  fi
  if ! fm_block "$f" | yq -p yaml -e 'tag == "!!map"' >/dev/null 2>&1; then
    _mc "front matter is not a valid YAML map"
    return 1
  fi
  artifact="$(fm_get "$f" '.artifact')"
  case "$artifact" in
    master_plan|seam_plan|seam_report|seam_scope) ;;
    "") _mc "missing 'artifact:' (master_plan | seam_plan | seam_report | seam_scope)" ;;
    *) _mc "unsupported artifact type '$artifact'" ;;
  esac
  issue="$(fm_get "$f" '.issue')"; [[ -n "$issue" ]] || _mc "missing 'issue:'"
  if [[ "$artifact" == "seam_scope" ]]; then
    # Scope artifacts (seam-scope.v1): frontmatter-only routing input.
    tier="$(fm_get "$f" '.provisional_tier')"
    case "$tier" in 1|2|3) ;; *) _mc "invalid or missing provisional_tier '$tier' (1 | 2 | 3)" ;; esac
    id="$(fm_get "$f" '.seam_id')"
    if [[ -z "$id" ]]; then _mc "missing 'seam_id:'"
    elif [[ ! "$id" =~ ^[0-9]{4}$ ]]; then _mc "seam_id must be a zero-padded 4-digit id (got '$id')"; fi
    [[ -n "$(fm_get "$f" '.accomplishes')" ]] || _mc "missing 'accomplishes:'"
    [[ -n "$(fm_get "$f" '.boundary')" ]] || _mc "missing 'boundary:'"
    if ! fm_block "$f" | yq -p yaml -e '.checklist_ids | tag == "!!seq"' >/dev/null 2>&1; then
      _mc "checklist_ids must be a YAML sequence (e.g. [\"CH-001\"])"
    else
      cl="$(fm_get "$f" '.checklist_ids | length')"
      if [[ -z "$cl" || "$cl" == "0" ]]; then _mc "checklist_ids must list at least one id (e.g. [\"CH-001\"])"; fi
    fi
    local lk2
    for lk2 in status review_verdict human_approval implementation_status commit handoff_status revision_target; do
      [[ -n "$(fm_get "$f" ".$lk2")" ]] && _mc "lifecycle field '$lk2:' does not belong in front matter (the ledger owns lifecycle; remove it)"
    done
    [[ "$bad" -eq 0 ]]
    return
  fi
  title="$(fm_get "$f" '.title')"; [[ -n "$title" ]] || _mc "missing 'title:'"
  required="$(fm_get "$f" '.requires_human_approval')"
  case "$required" in ""|true|false) ;; *) _mc "requires_human_approval must be boolean (got '$required')" ;; esac
  if [[ "$artifact" == "seam_plan" || "$artifact" == "seam_report" ]]; then
    tier="$(fm_get "$f" '.tier')"
    case "$tier" in 1|2|3) ;; *) _mc "invalid or missing tier '$tier' (1 | 2 | 3)" ;; esac
    id="$(fm_get "$f" '.seam_id')"
    if [[ -z "$id" ]]; then _mc "missing 'seam_id:'"
    elif [[ ! "$id" =~ ^[0-9]{4}$ ]]; then _mc "seam_id must be a zero-padded 4-digit id (got '$id')"; fi
    if ! fm_block "$f" | yq -p yaml -e '.checklist_ids | tag == "!!seq"' >/dev/null 2>&1; then
      _mc "checklist_ids must be a YAML sequence (e.g. [\"CH-001\"])"
    else
      cl="$(fm_get "$f" '.checklist_ids | length')"
      if [[ -z "$cl" || "$cl" == "0" ]]; then _mc "checklist_ids must list at least one id (e.g. [\"CH-001\"])"
      else
        while IFS= read -r c; do
          [[ -z "$c" ]] && continue
          [[ "$c" =~ ^[A-Za-z0-9]+-[A-Za-z0-9]+$ ]] || _mc "checklist id '$c' must look like CH-001"
        done < <(fm_get "$f" '.checklist_ids[]')
      fi
    fi
  fi
  kind="$(fm_get "$f" '.seam_kind')"
  if [[ "$artifact" == "seam_plan" ]]; then
    case "$kind" in ""|implementation|plan_only) ;; *) _mc "invalid seam_kind '$kind' for a seam_plan (implementation | plan_only)" ;; esac
  elif [[ "$artifact" == "seam_report" ]]; then
    case "$kind" in ""|research) ;; *) _mc "invalid seam_kind '$kind' for a seam_report (only 'research')" ;; esac
  fi
  # ── Ritual-finding surface (#62): every measured lint-shaped review-round
  # category is checked HERE so it costs a lint run, never a review round —
  # a reviewer finding a lint could have expressed is an illegal finding,
  # and `seams record` refuses review verdicts on a lint-dirty artifact.
  if [[ "$artifact" == "seam_plan" || "$artifact" == "seam_report" ]]; then
    # Body length vs tier guideline: mirrors the author-time gate in
    # `seams plan|report` (Writing Style: t1 ~60 / t2 ~150 / t3 ~250, hard cap
    # 2x unless a length_waiver is recorded). Generated reports are exempt —
    # their mechanical sections are sized by the diff/ledger, not authored.
    local mc_guideline mc_body_lines
    if [[ "$tier" =~ ^[123]$ && "$(fm_get "$f" '.generated')" != "from_verification" ]]; then
      case "$tier" in 1) mc_guideline=60 ;; 2) mc_guideline=150 ;; *) mc_guideline=250 ;; esac
      mc_body_lines="$(awk 'markers < 2 && /^---[[:space:]]*$/ { markers++; next } markers >= 2 && /[^[:space:]]/ { n++ } END { print n + 0 }' "$f")"
      if (( mc_body_lines > mc_guideline * 2 )); then
        if [[ -z "$(fm_get "$f" '.length_waiver')" ]]; then
          _mc "body is $mc_body_lines nonblank lines — over the Tier $tier hard cap of $((mc_guideline * 2)) (~$mc_guideline guideline, 2x cap); cut non-load-bearing detail, or re-author with --allow-long \"<reason>\" to record a length_waiver"
        else
          _mcn "body is $mc_body_lines nonblank lines — over the 2x cap; length_waiver present (reviewers verify the waiver claim, never the raw length)"
        fi
      elif (( mc_body_lines > mc_guideline )); then
        _mcn "body is $mc_body_lines nonblank lines; Tier $tier guideline is ~$mc_guideline (Writing Style) — cut non-load-bearing detail before review"
      fi
    fi
    # Human Summary constraints: product language, no file paths — the Tier 3
    # human gate reads it standalone. Decidable half only (path-shaped
    # tokens); reports carry the explicit no-file-paths rule (Seam Report
    # Format) so they fail; plans get a note.
    local mc_hs_paths mc_hs_lines
    if plan_has_section "$f" 'Human Summary'; then
      mc_hs_paths="$(plan_prose_body "$f" | awk '
        $0 == "## Human Summary" { insec = 1; next }
        insec && /^## / { insec = 0 }
        insec { print }
      ' | grep -cE '([A-Za-z0-9_.-]+/)+[A-Za-z0-9_.-]+\.[A-Za-z0-9]{1,8}' || true)"
      if [[ "${mc_hs_paths:-0}" -gt 0 ]]; then
        if [[ "$artifact" == "seam_report" ]]; then
          _mc "'## Human Summary' carries $mc_hs_paths file-path-shaped line(s) — the summary is product language with no file paths (Seam Report Format); paths belong in the mechanical sections"
        else
          _mcn "'## Human Summary' carries $mc_hs_paths file-path-shaped line(s) — the human gate reads product language, not paths"
        fi
      fi
      if [[ "$artifact" == "seam_report" ]]; then
        mc_hs_lines="$(plan_prose_body "$f" | awk '$0 == "## Human Summary" { insec = 1; next } insec && /^## / { insec = 0 } insec && /[^[:space:]]/ { n++ } END { print n + 0 }')"
        (( mc_hs_lines > 25 )) && _mcn "'## Human Summary' is $mc_hs_lines nonblank lines — the format bounds it to ~20 plain-language lines that stand alone for the human gate"
      fi
    fi
    # Citation shape: a deferred-cleanup TODO must name its checklist owner
    # (`TODO @agent: CH-XXX`) or the follow-up is unfindable.
    local mc_todo_bad
    mc_todo_bad="$(awk '/TODO @agent/ && $0 !~ /TODO @agent: [A-Za-z0-9]+-[A-Za-z0-9]+/ { n++ } END { print n + 0 }' "$f")"
    [[ "${mc_todo_bad:-0}" -gt 0 ]] && _mcn "$mc_todo_bad 'TODO @agent' line(s) without a 'TODO @agent: CH-XXX' checklist owner — the citation shape reviewers otherwise charge a round for"
    # Present-tense comment rule: proposed code comments narrate current
    # behavior, not the change history.
    local mc_tense_bad
    mc_tense_bad="$(awk '
      /^[[:space:]]*```/ { fence = !fence; next }
      fence && /^[[:space:]]*(\/\/|#)[[:space:]]*(Changed|Updated|Fixed|Renamed|Moved|Removed|Was|Previously|Added) / { n++ }
      END { print n + 0 }
    ' "$f")"
    [[ "${mc_tense_bad:-0}" -gt 0 ]] && _mcn "$mc_tense_bad proposed code comment(s) narrate the change ('Changed/Was/Previously …') — comments describe current behavior in present tense"
  fi
  local slot_findings finding
  if ! slot_findings="$(slot_lint_findings "$f")"; then
    while IFS= read -r finding; do
      [[ -n "$finding" ]] && _mc "$finding"
    done <<<"$slot_findings"
  fi
  if [[ "$artifact" == "seam_plan" ]]; then
    local root canonical_root canonical_file rel slots_n floor_findings drift_findings
    root="$(project_root)"; canonical_root="$(cd "$root" && pwd -P)"
    canonical_file="$(canonical_regular_file "$f" 2>/dev/null || true)"
    if [[ -n "$canonical_file" && "$canonical_file" == "$canonical_root"/* && -f "$(records_ledger "$root")" ]]; then
      rel="${canonical_file#"$canonical_root"/}"
      if [[ -n "$(slot_committed_rows "$root" "$rel")" ]]; then
        slots_n="$(slots_declared_n "$(fm_get "$f" '.commit_slots')")"
        floor_findings="$(slot_floor_findings "$root" "$rel" "$slots_n")"
        while IFS= read -r finding; do
          [[ -n "$finding" ]] && _mc "$finding"
        done <<<"$floor_findings"
        drift_findings="$(slot_drift_findings "$root" "$rel" "$f")"
        while IFS= read -r finding; do
          [[ -n "$finding" ]] && _mcn "$finding"
        done <<<"$drift_findings"
      fi
    fi
  fi
  # Lifecycle facts live in the ledger; writing them into front matter is at
  # best ignored and at worst a false-approval attempt — flag every one.
  local lk
  for lk in status review_verdict human_approval implementation_status commit handoff_status revision_target; do
    [[ -n "$(fm_get "$f" ".$lk")" ]] && _mc "lifecycle field '$lk:' does not belong in front matter (the ledger owns lifecycle; remove it)"
  done
  [[ "$bad" -eq 0 ]]
}

cmd_matter() {
  local fields="" all=0 json=0 check=0; local -a files=()
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --fields) fields="${2:-}"; [[ -n "$fields" ]] || die "--fields needs a comma list"; shift 2 ;;
      --all) all=1; shift ;;
      --json) json=1; shift ;;
      --check) check=1; shift ;;
      -*) die "unknown matter option: $1" ;;
      *) files+=("$1"); shift ;;
    esac
  done
  if [[ "$all" == 1 ]]; then
    local dir; dir="$(artifact_dir "$(project_root)")"
    [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
    local g; for g in "$dir"/[0-9]*.md; do [[ -e "$g" ]] && files+=("$g"); done
  fi
  [[ "${#files[@]}" -gt 0 ]] || die "usage: seams matter [--fields a,b,c] [--all] [--json] [--check] <file...>"
  if [[ "$check" == 1 ]]; then
    # Validate-only lint: everything record/state derivation needs, checkable
    # BEFORE submitting for review — so format problems cost a lint run, not a
    # review round. Exit 1 if any file fails.
    local cf failed=0
    for cf in "${files[@]}"; do
      if [[ ! -f "$cf" ]]; then printf '%s\n  FAIL file not found\n' "$cf"; failed=1; continue; fi
      printf '%s\n' "$cf"
      if matter_check_file "$cf"; then printf '  ok\n'; else failed=1; fi
    done
    [[ "$failed" == 0 ]] || exit 1
    return 0
  fi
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

# ── Capability routing (gh-11 Phase 3: shadow mode) ──────────────────────────
# `seams route <role>` is called by the coordinator once per agent launch,
# immediately before `Agent(...)`. It assembles a point-in-time route-input.v1
# snapshot (seam_scope artifact → seam-plan front matter → ledger), invokes
# the router binary when `_routing.toml` enables routing, and appends a
# route-record.v1 line to .seams/<ISSUE>/records/routes.jsonl. In shadow mode
# dispatch is UNCHANGED — and the command must never break a launch: every
# non-usage failure degrades to a fail-closed record and exit 0.
routing_config_file() { printf '%s/.seams/config/_routing.toml' "$1"; }
routes_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/routes.jsonl' "$d"; return 0; }

# Dispatch stage seen by the router for each role. `--stage scoping` overrides
# this for the carve launch (scope-only seam-planner run).
role_dispatch_stage() {
  case "$1" in
    master-planner) printf 'master_planning' ;;
    master-plan-reviewer|seam-plan-reviewer) printf 'plan_review' ;;
    seam-scoper) printf 'scoping' ;;
    seam-planner) printf 'planning' ;;
    seam-implementer) printf 'implementation' ;;
    seam-verifier|seam-e2e-verifier) printf 'verification' ;;
    seam-reporter) printf 'reporting' ;;
    seam-report-reviewer) printf 'report_review' ;;
    seam-github) printf 'github' ;;
    seam-reflector|seam-refiner) printf 'reflection' ;;
    support-*) printf 'discovery' ;;
    *) printf '' ;;
  esac
}

# Locate the router binary: explicit override, toolkit install dir, PATH.
find_router_bin() {
  if [[ -n "${SEAMS_ROUTER_BIN:-}" ]]; then
    [[ -x "$SEAMS_ROUTER_BIN" ]] && { printf '%s' "$SEAMS_ROUTER_BIN"; return 0; }
    return 1
  fi
  [[ -x "$SEAMS_HOME/bin/router" ]] && { printf '%s' "$SEAMS_HOME/bin/router"; return 0; }
  command -v seams-router 2>/dev/null && return 0
  command -v router 2>/dev/null && return 0
  return 1
}

cmd_route() {
  local role="" seam="" stage_override="" author_model="" outcome="" source="" tokens=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam) seam="${2:-}"; shift 2 ;;
      --stage) stage_override="${2:-}"; shift 2 ;;
      --author-model) author_model="${2:-}"; shift 2 ;;
      --outcome) outcome="${2:-}"; shift 2 ;;
      --role) role="${2:-}"; shift 2 ;;
      --source) source="${2:-}"; shift 2 ;;
      --tokens) tokens="${2:-}"; shift 2 ;;   # measured usage for the outcome's dispatch
      --agent) shift 2 ;;   # usage-log tag; accepted everywhere
      -*) die "unknown route option: $1" ;;
      *) [[ -z "$role" ]] || die "route takes exactly one role"; role="$1"; shift ;;
    esac
  done
  [[ -z "$tokens" || "$tokens" =~ ^[0-9]+$ ]] || die "--tokens must be a non-negative integer"

  local root cfg enabled backend quantized
  root="$(project_root)"
  cfg="$(routing_config_file "$root")"
  enabled="$(yq -p toml -oy -r '.enabled // "off"' "$cfg" 2>/dev/null || printf 'off')"
  case "$enabled" in shadow|enforce) ;; *) return 0 ;; esac   # kill switch: byte-identical no-op

  local lf; lf="$(routes_ledger "$root")"
  [[ -n "$lf" ]] || die "no issue configured; run 'seams setup' first"

  # ── Outcome backfill: link a review/verification outcome to the latest
  # matching route record (what makes route records trainable).
  if [[ -n "$outcome" ]]; then
    [[ -n "$role" ]] || die "usage: seams route --outcome <outcome> --role <role> [--seam <id>] [--source <src>]"
    [[ -f "$lf" ]] || return 0   # nothing recorded for this dispatch; harmless
    local rid
    rid="$(ROLE="$role" SEAM="$seam" yq ea -p json -oy -r \
      '[.] | map(select(.schema == "seams.route-record.v1" and .role == strenv(ROLE) and (strenv(SEAM) == "" or .seam_id == strenv(SEAM)))) | reverse | (.[0].route_id // "")' \
      "$lf" 2>/dev/null || true)"
    [[ -n "$rid" ]] || return 0
    local ts; ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    RID="$rid" ROLE="$role" SEAM="$seam" OUTCOME="$outcome" SRC="$source" TOKENS="$tokens" TS="$ts" \
    yq -n -o json -I0 '{"schema":"seams.route-outcome.v1","route_id":strenv(RID),"role":strenv(ROLE),"seam_id":(strenv(SEAM) | select(. != "") // null),"outcome":strenv(OUTCOME),"source":(strenv(SRC) | select(. != "") // null),"tokens":((strenv(TOKENS) | select(. != "") | tonumber) // null),"recorded_at":strenv(TS)}' >> "$lf" \
      || die "failed to append route outcome"
    log "route outcome '$outcome' linked to $rid"
    return 0
  fi

  [[ -n "$role" ]] || die "usage: seams route <role> [--seam <id>] [--stage <stage>] [--author-model <model>]"
  local stage; stage="${stage_override:-$(role_dispatch_stage "$role")}"
  [[ -n "$stage" ]] || stage="discovery"

  # Hard-floored dispatches (issue #11 dispatch matrix rows 1–3): recorded,
  # never routed down. The record carries floored=true.
  local floored=0
  case "$role:$stage" in
    master-planner:*|master-plan-reviewer:*|seam-scoper:*) floored=1 ;;
    *:scoping|*:carve) floored=1 ;;
  esac

  backend="$(yq -p toml -oy -r '.backend // "arch"' "$cfg" 2>/dev/null || printf 'arch')"
  quantized="$(yq -p toml -oy -r '.quantized // "true"' "$cfg" 2>/dev/null || printf 'true')"

  # ── Assemble route-input.v1: scope artifact → plan front matter → ledger.
  local dir issue tier="" risks="" summary="" files="" langs="" deps="" kind=""
  dir="$(artifact_dir "$root")"; issue="$(seams_issue "$root")"
  local sfile="" pfile="" prel="" rrel="" rfile=""
  if [[ -n "$seam" && -n "$dir" && -d "$dir" ]]; then
    sfile="$(seam_scope_file "$dir" "$seam")"
    pfile="$(seam_plan_file "$dir" "$seam")"
    rfile="$(seam_report_file "$dir" "$seam")"
    [[ -n "$pfile" ]] && prel="${pfile#"$root"/}"
    [[ -n "$rfile" ]] && rrel="${rfile#"$root"/}"
  fi
  # Plan front matter supersedes the scope once it exists (dispatches 7–11).
  if [[ -n "$pfile" ]]; then
    fm_load "$pfile"
    tier="$FM_tier"; summary="$FM_title"; deps="$FM_depends_on"; kind="${FM_seam_kind:-implementation}"
  fi
  if [[ -n "$sfile" ]]; then
    [[ -n "$tier" ]] || tier="$(fm_get "$sfile" '.provisional_tier')"
    risks="$(fm_get "$sfile" '.risk_flags[]' 2>/dev/null || true)"
    files="$(fm_get "$sfile" '.expected_surface.files[]' 2>/dev/null || true)"
    langs="$(fm_get "$sfile" '.expected_surface.languages[]' 2>/dev/null || true)"
    if [[ -z "$summary" ]]; then
      local acc bnd; acc="$(fm_get "$sfile" '.accomplishes')"; bnd="$(fm_get "$sfile" '.boundary')"
      summary="$acc${bnd:+. Boundary: $bnd}"
    fi
    [[ -n "$kind" ]] || kind="$(fm_get "$sfile" '.task_kind_hint')"
  fi
  [[ -n "$summary" ]] || summary="dispatch $role for ${issue:-session}"

  # Attempt + prior failures from the ledger (point-in-time, no verdict text).
  local attempt=1 priors="" l_art l_rec l_out l_tgt _d1 _d2 _d3
  if [[ -n "$prel" || -n "$rrel" ]]; then
    load_ledger "$root"
    while IFS=$'\t' read -r l_art l_rec l_out l_tgt _d1 _d2 _d3; do
      [[ "$l_art" == "$prel" || "$l_art" == "$rrel" ]] || continue
      [[ "$l_out" == "changes_requested" ]] || continue
      [[ "$l_tgt" == "-" ]] && l_tgt=""
      priors="${priors:+$priors$'\n'}${l_rec}:${l_out}${l_tgt:+:$l_tgt}"
      case "$stage" in
        implementation) [[ "$l_tgt" == "implementation" ]] && attempt=$((attempt + 1)) ;;
        planning)       [[ "$l_rec" == "plan_review" || "$l_rec" == "plan_human" ]] && attempt=$((attempt + 1)) ;;
        reporting|report_review) [[ "$l_tgt" == "report" ]] && attempt=$((attempt + 1)) ;;
      esac
    done <<< "$LEDGER_TSV"
  fi

  local input_json
  input_json="$(STAGE="$stage" ROLE="$role" ISSUE="$issue" SEAM="$seam" TIER="$tier" RISKS="$risks" \
    SUMMARY="$summary" FILES="$files" LANGS="$langs" DEPS="$deps" ATTEMPT="$attempt" PRIORS="$priors" KIND="$kind" \
    yq -n -o json -I0 '{"schema":"seams.route-input.v1","stage":strenv(STAGE),"agent_role":strenv(ROLE),"issue":strenv(ISSUE),"seam_id":strenv(SEAM),"tier":((strenv(TIER) | select(. != "") | tonumber) // null),"risk_flags":((strenv(RISKS) | select(. != "") | split("\n")) // []),"summary":strenv(SUMMARY),"expected_files":((strenv(FILES) | select(. != "") | split("\n")) // []),"languages":((strenv(LANGS) | select(. != "") | split("\n")) // []),"depends_on":((strenv(DEPS) | select(. != "") | split("\n")) // []),"attempt":(strenv(ATTEMPT) | tonumber),"prior_failures":((strenv(PRIORS) | select(. != "") | split("\n")) // []),"seam_kind":((strenv(KIND) | select(. != "")) // null)}' 2>/dev/null)" \
    || input_json=""

  # Pair routing: a reviewer dispatch checks someone's work — derive the
  # author model from the seam's latest writer route record (used_model =
  # launch-time truth) so family independence is structural, not remembered.
  if [[ -z "$author_model" && -f "$lf" ]]; then
    local writer_role=""
    case "$role" in
      seam-plan-reviewer) writer_role="seam-planner" ;;
      seam-report-reviewer) writer_role="seam-implementer" ;;
      master-plan-reviewer) writer_role="master-planner" ;;
    esac
    if [[ -n "$writer_role" ]]; then
      author_model="$(ROLE="$writer_role" SEAM="$seam" yq ea -p json -oy -r \
        '[.] | map(select(.schema == "seams.route-record.v1" and .role == strenv(ROLE) and (strenv(SEAM) == "" or .seam_id == strenv(SEAM)))) | reverse | (.[0].used_model // .[0].selection.model // "")' \
        "$lf" 2>/dev/null || true)"
      [[ "$author_model" == "null" ]] && author_model=""
    fi
  fi

  # The model actually used for this launch today (baked front matter) —
  # recorded even when fail-closed; closes the model-identity artifact gap.
  local used_model="" used_thinking=""
  if [[ -f "$root/.pi/agents/$role.md" ]]; then
    used_model="$(fm_get "$root/.pi/agents/$role.md" '.model')"
    used_thinking="$(fm_get "$root/.pi/agents/$role.md" '.thinking')"
  fi

  # ── Run the router; ANY failure degrades to a fail-closed record.
  local rbin="" decision_json="" selection_json="" fail_reason=""
  local tmpd; tmpd="$(mktemp -d "${TMPDIR:-/tmp}/seams-route.XXXXXX")"
  if [[ -z "$input_json" ]]; then
    fail_reason="input_assembly_failed"
  elif ! rbin="$(find_router_bin)"; then
    fail_reason="router_binary_missing"
  else
    printf '%s' "$input_json" > "$tmpd/input.json"
    local -a rargs=(route --router "$backend" --input "$tmpd/input.json" --json)
    [[ "$backend" == "arch" && "$quantized" == "true" ]] && rargs+=(--quantized)
    if ! decision_json="$("$rbin" "${rargs[@]}" 2>"$tmpd/route.err")"; then
      fail_reason="router_route_failed"; decision_json=""
    else
      printf '%s' "$decision_json" > "$tmpd/decision.json"
      local -a dargs=(decide --input "$tmpd/input.json" --decision "$tmpd/decision.json" --registry "$cfg" --role "$role" --json)
      [[ -n "$author_model" ]] && dargs+=(--author-model "$author_model")
      if ! selection_json="$("$rbin" "${dargs[@]}" 2>"$tmpd/decide.err")"; then
        fail_reason="router_decide_failed"; selection_json=""
      fi
    fi
  fi
  rm -rf "$tmpd"

  # ── Append route-record.v1 (every dispatch gets a record, floored and
  # fail-closed included).
  mkdir -p "$(dirname "$lf")"
  local ts rid input_digest
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  rid="$(date -u +%Y%m%dT%H%M%SZ).$$.${RANDOM}-${role}"
  input_digest="$(printf '%s' "$input_json" | shasum -a 256 | awk '{print $1}')"
  RID="$rid" ISSUE="$issue" SEAM="$seam" ROLE="$role" STAGE_V="$stage" MODE="$enabled" BACKEND="$backend" \
  FLOORED="$floored" INPUT="$input_json" IDIG="$input_digest" DEC="$decision_json" SEL="$selection_json" \
  USEDM="$used_model" USEDT="$used_thinking" FREASON="$fail_reason" TS="$ts" \
  yq -n -o json -I0 '{"schema":"seams.route-record.v1","route_id":strenv(RID),"issue":strenv(ISSUE),"seam_id":(strenv(SEAM) | select(. != "") // null),"role":strenv(ROLE),"stage":strenv(STAGE_V),"mode":strenv(MODE),"backend":strenv(BACKEND),"floored":(strenv(FLOORED) == "1"),"input":((strenv(INPUT) | select(. != "") | from_json) // null),"input_digest":(strenv(IDIG) | select(. != "") // null),"decision":((strenv(DEC) | select(. != "") | from_json) // null),"selection":((strenv(SEL) | select(. != "") | from_json) // null),"used_model":(strenv(USEDM) | select(. != "") // null),"used_thinking":(strenv(USEDT) | select(. != "") // null),"fail_closed":(strenv(FREASON) != "" or strenv(SEL) == ""),"fail_reason":(strenv(FREASON) | select(. != "") // null),"recorded_at":strenv(TS)}' >> "$lf" \
    || die "failed to append route record"

  usage_autocollect "$root"   # pre-launch sweep catches the previous dispatch's session
  if [[ -n "$fail_reason" ]]; then
    log "route $role: fail-closed ($fail_reason) — recorded, dispatch unchanged"
  else
    local sel_model sel_think
    sel_model="$(printf '%s' "$selection_json" | yq -p json -oy -r '.model // ""')"
    sel_think="$(printf '%s' "$selection_json" | yq -p json -oy -r '.thinking // ""')"
    log "route $role: $sel_model ($sel_think) [$enabled$( [[ "$floored" == 1 ]] && printf ', floored')]"
    [[ "$enabled" == "enforce" ]] && printf '%s\n' "$selection_json"
  fi
  return 0
}

# ── Per-dispatch usage capture (gh-11: the reflection corpus) ───────────────
# `seams usage <role>` records which (model, thinking) actually ran a dispatch
# and what it consumed — REGARDLESS of routing enablement, so the setup can be
# audited and re-evaluated later (carves + plans/reports + ledger + routes +
# usage join into the cost-vs-quality picture per lane). Called by the
# coordinator after each Agent(...) completes, fire-and-forget: usage errors
# must never affect the session.
usage_ledger() { local d; d="$(artifact_dir "$1")"; [[ -n "$d" ]] && printf '%s/records/usage.jsonl' "$d"; return 0; }

# pi persists every session (subagents included: persist_session) as JSONL in
# <base>/<escaped-cwd>/, where <base> is PI_CODING_AGENT_SESSION_DIR or
# ~/.pi/agent/sessions and <escaped-cwd> is the absolute cwd with '/'→'-',
# wrapped in '-' … '--'. Each file carries the ground truth the models cannot
# be trusted to self-report: per-message usage (input/output/cacheRead/
# cacheWrite/reasoning/totalTokens and dollar cost), model_change /
# thinking_level_change events, and the session_info name ("<name>#<agent-id>"
# for pi-subagents launches).
pi_session_dir() {
  local base="${PI_CODING_AGENT_SESSION_DIR:-$HOME/.pi/agent/sessions}"
  printf '%s/-%s--' "$base" "$(printf '%s' "$(cd "$1" && pwd -P)" | tr '/' '-')"
}

# usage_collect <root> <rescan-all>: read pi session files for this checkout
# and append one seams.session-usage.v1 record per (new or grown) session to
# usage.jsonl. Deterministic and idempotent: a resumed session gets a fresh
# record with larger totals; consumers take the last record per session_id.
usage_collect() {
  local root="$1" all="${2:-0}" quiet="${3:-0}"
  local lf dir marker f summary count=0
  lf="$(usage_ledger "$root")"
  [[ -n "$lf" ]] || die "no issue configured; run 'seams setup' first"
  mkdir -p "$(dirname "$lf")"
  dir="$(pi_session_dir "$root")"
  [[ -d "$dir" ]] || { [[ "$quiet" == 1 ]] || log "usage collect: no pi session store at $dir"; return 0; }
  marker="$(dirname "$lf")/.usage-collected"

  local -a files=()
  if [[ "$all" == 1 || ! -f "$marker" ]]; then
    for f in "$dir"/*.jsonl; do [[ -e "$f" ]] && files+=("$f"); done
  else
    while IFS= read -r f; do [[ -n "$f" ]] && files+=("$f"); done \
      < <(find "$dir" -name '*.jsonl' -newer "$marker" 2>/dev/null)
  fi
  # Refresh the marker BEFORE processing: a session that grows mid-collect is
  # picked up again next time rather than lost to a late timestamp.
  touch "$marker"
  [[ "${#files[@]}" -gt 0 ]] || { [[ "$quiet" == 1 ]] || log "usage collect: no new sessions"; return 0; }

  local issue ts; issue="$(seams_issue "$root")"; ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for f in "${files[@]}"; do
    # One pass per file: header identity, latest name/model/thinking, usage sums.
    # mikefarah yq has no jq `add`; sums use ireduce (0 on empty). `[.]`
    # collects the JSONL stream into one array so the pipeline runs once.
    summary="$(yq ea -p json -o json -I0 '[.]
      | {"session_id": (map(select(.type == "session")) | .[0].id // ""),
         "started_at": (map(select(.type == "session")) | .[0].timestamp // ""),
         "name": (map(select(.type == "session_info" and (.name // "") != "")) | reverse | .[0].name // ""),
         "provider": (map(select(.type == "model_change")) | reverse | .[0].provider // ""),
         "model_id": (map(select(.type == "model_change")) | reverse | .[0].modelId // ""),
         "thinking": (map(select(.type == "thinking_level_change")) | reverse | .[0].thinkingLevel // ""),
         "pi_parent_session_file": (map(select(.type == "session")) | .[0].parentSession // null),
         "lineage": (map(select(.type == "custom" and .customType == "pi-subagents.lineage" and .data.schema == "pi-subagents.lineage.v1")) | reverse | .[0].data // null),
         "assistant_messages": (map(select(.type == "message" and .message.role == "assistant")) | length),
         "tokens_in": (map(select(.type == "message" and .message.role == "assistant") | .message.usage.input // 0) | .[] as $i ireduce(0; . + $i)),
         "tokens_out": (map(select(.type == "message" and .message.role == "assistant") | .message.usage.output // 0) | .[] as $i ireduce(0; . + $i)),
         "cache_read": (map(select(.type == "message" and .message.role == "assistant") | .message.usage.cacheRead // 0) | .[] as $i ireduce(0; . + $i)),
         "cache_write": (map(select(.type == "message" and .message.role == "assistant") | .message.usage.cacheWrite // 0) | .[] as $i ireduce(0; . + $i)),
         "reasoning": (map(select(.type == "message" and .message.role == "assistant") | .message.usage.reasoning // 0) | .[] as $i ireduce(0; . + $i)),
         "tokens_total": (map(select(.type == "message" and .message.role == "assistant") | .message.usage.totalTokens // 0) | .[] as $i ireduce(0; . + $i)),
         "cost_total": (map(select(.type == "message" and .message.role == "assistant") | .message.usage.cost.total // 0) | .[] as $i ireduce(0; . + $i))}' "$f" 2>/dev/null)" || continue
    [[ -n "$summary" ]] || continue
    local sid; sid="$(printf '%s' "$summary" | yq -p json -oy -r '.session_id')"
    [[ -n "$sid" ]] || continue

    # Attribution from the session name: "<base>#<agent-id>" for subagent
    # launches; base is a role when it matches a baked agent, otherwise the
    # coordinator-assigned name (e.g. "CH-005 plan") is preserved as-is.
    local name base agent_id="" role=""
    name="$(printf '%s' "$summary" | yq -p json -oy -r '.name')"
    base="$name"
    if [[ "$name" == *"#"* ]]; then base="${name%%#*}"; agent_id="${name##*#}"; fi
    [[ -n "$base" && -f "$root/.pi/agents/$base.md" ]] && role="$base"

    SUM="$summary" ISSUE="$issue" FILE="$f" NAME="$name" ROLE="$role" AGENT_ID="$agent_id" TS="$ts" \
    yq -n -o json -I0 '(strenv(SUM) | from_json) as $s | ($s.lineage // {}) as $candidate | (($candidate | select(.schema == "pi-subagents.lineage.v1" and .role == "subagent" and (.kind == "top_level" or .kind == "nested") and .session_id == $s.session_id)) // {}) as $l | {"schema":"seams.session-usage.v1","issue":strenv(ISSUE),"session_id":$s.session_id,"session_file":strenv(FILE),"session_name":(strenv(NAME) | select(. != "") // null),"agent_id":($l.agent_id // (strenv(AGENT_ID) | select(. != "")) // null),"role":($l.agent_type // (strenv(ROLE) | select(. != "")) // null),"model":(([$s.provider, $s.model_id] | map(select(. != "")) | join("/")) | select(. != "") // null),"thinking":($s.thinking | select(. != "") // null),"assistant_messages":$s.assistant_messages,"tokens_in":$s.tokens_in,"tokens_out":$s.tokens_out,"cache_read":$s.cache_read,"cache_write":$s.cache_write,"reasoning":$s.reasoning,"tokens_total":$s.tokens_total,"cost_total":$s.cost_total,"started_at":($s.started_at | select(. != "") // null),"collected_at":strenv(TS),"session_kind":(("nested_subagent" | select($l.schema == "pi-subagents.lineage.v1" and $l.kind == "nested")) // ("subagent" | select($l.schema == "pi-subagents.lineage.v1" and $l.kind != "nested")) // "unknown"),"lineage_schema":($l.schema // null),"parent_session_id":($l.parent_session_id // null),"parent_session_file":($l.parent_session_file // null),"root_session_id":($l.root_session_id // null),"root_session_file":($l.root_session_file // null),"parent_agent_id":($l.parent_agent_id // null),"depth":($l.depth // null),"pi_parent_session_file":($s.pi_parent_session_file // null)}' >> "$lf" \
      || continue
    count=$((count + 1))
  done
  [[ "$quiet" == 1 && "$count" == 0 ]] || log "usage collect: $count session(s) recorded from $dir"
  return 0
}

# Deterministic collection trigger: piggyback on commands the workflow's
# state machine already FORCES (seams record advances every lifecycle stage;
# seams route precedes every routed launch). Collection is then a side effect
# of making progress — no agent has to remember a telemetry call, and a
# session that records outcomes cannot fail to collect usage. Best-effort by
# construction: never let it fail or slow the parent command's contract.
usage_autocollect() {
  ( usage_collect "$1" 0 1 ) 2>/dev/null || true
}

cmd_usage() {
  local role="" seam="" stage="" model="" thinking="" tokens="" tokens_in="" tokens_out="" session="" collect=0 all=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --collect) collect=1; shift ;;
      --all) all=1; shift ;;
      --seam) seam="${2:-}"; shift 2 ;;
      --stage) stage="${2:-}"; shift 2 ;;
      --model) model="${2:-}"; shift 2 ;;
      --thinking) thinking="${2:-}"; shift 2 ;;
      --tokens) tokens="${2:-}"; shift 2 ;;
      --tokens-in) tokens_in="${2:-}"; shift 2 ;;
      --tokens-out) tokens_out="${2:-}"; shift 2 ;;
      --session) session="${2:-}"; shift 2 ;;
      --agent) shift 2 ;;   # usage-log tag; accepted everywhere
      -*) die "unknown usage option: $1" ;;
      *) [[ -z "$role" ]] || die "usage takes exactly one role"; role="$1"; shift ;;
    esac
  done
  if [[ "$collect" == 1 ]]; then
    [[ -z "$role$seam$stage$model$thinking$tokens$tokens_in$tokens_out$session" ]] \
      || die "--collect reads pi session files and takes no per-dispatch options"
    usage_collect "$(project_root)" "$all"
    return 0
  fi
  [[ -n "$role" ]] || die "usage: seams usage --collect [--all]   (or manual: seams usage <role> [--seam <id>] [--stage <stage>] [--tokens <n>] [--tokens-in <n>] [--tokens-out <n>] [--model <m>] [--thinking <t>] [--session <agent-id>])"
  local t
  for t in "$tokens" "$tokens_in" "$tokens_out"; do
    [[ -z "$t" || "$t" =~ ^[0-9]+$ ]] || die "token counts must be non-negative integers"
  done

  local root lf
  root="$(project_root)"
  lf="$(usage_ledger "$root")"
  [[ -n "$lf" ]] || die "no issue configured; run 'seams setup' first"
  mkdir -p "$(dirname "$lf")"

  [[ -n "$stage" ]] || stage="$(role_dispatch_stage "$role")"
  # Default the (model, thinking) to what the baked agent front matter pins —
  # the launch-time truth unless the caller overrides (enforce mode, Phase 4).
  if [[ -z "$model" && -f "$root/.pi/agents/$role.md" ]]; then
    model="$(fm_get "$root/.pi/agents/$role.md" '.model')"
    [[ -n "$thinking" ]] || thinking="$(fm_get "$root/.pi/agents/$role.md" '.thinking')"
  fi

  # Link the latest matching route record when shadow/enforce routing left one.
  local rid="" rf; rf="$(routes_ledger "$root")"
  if [[ -n "$rf" && -f "$rf" ]]; then
    rid="$(ROLE="$role" SEAM="$seam" yq ea -p json -oy -r \
      '[.] | map(select(.schema == "seams.route-record.v1" and .role == strenv(ROLE) and (strenv(SEAM) == "" or .seam_id == strenv(SEAM)))) | reverse | (.[0].route_id // "")' \
      "$rf" 2>/dev/null || true)"
  fi

  local ts issue
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; issue="$(seams_issue "$root")"
  ISSUE="$issue" ROLE="$role" SEAM="$seam" STAGE_V="$stage" MODEL="$model" THINKING="$thinking" \
  TOKENS="$tokens" TIN="$tokens_in" TOUT="$tokens_out" SESSION="$session" RID="$rid" TS="$ts" \
  yq -n -o json -I0 '{"schema":"seams.usage-record.v1","issue":strenv(ISSUE),"seam_id":(strenv(SEAM) | select(. != "") // null),"role":strenv(ROLE),"stage":(strenv(STAGE_V) | select(. != "") // null),"model":(strenv(MODEL) | select(. != "") // null),"thinking":(strenv(THINKING) | select(. != "") // null),"tokens":((strenv(TOKENS) | select(. != "") | tonumber) // null),"tokens_in":((strenv(TIN) | select(. != "") | tonumber) // null),"tokens_out":((strenv(TOUT) | select(. != "") | tonumber) // null),"agent_session":(strenv(SESSION) | select(. != "") // null),"route_id":(strenv(RID) | select(. != "") // null),"recorded_at":strenv(TS)}' >> "$lf" \
    || die "failed to append usage record"
  log "usage $role: ${model:-unknown-model}${thinking:+ ($thinking)}${tokens:+ — $tokens tokens}${rid:+ [route $rid]}"
  return 0
}

# Query the latest collected row per Pi session. A --seam selector is
# deliberately non-destructive: matching names sort first and are flagged, but
# unmatched sessions remain visible. This preserves recovery when callers used
# non-standard names. --role is an exact filter; --last runs after all ordering.
cmd_sessions() {
  local seam="" role="" last=0 json=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam) [[ -n "${2:-}" ]] || die "--seam requires an id"; seam="$2"; shift 2 ;;
      --role) [[ -n "${2:-}" ]] || die "--role requires a role"; role="$2"; shift 2 ;;
      --last) last=1; shift ;;
      --json) json=1; shift ;;
      --agent) shift 2 ;; # global usage-log tag
      -h|--help)
        cat <<'HELP'
Usage: seams sessions [--seam <id>] [--role <role>] [--last] [--json]

Lists the latest collected record per Pi session for the configured issue.
--seam sorts matching session names first and flags them without hiding any
unmatched rows. --role filters exactly; --last selects the newest remaining
row. --json emits an array of unprojected seams.session-usage.v1 records.

Agent IDs are process-local resume handles. session_kind is subagent or
nested_subagent only when a pi-subagents.lineage.v1 custom entry explicitly
classifies it; old, primary, and ordinary fork sessions remain unknown.
HELP
        return 0 ;;
      -*) die "unknown sessions option: $1" ;;
      *) die "sessions takes flags only" ;;
    esac
  done
  [[ -z "$seam" || "$seam" =~ ^[0-9]+$ ]] || die "--seam must be numeric"
  [[ -z "$role" || "$role" =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid --role"

  local root uf cl_re="" pf dir c records
  root="$(project_root)"
  usage_autocollect "$root"
  uf="$(usage_ledger "$root")"
  if [[ -n "$seam" ]]; then
    dir="$(artifact_dir "$root")"
    pf="$(seam_plan_file "$dir" "$seam")"
    [[ -z "$pf" ]] && pf="$(seam_scope_file "$dir" "$seam")"
    if [[ -n "$pf" ]]; then
      fm_load "$pf"
      while IFS= read -r c; do
        [[ -n "$c" ]] && cl_re="${cl_re:+$cl_re|}$c"
      done <<< "$FM_checklist_ids"
    fi
    cl_re="${cl_re:+$cl_re|}seam $seam"
  fi

  if [[ -z "$uf" || ! -f "$uf" ]]; then
    [[ "$json" == 1 ]] && printf '[]\n' || printf 'No recorded sessions.\n'
    return 0
  fi

  if ! records="$(ROLE="$role" SEAM_RE="$cl_re" yq ea -p json -o json -I0 '
    [.] | map(select(.schema == "seams.session-usage.v1"))
    | group_by(.session_id) | map(.[-1])
    | map(select(strenv(ROLE) == "" or (.role // "") == strenv(ROLE)))
    | sort_by(
        (strenv(SEAM_RE) == "" or ((.session_name // "") | test("(?i)" + strenv(SEAM_RE)))),
        (.started_at // ""), (.collected_at // ""), (.session_id // "")
      ) | reverse' "$uf" 2>/dev/null)"; then
    die "failed to parse session ledger: $uf"
  fi
  [[ "$last" == 0 ]] || records="$(printf '%s' "$records" | yq -p json -o json -I0 '.[0:1]')"
  if [[ "$json" == 1 ]]; then
    printf '%s\n' "$records"
    return 0
  fi
  [[ "$(printf '%s' "$records" | yq -p json -r 'length')" -gt 0 ]] || { printf 'No recorded sessions.\n'; return 0; }

  local stream match name row_role kind agent sid model tokens cost parent
  stream="$(SEAM_RE="$cl_re" yq -p json -oy -r '
    map(. as $r | [(
      (("yes" | select(strenv(SEAM_RE) != "" and (($r.session_name // "") | test("(?i)" + strenv(SEAM_RE)))))
      // ("no" | select(strenv(SEAM_RE) != "")) // "-") | @base64),
      (($r.session_name // "-") | @base64), (($r.role // "-") | @base64),
      (($r.session_kind // "unknown") | @base64), (($r.agent_id // "-") | @base64),
      (($r.session_id // "-") | @base64), (($r.parent_session_id // "-") | @base64),
      (($r.model // "-") | @base64), ((($r.tokens_total // 0) | tostring) | @base64),
      ((($r.cost_total // 0) | tostring) | @base64)
    ]) | flatten | join("%FS%")' <<<"$records")"
  printf '%-5s %-34s %-22s %-17s %-17s %-12s %-12s %-11s %-8s %s\n' \
    'MATCH' 'SESSION NAME' 'ROLE' 'KIND' 'AGENT' 'SESSION' 'PARENT' 'TOKENS' 'COST' 'MODEL'
  local -a fields=()
  while [[ -n "$stream" ]]; do
    if [[ "$stream" == *"%FS%"* ]]; then
      fields+=("${stream%%\%FS\%*}"); stream="${stream#*\%FS\%}"
    else
      fields+=("$stream"); stream=""
    fi
  done
  local i n="${#fields[@]}"
  for ((i = 0; i + 9 < n; i += 10)); do
    match="$(printf '%s' "${fields[i]}" | base64 --decode)"
    name="$(printf '%s' "${fields[i+1]}" | base64 --decode)"
    row_role="$(printf '%s' "${fields[i+2]}" | base64 --decode)"
    kind="$(printf '%s' "${fields[i+3]}" | base64 --decode)"
    agent="$(printf '%s' "${fields[i+4]}" | base64 --decode)"
    sid="$(printf '%s' "${fields[i+5]}" | base64 --decode)"
    parent="$(printf '%s' "${fields[i+6]}" | base64 --decode)"
    model="$(printf '%s' "${fields[i+7]}" | base64 --decode)"
    tokens="$(printf '%s' "${fields[i+8]}" | base64 --decode)"
    cost="$(printf '%s' "${fields[i+9]}" | base64 --decode)"
    printf '%-5s %-34.34s %-22.22s %-17.17s %-17s %.10s…  %.10s…  %-11s $%-7s %s\n' \
      "$match" "$name" "$row_role" "$kind" "$agent" "$sid" "$parent" "$tokens" "$cost" "$model"
  done
  return 0
}

# ── In-flight session rollup (cold-start context recovery) ────────────────
# A fresh coordinator has no memory of prior specialist launches, but the
# usage corpus does: print the seam's recorded sessions (coordinator-assigned
# name, agent id, pi session id, spend) so `seams state` / `seams info`
# answer "who worked this seam and can I resume them?". Resume only works
# inside the coordinator process that launched the agent; for a cold start
# these rows are the briefing context (the pi session files persist — paths
# live in usage.jsonl).
print_seam_sessions() {
  local root="$1" dir="$2" seam="$3"
  local uf; uf="$(usage_ledger "$root")"
  [[ -n "$uf" && -f "$uf" ]] || return 0
  usage_autocollect "$root"   # cheap incremental sweep so the rollup is fresh

  # Match sessions by the coordinator naming convention "<label> <action>#id"
  # against this seam's checklist ids (CH-XXX) and seam id.
  local pf cl_re="" c
  pf="$(seam_plan_file "$dir" "$seam")"
  [[ -z "$pf" ]] && pf="$(seam_scope_file "$dir" "$seam")"
  if [[ -n "$pf" ]]; then
    fm_load "$pf"
    while IFS= read -r c; do
      [[ -n "$c" ]] && cl_re="${cl_re:+$cl_re|}$c"
    done <<< "$FM_checklist_ids"
  fi
  cl_re="${cl_re:+$cl_re|}seam $seam"

  # yq's eval-all mode re-runs operator pipelines per document, its tsv/csv
  # encoders merge sequence rows onto one line, and nested join() calls reuse
  # the inner separator (all verified against v4.53). The one shape that
  # evaluates exactly once: flatten the fixed-width rows into a single
  # sentinel-joined field stream, then consume 5 fields at a time in bash.
  local stream printed=0 name agent sid tokens cost
  stream="$(yq ea -p json -oy -r \
    '[.] | map(select(.schema == "seams.session-usage.v1")) | group_by(.session_id) | map(.[-1]) | map([(.session_name // "-"), (.agent_id // "-"), (.session_id // "-"), ((.tokens_total // 0) | tostring), ((.cost_total // 0) | tostring)]) | flatten | join("%FS%")' \
    "$uf" 2>/dev/null || true)"
  [[ -n "$stream" && "$stream" != "null" ]] || return 0
  local -a fields=()
  while [[ -n "$stream" ]]; do
    if [[ "$stream" == *"%FS%"* ]]; then
      fields+=("${stream%%\%FS\%*}"); stream="${stream#*\%FS\%}"
    else
      fields+=("$stream"); stream=""
    fi
  done
  local i n="${#fields[@]}"
  for ((i = 0; i + 4 < n; i += 5)); do
    name="${fields[i]}"; agent="${fields[i+1]}"; sid="${fields[i+2]}"
    tokens="${fields[i+3]}"; cost="${fields[i+4]}"
    [[ "$name" == "-" || -z "$name" ]] && continue
    printf '%s' "$name" | grep -Eiq "$cl_re" || continue
    if [[ "$printed" == 0 ]]; then
      printf '\n## Sessions (this seam; resume works only in the coordinator process that launched them)\n'
      printed=1
    fi
    printf '  %-34s agent:%-10s session:%.8s…  %s tok  $%.2f\n' "$name" "$agent" "$sid" "$tokens" "$cost" 2>/dev/null \
      || printf '  %-34s agent:%-10s session:%.8s…  %s tok  $%s\n' "$name" "$agent" "$sid" "$tokens" "$cost"
  done
  return 0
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
  local root="$1" dir="$2" id="$3" sf pf rf
  sf="$(seam_scope_file "$dir" "$id")"; pf="$(seam_plan_file "$dir" "$id")"; rf="$(seam_report_file "$dir" "$id")"
  # The latest lifecycle artifact wins while active. Superseding a later
  # artifact falls back through report -> plan -> scope; abandoning the whole
  # seam requires superseding every artifact for that seam id.
  if [[ -n "$rf" ]] && ! artifact_superseded_rel "$root" "${rf#"$root"/}"; then printf '%s' "$rf"; return; fi
  if [[ -n "$pf" ]] && ! artifact_superseded_rel "$root" "${pf#"$root"/}"; then printf '%s' "$pf"; return; fi
  if [[ -n "$sf" ]] && ! artifact_superseded_rel "$root" "${sf#"$root"/}"; then printf '%s' "$sf"; return; fi
}

seam_is_complete() {
  local root="$1" dir="$2" id="$3" src rel artifact
  src="$(seam_effective_source "$root" "$dir" "$id")"; [[ -z "$src" ]] && return 0
  rel="${src#"$root"/}"
  fm_load "$src"
  artifact="$FM_artifact"
  case "$artifact" in
    seam_report)
      # Research seams are report-only and never commit: complete when the
      # closing `complete` record is in the ledger.
      if [[ "$FM_seam_kind" == "research" ]]; then
        artifact_lifecycle "$root" "$rel"
        [[ "$LC_HANDOFF" == "complete" ]]
        return
      fi ;;
    seam_plan) [[ "$FM_seam_kind" == "plan_only" ]] || return 1 ;;
    seam_scope) ;;   # a t1 fixer seam lives and completes on its scope (#63)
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
  local expect="" json=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --expect) expect="${2:-}"; [[ -n "$expect" ]] || die "--expect requires a stage name"; shift 2 ;;
      --json) json=1; shift ;;
      --agent) shift 2 ;;
      *) die "unknown state option: $1" ;;
    esac
  done
  local root cf="" issue="" plan="" plan_abs="" branch_prefix="" done_value="" done_truthy=0 spike=0
  local phase="seams_in_progress" stage="fresh_seam" next_action="Carve the next narrow seam from the approved master plan." dir
  local focus_rel="" focus_kind="" legal_stage=""
  root="$(project_root)"; cd "$root"
  cf="$root/.seams/seams.toml"; [[ -f "$cf" ]] || cf=""
  if [[ -n "$cf" ]]; then
    load_toml "$root" || true
    issue="$TOML_ISSUE"; plan="$TOML_PLAN"; branch_prefix="$TOML_PREFIX"; done_value="$TOML_DONE"
    [[ "$TOML_WORKFLOW" == "spike-first" ]] && spike=1
    # Live prompt pickup (rebuild = true): re-bake project agent prompts from
    # the installed build before reporting state. The coordinator consults
    # `seams state` between every step, so a CLI/prompt upgrade installed
    # mid-session reaches the *next* specialist launch without anyone having
    # to remember to run `seams build`. Quiet when nothing is stale; skipped
    # silently when this checkout is not set up for baking.
    case "$(printf '%s' "$TOML_REBUILD" | tr '[:upper:]' '[:lower:]')" in
      1|true|yes)
        if [[ -d "$root/.seams/config" && -d "$SEAMS_HOME/build/pi/agents" ]]; then
          bake_agents "$SEAMS_HOME/build/pi/agents" "$root/.pi/agents" "$root/.seams/config" 0 || true
          bake_workflows "$SEAMS_HOME/template/workflows" "$root/.pi/workflows/saved" 0 || true
        fi ;;
    esac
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
          if [[ "$spike" == 1 ]]; then
            # Spike-first: the unapproved plan is a workable draft, not a blocker.
            phase="plan_draft"; stage="plan_draft"; focus_rel="$plan"; focus_kind=master_plan; legal_stage="master_plan_review"
            next_action="Carve a research seam (open a question-scoped report and record started), amend the draft plan freely, or submit it for review to unlock implementation. Ending with done=true and no plan review is a legitimate exit once inquiries are complete."
          else
            phase="needs_master_plan"; stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
            next_action="Launch the master-plan reviewer for $plan; the reviewer records its own verdict as its final act."
          fi ;;
        master_plan_revision)
          phase="needs_master_plan"; [[ "$spike" == 1 ]] && phase="plan_draft"
          stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          next_action="Revise the master plan per the recorded findings; editing the file automatically reopens review." ;;
        master_plan_human_review)
          phase="needs_master_plan"; [[ "$spike" == 1 ]] && phase="plan_draft"
          stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          next_action="Open /discuss for $plan, then record the completed session verdict." ;;
        master_plan_human_blocked)
          phase="needs_master_plan"; [[ "$spike" == 1 ]] && phase="plan_draft"
          stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          next_action="The last /discuss attempt failed or was cancelled. Diagnose once, retry at most once, then stop and ask the user; only a completed /discuss verdict advances this gate." ;;
        master_plan_approved) ;;
        commit|commit_reconcile|handoff)
          # Publication: approved plan → plan commit → issue-titled base PR.
          phase="base_pr"; stage="$STAGE"; focus_rel="$plan"; focus_kind=master_plan
          case "$STAGE" in
            commit) next_action="Publish the approved master plan: record commit intent with \`$(derived_record_hint "$plan" "$STAGE" master_plan committing)\`, commit the plan document on the base branch, then record its SHA — that commit is the diff of the issue-titled base PR." ;;
            commit_reconcile) next_action="Inspect HEAD and the index to recover the in-progress master-plan commit, then record its SHA with \`$(derived_record_hint "$plan" "$STAGE" master_plan committed)\`." ;;
            handoff) next_action="Run 'seams handoff' for focused commit-range proof: publish/open the issue-titled base PR when required, or use its exact record-ready command." ;;
          esac ;;
      esac
    fi
  fi

  local cur="" cur_scope="" cur_plan="" cur_report="" active_scope="" active_plan="" active_report="" tier="" title="" status="" slot_label="" src="" inprog=0 nocur="n/a (no seams yet)" commit_disp=""
  if [[ ( "$phase" == "seams_in_progress" || "$phase" == "plan_draft" ) && -n "$dir" && -d "$dir" ]]; then
    cur="$(latest_incomplete_seam_id "$root" "$dir")"
    if [[ -n "$cur" ]]; then
      cur_scope="$(seam_scope_file "$dir" "$cur")"; cur_plan="$(seam_plan_file "$dir" "$cur")"; cur_report="$(seam_report_file "$dir" "$cur")"
      [[ -n "$cur_scope" ]] && ! artifact_superseded_rel "$root" "${cur_scope#"$root"/}" && active_scope="$cur_scope"
      [[ -n "$cur_plan" ]] && ! artifact_superseded_rel "$root" "${cur_plan#"$root"/}" && active_plan="$cur_plan"
      [[ -n "$cur_report" ]] && ! artifact_superseded_rel "$root" "${cur_report#"$root"/}" && active_report="$cur_report"
      src="${active_report:-${active_plan:-$active_scope}}"; inprog=1
      fm_load "$src"; title="${FM_title:-$FM_accomplishes}"; tier="${FM_tier:-$FM_provisional_tier}"
      focus_rel="${src#"$root"/}"
      artifact_stage "$root" "$focus_rel"
      tier="${ART_TIER:-$tier}"   # a recorded tier change overrides front matter (#63)
      stage="$STAGE"; status="$STAGE"; slot_label="$(slot_stage_label)"; focus_kind="$ART_KIND"; legal_stage=""
      [[ -n "$LC_COMMIT_SHA" ]] && commit_disp="${LC_COMMIT_SHA:0:9}"
      case "$STAGE" in
        scope_open) next_action="Record the seam scope with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" recorded)\` (#63: the tier is proposed at scope time and is never a review surface)." ;;
        scope_recorded)
          case "$tier" in
            2) next_action="Launch the seam planner for seam $cur using scope $focus_rel — t2 minimal ceremony: a brief plan with decidable acceptance criteria; $(tier_cap 2 plan_rounds_max) plan-review round max." ;;
            3) next_action="Launch the seam planner for seam $cur using scope $focus_rel — t3 full ceremony: full plan; up to $(tier_cap 3 plan_rounds_max) plan-review rounds and the /discuss human gate." ;;
            *) next_action="Launch the seam planner for seam $cur using scope $focus_rel." ;;
          esac ;;
        t1_fix) next_action="Tier 1 fixer seam (#63): make the change directly — no plan or report documents, no review rounds — then run one 'seams verify --seam $cur -- <command>' and bind it with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" verified)\` (the non-negotiable floor). If real complexity appears, escalate free with the tier record below and continue at t2." ;;
        plan_review) next_action="Launch the seam-plan reviewer for $focus_rel; the reviewer records its own verdict as its final act." ;;
        plan_revision) next_action="Resume the seam planner with the recorded findings; editing the plan file automatically reopens review." ;;
        plan_human_review) next_action="Open /discuss for the Tier 3 seam plan, then record the completed session verdict." ;;
        plan_human_blocked) next_action="The last /discuss attempt failed or was cancelled. Diagnose once, retry at most once, then stop and ask the user; only a completed /discuss verdict advances this gate." ;;
        implementation) next_action="Launch the seam implementer for the approved plan; it records started as its first act with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" started)\`." ;;
        slot_commit) next_action="Run seams verify --seam $cur --slot $SLOT_NEXT, then record the slot intent with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" committing)\` before creating its commit." ;;
        slot_commit_reconcile) next_action="Inspect HEAD and record the already-created $SLOT_NEXT commit with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" committed)\`." ;;
        slot_blocked) next_action="Restore the recorded slot contract bytes exactly or supersede the seam with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" superseded)\`." ;;
        implementation_resume)
          if [[ -n "$SLOT_TOTAL" ]]; then next_action="Finish and stage final slot $SLOT_NEXT (no slot record for the final slot), then launch the seam verifier — it owns both checks below: smoke is an optional commit-local row check, extended is the gate-feeding pass whose run-id is bound by \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" verified)\`."
          else next_action="Resume implementation, then run the seam verifier; it records success with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" verified)\`."; fi ;;
        apply_plan_update) next_action="Apply the reviewed plan-only update to the master plan, then record it with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" verified)\`." ;;
        report_write) next_action="Write the seam report for the verified implementation." ;;
        report_blocked) next_action="Repair or complete the matching approved, verified seam plan before this report can advance." ;;
        report_review) next_action="Launch the seam-report reviewer for $focus_rel; the reviewer records its own verdict (changes always carry --target)." ;;
        report_revision) next_action="Revise the seam report per the recorded findings; editing the report automatically reopens review." ;;
        implementation_revision) next_action="Route the recorded findings to the implementer; after the fix, the verifier re-runs the extended pass and records a fresh verified with --evidence on the report using \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" verified)\` — review outcomes stay illegal until then (FR-15)." ;;
        report_human_review) next_action="Open /discuss for the Tier 3 seam report, then record the completed session verdict." ;;
        report_human_blocked) next_action="The last /discuss attempt failed or was cancelled. Diagnose once, retry at most once, then stop and ask the user; only a completed /discuss verdict advances this gate." ;;
        commit) next_action="Record commit intent with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" committing)\`, then create the seam commit." ;;
        commit_reconcile) next_action="Inspect HEAD and the index to recover the in-progress commit, then record its SHA with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" committed)\`." ;;
        handoff) next_action="Run 'seams handoff' and follow its focused route; only a range-proven PR may be watched or recorded after required CI/review is all-clear." ;;
        research_open) next_action="Open the inquiry with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" started)\`, then investigate the declared question." ;;
        research_active) next_action="Continue the inquiry; when the question is answered, write the findings into the report and close it with \`$(derived_record_hint "$focus_rel" "$STAGE" "$focus_kind" complete)\`. A refuted hypothesis is a finding." ;;
        *) next_action="Follow the legal records below for $focus_rel." ;;
      esac
    else
      local last; last="$(latest_seam_id "$dir")"
      [[ -n "$last" ]] && nocur="none in progress — last seam $last is shipped or superseded; next is a fresh seam"
    fi
  fi

  if [[ -n "$expect" ]]; then
    [[ "$stage" == "$expect" ]] || die "expected stage '$expect' but the durable stage is '$stage'"
    if [[ "$json" != 1 ]]; then printf 'stage: %s\n' "$stage"; return 0; fi
  fi

  # Stable agent-facing API. Text and JSON are projections of the exact same
  # variables computed above; adding fields is compatible, renaming/removing
  # these v1 keys is not.
  # Evidence citations resolve by coverage, not identity (issue #60): when a
  # verified record covers the current seam tree, surface which run satisfies
  # citations — a stale run-id in report prose with current tree coverage is
  # NOT a finding and demands no re-verify.
  local vcite=""
  if [[ "$inprog" == 1 ]]; then
    vcite="$(seam_verified_citation "$root" "${active_plan:+${active_plan#"$root"/}}" "${active_report:+${active_report#"$root"/}}")"
  fi

  # External PR feedback rollup (#66): captured escapes surface here — the
  # packet the coordinator reads before every step — so the next seam sees
  # them. Data only: nothing here opens rounds or invalidates approvals.
  pr_feedback_state_summary "$root"

  if [[ "$json" == 1 ]]; then
    local current_json="null" focus_json="null" branch_value
    if [[ "$inprog" == 1 ]]; then
      current_json="$(CUR="$cur" TITLE="$title" TIER="$tier" STAGE_VALUE="${status:-}" DISPLAY_STATUS="${slot_label:-${status:-}}" COMMIT_VALUE="$commit_disp" VCITE="$vcite" \
        yq -n -o json -I0 '{"id":strenv(CUR),"title":strenv(TITLE),"tier":strenv(TIER),"stage":strenv(STAGE_VALUE),"display_status":strenv(DISPLAY_STATUS),"commit":strenv(COMMIT_VALUE),"verified_citation":(strenv(VCITE) | select(. != "") // null)}')"
    fi
    if [[ -n "$focus_rel" ]]; then
      focus_json="$(FOCUS_REL="$focus_rel" FOCUS_KIND="$focus_kind" \
        yq -n -o json -I0 '{"artifact":strenv(FOCUS_REL),"kind":strenv(FOCUS_KIND)}')"
    fi
    branch_value="$(git branch --show-current 2>/dev/null || true)"
    # The master plan's front-matter title is the session's one-line subject
    # ("PII redaction v1: ..."). Carrying it in the state API means every
    # consumer — notably the daemon board, which merges this payload — can label
    # a worktree with what it is *for*, not just which branch it is on.
    local plan_title=""
    [[ -n "$plan" && -f "$root/$plan" ]] && plan_title="$(fm_get "$root/$plan" '.title')"
    ROOT="$root" ISSUE="$issue" PHASE="$phase" STAGE_VALUE="$stage" NEXT_ACTION="$next_action" \
    DONE_VALUE="$done_truthy" CURRENT_JSON="$current_json" FOCUS_JSON="$focus_json" \
    PLAN_VALUE="$plan" PLAN_TITLE="$plan_title" BRANCH_VALUE="$branch_value" BRANCH_PREFIX_VALUE="$branch_prefix" \
    EF_JSON="${EF_JSON:-null}" \
      yq -n -o json -I0 '{
        "schema":"seams.state.v1",
        "project_root":strenv(ROOT),
        "issue":strenv(ISSUE),
        "phase":strenv(PHASE),
        "stage":strenv(STAGE_VALUE),
        "next_action":strenv(NEXT_ACTION),
        "done":(strenv(DONE_VALUE) == "1"),
        "current_seam":(strenv(CURRENT_JSON) | from_json),
        "focus":(strenv(FOCUS_JSON) | from_json),
        "master_plan":strenv(PLAN_VALUE),
        "plan_title":(strenv(PLAN_TITLE) | select(. != "") // null),
        "branch":strenv(BRANCH_VALUE),
        "branch_prefix":strenv(BRANCH_PREFIX_VALUE)
      } | with(select(strenv(EF_JSON) != "null"); .external_feedback = (strenv(EF_JSON) | from_json))'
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
    local sc="(none yet)" pl="(none yet)" rp="(none yet)"
    [[ -n "$active_scope" ]] && sc="${active_scope#$root/}"
    [[ -n "$active_plan" ]] && pl="${active_plan#$root/}"
    [[ -n "$active_report" ]] && rp="${active_report#$root/}"
    printf 'current_seam: %s\n' "$cur"
    printf '  %-8s %s\n' 'title:' "${title:-(untitled)}"
    printf '  %-8s %s\n' 'tier:' "${tier:-?}"
    printf '  %-8s %s\n' 'status:' "${slot_label:-${status:-?}}"
    if [[ "$stage" == "implementation_resume" && -n "$slot_label" ]]; then
      printf '  %-8s %s\n' 'smoke:' "seams verify --seam $cur --slot $SLOT_NEXT"
      printf '  %-8s %s\n' 'extended:' "seams verify --seam $cur -- <command>"
    elif [[ -n "$slot_label" ]]; then
      printf '  %-8s %s\n' 'verify:' "seams verify --seam $cur --slot $SLOT_NEXT"
    fi
    [[ -n "$commit_disp" ]] && printf '  %-8s %s\n' 'commit:' "$commit_disp"
    [[ -n "$active_scope" ]] && printf '  %-8s %s\n' 'scope:' "$sc"
    printf '  %-8s %s\n' 'plan:' "$pl"
    printf '  %-8s %s\n' 'report:' "$rp"
    [[ -n "$vcite" ]] && printf '  %-8s %s\n' 'evidence:' "citation satisfied by run $vcite (verified binds the code tree; report/plan prose edits never stale it)"
    [[ -n "$dir" ]] && print_seam_sessions "$root" "$dir" "$cur"
  else
    printf 'current_seam: %s\n' "$nocur"
  fi
  if [[ -n "$focus_rel" ]]; then
    local feedback; feedback="$(latest_record_details "$root" "$focus_rel")"
    if [[ -n "$feedback" ]]; then
      printf '\n## Recorded Feedback (most recent review; act on this before advancing)\n'
      printf '%s\n' "$feedback" | sed 's/^/  /'
    fi
  fi
  if [[ "${EF_CAPTURED:-0}" -gt 0 ]]; then
    printf '\n## External PR Feedback (captured facts — never auto-acted)\n'
    printf '  captured: %s   pending_triage: %s   escaped_defects: %s\n' "$EF_CAPTURED" "$EF_PENDING" "$EF_ESCAPED"
    [[ -n "$EF_LINES" ]] && printf '%s\n' "$EF_LINES" | sed 's/^/  /'
    printf '  triage: seams pr-feedback --triage <id> --disposition <d> [--gate <g>]; route an actionable escaped defect to a t1/t2 follow-up seam citing its feedback id — never auto-open rounds or invalidate approvals.\n'
  fi
  if [[ -n "$focus_rel" && "$stage" == "slot_blocked" && -n "$SLOT_BLOCK_FINDINGS" ]]; then
    printf '\n## Slot Contract Blocked\n'
    printf '%s\n' "$SLOT_BLOCK_FINDINGS" | sed 's/^/  /'
    printf '  restore the plan bytes exactly (byte-exact restoration restores the approved digest and resumes the loop), or record superseded; the sanctioned repair lane ships with FR-15\n'
  fi
  if [[ -n "$focus_rel" && -n "$SLOT_DRIFT_FINDINGS" ]]; then
    printf '\n## Slot Notes (advisory; the loop is not blocked)\n'
    printf '%s\n' "$SLOT_DRIFT_FINDINGS" | sed 's/^/  /'
    printf '  the ledger snapshot is the record of what was committed. The table is the plan'"'"'s intent, and re-cutting unrecorded slots in flight is legitimate -- explain the divergence in the seam report.\n'
  fi
  if [[ -n "$focus_rel" && -n "$focus_kind" ]]; then
    printf '\n## Legal Records (the only mutations allowed right now)\n'
    print_legal_records "$focus_rel" "${legal_stage:-$stage}" "$focus_kind"
  fi
  # Surface stale authoring drafts (a crashed section-by-section authoring run
  # leaves .draft-*.md behind; the coordinator sees this on its next state read).
  if [[ -n "$dir" && -d "$dir" ]]; then
    local _draft; local -a _drafts=()
    for _draft in "$dir"/.draft-*.md; do [[ -e "$_draft" ]] && _drafts+=("${_draft#"$root"/}"); done
    if (( ${#_drafts[@]} > 0 )); then
      printf '\n## Stale Drafts\n'
      printf '%s — unregistered authoring draft; resume and register it (seams plan|report ... < draft, then rm) or delete it\n' "${_drafts[@]}"
    fi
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
# Render the whole session as a fenced mermaid status board: one node per seam
# (id · tier · title, with commit/stage as the sub-line), depends_on edges
# between seams that both exist, classes by disposition. Derived from the same
# per-seam facts cmd_progress already computes — nothing stored, nothing stale.
# Input: one TSV row per seam on stdin (id, class, tier, title, status, deps).
progress_mermaid() {
  awk -F '\t' '
    function lab(s, max,   t) {
      t = s
      gsub(/`/, "", t)
      gsub(/"/, "\047", t)
      gsub(/[<>&|#;]/, " ", t)
      gsub(/[[:space:]]+/, " ", t)
      sub(/^ /, "", t); sub(/ $/, "", t)
      if (length(t) > max) t = substr(t, 1, max - 3) "..."
      return t
    }
    { n++; id[n] = $1; cls[n] = $2; tier[n] = $3; ttl[n] = $4; stat[n] = $5; deps[n] = $6 }
    END {
      printf "```mermaid\n"
      printf "flowchart TD\n"
      for (i = 1; i <= n; i++) exists[id[i]] = 1
      for (i = 1; i <= n; i++) {
        if (ttl[i] == "") label = sprintf("%s<br/><i>%s</i>", id[i], lab(stat[i], 40))
        else label = sprintf("%s \xc2\xb7 T%s \xc2\xb7 %s<br/><i>%s</i>", id[i], tier[i], lab(ttl[i], 50), lab(stat[i], 40))
        printf "    s%s[\"%s\"]\n", id[i], label
      }
      for (i = 1; i <= n; i++) {
        m = split(deps[i], d, / +/)
        for (j = 1; j <= m; j++) {
          if (d[j] == "" || !(d[j] in exists)) continue
          key = d[j] "->" id[i]
          if (key in seen) continue
          seen[key] = 1
          printf "    s%s --> s%s\n", d[j], id[i]
        }
      }
      printf "    classDef done fill:#d4edda,stroke:#28a745,color:#1e4620\n"
      printf "    classDef pending fill:#fff3cd,stroke:#b8860b,color:#5c4400\n"
      printf "    classDef anomaly fill:#f8d7da,stroke:#dc3545,color:#58151c\n"
      printf "    classDef superseded fill:#e2e3e5,stroke:#6c757d,color:#343a40\n"
      for (i = 1; i <= n; i++) bucket[cls[i]] = bucket[cls[i]] (bucket[cls[i]] == "" ? "" : ",") "s" id[i]
      if (bucket["done"] != "")       printf "    class %s done\n", bucket["done"]
      if (bucket["pending"] != "")    printf "    class %s pending\n", bucket["pending"]
      if (bucket["anomaly"] != "")    printf "    class %s anomaly\n", bucket["anomaly"]
      if (bucket["superseded"] != "") printf "    class %s superseded\n", bucket["superseded"]
      printf "```\n"
    }
  '
}

cmd_progress() {
  local mermaid=0 json=0 arg
  for arg in "$@"; do
    case "$arg" in
      --mermaid) mermaid=1 ;;
      --json) json=1 ;;
      *) die "unknown progress option: $arg" ;;
    esac
  done
  [[ "$mermaid" == 0 || "$json" == 0 ]] || die "--mermaid and --json are mutually exclusive"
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
    if seam_is_complete "$root" "$dir" "$id"; then
      # Research seams sit outside the burn-down ordering; they never mark
      # earlier implementation seams anomalous. (fm_load state is from
      # seam_is_complete's parse of this seam's effective source.)
      [[ "$FM_seam_kind" == "research" ]] && continue
      [[ -z "$max_shipped" || "$id" > "$max_shipped" ]] && max_shipped="$id"
    fi
  done
  local shipped="" inflight="" anomalies="" superseded="" next_seam="" n_ship=0 n_fly=0 n_anom=0 n_super=0
  local research_done="" n_res=0 kind json_rows=""
  local n_t1=0 n_t2=0 n_t3=0   # tier distribution (#63) — non-superseded seams by effective tier
  local sf pf rf commit tier title ch stg stage_code slot_label ns screl plrel rprel disposition
  local mm="" deps dline mm_cls mm_stat scope_detail
  for id in ${ids[@]+"${ids[@]}"}; do
    sf="$(seam_scope_file "$dir" "$id")"; pf="$(seam_plan_file "$dir" "$id")"; rf="$(seam_report_file "$dir" "$id")"; src="$(seam_effective_source "$root" "$dir" "$id")"
    if [[ -z "$src" ]]; then
      superseded+="$(printf '%s  superseded' "$id")"$'\n'; n_super=$((n_super+1))
      [[ "$mermaid" == 1 ]] && mm+="$id"$'\t'"superseded"$'\t'"?"$'\t'$'\t'"superseded"$'\t'$'\n'
      if [[ "$json" == 1 ]]; then
        screl=""; [[ -n "$sf" ]] && screl="${sf#$root/}"
        json_rows+="$(ID="$id" SCOPE_REL="$screl" yq -n -o json -I0 '{"id":strenv(ID),"title":"","tier":"","kind":"","state":"superseded","stage":"done","display_status":"superseded","commit":"","checklist":"","scope":strenv(SCOPE_REL),"plan":"","report":""}')"
        json_rows+=", "
      fi
      continue
    fi
    # depends_on lives in plan front matter (the effective source may be the
    # report); numeric-prefixed entries only, same rule as info_mermaid.
    deps=""
    if [[ "$mermaid" == 1 && -n "$pf" ]]; then
      fm_load "$pf"
      while IFS= read -r dline; do
        [[ "$dline" =~ ^([0-9]+) ]] && deps+="${deps:+ }${BASH_REMATCH[1]}"
      done <<<"$FM_depends_on"
    fi
    fm_load "$src"   # one parse; capture before artifact_stage re-parses
    title="${FM_title:-$FM_accomplishes}"; tier="${FM_tier:-$FM_provisional_tier}"; ch="${FM_checklist_ids%%$'\n'*}"; kind="$FM_seam_kind"
    ns="$FM_next_seam"
    [[ -n "$ns" && "$ns" != "null" ]] && next_seam="$ns"
    # Lifecycle facts come from the records ledger, never from front matter.
    artifact_stage "$root" "${src#"$root"/}"
    tier="${ART_TIER:-$tier}"   # a recorded tier change overrides front matter (#63)
    case "$tier" in 1) n_t1=$((n_t1+1)) ;; 2) n_t2=$((n_t2+1)) ;; 3) n_t3=$((n_t3+1)) ;; esac
    commit=""; [[ -n "$LC_COMMIT_SHA" ]] && commit="${LC_COMMIT_SHA:0:9}"
    screl="(none)"; [[ -n "$sf" ]] && screl="${sf#$root/}"
    plrel="(none)"; [[ -n "$pf" ]] && plrel="${pf#$root/}"
    rprel="(none)"; [[ -n "$rf" ]] && rprel="${rf#$root/}"
    mm_cls=""; mm_stat=""; disposition=""; stage_code="$STAGE"; stg="$STAGE"
    if seam_is_complete "$root" "$dir" "$id"; then
      if [[ "$kind" == "research" ]]; then
        research_done+="${research_done:+, }$id \"$title\""; n_res=$((n_res+1))
        mm_cls=done; mm_stat="research ✓"; disposition="research_done"; stage_code="done"; stg="done"
      else
        shipped+="$(printf '%-6s %-9s %-5s %-11s %s' "$id" "${ch:--}" "${tier:-?}" "$commit" "$title")"$'\n'; n_ship=$((n_ship+1))
        mm_cls=done; mm_stat="✓ $commit"; disposition="shipped"; stage_code="done"; stg="done"
      fi
    elif [[ "$kind" != "research" && -n "$max_shipped" && "$id" < "$max_shipped" ]]; then
      anomalies+="$(printf '%s  %s  \"%s\"\n      incomplete while a later seam is shipped — reconcile review, commit, or handoff state.\n      plan:    %s\n      report:  %s' "$id" "${ch:--}" "$title" "$plrel" "$rprel")"$'\n'; n_anom=$((n_anom+1))
      mm_cls=anomaly; mm_stat="incomplete — later seam shipped"; disposition="anomaly"
    else
      [[ -n "$commit" && "$LC_HANDOFF" != "complete" ]] && stg="committed (handoff pending)"
      [[ "$LC_REOPENED" == 1 && "$LC_HANDOFF" != "complete" ]] && stg="$STAGE (reopened post-handoff)"
      slot_label="$(slot_stage_label)"; [[ -n "$slot_label" ]] && stg="$slot_label"
      scope_detail=""; [[ -n "$sf" ]] && scope_detail=$'\n'"      scope:   $screl"
      inflight+="$(printf '%s  %s  \"%s\"\n      tier:    %s\n      status:  %s%s\n      plan:    %s\n      report:  %s' "$id" "${ch:--}" "$title" "${tier:-?}" "$stg" "$scope_detail" "$plrel" "$rprel")"$'\n'; n_fly=$((n_fly+1))
      mm_cls=pending; mm_stat="$stg"; disposition="in_flight"
    fi
    if [[ "$json" == 1 ]]; then
      json_rows+="$(ID="$id" TITLE="$title" TIER="$tier" KIND="$kind" DISPOSITION="$disposition" STAGE_VALUE="$stage_code" DISPLAY_STATUS="$stg" \
        COMMIT_VALUE="$commit" CHECKLIST="$ch" SCOPE_REL="$screl" PLAN_REL="$plrel" REPORT_REL="$rprel" \
        yq -n -o json -I0 '{"id":strenv(ID),"title":strenv(TITLE),"tier":strenv(TIER),"kind":strenv(KIND),"state":strenv(DISPOSITION),"stage":strenv(STAGE_VALUE),"display_status":strenv(DISPLAY_STATUS),"commit":strenv(COMMIT_VALUE),"checklist":strenv(CHECKLIST),"scope":strenv(SCOPE_REL),"plan":strenv(PLAN_REL),"report":strenv(REPORT_REL)}')"
      json_rows+=", "
    fi
    [[ "$mermaid" == 1 ]] && mm+="$id"$'\t'"$mm_cls"$'\t'"${tier:-?}"$'\t'"$title"$'\t'"$mm_stat"$'\t'"$deps"$'\n'
  done
  if [[ "$mermaid" == 1 ]]; then
    [[ -n "$mm" ]] || die "no seams to render yet"
    printf '%s' "$mm" | progress_mermaid
    return 0
  fi
  if [[ "$json" == 1 ]]; then
    json_rows="${json_rows%, }"
    ISSUE="$issue" ROOT="$root" PLAN_VALUE="$plan" NEXT_SEAM="$next_seam" ROWS="[$json_rows]" \
    N_SHIP="$n_ship" N_FLY="$n_fly" N_ANOM="$n_anom" N_SUPER="$n_super" N_RES="$n_res" \
    N_T1="$n_t1" N_T2="$n_t2" N_T3="$n_t3" \
      yq -n -o json -I0 '{
        "schema":"seams.progress.v1","project_root":strenv(ROOT),"issue":strenv(ISSUE),
        "master_plan":strenv(PLAN_VALUE),"next_seam":strenv(NEXT_SEAM),
        "counts":{"shipped":env(N_SHIP),"in_flight":env(N_FLY),"anomalies":env(N_ANOM),"superseded":env(N_SUPER),"research_done":env(N_RES)},
        "tiers":{"t1":env(N_T1),"t2":env(N_T2),"t3":env(N_T3)},
        "seams":(strenv(ROWS) | from_json)
      }'
    return 0
  fi
  [[ -n "$shipped" ]] || shipped=$'(none yet)\n'; [[ -n "$inflight" ]] || inflight=$'(none)\n'
  printf '# SEAMS Progress  —  %s\n\n' "${issue:-?}"
  printf 'tier distribution: t1=%s t2=%s t3=%s   (tiers select which stages exist — #63; chronic over-tiering is a smell)\n\n' "$n_t1" "$n_t2" "$n_t3"
  printf '## Shipped (%s committed)\n' "$n_ship"
  printf '%-6s %-9s %-5s %-11s %s\n' 'seam' 'item' 'tier' 'commit' 'title'; printf '%s\n' "$shipped"
  [[ "$n_res" -gt 0 ]] && printf 'research (%s): %s\n\n' "$n_res" "$research_done"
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
# Render one seam as a fenced mermaid flowchart, derived entirely from what
# the repo already knows: slot structure from the plan's Planned Commits table
# (via the byte-exact slot parser) and state from the records ledger. Nothing
# is stored in the artifact, so the diagram cannot go stale, costs zero plan
# bytes against the length gate, and needs no LLM — node labels are truncated
# cell prefixes, not summaries. Intended surface: the coordinator inlines the
# output into a /discuss payload or PR body at gate time, where mermaid renders.
# Uses the caller's (cmd_info) locals via dynamic scope, same as slot_stage_label.
info_mermaid() {
  local table=""
  [[ -n "$pf" ]] && table="$(plan_slot_table "$pf" 2>/dev/null || true)"
  {
    [[ -n "$srows" ]] && sed 's/^/SHA\t/' <<<"$srows"
    [[ -n "$table" ]] && sed 's/^/ROW\t/' <<<"$table"
    [[ -n "${depends_nl:-}" && "$depends_nl" != "null" ]] && sed 's/^/DEP\t/' <<<"$depends_nl"
    :
  } | awk -F '\t' \
      -v seam="$seam" -v tier="${tier:-?}" -v title="${title:-?}" \
      -v finalsha="${LC_COMMIT_SHA:0:9}" \
      -v hasreport="$([[ -n "$rf" ]] && printf 1 || printf 0)" \
      -v review="${review:-}" -v handoff="${handoff:-}" '
    # lab(): mermaid-safe node label — drop backticks, double→single quotes,
    # neutralize mermaid-active chars, collapse whitespace, truncate. A label
    # is a pointer into the plan, not a summary of it.
    function lab(s, max,   t) {
      t = s
      gsub(/`/, "", t)
      gsub(/"/, "\047", t)
      gsub(/[<>&|#;]/, " ", t)
      gsub(/[[:space:]]+/, " ", t)
      sub(/^ /, "", t); sub(/ $/, "", t)
      if (length(t) > max) t = substr(t, 1, max - 3) "..."
      return t
    }
    $1 == "SHA" { sha[$2] = $3; next }
    $1 == "ROW" { n++; slot[n] = $2; scope[n] = $3; files[n] = $4; next }
    # depends_on entries are free text in the wild ("0004 (merged e5a4b26 ...)");
    # render an upstream node only for entries with a leading numeric seam id,
    # deduped. Prose-only entries stay in the plan / plain `seams info` view.
    $1 == "DEP" {
      entry = substr($0, 5)
      if (match(entry, /^[0-9]+/)) {
        id = substr(entry, RSTART, RLENGTH)
        if (!(id in deps)) { deps[id] = 1; depn++; depid[depn] = id }
      }
      next
    }
    END {
      printf "```mermaid\n"
      printf "flowchart TD\n"
      for (i = 1; i <= depn; i++)
        printf "    dep%s[\"seam %s\"] --> s%s\n", depid[i], depid[i], seam
      printf "    subgraph s%s[\"Seam %s \xc2\xb7 T%s \xc2\xb7 %s\"]\n", seam, seam, tier, lab(title, 70)
      if (n == 0) {
        # No Planned Commits table: legacy/one-commit seam.
        if (finalsha != "") { printf "        c1[\"seam commit \xc2\xb7 \xe2\x9c\x93 %s\"]\n", finalsha; dlist[++dn] = "c1" }
        else                { printf "        c1([\"seam commit \xc2\xb7 pending\"])\n";           plist[++pn] = "c1" }
      }
      for (i = 1; i <= n; i++) {
        node = slot[i]
        label = sprintf("%s \xc2\xb7 %s<br/><i>%s</i>", node, lab(scope[i], 60), lab(files[i], 50))
        if (i == n) {
          # Final slot: committed via the report record, never a slot record.
          if (finalsha != "") { printf "        %s([\"%s<br/>\xe2\x9c\x93 %s (final)\"])\n", node, label, finalsha; dlist[++dn] = node }
          else                { printf "        %s([\"%s<br/>final \xe2\x80\x94 held for review\"])\n", node, label;   plist[++pn] = node }
        } else if (node in sha) {
          printf "        %s[\"%s\"]\n", node, label; dlist[++dn] = node
        } else {
          printf "        %s[\"%s\"]\n", node, label; plist[++pn] = node
        }
      }
      for (i = 2; i <= n; i++) {
        if (slot[i-1] in sha && sha[slot[i-1]] != "")
          printf "        %s -->|\"\xe2\x9c\x93 %s\"| %s\n", slot[i-1], substr(sha[slot[i-1]], 1, 9), slot[i]
        else
          printf "        %s --> %s\n", slot[i-1], slot[i]
      }
      printf "    end\n"
      if (hasreport == 1) {
        rlab = (review != "" && review != "null") ? review : "pending review"
        printf "    report[\"report \xc2\xb7 %s\"]\n", lab(rlab, 40)
        printf "    s%s --> report\n", seam
        if (rlab == "approved") dlist[++dn] = "report"; else plist[++pn] = "report"
        if (handoff != "" && handoff != "null") {
          printf "    handoff([\"handoff \xc2\xb7 %s\"])\n", lab(handoff, 30)
          printf "    report --> handoff\n"
          if (handoff == "complete") dlist[++dn] = "handoff"; else plist[++pn] = "handoff"
        }
      }
      printf "    classDef done fill:#d4edda,stroke:#28a745,color:#1e4620\n"
      printf "    classDef pending fill:#fff3cd,stroke:#b8860b,color:#5c4400\n"
      out = ""
      for (i = 1; i <= dn; i++) out = out (out == "" ? "" : ",") dlist[i]
      if (out != "") printf "    class %s done\n", out
      out = ""
      for (i = 1; i <= pn; i++) out = out (out == "" ? "" : ",") plist[i]
      if (out != "") printf "    class %s pending\n", out
      printf "```\n"
    }
  '
}

cmd_info() {
  local seam="" mermaid=0 arg
  for arg in "$@"; do
    case "$arg" in
      --mermaid) mermaid=1 ;;
      -*) die "unknown info option: $arg" ;;
      *) [[ -n "$seam" ]] && die "usage: seams info <seam_id> [--mermaid]"; seam="$arg" ;;
    esac
  done
  [[ -n "$seam" ]] || die "usage: seams info <seam_id> [--mermaid]"
  local root dir issue; root="$(project_root)"; cd "$root"
  dir="$(artifact_dir "$root")"; issue="$(seams_issue "$root")"
  [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
  [[ "$seam" =~ ^[0-9]+$ ]] && printf -v seam '%04d' "$((10#$seam))"
  local pf rf; pf="$(seam_plan_file "$dir" "$seam")"; rf="$(seam_report_file "$dir" "$seam")"
  [[ -n "$pf" || -n "$rf" ]] || die "no seam '$seam' in ${dir#$root/}/"
  local src; src="$(seam_effective_source "$root" "$dir" "$seam")"; src="${src:-${rf:-$pf}}"
  local title tier status slot_label ch depends commit review verif nextseam handoff disposition plrel rprel cflist plan_slots
  local plan_rel srows first_slot_sha miss
  fm_load "${pf:-$src}"; depends="${FM_depends_on//$'\n'/, }"; plan_slots="$FM_commit_slots"
  local depends_nl="$FM_depends_on"   # entry-per-line for info_mermaid (entries may contain commas)
  fm_load "$src"   # capture before artifact_stage re-parses other files
  title="$FM_title"; tier="$FM_tier"; ch="${FM_checklist_ids//$'\n'/, }"
  verif="$FM_verification_summary"; nextseam="$FM_next_seam"; cflist="$FM_changed_files"
  # Lifecycle facts come from the records ledger, never from front matter.
  artifact_stage "$root" "${src#"$root"/}"
  status="$STAGE"; slot_label="$(slot_stage_label)"; review="$LC_REVIEW"; handoff="$LC_HANDOFF"
  # Digest is the same sha256 the ledger binds records to, so it doubles as a
  # context-cache token: an agent that read this artifact at digest X can skip a
  # re-read while the digest is unchanged. unchanged_since_review reports the
  # review contract's currency using the exact comparison that reopen-review
  # routing makes; for projected plans this is deliberately not byte identity.
  local cur_digest="$LC_CUR_DIGEST" since_review=""
  if [[ -n "$LC_REVIEW" ]]; then
    if [[ -n "$LC_REVIEW_BSCHEME" ]]; then
      lc_review_fact_current && since_review=yes || since_review=no
    elif [[ -n "$LC_REVIEW_DIGEST" && -n "$cur_digest" ]]; then
      [[ "$cur_digest" == "$LC_REVIEW_DIGEST" ]] && since_review=yes || since_review=no
    fi
  fi
  commit=""; [[ -n "$LC_COMMIT_SHA" ]] && commit="${LC_COMMIT_SHA:0:9}"
  if artifact_superseded_rel "$root" "${src#"$root"/}"; then disposition="superseded"; elif seam_is_complete "$root" "$dir" "$seam"; then disposition="shipped"; else disposition="in_flight"; fi
  if [[ "$mermaid" == 1 ]]; then
    plan_rel=""; [[ -n "$pf" ]] && plan_rel="${pf#"$root"/}"
    srows=""; [[ -n "$plan_rel" ]] && srows="$(slot_committed_rows "$root" "$plan_rel")"
    info_mermaid
    return 0
  fi
  printf '# Seam %s — %s\n\n## Meta\n' "$seam" "${issue:-?}"
  printf '%-13s %s\n' 'title:'     "${title:-(none)}"
  printf '%-13s %s\n' 'checklist:' "${ch:-(none)}"
  printf '%-13s %s\n' 'tier:'      "${tier:-?}"
  printf '%-13s %s\n' 'status:'    "${slot_label:-${status:-?}}"
  printf '%-13s %s\n' 'disposition:' "$disposition"
  [[ -n "$depends"  && "$depends"  != "null" ]] && printf '%-13s %s\n' 'depends_on:'   "$depends"
  [[ -n "$review"   && "$review"   != "null" ]] && printf '%-13s %s\n' 'review:'       "$review"
  [[ -n "$cur_digest" ]] && printf '%-13s %s\n' 'digest:'       "$cur_digest"
  [[ -n "$since_review" ]] && printf '%-13s %s\n' 'unchanged_since_review:' "$since_review"
  local evidence_ref; evidence_ref="$(latest_record_evidence "$root" "${src#"$root"/}")"
  [[ -n "$evidence_ref" ]] && printf '%-13s %s\n' 'evidence:' "$evidence_ref"
  [[ -n "$commit"   && "$commit"   != "null" ]] && printf '%-13s %s\n' 'commit:'       "$commit"
  [[ -n "$handoff"  && "$handoff"  != "null" ]] && printf '%-13s %s\n' 'handoff:'      "$handoff"
  [[ "$LC_REOPENED" == 1 && "$handoff" != "complete" ]] && printf '%-13s %s\n' 'reopened:' 'post-handoff rework in progress (a change was requested after handoff:complete)'
  [[ -n "$verif"    && "$verif"    != "null" ]] && printf '%-13s %s\n' 'verification:' "$verif"
  [[ -n "$nextseam" && "$nextseam" != "null" ]] && printf '%-13s %s\n' 'next_seam:'    "$nextseam"
  plan_rel=""; [[ -n "$pf" ]] && plan_rel="${pf#"$root"/}"
  srows=""; [[ -n "$plan_rel" ]] && srows="$(slot_committed_rows "$root" "$plan_rel")"
  first_slot_sha=""; [[ -n "$srows" ]] && first_slot_sha="$(head -n1 <<<"$srows" | cut -f2)"
  plrel="(none)"; [[ -n "$pf" ]] && plrel="${pf#$root/}"
  rprel="(none yet)"; [[ -n "$rf" ]] && rprel="${rf#$root/}"
  printf '\n## Files\n%-9s %s\n%-9s %s\n' 'plan:' "$plrel" 'report:' "$rprel"
  if [[ -n "$srows" ]]; then
    local k nslots ktot slot sha evidence snapshot
    k="$(grep -c . <<<"$srows")"; nslots="$(slots_declared_n "$plan_slots")"; ktot="$k"
    [[ -n "$LC_COMMIT_SHA" ]] && ktot=$((k + 1))
    printf '\n## Slots (c%s/c%s committed)\n' "$ktot" "$nslots"
    while IFS=$'\t' read -r slot sha; do
      [[ -n "$slot" ]] || continue
      evidence="$(slot_evidence_ref "$root" "$plan_rel" "$slot")"
      printf '%s  sha: %s' "$slot" "${sha:0:9}"
      [[ -n "$evidence" ]] && printf '  evidence: %s' "$evidence"
      printf '\n'
      snapshot="$(slot_row_snapshot "$root" "$plan_rel" "$slot")"
      [[ -n "$snapshot" ]] && slot_row_print '      ' "$snapshot"
    done <<<"$srows"
    [[ -n "$LC_COMMIT_SHA" ]] && printf 'c%s  sha: %s  (final commit — report-owned; no slot record)\n' "$nslots" "${LC_COMMIT_SHA:0:9}"
  fi
  local feedback; feedback="$(latest_record_details "$root" "${src#"$root"/}")"
  [[ -n "$feedback" ]] && { printf '\n## Recorded Feedback (most recent review)\n'; printf '%s\n' "$feedback" | sed 's/^/  /'; }
  printf '\n## Diff\n'
  if [[ -n "$commit" && "$commit" != "null" ]]; then
    if [[ -n "$first_slot_sha" ]]; then
      printf 'cumulative diff %s^..%s (recorded slots + final commit):\n' "${first_slot_sha:0:9}" "${LC_COMMIT_SHA:0:9}"
      miss=""
      git -C "$root" rev-parse --verify --quiet "${first_slot_sha}^" >/dev/null 2>&1 \
        || miss="first slot commit ${first_slot_sha:0:9}^"
      git -C "$root" rev-parse --verify --quiet "${LC_COMMIT_SHA}^{commit}" >/dev/null 2>&1 \
        || miss="${miss:+$miss and }final commit ${LC_COMMIT_SHA:0:9}"
      if [[ -z "$miss" ]]; then
        git -C "$root" diff --stat "$first_slot_sha^" "$LC_COMMIT_SHA"
      else
        printf '(cumulative diff %s^..%s unavailable: %s not resolvable locally — per-slot SHAs above; seams diff %s fails loudly)\n' \
          "${first_slot_sha:0:9}" "${LC_COMMIT_SHA:0:9}" "$miss" "$seam"
      fi
    else
      git -C "$root" show "$commit" --stat --date=iso \
        --format='commit %H%nAuthor:     %an <%ae>%nAuthorDate: %ad%nCommit:     %cn <%ce>%nCommitDate: %cd%n%n%w(0,2,2)%B' \
        2>/dev/null || echo "(commit $commit not found locally)"
    fi
    printf '\nfull diff: seams diff %s\n' "$seam"
  else
    [[ -n "$cflist" && "$cflist" != "null" ]] && { printf 'expected files (front matter):\n'; printf '%s\n' "$cflist" | sed 's/^/  /'; }
    if [[ -n "$first_slot_sha" ]]; then
      printf '\nmid-loop — cumulative diff (recorded slots + staged):\n'
      if git -C "$root" rev-parse --verify --quiet "${first_slot_sha}^" >/dev/null 2>&1; then
        git -C "$root" diff --cached --stat "$first_slot_sha^" | tail -25
      else
        printf '(cumulative diff unavailable: slot commit %s^ is not resolvable locally — per-slot SHAs above; seams diff %s fails loudly)\n' "${first_slot_sha:0:9}" "$seam"
      fi
    else
      printf '\nuncommitted — live staged diff:\n'
      git -C "$root" diff --cached --stat 2>/dev/null | tail -25 || true
    fi
    printf '(full: seams diff %s)\n' "$seam"
  fi
  print_seam_sessions "$root" "$dir" "$seam"
}

# ── Reviewable diff resolution, binding hash, verification packet (#59) ─────

# seam_diff_resolve <root> <dir> <seam-ref>: resolve one seam's ledger-resolved
# reviewable-diff endpoints. Shared by `seams diff`, the verification packet,
# and the verify-time binding stamp. Sets:
#   SD_SEAM SD_PLAN_ABS SD_REPORT_ABS SD_COMMIT SD_FIRST SD_K SD_NSLOTS
#   SD_SROWS SD_MODE SD_BASE SD_HEAD
# SD_MODE: staged | staged_cumulative | committed | committed_cumulative.
# SD_HEAD == "" means the staged index is the head side of the diff.
seam_diff_resolve() {
  local root="$1" dir="$2" ref="$3" diff_src
  printf -v SD_SEAM '%04d' "$((10#$ref))"
  SD_PLAN_ABS="$(seam_plan_file "$dir" "$SD_SEAM")"
  SD_REPORT_ABS="$(seam_report_file "$dir" "$SD_SEAM")"
  # A Tier 1 (fixer) seam has no plan or report (#63): its lifecycle — and
  # therefore its reviewable range and binding hash — rides the scope artifact.
  SD_SCOPE_ABS="$(seam_scope_file "$dir" "$SD_SEAM")"
  [[ -n "$SD_PLAN_ABS" || -n "$SD_REPORT_ABS" || -n "$SD_SCOPE_ABS" ]] || return 1
  diff_src="${SD_REPORT_ABS:-${SD_PLAN_ABS:-$SD_SCOPE_ABS}}"
  SD_COMMIT="$(artifact_commit_sha "$root" "${diff_src#"$root"/}")"
  [[ "$SD_COMMIT" == "null" ]] && SD_COMMIT=""
  SD_SROWS="" SD_FIRST="" SD_K=0 SD_NSLOTS=0
  if [[ -n "$SD_PLAN_ABS" ]]; then
    SD_SROWS="$(slot_committed_rows "$root" "${SD_PLAN_ABS#"$root"/}")"
    if [[ -n "$SD_SROWS" ]]; then
      SD_FIRST="$(head -n1 <<<"$SD_SROWS" | cut -f2)"; SD_K="$(grep -c . <<<"$SD_SROWS")"
      fm_load "$SD_PLAN_ABS"; SD_NSLOTS="$(slots_declared_n "$FM_commit_slots")"
    fi
  fi
  if [[ -n "$SD_COMMIT" ]]; then
    if [[ -n "$SD_FIRST" ]]; then SD_MODE=committed_cumulative SD_BASE="$SD_FIRST^" SD_HEAD="$SD_COMMIT"
    else SD_MODE=committed SD_BASE="$SD_COMMIT^" SD_HEAD="$SD_COMMIT"; fi
  else
    if [[ -n "$SD_FIRST" ]]; then SD_MODE=staged_cumulative SD_BASE="$SD_FIRST^" SD_HEAD=""
    else SD_MODE=staged SD_BASE="" SD_HEAD=""; fi
  fi
  return 0
}

# The single, stable binding-hash routine for a seam's reviewable diff — the
# packet's currency token, and the deliberate convergence point with the
# digest-split work (#60): keep this ONE function; do not fork variants.
# It hashes the git raw listing (full object ids, renames off) of the
# ledger-resolved reviewable range — pure tree facts, never prose bytes —
# with .seams/ excluded, so process artifacts (plans, reports, ledger,
# evidence) never flip code currency. head == "" hashes the staged index
# (optionally against <base>). A base of the form <sha>^ on a root commit
# degrades to the empty tree; a base whose commit is missing locally fails.
SEAMS_DIFF_BINDING_SCHEME="seams-diff-binding-v1"
reviewable_binding_hash() {
  local root="$1" base="$2" head="$3" listing bsha
  if [[ -n "$base" ]] && ! git -C "$root" rev-parse -q --verify "$base^{commit}" >/dev/null 2>&1; then
    bsha="${base%^}"
    git -C "$root" cat-file -e "$bsha^{commit}" 2>/dev/null || return 1
    base="$(git -C "$root" hash-object -t tree /dev/null)"
  fi
  if [[ -z "$head" ]]; then
    listing="$(git -C "$root" diff --cached --raw --no-abbrev --no-renames ${base:+"$base"} -- . ':(exclude).seams' 2>/dev/null)" || return 1
  else
    listing="$(git -C "$root" diff --raw --no-abbrev --no-renames "$base" "$head" -- . ':(exclude).seams' 2>/dev/null)" || return 1
  fi
  printf '%s\n%s\n' "$SEAMS_DIFF_BINDING_SCHEME" "$listing" | sha256_stdin
}

# seam_binding_hash <root> <dir> <seam-ref>: resolve + hash in one call.
# Empty output / non-zero when the seam or its base is unresolvable.
seam_binding_hash() {
  local root="$1" dir="$2" seam="$3"
  seam_diff_resolve "$root" "$dir" "$seam" || return 1
  reviewable_binding_hash "$root" "$SD_BASE" "$SD_HEAD"
}

# report_h2_body <file> <heading>: print the body of one H2 section (excluding
# the heading line), skipping YAML front matter. Empty when the section is
# absent. Used to preserve the authored report sections across regeneration.
report_h2_body() {
  awk -v h="$2" '
    NR == 1 && /^---[[:space:]]*$/ { fm = 1; next }
    fm && /^---[[:space:]]*$/ { fm = 0; next }
    fm { next }
    $0 == h { insec = 1; next }
    insec && /^## / { insec = 0 }
    insec { print }
  ' "$1"
}

# ── Generated report (#61): seams report --from-verification ───────────────
# Deterministically assembles the report body from the ledger + the
# verification packet's facts (#59): binding stamp, per-criterion table
# (criterion | check command | PASS/FAIL/N-A | evidence run-id), diff
# manifest, slot records, evidence runs. Zero model tokens; byte-reproducible
# for a given ledger + tree. The model authors exactly two prose sections
# (Human Summary; Risk Notes and Deferred Cleanup), preserved across
# regeneration and revised via `seams report --patch`. Prose never
# participates in the binding hash (#60), so editing the authored sections
# triggers zero re-verification.
# Sets: RFV_BODY RFV_BHASH RFV_PLAN_REL RFV_UNRESOLVED RFV_PRESERVED
RFV_SUMMARY_HEADING="## Human Summary"
RFV_RISK_HEADING="## Risk Notes and Deferred Cleanup"
report_from_verification() {
  local root="$1" dir="$2" seam="$3" title="$4" existing="$5"; shift 5
  local -a na_specs=()
  [[ "$#" -gt 0 ]] && na_specs=("$@")
  seam_diff_resolve "$root" "$dir" "$seam" \
    || die "seam $seam has no artifacts — --from-verification needs the approved seam plan"
  [[ -n "$SD_PLAN_ABS" ]] || die "seam $seam has no seam plan — --from-verification derives the criterion table from the plan's Planned Commits checks"
  RFV_PLAN_REL="${SD_PLAN_ABS#"$root"/}"
  local plan_digest; plan_digest="$(sha256_file "$SD_PLAN_ABS")"
  # Tiered ceremony (#63): the Human Summary is hand-authored at t3 only.
  # Below t3 the generated sections ARE the record — the section carries a
  # stamp instead of an authoring TODO and no reporter pass is owed for it.
  local rfv_tier; rfv_tier="$(fm_get "$SD_PLAN_ABS" '.tier')"
  artifact_lifecycle "$root" "$RFV_PLAN_REL"
  [[ -n "$LC_TIER" ]] && rfv_tier="$LC_TIER"
  RFV_BHASH="$(reviewable_binding_hash "$root" "$SD_BASE" "$SD_HEAD")" \
    || die "cannot compute the binding hash for seam $seam — resolve the repository/index state and retry"
  local crit_tsv ev_rows
  crit_tsv="$(plan_slot_table "$SD_PLAN_ABS" 2>/dev/null || true)"
  ev_rows="$(seam_evidence_rows "$root" "$dir" "$SD_SEAM" "$RFV_BHASH")"

  # N-A markers: --na c<k>="reason". A stated reason is mandatory — an
  # unexplained N-A is illegal output (#61).
  local -a na_slots=() na_reasons=()
  local spec
  for spec in ${na_specs[@]+"${na_specs[@]}"}; do
    [[ "$spec" =~ ^(c[1-9][0-9]*)=(.*)$ && "${spec#*=}" == *[![:space:]]* ]] \
      || die "--na expects c<k>=\"<reason>\" with a non-empty reason (got '$spec') — an unexplained N-A is illegal output"
    na_slots+=("${BASH_REMATCH[1]}"); na_reasons+=("${BASH_REMATCH[2]}")
  done
  for spec in ${na_slots[@]+"${na_slots[@]}"}; do
    [[ -n "$crit_tsv" ]] && grep -q "^${spec}	" <<<"$crit_tsv" \
      || die "--na $spec does not match a criterion row in the plan's Planned Commits table"
  done

  # Per-criterion resolution: the latest intact evidence run matching the row
  # (recorded slot id, else the exact check command), preferring current runs.
  # A criterion whose slot is already committed (a recorded slot) is satisfied
  # by its slot record's bound evidence — audited from the ledger, never
  # re-run — regardless of currency (later staged work does not stale a
  # recorded slot's check). Every other criterion decides PASS/FAIL only from
  # a current run — stale evidence never decides it (the packet's
  # incremental-verification rule); without one the row is MISSING and the
  # verifier-reporter executes the check now.
  local crit_lines="" unresolved="" slot scope files check
  local run_id exitc started rslot integrity rbind currency cmdline
  local best_run best_exit best_current slot_run slot_exit recorded result reason i
  if [[ -n "$crit_tsv" ]]; then
    while IFS=$'\t' read -r slot scope files check; do
      [[ -n "$slot" ]] || continue
      best_run="" best_exit="" best_current=0 slot_run="" slot_exit="" result="" reason=""
      recorded=0
      [[ -n "$SD_SROWS" ]] && grep -q "^$slot	" <<<"$SD_SROWS" && recorded=1
      for ((i=0; i<${#na_slots[@]}; i++)); do
        [[ "${na_slots[$i]}" == "$slot" ]] && reason="${na_reasons[$i]}"
      done
      while IFS=$'\t' read -r run_id exitc started rslot integrity rbind currency cmdline; do
        [[ -n "$run_id" ]] || continue
        [[ "$exitc" == "-" ]] && exitc=""; [[ "$rslot" == "-" ]] && rslot=""
        [[ "$cmdline" == "-" ]] && cmdline=""
        [[ "$integrity" == "tampered" || "$integrity" == "missing" ]] && continue
        [[ "$rslot" == "$slot" || "$cmdline" == "$check" ]] || continue
        if [[ "$rslot" == "$slot" ]]; then slot_run="$run_id"; slot_exit="$exitc"; fi
        if [[ "$currency" == "current" ]]; then
          best_run="$run_id"; best_exit="$exitc"; best_current=1
        elif [[ "$best_current" == 0 ]]; then
          best_run="$run_id"; best_exit="$exitc"
        fi
      done <<<"$ev_rows"
      if [[ -n "$reason" ]]; then
        result="N-A — $reason"; best_run=""
      elif [[ "$recorded" == 1 && -n "$slot_run" ]]; then
        best_run="$slot_run"
        if [[ "$slot_exit" == 0 ]]; then result="PASS (slot committed)"
        else result="FAIL (exit ${slot_exit:-?})"; unresolved+="$slot=FAIL "; fi
      elif [[ "$best_current" == 1 && "$best_exit" == 0 ]]; then
        result="PASS"
      elif [[ "$best_current" == 1 ]]; then
        result="FAIL (exit ${best_exit:-?})"; unresolved+="$slot=FAIL "
      else
        result="MISSING"; best_run=""; unresolved+="$slot=MISSING "
      fi
      crit_lines+="$slot	$scope	$check	$result	${best_run:--}"$'\n'
    done <<<"$crit_tsv"
  fi
  RFV_UNRESOLVED="${unresolved% }"

  # Diff manifest: the same ledger resolution as the packet's section 1, stat
  # only (the reviewer reads the patch from `seams diff` / the packet).
  local nbase="$SD_BASE" stat label
  if [[ -n "$nbase" ]] && ! git -C "$root" rev-parse -q --verify "$nbase^{commit}" >/dev/null 2>&1; then
    git -C "$root" cat-file -e "${nbase%^}^{commit}" 2>/dev/null \
      || die "diff base ${nbase:0:9} is not resolvable locally — cannot compose the report"
    nbase="$(git -C "$root" hash-object -t tree /dev/null)"
  fi
  case "$SD_MODE" in
    committed_cumulative)
      label="cumulative diff ${SD_FIRST:0:9}^..${SD_COMMIT:0:9} ($SD_K recorded slots + final commit)"
      stat="$(git -C "$root" diff --stat "$nbase" "$SD_COMMIT")" ;;
    committed)
      label="commit ${SD_COMMIT:0:9}"
      stat="$(git -C "$root" diff --stat "$nbase" "$SD_COMMIT")" ;;
    staged_cumulative)
      label="mid-loop (c$SD_K/c$SD_NSLOTS committed); cumulative diff (recorded slots + staged)"
      stat="$(git -C "$root" diff --cached --stat "$nbase")" ;;
    staged)
      label="not committed; staged diff"
      stat="$(git -C "$root" diff --cached --stat)" ;;
  esac

  # Slot records (sha + ancestry), same facts as the packet's section 4.
  local slot_lines="" sha anc
  if [[ -n "$SD_SROWS" ]]; then
    while IFS=$'\t' read -r slot sha; do
      [[ -n "$slot" ]] || continue
      if [[ -z "$sha" ]]; then anc="no-sha"
      elif ! git -C "$root" cat-file -e "$sha^{commit}" 2>/dev/null; then anc="missing-commit"
      elif git -C "$root" merge-base --is-ancestor "$sha" HEAD 2>/dev/null; then anc="in-history"
      else anc="not-ancestor"; fi
      slot_lines+="- $slot — sha ${sha:-(none)}, ancestry $anc"$'\n'
    done <<<"$SD_SROWS"
  fi

  # Authored sections: preserved from the existing report when present and
  # already filled in; otherwise a TODO placeholder the model replaces via
  # `seams report --patch`.
  local summary_body risk_body preserved=""
  local summary_todo risk_todo
  summary_todo="TODO (authored — the only surface the Tier 3 human gate reads): replace via \`seams report --seam $SD_SEAM --patch --section \"$RFV_SUMMARY_HEADING\"\` with <= ~20 plain-language lines that stand alone: what shipped (product language), divergence from plan, verification outcome, and (Tier 3) the risky change + blast radius."
  if [[ "$(tier_cap "$rfv_tier" human_summary)" != 1 ]]; then
    summary_todo="(not authored below Tier 3 — tiers select which stages exist (#63): the generated sections are the record and no human gate reads this report)"
  fi
  risk_todo="TODO (authored): replace via \`seams report --seam $SD_SEAM --patch --section \"$RFV_RISK_HEADING\"\` with divergence from plan, unresolved risks, and every deferred cleanup with its \`TODO @agent: CH-XXX\` owner — or state \"None.\""
  summary_body="" risk_body=""
  if [[ -n "$existing" && -f "$existing" ]]; then
    summary_body="$(report_h2_body "$existing" "$RFV_SUMMARY_HEADING")"
    risk_body="$(report_h2_body "$existing" "$RFV_RISK_HEADING")"
  fi
  if [[ "$summary_body" == *[![:space:]]* && "$summary_body" != *"TODO (authored"* && "$summary_body" != *"not authored below Tier 3"* ]]; then
    summary_body="$(printf '%s' "$summary_body" | sed -e '/./,$!d' | sed -e ':a' -e '/^[[:space:]]*$/{$d;N;ba' -e '}')"
    preserved+="Human Summary, "
  else
    summary_body="$summary_todo"
  fi
  if [[ "$risk_body" == *[![:space:]]* && "$risk_body" != *"TODO (authored"* ]]; then
    risk_body="$(printf '%s' "$risk_body" | sed -e '/./,$!d' | sed -e ':a' -e '/^[[:space:]]*$/{$d;N;ba' -e '}')"
    preserved+="Risk Notes, "
  else
    risk_body="$risk_todo"
  fi
  RFV_PRESERVED="${preserved%, }"

  # Assemble. Everything below "Verification Binding" is mechanical —
  # unreviewable by construction; there is no opinion to have about a
  # generated file list.
  local body crow cslot cscope ccheck cresult crun crit_md=""
  if [[ -n "$crit_lines" ]]; then
    crit_md="| Criterion | Check command | Result | Evidence run-id |"$'\n'"| --- | --- | --- | --- |"$'\n'
    while IFS=$'\t' read -r cslot cscope ccheck cresult crun; do
      [[ -n "$cslot" ]] || continue
      cscope="${cscope//|/\\|}"; ccheck="${ccheck//|/\\|}"
      if [[ "$crun" == "-" ]]; then crun="—"; else crun="\`$crun\`"; fi
      crit_md+="| $cslot — $cscope | \`$ccheck\` | $cresult | $crun |"$'\n'
    done <<<"$crit_lines"
    crit_md="${crit_md%$'\n'}"
  else
    crit_md="(the plan declares no Planned Commits table — no decidable criteria; legacy plan. New plans must carry a check command per criterion.)"
  fi

  local ev_md=""
  if [[ -n "$ev_rows" ]]; then
    while IFS=$'\t' read -r run_id exitc started rslot integrity rbind currency cmdline; do
      [[ -n "$run_id" ]] || continue
      [[ "$exitc" == "-" ]] && exitc="?"; [[ "$cmdline" == "-" ]] && cmdline="(unavailable)"
      ev_md+="- \`$run_id\` — exit $exitc, $integrity, $currency — \`$cmdline\`"$'\n'
    done <<<"$ev_rows"
    ev_md="${ev_md%$'\n'}"
  else
    ev_md="(no verify runs recorded for this seam)"
  fi

  [[ -n "$stat" ]] || stat="(empty diff)"
  [[ -n "$slot_lines" ]] && slot_lines="${slot_lines%$'\n'}" || slot_lines="(none recorded)"

  body="# Seam Report: $SD_SEAM — $title

Generated by \`seams report --from-verification\` from the ledger and the
verification packet. The mechanical sections (Verification Binding through
Evidence Runs) are derived facts — regenerate with \`--overwrite\` after any
staged code change; never hand-edit them. Authored sections: Human Summary;
Risk Notes and Deferred Cleanup.

$RFV_SUMMARY_HEADING

$summary_body

## Verification Binding

- scheme: $SEAMS_DIFF_BINDING_SCHEME
- hash: $RFV_BHASH
- mode: $SD_MODE
- plan: $RFV_PLAN_REL
- plan digest: $plan_digest

The report is current while the reviewable code state still hashes to this
value; \`.seams/\` prose is excluded, so editing the authored sections never
flips currency.

## Criterion Table

$crit_md

PASS/FAIL cite a \`current\` evidence run — except a recorded slot's
criterion, which is satisfied by its committed slot record's bound evidence
(audited from the ledger, never re-run). A FAIL row routes directly to the
implementer. N-A always carries its stated reason.

## Diff Manifest

mode: $SD_MODE — $label

\`\`\`
$stat
\`\`\`

## Slot Records

$slot_lines

## Evidence Runs

$ev_md

$RFV_RISK_HEADING

$risk_body"
  RFV_BODY="$body"
}

# seam_evidence_rows <root> <dir> <seam> <bhash>: enumerate every verify run
# for one seam as TSV rows ('-' marks an empty field):
#   run_id  exit  started  slot  integrity  binding  currency  command
# Runs are enumerated from the evidence directory (run-ids are seam-prefixed)
# plus any ledger-referenced evidence now missing on disk. Integrity follows
# `seams record --show`: a run bound by a ledger record is checked against
# its recorded evidence_digest (tampered on mismatch); an unbound run is
# merely 'unrecorded'. Currency: a run is current only while its verify-time
# binding hash equals <bhash>. Shared by the verification packet (#59) and
# the generated report (#61).
seam_evidence_rows() {
  local root="$1" dir="$2" seam="$3" bhash="$4"
  local lf ev_tsv="" evdir evdir_rel entries="" f run_id ts
  evdir="$dir/evidence"; evdir_rel="${evdir#"$root"/}"
  lf="$(records_ledger "$root")"
  if [[ -n "$lf" && -f "$lf" ]]; then
    ev_tsv="$(yq -p json -o tsv '[.evidence // "-", .evidence_digest // "-", .outcome // "-", .artifact // "-"]' "$lf" 2>/dev/null || true)"
  fi
  for f in "$evdir/$seam-"*.log; do
    [[ -e "$f" ]] || continue
    run_id="$(basename "$f" .log)"
    if [[ "$run_id" =~ -([0-9]{8}T[0-9]{6}Z)-[0-9a-f]{4}$ ]]; then ts="${BASH_REMATCH[1]}"; else ts="00000000T000000Z"; fi
    entries+="$ts	$run_id	present"$'\n'
  done
  local ev evd evo eva
  while IFS=$'\t' read -r ev evd evo eva; do
    [[ "$ev" == "$evdir_rel/$seam-"*.log ]] || continue
    [[ -f "$root/$ev" ]] && continue
    run_id="$(basename "$ev" .log)"
    if [[ "$run_id" =~ -([0-9]{8}T[0-9]{6}Z)-[0-9a-f]{4}$ ]]; then ts="${BASH_REMATCH[1]}"; else ts="00000000T000000Z"; fi
    entries+="$ts	$run_id	missing"$'\n'
  done <<<"$ev_tsv"
  entries="$(printf '%s' "$entries" | LC_ALL=C sort -u)"

  local ev_rows="" state cmdline exitc started rslot rbind integrity currency bound tampered cur_ev
  while IFS=$'\t' read -r ts run_id state; do
    [[ -n "$run_id" ]] || continue
    cmdline="" exitc="" started="" rslot="" rbind="" bound=0 tampered=0
    if [[ "$state" == missing ]]; then
      integrity="missing"; currency="tampered"
    else
      f="$evdir/$run_id.log"
      cmdline="$(sed -n 's/^# executed: //p' "$f" | head -1)"; cmdline="${cmdline% }"
      exitc="$(sed -n 's/^# exit:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$f" | head -1)"
      started="$(sed -n 's/^# started:[[:space:]]*//p' "$f" | head -1)"
      rslot="$(sed -n 's/^# slot:[[:space:]]*//p' "$f" | head -1)"
      rbind="$(sed -n "s/^# binding:[[:space:]]*$SEAMS_DIFF_BINDING_SCHEME //p" "$f" | head -1)"
      cur_ev="$(sha256_file "$f")"
      while IFS=$'\t' read -r ev evd evo eva; do
        [[ "$ev" == "$evdir_rel/$run_id.log" ]] || continue
        bound=1
        [[ "$evd" != "-" && -n "$evd" && "$evd" != "$cur_ev" ]] && tampered=1
      done <<<"$ev_tsv"
      if [[ "$tampered" == 1 ]]; then integrity="tampered"; currency="tampered"
      else
        [[ "$bound" == 1 ]] && integrity="recorded-intact" || integrity="unrecorded"
        if [[ -n "$rbind" && -n "$bhash" && "$rbind" == "$bhash" ]]; then currency="current"; else currency="stale"; fi
      fi
    fi
    # '-' marks an empty field — tab-IFS `read` collapses adjacent tabs.
    ev_rows+="$run_id	${exitc:--}	${started:--}	${rslot:--}	$integrity	${rbind:--}	$currency	${cmdline:--}"$'\n'
  done <<<"$entries"
  printf '%s' "$ev_rows"
}

# The verification packet (seams.packet.v1): ONE deterministic, ledger-resolved
# artifact that is the single input for post-implementation verification, the
# adversarial review pass, and session handoff. Machine-recorded facts only —
# never agent prose: (1) the reviewable diff, (2) its binding hash (currency
# token), (3) plan binding with criteria check commands, (4) slot records with
# ancestry, (5) the evidence ledger with a computed currency flag per verify
# run, (6) review-history refs. Byte-reproducible for a given ledger + tree;
# generation time lives only in the envelope (generated_at).
# Requires seam_diff_resolve to have populated SD_* for this seam.
cmd_diff_packet() {
  local root="$1" dir="$2" json="$3" seam="$SD_SEAM"
  local issue plan_rel="" report_rel="" bhash gen
  issue="$(seams_issue "$root")"
  [[ -n "$SD_PLAN_ABS" ]] && plan_rel="${SD_PLAN_ABS#"$root"/}"
  [[ -n "$SD_REPORT_ABS" ]] && report_rel="${SD_REPORT_ABS#"$root"/}"
  bhash="$(reviewable_binding_hash "$root" "$SD_BASE" "$SD_HEAD" || true)"
  gen="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  # -- section 1: reviewable diff (same ledger resolution as `seams diff`) --
  local nbase="$SD_BASE" bsha stat patch label
  if [[ -n "$nbase" ]] && ! git -C "$root" rev-parse -q --verify "$nbase^{commit}" >/dev/null 2>&1; then
    bsha="${nbase%^}"
    git -C "$root" cat-file -e "$bsha^{commit}" 2>/dev/null \
      || die "diff base ${bsha:0:9} is not resolvable locally — cannot compose the packet"
    nbase="$(git -C "$root" hash-object -t tree /dev/null)"
  fi
  case "$SD_MODE" in
    committed_cumulative)
      label="cumulative diff ${SD_FIRST:0:9}^..${SD_COMMIT:0:9} ($SD_K recorded slots + final commit)"
      stat="$(git -C "$root" diff --stat "$nbase" "$SD_COMMIT")"
      patch="$(git -C "$root" diff "$nbase" "$SD_COMMIT")" ;;
    committed)
      label="commit ${SD_COMMIT:0:9}"
      stat="$(git -C "$root" diff --stat "$nbase" "$SD_COMMIT")"
      patch="$(git -C "$root" diff "$nbase" "$SD_COMMIT")" ;;
    staged_cumulative)
      label="mid-loop (c$SD_K/c$SD_NSLOTS committed); cumulative diff (recorded slots + staged)"
      stat="$(git -C "$root" diff --cached --stat "$nbase")"
      patch="$(git -C "$root" diff --cached "$nbase")" ;;
    staged)
      label="not committed; staged diff"
      stat="$(git -C "$root" diff --cached --stat)"
      patch="$(git -C "$root" diff --cached)" ;;
  esac

  # -- section 3: plan binding (path, digest, criteria check commands) --
  local plan_digest="" plan_tier="" plan_checklist="" crit_tsv=""
  if [[ -n "$plan_rel" ]]; then
    plan_digest="$(sha256_file "$root/$plan_rel")"
    fm_load "$root/$plan_rel"
    plan_tier="$FM_tier"; plan_checklist="$FM_checklist_ids"
    crit_tsv="$(plan_slot_table "$root/$plan_rel" 2>/dev/null || true)"
  fi

  # -- section 4: slot records (SHAs, ancestry, reviewed row snapshots) --
  local slots_tsv="" slot sha anc row
  if [[ -n "$SD_SROWS" ]]; then
    while IFS=$'\t' read -r slot sha; do
      [[ -n "$slot" ]] || continue
      if [[ -z "$sha" ]]; then anc="no-sha"
      elif ! git -C "$root" cat-file -e "$sha^{commit}" 2>/dev/null; then anc="missing-commit"
      elif git -C "$root" merge-base --is-ancestor "$sha" HEAD 2>/dev/null; then anc="in-history"
      else anc="not-ancestor"; fi
      row="$(slot_row_snapshot "$root" "$plan_rel" "$slot")"
      [[ "$row" == "null" ]] && row=""
      # '-' marks an empty field — tab-IFS `read` collapses adjacent tabs.
      slots_tsv+="$slot	${sha:--}	$anc	${row:--}"$'\n'
    done <<<"$SD_SROWS"
  fi

  # -- section 5: evidence ledger (every verify run for this seam) --
  local ev_rows
  ev_rows="$(seam_evidence_rows "$root" "$dir" "$seam" "$bhash")"
  [[ -n "$ev_rows" ]] && ev_rows+=$'\n'

  # -- section 6: review history refs (by reference, never inline prose) --
  local rev_rows="" ev art rec outc rest rounds outcomes
  load_ledger "$root"
  for art in "$plan_rel" "$report_rel"; do
    [[ -n "$art" ]] || continue
    rounds=0; outcomes=""
    if [[ -n "$LEDGER_TSV" ]]; then
      while IFS=$'\t' read -r ev rec outc rest; do
        [[ "$ev" == "$art" ]] || continue
        case "$outc" in
          approved|approved_with_notes|changes_requested|failed|cancelled)
            rounds=$((rounds + 1)); outcomes="${outcomes:+$outcomes,}$outc" ;;
        esac
      done <<<"$LEDGER_TSV"
    fi
    rev_rows+="$art	$rounds	${outcomes:--}"$'\n'
  done

  if [[ "$json" == 1 ]]; then
    packet_emit_json
  else
    packet_emit_text
  fi
}

# Text rendering of the packet. Reads the locals of cmd_diff_packet (called
# from its scope only). Deterministic: generated_at is the sole varying line.
packet_emit_text() {
  local slot scope files check sha anc row run_id exitc started rslot integrity rbind currency cmdline art rounds outcomes
  printf '# seams packet — seam %s (%s)\n' "$seam" "$issue"
  printf 'schema: seams.packet.v1\n'
  printf 'generated_at: %s (envelope only — exclude this line when comparing packets)\n' "$gen"

  printf '\n## binding\n'
  printf 'scheme: %s\n' "$SEAMS_DIFF_BINDING_SCHEME"
  printf 'hash: %s\n' "${bhash:-unavailable}"
  printf 'mode: %s\n' "$SD_MODE"
  printf 'base: %s\n' "${SD_BASE:-(none)}"
  printf 'head: %s\n' "${SD_HEAD:-staged}"
  printf 'excludes: .seams/ (process artifacts — plans, reports, ledger, evidence — never affect code currency)\n'
  printf 'rule: the packet is current while the reviewable state still hashes to this value\n'

  printf '\n## plan binding\n'
  if [[ -n "$plan_rel" ]]; then
    printf 'plan: %s\n' "$plan_rel"
    printf 'digest: %s\n' "$plan_digest"
    printf 'tier: %s\n' "${plan_tier:-?}"
    printf 'checklist_ids: %s\n' "${plan_checklist//$'\n'/, }"
    if [[ -n "$crit_tsv" ]]; then
      printf 'criteria (slot check commands):\n'
      while IFS=$'\t' read -r slot scope files check; do
        [[ -n "$slot" ]] || continue
        printf '  %s  check: %s  (scope: %s; files: %s)\n' "$slot" "$check" "$scope" "$files"
      done <<<"$crit_tsv"
    else
      printf 'criteria: (none declared — legacy plan without a Planned Commits table)\n'
    fi
  else
    printf 'plan: (none — no seam plan artifact)\n'
  fi

  printf '\n## slot records\n'
  if [[ -n "$slots_tsv" ]]; then
    while IFS=$'\t' read -r slot sha anc row; do
      [[ -n "$slot" ]] || continue
      [[ "$sha" == "-" ]] && sha=""; [[ "$row" == "-" ]] && row=""
      printf '%s  sha: %s  ancestry: %s\n' "$slot" "${sha:-(none)}" "$anc"
      [[ -n "$row" ]] && slot_row_print '    ' "$row"
    done <<<"$slots_tsv"
  else
    printf '(none recorded)\n'
  fi

  printf '\n## evidence ledger\n'
  if [[ -n "$ev_rows" ]]; then
    while IFS=$'\t' read -r run_id exitc started rslot integrity rbind currency cmdline; do
      [[ -n "$run_id" ]] || continue
      [[ "$exitc" == "-" ]] && exitc=""; [[ "$started" == "-" ]] && started=""
      [[ "$rslot" == "-" ]] && rslot=""; [[ "$rbind" == "-" ]] && rbind=""
      [[ "$cmdline" == "-" ]] && cmdline=""
      printf 'run: %s\n' "$run_id"
      printf '  command: %s\n' "${cmdline:-(unavailable)}"
      printf '  exit: %s\n' "${exitc:-?}"
      printf '  started: %s\n' "${started:-?}"
      [[ -n "$rslot" ]] && printf '  slot: %s\n' "$rslot"
      printf '  integrity: %s\n' "$integrity"
      printf '  binding: %s\n' "${rbind:-(none recorded)}"
      printf '  currency: %s\n' "$currency"
    done <<<"$ev_rows"
  else
    printf '(no verify runs recorded for this seam)\n'
  fi
  printf 'rule: cite `current` runs as evidence without re-executing; execute only checks whose evidence is stale, tampered, or absent.\n'

  printf '\n## review history (refs)\n'
  if [[ -n "$rev_rows" ]]; then
    while IFS=$'\t' read -r art rounds outcomes; do
      [[ -n "$art" ]] || continue
      [[ "$outcomes" == "-" ]] && outcomes=""
      if [[ "$rounds" -gt 0 ]]; then
        printf '%s: rounds=%s (%s) — seams feedback %s\n' "$art" "$rounds" "${outcomes//,/, }" "$art"
      else
        printf '%s: no review rounds recorded\n' "$art"
      fi
    done <<<"$rev_rows"
  else
    printf '(no artifacts)\n'
  fi

  printf '\n## reviewable diff\n'
  printf 'mode: %s — %s\n' "$SD_MODE" "$label"
  printf '\n--- stat ---\n%s\n' "$stat"
  printf '\n--- patch ---\n%s\n' "$patch"
}

# JSON rendering of the packet (schema seams.packet.v1). Reads the locals of
# cmd_diff_packet. Arrays are assembled as JSONL then collected, the patch is
# passed by temp file (load_str) so size never hits env limits; above
# SEAMS_PACKET_MAX_PATCH bytes (default 400000) the patch is by reference.
packet_emit_json() {
  local tmpd; tmpd="$(mktemp -d "${TMPDIR:-/tmp}/seams-packet.XXXXXX")" || die "failed to create packet workspace"
  local crit_json slots_json ev_json rev_json plan_json patch_ref="" has_patch=1
  local slot scope files check sha anc row run_id exitc started rslot integrity rbind currency cmdline art rounds outcomes

  : >"$tmpd/crit.jsonl"
  if [[ -n "$crit_tsv" ]]; then
    while IFS=$'\t' read -r slot scope files check; do
      [[ -n "$slot" ]] || continue
      SLOT="$slot" SCOPE="$scope" FILES="$files" CHECK="$check" \
        yq -n -o json -I0 '{"slot":strenv(SLOT),"scope":strenv(SCOPE),"files":strenv(FILES),"check":strenv(CHECK)}' >>"$tmpd/crit.jsonl"
    done <<<"$crit_tsv"
  fi

  : >"$tmpd/slots.jsonl"
  if [[ -n "$slots_tsv" ]]; then
    while IFS=$'\t' read -r slot sha anc row; do
      [[ -n "$slot" ]] || continue
      [[ "$sha" == "-" ]] && sha=""; [[ "$row" == "-" ]] && row=""
      SLOT="$slot" SHA="$sha" ANC="$anc" ROW="$row" \
        yq -n -o json -I0 '{"slot":strenv(SLOT),"sha":(strenv(SHA) | select(. != "") // null),"ancestry":strenv(ANC),"row":((strenv(ROW) | select(. != "" and . != "null") | split("\t") | {"slot":.[0],"scope":.[1],"files":.[2],"check":.[3]}) // null)}' >>"$tmpd/slots.jsonl"
    done <<<"$slots_tsv"
  fi

  : >"$tmpd/ev.jsonl"
  if [[ -n "$ev_rows" ]]; then
    while IFS=$'\t' read -r run_id exitc started rslot integrity rbind currency cmdline; do
      [[ -n "$run_id" ]] || continue
      [[ "$exitc" == "-" ]] && exitc=""; [[ "$started" == "-" ]] && started=""
      [[ "$rslot" == "-" ]] && rslot=""; [[ "$rbind" == "-" ]] && rbind=""
      [[ "$cmdline" == "-" ]] && cmdline=""
      RUN="$run_id" CMD="$cmdline" EXITC="$exitc" STARTED="$started" RSLOT="$rslot" INTEG="$integrity" RBIND="$rbind" CURR="$currency" \
        yq -n -o json -I0 '{"run_id":strenv(RUN),"command":(strenv(CMD) | select(. != "") // null),"exit":((strenv(EXITC) | select(. != "") | tonumber) // null),"started":(strenv(STARTED) | select(. != "") // null),"slot":(strenv(RSLOT) | select(. != "") // null),"integrity":strenv(INTEG),"binding":(strenv(RBIND) | select(. != "") // null),"currency":strenv(CURR)}' >>"$tmpd/ev.jsonl"
    done <<<"$ev_rows"
  fi

  : >"$tmpd/rev.jsonl"
  if [[ -n "$rev_rows" ]]; then
    while IFS=$'\t' read -r art rounds outcomes; do
      [[ -n "$art" ]] || continue
      [[ "$outcomes" == "-" ]] && outcomes=""
      ART="$art" ROUNDS="$rounds" OUTCOMES="$outcomes" \
        yq -n -o json -I0 '{"artifact":strenv(ART),"rounds":(strenv(ROUNDS) | tonumber),"outcomes":((strenv(OUTCOMES) | select(. != "") | split(",")) // []),"ref":("seams feedback " + strenv(ART))}' >>"$tmpd/rev.jsonl"
    done <<<"$rev_rows"
  fi

  # An empty JSONL file must collect to [] (yq ea sees one null document).
  collect_jsonl() { if [[ -s "$1" ]]; then yq ea -p json -o json -I0 '[.]' "$1" 2>/dev/null || printf '[]'; else printf '[]'; fi; }
  crit_json="$(collect_jsonl "$tmpd/crit.jsonl")"; [[ -n "$crit_json" ]] || crit_json='[]'
  slots_json="$(collect_jsonl "$tmpd/slots.jsonl")"; [[ -n "$slots_json" ]] || slots_json='[]'
  ev_json="$(collect_jsonl "$tmpd/ev.jsonl")"; [[ -n "$ev_json" ]] || ev_json='[]'
  rev_json="$(collect_jsonl "$tmpd/rev.jsonl")"; [[ -n "$rev_json" ]] || rev_json='[]'

  if [[ -n "$plan_rel" ]]; then
    plan_json="$(P="$plan_rel" D="$plan_digest" T="$plan_tier" CH="$plan_checklist" CRIT="$crit_json" \
      yq -n -o json -I0 '{"path":strenv(P),"digest":strenv(D),"tier":((strenv(T) | select(. != "") | tonumber) // null),"checklist_ids":((strenv(CH) | select(. != "") | split("\n")) // []),"criteria":(strenv(CRIT) | from_json)}')"
  else
    plan_json='null'
  fi

  printf '%s' "$patch" >"$tmpd/patch.txt"
  printf '%s' "$stat" >"$tmpd/stat.txt"
  local patch_bytes; patch_bytes="$(wc -c <"$tmpd/patch.txt" | tr -d ' ')"
  if [[ "$patch_bytes" -gt "${SEAMS_PACKET_MAX_PATCH:-400000}" ]]; then
    has_patch=0; patch_ref="seams diff $seam"
    : >"$tmpd/patch.txt"
  fi

  GEN="$gen" ISSUE="$issue" SEAM="$seam" SCHEME="$SEAMS_DIFF_BINDING_SCHEME" BHASH="$bhash" \
  MODE="$SD_MODE" BASEV="$SD_BASE" HEADV="$SD_HEAD" LABEL="$label" REPORT_REL="$report_rel" \
  PLAN_JSON="$plan_json" SLOTS_JSON="$slots_json" EV_JSON="$ev_json" REV_JSON="$rev_json" \
  STAT_FILE="$tmpd/stat.txt" PATCH_FILE="$tmpd/patch.txt" HAS_PATCH="$has_patch" PATCH_REF="$patch_ref" \
    yq -n -o json -I0 '{
      "schema":"seams.packet.v1",
      "generated_at":strenv(GEN),
      "issue":strenv(ISSUE),
      "seam":strenv(SEAM),
      "binding":{
        "scheme":strenv(SCHEME),
        "hash":(strenv(BHASH) | select(. != "") // null),
        "mode":strenv(MODE),
        "base":(strenv(BASEV) | select(. != "") // null),
        "head":(strenv(HEADV) | select(. != "") // null),
        "excludes":[".seams"]
      },
      "plan":(strenv(PLAN_JSON) | from_json),
      "report":(strenv(REPORT_REL) | select(. != "") // null),
      "slots":(strenv(SLOTS_JSON) | from_json),
      "evidence":(strenv(EV_JSON) | from_json),
      "reviews":(strenv(REV_JSON) | from_json),
      "diff":{
        "mode":strenv(MODE),
        "label":strenv(LABEL),
        "stat":load_str(strenv(STAT_FILE)),
        "patch":((load_str(strenv(PATCH_FILE)) | select(strenv(HAS_PATCH) == "1")) // null),
        "patch_ref":(strenv(PATCH_REF) | select(. != "") // null)
      }
    }'
  local rc=$?
  rm -rf "$tmpd"
  return "$rc"
}

# seams diff <seam_id | commit> [--packet [--json]] — full diff for a seam
# (resolved via its report commit) or any git ref. Uncommitted seam -> the
# staged diff. --packet emits the verification packet instead (see
# cmd_diff_packet); it requires a seam id, not a raw git ref.
cmd_diff() {
  local ref="" packet=0 json=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam)   ref="${2:-}"; shift 2 ;;
      --packet) packet=1; shift ;;
      --json)   json=1; shift ;;
      --agent)  shift 2 ;;
      -*) die "unknown diff option: $1" ;;
      *) [[ -z "$ref" ]] || die "diff takes exactly one seam id or ref"; ref="$1"; shift ;;
    esac
  done
  [[ -n "$ref" ]] || die "usage: seams diff <seam_id | commit> [--packet [--json]]"
  [[ "$json" == 0 || "$packet" == 1 ]] || die "--json requires --packet"
  local root; root="$(project_root)"; cd "$root"
  if [[ "$ref" =~ ^[0-9]{1,4}$ ]]; then
    local dir
    dir="$(artifact_dir "$root")"; [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
    seam_diff_resolve "$root" "$dir" "$ref" || die "no seam '$SD_SEAM' in ${dir#$root/}/"
    if [[ "$packet" == 1 ]]; then
      cmd_diff_packet "$root" "$dir" "$json"
      return 0
    fi
    case "$SD_MODE" in
      committed_cumulative)
        printf '# seam %s — cumulative diff %s^..%s (%s recorded slots + final commit)\n\n' "$SD_SEAM" "${SD_FIRST:0:9}" "${SD_COMMIT:0:9}" "$SD_K"
        git -C "$root" diff "$SD_FIRST^" "$SD_COMMIT" ;;
      committed)
        git -C "$root" show "$SD_COMMIT" ;;
      staged_cumulative)
        printf '# seam %s — mid-loop (c%s/c%s committed); cumulative diff (recorded slots + staged):\n\n' "$SD_SEAM" "$SD_K" "$SD_NSLOTS"
        git -C "$root" diff --cached "$SD_FIRST^" ;;
      staged)
        printf '# seam %s — not committed; staged diff:\n\n' "$SD_SEAM"
        git -C "$root" diff --cached ;;
    esac
  else
    [[ "$packet" == 0 ]] || die "--packet takes a seam id (1-4 digits), not a raw git ref"
    git -C "$root" show "$ref"
  fi
}

# ── Workflow-run breadcrumbs, run artifacts, fast-forward checks (#75 v1) ───
# R7 (records only): every workflow launch and completion leaves a breadcrumb
# in truth (.seams/<issue>/records/workflows.jsonl — see workflows_ledger for
# the D1 sibling-file rationale), and the run's returned JSON payload is
# copied INTO .seams (copy into truth, never reference out — per-machine
# harness dirs die with the laptop). R14: phase entry asks the ledger one
# cheap read-only question (`seams workflow ff`) instead of re-executing.

# Run ids name the run-artifact file, so they must be exactly one safe path
# component: leading alnum kills '.', '..' and option-like ids; the class has
# no '/' so traversal is unconstructible.
workflow_run_id_ok() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; }

# Parse a comma-separated phase list to a newline list on stdout; fail on
# empty lists, empty items, or items outside the phase-title character class.
workflow_phases_parse() {
  local csv="$1" item out=""
  local -a items=()
  IFS=',' read -r -a items <<<"$csv"
  [[ "${#items[@]}" -gt 0 ]] || return 1
  for item in "${items[@]}"; do
    item="${item#"${item%%[![:space:]]*}"}"; item="${item%"${item##*[![:space:]]}"}"
    [[ "$item" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._/-]*$ ]] || return 1
    out+="$item"$'\n'
  done
  printf '%s' "$out"
}

# Latest breadcrumb row (one-line JSON) for one run id + event; empty when absent.
workflow_row() {
  local lf="$1" run_id="$2" event="$3"
  [[ -n "$lf" && -f "$lf" ]] || return 0
  RID="$run_id" EV="$event" yq ea -p json -o json -I0 \
    '[.] | map(select(.run_id == strenv(RID) and .event == strenv(EV))) | reverse | .[0] | select(. != null)' \
    "$lf" 2>/dev/null || true
}

# seams workflow launched [--run-id <id>] --name <workflow> --phases <p1,p2,...>
# The flight plan at launch: {run id, workflow name, declared phases}. The
# run id is generated when omitted (same shape as seams verify run-ids) and
# echoed as `run_id:` so the launching agent can capture it. Idempotency
# mirrors `seams record`: an identical re-record is a restart-safe no-op; a
# conflicting breadcrumb for the same run id is rejected with exit 1.
workflow_launched() {
  local run_id="" name="" phases_csv=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --run-id) run_id="${2:-}"; shift 2 ;;
      --name)   name="${2:-}"; shift 2 ;;
      --phases) phases_csv="${2:-}"; shift 2 ;;
      --agent)  shift 2 ;;
      *) die "unknown workflow launched option: $1" ;;
    esac
  done
  [[ -n "$name" && -n "$phases_csv" ]] || die "usage: seams workflow launched [--run-id <id>] --name <workflow> --phases <p1,p2,...>"
  [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "workflow name must be one safe token like seam-t2 (got '$name')"
  local phases
  phases="$(workflow_phases_parse "$phases_csv")" || die "--phases takes a non-empty comma-separated list of declared phase titles (got '$phases_csv')"
  local root dir lf issue
  root="$(project_root)"; dir="$(artifact_dir "$root")"
  [[ -n "$dir" ]] || die "no issue configured; run 'seams setup' first"
  issue="$(seams_issue "$root")"; lf="$(workflows_ledger "$root")"
  [[ -n "$run_id" ]] || run_id="wf-${name}-$(date -u +%Y%m%dT%H%M%SZ)-$(printf '%04x' "$((RANDOM % 65536))")"
  workflow_run_id_ok "$run_id" || die "run id must be one safe path component matching [A-Za-z0-9][A-Za-z0-9._-]* (got '$run_id')"
  local prev prev_key new_key
  prev="$(workflow_row "$lf" "$run_id" launched)"
  if [[ -n "$prev" ]]; then
    prev_key="$(printf '%s' "$prev" | yq -p json -o json -I0 '[.workflow, .phases]' 2>/dev/null || true)"
    new_key="$(NAME="$name" PH="$phases" yq -n -o json -I0 '[strenv(NAME), (strenv(PH) | split("\n") | map(select(. != "")))]')"
    if [[ "$prev_key" == "$new_key" ]]; then
      printf 'already recorded: workflow launched %s\n' "$run_id"
      printf 'run_id: %s\n' "$run_id"
      return 0
    fi
    {
      printf '[seams] ERROR: a conflicting launch breadcrumb is already recorded for run '\''%s'\''.\n' "$run_id"
      printf 'recorded:  %s\n' "$prev_key"
      printf 'attempted: %s\n' "$new_key"
      printf 'a relaunch is a NEW run: launch under a fresh run id (omit --run-id to generate one)\n'
    } >&2
    exit 1
  fi
  mkdir -p "$(dirname "$lf")"
  ISSUE="$issue" RID="$run_id" NAME="$name" PH="$phases" TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    yq -n -o json -I0 '{"schema_version":1,"issue":strenv(ISSUE),"event":"launched","run_id":strenv(RID),"workflow":strenv(NAME),"phases":(strenv(PH) | split("\n") | map(select(. != ""))),"recorded_at":strenv(TS)}' >> "$lf" \
    || die "failed to append workflow breadcrumb"
  printf 'recorded: workflow launched %s (%s)\n' "$run_id" "$name"
  printf 'run_id: %s\n' "$run_id"
  printf 'breadcrumb: %s\n' "${lf#"$root"/}"
}

# Copy a run's returned JSON payload into truth. Refuses path traversal (the
# run id is a validated single path component), non-files, and non-JSON-object
# payloads. Atomic write; overwrite of the same run's artifact is idempotent
# by design (the artifact is a copy, not a ledger). Sets WF_RESULT_REL.
WF_RESULT_REL=""
workflow_result_copy() {
  local root="$1" dir="$2" run_id="$3" src="$4" content=""
  if [[ "$src" == "-" ]]; then
    content="$(cat)"
  else
    [[ -f "$src" && ! -L "$src" ]] || die "result must be a regular non-symlink file (or '-' for stdin): $src"
    content="$(cat "$src")"
  fi
  [[ -n "$content" ]] || die "result payload is empty"
  [[ "$(printf '%s' "$content" | yq -p json -oy 'tag' 2>/dev/null)" == '!!map' ]] \
    || die "result payload must be a single JSON object (the workflow's returned structured payload)"
  local out="$dir/records/workflows/$run_id.json"
  mkdir -p "$dir/records/workflows"
  { printf '%s\n' "$content" > "$out.tmp" && mv "$out.tmp" "$out"; } || die "failed to write $out"
  WF_RESULT_REL="${out#"$root"/}"
}

# seams workflow result --run-id <id> <payload.json | ->
workflow_result() {
  local run_id="" src=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --run-id) run_id="${2:-}"; shift 2 ;;
      --agent)  shift 2 ;;
      -) [[ -z "$src" ]] || die "result takes exactly one payload file (or '-')"; src="-"; shift ;;
      -*) die "unknown workflow result option: $1" ;;
      *) [[ -z "$src" ]] || die "result takes exactly one payload file (or '-')"; src="$1"; shift ;;
    esac
  done
  [[ -n "$run_id" && -n "$src" ]] || die "usage: seams workflow result --run-id <id> <payload.json | ->"
  workflow_run_id_ok "$run_id" || die "run id must be one safe path component matching [A-Za-z0-9][A-Za-z0-9._-]* (got '$run_id')"
  local root dir lf
  root="$(project_root)"; dir="$(artifact_dir "$root")"
  [[ -n "$dir" ]] || die "no issue configured; run 'seams setup' first"
  lf="$(workflows_ledger "$root")"
  [[ -n "$(workflow_row "$lf" "$run_id" launched)" ]] \
    || die "no launch breadcrumb for run '$run_id' — record 'seams workflow launched' first"
  workflow_result_copy "$root" "$dir" "$run_id" "$src"
  printf 'artifact: %s\n' "$WF_RESULT_REL"
}

# seams workflow completed --run-id <id> --status <s> [--phases-completed <csv>]
#   [--phases-skipped <csv>] [--result <payload.json | ->]
# The completion/divergence breadcrumb: exit status, phases completed vs
# skipped (fast-forwarded), phases the run never entered (declared − seen),
# and the run-artifact reference. Divergence = any missing phase or any
# non-gate-ready exit — plan-vs-actual is reflection data (R7). Skips are
# NOT divergence: a fast-forward skip is the R14 relaunch working as designed
# (and e.g. a Fix phase with zero blockers legitimately skips); flagging them
# would bury the R7 "chronic divergence = workflow definition smell" signal
# in by-design noise. phases_skipped stays in the breadcrumb for visibility.
workflow_completed() {
  local run_id="" status="" done_csv="" skip_csv="" result_src=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --run-id) run_id="${2:-}"; shift 2 ;;
      --status) status="${2:-}"; shift 2 ;;
      --phases-completed) done_csv="${2:-}"; shift 2 ;;
      --phases-skipped)   skip_csv="${2:-}"; shift 2 ;;
      --result) result_src="${2:-}"; shift 2 ;;
      --agent)  shift 2 ;;
      *) die "unknown workflow completed option: $1" ;;
    esac
  done
  [[ -n "$run_id" && -n "$status" ]] || die "usage: seams workflow completed --run-id <id> --status <gate-ready|escalation|budget-blown|aborted> [--phases-completed <csv>] [--phases-skipped <csv>] [--result <payload.json | ->]"
  case "$status" in gate-ready|escalation|budget-blown|aborted) ;; *) die "--status must be gate-ready|escalation|budget-blown|aborted (got '$status')" ;; esac
  workflow_run_id_ok "$run_id" || die "run id must be one safe path component matching [A-Za-z0-9][A-Za-z0-9._-]* (got '$run_id')"
  local root dir lf issue launched
  root="$(project_root)"; dir="$(artifact_dir "$root")"
  [[ -n "$dir" ]] || die "no issue configured; run 'seams setup' first"
  issue="$(seams_issue "$root")"; lf="$(workflows_ledger "$root")"
  launched="$(workflow_row "$lf" "$run_id" launched)"
  [[ -n "$launched" ]] || die "no launch breadcrumb for run '$run_id' — a completion breadcrumb needs its launch (seams workflow launched)"
  local done_list="" skip_list=""
  if [[ -n "$done_csv" ]]; then
    done_list="$(workflow_phases_parse "$done_csv")" || die "--phases-completed takes a comma-separated list of phase titles (got '$done_csv')"
  fi
  if [[ -n "$skip_csv" ]]; then
    skip_list="$(workflow_phases_parse "$skip_csv")" || die "--phases-skipped takes a comma-separated list of phase titles (got '$skip_csv')"
  fi
  WF_RESULT_REL=""
  if [[ -n "$result_src" ]]; then
    workflow_result_copy "$root" "$dir" "$run_id" "$result_src"
  elif [[ -f "$dir/records/workflows/$run_id.json" ]]; then
    WF_RESULT_REL="${dir#"$root"/}/records/workflows/$run_id.json"
  fi
  # Declared − (completed ∪ skipped): phases the run never entered.
  local missing divergence=false
  missing="$(printf '%s' "$launched" | DONE="$done_list" SKIP="$skip_list" yq -p json -oy -r \
    '.phases - ((strenv(DONE) | split("\n")) + (strenv(SKIP) | split("\n"))) | .[]' 2>/dev/null || true)"
  [[ -n "$missing" || "$status" != "gate-ready" ]] && divergence=true
  local prev prev_key new_key
  prev="$(workflow_row "$lf" "$run_id" completed)"
  new_key="$(ST="$status" DONE="$done_list" SKIP="$skip_list" yq -n -o json -I0 \
    '[strenv(ST), (strenv(DONE) | split("\n") | map(select(. != ""))), (strenv(SKIP) | split("\n") | map(select(. != "")))]')"
  if [[ -n "$prev" ]]; then
    prev_key="$(printf '%s' "$prev" | yq -p json -o json -I0 '[.status, .phases_completed, .phases_skipped]' 2>/dev/null || true)"
    if [[ "$prev_key" == "$new_key" ]]; then
      printf 'already recorded: workflow completed %s\n' "$run_id"
      return 0
    fi
    {
      printf '[seams] ERROR: a conflicting completion breadcrumb is already recorded for run '\''%s'\''.\n' "$run_id"
      printf 'recorded:  %s\n' "$prev_key"
      printf 'attempted: %s\n' "$new_key"
      printf 'runs end once; a relaunch is a NEW run with its own launch breadcrumb\n'
    } >&2
    exit 1
  fi
  ISSUE="$issue" RID="$run_id" WF="$(printf '%s' "$launched" | yq -p json -oy -r '.workflow // ""')" \
  ST="$status" DONE="$done_list" SKIP="$skip_list" MISS="$missing" DIV="$divergence" ART="$WF_RESULT_REL" \
  TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    yq -n -o json -I0 '{"schema_version":1,"issue":strenv(ISSUE),"event":"completed","run_id":strenv(RID),"workflow":strenv(WF),"status":strenv(ST),"phases_completed":(strenv(DONE) | split("\n") | map(select(. != ""))),"phases_skipped":(strenv(SKIP) | split("\n") | map(select(. != ""))),"phases_missing":(strenv(MISS) | split("\n") | map(select(. != ""))),"divergence":(strenv(DIV) == "true"),"artifact":(strenv(ART) | select(. != "") // null),"recorded_at":strenv(TS)}' >> "$lf" \
    || die "failed to append workflow breadcrumb"
  printf 'recorded: workflow completed %s (%s)\n' "$run_id" "$status"
  printf 'divergence: %s\n' "$divergence"
  [[ -n "$WF_RESULT_REL" ]] && printf 'artifact: %s\n' "$WF_RESULT_REL"
  printf 'breadcrumb: %s\n' "${lf#"$root"/}"
  return 0
}

# The R14 currency map: which durable stages prove a phase kind already done
# AND current. The stage machine is the single authority — e.g. report_review
# is only reachable while the implementation's verified record covers the
# current tree, so reaching it proves implement/verify currency without
# recomputing any hash here.
ff_phase_current() {
  local phase="$1" stage="$2"
  case "$phase" in
    implement|verify)
      case "$stage" in
        report_write|report_review|report_revision|report_human_review|report_human_blocked|commit|commit_reconcile|handoff|complete) return 0 ;;
      esac ;;
    report)
      case "$stage" in
        report_review|report_human_review|report_human_blocked|commit|commit_reconcile|handoff|complete) return 0 ;;
      esac ;;
    review)
      case "$stage" in commit|commit_reconcile|handoff|complete) return 0 ;; esac ;;
    handoff)
      [[ "$stage" == complete ]] && return 0 ;;
  esac
  return 1
}

# seams workflow ff --seam <id> --phase <implement|verify|report|review|handoff>
# The phase-entry fast-forward check (R14): one cheap read-only call answering
# "is this phase already recorded AND current against the binding hash?" with
# stable one-line JSON (schema seams.workflow-ff.v1). fast_forward=true ⇔ the
# workflow phase must cite, not re-execute. Always exit 0 on an answer.
workflow_ff() {
  local seam="" phase=""
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --seam)  seam="${2:-}"; shift 2 ;;
      --phase) phase="${2:-}"; shift 2 ;;
      --agent) shift 2 ;;
      *) die "unknown workflow ff option: $1" ;;
    esac
  done
  [[ -n "$seam" && -n "$phase" ]] || die "usage: seams workflow ff --seam <id> --phase <implement|verify|report|review|handoff>"
  case "$phase" in implement|verify|report|review|handoff) ;; *) die "--phase must be implement|verify|report|review|handoff (got '$phase')" ;; esac
  local root dir issue
  root="$(project_root)"; cd "$root"
  dir="$(artifact_dir "$root")"; [[ -n "$dir" && -d "$dir" ]] || die "no artifact folder (run from a set-up checkout)"
  issue="$(seams_issue "$root")"
  [[ "$seam" =~ ^[0-9]+$ ]] || die "--seam takes a numeric seam id (got '$seam')"
  printf -v seam '%04d' "$((10#$seam))"
  local sfile pfile rfile srel="" prel="" rrel="" focus=""
  sfile="$(seam_scope_file "$dir" "$seam")"; pfile="$(seam_plan_file "$dir" "$seam")"; rfile="$(seam_report_file "$dir" "$seam")"
  [[ -n "$sfile" ]] && ! artifact_superseded_rel "$root" "${sfile#"$root"/}" && srel="${sfile#"$root"/}"
  [[ -n "$pfile" ]] && ! artifact_superseded_rel "$root" "${pfile#"$root"/}" && prel="${pfile#"$root"/}"
  [[ -n "$rfile" ]] && ! artifact_superseded_rel "$root" "${rfile#"$root"/}" && rrel="${rfile#"$root"/}"
  focus="${rrel:-${prel:-$srel}}"
  [[ -n "$focus" ]] || die "no seam '$seam' in ${dir#"$root"/}/"
  artifact_stage "$root" "$focus"
  # Recorded facts: one pass over the ledger rows for this seam's artifacts.
  # 'recorded' is existence (even stale); 'current' is stage-derived currency.
  local recorded=0 art record outcome rest
  load_ledger "$root"
  if [[ -n "$LEDGER_TSV" ]]; then
    while IFS=$'\t' read -r art record outcome rest; do
      [[ -n "$art" ]] || continue
      [[ "$art" == "$srel" || "$art" == "$prel" || "$art" == "$rrel" ]] || continue
      case "$phase" in
        implement) [[ "$record" == implementation ]] && recorded=1 ;;
        verify)    [[ "$record" == implementation && "$outcome" == verified ]] && recorded=1 ;;
        review)    [[ "$record" == report_review ]] && recorded=1 ;;
        handoff)   [[ "$record" == handoff && "$outcome" == complete ]] && recorded=1 ;;
      esac
    done <<<"$LEDGER_TSV"
  fi
  [[ "$phase" == report && -n "$rrel" ]] && recorded=1
  local current=0 ff=0 citation="" vcite=""
  ff_phase_current "$phase" "$STAGE" && current=1
  [[ "$recorded" == 1 && "$current" == 1 ]] && ff=1
  if [[ "$ff" == 1 ]]; then
    case "$phase" in
      implement|verify)
        vcite="$(seam_verified_citation "$root" "${prel:-$srel}" "$rrel")"
        if [[ -n "$vcite" ]]; then citation="verify run $vcite (tree-current)"
        else citation="implementation verified, current at stage $STAGE"; fi ;;
      report) citation="$rrel" ;;
      review) citation="report_review ${LC_REVIEW:-approved} on $focus (binding-current)" ;;
      handoff) citation="handoff complete${LC_COMMIT_SHA:+ (commit ${LC_COMMIT_SHA:0:9})}" ;;
    esac
  fi
  ISSUE="$issue" SEAM="$seam" PHASE="$phase" ART="$focus" STG="$STAGE" \
  REC="$recorded" CUR="$current" FF="$ff" CIT="$citation" \
    yq -n -o json -I0 '{"schema":"seams.workflow-ff.v1","issue":strenv(ISSUE),"seam":strenv(SEAM),"phase":strenv(PHASE),"artifact":strenv(ART),"stage":strenv(STG),"recorded":(strenv(REC) == "1"),"current":(strenv(CUR) == "1"),"fast_forward":(strenv(FF) == "1"),"citation":(strenv(CIT) | select(. != "") // null)}'
  return 0
}

cmd_workflow() {
  local sub="${1:-}"
  case "$sub" in
    launched)  shift; workflow_launched "$@" ;;
    completed) shift; workflow_completed "$@" ;;
    result)    shift; workflow_result "$@" ;;
    ff)        shift; workflow_ff "$@" ;;
    ''|-h|--help)
      cat <<'WFUSAGE'
seams workflow — workflow-run breadcrumbs, run artifacts, fast-forward checks (#75 v1)
  seams workflow launched [--run-id <id>] --name <workflow> --phases <p1,p2,...>
      Append the launch breadcrumb (flight plan: run id, workflow name,
      declared phases) to .seams/<issue>/records/workflows.jsonl. Prints the
      run_id (generated when omitted). Identical re-record = no-op; a
      conflicting breadcrumb for the same run id = exit 1.
  seams workflow result --run-id <id> <payload.json | ->
      Copy the run's returned JSON payload into truth at
      .seams/<issue>/records/workflows/<run-id>.json (rejects traversal-shaped
      run ids and non-JSON payloads; requires the launch breadcrumb).
  seams workflow completed --run-id <id> --status <gate-ready|escalation|budget-blown|aborted>
      [--phases-completed <csv>] [--phases-skipped <csv>] [--result <payload.json | ->]
      Append the completion/divergence breadcrumb: status, phases completed vs
      skipped (fast-forwarded), phases never entered (declared − seen), and
      the run-artifact reference.
  seams workflow ff --seam <id> --phase <implement|verify|report|review|handoff>
      Read-only R14 phase-entry check: is this phase already recorded AND
      current against the binding hash? One stable JSON line
      (seams.workflow-ff.v1); fast_forward=true means cite, don't re-execute.
WFUSAGE
      ;;
    *) die "unknown workflow subcommand '$sub' (launched|completed|result|ff)" ;;
  esac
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
  [[ -n "$key" ]] || die "usage: seams set <key> <value>   (key: plan|done|issue|branch_prefix|workflow|rebuild|daemon)"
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
      yq -p toml -o toml -i ".seams.done = $b" "$cf"; log "done = $b"
      # Session wrap-up: one full usage sweep so the reflection corpus is
      # complete even if incremental collects were missed along the way.
      if [[ "$b" == "true" ]]; then
        LOG_TERMINAL_EMITTED=1
        ( usage_collect "$root" 1 1 ) 2>/dev/null || true
        run_hooks session_done "$root"
        emit_hooks_feedback
      elif daemon_allowed "$root"; then
        # Explicit reopening is ordered and high-resolution; do not rely on the
        # rounded command-log timestamp to reopen a lane in the same second.
        local reopen_snapshot
        reopen_snapshot="$(daemon_snapshot "$root")"
        daemon_publish state "$root" session_start "" "$reopen_snapshot" sync || true
      fi ;;
    issue)
      [[ -n "$val" ]] || die "usage: seams set issue <value>"
      [[ "$val" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "$val" != "." && "$val" != ".." ]] || die "issue must be one safe path component"
      val="$val" yq -p toml -o toml -i '.seams.issue = strenv(val)' "$cf"; log "issue = $val" ;;
    branch_prefix)
      [[ -n "$val" ]] || die "usage: seams set branch_prefix <value>"
      val="$val" yq -p toml -o toml -i '.seams.branch_prefix = strenv(val)' "$cf"; log "branch_prefix = $val" ;;
    workflow)
      [[ -n "$val" ]] || die "usage: seams set workflow <value>"
      case "$val" in spike-first|master-plan-first|existing-plan) ;; *) die "workflow must be spike-first|master-plan-first|existing-plan (got: $val)" ;; esac
      val="$val" yq -p toml -o toml -i '.seams.workflow = strenv(val)' "$cf"; log "workflow = $val" ;;
    rebuild)
      local rb
      case "$(printf '%s' "${val:-true}" | tr '[:upper:]' '[:lower:]')" in
        true|1|yes) rb=true ;;
        false|0|no) rb=false ;;
        *) die "rebuild must be true/false (got: $val)" ;;
      esac
      yq -p toml -o toml -i ".seams.rebuild = $rb" "$cf"; log "rebuild = $rb (agent prompts re-bake automatically on every 'seams state' while true)" ;;
    daemon)
      local db
      case "$(printf '%s' "${val:-true}" | tr '[:upper:]' '[:lower:]')" in
        true|1|yes|on) db=true ;;
        false|0|no|off) db=false ;;
        *) die "daemon must be true/false (got: $val)" ;;
      esac
      yq -p toml -o toml -i ".seams.daemon = $db" "$cf"; log "daemon = $db" ;;
    *) die "unknown key '$key' (allowed: plan, done, issue, branch_prefix, workflow, rebuild, daemon)" ;;
  esac
}

# seams get <key> — read one seams.toml field (read counterpart to set).
cmd_get() {
  local key="${1:-}"; [[ -n "$key" ]] || die "usage: seams get <key>"
  local cf; cf="$(project_root)/.seams/seams.toml"
  [[ -f "$cf" ]] || die "no .seams/seams.toml"
  yq -p toml -oy -r ".seams.${key} // \"\"" "$cf" 2>/dev/null || true
}

# ── Session hints (CH-015 / CH-016 / GH-64) ──────────────────────────────────
# hints[] in seams.toml: steering notes injected as <user-message> tags into
# every coordinator start. Unlike ledger records, hints are steering, not
# evidence — not append-only, not ledger-tracked; the manager may hard-delete
# them (git log seams.toml keeps history).
#
# GH-64 formalizes the lifecycle: hints are a STAGING BUFFER, not a
# destination. `seams hint add` (the refiner's lane) enforces the one-line
# `trigger condition -> what to do differently` format and a hard per-project
# cap; an add past the cap FAILS until the caller merges or evicts. The mining
# pass (`seams mine`) graduates recurring hints/findings into template or lint
# changes upstream and deletes the source hint on promotion.
read_hints() {
  local cf="$1/.seams/seams.toml"
  [[ -f "$cf" ]] || return 0
  yq -p toml -oy -r '.seams.hints[]?' "$cf" 2>/dev/null || true
}

hint_append() {
  local root="$1" text="$2" cf="$root/.seams/seams.toml"
  [[ -f "$cf" ]] || die "no .seams/seams.toml here; run 'seams' (or 'seams setup') first"
  val="$text" yq -p toml -o toml -i '.seams.hints += [strenv(val)]' "$cf"
}

# Hard cap on hints per project (GH-64 bloat guard). Default 12, configurable
# via .seams/seams.toml `hints_cap`, clamped to the normative 10-15 window's
# ceiling (15) so no config value can reopen unbounded accumulation.
hints_cap() {
  local cf="$1/.seams/seams.toml" cap
  cap="$(yq -p toml -oy -r '.seams.hints_cap // ""' "$cf" 2>/dev/null || true)"
  case "$cap" in ''|*[!0-9]*) cap=12 ;; esac
  (( cap < 1 )) && cap=1
  (( cap > 15 )) && cap=15
  printf '%s' "$cap"
}

hint_count() { read_hints "$1" | grep -c . || true; }

# One hint per line, one line per hint. Strict mode (seams hint add / merge —
# the automated refiner lane) additionally requires the trigger->action arrow.
hint_check_text() {
  local text="$1" strict="${2:-0}"
  [[ -n "$text" ]] || die "hint text must be non-empty"
  case "$text" in *$'\n'*) die "hints are one line each: 'trigger condition -> what to do differently'" ;; esac
  if [[ "$strict" == 1 ]] && ! [[ "$text" == *"->"* || "$text" == *"→"* ]]; then
    die "hint format is 'trigger condition -> what to do differently' (missing '->' separator)"
  fi
}

hint_enforce_cap() {
  local root="$1" cap n
  cap="$(hints_cap "$root")"; n="$(hint_count "$root")"
  (( n < cap )) || die "hint cap reached ($n/$cap) — hints are a staging buffer, not a destination. Merge overlapping hints (seams hint merge <n> <n> --into \"...\") or evict one (seams hint rm <n>) first; a recurring hint should graduate upstream via the mining pass (seams mine), which deletes it on promotion."
}

# Rewrite the whole hints[] array (rm/merge). Positional args after root are
# the surviving hints, in order.
hint_write_all() {
  local root="$1" cf h; shift; cf="$root/.seams/seams.toml"
  [[ -f "$cf" ]] || die "no .seams/seams.toml here; run 'seams' (or 'seams setup') first"
  yq -p toml -o toml -i 'del(.seams.hints)' "$cf"
  for h in "$@"; do
    val="$h" yq -p toml -o toml -i '.seams.hints += [strenv(val)]' "$cf"
  done
}

# Interactive manager: numbered list; a number toggles its removal mark,
# 'a' adds a hint inline, enter applies (hard-deletes marked), 'q' cancels
# with zero changes to the file. Mark-then-apply: nothing mutates until enter.
hint_manager() {
  local root="$1" cf="$root/.seams/seams.toml"
  [[ -f "$cf" ]] || die "no .seams/seams.toml here; run 'seams' (or 'seams setup') first"
  local -a hints=() marked=()
  local line reply tok idx i kept=0 dirty=0
  while IFS= read -r line; do [[ -n "$line" ]] && { hints+=("$line"); marked+=(0); }; done < <(read_hints "$root")
  while :; do
    {
      printf '\nSession hints (%s):\n' "${#hints[@]}"
      if [[ "${#hints[@]}" -eq 0 ]]; then
        printf '  (none yet)\n'
      else
        for ((i = 0; i < ${#hints[@]}; i++)); do
          if [[ "${marked[i]}" == 1 ]]; then printf '  %2d. [remove] %s\n' "$((i + 1))" "${hints[i]}"
          else printf '  %2d. %s\n' "$((i + 1))" "${hints[i]}"; fi
        done
      fi
      printf '\n[number] toggle removal · a add · enter apply · q cancel > '
    } >&2
    IFS= read -r reply || reply="q"
    case "$reply" in
      q|Q) log "cancelled; hints unchanged"; return 0 ;;
      a|A)
        printf 'New hint: ' >&2
        IFS= read -r line || line=""
        line="${line#"${line%%[![:space:]]*}"}"; line="${line%"${line##*[![:space:]]}"}"
        [[ -n "$line" ]] && { hints+=("$line"); marked+=(0); dirty=1; } ;;
      "")
        # Apply: rewrite the array without the marked hints, in order.
        for ((i = 0; i < ${#hints[@]}; i++)); do [[ "${marked[i]}" == 1 ]] && dirty=1; done
        if [[ "$dirty" == 0 ]]; then log "no changes"; return 0; fi
        yq -p toml -o toml -i 'del(.seams.hints)' "$cf"
        for ((i = 0; i < ${#hints[@]}; i++)); do
          [[ "${marked[i]}" == 1 ]] && continue
          val="${hints[i]}" yq -p toml -o toml -i '.seams.hints += [strenv(val)]' "$cf"
          kept=$((kept + 1))
        done
        log "applied: $kept hint(s) kept"
        return 0 ;;
      *)
        for tok in $reply; do
          case "$tok" in
            *[!0-9]*) log "unrecognised: $tok" ;;
            *)
              idx=$((10#$tok - 1))
              if [[ "$idx" -ge 0 && "$idx" -lt "${#hints[@]}" ]]; then
                if [[ "${marked[idx]}" == 1 ]]; then marked[idx]=0; else marked[idx]=1; fi
              else log "no hint number $tok"; fi ;;
          esac
        done ;;
    esac
  done
}

# seams hint [add|list|rm|merge] — the GH-64 hint lifecycle — or, with a bare
# quoted text / no argument, the legacy append / interactive manager.
cmd_hint() {
  local root sub="" text="" n cap
  case "${1:-}" in add|list|rm|merge) sub="$1"; shift ;; esac
  root="$(project_root)"
  case "$sub" in
    add)
      [[ "${1:-}" != "-h" && "${1:-}" != "--help" ]] || { cmd_hint --help; return 0; }
      [[ "$#" -eq 1 ]] || die "usage: seams hint add \"trigger condition -> what to do differently\""
      text="$1"
      hint_check_text "$text" 1
      hint_enforce_cap "$root"
      hint_append "$root" "$text"
      n="$(hint_count "$root")"; cap="$(hints_cap "$root")"
      log "hint added ($n/$cap); hints are injected at every coordinator start and deleted when the mining pass promotes them upstream"
      return 0 ;;
    list)
      local as_json=0 i=1 line
      case "${1:-}" in --json) as_json=1 ;; '') ;; *) die "usage: seams hint list [--json]" ;; esac
      n="$(hint_count "$root")"; cap="$(hints_cap "$root")"
      if [[ "$as_json" == 1 ]]; then
        local items="[]"
        while IFS= read -r line; do
          [[ -n "$line" ]] || continue
          items="$(printf '%s' "$items" | I="$i" T="$line" yq -p json -o json -I0 '. + [{"n": (env(I)), "text": strenv(T)}]')"
          i=$((i + 1))
        done < <(read_hints "$root")
        ITEMS="$items" N="$n" CAP="$cap" yq -n -o json -I0 \
          '{"schema":"seams.hints.v1","count":env(N),"cap":env(CAP),"hints":(strenv(ITEMS) | from_json)}'
        return 0
      fi
      printf 'hints: %s/%s (cap enforced on `seams hint add`)\n' "$n" "$cap"
      while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        printf '%3d. %s\n' "$i" "$line"; i=$((i + 1))
      done < <(read_hints "$root")
      return 0 ;;
    rm)
      [[ "$#" -ge 1 ]] || die "usage: seams hint rm <n> [<n>...]"
      local -a hints=() keep=() drop=()
      local idx tok line kept=0
      while IFS= read -r line; do [[ -n "$line" ]] && hints+=("$line"); done < <(read_hints "$root")
      for tok in "$@"; do
        [[ "$tok" =~ ^[0-9]+$ ]] || die "hint rm takes 1-based hint numbers (got '$tok')"
        idx=$((10#$tok))
        (( idx >= 1 && idx <= ${#hints[@]} )) || die "no hint number $tok (have ${#hints[@]})"
        drop+=("$idx")
      done
      for ((idx = 1; idx <= ${#hints[@]}; idx++)); do
        local marked=0
        for tok in "${drop[@]}"; do [[ "$tok" == "$idx" ]] && marked=1; done
        if [[ "$marked" == 0 ]]; then keep+=("${hints[idx-1]}"); else kept=$((kept + 1)); fi
      done
      hint_write_all "$root" ${keep[@]+"${keep[@]}"}
      log "removed $kept hint(s); ${#keep[@]} remain"
      return 0 ;;
    merge)
      # merge >=2 hints into one replacement line: the eviction valve that
      # makes the hard cap workable. Net count strictly decreases.
      local -a hints=() keep=() picks=()
      local into="" idx tok line
      while [[ "$#" -gt 0 ]]; do
        case "$1" in
          --into) into="${2:-}"; shift 2 ;;
          --into=*) into="${1#--into=}"; shift ;;
          -*) die "unknown hint merge option: $1" ;;
          *) picks+=("$1"); shift ;;
        esac
      done
      [[ "${#picks[@]}" -ge 2 && -n "$into" ]] || die "usage: seams hint merge <n> <n> [<n>...] --into \"trigger condition -> what to do differently\""
      hint_check_text "$into" 1
      while IFS= read -r line; do [[ -n "$line" ]] && hints+=("$line"); done < <(read_hints "$root")
      for tok in "${picks[@]}"; do
        [[ "$tok" =~ ^[0-9]+$ ]] || die "hint merge takes 1-based hint numbers (got '$tok')"
        idx=$((10#$tok))
        (( idx >= 1 && idx <= ${#hints[@]} )) || die "no hint number $tok (have ${#hints[@]})"
      done
      for ((idx = 1; idx <= ${#hints[@]}; idx++)); do
        local marked=0
        for tok in "${picks[@]}"; do [[ "$((10#$tok))" == "$idx" ]] && marked=1; done
        [[ "$marked" == 0 ]] && keep+=("${hints[idx-1]}")
      done
      keep+=("$into")
      hint_write_all "$root" "${keep[@]}"
      log "merged ${#picks[@]} hint(s) into one; ${#keep[@]}/$(hints_cap "$root") total"
      return 0 ;;
  esac
  # Legacy surfaces: bare text appends (user steering — no arrow required, cap
  # still binds), no argument opens the interactive manager.
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      -h|--help)
        cat <<'USAGE'
Usage:
  seams hint add "trigger condition -> what to do differently"
                      append one refiner hint (one line, arrow required;
                      FAILS at the hard cap until you merge or evict)
  seams hint list [--json]
                      numbered hints + count/cap
  seams hint rm <n> [<n>...]
                      evict hints by number
  seams hint merge <n> <n> [...] --into "trigger -> action"
                      replace overlapping hints with one line (net decrease)
  seams hint "text"   legacy append (user steering; cap still enforced)
  seams hint          interactive manager: list, add, mark for removal, apply

Hints are injected as <user-message> tags at every coordinator start — a
durable way to narrow scope, add context, or correct assumptions. Later
hints appear lower in the injected block and take precedence. Hints are a
staging buffer: `seams mine` promotes recurring ones upstream and deletes
them on promotion (GH-64).
USAGE
        return 0 ;;
      -*) die "unknown hint option: $1" ;;
      *) [[ -z "$text" ]] || die "hint takes exactly one quoted text argument"; text="$1"; shift ;;
    esac
  done
  if [[ -n "$text" ]]; then
    hint_check_text "$text" 0
    hint_enforce_cap "$root"
    hint_append "$root" "$text"
    n="$(hint_count "$root")"; cap="$(hints_cap "$root")"
    log "hint added ($n/$cap); hints are injected at every coordinator start"
    return 0
  fi
  hint_manager "$root"
}

# ── Reflect & refine (GH-64): reflection packet, mining pass, promotions ─────
# The learning loop's deterministic substrate. `seams reflect` compiles the
# ledger/usage telemetry a seam already produced into one machine-readable
# packet (the seam-reflector agent's ONLY legal input — never narrative
# impressions). `seams mine` is the periodic pass over hints + ledger + usage:
# a review finding recurring across >=2 artifacts is presumptively a
# template/lint defect; `--promote` records it in .seams/promotions.jsonl,
# marks the class illegal as a review finding, and deletes matching hints in
# the same change (hints are a staging buffer). The actual template/lint fix
# always lands upstream via a reviewed PR — never autonomously.

# ISO-8601 UTC (the ledger's recorded_at format) -> epoch seconds. BSD and
# GNU date fallbacks; empty output when unparseable (callers treat timing as
# optional telemetry).
iso_epoch() {
  local ts="$1"
  [[ -n "$ts" ]] || return 0
  if date -u -j -f '%Y-%m-%dT%H:%M:%SZ' "$ts" +%s 2>/dev/null; then return 0; fi
  date -u -d "$ts" +%s 2>/dev/null || true
  return 0
}

# Normalize free-prose finding text into a recurrence key: lowercase, strip
# severity/charter tags and list numbering, collapse everything non-alphanumeric.
# Deliberately coarse — recurrence detection wants "same finding, reworded
# punctuation" to collide, and promotion match stays advisory at record time.
finding_norm() {
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' | tr '\n' ' ' \
    | sed -E 's/\[[a-z]+\]//g; s/(^|[[:space:]])[0-9]+[.)][[:space:]]+/ /g; s/[^a-z0-9]+/ /g' \
    | tr -s ' ' | sed -E 's/^ +//; s/ +$//'
}

finding_key() { printf '%s' "$1" | sha256_stdin | cut -c1-12; }

# Promotions live at the PROJECT level (they span issues): one JSON line per
# promoted finding class, append-only.
promotions_file() { printf '%s/.seams/promotions.jsonl' "$1"; }

# TSV rows: key <TAB> normalized-text <TAB> fix. Empty when no promotions.
promotions_rows() {
  local pf; pf="$(promotions_file "$1")"
  [[ -f "$pf" ]] || return 0
  yq -p json -o tsv '[.key // "-", .norm // "-", .fix // "-"]' "$pf" 2>/dev/null || true
}

# seams reflect [<seam-id|artifact>] — the seams.reflection.v1 packet: per-
# artifact record trail with per-record wall clock, review rounds with
# verbatim details, verify/escalation counts, digest currency, cost per role
# from usage.jsonl, hints + promotions, and any external feedback records
# (GH-66 — consumed present-if-available, never required). Batch by default:
# no argument reflects over every artifact, which is what lets the reflector
# spot cross-seam recurrence.
cmd_reflect() {
  local filter="" root lf issue dir tmpd
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --json) shift ;;   # JSON is the only output shape; flag tolerated
      -h|--help)
        cat <<'USAGE'
Usage:
  seams reflect               reflection input packet over ALL artifacts (batch)
  seams reflect <seam-id>     limit to one seam's artifacts (4-digit id)
  seams reflect <artifact>    limit to one artifact path

Emits the seams.reflection.v1 JSON packet: deterministic ledger/usage data
only (per-record wall clock, review rounds with verbatim details, verify runs,
escalations, cost per role, hints, promotions, external feedback if present).
This packet is the seam-reflector agent's only legal input; observations that
do not cite a record or metric from it are not recordable.
USAGE
        return 0 ;;
      -*) die "unknown reflect option: $1" ;;
      *) [[ -z "$filter" ]] || die "reflect takes at most one artifact/seam id"; filter="$1"; shift ;;
    esac
  done
  root="$(project_root)"; cd "$root"
  issue="$(seams_issue "$root")"; [[ -n "$issue" ]] || die "no issue configured; run 'seams setup' first"
  lf="$(records_ledger "$root")"; dir="$(artifact_dir "$root")"
  tmpd="$(mktemp -d "${TMPDIR:-/tmp}/seams-reflect.XXXXXX")"
  trap 'rm -rf "$tmpd"' RETURN

  # Seam-id filters normalize to the 4-digit artifact basename prefix.
  [[ "$filter" =~ ^[0-9]+$ ]] && printf -v filter '%04d' "$((10#$filter))"

  local arts="" rel
  if [[ -n "$lf" && -f "$lf" ]]; then
    arts="$(yq -p json -oy -r '.artifact // ""' "$lf" 2>/dev/null | awk 'NF && $0 != "---" && !seen[$0]++')"
  fi

  : > "$tmpd/artifacts.jsonl"
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    if [[ -n "$filter" ]]; then
      if [[ "$filter" =~ ^[0-9]{4}$ ]]; then
        case "$(basename "$rel")" in "$filter"-*) ;; *) continue ;; esac
      else
        [[ "$rel" == "$(resolve_artifact_rel "$root" "$filter" 2>/dev/null || printf '%s' "$filter")" ]] || continue
      fi
    fi
    local recs n i cur tier="" stage="" prev_epoch="" first_ts="" last_ts=""
    local rounds=0 cr=0 verified=0 esc=0 total_secs=0 have_secs=0
    recs="$(ART="$rel" yq ea -p json -o json -I0 \
      '[.] | map(select(.artifact == strenv(ART)))
           | map({"record": .record, "outcome": .outcome, "target": (.target // null),
                  "role": (.role // null), "source": (.source // null),
                  "recorded_at": (.recorded_at // null), "digest": (.digest // null),
                  "details": (.details // null), "evidence": (.evidence // null),
                  "escalation": (.escalation // null)})' "$lf" 2>/dev/null || printf '[]')"
    n="$(printf '%s' "$recs" | yq -p json 'length' 2>/dev/null || printf 0)"
    cur=""; [[ -f "$root/$rel" ]] && cur="$(sha256_file "$root/$rel" 2>/dev/null || true)"
    [[ -f "$root/$rel" ]] && tier="$(fm_get "$root/$rel" '.tier' 2>/dev/null || true)"
    stage=""
    stage="$(artifact_stage "$root" "$rel" >/dev/null 2>&1 && printf '%s' "$STAGE")" || stage=""
    : > "$tmpd/records.jsonl"
    for ((i = 0; i < n; i++)); do
      local obj outcome ts digest epoch delta="" round_field=null current_field=null
      obj="$(printf '%s' "$recs" | yq -p json -o json -I0 ".[$i]")"
      outcome="$(printf '%s' "$obj" | yq -p json -oy -r '.outcome // ""')"
      ts="$(printf '%s' "$obj" | yq -p json -oy -r '.recorded_at // ""')"
      digest="$(printf '%s' "$obj" | yq -p json -oy -r '.digest // ""')"
      [[ -n "$first_ts" ]] || first_ts="$ts"
      last_ts="$ts"
      epoch="$(iso_epoch "$ts")"
      if [[ -n "$epoch" && -n "$prev_epoch" ]]; then
        delta=$((epoch - prev_epoch)); (( delta < 0 )) && delta=0
        total_secs=$((total_secs + delta)); have_secs=1
      fi
      [[ -n "$epoch" ]] && prev_epoch="$epoch"
      case "$outcome" in
        approved|approved_with_notes|changes_requested|failed|cancelled)
          rounds=$((rounds + 1)); round_field="$rounds" ;;
        verified) verified=$((verified + 1)) ;;
      esac
      [[ "$outcome" == "changes_requested" ]] && cr=$((cr + 1))
      [[ "$(printf '%s' "$obj" | yq -p json -oy -r '.escalation // ""')" != "" ]] && esc=$((esc + 1))
      if [[ -n "$digest" && -n "$cur" ]]; then
        if [[ "$digest" == "$cur" ]]; then current_field=true; else current_field=false; fi
      fi
      REC="$obj" AUG="{\"seconds_since_previous\":${delta:-null},\"round\":${round_field},\"artifact_current\":${current_field}}" \
        yq -n -o json -I0 '(strenv(REC) | from_json) * (strenv(AUG) | from_json) | del(.digest)' >> "$tmpd/records.jsonl"
    done
    local records_json extfb
    records_json="$(yq ea -p json -o json -I0 '[.]' "$tmpd/records.jsonl" 2>/dev/null || printf '[]')"
    [[ -s "$tmpd/records.jsonl" ]] || records_json='[]'
    # GH-66 seam: external feedback (PR review escapes with gate attribution)
    # arrives as ledger records with record type "external_feedback". Surfaced
    # separately as the reflector's ground truth when present; absent is legal.
    extfb="$(printf '%s' "$records_json" | yq -p json -o json -I0 'map(select(.record == "external_feedback"))' 2>/dev/null || printf '[]')"
    REL="$rel" TIER="$tier" STG="$stage" N="$n" ROUNDS="$rounds" CR="$cr" VER="$verified" ESC="$esc" \
    SECS="$([[ "$have_secs" == 1 ]] && printf '%s' "$total_secs")" FIRST="$first_ts" LAST="$last_ts" \
    RECORDS="$records_json" EXTFB="$extfb" \
      yq -n -o json -I0 '{"artifact": strenv(REL),
        "tier": (strenv(TIER) | select(. != "") // null),
        "stage": (strenv(STG) | select(. != "") // null),
        "records": env(N), "review_rounds": env(ROUNDS),
        "changes_requested": env(CR), "verified_runs": env(VER),
        "escalations": env(ESC),
        "wall_clock_seconds": ((strenv(SECS) | select(. != "") | from_json) // null),
        "first_recorded_at": (strenv(FIRST) | select(. != "") // null),
        "last_recorded_at": (strenv(LAST) | select(. != "") // null),
        "external_feedback": (strenv(EXTFB) | from_json),
        "records_detail": (strenv(RECORDS) | from_json)}' >> "$tmpd/artifacts.jsonl"
  done <<< "$arts"

  local artifacts_json usage_json='{"available": false, "by_role": []}' uf
  artifacts_json="$(yq ea -p json -o json -I0 '[.]' "$tmpd/artifacts.jsonl" 2>/dev/null || printf '[]')"
  [[ -s "$tmpd/artifacts.jsonl" ]] || artifacts_json='[]'
  uf="$(usage_ledger "$root")"
  if [[ -n "$uf" && -f "$uf" ]]; then
    local by_role
    by_role="$(yq ea -p json -o json -I0 '[.]
      | map(select(.schema == "seams.session-usage.v1"))
      | group_by(.session_id) | map(reverse | .[0])
      | group_by(.role // "unattributed")
      | map({"role": (.[0].role // "unattributed"), "sessions": length,
             "cost_total": (map(.cost_total // 0) | .[] as $i ireduce(0; . + $i)),
             "tokens_total": (map(.tokens_total // 0) | .[] as $i ireduce(0; . + $i))})' "$uf" 2>/dev/null || printf '[]')"
    usage_json="$(BR="${by_role:-[]}" yq -n -o json -I0 '{"available": true, "by_role": (strenv(BR) | from_json)}')"
  fi

  local hints_json="[]" line promos_json="[]" pf
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    hints_json="$(printf '%s' "$hints_json" | T="$line" yq -p json -o json -I0 '. + [strenv(T)]')"
  done < <(read_hints "$root")
  pf="$(promotions_file "$root")"
  [[ -f "$pf" ]] && promos_json="$(yq ea -p json -o json -I0 '[.]' "$pf" 2>/dev/null || printf '[]')"

  ISSUE="$issue" TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)" ARTS="$artifacts_json" USG="$usage_json" \
  HINTS="$hints_json" CAP="$(hints_cap "$root")" PROMOS="$promos_json" \
    yq -n -o json -I0 '{"schema": "seams.reflection.v1", "issue": strenv(ISSUE),
      "generated_at": strenv(TS),
      "recordable_rule": "only observations that cite a ledger record or metric in this packet AND would have changed an outcome are recordable; narrative impressions are not input and not output",
      "hints": {"count": ((strenv(HINTS) | from_json) | length), "cap": env(CAP), "items": (strenv(HINTS) | from_json)},
      "promotions": (strenv(PROMOS) | from_json),
      "usage": (strenv(USG) | from_json),
      "artifacts": (strenv(ARTS) | from_json)}'
  return 0
}

# seams mine [--json] [--promote <key> --fix <ref> ] — the recurring-finding
# promotion pass. Scans review-verdict details in the ledger; a normalized
# finding recurring across >=2 artifacts is presumptively a template/lint
# defect, not an agent defect. `--promote` records the class in
# .seams/promotions.jsonl (illegal as a review finding from then on —
# `seams record` warns on a match) and deletes matching hints in the same
# change. The fix itself lands upstream (template/ or a lint rule) via a
# reviewed PR; this command never edits templates. Cross-project mining is the
# scheduled job's loop: run `seams mine` in each project and aggregate.
cmd_mine() {
  local as_json=0 promote="" fix="" root lf
  local -a hint_picks=()
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --json) as_json=1; shift ;;
      --promote) promote="${2:-}"; shift 2 ;;
      --promote=*) promote="${1#--promote=}"; shift ;;
      --fix) fix="${2:-}"; shift 2 ;;
      --fix=*) fix="${1#--fix=}"; shift ;;
      --hint) hint_picks+=("${2:-}"); shift 2 ;;
      --hint=*) hint_picks+=("${1#--hint=}"); shift ;;
      -h|--help)
        cat <<'USAGE'
Usage:
  seams mine                     scan for review findings recurring across >=2
                                 artifacts (presumptive template/lint defects)
  seams mine --json              same scan as a seams.mining.v1 packet
  seams mine --promote <key> --fix "<template/lint change ref>" [--hint <n>]...
                                 record the promotion: the finding class becomes
                                 illegal as a review finding and the source
                                 hint(s) are deleted in the same change — hints
                                 whose normalized text overlaps the class
                                 automatically, plus any named with --hint <n>
                                 (numbers from `seams hint list`)

Promotion never edits template/ itself — the fix lands upstream via a reviewed
PR; this records the decision and prunes the hint staging buffer.
USAGE
        return 0 ;;
      -*) die "unknown mine option: $1" ;;
      *) die "unknown mine argument: $1" ;;
    esac
  done
  [[ -z "$promote" || -n "$fix" ]] || die "--promote requires --fix \"<template/lint change ref>\""
  root="$(project_root)"; cd "$root"
  lf="$(records_ledger "$root")"

  # Accumulate normalized finding lines from review-verdict details.
  local -a K_KEY=() K_NORM=() K_TEXT=() K_ARTS=() K_RECS=()
  local rel details line norm key j found
  if [[ -n "$lf" && -f "$lf" ]]; then
    local pairs n i
    pairs="$(yq ea -p json -o json -I0 \
      '[.] | map(select((.outcome == "changes_requested" or .outcome == "approved_with_notes") and (.details // "") != ""))
           | map({"artifact": .artifact, "details": .details})' "$lf" 2>/dev/null || printf '[]')"
    n="$(printf '%s' "$pairs" | yq -p json 'length' 2>/dev/null || printf 0)"
    for ((i = 0; i < n; i++)); do
      rel="$(printf '%s' "$pairs" | yq -p json -oy -r ".[$i].artifact // \"\"")"
      details="$(printf '%s' "$pairs" | yq -p json -oy -r ".[$i].details // \"\"")"
      while IFS= read -r line; do
        norm="$(finding_norm "$line")"
        # Fewer than three words is not a classifiable finding.
        [[ "$(printf '%s' "$norm" | wc -w | tr -d ' ')" -ge 3 ]] || continue
        key="$(finding_key "$norm")"
        found=""
        for ((j = 0; j < ${#K_KEY[@]}; j++)); do [[ "${K_KEY[j]}" == "$key" ]] && { found="$j"; break; }; done
        if [[ -z "$found" ]]; then
          K_KEY+=("$key"); K_NORM+=("$norm"); K_TEXT+=("$(printf '%s' "$line" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')")
          K_ARTS+=("$rel"); K_RECS+=(1)
        else
          K_RECS[found]=$(( K_RECS[found] + 1 ))
          case $'\n'"${K_ARTS[found]}"$'\n' in
            *$'\n'"$rel"$'\n'*) ;;
            *) K_ARTS[found]="${K_ARTS[found]}"$'\n'"$rel" ;;
          esac
        fi
      done <<< "$details"
    done
  fi

  # Promotions already on file (illegal classes).
  local -a P_KEY=() P_NORM=() P_FIX=()
  local pkey pnorm pfix
  while IFS=$'\t' read -r pkey pnorm pfix; do
    [[ -n "$pkey" ]] || continue
    P_KEY+=("$pkey"); P_NORM+=("$pnorm"); P_FIX+=("$pfix")
  done < <(promotions_rows "$root")

  # Recurring = distinct artifacts >= 2.
  local -a R_IDX=()
  local arts_n
  for ((j = 0; j < ${#K_KEY[@]}; j++)); do
    arts_n="$(printf '%s\n' "${K_ARTS[j]}" | grep -c . || true)"
    (( arts_n >= 2 )) && R_IDX+=("$j")
  done

  if [[ -n "$promote" ]]; then
    local pi="" already=""
    for ((j = 0; j < ${#P_KEY[@]}; j++)); do [[ "${P_KEY[j]}" == "$promote" ]] && already=1; done
    [[ -z "$already" ]] || die "finding class $promote is already promoted (illegal as a review finding)"
    for j in ${R_IDX[@]+"${R_IDX[@]}"}; do [[ "${K_KEY[j]}" == "$promote" ]] && pi="$j"; done
    [[ -n "$pi" ]] || die "no recurring finding with key $promote — a promotion must reference a recurring finding from 'seams mine'"
    local pf arts_json="[]" a
    pf="$(promotions_file "$root")"; mkdir -p "$(dirname "$pf")"
    while IFS= read -r a; do
      [[ -n "$a" ]] || continue
      arts_json="$(printf '%s' "$arts_json" | A="$a" yq -p json -o json -I0 '. + [strenv(A)]')"
    done <<< "${K_ARTS[pi]}"
    # Delete the source hint(s) in the SAME change: normalized substring match
    # in either direction between hint text and the promoted finding class,
    # plus any hint named explicitly with --hint <n> (for hints that paraphrase
    # rather than quote the class).
    local -a hints=() keep=() deleted=()
    local h hnorm hi tok picked
    while IFS= read -r h; do [[ -n "$h" ]] && hints+=("$h"); done < <(read_hints "$root")
    for tok in ${hint_picks[@]+"${hint_picks[@]}"}; do
      [[ "$tok" =~ ^[0-9]+$ ]] || die "--hint takes 1-based hint numbers from 'seams hint list' (got '$tok')"
      (( 10#$tok >= 1 && 10#$tok <= ${#hints[@]} )) || die "no hint number $tok (have ${#hints[@]})"
    done
    for ((hi = 1; hi <= ${#hints[@]}; hi++)); do
      h="${hints[hi-1]}"; hnorm="$(finding_norm "$h")"; picked=0
      for tok in ${hint_picks[@]+"${hint_picks[@]}"}; do [[ "$((10#$tok))" == "$hi" ]] && picked=1; done
      if [[ "$picked" == 1 ]] || [[ -n "$hnorm" && ( "$hnorm" == *"${K_NORM[pi]}"* || "${K_NORM[pi]}" == *"$hnorm"* ) ]]; then
        deleted+=("$h")
      else
        keep+=("$h")
      fi
    done
    local deleted_json="[]"
    for h in ${deleted[@]+"${deleted[@]}"}; do
      deleted_json="$(printf '%s' "$deleted_json" | T="$h" yq -p json -o json -I0 '. + [strenv(T)]')"
    done
    KEY="$promote" NORM="${K_NORM[pi]}" TEXT="${K_TEXT[pi]}" FIX="$fix" ARTS="$arts_json" \
    DEL="$deleted_json" TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)" ISSUE="$(seams_issue "$root")" \
      yq -n -o json -I0 '{"schema": "seams.promotion.v1", "key": strenv(KEY),
        "finding": strenv(TEXT), "norm": strenv(NORM), "fix": strenv(FIX),
        "status": "illegal_as_review_finding",
        "artifacts": (strenv(ARTS) | from_json),
        "hints_deleted": (strenv(DEL) | from_json),
        "issue": strenv(ISSUE), "promoted_at": strenv(TS)}' >> "$pf" \
      || die "failed to append promotion"
    if [[ "${#deleted[@]}" -gt 0 ]]; then hint_write_all "$root" ${keep[@]+"${keep[@]}"}; fi
    printf 'promoted %s: "%s"\n' "$promote" "${K_TEXT[pi]}"
    printf 'the finding class is now ILLEGAL as a review finding — the defect belongs upstream: %s\n' "$fix"
    printf 'hints deleted in the same change: %s\n' "${#deleted[@]}"
    printf 'note: land the upstream fix via a reviewed PR; promotion records the decision, it does not edit templates\n'
    return 0
  fi

  # Scan output. A recurring key already on the promotions file is reported as
  # illegal (the mining pass marks it; seams record warns on a match).
  if [[ "$as_json" == 1 ]]; then
    local findings_json="[]" arts_json status
    for j in ${R_IDX[@]+"${R_IDX[@]}"}; do
      arts_json="[]"
      while IFS= read -r rel; do
        [[ -n "$rel" ]] || continue
        arts_json="$(printf '%s' "$arts_json" | A="$rel" yq -p json -o json -I0 '. + [strenv(A)]')"
      done <<< "${K_ARTS[j]}"
      status="proposed"
      for ((i = 0; i < ${#P_KEY[@]}; i++)); do [[ "${P_KEY[i]}" == "${K_KEY[j]}" ]] && status="promoted_illegal"; done
      findings_json="$(printf '%s' "$findings_json" | KEY="${K_KEY[j]}" TEXT="${K_TEXT[j]}" NORM="${K_NORM[j]}" RECS="${K_RECS[j]}" ARTS="$arts_json" ST="$status" \
        yq -p json -o json -I0 '. + [{"key": strenv(KEY), "finding": strenv(TEXT), "norm": strenv(NORM),
          "records": env(RECS), "artifacts": (strenv(ARTS) | from_json), "status": strenv(ST)}]')"
    done
    local promos_json="[]" pfile
    pfile="$(promotions_file "$root")"
    [[ -f "$pfile" ]] && promos_json="$(yq ea -p json -o json -I0 '[.]' "$pfile" 2>/dev/null || printf '[]')"
    FINDINGS="$findings_json" PROMOS="$promos_json" TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)" ISSUE="$(seams_issue "$root")" \
      yq -n -o json -I0 '{"schema": "seams.mining.v1", "issue": strenv(ISSUE), "generated_at": strenv(TS),
        "rule": "a review finding recurring across >=2 artifacts is presumptively a template/lint defect; promote it upstream, then it is illegal as a review finding",
        "recurring_findings": (strenv(FINDINGS) | from_json),
        "promotions": (strenv(PROMOS) | from_json)}'
    return 0
  fi

  printf '# Mining pass — recurring review findings\n\n'
  if [[ "${#R_IDX[@]}" -eq 0 ]]; then
    printf 'No finding recurs across >=2 artifacts. Nothing to promote.\n'
  else
    for j in ${R_IDX[@]+"${R_IDX[@]}"}; do
      arts_n="$(printf '%s\n' "${K_ARTS[j]}" | grep -c . || true)"
      local promoted_fix=""
      for ((i = 0; i < ${#P_KEY[@]}; i++)); do [[ "${P_KEY[i]}" == "${K_KEY[j]}" ]] && promoted_fix="${P_FIX[i]}"; done
      printf 'finding %s — %s artifact(s), %s record(s): "%s"\n' "${K_KEY[j]}" "$arts_n" "${K_RECS[j]}" "${K_TEXT[j]}"
      printf '%s\n' "${K_ARTS[j]}" | sed 's/^/  artifact: /'
      if [[ -n "$promoted_fix" ]]; then
        printf '  status: PROMOTED — illegal as a review finding (fix: %s)\n' "$promoted_fix"
      else
        printf '  presumptively a template/lint defect — one upstream fix, not another review round:\n'
        printf '    seams mine --promote %s --fix "<template/lint change ref>"\n' "${K_KEY[j]}"
      fi
      printf '\n'
    done
  fi
  local hn; hn="$(hint_count "$root")"
  printf 'hints: %s/%s on the staging buffer (seams hint list); promotion deletes matching hints\n' "$hn" "$(hints_cap "$root")"
  return 0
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

# Arrays populated by cleanup_picker_scan. They deliberately contain only
# registered, existing worktrees with a SEAMS session scaffold.
CLEANUP_PICKER_PATHS=()
CLEANUP_PICKER_NAMES=()
CLEANUP_PICKER_PURPOSES=()
CLEANUP_PICKER_PROGRESS=()
CLEANUP_PICKER_DONE=()

cleanup_picker_scan() {
  local main="$1" line path issue plan plan_file purpose progress_json shipped inflight anomalies done_value done progress
  CLEANUP_PICKER_PATHS=()
  CLEANUP_PICKER_NAMES=()
  CLEANUP_PICKER_PURPOSES=()
  CLEANUP_PICKER_PROGRESS=()
  CLEANUP_PICKER_DONE=()

  while IFS= read -r line; do
    case "$line" in
      worktree\ *)
        path="${line#worktree }"
        [[ "$path" != "$main" && -d "$path" && -f "$path/.seams/seams.toml" ]] || continue
        path="$(cd "$path" && pwd -P)"
        issue="$(seams_issue "$path")"
        [[ -n "$issue" ]] || issue="$(basename "$path")"
        plan="$(seams_plan_path "$path")"
        plan_file="$plan"
        case "$plan_file" in
          /*) : ;;
          *) plan_file="$path/$plan_file" ;;
        esac
        purpose=""
        [[ -f "$plan_file" ]] && purpose="$(fm_get "$plan_file" '.title')"
        [[ -n "$purpose" && "$purpose" != "null" ]] || purpose="$issue"

        progress_json="$(cd "$path" && cmd_progress --json 2>/dev/null || true)"
        if [[ -n "$progress_json" ]]; then
          shipped="$(printf '%s' "$progress_json" | yq -p json -oy -r '.counts.shipped // 0' 2>/dev/null || printf '0')"
          inflight="$(printf '%s' "$progress_json" | yq -p json -oy -r '.counts.in_flight // 0' 2>/dev/null || printf '0')"
          anomalies="$(printf '%s' "$progress_json" | yq -p json -oy -r '.counts.anomalies // 0' 2>/dev/null || printf '0')"
          progress="$shipped shipped, $inflight in flight"
          [[ "$anomalies" == "0" ]] || progress="$progress, $anomalies anomalous"
        else
          progress="unavailable"
        fi
        done_value="$(yq -p toml -oy -r '.seams.done // false' "$path/.seams/seams.toml" 2>/dev/null || printf 'false')"
        done="no"
        case "$(printf '%s' "$done_value" | tr '[:upper:]' '[:lower:]')" in
          1|true|yes|done) done="yes" ;;
        esac

        CLEANUP_PICKER_PATHS+=("$path")
        CLEANUP_PICKER_NAMES+=("$(basename "$path")")
        CLEANUP_PICKER_PURPOSES+=("$purpose")
        CLEANUP_PICKER_PROGRESS+=("$progress")
        CLEANUP_PICKER_DONE+=("$done")
        ;;
    esac
  done < <(git -C "$main" worktree list --porcelain 2>/dev/null)
}

cleanup_picker() {
  local main="$1" reply tok idx i selected_count
  local -a selected=()
  while :; do
    cleanup_picker_scan "$main"
    if [[ "${#CLEANUP_PICKER_NAMES[@]}" -eq 0 ]]; then
      log "no registered SEAMS worktrees to clean up"
      return 0
    fi

    {
      printf '\nSEAMS sessions available for cleanup:\n'
      for ((i = 0; i < ${#CLEANUP_PICKER_NAMES[@]}; i++)); do
        printf '  %2d. %s\n' "$((i + 1))" "${CLEANUP_PICKER_NAMES[i]}"
        printf '      Purpose: %s\n' "${CLEANUP_PICKER_PURPOSES[i]}"
        printf '      Progress: %s · Done: %s\n' "${CLEANUP_PICKER_PROGRESS[i]}" "${CLEANUP_PICKER_DONE[i]}"
      done
      printf '\n[number ...] clean selected · a clean all · q exit > '
    } >&2
    IFS= read -r reply || reply="q"
    case "$reply" in
      q|Q|"") log "cleanup picker exited"; return 0 ;;
      a|A) selected=(); for ((i = 0; i < ${#CLEANUP_PICKER_NAMES[@]}; i++)); do selected+=("$i"); done ;;
      *)
        selected=()
        for tok in $reply; do
          case "$tok" in
            *[!0-9]*) log "unrecognised selection: $tok" ;;
            *)
              idx=$((10#$tok - 1))
              if [[ "$idx" -ge 0 && "$idx" -lt "${#CLEANUP_PICKER_NAMES[@]}" ]]; then
                selected+=("$idx")
              else
                log "no cleanup session number $tok"
              fi
              ;;
          esac
        done
        ;;
    esac
    selected_count="${#selected[@]}"
    [[ "$selected_count" -gt 0 ]] || continue

    # Use the established named cleanup path for every selection. Each run is
    # isolated so an unfinished session or a declined confirmation does not
    # prevent the remaining selections from being considered.
    for idx in "${selected[@]}"; do
      if ! (run_cleanup "${CLEANUP_PICKER_NAMES[idx]}"); then
        log "could not clean ${CLEANUP_PICKER_NAMES[idx]}; leaving it available"
      fi
    done
  done
}

run_cleanup() {
  local original_argc="$#"
  local root main gcd is_worktree=0 force=0 dry=0 assume_yes=0 name=""
  local target seams_dir done_value="" done_truthy=0 f tgt path link_tgt base
  local root_canon remove_worktree=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --force|-f) force=1; shift ;;
      --dry-run|-n) dry=1; shift ;;
      --yes|-y) assume_yes=1; shift ;;
      -h|--help)
        cat <<'USAGE'
Usage: seams cleanup [<worktree>] [--force] [--yes] [--dry-run]

With no arguments from the main checkout, interactively choose registered
worktree sessions to clean. Otherwise archive this session's artifacts, then
remove the local SEAMS scaffolding.

Before anything is deleted, the session's records are copied into
  ~/.seams/archive/<repo>/<issue>-<timestamp>/
(the whole .seams/ state — ask.jsonl, commands.jsonl, seams.toml, and the
<issue>/ plans + reports + records ledger — plus the master plan under
docs/plans/) so they accumulate as a learning corpus. Originals are removed only
after the copy succeeds (copy-then-delete).

Target selection:
  - Run inside a worktree with no name -> cleans up that worktree's scaffolding
    (the worktree itself is left; remove it with a from-root run by name).
  - Run from the main checkout -> name the worktree to clean, e.g.
      seams cleanup gh-999
    which resolves to <main>/.worktrees/gh-999, and also runs
    'git worktree remove --force' on it (the branch is left intact).

Refuses an unfinished session (seams.done not true) unless --force. Prompts for
confirmation unless --yes/-y. Leaves databases and the pi-subagents extension
entry in .pi/settings.json untouched.
USAGE
        return 0 ;;
      -*) die "unknown argument: $1 (see: seams cleanup --help)" ;;
      *) [[ -z "$name" ]] || die "unexpected extra argument: $1 (see: seams cleanup --help)"; name="$1"; shift ;;
    esac
  done

  # Locate the current checkout and its main checkout, and tell worktree apart.
  root="$(project_root)"
  gcd="$(git -C "$root" rev-parse --git-common-dir 2>/dev/null)" || die "not inside a git checkout"
  case "$gcd" in /*) : ;; *) gcd="$root/$gcd" ;; esac
  gcd="$(cd "$gcd" && pwd -P)"
  main="$(cd "$gcd/.." && pwd -P)"
  [[ "$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null)" != "$gcd" ]] && is_worktree=1

  # Preserve the existing no-name behavior inside a worktree. From the main
  # checkout, the previously-invalid no-argument form is the interactive
  # picker; all named/flagged forms continue through the original path below.
  if [[ "$original_argc" -eq 0 && "$is_worktree" != 1 ]]; then
    cleanup_picker "$main"
    return $?
  fi

  # Resolve which checkout to clean.
  if [[ -n "$name" ]]; then
    target="$main/.worktrees/$name"
    if [[ ! -d "$target" ]]; then
      # Fall back to a basename match across registered worktrees (in case a
      # custom --worktree-dir was used at setup time).
      local wl wpath=""
      while IFS= read -r wl; do
        case "$wl" in
          "worktree "*) wpath="${wl#worktree }"
            [[ "$(basename "$wpath")" == "$name" ]] && { target="$wpath"; break; } ;;
        esac
      done < <(git -C "$main" worktree list --porcelain 2>/dev/null)
    fi
    [[ -d "$target" ]] || die "no worktree named '$name' (looked for $main/.worktrees/$name)"
    target="$(cd "$target" && pwd -P)"
  elif [[ "$is_worktree" == 1 ]]; then
    target="$root"
  else
    die "run from the main checkout: name the worktree to clean up, e.g. 'seams cleanup gh-999'"
  fi

  # Remove the git worktree too, but only when we're not standing inside it (git
  # refuses to remove the current worktree) and it isn't the main checkout.
  root_canon="$(cd "$root" && pwd -P)"
  [[ "$target" != "$root_canon" && "$target" != "$main" ]] && remove_worktree=1

  seams_dir="$target/.seams"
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

  # Confirm unless --yes (dry-run changes nothing, so it needs no confirmation).
  if [[ "$assume_yes" != "1" && "$dry" != "1" ]]; then
    confirm "Archive and remove the SEAMS session at $target?" "n" \
      || { log "aborted"; return 0; }
  fi

  do_run() {
    if [[ "$dry" == "1" ]]; then printf '[seams] dry-run: ' >&2; printf '%q ' "$@" >&2; printf '\n' >&2; else "$@"; fi
  }

  # Publish the terminal summary before any archive/removal. This synchronous
  # best-effort call is bounded inside seamsd and preserves the final facts even
  # when the worktree itself is about to disappear.
  local terminal_detail final_progress="{}"
  final_progress="$(cd "$target" && cmd_progress --json 2>/dev/null || printf '{}')"
  terminal_detail="$(ISSUE="$(seams_issue "$target")" DONE="$done_truthy" DRY="$dry" PROGRESS_JSON="$final_progress" \
    yq -n -o json -I0 '{"issue":strenv(ISSUE),"done":(strenv(DONE) == "1"),"dry_run":(strenv(DRY) == "1"),"progress":(strenv(PROGRESS_JSON) | from_json)}' 2>/dev/null || printf '{}')"
  if [[ "$dry" != "1" ]]; then
    LOG_TERMINAL_EMITTED=1
    daemon_publish terminal "$target" cleanup "" "$terminal_detail" sync || true
  fi

  # ── Archive artifacts before deleting (learning corpus) ────────────────────
  # Copy the whole .seams/ state plus the master plan into a persistent,
  # per-session folder under ~/.seams/archive. Copy-then-delete: originals are
  # removed only after the copy verifiably succeeds.
  local repo issue ts dest plan_rel
  repo="$(basename "$main")"
  issue="$(seams_issue "$target")"; [[ -n "$issue" ]] || issue="session"
  ts="$(date +%Y%m%d-%H%M%S)"
  dest="$HOME/.seams/archive/$repo/$issue-$ts"
  plan_rel="$(seams_plan_path "$target")"

  log "archiving session -> $dest"
  if [[ "$dry" == "1" ]]; then
    printf '[seams] dry-run: mkdir -p %q && cp -R %q %q\n' "$dest/.seams" "$seams_dir/." "$dest/.seams/" >&2
    [[ -n "$plan_rel" && -f "$target/$plan_rel" ]] && printf '[seams] dry-run: cp %q %q\n' "$target/$plan_rel" "$dest/$plan_rel" >&2
  else
    mkdir -p "$dest/.seams" || die "failed to create archive dir $dest"
    cp -R "$seams_dir/." "$dest/.seams/" || die "archive copy failed; leaving session intact at $seams_dir"
    if [[ -n "$plan_rel" && -f "$target/$plan_rel" ]]; then
      mkdir -p "$dest/$(dirname "$plan_rel")"
      cp "$target/$plan_rel" "$dest/$plan_rel" || die "master plan copy failed; leaving session intact at $seams_dir"
    fi
    log "archived to $dest"
  fi

  # Remove SEAMS-owned .pi/agents entries: baked real files matching a built
  # agent name, plus any legacy symlinks into the SEAMS template. Then prune the
  # dir if empty.
  if [[ -d "$target/.pi/agents" ]]; then
    local build_agents="$SEAMS_HOME/build/pi/agents"
    for f in "$target"/.pi/agents/*.md; do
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
      rm -f "$target/.pi/agents/.seams-owned"   # SEAMS-owned baked-agent manifest
      rmdir "$target/.pi/agents" 2>/dev/null || true
      rmdir "$target/.pi" 2>/dev/null || true
    fi
  fi

  # Legacy: remove any root-level symlinks that point into .seams.
  for path in "$target"/*; do
    [[ -L "$path" ]] || continue
    link_tgt="$(readlink "$path")"
    case "$link_tgt" in
      .seams/*|"$seams_dir"/*) log "removing symlink ${path#$target/}"; do_run rm -f "$path" ;;
    esac
  done

  log "removing .seams/"
  do_run rm -rf "$seams_dir"

  # Tear down the worktree itself (branch left intact) when cleaning by name from
  # another checkout. --force since we just deleted tracked/untracked scaffolding.
  if [[ "$remove_worktree" == 1 ]]; then
    log "removing git worktree $target (branch left intact)"
    do_run git -C "$main" worktree remove --force "$target"
    do_run git -C "$main" worktree prune
  elif [[ "$is_worktree" == 1 ]]; then
    log "note: to also remove this worktree, run 'seams cleanup $(basename "$target")' from $main"
  fi

  log "done (archived to $dest; databases and the pi-subagents extension install were left untouched)"
}

# seams work: supervise the coordinator across session rolls.
#
# Each relaunch is a fresh `seams` invocation rather than a loop inside
# run_coordinator, so every roll re-bakes agents, re-fires session_start hooks,
# and rebuilds the kickoff from current `seams state` / `seams progress` — the
# replacement session boots oriented instead of inheriting a stale prompt.
#
# Relaunch is driven by the sentinel, never by exit status: a graceful roll and
# a human quitting both exit 0. No sentinel, no relaunch.
cmd_work() {
  local root sentinel rolls=0 max_rolls rc=0
  root="$(project_root)"
  [[ -d "$root/.seams" ]] || die "no .seams directory in $root; run 'seams setup' first"
  sentinel="$root/$SEAMS_ROLL_SENTINEL"
  max_rolls="${SEAMS_MAX_ROLLS:-$SEAMS_MAX_ROLLS_DEFAULT}"
  [[ "$max_rolls" =~ ^[0-9]+$ ]] || die "SEAMS_MAX_ROLLS must be a non-negative integer (got '$max_rolls')"

  # A sentinel left by a crashed run must not trigger a phantom relaunch.
  rm -f "$sentinel"

  while :; do
    rc=0
    # SEAMS_NO_WORK_LOOP stops a nested `seams work` if the coordinator ever
    # shells one; the inner call runs a single session and returns here.
    ( cd "$root" && SEAMS_NO_WORK_LOOP=1 bash "$SCRIPT_SRC" ) || rc=$?

    if [[ ! -f "$sentinel" ]]; then
      # Human quit, or the session ended on its own. Either way we are done.
      return "$rc"
    fi
    rm -f "$sentinel"
    rolls=$((rolls + 1))

    if (( rolls >= max_rolls )); then
      log "session-roll limit reached ($max_rolls); stopping so a stuck loop cannot spin. Run 'seams work' again to continue."
      return "$rc"
    fi
    # Re-check rather than trusting the extension: state may have moved (a
    # final seam completing sets done) between the request and now.
    if (cd "$root" && bash "$SCRIPT_SRC" state --json 2>/dev/null | yq -p json -oy -r '.done // false' 2>/dev/null | grep -qx true); then
      log "session rolled but the plan is complete; stopping."
      return 0
    fi
    log "session roll $rolls/$max_rolls — relaunching the coordinator"
  done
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

  # Idempotent and detached: coordinator startup never waits for the optional
  # daemon. The hook publish below registers this checkout once it is ready.
  daemon_auto_start "$root"
  # Session hooks, like setup hooks, may use the public literal command even
  # when this run was launched as `bash /path/bin/seams.sh run`.
  local session_tool_bin session_hook_path
  session_tool_bin="$(mktemp -d "${TMPDIR:-/tmp}/seams-session-bin.XXXXXX")" \
    || die "could not create session hook tool launcher"
  if ! ln -s "$SEAMS_HOME/bin/seams.sh" "$session_tool_bin/seams"; then
    rm -rf "$session_tool_bin"; die "could not create session hook tool launcher"
  fi
  session_hook_path="$session_tool_bin:$PATH"
  local session_hook_rc=0
  PATH="$session_hook_path" run_hooks session_start "$root" || session_hook_rc=$?
  rm -rf "$session_tool_bin"
  [[ "$session_hook_rc" -eq 0 ]] || return "$session_hook_rc"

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
  local kstate kprogress ktools kstage="" khandoff=""
  kstate="$( run_state 2>/dev/null || true )"
  kprogress="$( cmd_progress 2>/dev/null || true )"
  ktools="$( cmd_tools 2>/dev/null || true )"
  kstage="$(printf '%s\n' "$kstate" | awk '$1 == "stage:" { print $2; exit }')"
  kickoff="Start or resume the SEAMS workflow for this project.

The following packets are preloaded snapshots. Route from them; do not run generic command-discovery or checkout-orientation probes at startup. Refresh a packet only after its inputs change.

\$ seams state
${kstate:-(unavailable)}

\$ seams progress
${kprogress:-(unavailable)}

\$ seams tools
${ktools:-(unavailable)}"
  # Live GitHub state is injected only for the initial focused handoff. Capture
  # the fail-closed packet even on exit 1; startup itself must continue so the
  # coordinator sees the guard instead of improvising branch-based discovery.
  if [[ "$kstage" == "handoff" ]]; then
    khandoff="$(cmd_handoff 2>/dev/null || true)"
    kickoff+=$'\n\n'"\$ seams handoff"$'\n'"${khandoff:-(unavailable)}"
  fi

  # session_start hook feedback goes into the kickoff — the coordinator reads
  # it directly (printing to the terminal here would reach only the human).
  [[ -n "${HOOKS_FEEDBACK:-}" ]] && kickoff+=$'\n\n'"Session-start hook output:"$'\n'"$HOOKS_FEEDBACK"

  # Session hints (seams.toml hints[]): injected at every coordinator start,
  # in array order — later hints appear lower and take precedence.
  local hints_block="" hline hn=0
  while IFS= read -r hline; do
    [[ -n "$hline" ]] || continue
    hints_block+="<user-message>${hline}</user-message>"$'\n'
    hn=$((hn + 1))
  done < <(read_hints "$root")
  if [[ "$hn" -gt 0 ]]; then
    log "injecting $hn user hint(s)"
    kickoff+="

In addition to your instructions, the user has also said:

${hints_block%$'\n'}"
  fi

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
  log_invocation_flush 0   # exec never returns; the CLI handed off to pi
  exec pi "${pi_args[@]}" "$kickoff"
}

run() {
  local root
  root="$(project_root)"
  if [[ ! -d "$root/.seams" ]]; then
    # First-use: no config anywhere. With a terminal, ask once; the answer
    # routes exactly like a command-line argument (URL, question, or quit).
    if [[ -t 0 ]]; then
      local ans=""
      printf 'What are we working on? (GitHub issue/PR URL, or a question to spike; enter to quit): ' >&2
      IFS= read -r ans || ans=""
      ans="${ans#"${ans%%[![:space:]]*}"}"; ans="${ans%"${ans##*[![:space:]]}"}"
      [[ -n "$ans" ]] || { log "nothing to do"; return 0; }
      route_entry "$ans"
      return 0
    fi
    log "not set up for SEAMS here: $root"
    log "Start from what you have — seams routes it:"
    log "  seams <github issue/PR url>     # fetch context, confirm once, provision"
    log "  seams \"a question to spike\"    # burn-up session; draft plan stub"
    log "  seams setup                     # escape hatch for scripts/CI"
    return 0
  fi
  # Re-bake any agents whose built source or project config changed since the
  # last bake, so the coordinator always launches up-to-date specialists.
  local build_dir="$SEAMS_HOME/build/pi/agents"
  [[ -d "$build_dir" && -d "$root/.seams/config" ]] && bake_agents "$build_dir" "$root/.pi/agents" "$root/.seams/config"
  run_coordinator
}

# ── URL-first entry (CH-006 / CH-011–CH-014) ────────────────────────────
# `seams {url|text|nothing}` is the universal entry point. Context gathering
# completes before any infrastructure is created; a blocker found at intake can
# be declined with zero side effects. Worktree creation is the point of no
# return. Set SEAMS_NO_RUN=1 to stop after provisioning (scripts/tests).

intake_trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }

intake_slug() {
  local slug
  slug="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-48)"
  slug="${slug%-}"
  [[ -n "$slug" ]] || die "could not derive a session slug from: $1"
  printf '%s' "$slug"
}

# Must run inside a git checkout before any intake creates anything.
intake_root() { git rev-parse --show-toplevel 2>/dev/null || die "run 'seams' inside the target git checkout"; }

# gh CLI + auth are intake-time requirements: fail here with remediation, not
# silently at worktree-create time. Manual fallback is 'seams setup'.
gh_intake_guard() {
  command -v gh >/dev/null 2>&1 || die "GitHub intake needs the gh CLI (https://cli.github.com). Install it, or fall back to manual setup: seams setup"
  gh auth status >/dev/null 2>&1 || die "gh is not authenticated — run 'gh auth login' (or fall back to manual setup: seams setup)"
}

# Resume-first guard for the current checkout. Returns 0 when intake may
# proceed; resumes (and exits) or dies when a session already lives here.
intake_guard_current() {
  local root="$1" want_key="${2:-}" cur
  [[ -f "$root/.seams/seams.toml" ]] || return 0
  load_toml "$root" || true; cur="$TOML_ISSUE"
  if [[ -n "$want_key" && "$cur" == "$want_key" ]]; then
    log "this checkout already tracks $want_key — resuming"
    intake_start "$root"
    exit 0
  fi
  die "this checkout already hosts SEAMS session '${cur:-unknown}' — run 'seams' to resume it, or start the new session from a fresh checkout"
}

# Scan local git worktrees for a SEAMS session tracking <issue-key>.
find_session_for_issue() {
  local want="$1" line path=""
  while IFS= read -r line; do
    case "$line" in
      "worktree "*)
        path="${line#worktree }"
        if [[ -f "$path/.seams/seams.toml" ]]; then
          load_toml "$path" || true
          [[ "$TOML_ISSUE" == "$want" ]] && { printf '%s' "$path"; return 0; }
        fi ;;
    esac
  done < <(git worktree list --porcelain 2>/dev/null)
  return 1
}

# Scan local git worktrees for one that has <branch> checked out.
find_worktree_for_branch() {
  local want="$1" line path=""
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) path="${line#worktree }" ;;
      "branch refs/heads/$want") printf '%s' "$path"; return 0 ;;
    esac
  done < <(git worktree list --porcelain 2>/dev/null)
  return 1
}

# Optional one-line hint collected at the end of the confirmation screen.
INTAKE_HINT=""
intake_prompt_hint() {
  INTAKE_HINT=""
  printf 'Hint (optional, enter to skip): ' >&2
  IFS= read -r INTAKE_HINT || INTAKE_HINT=""
  INTAKE_HINT="$(intake_trim "$INTAKE_HINT")"
}

# Start (or hand off) a provisioned session at <root>.
intake_start() {
  local root="$1"
  if [[ -n "${SEAMS_NO_RUN:-}" ]]; then
    log "session ready at $root — run 'seams' there to start the coordinator"
    return 0
  fi
  cd "$root"
  run
}

# Seed a session seams.toml (issue/branch_prefix, optional workflow marker).
intake_seed_toml() {
  local root="$1" issue="$2" prefix="$3" workflow="${4:-}"
  mkdir -p "$root/.seams"
  local cf="$root/.seams/seams.toml"
  [[ -f "$cf" ]] || printf '[seams]\n' > "$cf"
  val="$issue" yq -p toml -o toml -i '.seams.issue = strenv(val)' "$cf"
  val="$prefix" yq -p toml -o toml -i '.seams.branch_prefix = strenv(val)' "$cf"
  [[ -n "$workflow" ]] && val="$workflow" yq -p toml -o toml -i '.seams.workflow = strenv(val)' "$cf"
  return 0
}

# Plain-text intake (CH-006): the argument is a spike question. Scaffold the
# session, write the draft master-plan stub, mark spike-first — phase plan_draft.
intake_spike() {
  local question root slug today plan_rel
  question="$(intake_trim "$1")"
  [[ -n "$question" ]] || { usage >&2; die "empty spike question"; }
  root="$(intake_root)"
  intake_guard_current "$root"
  slug="$(intake_slug "$question")"
  today="$(date +%Y-%m-%d)"
  plan_rel="docs/plans/$today-$slug.md"
  {
    printf 'Spike session (plain-text intake):\n'
    printf '  Question:  %s\n' "$question"
    printf '  Session:   %s\n' "$slug"
    printf '  Plan stub: %s (draft — amendments free until reviewed)\n' "$plan_rel"
    printf '  Type:      spike (burn-up: research seams accrete evidence; a plan review is optional, not the goal)\n'
  } >&2
  confirm "Proceed?" y || { log "cancelled — nothing created"; exit 0; }
  intake_prompt_hint
  intake_seed_toml "$root" "$slug" "feat/$slug-" "spike-first"
  [[ -n "$INTAKE_HINT" ]] && hint_append "$root" "$INTAKE_HINT"
  mkdir -p "$root/docs/plans" "$root/.seams/$slug"
  if [[ ! -f "$root/$plan_rel" ]]; then
    cat > "$root/$plan_rel" <<STUB
---
artifact: master_plan
issue: $slug
title: "Spike: $question"
created_by: spike-intake
created_at: "$today"
---
# Spike: $question

## Goal

$question

Answering the question is the deliverable. Producing an executable plan is a
possible outcome of this spike, never its goal — closing with findings and
no plan is a legitimate end state.

## Checklist

- [ ] **CH-001 — Spike: $question**
STUB
    log "draft plan stub written: $plan_rel"
  fi
  val="$plan_rel" yq -p toml -o toml -i '.seams.plan = strenv(val)' "$root/.seams/seams.toml"
  setup --no-worktree
  log "spike session ready (phase: plan_draft)"
  intake_start "$root"
}

# GitHub issue intake (CH-012): fetch context, surface blockers, confirm once,
# provision worktree + session, start the coordinator.
intake_issue() {
  local url="$1" num key root main
  [[ "$url" =~ /issues/([0-9]+) ]] || die "unrecognised GitHub issue URL: $url"
  num="${BASH_REMATCH[1]}"; key="GH-$num"
  root="$(intake_root)"
  intake_guard_current "$root" "$key"
  # Resume-first: an existing local session tracking this issue wins.
  local existing
  if existing="$(find_session_for_issue "$key")"; then
    if confirm "Found existing session for $key at $existing — resume?" y; then
      intake_start "$existing"; return 0
    fi
    log "not resuming; exiting with no side effects"; exit 0
  fi
  gh_intake_guard
  local json title labels comments blockers="" stype="plan-first"
  json="$(gh issue view "$url" --json title,labels,comments 2>/dev/null)" || die "could not fetch issue $url (check the URL and gh auth)"
  title="$(printf '%s' "$json" | yq -p json -oy -r '.title // ""' 2>/dev/null || true)"
  labels="$(printf '%s' "$json" | yq -p json -oy -r '.labels[]?.name // ""' 2>/dev/null || true)"
  comments="$(printf '%s' "$json" | yq -p json -oy -r '.comments[]?.body // ""' 2>/dev/null || true)"
  local lbl
  while IFS= read -r lbl; do
    [[ -n "$lbl" ]] || continue
    case "$(printf '%s' "$lbl" | tr '[:upper:]' '[:lower:]')" in
      *needs-decision*|*needs-discussion*|*blocked*)
        blockers+="    - label '$lbl' looks unresolved"$'\n' ;;
    esac
  done <<< "$labels"
  if printf '%s' "$comments" | grep -Eiq 'unresolved([ -](product|design))? decision|decision needed|blocked on'; then
    blockers+="    - comments mention an unresolved decision"$'\n'
  fi
  [[ -n "$blockers" ]] && stype="spike"
  local wt_branch="feat/gh$num" wt_rel=".worktrees/gh-$num" cfg=""
  [[ -d "$root/docs/seams_config" ]] && cfg="docs/seams_config"
  {
    printf 'GitHub issue intake: %s\n' "$url"
    printf '  Issue:    %s — %s\n' "$key" "${title:-(no title)}"
    printf '  Branch:   %s\n' "$wt_branch"
    printf '  Worktree: %s\n' "$wt_rel"
    printf '  Config:   %s\n' "${cfg:-none} ${cfg:+[auto-detected]}"
    if [[ -n "$blockers" ]]; then
      printf '  Type:     spike [recommended — unresolved decision detected]\n'
      printf '  Blockers found at intake (decline to exit with zero side effects):\n%s' "$blockers"
    else
      printf '  Type:     %s\n' "$stype"
    fi
  } >&2
  confirm "Proceed?" y || { log "cancelled — nothing created"; exit 0; }
  intake_prompt_hint
  # Point of no return: provision the worktree.
  local wt_path="$root/$wt_rel" base
  mkdir -p "$(dirname "$wt_path")"
  base="$(git -C "$root" rev-parse -q --verify origin/main 2>/dev/null || true)"
  [[ -n "$base" ]] || base="HEAD"
  if git -C "$root" show-ref --verify --quiet "refs/heads/$wt_branch"; then
    git -C "$root" worktree add "$wt_path" "$wt_branch" >&2 || die "could not create worktree at $wt_rel"
  else
    git -C "$root" worktree add -b "$wt_branch" "$wt_path" "$base" >&2 || die "could not create worktree at $wt_rel"
  fi
  local workflow=""
  [[ "$stype" == "spike" ]] && workflow="spike-first"
  intake_seed_toml "$wt_path" "$key" "feat/gh${num}-" "$workflow"
  [[ -n "$INTAKE_HINT" ]] && hint_append "$wt_path" "$INTAKE_HINT"
  ( cd "$wt_path" && if [[ -n "$cfg" && -d "$wt_path/$cfg" ]]; then setup --no-worktree --config "$cfg"; else setup --no-worktree; fi ) || die "provisioning failed in $wt_rel"
  intake_start "$wt_path"
}

# GitHub PR intake (CH-013): continuation — route on what already exists locally.
intake_pr() {
  local url="$1" num key root
  [[ "$url" =~ /pull/([0-9]+) ]] || die "unrecognised GitHub PR URL: $url"
  num="${BASH_REMATCH[1]}"; key="GH-$num"
  root="$(intake_root)"
  intake_guard_current "$root" "$key"
  gh_intake_guard
  local head
  head="$(gh pr view "$url" --json headRefName -q .headRefName 2>/dev/null)" || die "could not fetch PR $url (check the URL and gh auth)"
  head="$(intake_trim "$head")"
  [[ -n "$head" ]] || die "PR $url has no resolvable head branch"
  local wt
  if wt="$(find_worktree_for_branch "$head")"; then
    if [[ -f "$wt/.seams/seams.toml" ]]; then
      load_toml "$wt" || true
      if [[ -n "$TOML_PLAN" ]]; then
        log "PR branch '$head' has a SEAMS session with a recorded plan — resuming at $wt"
        intake_start "$wt"; return 0
      fi
      if confirm "Session at $wt has no master plan yet — continue setup?" y; then
        ( cd "$wt" && setup --no-worktree ) || die "setup failed in $wt"
        intake_start "$wt"; return 0
      fi
      log "leaving $wt untouched"; exit 0
    fi
    if confirm "Worktree $wt has PR branch '$head' but no SEAMS session — adopt this PR into SEAMS?" y; then
      intake_prompt_hint
      intake_seed_toml "$wt" "$key" "feat/gh${num}-"
      [[ -n "$INTAKE_HINT" ]] && hint_append "$wt" "$INTAKE_HINT"
      ( cd "$wt" && setup --no-worktree ) || die "setup failed in $wt"
      intake_start "$wt"; return 0
    fi
    log "not adopting; exiting with no side effects"; exit 0
  fi
  if confirm "PR branch '$head' not found locally — create a worktree for read-only discovery?" y; then
    local wt_rel=".worktrees/gh-$num" wt_path="$root/.worktrees/gh-$num"
    mkdir -p "$(dirname "$wt_path")"
    git -C "$root" fetch origin "$head" >&2 2>/dev/null || true
    if git -C "$root" show-ref --verify --quiet "refs/heads/$head"; then
      git -C "$root" worktree add "$wt_path" "$head" >&2 || die "could not create worktree at $wt_rel"
    else
      git -C "$root" worktree add -b "$head" "$wt_path" "origin/$head" >&2 || die "could not create worktree at $wt_rel (is origin/$head fetched?)"
    fi
    intake_seed_toml "$wt_path" "$key" "feat/gh${num}-" "spike-first"
    ( cd "$wt_path" && setup --no-worktree ) || die "setup failed in $wt_rel"
    intake_start "$wt_path"; return 0
  fi
  log "cancelled — nothing created"; exit 0
}

# Unknown-URL catch-all (CH-014): never an error — scaffold an intake session
# that always leaves an artifact (the intake note), then hand off specifically.
intake_catchall() {
  local url="$1" root slug today
  root="$(intake_root)"
  intake_guard_current "$root"
  slug="$(intake_slug "${url#*://}")"
  log "unrecognised URL type — routing to the general intake"
  confirm "Create an intake session for $url in this checkout?" y || { log "cancelled — nothing created"; exit 0; }
  intake_prompt_hint
  today="$(date +%Y-%m-%d)"
  intake_seed_toml "$root" "$slug" "feat/$slug-" "spike-first"
  [[ -n "$INTAKE_HINT" ]] && hint_append "$root" "$INTAKE_HINT"
  mkdir -p "$root/.seams/$slug"
  # The artifact guarantee: exiting the catch-all with no artifact is a bug.
  cat > "$root/.seams/$slug/intake-note.md" <<NOTE
# Intake note — $today

Source URL: $url

This session was scaffolded by the catch-all intake for an unrecognised URL
type. First move for the coordinator: explore the URL's context, then either
open the first research seam (question-scoped report) or draft the master
plan stub — whichever the context supports.
NOTE
  setup --no-worktree
  log "intake note written: .seams/$slug/intake-note.md"
  log "Session created at $root — run 'seams' to continue."
}

# Universal entry router (CH-011). Known URL → dedicated handler; unknown URL →
# catch-all; plain text → spike; flags → usage error.
route_entry() {
  local arg="$1"
  case "$arg" in
    -*) usage >&2; die "unknown command: $arg" ;;
    https://github.com/*/issues/*|http://github.com/*/issues/*|https://www.github.com/*/issues/*)
      intake_issue "$arg" ;;
    https://github.com/*/pull/*|http://github.com/*/pull/*|https://www.github.com/*/pull/*)
      intake_pr "$arg" ;;
    https://*|http://*)
      intake_catchall "$arg" ;;
    *)
      intake_spike "$*" ;;
  esac
}

# Global flags, accepted before or after the subcommand:
#   --no-log         internal/nested call (e.g. build.sh -> seams render); skip logging
#   --agent <type>   caller identity, tagged into the usage log (optional; commands
#                    ignore it). Falls back to $SEAMS_AGENT so a specialist session
#                    can export its identity once instead of remembering the flag
#                    on every call — the usage log's agent column must not be blank.
# Internal test hook: source the function library without parsing or dispatching.
# shellcheck disable=SC2317
if [[ -n "${SEAMS_SOURCE_ONLY:-}" ]]; then return 0 2>/dev/null || exit 0; fi
NOLOG=0
AGENT="${SEAMS_AGENT:-}"
IFSET_KEY=""
_argv=()
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --no-log)  NOLOG=1; shift ;;
    --agent)   AGENT="${2:-}"; shift 2 ;;
    --agent=*) AGENT="${1#--agent=}"; shift ;;
    --ifset)   IFSET_KEY="${2:-}"; shift 2 ;;
    --ifset=*) IFSET_KEY="${1#--ifset=}"; shift ;;
    *)         _argv+=("$1"); shift ;;
  esac
done
set -- ${_argv[@]+"${_argv[@]}"}
cmd="${1:-}"
[[ "$NOLOG" == 1 ]] || log_invocation "$@"
# --ifset <key>: run the command only when .seams/seams.toml carries a truthy
# value for <key>; otherwise exit 0 quietly. This makes conditional steps safe
# to hard-code in prompts and scripts — `seams --ifset rebuild build` costs
# nothing in a project where the setting is off, absent, or not yet set up.
if [[ -n "$IFSET_KEY" ]]; then
  [[ "$IFSET_KEY" =~ ^[a-z_][a-z0-9_]*$ ]] || die "--ifset key must be a bare identifier (got '$IFSET_KEY')"
  _ifset_val=""
  _ifset_root="$(project_root)"
  if [[ -f "$_ifset_root/.seams/seams.toml" ]]; then
    _ifset_val="$(K="$IFSET_KEY" yq -p toml -oy -r '.seams[strenv(K)] // ""' "$_ifset_root/.seams/seams.toml" 2>/dev/null || true)"
  fi
  case "$(printf '%s' "$_ifset_val" | tr '[:upper:]' '[:lower:]')" in
    1|true|yes) ;;
    *) [[ "$NOLOG" == 1 ]] || log "--ifset $IFSET_KEY: not set — skipping '${cmd:-}'"; exit 0 ;;
  esac
fi
# Human-facing commands get the SEAMS banner (stderr); machine/agent-facing ones
# stay quiet so their stdout is clean to parse.
case "$cmd" in
  state|handoff|roll-check|progress|info|diff|matter|record|route|usage|sessions|feedback|pr-feedback|plan|report|verify|evidence|ci-watch|tools|tool|summary|set|get|ask|render|reflect|mine|workflow|-h|--help|help|-V|--version|version) ;;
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
  route) shift; cmd_route "$@" ;;
  usage) shift; cmd_usage "$@" ;;
  sessions) shift; cmd_sessions "$@" ;;
  record) shift; cmd_record "$@" ;;
  feedback) shift; cmd_feedback "$@" ;;
  plan) shift; cmd_author seam_plan "$@" ;;
  report) shift; cmd_author seam_report "$@" ;;
  verify) shift; cmd_verify "$@" ;;
  evidence) shift; cmd_evidence "$@" ;;
  ci-watch) shift; cmd_ci_watch "$@" ;;
  pr-feedback) shift; cmd_pr_feedback "$@" ;;
  tools) shift; cmd_tools "$@" ;;
  tool) shift; cmd_tool "$@" ;;
  progress) shift; cmd_progress "$@" ;;
  info) shift; cmd_info "$@" ;;
  diff) shift; cmd_diff "$@" ;;
  workflow) shift; cmd_workflow "$@" ;;
  summary) shift; cmd_summary "$@" ;;
  set) shift; cmd_set "$@" ;;
  get) shift; cmd_get "$@" ;;
  hint) shift; cmd_hint "$@" ;;
  reflect) shift; cmd_reflect "$@" ;;
  mine) shift; cmd_mine "$@" ;;
  ask) shift; cmd_ask "$@" ;;
  state) shift; run_state "$@" ;;
  handoff) shift; cmd_handoff "$@" ;;
  roll-check) shift; cmd_roll_check "$@" ;;
  work) shift;
    [[ -z "${SEAMS_NO_WORK_LOOP:-}" ]] || die "'seams work' is already supervising this checkout; run 'seams' for a single session"
    cmd_work "$@" ;;
  status) shift; run_status "$@" ;;
  cleanup) shift; run_cleanup "$@" ;;
  daemon) shift; cmd_daemon "$@" ;;
  "") run ;;
  *) route_entry "$@" ;;
esac
