#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Install integrity scenarios (issue #7: 'Installer integrity').
# Also covers local-clone mode: it must COPY a snapshot into ~/.seams (never
# symlink back to the clone), so in-progress clone edits can't break installs.
# The remote path must stage downloads, verify them against checksums.txt,
# and swap atomically with rollback — a corrupt download must never leave a
# mixed-version ~/.seams. The remote source is simulated with file:// URLs
# against a mirror directory; running install.sh via stdin forces remote mode
# (no BASH_SOURCE file → no local-clone detection).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# Hermetic: never compile the router crate inside scenario installs (the
# skip path itself is asserted in the local-clone scenario below).
export SEAMS_SKIP_ROUTER_BUILD=1
export SEAMS_SKIP_SEAMSD_BUILD=1

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-install-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_file() { [[ -f "$1" ]] || fail "expected file: $1"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }

# pi stub: install.sh refuses to run without pi on PATH.
STUB_BIN="$TMP_ROOT/bin"
mkdir -p "$STUB_BIN"
printf '#!/usr/bin/env bash\nexit 0\n' >"$STUB_BIN/pi"
chmod +x "$STUB_BIN/pi"

# Fresh manifest + checksums for the mirror (do not touch the repo tree).
MIRROR="$TMP_ROOT/mirror"
mkdir -p "$MIRROR"
(cd "$ROOT" && bash bin/gen-manifest.sh) >"$MIRROR/manifest.txt"
while IFS= read -r rel; do
  [[ -z "$rel" || "$rel" == \#* ]] && continue
  mkdir -p "$MIRROR/$(dirname "$rel")"
  cp "$ROOT/$rel" "$MIRROR/$rel"
done <"$MIRROR/manifest.txt"
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}
: >"$MIRROR/checksums.txt"
while IFS= read -r rel; do
  [[ -z "$rel" || "$rel" == \#* ]] && continue
  printf '%s  %s\n' "$(sha256_of "$MIRROR/$rel")" "$rel" >>"$MIRROR/checksums.txt"
done <"$MIRROR/manifest.txt"

HOME_DIR="$TMP_ROOT/seams-home"
BIN_DIR="$TMP_ROOT/local-bin"

remote_install() {
  PATH="$STUB_BIN:$PATH" SEAMS_HOME="$HOME_DIR" SEAMS_BIN_DIR="$BIN_DIR" \
    SEAMS_RAW_BASE="file://$MIRROR" bash <"$ROOT/install.sh" 2>&1
}

# ── 1. Happy path: staged, verified, installed ───────────────────────────────
out="$(remote_install)" || fail "remote install failed" "$out"
assert_contains "$out" "verified" "install verifies against checksums.txt"
assert_file "$HOME_DIR/bin/seams.sh"
assert_file "$HOME_DIR/VERSION"
assert_file "$HOME_DIR/manifest.txt"
assert_file "$HOME_DIR/checksums.txt"
[[ -x "$HOME_DIR/bin/seams.sh" ]] || fail "installed seams.sh must be executable"
[[ -e "$HOME_DIR/.previous" ]] && fail "successful install must clean up .previous"
diff -q "$HOME_DIR/VERSION" "$ROOT/VERSION" >/dev/null || fail "installed VERSION differs from source"

# ── 2. Corrupt download: fail hard, roll back, leave the old install intact ──
old_version="$(cat "$HOME_DIR/VERSION")"
old_sum="$(sha256_of "$HOME_DIR/bin/seams.sh")"
printf '\n# tampered\n' >>"$MIRROR/bin/seams.sh"          # content no longer matches checksums.txt
printf '9.9.9-tampered\n' >"$MIRROR/VERSION"               # ...and VERSION drifts too
sha_v="$(sha256_of "$MIRROR/VERSION")"                     # give VERSION a *valid* checksum so only
awk -v s="$sha_v" '$2=="VERSION"{print s"  VERSION";next}1' "$MIRROR/checksums.txt" >"$MIRROR/checksums.tmp" \
  && mv "$MIRROR/checksums.tmp" "$MIRROR/checksums.txt"    # bin/seams.sh trips the verification
out="$(remote_install)" && fail "install with a corrupt file must fail" "$out"
assert_contains "$out" "checksum mismatch" "corruption is named"
[[ "$(cat "$HOME_DIR/VERSION")" == "$old_version" ]] || fail "failed install must not change VERSION"
[[ "$(sha256_of "$HOME_DIR/bin/seams.sh")" == "$old_sum" ]] || fail "failed install must not change the live payload"
[[ -e "$HOME_DIR/.previous" ]] && fail "failed verification must not leave .previous (nothing was swapped)"

# ── 3. Missing checksum entry: refuse the unverifiable install ───────────────
cp "$ROOT/bin/seams.sh" "$MIRROR/bin/seams.sh"   # undo the scenario-2 tampering
grep -v '  VERSION$' "$MIRROR/checksums.txt" >"$MIRROR/checksums.tmp" && mv "$MIRROR/checksums.tmp" "$MIRROR/checksums.txt"
out="$(remote_install)" && fail "install with a missing checksum entry must fail" "$out"
assert_contains "$out" "no checksum entry" "missing entry is named"

# ── 4. Local-clone install: copies (never symlinks), replaces old symlinked
#     installs, and preserves user state ────────────────────────────────
CLONE="$TMP_ROOT/clone"
mkdir -p "$CLONE"
(cd "$ROOT" && git ls-files -z | xargs -0 tar cf -) | (cd "$CLONE" && tar xf -)
LOCAL_HOME="$TMP_ROOT/local-home"
LOCAL_BIN="$TMP_ROOT/local-home-bin"
# Simulate a pre-existing OLD-style symlinked install plus user state.
mkdir -p "$LOCAL_HOME/bin" "$LOCAL_HOME/archive"
ln -sfn "$CLONE/bin/seams.sh" "$LOCAL_HOME/bin/seams.sh"
ln -sfn "$CLONE/template" "$LOCAL_HOME/template"
ln -sfn "$CLONE/build" "$LOCAL_HOME/build"
echo userdata >"$LOCAL_HOME/archive/keep.txt"
out="$(PATH="$STUB_BIN:$PATH" SEAMS_HOME="$LOCAL_HOME" SEAMS_BIN_DIR="$LOCAL_BIN" bash "$CLONE/install.sh" 2>&1)" \
  || fail "local install failed" "$out"
assert_contains "$out" "staged" "local install stages a payload"
for p in bin/seams.sh template build VERSION install.sh manifest.txt; do
  [[ -L "$LOCAL_HOME/$p" ]] && fail "local install must not symlink: $p"
  [[ -e "$LOCAL_HOME/$p" ]] || fail "local install missing: $p"
done
[[ -x "$LOCAL_HOME/bin/seams.sh" ]] || fail "local-installed seams.sh must be executable"
# Router: sources ship in the payload; the build is explicitly skipped here.
assert_contains "$out" "router: build skipped" "router build honors SEAMS_SKIP_ROUTER_BUILD"
assert_contains "$out" "seamsd: build skipped" "daemon build honors SEAMS_SKIP_SEAMSD_BUILD"
assert_file "$LOCAL_HOME/router/Cargo.toml"
assert_file "$LOCAL_HOME/router/routes/seams-v1.json"
[[ -e "$LOCAL_HOME/bin/router" ]] && fail "skipped build must not install a router binary"
[[ "$(cat "$LOCAL_HOME/archive/keep.txt")" == "userdata" ]] || fail "local install must preserve user state"
[[ -e "$LOCAL_HOME/.previous" ]] && fail "successful local install must clean up .previous"
# Snapshot semantics: editing the clone must not change the install.
sum_before="$(sha256_of "$LOCAL_HOME/bin/seams.sh")"
printf '\n# clone drift\n' >>"$CLONE/bin/seams.sh"
[[ "$(sha256_of "$LOCAL_HOME/bin/seams.sh")" == "$sum_before" ]] \
  || fail "editing the clone must not affect the installed snapshot"

echo "seams-install-scenarios: OK"
