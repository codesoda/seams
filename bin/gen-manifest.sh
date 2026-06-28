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

emit() { [[ -f "$1" ]] && printf '%s\n' "$1"; }

emit bin/seams.sh
emit install.sh
emit build.sh
emit VERSION

find template build -type f \
  ! -name '.DS_Store' \
  ! -name '.env.seams' \
  ! -name '*-bak' \
  ! -name '*.legacy-bak' \
  ! -path 'template/config-generic-bak/*' \
  | LC_ALL=C sort
