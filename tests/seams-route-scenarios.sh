#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic scenario coverage for gh-11 Phase 3: the seam_scope artifact
# (carve output) and `seams route` shadow-mode recording. The router binary is
# stubbed via SEAMS_ROUTER_BIN; no models, no network. Invariants under test:
# routing off/absent is a byte-identical no-op; shadow mode records but never
# changes or breaks a dispatch; every failure degrades to a fail-closed record
# with exit 0.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-route-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }

# ── Router stub: canned decision/selection JSON, argv log for assertions ─────
STUB_BIN="$TMP_ROOT/stub"
mkdir -p "$STUB_BIN"
cat >"$STUB_BIN/router" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${ROUTER_STUB_LOG:?}"
[[ "${ROUTER_STUB_FAIL:-}" == 1 ]] && exit 1
case "$1" in
  route)
    printf '{"schema":"seams.route-decision.v1","backend":"supra","backend_model":"stub@rev","task_kind":"localized_implementation","route":"balanced_coder","review_route":"adversarial_reviewer","reasoning_demand":3,"uncertainty":3,"confidence":0.8,"reasons":["stub"],"valid":true}\n' ;;
  decide)
    printf '{"schema":"seams.route-selection.v1","role":"stub-role","class":"frontier_coder","model":"stub/frontier","thinking":"high","review_class":"adversarial_reviewer","overrides":["tier_floor"],"fail_closed":false,"policy_version":"seams-policy-v1"}\n' ;;
  *) exit 2 ;;
esac
STUB
chmod +x "$STUB_BIN/router"

make_repo() {
  local name="$1" repo="$TMP_ROOT/$1"
  mkdir -p "$repo/.seams/$name" "$repo/.seams/config" "$repo/.pi/agents"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS route test"
  git -C "$repo" config user.email "seams-route@example.test"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
TOML
  # Baked agent front matter = the actually-used model recorded per launch.
  cat >"$repo/.pi/agents/seam-implementer.md" <<'AGENT'
---
description: test implementer
model: openai-codex/gpt-5.6-sol
thinking: high
---
body
AGENT
  printf '%s' "$repo"
}

enable_routing() {  # enable_routing <repo> <mode>
  cat >"$1/.seams/config/_routing.toml" <<TOML
schema = "seams.routing-config.v1"
enabled = "$2"
backend = "supra"
TOML
}

write_scope() {  # write_scope <repo> <issue>
  cat >"$1/.seams/$2/0007-CH-004-selector-scope.md" <<'SCOPE'
---
artifact: seam_scope
issue: PLACEHOLDER
seam_id: "0007"
checklist_ids: [CH-004]
accomplishes: "Selector falls back to last-good snapshot when staleness exceeds threshold"
boundary: "selector read path only; no schema or write-path changes"
non_scope: ["retention policy"]
provisional_tier: 3
risk_flags: [selector-serving-behavior-change]
expected_surface:
  files: ["crates/api/src/selector.rs"]
  subsystems: [api]
  languages: [rust]
known_unknowns: ["caller retry behavior unconfirmed"]
task_kind_hint: localized_implementation
---
SCOPE
  ISSUE="$2" yq --front-matter=process -i '.issue = strenv(ISSUE)' "$1/.seams/$2/0007-CH-004-selector-scope.md"
  printf '%s' ".seams/$2/0007-CH-004-selector-scope.md"
}

route() {  # route <repo> <args...>
  local repo="$1"; shift
  (cd "$repo" && SEAMS_ROUTER_BIN="$STUB_BIN/router" ROUTER_STUB_LOG="$TMP_ROOT/stub.log" "$SEAMS" route "$@" 2>&1)
}

routes_file() { printf '%s/.seams/%s/records/routes.jsonl' "$1" "$2"; }
last_route_record() { yq ea -p json -o json -I0 '[.] | map(select(.schema == "seams.route-record.v1")) | .[-1]' "$1"; }
rec_field() { printf '%s' "$1" | yq -p json -oy -r "$2 // \"\""; }
# Booleans: `// ""` coerces false to empty; read them without the fallback.
rec_bool() { printf '%s' "$1" | yq -p json -oy -r "$2"; }

