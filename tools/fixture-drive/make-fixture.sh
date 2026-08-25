#!/usr/bin/env bash
# make-fixture.sh — materialize a hermetic fixture-drive scratch root.
#
# Builds everything a drive needs, touching nothing outside --root:
#   <root>/home, <root>/bin   scratch seams install of the commit under test
#   <root>/fixture            frozen toy project (greet.py) with git baseline
#   <root>/origin.git         local bare remote (pushes work, nothing leaves)
#   <root>/stub/gh            gh stub (PR create/view/api faked, calls logged)
#   <root>/env                sourceable environment for drive/prep scripts
#
# usage: make-fixture.sh [--root <dir>] [--seams <checkout>]
#   --root   scratch root (default: mktemp -d /tmp/fixture-drive.XXXX)
#   --seams  seams checkout to install from (default: this script's repo)
#
# Harvested from the GH-75 exit-criteria drive (issue #80). Fixture v1:
# any change to fixture-src/ or the ledger prep breaks longitudinal
# comparability and must bump FIXTURE_VERSION (new results series).
set -euo pipefail

FIXTURE_VERSION=1
HERE="$(cd "$(dirname "$0")" && pwd)"
SEAMS_SRC="$(cd "$HERE/../.." && pwd)"
ROOT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --seams) SEAMS_SRC="$(cd "$2" && pwd)"; shift 2 ;;
    *) echo "usage: make-fixture.sh [--root <dir>] [--seams <checkout>]" >&2; exit 1 ;;
  esac
done
[[ -n "$ROOT" ]] || ROOT="$(mktemp -d /tmp/fixture-drive.XXXX)"
mkdir -p "$ROOT"
ROOT="$(cd "$ROOT" && pwd)"
log() { printf '[make-fixture] %s\n' "$*" >&2; }

[[ -x "$SEAMS_SRC/install.sh" ]] || { log "no install.sh at $SEAMS_SRC"; exit 1; }

# 1. Scratch install of the seams commit under test (router/seamsd skipped:
#    drives exercise the CLI + workflows, not the optional binaries).
log "installing seams from $SEAMS_SRC"
( cd "$SEAMS_SRC" && \
  SEAMS_HOME="$ROOT/home" SEAMS_BIN_DIR="$ROOT/bin" \
  SEAMS_SKIP_ROUTER_BUILD=1 SEAMS_SKIP_SEAMSD_BUILD=1 ./install.sh ) >/dev/null
SEAMS_SHA="$(git -C "$SEAMS_SRC" rev-parse HEAD 2>/dev/null || echo unknown)"
SEAMS_DIRTY=""
[[ -z "$(git -C "$SEAMS_SRC" status --porcelain 2>/dev/null)" ]] || SEAMS_DIRTY="-dirty"

# 2. Frozen fixture project + local bare origin.
log "materializing fixture project (v$FIXTURE_VERSION)"
rm -rf "$ROOT/fixture" "$ROOT/origin.git"
cp -R "$HERE/fixture-src" "$ROOT/fixture"
chmod +x "$ROOT/fixture/test.sh"
git init -q -b main "$ROOT/fixture"
git -C "$ROOT/fixture" add -A
git -C "$ROOT/fixture" -c user.name=fixture -c user.email=fixture@localhost \
  commit -qm "baseline: greet fixture (v$FIXTURE_VERSION)"
git init -q --bare "$ROOT/origin.git"
git -C "$ROOT/fixture" remote add origin "$ROOT/origin.git"
git -C "$ROOT/fixture" push -q -u origin main

# 3. gh stub on PATH for everything the drive spawns.
mkdir -p "$ROOT/stub" "$ROOT/gh-state/prs"
cp "$HERE/stub/gh" "$ROOT/stub/gh"
chmod +x "$ROOT/stub/gh"

# 4. Provision .seams in the fixture and bake agents + saved workflows.
log "provisioning .seams + seams build"
mkdir -p "$ROOT/fixture/.seams/FIX-75/records"
cp -R "$ROOT/home/template/config" "$ROOT/fixture/.seams/config" 2>/dev/null \
  || cp -R "$SEAMS_SRC/template/config" "$ROOT/fixture/.seams/config"
cat > "$ROOT/fixture/.seams/seams.toml" <<TOML
[seams]
issue = "FIX-75"
plan = "docs/plans/master.md"
branch_prefix = "feat/fix75-"
TOML
( cd "$ROOT/fixture" && \
  PATH="$ROOT/bin:$ROOT/stub:$PATH" SEAMS_HOME="$ROOT/home" SEAMS_NO_DAEMON=1 \
  seams build ) >/dev/null

for wf in seam-t1 seam-t2; do
  if [[ ! -f "$ROOT/fixture/.pi/workflows/saved/$wf.json" ]]; then
    log "WARNING: $wf.json missing from .pi/workflows/saved — the seams commit"
    log "         under test predates the #75 stack; drives will not launch."
  fi
done

# 5. Sourceable environment + provenance for collect.sh.
cat > "$ROOT/env" <<ENV
export FIXTURE_DRIVE_ROOT="$ROOT"
export PATH="$ROOT/bin:$ROOT/stub:\$PATH"
export SEAMS_HOME="$ROOT/home"
export SEAMS_NO_DAEMON=1
ENV
cat > "$ROOT/provenance.json" <<JSON
{"fixture_version": $FIXTURE_VERSION, "seams_sha": "$SEAMS_SHA$SEAMS_DIRTY", "seams_src": "$SEAMS_SRC"}
JSON

log "done — scratch root: $ROOT"
log "next: prep-ledger.sh --root $ROOT && drive.sh --root $ROOT t2"
printf '%s\n' "$ROOT"
