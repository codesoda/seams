#!/usr/bin/env bash
# Emit the SEAMS install manifest: repo-relative paths, one per line, that a
# remote (curl|sh) install must download into ~/.seams/<path>. install.sh
# regenerates manifest.txt from this in local-clone mode so the two stay in
# sync; the curl installer reads the committed manifest.txt.
#
# Ships: the launcher (bin/seams.sh), the dist build (build.sh + build/**, the
# shared-rendered agents), this installer (install.sh), and every template/**
# file except editor/OS cruft and *-bak backups.
set -euo pipefail

cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

emit() { if [[ -f "$1" ]]; then printf '%s\n' "$1"; fi; return 0; }

emit bin/seams.sh
emit install.sh
emit build.sh
emit VERSION

# Router crate sources (no target/, no tests): install.sh builds the
# capability-routing binary from these when cargo is available.
emit router/Cargo.toml
emit router/Cargo.lock
emit router/README.md
find router/src router/routes -type f ! -name '.DS_Store' | LC_ALL=C sort

# Optional observability daemon sources. install.sh builds this small crate
# best-effort when cargo is available; embedded web assets ship with it.
emit seamsd/Cargo.toml
emit seamsd/Cargo.lock
emit seamsd/README.md
emit seamsd/config.example.toml
if [[ -d seamsd/src ]]; then
  find seamsd/src -type f ! -name '.DS_Store' | LC_ALL=C sort
fi
if [[ -d seamsd/web ]]; then
  find seamsd/web -type f ! -name '.DS_Store' | LC_ALL=C sort
fi

# Session-roll pi extension. Installed project-locally by `seams setup` so the
# coordinator can end its session at a safe point and `seams work` relaunch it.
# Source only — node_modules and local tsconfig are dev artifacts.
emit extension/package.json
emit extension/README.md
if [[ -d extension/extensions ]]; then
  find extension/extensions -type f -name '*.ts' ! -name '.DS_Store' | LC_ALL=C sort
fi

find template build -type f \
  ! -name '.DS_Store' \
  ! -name '.env.seams' \
  ! -name '*-bak' \
  ! -name '*.legacy-bak' \
  ! -path 'template/config-generic-bak/*' \
  | LC_ALL=C sort
