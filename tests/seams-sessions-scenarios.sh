#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-sessions-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }

repo="$TMP_ROOT/repo"
mkdir -p "$repo/.seams/sessions-test/records" "$repo/.pi/agents"
git init -q "$repo"
cat >"$repo/.seams/seams.toml" <<'TOML'
[seams]
issue = "sessions-test"
branch_prefix = "feat/sessions-test-"
TOML
cat >"$repo/.pi/agents/seam-implementer.md" <<'AGENT'
---
description: implement
---
AGENT
cat >"$repo/.pi/agents/support-scout.md" <<'AGENT'
---
description: scout
---
AGENT
cat >"$repo/.seams/sessions-test/0007-CH-004-lineage-plan.md" <<'PLAN'
---
artifact: seam_plan
issue: sessions-test
seam_id: "0007"
title: "Session lineage"
tier: 1
checklist_ids: [CH-004]
---
# Plan
PLAN

base="$TMP_ROOT/pi-sessions"
esc="-$(cd "$repo" && pwd -P | tr '/' '-')--"
dir="$base/$esc"
mkdir -p "$dir"

cat >"$dir/2026-08-01T01-00-00-000Z_top.jsonl" <<'SESS'
{"type":"session","version":3,"id":"session-top","timestamp":"2026-08-01T01:00:00.000Z","cwd":"/x","parentSession":"/sessions/coordinator.jsonl"}
{"type":"session_info","id":"i1","parentId":null,"timestamp":"2026-08-01T01:00:01.000Z","name":"CH-004%FS%implement#shorttop"}
{"type":"custom","id":"c1","parentId":"i1","timestamp":"2026-08-01T01:00:02.000Z","customType":"pi-subagents.lineage","data":{"schema":"pi-subagents.lineage.v1","role":"subagent","kind":"top_level","depth":1,"session_id":"session-top","session_file":"/sessions/top.jsonl","parent_session_id":"session-root","parent_session_file":"/sessions/coordinator.jsonl","root_session_id":"session-root","root_session_file":"/sessions/coordinator.jsonl","agent_id":"agent-top-full","agent_type":"seam-implementer","parent_agent_id":null}}
{"type":"message","id":"m1","parentId":"c1","timestamp":"2026-08-01T01:00:03.000Z","message":{"role":"assistant","usage":{"input":10,"output":5,"totalTokens":15,"cost":{"total":0.1}}}}
SESS
cat >"$dir/2026-08-01T02-00-00-000Z_nested.jsonl" <<'SESS'
{"type":"session","version":3,"id":"session-nested","timestamp":"2026-08-01T02:00:00.000Z","cwd":"/x","parentSession":"/sessions/top.jsonl"}
{"type":"session_info","id":"i1","parentId":null,"timestamp":"2026-08-01T02:00:01.000Z","name":"nested research#shortnest"}
{"type":"custom","id":"c1","parentId":"i1","timestamp":"2026-08-01T02:00:02.000Z","customType":"pi-subagents.lineage","data":{"schema":"pi-subagents.lineage.v1","role":"subagent","kind":"nested","depth":2,"session_id":"session-nested","session_file":"/sessions/nested.jsonl","parent_session_id":"session-top","parent_session_file":"/sessions/top.jsonl","root_session_id":"session-root","root_session_file":"/sessions/coordinator.jsonl","agent_id":"agent-nested-full","agent_type":"support-scout","parent_agent_id":"agent-top-full"}}
{"type":"message","id":"m1","parentId":"c1","timestamp":"2026-08-01T02:00:03.000Z","message":{"role":"assistant","usage":{"input":20,"output":5,"totalTokens":25,"cost":{"total":0.2}}}}
SESS
cat >"$dir/2026-08-01T03-00-00-000Z_primary.jsonl" <<'SESS'
{"type":"session","version":3,"id":"session-primary","timestamp":"2026-08-01T03:00:00.000Z","cwd":"/x"}
{"type":"session_info","id":"i1","name":"coordinator"}
{"type":"message","message":{"role":"assistant","usage":{"input":1,"output":1,"totalTokens":2,"cost":{"total":0.01}}}}
SESS
cat >"$dir/2026-08-01T04-00-00-000Z_fork.jsonl" <<'SESS'
{"type":"session","version":3,"id":"session-fork","timestamp":"2026-08-01T04:00:00.000Z","cwd":"/x","parentSession":"/sessions/primary.jsonl"}
{"type":"session_info","id":"i1","name":"user fork"}
{"type":"custom","id":"copied-c1","parentId":"i1","timestamp":"2026-08-01T04:00:01.000Z","customType":"pi-subagents.lineage","data":{"schema":"pi-subagents.lineage.v1","role":"subagent","kind":"top_level","depth":1,"session_id":"session-primary","session_file":"/sessions/primary.jsonl","parent_session_id":"session-root","parent_session_file":"/sessions/root.jsonl","root_session_id":"session-root","root_session_file":"/sessions/root.jsonl","agent_id":"stale-agent","agent_type":"seam-implementer","parent_agent_id":null}}
{"type":"message","message":{"role":"assistant","usage":{"input":2,"output":1,"totalTokens":3,"cost":{"total":0.02}}}}
SESS
cat >"$dir/2026-08-01T05-00-00-000Z_legacy.jsonl" <<'SESS'
{"type":"session","id":"session-legacy","timestamp":"2026-08-01T05:00:00.000Z","cwd":"/x"}
{"type":"message","message":{"role":"assistant","usage":{"input":3,"output":1,"totalTokens":4,"cost":{"total":0.03}}}}
SESS

