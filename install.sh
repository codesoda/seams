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

# fetch_ok: like fetch but returns non-zero instead of dying (optional files).
fetch_ok() {
  local url="$1" out="$2"
  if command -v curl >/dev/null 2>&1; then curl -fsSL "$url" -o "$out" 2>/dev/null
  elif command -v wget >/dev/null 2>&1; then wget -qO "$out" "$url" 2>/dev/null
  else return 1; fi
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
  else return 1; fi
}

# gen_checksums <repo-root> <manifest> → stdout: "<sha256>  <path>" per manifest
# entry. Committed as checksums.txt so remote installs can verify downloads.
gen_checksums() {
  local root="$1" manifest="$2" rel
  while IFS= read -r rel; do
    rel="${rel%$'\r'}"
    [[ -z "$rel" || "$rel" == \#* ]] && continue
    [[ -f "$root/$rel" ]] || die "manifest names a missing file: $rel"
    printf '%s  %s\n' "$(sha256_of "$root/$rel")" "$rel"
  done < "$manifest"
}

# ── Detect install mode ──────────────────────────────────────────────────────
# local: running from a cloned repo (copy a built snapshot into ~/.seams).
# remote: piped via `curl … | bash` (download per manifest.txt).
# Both modes stage a payload and swap it in, so ~/.seams is a standalone
# snapshot — ongoing edits to a clone never affect existing installs.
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

mkdir -p "$SEAMS_HOME" "$BIN_DIR"

STAGING="$(mktemp -d "${TMPDIR:-/tmp}/seams-install.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
have_checksums=0
count=0

if [[ "$MODE" == "local" ]]; then
  log "local clone install from: $REPO"
  # Stage 1 dist build: render shared partials into build/ before the manifest
  # is regenerated so curl installs ship the same shared-rendered agents.
  if [[ -f "$REPO/build.sh" ]]; then
    chmod +x "$REPO/build.sh" 2>/dev/null || true
    if bash "$REPO/build.sh"; then log "ran build.sh (rendered shared partials -> build/)"; fi
  fi
  # Keep manifest.txt + checksums.txt in sync with this checkout so curl
  # installs match and can verify their downloads.
  if [[ -f "$REPO/bin/gen-manifest.sh" ]]; then
    chmod +x "$REPO/bin/gen-manifest.sh" 2>/dev/null || true
    if bash "$REPO/bin/gen-manifest.sh" > "$REPO/manifest.txt"; then
      log "regenerated manifest.txt ($(grep -c . "$REPO/manifest.txt") files)"
    fi
    if gen_checksums "$REPO" "$REPO/manifest.txt" > "$REPO/checksums.txt"; then
      log "regenerated checksums.txt ($(grep -c . "$REPO/checksums.txt") entries)"
    fi
  fi
  chmod +x "$REPO/bin/seams.sh" "$REPO/install.sh" 2>/dev/null || true
  # Copy (never symlink) manifest files into a staging payload so ~/.seams is
  # a frozen snapshot of this checkout. Re-run install.sh to pick up changes.
  [[ -f "$REPO/manifest.txt" ]] || die "manifest.txt missing from clone"
  while IFS= read -r rel; do
    rel="${rel%$'\r'}"
    [[ -z "$rel" || "$rel" == \#* ]] && continue
    case "$rel" in /*|*..*) die "unsafe path in manifest: $rel" ;; esac
    [[ -f "$REPO/$rel" ]] || die "manifest names a missing file: $rel"
    dest="$STAGING/payload/$rel"
    mkdir -p "$(dirname "$dest")"
    cp "$REPO/$rel" "$dest"
    count=$((count + 1))
  done < "$REPO/manifest.txt"
  cp "$REPO/manifest.txt" "$STAGING/manifest.txt"
  if [[ -f "$REPO/checksums.txt" ]]; then
    cp "$REPO/checksums.txt" "$STAGING/checksums.txt"
    have_checksums=1
  fi
  log "staged $count files from the clone"
else
  # Remote install: integrity by construction (issue #7) —
  #   1. pin the mutable ref to a commit SHA so every file comes from ONE
  #      immutable snapshot (no file-by-file skew while the ref moves);
  #   2. download everything into a STAGING dir, never the live ~/.seams;
  #   3. verify each file against the snapshot's committed checksums.txt;
  #   4. swap the verified payload into place, with rollback on failure.
  if [[ -z "${SEAMS_RAW_BASE:-}" && ! "$SEAMS_REF" =~ ^[0-9a-f]{40}$ ]]; then
    api="https://api.github.com/repos/$SEAMS_REPO/commits/$SEAMS_REF"
    pin_tmp="$(mktemp)"
    if fetch_ok "$api" "$pin_tmp"; then
      sha="$(sed -n 's/^[[:space:]]*"sha"[[:space:]]*:[[:space:]]*"\([0-9a-f]\{40\}\)".*/\1/p' "$pin_tmp" | head -1)"
      if [[ -n "$sha" ]]; then
        RAW_BASE="https://raw.githubusercontent.com/$SEAMS_REPO/$sha"
        log "pinned ref '$SEAMS_REF' -> $sha"
      else
        log "WARNING: could not parse a commit SHA for '$SEAMS_REF'; installing from the mutable ref (file-level skew possible)"
      fi
    else
      log "WARNING: could not resolve '$SEAMS_REF' via the GitHub API; installing from the mutable ref (file-level skew possible)"
    fi
    rm -f "$pin_tmp"
  fi
  log "remote install from: $RAW_BASE"

  fetch "$RAW_BASE/manifest.txt" "$STAGING/manifest.txt"
  if fetch_ok "$RAW_BASE/checksums.txt" "$STAGING/checksums.txt"; then have_checksums=1
  else log "WARNING: no checksums.txt at this ref; skipping download verification"; fi

  while IFS= read -r rel; do
    rel="${rel%$'\r'}"
    [[ -z "$rel" || "$rel" == \#* ]] && continue
    case "$rel" in /*|*..*) die "unsafe path in manifest: $rel" ;; esac
    dest="$STAGING/payload/$rel"
    mkdir -p "$(dirname "$dest")"
    fetch "$RAW_BASE/$rel" "$dest"
    count=$((count + 1))
  done < "$STAGING/manifest.txt"

  if [[ "$have_checksums" == 1 ]]; then
    command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1 \
      || die "checksums.txt is present but neither sha256sum nor shasum is installed"
    verified=0
    while IFS= read -r rel; do
      rel="${rel%$'\r'}"
      [[ -z "$rel" || "$rel" == \#* ]] && continue
      want="$(awk -v p="$rel" '$2 == p {print $1; exit}' "$STAGING/checksums.txt")"
      [[ -n "$want" ]] || die "no checksum entry for $rel — refusing an unverifiable install"
      got="$(sha256_of "$STAGING/payload/$rel")"
      [[ "$got" == "$want" ]] || die "checksum mismatch for $rel (corrupt or skewed download) — nothing was installed"
      verified=$((verified + 1))
    done < "$STAGING/manifest.txt"
    log "verified $verified files against checksums.txt"
  fi
fi

chmod +x "$STAGING/payload/bin/seams.sh" 2>/dev/null || true
[[ -f "$STAGING/payload/install.sh" ]] && chmod +x "$STAGING/payload/install.sh" 2>/dev/null || true

# Swap the staged payload in (both modes). Only manifest-managed top-level
# entries are touched (user state like ~/.seams/archive is never in the
# manifest). The previous payload is kept in .previous until the swap fully
# succeeds, then removed; on a failed swap it is restored.
entries="$(cd "$STAGING/payload" && ls -1A)"
PREV="$SEAMS_HOME/.previous"
rm -rf "$PREV"; mkdir -p "$PREV"
rollback() {
  local e
  for e in $entries; do
    [[ -e "$PREV/$e" ]] || continue
    rm -rf "${SEAMS_HOME:?}/$e"
    mv "$PREV/$e" "$SEAMS_HOME/$e" 2>/dev/null || true
  done
  die "install swap failed — previous installation restored"
}
for e in $entries; do
  if [[ -e "$SEAMS_HOME/$e" || -L "$SEAMS_HOME/$e" ]]; then
    mv "$SEAMS_HOME/$e" "$PREV/$e" || rollback
  fi
  mv "$STAGING/payload/$e" "$SEAMS_HOME/$e" || rollback
done
if [[ -e "$SEAMS_HOME/manifest.txt" || -L "$SEAMS_HOME/manifest.txt" ]]; then
  mv "$SEAMS_HOME/manifest.txt" "$PREV/manifest.txt" 2>/dev/null || true
fi
mv "$STAGING/manifest.txt" "$SEAMS_HOME/manifest.txt" || rollback
if [[ "$have_checksums" == 1 ]]; then
  rm -f "$SEAMS_HOME/checksums.txt"
  mv "$STAGING/checksums.txt" "$SEAMS_HOME/checksums.txt" || true
fi
rm -rf "$PREV"
log "installed $count files into $SEAMS_HOME"

# ── Capability router binary (gh-11) ───────────────────────────────────
# Build the router from the installed sources (~/.seams/router) when cargo is
# available. Best-effort by design: routing fails closed without the binary
# (`seams route` records fail_closed and dispatch proceeds unchanged), so a
# missing toolchain or failed build must never fail the install.
# SEAMS_SKIP_ROUTER_BUILD=1 skips explicitly (CI / hermetic tests).
build_router() {
  [[ -z "${SEAMS_SKIP_ROUTER_BUILD:-}" ]] || { log "router: build skipped (SEAMS_SKIP_ROUTER_BUILD)"; return 0; }
  [[ -f "$SEAMS_HOME/router/Cargo.toml" ]] || { log "router: no sources installed; skipping"; return 0; }
  command -v cargo >/dev/null 2>&1 || {
    log "router: cargo not found; skipping build (capability routing will fail closed)."
    log "        Install Rust (https://rustup.rs), then re-run install.sh."
    return 0
  }
  # Same weights + greedy decode on either device; Metal is ~4x faster on
  # Apple Silicon (verified byte-identical by the router's live fixture tests).
  local -a features=()
  if [[ "$(uname -s)" == "Darwin" && "$(uname -m)" == "arm64" ]]; then
    features=(--features metal)
    log "router: building with Metal (Apple Silicon)"
  else
    log "router: building (CPU)"
  fi
  # Persistent target dir (dot-entry: never manifest-swapped) keeps rebuilds
  # incremental across installs.
  local target_dir="$SEAMS_HOME/.cache/router-target"
  mkdir -p "$target_dir"
  if (cd "$SEAMS_HOME/router" && CARGO_TARGET_DIR="$target_dir" cargo build --release "${features[@]+"${features[@]}"}" >/dev/null 2>&1); then
    install -m 0755 "$target_dir/release/router" "$SEAMS_HOME/bin/router" \
      || { log "WARNING: router built but could not be installed to $SEAMS_HOME/bin/router"; return 0; }
    log "router: installed $SEAMS_HOME/bin/router"
    ln -sfn "$SEAMS_HOME/bin/router" "$BIN_DIR/seams-router"
    log "linked $BIN_DIR/seams-router -> $SEAMS_HOME/bin/router"
  else
    log "WARNING: router build failed; capability routing will fail closed."
    log "         Retry manually: cd $SEAMS_HOME/router && CARGO_TARGET_DIR=$target_dir cargo build --release${features[0]:+ ${features[*]}} && install -m 0755 $target_dir/release/router $SEAMS_HOME/bin/router"
  fi
  return 0
}
build_router

# ── Optional local observability daemon ─────────────────────────────────────
# Like the router, seamsd is an optional capability: the Bash publisher is a
# silent no-op when the binary cannot be built. The daemon is deliberately a
# separate small crate so installing it never pulls in the router's ML stack.
# SEAMS_SKIP_SEAMSD_BUILD=1 keeps CI/hermetic installs from compiling it.
build_seamsd() {
  [[ -z "${SEAMS_SKIP_SEAMSD_BUILD:-}" ]] || { log "seamsd: build skipped (SEAMS_SKIP_SEAMSD_BUILD)"; return 0; }
  [[ -f "$SEAMS_HOME/seamsd/Cargo.toml" ]] || { log "seamsd: no sources installed; skipping"; return 0; }
  command -v cargo >/dev/null 2>&1 || {
    log "seamsd: cargo not found; skipping optional daemon build."
    log "        Install Rust (https://rustup.rs), then re-run install.sh."
    return 0
  }
  local target_dir="$SEAMS_HOME/.cache/seamsd-target"
  mkdir -p "$target_dir"
  log "seamsd: building optional daemon"
  if (cd "$SEAMS_HOME/seamsd" && CARGO_TARGET_DIR="$target_dir" cargo build --locked --release >/dev/null 2>&1); then
    install -m 0755 "$target_dir/release/seamsd" "$SEAMS_HOME/bin/seamsd" \
      || { log "WARNING: seamsd built but could not be installed to $SEAMS_HOME/bin/seamsd"; return 0; }
    ln -sfn "$SEAMS_HOME/bin/seamsd" "$BIN_DIR/seamsd" \
      || { log "WARNING: seamsd installed but could not be linked at $BIN_DIR/seamsd"; return 0; }
    log "seamsd: linked $BIN_DIR/seamsd -> $SEAMS_HOME/bin/seamsd"
  else
    log "WARNING: seamsd build failed; daemon observability remains disabled."
    log "         Retry manually: cd $SEAMS_HOME/seamsd && CARGO_TARGET_DIR=$target_dir cargo build --locked --release"
  fi
  return 0
}
build_seamsd

# User-facing command: ~/.local/bin/seams -> ~/.seams/bin/seams.sh (both modes).
ln -sfn "$SEAMS_HOME/bin/seams.sh" "$BIN_DIR/seams"
log "linked $BIN_DIR/seams -> $SEAMS_HOME/bin/seams.sh"

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) log "note: $BIN_DIR is not on PATH; add it so the 'seams' command works" ;;
esac
log "done ($MODE install). Try: seams --help"
