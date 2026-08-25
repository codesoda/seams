#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1
export SEAMS_SKIP_PI_EXTENSION=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
BASE_PATH="$PATH"
NO_SEAMS_PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
command -v yq >/dev/null 2>&1 || { echo "yq required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-tools-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }

make_repo() {
  local name="$1" repo
  repo="$TMP_ROOT/$name"
  mkdir -p "$repo/.seams"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS tools test"
  git -C "$repo" config user.email "seams-tools@example.test"
  printf '# fixture\n' >"$repo/README.md"
  git -C "$repo" add README.md
  git -C "$repo" commit -qm seed
  printf '%s' "$repo"
}

seed() {
  local repo="$1" issue="${2:-tools-test}"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$issue"
branch_prefix = "feat/$issue-"
TOML
}

run_tools() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" tools "$@" 2>&1); }
run_tool() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" tool "$@" 2>&1); }

# The shipped baseline: required seams, plus the optional helpers the default
# agent prompts lean on — `discuss` (every human gate) and `gh` (handoff, PR
# creation, ci-watch, pr-feedback). Anything beyond that remains explicit
# through hooks or custom config.
test_seams_only_default() {
  local repo out json stub
  repo="$(make_repo seams-only-default)"; seed "$repo" seams-only-default
  (cd "$repo" && "$SEAMS" setup --no-worktree >/dev/null 2>&1) || fail "seams-only setup failed"
  assert_eq "$(yq -p toml -oy -r '.tools.required | join(",")' "$repo/.seams/seams.toml")" seams "baseline required tool"
  assert_eq "$(yq -p toml -oy -r '(.tools.optional // []) | join(",")' "$repo/.seams/seams.toml")" "discuss,gh" \
    "baseline optional helpers are the prompt-referenced discuss + gh"
  # Re-running setup must not duplicate the seeded defaults, and a
  # project-added optional tool survives the re-seed untouched.
  (cd "$repo" && "$SEAMS" tool add customtool >/dev/null 2>&1) || fail "custom tool add failed"
  (cd "$repo" && "$SEAMS" setup --no-worktree >/dev/null 2>&1) || fail "seams-only re-setup failed"
  assert_eq "$(yq -p toml -oy -r '(.tools.optional // []) | join(",")' "$repo/.seams/seams.toml")" "discuss,gh,customtool" \
    "re-setup is idempotent and preserves project-added optional tools"
  (cd "$repo" && "$SEAMS" tool add gh >/dev/null 2>&1) || fail "tool add gh over seeded default failed"
  assert_eq "$(yq -p toml -oy -r '(.tools.optional // []) | join(",")' "$repo/.seams/seams.toml")" "discuss,gh,customtool" \
    "tool add over a seeded default stays a no-op"
  stub="$TMP_ROOT/seams-only-bin"; mkdir -p "$stub"; ln -s "$SEAMS" "$stub/seams"
  out="$(cd "$repo" && PATH="$stub:$BASE_PATH" "$SEAMS" tools 2>&1)" || fail "seams-only tools packet failed" "$out"
  assert_contains "$out" "seams: available $stub/seams" "baseline packet nudges SEAMS availability"
  assert_contains "$out" "discuss:" "seeded discuss appears in the packet"
  assert_contains "$out" "gh:" "seeded gh appears in the packet"
  for name in git pi inspect op wrangler cloudflared; do
    assert_not_contains "$out" "$name:" "non-baseline helper $name must remain absent"
  done
  json="$(cd "$repo" && PATH="$stub:$BASE_PATH" "$SEAMS" tools --json 2>&1)" || fail "seams-only JSON packet failed" "$json"
  printf '%s' "$json" | yq -p json -e '
    .schema == "seams.tools.v1" and .ok == true and
    .required_available == true and (.tools | tag) == "!!seq" and
    (.tools | length) == 4 and
    .tools[0].name == "seams" and .tools[0].requirement == "required" and .tools[0].available == true and
    .tools[1].name == "discuss" and .tools[1].requirement == "optional" and
    .tools[2].name == "gh" and .tools[2].requirement == "optional" and
    .tools[3].name == "customtool" and .tools[3].requirement == "optional" and
    (.missing_required | tag) == "!!seq" and (.missing_required | length) == 0
  ' >/dev/null || fail "seams-only JSON contract changed" "$json"
  echo "ok: tool inventory defaults to seams + prompt-referenced discuss/gh"
}

# Config discovery is bounded by the nearest Git checkout. A nested repository
# must never inherit an outer checkout's explicit capabilities.
test_nested_checkout_isolation() {
  local outer inner out rc
  outer="$(make_repo nested-outer)"
  cat >"$outer/.seams/seams.toml" <<'TOML'
[seams]
issue = "nested-outer"
[tools]
optional = ["parent-only-helper"]
TOML
  inner="$outer/nested-repo"
  mkdir -p "$inner/subdir"
  git init -q "$inner"
  git -C "$inner" config user.name "SEAMS nested tools test"
  git -C "$inner" config user.email "seams-nested-tools@example.test"
  printf '# inner fixture\n' >"$inner/README.md"
  git -C "$inner" add README.md
  git -C "$inner" commit -qm seed

  rc=0; out="$(cd "$inner/subdir" && "$SEAMS" tools --json 2>/dev/null)" || rc=$?
  assert_eq "$rc" 2 "unconfigured nested checkout exit"
  assert_eq "$(yq -p json -oy -r '.error.code' <<<"$out")" not_setup "nested checkout does not inherit outer config"
  assert_not_contains "$out" parent-only-helper "outer tool must not cross nested Git boundary"
  echo "ok: config discovery stops at the current checkout root"
}

# PATH resolution, order, JSON types, required/optional exits, and builtins.
test_packets_and_exits() {
  local repo stub out rc json
  repo="$(make_repo packets)"; stub="$TMP_ROOT/packet-bin"; mkdir -p "$stub"
  cat >"$stub/alpha-tool" <<'STUB'
#!/usr/bin/env bash
printf 'EXECUTED\n' >>"${TOOL_EXEC_LOG:?}"
STUB
  chmod +x "$stub/alpha-tool"
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "packets"
[tools]
required = ["alpha-tool"]
optional = ["missing-optional", "printf"]
TOML
  : >"$TMP_ROOT/tool-exec.log"
  out="$(cd "$repo" && PATH="$stub:$BASE_PATH" TOOL_EXEC_LOG="$TMP_ROOT/tool-exec.log" "$SEAMS" tools)" \
    || fail "missing optional should exit 0" "$out"
  assert_contains "$out" "alpha-tool: available $stub/alpha-tool" "resolved path"
  assert_contains "$out" 'missing-optional: unavailable' "optional unavailable"
  assert_contains "$out" 'printf: unavailable' "builtin excluded"
  [[ ! -s "$TMP_ROOT/tool-exec.log" ]] || fail "configured executable was invoked" "$(cat "$TMP_ROOT/tool-exec.log")"

  json="$(cd "$repo" && PATH="$stub:$BASE_PATH" TOOL_EXEC_LOG="$TMP_ROOT/tool-exec.log" "$SEAMS" tools --json)" \
    || fail "JSON packet failed" "$json"
  printf '%s' "$json" | yq -p json -e '
    .schema == "seams.tools.v1" and .ok == true and
    (.required_available | tag) == "!!bool" and .required_available == true and
    (.tools | tag) == "!!seq" and (.tools | length) == 3 and
    .tools[0].name == "alpha-tool" and .tools[0].requirement == "required" and
    .tools[0].available == true and (.tools[0].path | tag) == "!!str" and
    .tools[1].name == "missing-optional" and .tools[1].available == false and
    (.tools[1].path | tag) == "!!null" and .tools[2].name == "printf" and
    (.missing_required | tag) == "!!seq" and (.missing_required | length) == 0
  ' >/dev/null || fail "seams.tools.v1 type/order contract changed" "$json"

  yq -p toml -o toml -i '.tools.required += ["missing-required"]' "$repo/.seams/seams.toml"
  rc=0; out="$(cd "$repo" && PATH="$stub:$BASE_PATH" TOOL_EXEC_LOG="$TMP_ROOT/tool-exec.log" "$SEAMS" tools)" || rc=$?
  assert_eq "$rc" 1 "missing required text exit"
  assert_contains "$out" 'Missing required: missing-required' "required summary"
  assert_contains "$out" 'missing-optional: unavailable' "complete packet after required failure"
  rc=0; json="$(cd "$repo" && PATH="$stub:$BASE_PATH" TOOL_EXEC_LOG="$TMP_ROOT/tool-exec.log" "$SEAMS" tools --json)" || rc=$?
  assert_eq "$rc" 1 "missing required JSON exit"
  assert_eq "$(yq -p json -oy -r '.required_available' <<<"$json")" false "required_available"
  assert_eq "$(yq -p json -oy -r '.missing_required[0]' <<<"$json")" missing-required "missing_required order"
  echo "ok: packets preserve order/types and required exit semantics"
}

# Strict validation rejects shell data before lookup or mutation.
test_validation_and_injection() {
  local repo out rc before marker="$TMP_ROOT/INJECTION-RAN" bad
  repo="$(make_repo validation)"; seed "$repo" validation
  local -a bad_names=("" "-x" "." ".." "a/b" "two words" 'bad;name' '$(touch INJECTION-RAN)')
  for bad in "${bad_names[@]}"; do
    cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "validation"
[tools]
optional = ["$bad"]
TOML
    rc=0; out="$(cd "$repo" && "$SEAMS" tools --json 2>/dev/null)" || rc=$?
    assert_eq "$rc" 2 "invalid name '$bad' exit"
    assert_eq "$(yq -p json -oy -r '.ok' <<<"$out")" false "invalid JSON packet ok"
  done
  [[ ! -e "$marker" && ! -e "$repo/INJECTION-RAN" ]] || fail "malicious name executed"
  cat >"$repo/.seams/seams.toml" <<'TOML'
[tools]
optional = ["line\nbreak"]
TOML
  rc=0; out="$(run_tools "$repo" --json)" || rc=$?
  assert_eq "$rc" 2 "newline-containing name exit"
  assert_contains "$out" 'invalid tool name' "newline name diagnostic"

  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "validation"
[tools]
required = ["dup", "dup"]
TOML
  rc=0; out="$(run_tools "$repo")" || rc=$?; assert_eq "$rc" 2 "within-list duplicate exit"
  assert_contains "$out" "duplicate required tool 'dup'" "duplicate diagnostic"
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "validation"
[tools]
required = ["both"]
optional = ["both"]
TOML
  rc=0; out="$(run_tools "$repo")" || rc=$?; assert_eq "$rc" 2 "cross-list duplicate exit"
  assert_contains "$out" "declared both required and optional" "cross-list diagnostic"
  for body in '[tools]
unknown = []' '[tools]
required = "x"' '[tools]
optional = [1]' 'broken = [' 'broken = "unterminated' '[[tools]]
optional = ["x"]' '[tools]
optional = ["a"]
optional = ["b"]' '[tools]
optional = ["a" # missing comma
"b"]'; do
    printf '%b\n' "$body" >"$repo/.seams/seams.toml"
    rc=0; out="$(run_tools "$repo" --json)" || rc=$?
    assert_eq "$rc" 2 "invalid TOML shape exit"
    printf '%s' "$out" | yq -p json -e '.schema == "seams.tools.v1" and .ok == false and .error.code == "invalid_config"' >/dev/null \
      || fail "invalid config did not emit valid JSON" "$out"
  done
  echo "ok: malformed and shell-significant names are rejected as data"
}

# The packet validates the complete TOML document (not just [tools]) and uses
# TOML-decoded strings as inert executable basenames.
test_complete_toml_validation_and_decoding() {
  local repo out rc stub log="$TMP_ROOT/decoded-tool.log"
  repo="$(make_repo strict-toml)"

  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "first"
issue = "second"
[tools]
optional = []
TOML
  rc=0; out="$(run_tools "$repo" --json)" || rc=$?
  assert_eq "$rc" 2 "duplicate key outside tools exit"
  printf '%s' "$out" | yq -p json -e '.ok == false and .error.code == "invalid_config"' >/dev/null \
    || fail "duplicate global key did not fail closed" "$out"

  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = this is not valid TOML
[tools]
optional = []
TOML
  rc=0; out="$(run_tools "$repo" --json)" || rc=$?
  assert_eq "$rc" 2 "invalid bare value outside tools exit"
  printf '%s' "$out" | yq -p json -e '.ok == false and .error.code == "invalid_config"' >/dev/null \
    || fail "invalid global value did not fail closed" "$out"

  stub="$TMP_ROOT/decoded-bin"; mkdir -p "$stub"; : >"$log"
  cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
printf 'EXECUTED\n' >>"${DECODED_TOOL_LOG:?}"
STUB
  chmod +x "$stub/gh"
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "decoded"
[tools]
optional = ["\u0067h"]
TOML
  out="$(cd "$repo" && PATH="$stub:$BASE_PATH" DECODED_TOOL_LOG="$log" "$SEAMS" tools --json)" \
    || fail "valid escaped tool name failed" "$out"
  printf '%s' "$out" | yq -p json -e \
    '.ok == true and .tools[0].name == "gh" and .tools[0].available == true' >/dev/null \
    || fail "escaped TOML string was not decoded before lookup" "$out"
  [[ ! -s "$log" ]] || fail "decoded configured executable was invoked" "$(cat "$log")"
  echo "ok: complete TOML is strict and basic-string escapes are decoded"
}

# Presence checks may locate service CLIs but must not execute any of them.
test_no_invocation_or_network() {
  local repo stub name out log="$TMP_ROOT/no-invoke.log"
  repo="$(make_repo no-invoke)"; stub="$TMP_ROOT/no-invoke-bin"; mkdir -p "$stub"; : >"$log"
  for name in git yq python3 gh op wrangler cloudflared discuss inspect; do
    cat >"$stub/$name" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$0 $*" >>"${NO_INVOKE_LOG:?}"
exit 99
STUB
    chmod +x "$stub/$name"
  done
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "no-invoke"
[tools]
optional = ["git", "yq", "python3", "gh", "op", "wrangler", "cloudflared", "discuss", "inspect"]
TOML
  out="$(cd "$repo" && PATH="$stub:$NO_SEAMS_PATH" NO_INVOKE_LOG="$log" "$SEAMS" tools)" \
    || fail "PATH-only packet failed" "$out"
  [[ ! -s "$log" ]] || fail "tools packet invoked a configured executable/service" "$(cat "$log")"
  for name in git yq python3 gh op wrangler cloudflared discuss inspect; do
    assert_contains "$out" "$name: available $stub/$name" "$name PATH result"
  done
  echo "ok: packet performs no executable, auth, version, or network invocation"
}

# Parser execution is part of the no-invocation contract too. The runtime check
# declares parser-named tools behind hostile PATH stubs; the source guard catches
# the fixed absolute interpreter bypass that those stubs cannot intercept.
test_no_external_parser() {
  local repo out stub log="$TMP_ROOT/no-parser.log"
  repo="$(make_repo no-parser)"; stub="$TMP_ROOT/no-parser-bin"; mkdir -p "$stub"; : >"$log"
  for name in python3 yq; do
    cat >"$stub/$name" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$0 $*" >>"${NO_PARSER_LOG:?}"
exit 99
STUB
    chmod +x "$stub/$name"
  done
  cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "no-parser"
[tools]
optional = ["python3", "yq"]
TOML
  out="$(cd "$repo" && PATH="$stub:$NO_SEAMS_PATH" NO_PARSER_LOG="$log" "$SEAMS" tools)" \
    || fail "pure-Bash tools packet failed" "$out"
  [[ ! -s "$log" ]] || fail "tools parsing invoked a PATH parser" "$(cat "$log")"
  assert_contains "$out" "python3: available $stub/python3" "parser-named tool is inventoried only"
  assert_contains "$out" "yq: available $stub/yq" "yq is inventoried only"
  if grep -Eq '_tools_load_file_tomllib|(^|[[:space:]])/(opt/homebrew|usr/local|usr|home/linuxbrew)/[^[:space:]]*python3([^[:alnum:]_]|$)|python3[[:space:]]+-I[[:space:]]+-' "$SEAMS"; then
    fail "seams tools retains an external parser execution path" "$(grep -En '_tools_load_file_tomllib|python3' "$SEAMS")"
  fi
  grep -q 'tools_load_file_path_only_fallback "$file"' "$SEAMS" \
    || fail "PATH-only loader no longer delegates directly to the Bash parser"
  echo "ok: tools parsing executes no external parser"
}

# Public mutation is atomic/idempotent and preserves unrelated config.
test_tool_add() {
  local repo out before after rc p1 p2
  out="$("$SEAMS" tools --help 2>&1)" || fail "tools help failed" "$out"
  assert_contains "$out" 'Usage: seams tools [--json]' "tools help"
  out="$("$SEAMS" tool add --help 2>&1)" || fail "tool add help failed" "$out"
  assert_contains "$out" 'Usage: seams tool add <name>' "tool add help"
  rc=0; out="$("$SEAMS" tool unknown 2>&1)" || rc=$?; assert_eq "$rc" 2 "unknown tool subcommand exit"
  repo="$(make_repo tool-add-missing)"; rm -f "$repo/.seams/seams.toml"
  rc=0; out="$(run_tool "$repo" add custom-cli)" || rc=$?; assert_eq "$rc" 2 "tool add without session exit"
  repo="$(make_repo tool-add)"; cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "tool-add"
hints = ["keep me"]
[extra]
answer = 42
TOML
  out="$(run_tool "$repo" add custom-cli)" || fail "tool add failed" "$out"
  assert_eq "$(yq -p toml -oy -r '.tools.optional[0]' "$repo/.seams/seams.toml")" custom-cli "optional add"
  assert_eq "$(yq -p toml -oy -r '.extra.answer' "$repo/.seams/seams.toml")" 42 "unrelated TOML preserved"
  before="$(shasum -a 256 "$repo/.seams/seams.toml")"
  out="$(run_tool "$repo" add custom-cli)" || fail "idempotent add failed" "$out"
  after="$(shasum -a 256 "$repo/.seams/seams.toml")"; assert_eq "$after" "$before" "idempotent add byte identity"
  yq -p toml -o toml -i '.tools.required = ["must-have"]' "$repo/.seams/seams.toml"
  before="$(shasum -a 256 "$repo/.seams/seams.toml")"
  out="$(run_tool "$repo" add must-have)" || fail "required no-op failed" "$out"
  assert_contains "$out" 'already configured as required' "required no-op classification"
  after="$(shasum -a 256 "$repo/.seams/seams.toml")"; assert_eq "$after" "$before" "required no-op byte identity"
  rc=0; out="$(run_tool "$repo" add 'bad;touch')" || rc=$?; assert_eq "$rc" 2 "invalid add exit"
  assert_eq "$(shasum -a 256 "$repo/.seams/seams.toml")" "$before" "invalid add no write"
  (cd "$repo" && "$SEAMS" tool add concurrent-a >/dev/null 2>&1) & p1=$!
  (cd "$repo" && "$SEAMS" tool add concurrent-b >/dev/null 2>&1) & p2=$!
  wait "$p1" || fail "first concurrent tool add failed"
  wait "$p2" || fail "second concurrent tool add failed"
  assert_eq "$(yq -p toml -oy -r '[.tools.optional[] | select(. == "concurrent-a" or . == "concurrent-b")] | length' "$repo/.seams/seams.toml")" 2 "concurrent additions preserved"
  echo "ok: tool add is atomic, idempotent, concurrent-safe, and classification-safe"
}

# Explicit/default custom config merge only [tools], preserves additions, and
# reserves seams.toml as control input rather than a linked config partial.
test_setup_merges() {
  local repo cfg out before
  repo="$(make_repo explicit-merge)"; seed "$repo" explicit-merge
  "$SEAMS" tool --help >/dev/null
  cfg="$repo/custom-config"; mkdir -p "$cfg"
  cat >>"$repo/.seams/seams.toml" <<'TOML'
[tools]
optional = ["session-first", "shared"]
TOML
  cat >"$cfg/seams.toml" <<'TOML'
[seams]
issue = "must-not-win"
done = true
[tools]
required = ["required-custom"]
optional = ["shared", "config-last"]
TOML
  (cd "$repo" && "$SEAMS" setup --config custom-config --no-worktree >/dev/null 2>&1) \
    || fail "explicit custom config merge failed"
  assert_eq "$(yq -p toml -oy -r '.seams.issue' "$repo/.seams/seams.toml")" explicit-merge "source [seams] ignored"
  assert_eq "$(yq -p toml -oy -r '.seams.done // false' "$repo/.seams/seams.toml")" false "source done ignored"
  assert_eq "$(yq -p toml -oy -r '.tools.required | join(",")' "$repo/.seams/seams.toml")" 'seams,required-custom' "baseline plus required merge"
  assert_eq "$(yq -p toml -oy -r '.tools.optional | join(",")' "$repo/.seams/seams.toml")" 'session-first,shared,config-last,discuss,gh' "stable optional union (config merge first, seeded defaults appended)"
  [[ ! -e "$repo/.seams/config/seams.toml" ]] || fail "custom seams.toml was linked as a config partial"
  (cd "$repo" && "$SEAMS" tool add hook-added >/dev/null 2>&1)
  (cd "$repo" && "$SEAMS" setup --config custom-config --no-worktree >/dev/null 2>&1) \
    || fail "explicit setup rerun failed"
  assert_eq "$(yq -p toml -oy -r '.tools.optional | join(",")' "$repo/.seams/seams.toml")" 'session-first,shared,config-last,discuss,gh,hook-added' "rerun preserves additions and seeded defaults"

  repo="$(make_repo default-merge)"; seed "$repo" default-merge
  cfg="$repo/docs/seams_config"; mkdir -p "$cfg"
  cat >"$cfg/seams.toml" <<'TOML'
[tools]
optional = ["from-default-location"]
TOML
  out="$(cd "$repo" && printf '\n' | "$SEAMS" setup --no-worktree 2>&1)" \
    || fail "accepted default-location config merge failed" "$out"
  assert_eq "$(yq -p toml -oy -r '.tools.optional[0]' "$repo/.seams/seams.toml")" from-default-location "default-location merge"

  repo="$(make_repo merge-conflict)"; seed "$repo" merge-conflict
  cfg="$repo/conflict"; mkdir -p "$cfg"
  cat >>"$repo/.seams/seams.toml" <<'TOML'
[tools]
required = ["conflicted"]
TOML
  cat >"$cfg/seams.toml" <<'TOML'
[tools]
optional = ["conflicted"]
TOML
  if (cd "$repo" && "$SEAMS" setup --config conflict --no-worktree >/dev/null 2>&1); then
    fail "required/optional setup conflict should fail"
  fi
  assert_eq "$(yq -p toml -oy -r '.tools.required | join(",")' "$repo/.seams/seams.toml")" 'seams,conflicted' "conflict preserves destination plus baseline"

  repo="$(make_repo invalid-custom)"; seed "$repo" invalid-custom
  cfg="$repo/invalid-config"; mkdir -p "$cfg"
  cat >"$cfg/seams.toml" <<'TOML'
[tools]
optional = ["bad;name"]
TOML
  before="$(shasum -a 256 "$repo/.seams/seams.toml")"
  if (cd "$repo" && "$SEAMS" setup --config invalid-config --no-worktree >/dev/null 2>&1); then
    fail "invalid custom tool declaration should fail setup"
  fi
  assert_eq "$(shasum -a 256 "$repo/.seams/seams.toml")" "$before" "invalid custom config rejected before setup write"
  echo "ok: explicit/default config merges preserve project additions"
}

# A selected custom tools declaration is validated before fresh setup creates
# either its worktree or its branch, for explicit and accepted-default config.
test_invalid_fresh_config_is_preflighted() {
  local repo cfg out rc branch wt

  repo="$(make_repo invalid-fresh-explicit)"
  cfg="$repo/custom-config"; mkdir -p "$cfg"
  cat >"$cfg/seams.toml" <<'TOML'
[tools]
optional = ["bad;name"]
TOML
  branch=feat/demo-explicit; wt="$repo/.worktrees/demo-explicit"
  rc=0
  out="$(cd "$repo" && printf 'demo-explicit\n\n' | SHELL=/usr/bin/true "$SEAMS" setup --config custom-config 2>&1)" || rc=$?
  assert_eq "$rc" 1 "invalid explicit fresh config exit"
  assert_contains "$out" 'invalid tool name' "invalid explicit config diagnostic"
  [[ ! -e "$wt" ]] || fail "invalid explicit config left a worktree at $wt"
  [[ -z "$(git -C "$repo" branch --list "$branch")" ]] || fail "invalid explicit config left branch $branch"
  assert_not_contains "$(git -C "$repo" worktree list --porcelain)" "$wt" "invalid explicit config left registered worktree"

  repo="$(make_repo invalid-fresh-default)"
  cfg="$repo/docs/seams_config"; mkdir -p "$cfg"
  cat >"$cfg/seams.toml" <<'TOML'
[tools]
optional = ["bad;name"]
TOML
  branch=feat/demo-default; wt="$repo/.worktrees/demo-default"
  rc=0
  out="$(cd "$repo" && printf 'demo-default\n\n\n' | SHELL=/usr/bin/true "$SEAMS" setup 2>&1)" || rc=$?
  assert_eq "$rc" 1 "invalid default fresh config exit"
  assert_contains "$out" 'invalid tool name' "invalid default config diagnostic"
  [[ ! -e "$wt" ]] || fail "invalid default config left a worktree at $wt"
  [[ -z "$(git -C "$repo" branch --list "$branch")" ]] || fail "invalid default config left branch $branch"
  assert_not_contains "$(git -C "$repo" worktree list --porcelain)" "$wt" "invalid default config left registered worktree"
  echo "ok: invalid custom config fails before fresh Git provisioning"
}

# setup_start + setup_complete + project hooks all receive the final checkout
# and a temporary literal `seams` launcher, even for raw bash invocation.
test_setup_hook_registry() {
  local repo cfg out wt expected
  repo="$(make_repo setup-hooks)"; cfg="$repo/config"; mkdir -p "$cfg"
  cat >"$cfg/hooks.toml" <<'TOML'
[[hook]]
event = "setup_start"
run = ["seams tool add from-setup-start"]
[[hook]]
event = "setup_complete"
run = ["seams tool add from-setup-complete"]
TOML
  cat >"$cfg/setup-hook.sh" <<'HOOK'
printf '%s\n' "$PWD" >"$SEAMS_ROOT/.seams/project-hook-pwd"
seams tool add from-project-hook
HOOK
  out="$(cd "$repo" && PATH="$NO_SEAMS_PATH" SHELL=/usr/bin/true printf 'GH-44\n\ny\n\n' | \
    env PATH="$NO_SEAMS_PATH" SHELL=/usr/bin/true SEAMS_SKIP_PI_EXTENSION=1 SEAMS_NO_DAEMON=1 \
      /bin/bash "$SEAMS" setup --config "$cfg" 2>&1)" \
    || fail "raw worktree setup hooks failed" "$out"
  wt="$repo/.worktrees/gh-44"; expected="$(cd "$wt" && pwd -P)"
  assert_eq "$(cat "$wt/.seams/project-hook-pwd")" "$expected" "project hook final cwd"
  assert_eq "$(yq -p toml -oy -r '.tools.required | join(",")' "$wt/.seams/seams.toml")" seams "worktree baseline required tool"
  assert_eq "$(yq -p toml -oy -r '.tools.optional | join(",")' "$wt/.seams/seams.toml")" \
    'discuss,gh,from-setup-start,from-project-hook,from-setup-complete' "all hook additions plus seeded defaults"
  echo "ok: setup hooks mutate the final checkout through literal seams"
}

# Prompt sources consume the packet and retain targeted reconciliation.
test_prompt_contract() {
  local -a files=("$ROOT/template/pi/agents/coordinator.md" "$ROOT/template/pi/agents/seam-github.md" "$ROOT/template/shared/stacked-pr-format.md")
  ! grep -nE 'command -v (discuss|inspect)' "${files[@]}" >/dev/null \
    || fail "prompt still instructs redundant helper probing" "$(grep -nE 'command -v (discuss|inspect)' "${files[@]}")"
  ! grep -nE 'git status --short|git log --oneline|git branch --show-current' "$ROOT/template/pi/agents/coordinator.md" >/dev/null \
    || fail "coordinator still permits generic startup git probes"
  grep -q 'closed-world list' "$ROOT/template/pi/agents/coordinator.md" || fail "closed-world tools rule missing"
  grep -q 'baseline `seams` line' "$ROOT/template/pi/agents/coordinator.md" || fail "specialist SEAMS availability nudge missing"
  grep -q 'known executable is installed, removed, or replaced' "$ROOT/template/pi/agents/coordinator.md" \
    || fail "known executable refresh trigger missing"
  grep -q 'coordinator/specialist PATH mismatch' "$ROOT/template/pi/agents/coordinator.md" \
    || fail "coordinator/specialist PATH mismatch refresh trigger missing"
  grep -q 'user explicitly' "$ROOT/template/pi/agents/coordinator.md" \
    || fail "explicit user refresh trigger missing"
  grep -q 'commit_reconcile' "$ROOT/template/pi/agents/coordinator.md" || fail "targeted commit reconciliation was removed"
  grep -q 'separate live, commit-anchored PR identity' "$ROOT/template/pi/agents/seam-github.md" || fail "tools/handoff separation missing"
  echo "ok: prompts trust the packet and retain targeted git ownership"
}

test_seams_only_default
test_nested_checkout_isolation
test_packets_and_exits
test_validation_and_injection
test_complete_toml_validation_and_decoding
test_no_invocation_or_network
test_no_external_parser
test_tool_add
test_setup_merges
test_invalid_fresh_config_is_preflighted
test_setup_hook_registry
test_prompt_contract

echo "seams-tools-scenarios: OK"