# ── Scenario: routing off or unconfigured is a byte-identical no-op ──────────
# [defaults.<role>] is the fail-closed target: when the router is absent or its
# output is invalid, the dispatch must land on exactly what the role's static
# frontmatter would have run. That makes it a *derived* table, not a place to
# express a model preference — and a derived table with no guard drifts. It did:
# `4fef49b` set master-planner to fable-5/high and the toml matched, then
# `83573b4` moved it to opus-5 and `7b79704` ("bakeoff: lower planner thinking
# to medium") moved it to medium, neither mirrored here. By the GH-1146 run,
# 11 of 13 rows disagreed with the frontmatter that actually executed, so shadow
# route records were scoring the router against a baseline that had not run in
# months. Compare every row against the source of truth on every test run.
scenario_defaults_mirror_frontmatter() {
  local cfg="$ROOT/template/config/_routing.toml" agents="$ROOT/template/pi/agents"
  local role fm_model fm_thinking cfg_model cfg_thinking f checked=0

  # Direction 1: every [defaults.<role>] row names a real agent and matches it.
  while IFS= read -r role; do
    [[ -n "$role" ]] || continue
    f="$agents/$role.md"
    [[ -f "$f" ]] || fail "defaults guard: [defaults.$role] has no agent at template/pi/agents/$role.md"
    fm_model="$(awk 'NR>1 && /^---/{exit} /^model:/{print $2}' "$f")"
    fm_thinking="$(awk 'NR>1 && /^---/{exit} /^thinking:/{print $2}' "$f")"
    cfg_model="$(ROLE="$role" yq -p toml -oy -r '.defaults[strenv(ROLE)].model // ""' "$cfg")"
    cfg_thinking="$(ROLE="$role" yq -p toml -oy -r '.defaults[strenv(ROLE)].thinking // ""' "$cfg")"
    assert_eq "$cfg_model" "$fm_model" "defaults guard: [defaults.$role].model must mirror $role.md frontmatter"
    assert_eq "$cfg_thinking" "$fm_thinking" "defaults guard: [defaults.$role].thinking must mirror $role.md frontmatter"
    checked=$((checked + 1))
  done < <(yq -p toml -oy -r '.defaults | keys | .[]' "$cfg")

  (( checked > 0 )) || fail "defaults guard: no [defaults.*] rows found in $cfg"

  # Direction 2: no dispatchable agent is missing a fail-closed row. Without
  # this half, deleting a row silently "fixes" direction 1 and reintroduces the
  # exact failure the table exists to prevent. The coordinator is the main agent
  # (never routed), so it is the only legitimate omission.
  for f in "$agents"/*.md; do
    role="$(basename "$f" .md)"
    [[ "$role" == "coordinator" ]] && continue
    yq -p toml -oy -e "has(\"defaults\") and (.defaults | has(\"$role\"))" "$cfg" >/dev/null 2>&1 \
      || fail "defaults guard: agent '$role' has no [defaults.$role] fail-closed row in _routing.toml"
  done

  echo "ok: [defaults.*] mirror agent frontmatter both ways ($checked roles)"
}

scenario_off_is_noop() {
  local repo out
  repo="$(make_repo route-off)"
  out="$(route "$repo" seam-implementer --seam 0007)" || fail "route with no config must exit 0" "$out"
  [[ -f "$(routes_file "$repo" route-off)" ]] && fail "no config must not create routes.jsonl"
  enable_routing "$repo" off
  out="$(route "$repo" seam-implementer --seam 0007)" || fail "route with enabled=off must exit 0" "$out"
  [[ -f "$(routes_file "$repo" route-off)" ]] && fail "enabled=off must not create routes.jsonl"
  echo "ok: off/unconfigured routing is a no-op"
}

# ── Scenario: seam_scope artifact lifecycle (carve output) ───────────────────
scenario_scope_artifact() {
  local repo rel out
  repo="$(make_repo route-scope)"
  rel="$(write_scope "$repo" route-scope)"

  out="$(cd "$repo" && "$SEAMS" matter --check "$rel" 2>&1)" || fail "valid scope must pass matter --check" "$out"

  out="$(cd "$repo" && "$SEAMS" record "$rel" --outcome recorded --source agent-session:planner-1 --details "t2: single-area change with tests" 2>&1)" \
    || fail "scope record must succeed" "$out"
  out="$(cd "$repo" && "$SEAMS" record "$rel" --outcome recorded --source agent-session:planner-1 2>&1)" \
    || fail "scope re-record must be a no-op" "$out"
  assert_contains "$out" "already recorded" "scope recording is idempotent"

  # A scope missing provisional_tier must be rejected at record time.
  local bad="$repo/.seams/route-scope/0008-CH-005-bad-scope.md"
  printf -- '---\nartifact: seam_scope\nissue: route-scope\nseam_id: "0008"\naccomplishes: "x"\nboundary: "y"\n---\n' >"$bad"
  if (cd "$repo" && "$SEAMS" record "$bad" --outcome recorded --source agent-session:planner-1) >/dev/null 2>&1; then
    fail "scope without provisional_tier must be rejected"
  fi
  echo "ok: seam_scope lifecycle (lint, record, idempotent re-record, validation)"
}

# ── Scenario: shadow mode records scope-derived input + used model ───────────
scenario_shadow_records() {
  local repo rel out rec
  repo="$(make_repo route-shadow)"
  rel="$(write_scope "$repo" route-shadow)"
  enable_routing "$repo" shadow
  : > "$TMP_ROOT/stub.log"

  out="$(route "$repo" seam-implementer --seam 0007)" || fail "shadow route must exit 0" "$out"
  assert_contains "$out" "route seam-implementer: stub/frontier (high) [shadow]" "shadow log line"

  rec="$(last_route_record "$(routes_file "$repo" route-shadow)")"
  assert_eq "$(rec_field "$rec" '.schema')" "seams.route-record.v1" "record schema"
  assert_eq "$(rec_field "$rec" '.mode')" "shadow" "record mode"
  assert_eq "$(rec_field "$rec" '.role')" "seam-implementer" "record role"
  assert_eq "$(rec_field "$rec" '.stage')" "implementation" "stage derived from role"
  assert_eq "$(rec_bool "$rec" '.fail_closed')" "false" "not fail-closed"
  assert_eq "$(rec_bool "$rec" '.floored')" "false" "implementer is not floored"
  # Input assembled from the scope artifact:
  assert_eq "$(rec_field "$rec" '.input.tier')" "3" "tier from scope provisional_tier"
  assert_eq "$(rec_field "$rec" '.input.risk_flags[0]')" "selector-serving-behavior-change" "risk flags from scope"
  assert_eq "$(rec_field "$rec" '.input.expected_files[0]')" "crates/api/src/selector.rs" "files from scope expected_surface"
  assert_eq "$(rec_field "$rec" '.input.languages[0]')" "rust" "languages from scope"
  assert_contains "$(rec_field "$rec" '.input.summary')" "Boundary: selector read path only" "summary from accomplishes+boundary"
  assert_eq "$(rec_field "$rec" '.input.attempt')" "1" "first attempt"
  # Decision + selection embedded; actually-used model recorded:
  assert_eq "$(rec_field "$rec" '.decision.route')" "balanced_coder" "backend decision embedded"
  assert_eq "$(rec_field "$rec" '.selection.model')" "stub/frontier" "policy selection embedded"
  assert_eq "$(rec_field "$rec" '.used_model')" "openai-codex/gpt-5.6-sol" "used model from baked front matter"
  assert_eq "$(rec_field "$rec" '.used_thinking')" "high" "used thinking from baked front matter"
  [[ -n "$(rec_field "$rec" '.input_digest')" ]] || fail "input digest must be recorded"
  # The stub saw the assembled input via `route --router supra --input …`:
  assert_contains "$(cat "$TMP_ROOT/stub.log")" "route --router supra --input" "router invoked with configured backend"
  echo "ok: shadow mode records scope-derived input, decision, selection, used model"
}

# ── Scenario: missing binary / failing router degrade to fail-closed ─────────
scenario_fail_closed() {
  local repo out rec lf
  repo="$(make_repo route-failclosed)"
  write_scope "$repo" route-failclosed >/dev/null
  enable_routing "$repo" shadow
  lf="$(routes_file "$repo" route-failclosed)"

  out="$(cd "$repo" && SEAMS_ROUTER_BIN="$TMP_ROOT/does-not-exist" "$SEAMS" route seam-implementer --seam 0007 2>&1)" \
    || fail "missing binary must still exit 0" "$out"
  rec="$(last_route_record "$lf")"
  assert_eq "$(rec_bool "$rec" '.fail_closed')" "true" "missing binary fails closed"
  assert_eq "$(rec_field "$rec" '.fail_reason')" "router_binary_missing" "fail reason recorded"
  assert_eq "$(rec_field "$rec" '.used_model')" "openai-codex/gpt-5.6-sol" "used model recorded even when fail-closed"

  out="$(cd "$repo" && SEAMS_ROUTER_BIN="$STUB_BIN/router" ROUTER_STUB_LOG="$TMP_ROOT/stub.log" ROUTER_STUB_FAIL=1 "$SEAMS" route seam-implementer --seam 0007 2>&1)" \
    || fail "router failure must still exit 0" "$out"
  rec="$(last_route_record "$lf")"
  assert_eq "$(rec_field "$rec" '.fail_reason')" "router_route_failed" "router failure fails closed"
  echo "ok: missing/failing router degrades to fail-closed records, exit 0"
}

# ── Scenario: floored dispatches are recorded as floored ─────────────────────
scenario_floored() {
  local repo rec lf
  repo="$(make_repo route-floored)"
  enable_routing "$repo" shadow
  lf="$(routes_file "$repo" route-floored)"

  route "$repo" master-planner >/dev/null || fail "master-planner route must exit 0"
  rec="$(last_route_record "$lf")"
  assert_eq "$(rec_bool "$rec" '.floored')" "true" "master-planner is hard-floored"
  assert_eq "$(rec_field "$rec" '.stage')" "master_planning" "master-planner stage"

  route "$repo" seam-planner --seam 0007 --stage scoping >/dev/null || fail "carve route must exit 0"
  rec="$(last_route_record "$lf")"
  assert_eq "$(rec_bool "$rec" '.floored')" "true" "carve (scoping) launch is hard-floored"
  assert_eq "$(rec_field "$rec" '.stage')" "scoping" "stage override respected"

  route "$repo" seam-scoper --seam 0007 >/dev/null || fail "scoper route must exit 0"
  rec="$(last_route_record "$lf")"
  assert_eq "$(rec_bool "$rec" '.floored')" "true" "seam-scoper is hard-floored"
  assert_eq "$(rec_field "$rec" '.stage')" "scoping" "seam-scoper stage derives to scoping"
  echo "ok: floored dispatches still get records with floored=true"
}

# ── Scenario: attempt counting from ledger rework rounds ─────────────────────
scenario_attempt_from_ledger() {
  local repo rel rec lf
  repo="$(make_repo route-attempt)"
  write_scope "$repo" route-attempt >/dev/null
  enable_routing "$repo" shadow
  lf="$(routes_file "$repo" route-attempt)"

  # A seam plan that has been through one review rejection.
  cat >"$repo/.seams/route-attempt/0007-CH-004-selector-plan.md" <<'PLAN'
---
artifact: seam_plan
issue: route-attempt
seam_id: "0007"
title: "Selector staleness fallback"
tier: 2
checklist_ids: [CH-004]
depends_on: ["0006"]
---
# Plan body
PLAN
  (cd "$repo" && "$SEAMS" record ".seams/route-attempt/0007-CH-004-selector-plan.md" \
    --outcome changes_requested --source agent-session:reviewer-1 --details "[blocker] needs work") >/dev/null 2>&1 \
    || fail "plan changes_requested record must succeed"

  route "$repo" seam-planner --seam 0007 >/dev/null || fail "planner route must exit 0"
  rec="$(last_route_record "$lf")"
  assert_eq "$(rec_field "$rec" '.input.attempt')" "2" "attempt reflects prior plan rejection"
  assert_contains "$(rec_field "$rec" '.input.prior_failures[0]')" "plan_review:changes_requested" "prior failure recorded"
  # Plan front matter supersedes the scope for tier/summary:
  assert_eq "$(rec_field "$rec" '.input.tier')" "2" "plan tier supersedes scope provisional_tier"
  assert_eq "$(rec_field "$rec" '.input.summary')" "Selector staleness fallback" "summary from plan title"
  assert_eq "$(rec_field "$rec" '.input.depends_on[0]')" "0006" "depends_on from plan"
  echo "ok: attempt/prior_failures assembled from ledger; plan supersedes scope"
}

# ── Scenario: reviewer dispatches derive the pair's author automatically ────
scenario_pair_author_reuse() {
  local repo out rec lf
  repo="$(make_repo route-pair)"
  write_scope "$repo" route-pair >/dev/null
  enable_routing "$repo" shadow
  lf="$(routes_file "$repo" route-pair)"
  : > "$TMP_ROOT/stub.log"

  # Writer dispatch first: its used_model (baked front matter) becomes the
  # pair's author of record.
  route "$repo" seam-implementer --seam 0007 >/dev/null || fail "implementer route must exit 0"
  # Reviewer dispatch: --author-model not passed; derived from the record.
  route "$repo" seam-report-reviewer --seam 0007 >/dev/null || fail "reviewer route must exit 0"
  assert_contains "$(cat "$TMP_ROOT/stub.log")" "--author-model openai-codex/gpt-5.6-sol" \
    "reviewer decide received the writer's model automatically"

  # No matching writer record => no author flag (router treats it as unknown).
  : > "$TMP_ROOT/stub.log"
  route "$repo" seam-plan-reviewer --seam 0099 >/dev/null || fail "reviewer route without writer must exit 0"
  if grep -q -- "--author-model" "$TMP_ROOT/stub.log"; then
    fail "no writer record must mean no derived author"
  fi
  echo "ok: reviewer dispatches reuse the seam's writer for pair independence"
}

# ── Scenario: outcome backfill links the latest matching route record ────────
scenario_outcome_backfill() {
  local repo rid lf out
  repo="$(make_repo route-outcome)"
  write_scope "$repo" route-outcome >/dev/null
  enable_routing "$repo" shadow
  lf="$(routes_file "$repo" route-outcome)"

  route "$repo" seam-implementer --seam 0007 >/dev/null || fail "route must exit 0"
  rid="$(yq ea -p json -oy -r '[.] | map(select(.schema == "seams.route-record.v1")) | .[-1].route_id' "$lf")"

  out="$(route "$repo" --outcome approved --role seam-implementer --seam 0007 --source agent-session:rev-9 --tokens 123456)" \
    || fail "outcome backfill must exit 0" "$out"
  local orec
  orec="$(yq ea -p json -o json -I0 '[.] | map(select(.schema == "seams.route-outcome.v1")) | .[-1]' "$lf")"
  assert_eq "$(rec_field "$orec" '.route_id')" "$rid" "outcome links latest matching route record"
  assert_eq "$(rec_field "$orec" '.outcome')" "approved" "outcome value recorded"
  assert_eq "$(rec_field "$orec" '.source')" "agent-session:rev-9" "outcome source recorded"
  assert_eq "$(rec_field "$orec" '.tokens')" "123456" "measured tokens recorded on the outcome"

  if (cd "$repo" && "$SEAMS" route --outcome approved --role seam-implementer --tokens banana) >/dev/null 2>&1; then
    fail "non-numeric --tokens must be rejected"
  fi

  # Backfill with no matching route record is a harmless no-op.
  out="$(route "$repo" --outcome approved --role seam-verifier)" || fail "unmatched backfill must exit 0" "$out"
  echo "ok: outcome backfill links route records"
}

# ── Scenario: usage capture works regardless of routing enablement ─────────
scenario_usage_capture() {
  local repo out urec uf
  repo="$(make_repo route-usage)"
  uf="$repo/.seams/route-usage/records/usage.jsonl"

  # No routing config at all — usage still records (the reflection corpus
  # exists even before routing is ever enabled).
  out="$(cd "$repo" && "$SEAMS" usage seam-implementer --seam 0007 --tokens 84213 --session ag-42 2>&1)" \
    || fail "usage must exit 0 without routing config" "$out"
  [[ -f "$uf" ]] || fail "usage.jsonl must be created"
  urec="$(yq ea -p json -o json -I0 '[.] | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.schema')" "seams.usage-record.v1" "usage schema"
  assert_eq "$(rec_field "$urec" '.model')" "openai-codex/gpt-5.6-sol" "model defaulted from baked front matter"
  assert_eq "$(rec_field "$urec" '.thinking')" "high" "thinking defaulted from baked front matter"
  assert_eq "$(rec_field "$urec" '.tokens')" "84213" "token total recorded"
  assert_eq "$(rec_field "$urec" '.agent_session')" "ag-42" "agent session recorded"
  assert_eq "$(rec_field "$urec" '.stage')" "implementation" "stage derived from role"
  assert_eq "$(rec_field "$urec" '.route_id')" "" "no route link without route records"

  # With shadow routing on, usage links the latest matching route record.
  write_scope "$repo" route-usage >/dev/null
  enable_routing "$repo" shadow
  route "$repo" seam-implementer --seam 0007 >/dev/null || fail "route must exit 0"
  local rid
  rid="$(yq ea -p json -oy -r '[.] | map(select(.schema == "seams.route-record.v1")) | .[-1].route_id' "$(routes_file "$repo" route-usage)")"
  out="$(cd "$repo" && "$SEAMS" usage seam-implementer --seam 0007 --tokens-in 6100 --tokens-out 78113 --tokens 84213 2>&1)" \
    || fail "usage with routing on must exit 0" "$out"
  urec="$(yq ea -p json -o json -I0 '[.] | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.route_id')" "$rid" "usage links the matching route record"
  assert_eq "$(rec_field "$urec" '.tokens_in')" "6100" "tokens_in recorded"
  assert_eq "$(rec_field "$urec" '.tokens_out')" "78113" "tokens_out recorded"

  # Explicit --model/--thinking override the baked default (enforce mode).
  (cd "$repo" && "$SEAMS" usage seam-implementer --model stub/other --thinking low --tokens 10) >/dev/null 2>&1 \
    || fail "usage with explicit model must exit 0"
  urec="$(yq ea -p json -o json -I0 '[.] | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.model')" "stub/other" "explicit model wins"
  assert_eq "$(rec_field "$urec" '.thinking')" "low" "explicit thinking wins"

  if (cd "$repo" && "$SEAMS" usage seam-implementer --tokens nope) >/dev/null 2>&1; then
    fail "non-numeric usage tokens must be rejected"
  fi
  echo "ok: usage capture (model+thinking+tokens) independent of routing, route-linked when available"
}

# ── Scenario: usage --collect reads pi session files (no self-reporting) ────
scenario_usage_collect() {
  local repo base esc dir uf out urec
  repo="$(make_repo route-collect)"
  uf="$repo/.seams/route-collect/records/usage.jsonl"
  base="$TMP_ROOT/pi-sessions"
  esc="-$(cd "$repo" && pwd -P | tr '/' '-')--"
  dir="$base/$esc"; mkdir -p "$dir"

  # Synthetic pi session file in the real store schema (v3): header,
  # model/thinking change events, session_info name, assistant usage.
  cat >"$dir/2026-07-20T01-00-00-000Z_sess-aaaa.jsonl" <<'SESS'
{"type":"session","version":3,"id":"sess-aaaa","timestamp":"2026-07-20T01:00:00.000Z","cwd":"/x"}
{"type":"model_change","id":"m1","provider":"openai-codex","modelId":"gpt-5.6-sol"}
{"type":"thinking_level_change","id":"t1","thinkingLevel":"high"}
{"type":"session_info","id":"i1","name":"seam-implementer#abcd1234"}
{"type":"message","message":{"role":"user","content":"x"}}
{"type":"message","message":{"role":"assistant","usage":{"input":1000,"output":200,"cacheRead":5000,"cacheWrite":10,"reasoning":50,"totalTokens":6260,"cost":{"total":0.25}}}}
{"type":"message","message":{"role":"assistant","usage":{"input":2000,"output":300,"cacheRead":6000,"cacheWrite":0,"reasoning":70,"totalTokens":8370,"cost":{"total":0.5}}}}
SESS
  # A coordinator-named session whose base is not a baked agent role.
  cat >"$dir/2026-07-20T02-00-00-000Z_sess-bbbb.jsonl" <<'SESS'
{"type":"session","version":3,"id":"sess-bbbb","timestamp":"2026-07-20T02:00:00.000Z","cwd":"/x"}
{"type":"model_change","id":"m1","provider":"anthropic","modelId":"claude-fable-5"}
{"type":"session_info","id":"i1","name":"CH-005 plan#beef5678"}
{"type":"message","message":{"role":"assistant","usage":{"input":10,"output":20,"cacheRead":0,"cacheWrite":0,"reasoning":0,"totalTokens":30,"cost":{"total":0.001}}}}
SESS

  out="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" usage --collect 2>&1)" \
    || fail "usage --collect must exit 0" "$out"
  assert_contains "$out" "2 session(s) recorded" "both sessions collected"

  urec="$(yq ea -p json -o json -I0 '[.] | map(select(.session_id == "sess-aaaa")) | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.schema')" "seams.session-usage.v1" "collected schema"
  assert_eq "$(rec_field "$urec" '.role')" "seam-implementer" "role derived from session name"
  assert_eq "$(rec_field "$urec" '.agent_id')" "abcd1234" "agent id from session name suffix"
  assert_eq "$(rec_field "$urec" '.model')" "openai-codex/gpt-5.6-sol" "model from model_change event"
  assert_eq "$(rec_field "$urec" '.thinking')" "high" "thinking from thinking_level_change event"
  assert_eq "$(rec_field "$urec" '.tokens_in')" "3000" "input tokens summed"
  assert_eq "$(rec_field "$urec" '.tokens_out')" "500" "output tokens summed"
  assert_eq "$(rec_field "$urec" '.cache_read')" "11000" "cache reads summed"
  assert_eq "$(rec_field "$urec" '.reasoning')" "120" "reasoning tokens summed"
  assert_eq "$(rec_field "$urec" '.tokens_total')" "14630" "total tokens summed"
  assert_eq "$(rec_field "$urec" '.cost_total')" "0.75" "dollar cost summed"
  assert_contains "$(rec_field "$urec" '.session_file')" "sess-aaaa.jsonl" "session file path recorded"

  urec="$(yq ea -p json -o json -I0 '[.] | map(select(.session_id == "sess-bbbb")) | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.role')" "" "non-role session name leaves role null"
  assert_eq "$(rec_field "$urec" '.session_name')" "CH-005 plan#beef5678" "coordinator-assigned name preserved"

  # Idempotent: nothing new => nothing appended.
  local before after
  before="$(wc -l < "$uf")"
  out="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" usage --collect 2>&1)" \
    || fail "repeat collect must exit 0" "$out"
  after="$(wc -l < "$uf")"
  assert_eq "$after" "$before" "repeat collect appends nothing"

  # A session that GREW gets a fresh record with larger totals (consumers
  # take the last record per session_id).
  sleep 1   # marker granularity is mtime seconds
  printf '%s\n' '{"type":"message","message":{"role":"assistant","usage":{"input":1,"output":1,"cacheRead":0,"cacheWrite":0,"reasoning":0,"totalTokens":2,"cost":{"total":0.0001}}}}' \
    >> "$dir/2026-07-20T02-00-00-000Z_sess-bbbb.jsonl"
  out="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" usage --collect 2>&1)" \
    || fail "grown-session collect must exit 0" "$out"
  urec="$(yq ea -p json -o json -I0 '[.] | map(select(.session_id == "sess-bbbb")) | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.tokens_total')" "32" "grown session re-collected with updated totals"

  # No session store at all: harmless no-op.
  out="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$TMP_ROOT/empty-base" "$SEAMS" usage --collect 2>&1)" \
    || fail "collect without a store must exit 0" "$out"
  assert_contains "$out" "no pi session store" "missing store reported"
  echo "ok: usage --collect reads pi session files deterministically (ids, files, model, thinking, tokens, cost)"
}

# ── Scenario: collection triggers automatically on forced workflow commands ─
# No agent goodwill required: `seams record` (which the state machine forces
# for every lifecycle transition) and `seams route` sweep the session store
# as a side effect.
scenario_autocollect() {
  local repo base esc dir uf rel out urec
  repo="$(make_repo route-autocollect)"
  uf="$repo/.seams/route-autocollect/records/usage.jsonl"
  base="$TMP_ROOT/pi-sessions-auto"
  esc="-$(cd "$repo" && pwd -P | tr '/' '-')--"
  dir="$base/$esc"; mkdir -p "$dir"
  cat >"$dir/2026-07-20T03-00-00-000Z_sess-auto.jsonl" <<'SESS'
{"type":"session","version":3,"id":"sess-auto","timestamp":"2026-07-20T03:00:00.000Z","cwd":"/x"}
{"type":"model_change","id":"m1","provider":"anthropic","modelId":"claude-sonnet-5"}
{"type":"session_info","id":"i1","name":"seam-implementer#feed0001"}
{"type":"message","message":{"role":"assistant","usage":{"input":100,"output":50,"cacheRead":0,"cacheWrite":0,"reasoning":0,"totalTokens":150,"cost":{"total":0.25}}}}
SESS

  # A plain `seams record` (scope recording) must sweep the store.
  rel="$(write_scope "$repo" route-autocollect)"
  out="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" record "$rel" --outcome recorded --source agent-session:planner-1 --details "t2: single-area change" 2>&1)" \
    || fail "record must succeed" "$out"
  [[ -f "$uf" ]] || fail "seams record must auto-collect session usage"
  urec="$(yq ea -p json -o json -I0 '[.] | map(select(.session_id == "sess-auto")) | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.tokens_total')" "150" "auto-collected totals from record trigger"

  # `seams route` also sweeps (pre-launch catch-up of the prior dispatch).
  sleep 1
  printf '%s\n' '{"type":"message","message":{"role":"assistant","usage":{"input":10,"output":10,"cacheRead":0,"cacheWrite":0,"reasoning":0,"totalTokens":20,"cost":{"total":0.25}}}}' \
    >> "$dir/2026-07-20T03-00-00-000Z_sess-auto.jsonl"
  enable_routing "$repo" shadow
  out="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" SEAMS_ROUTER_BIN="$STUB_BIN/router" ROUTER_STUB_LOG="$TMP_ROOT/stub.log" "$SEAMS" route seam-implementer --seam 0007 2>&1)" \
    || fail "route must exit 0" "$out"
  urec="$(yq ea -p json -o json -I0 '[.] | map(select(.session_id == "sess-auto")) | .[-1]' "$uf")"
  assert_eq "$(rec_field "$urec" '.tokens_total')" "170" "route trigger re-collected the grown session"
  echo "ok: usage collection auto-triggers on seams record and seams route"
}

# ── Scenario: in-flight session rollup surfaces in seams info ─────────────
scenario_session_rollup() {
  local repo out uf
  repo="$(make_repo route-sessions)"
  # A seam plan so `seams info 0007` works and provides CH-004 for matching.
  cat >"$repo/.seams/route-sessions/0007-CH-004-selector-plan.md" <<'PLAN'
---
artifact: seam_plan
issue: route-sessions
seam_id: "0007"
title: "Selector staleness fallback"
tier: 2
checklist_ids: [CH-004]
---
# Plan body
PLAN
  uf="$repo/.seams/route-sessions/records/usage.jsonl"
  mkdir -p "$(dirname "$uf")"
  cat >>"$uf" <<'REC'
{"schema":"seams.session-usage.v1","issue":"route-sessions","session_id":"sess-implementer-1","session_file":"/tmp/x.jsonl","session_name":"CH-004 implement#ab12cd34","agent_id":"ab12cd34","role":null,"model":"openai-codex/gpt-5.6-sol","thinking":"high","assistant_messages":9,"tokens_in":100,"tokens_out":50,"cache_read":0,"cache_write":0,"reasoning":0,"tokens_total":900000,"cost_total":2.5,"started_at":"2026-07-21T01:00:00Z","collected_at":"2026-07-21T01:30:00Z"}
{"schema":"seams.session-usage.v1","issue":"route-sessions","session_id":"sess-other-seam","session_file":"/tmp/y.jsonl","session_name":"CH-009 implement#ffee0011","agent_id":"ffee0011","role":null,"model":"x/y","thinking":"low","assistant_messages":1,"tokens_in":1,"tokens_out":1,"cache_read":0,"cache_write":0,"reasoning":0,"tokens_total":2,"cost_total":0.01,"started_at":"2026-07-21T01:00:00Z","collected_at":"2026-07-21T01:30:00Z"}
REC
  out="$(cd "$repo" && "$SEAMS" info 0007 2>&1)" || fail "seams info must succeed" "$out"
  assert_contains "$out" "Sessions (this seam" "info shows the sessions section"
  assert_contains "$out" "CH-004 implement#ab12cd34" "matching session listed"
  assert_contains "$out" "agent:ab12cd34" "agent id surfaced for resume"
  assert_contains "$out" "sess-imp" "pi session id surfaced"
  grep -q "CH-009" <<<"$out" && fail "other seams' sessions must not be listed"
  echo "ok: seams info lists the seam's recorded sessions (agent + session ids)"
}

scenario_off_is_noop
scenario_scope_artifact
scenario_shadow_records
scenario_fail_closed
scenario_floored
scenario_attempt_from_ledger
scenario_session_rollup
scenario_pair_author_reuse
scenario_outcome_backfill
scenario_usage_capture
scenario_usage_collect
scenario_autocollect
scenario_defaults_mirror_frontmatter

echo "seams-route-scenarios: OK"