out="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" usage --collect 2>&1)" || fail "lineage collection succeeds" "$out"
assert_contains "$out" "5 session(s) recorded" "all synthetic sessions collected"
uf="$repo/.seams/sessions-test/records/usage.jsonl"

json="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" sessions --json)" || fail "sessions --json succeeds"
assert_eq "$(printf '%s' "$json" | yq -p json -r 'length')" "5" "JSON returns latest row per session"
printf '%s' "$json" | yq -p json -e 'map(select(.schema != "seams.session-usage.v1")) | length == 0' >/dev/null || fail "JSON preserves session-usage rows" "$json"

row="$(printf '%s' "$json" | yq -p json -o json -I0 '.[] | select(.session_id == "session-top")')"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.session_kind')" "subagent" "top-level classification"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.agent_id')" "agent-top-full" "durable agent id beats name suffix"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.role')" "seam-implementer" "durable agent type becomes role"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.parent_session_id')" "session-root" "top parent identity"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.root_session_id')" "session-root" "top root identity"

row="$(printf '%s' "$json" | yq -p json -o json -I0 '.[] | select(.session_id == "session-nested")')"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.session_kind')" "nested_subagent" "nested classification"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.parent_session_id')" "session-top" "nested immediate parent"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.parent_agent_id')" "agent-top-full" "nested parent agent"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.root_session_id')" "session-root" "nested root identity"

for sid in session-primary session-fork session-legacy; do
  assert_eq "$(printf '%s' "$json" | SID="$sid" yq -p json -r '.[] | select(.session_id == strenv(SID)) | .session_kind')" "unknown" "$sid stays unclassified"
done
row="$(printf '%s' "$json" | yq -p json -o json -I0 '.[] | select(.session_id == "session-fork")')"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.parent_session_id // ""')" "" "Pi fork header does not imply subagent parent"
assert_eq "$(printf '%s' "$row" | yq -p json -r '.pi_parent_session_file')" "/sessions/primary.jsonl" "Pi core parent remains separately visible"

table="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" sessions)" || fail "sessions table succeeds"
for heading in 'SESSION NAME' 'ROLE' 'AGENT' 'SESSION' 'TOKENS' 'COST' 'MODEL' 'KIND'; do assert_contains "$table" "$heading" "table column $heading"; done
assert_contains "$table" "agent-top-full" "full resume-capable agent id visible in table"
assert_contains "$table" 'CH-004%FS%implement' "delimiter-bearing name remains one field"
assert_contains "$table" "nested_subagent" "lineage kind visible in table"

filtered="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" sessions --role seam-implementer --last --json)"
assert_eq "$(printf '%s' "$filtered" | yq -p json -r 'length')" "1" "role + last composes"
assert_eq "$(printf '%s' "$filtered" | yq -p json -r '.[0].agent_id')" "agent-top-full" "single-command resume-id recovery"

seam_table="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" sessions --seam 0007)"
assert_eq "$(grep -c '^yes ' <<<"$seam_table")" "1" "matching seam row flagged"
assert_eq "$(grep -c '^no ' <<<"$seam_table")" "4" "unmatched rows remain visible"
first_data="$(printf '%s\n' "$seam_table" | sed -n '2p')"
[[ "$first_data" == yes* ]] || fail "seam match sorts first" "$seam_table"

help="$(cd "$repo" && "$SEAMS" sessions --help)"
assert_contains "$help" "process-local resume handles" "resume lifetime documented"
assert_contains "$help" "ordinary fork sessions remain unknown" "fork nonclassification documented"

printf '%s\n' '{truncated' >> "$uf"
if err="$(cd "$repo" && PI_CODING_AGENT_SESSION_DIR="$base" "$SEAMS" sessions --json 2>&1)"; then
  fail "malformed ledger must not masquerade as an empty inventory" "$err"
fi
assert_contains "$err" "failed to parse session ledger" "malformed ledger fails visibly"

if (cd "$repo" && "$SEAMS" sessions --seam nope) >/dev/null 2>&1; then fail "non-numeric seam must fail"; fi
if (cd "$repo" && "$SEAMS" sessions --role) >/dev/null 2>&1; then fail "missing role must fail"; fi

echo "seams-sessions-scenarios: OK"
