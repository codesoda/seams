#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
out="$(python3 greet.py World)"
[[ "$out" == "Hello, World!" ]] || { echo "FAIL: greet: $out"; exit 1; }
echo "PASS: greet basic"
