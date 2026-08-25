#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Saved seam workflows (issue #75 v1, R4): SEAMS ships seam-t1/seam-t2 as
# pi-dynamic-workflows saved-workflow JSON in template/workflows/, and the
# local-install path that bakes .pi/agents also lands them in
# .pi/workflows/saved/. These scenarios prove:
#   1. the shipped JSON files are well-formed saved workflows (name matches
#      the filename stem, location=project, script starts with the meta
#      export, ships in the install manifest);
#   2. `seams build` installs them into <repo>/.pi/workflows/saved/ and
#      git-ignores /.pi/workflows;
#   3. orphaned SEAMS-owned workflows are pruned while project-added
#      workflows are never touched (sidecar-manifest pattern, as for agents).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-workflows-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() {
  printf 'Assertion failed: %s\n' "$1" >&2
  [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2
  exit 1
}
assert_file() { [[ -f "$1" ]] || fail "expected file: $1"; }

json_field() { yq -p json -o json -r "$2" "$1"; }

# ── 1. Shipped workflow sources are well-formed saved workflows ──────────────
for name in seam-t1 seam-t2; do
  src="$ROOT/template/workflows/$name.json"
  assert_file "$src"
  yq -p json -o json '.' "$src" >/dev/null 2>&1 || fail "$name.json is not valid JSON"
  [[ "$(json_field "$src" '.name')" == "$name" ]] || fail "$name.json: .name must match filename stem"
  [[ "$(json_field "$src" '.location')" == "project" ]] || fail "$name.json: .location must be 'project'"
  script="$(json_field "$src" '.script')"
  case "$script" in
    'export const meta ='*) ;;
    *) fail "$name.json: script must begin with the meta export" "${script:0:120}" ;;
  esac
  # The section-2 hard rule and R14 contract are structural: declared phases
  # and the structured gate payload must be present in the script.
  grep -q 'phases:' <<<"$script" || fail "$name.json: meta must declare phases"
  grep -q "'gate-ready'" <<<"$script" || fail "$name.json: script must return a gate-ready payload"
done
grep -q "'budget-blown'" <<<"$(json_field "$ROOT/template/workflows/seam-t1.json" '.script')" \
  || fail "seam-t1.json: script must return budget-blown as a structured status"

# ── 1b. Breadcrumb + fast-forward wiring (issue #75 R7/R14 v1) ────────────
# Every shipped seam workflow records its launch breadcrumb in Phase 0, asks
# the ledger the R14 question at phase entry through `seams workflow ff`, and
# closes out by copying the run payload into truth + recording completion.
for name in seam-t1 seam-t2; do
  script="$(json_field "$ROOT/template/workflows/$name.json" '.script')"
  grep -q "seams workflow launched" <<<"$script" \
    || fail "$name.json: Phase 0 must record the launch breadcrumb (seams workflow launched)"
  grep -q "seams workflow ff --seam" <<<"$script" \
    || fail "$name.json: phase entry must use the seams workflow ff fast-forward check"
  grep -q "seams workflow result --run-id" <<<"$script" \
    || fail "$name.json: close-out must copy the run payload (seams workflow result)"
  grep -q "seams workflow completed --run-id" <<<"$script" \
    || fail "$name.json: close-out must record the completion breadcrumb (seams workflow completed)"
done

# Both ship in the install manifest (remote installs download from it).
manifest_out="$(cd "$ROOT" && bash bin/gen-manifest.sh)"
for name in seam-t1 seam-t2; do
  grep -qxF "template/workflows/$name.json" <<<"$manifest_out" \
    || fail "gen-manifest.sh must emit template/workflows/$name.json"
done

# ── Fixture: a fake SEAMS_HOME with the real shipped workflows + one built
# agent, and a set-up project repo ────────────────────────────────────────────
HOME_DIR="$TMP_ROOT/seams-home"
mkdir -p "$HOME_DIR/template/workflows" "$HOME_DIR/build/pi/agents"
cp "$ROOT/template/workflows/"*.json "$HOME_DIR/template/workflows/"
printf -- '---\ndescription: stub agent\n---\nstub\n' >"$HOME_DIR/build/pi/agents/stub-agent.md"

REPO="$TMP_ROOT/repo"
mkdir -p "$REPO/.seams/config"
(cd "$REPO" && git init -q && git commit -q --allow-empty -m seed)
printf '[seams]\nissue = "wf-test"\n' >"$REPO/.seams/seams.toml"

run_build() { (cd "$REPO" && SEAMS_HOME="$HOME_DIR" bash "$SEAMS" --no-log build "$@" 2>&1); }

# ── 2. `seams build` lands the workflows in .pi/workflows/saved ──────────────
out="$(run_build)" || fail "seams build failed" "$out"
for name in seam-t1 seam-t2; do
  installed="$REPO/.pi/workflows/saved/$name.json"
  assert_file "$installed"
  [[ "$(json_field "$installed" '.name')" == "$name" ]] || fail "installed $name.json: bad .name"
  case "$(json_field "$installed" '.script')" in
    'export const meta ='*) ;;
    *) fail "installed $name.json: script must begin with the meta export" ;;
  esac
  diff -q "$installed" "$HOME_DIR/template/workflows/$name.json" >/dev/null \
    || fail "installed $name.json must be a byte-identical copy of the shipped source"
