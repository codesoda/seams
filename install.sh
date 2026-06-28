#!/usr/bin/env bash
set -euo pipefail

log() { printf '[seams-install] %s\n' "$*" >&2; }
die() { printf '[seams-install] ERROR: %s\n' "$*" >&2; exit 1; }

# Where SEAMS lives and how the `seams` command is exposed.
SEAMS_HOME="${SEAMS_HOME:-$HOME/.seams}"
BIN_DIR="${SEAMS_BIN_DIR:-$HOME/.local/bin}"

# Remote source for curl|sh installs (no clone on disk). Overridable.
SEAMS_REPO="${SEAMS_REPO:-codesoda/seams}"
SEAMS_REF="${SEAMS_REF:-main}"
RAW_BASE="${SEAMS_RAW_BASE:-https://raw.githubusercontent.com/$SEAMS_REPO/$SEAMS_REF}"

fetch() {
  local url="$1" out="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$out" || die "download failed: $url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$out" "$url" || die "download failed: $url"
  else
    die "need curl or wget to download SEAMS"
  fi
}

# ── Detect install mode ──────────────────────────────────────────────────────
# local: running from a cloned repo (symlink ~/.seams back to the clone — live
#        editing). remote: piped via `curl … | bash` (download per manifest.txt).
REPO=""
SRC="${BASH_SOURCE[0]:-}"
if [[ -n "$SRC" && -f "$SRC" ]]; then
  while [[ -L "$SRC" ]]; do
    link_target="$(readlink "$SRC")"
    case "$link_target" in
      /*) SRC="$link_target" ;;
      *)  SRC="$(cd "$(dirname "$SRC")" && pwd -P)/$link_target" ;;
    esac
  done
  REPO="$(cd "$(dirname "$SRC")" && pwd -P)"
fi

if [[ -n "$REPO" && -d "$REPO/template" && -f "$REPO/bin/seams.sh" ]]; then
  MODE="local"
else
  MODE="remote"
fi

command -v pi >/dev/null 2>&1 || die "pi not found in PATH. Install Pi first from https://pi.dev, then re-run."

mkdir -p "$SEAMS_HOME/bin" "$BIN_DIR"

if [[ "$MODE" == "local" ]]; then
  log "local clone install from: $REPO"
  # Stage 1 dist build: render shared partials into build/ before the manifest
  # is regenerated so curl installs ship the same shared-rendered agents.
  if [[ -f "$REPO/build.sh" ]]; then
    chmod +x "$REPO/build.sh" 2>/dev/null || true
    if bash "$REPO/build.sh"; then log "ran build.sh (rendered shared partials -> build/)"; fi
  fi
  # Keep manifest.txt in sync with this checkout so curl installs match.
  if [[ -f "$REPO/bin/gen-manifest.sh" ]]; then
    chmod +x "$REPO/bin/gen-manifest.sh" 2>/dev/null || true
    if bash "$REPO/bin/gen-manifest.sh" > "$REPO/manifest.txt"; then
      log "regenerated manifest.txt ($(grep -c . "$REPO/manifest.txt") files)"
    fi
  fi
  chmod +x "$REPO/bin/seams.sh" "$REPO/install.sh" 2>/dev/null || true
  # ~/.seams entries are symlinks back to the clone (auto-updating).
  ln -sfn "$REPO/bin/seams.sh" "$SEAMS_HOME/bin/seams.sh"
  ln -sfn "$REPO/template"     "$SEAMS_HOME/template"
  ln -sfn "$REPO/build"        "$SEAMS_HOME/build"
  ln -sfn "$REPO/install.sh"   "$SEAMS_HOME/install.sh"
  [[ -f "$REPO/VERSION" ]] && ln -sfn "$REPO/VERSION" "$SEAMS_HOME/VERSION"
  [[ -f "$REPO/manifest.txt" ]] && ln -sfn "$REPO/manifest.txt" "$SEAMS_HOME/manifest.txt"
  log "symlinked ~/.seams/{bin/seams.sh,template,build,VERSION,install.sh,manifest.txt} -> clone"
else
  log "remote install from: $RAW_BASE"
  fetch "$RAW_BASE/manifest.txt" "$SEAMS_HOME/manifest.txt"
  count=0
  while IFS= read -r rel; do
    rel="${rel%$'\r'}"
    [[ -z "$rel" || "$rel" == \#* ]] && continue
    dest="$SEAMS_HOME/$rel"
    mkdir -p "$(dirname "$dest")"
    fetch "$RAW_BASE/$rel" "$dest"
    count=$((count + 1))
  done < "$SEAMS_HOME/manifest.txt"
  chmod +x "$SEAMS_HOME/bin/seams.sh" 2>/dev/null || true
  [[ -f "$SEAMS_HOME/install.sh" ]] && chmod +x "$SEAMS_HOME/install.sh" 2>/dev/null || true
  log "downloaded $count files into $SEAMS_HOME"
fi

# User-facing command: ~/.local/bin/seams -> ~/.seams/bin/seams.sh (both modes).
ln -sfn "$SEAMS_HOME/bin/seams.sh" "$BIN_DIR/seams"
log "linked $BIN_DIR/seams -> $SEAMS_HOME/bin/seams.sh"

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) log "note: $BIN_DIR is not on PATH; add it so the 'seams' command works" ;;
esac
log "done ($MODE install). Try: seams --help"