done
assert_file "$REPO/.pi/workflows/saved/.seams-owned"
grep -qxF "/.pi/workflows" "$REPO/.git/info/exclude" \
  || fail ".pi/workflows must be git-ignored via info/exclude"

# ── 3. Rebuild is idempotent; orphans pruned; project workflows untouched ────
printf '{"name":"my-local","description":"project-added","script":"export const meta = {}","location":"project"}\n' \
  >"$REPO/.pi/workflows/saved/my-local.json"
printf '{"name":"old-shipped","description":"","script":"export const meta = {}","location":"project"}\n' \
  >"$HOME_DIR/template/workflows/old-shipped.json"
out="$(run_build)" || fail "second seams build failed" "$out"
assert_file "$REPO/.pi/workflows/saved/old-shipped.json"
rm "$HOME_DIR/template/workflows/old-shipped.json"
out="$(run_build)" || fail "third seams build failed" "$out"
[[ -e "$REPO/.pi/workflows/saved/old-shipped.json" ]] \
  && fail "workflow removed upstream must be pruned from .pi/workflows/saved"
assert_file "$REPO/.pi/workflows/saved/my-local.json"
for name in seam-t1 seam-t2; do assert_file "$REPO/.pi/workflows/saved/$name.json"; done

# ── 3b. Workflow settings defaults (GH-84): shipped, set-when-absent ─────────
# template/workflows/settings.json installs to .pi/workflows/settings.json
# (the project-local settings file pi-dynamic-workflows reads), never into
# saved/, and a rebuild never overwrites the project's existing settings — an
# explicit persistAgentSessions: false is respected.
src_settings="$ROOT/template/workflows/settings.json"
assert_file "$src_settings"
yq -p json -o json '.' "$src_settings" >/dev/null 2>&1 || fail "settings.json is not valid JSON"
[[ "$(json_field "$src_settings" '.persistAgentSessions')" == "true" ]] \
  || fail "shipped settings must default persistAgentSessions to true (GH-84 / #75 R8)"
assert_file "$REPO/.pi/workflows/settings.json"
diff -q "$REPO/.pi/workflows/settings.json" "$HOME_DIR/template/workflows/settings.json" >/dev/null \
  || fail "installed settings.json must match the shipped source on first install"
[[ -e "$REPO/.pi/workflows/saved/settings.json" ]] \
  && fail "settings.json must never be installed as a saved workflow"
grep -qxF "settings.json" "$REPO/.pi/workflows/saved/.seams-owned" \
  && fail "settings.json must not be tracked in the saved-workflow sidecar manifest"
printf '{\n  "persistAgentSessions": false\n}\n' >"$REPO/.pi/workflows/settings.json"
out="$(run_build)" || fail "rebuild over user settings failed" "$out"
[[ "$(json_field "$REPO/.pi/workflows/settings.json" '.persistAgentSessions')" == "false" ]] \
  || fail "rebuild must never overwrite an existing settings file (set-when-absent)"
out="$(cd "$REPO" && SEAMS_HOME="$HOME_DIR" bash "$SEAMS" --no-log build --force 2>&1)" \
  || fail "forced rebuild over user settings failed" "$out"
[[ "$(json_field "$REPO/.pi/workflows/settings.json" '.persistAgentSessions')" == "false" ]] \
  || fail "even --force must not overwrite an existing settings file"
rm "$REPO/.pi/workflows/settings.json"
out="$(run_build)" || fail "rebuild after settings removal failed" "$out"
[[ "$(json_field "$REPO/.pi/workflows/settings.json" '.persistAgentSessions')" == "true" ]] \
  || fail "a deleted settings file must be reinstalled with the shipped defaults"

# ── 4. A SEAMS_HOME without template/workflows (older install) still builds ──
HOME_BARE="$TMP_ROOT/seams-home-bare"
mkdir -p "$HOME_BARE/build/pi/agents"
cp "$HOME_DIR/build/pi/agents/stub-agent.md" "$HOME_BARE/build/pi/agents/"
REPO2="$TMP_ROOT/repo2"
mkdir -p "$REPO2/.seams/config"
(cd "$REPO2" && git init -q && git commit -q --allow-empty -m seed)
printf '[seams]\nissue = "wf-bare"\n' >"$REPO2/.seams/seams.toml"
out="$(cd "$REPO2" && SEAMS_HOME="$HOME_BARE" bash "$SEAMS" --no-log build 2>&1)" \
  || fail "seams build without shipped workflows must still succeed" "$out"
[[ -d "$REPO2/.pi/workflows" ]] && fail "no shipped workflows -> no .pi/workflows dir created"

echo "seams-workflows-scenarios: OK"
