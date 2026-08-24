#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic coverage for the verification packet (`seams diff <id> --packet`,
# issue #59): the six packet sections, the seams-diff-binding-v1 binding hash,
# per-run evidence currency (current / stale / tampered), byte-reproducibility
# modulo the generated_at envelope, and the ledger-resolved cumulative diff on
# multi-slot seams.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="${SEAMS_BIN:-$ROOT/bin/seams.sh}"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-packet-scenarios.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off
export GIT_AUTHOR_DATE='2026-01-02T03:04:05Z'
export GIT_COMMITTER_DATE='2026-01-02T03:04:05Z'

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }

run() { local repo="$1"; shift; (cd "$repo" && "$SEAMS" "$@" 2>&1); }

make_repo() {
  local name="$1" repo
  repo="$TMP_ROOT/$name"
  mkdir -p "$repo/.seams/$name" "$repo/docs/plans"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS packet test"
  git -C "$repo" config user.email "seams-packet@example.test"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
TOML
  printf '%s' "$repo"
}

approve_master_for_state() {
  local repo="$1" issue sha
  issue="$(basename "$repo")"
  cat >"$repo/docs/plans/master.md" <<MASTER
---
artifact: master_plan
issue: $issue
title: Packet scenario master
---
# Master plan
MASTER
  cat >>"$repo/.seams/seams.toml" <<'TOML'
plan = "docs/plans/master.md"
TOML
  git -C "$repo" add .seams/seams.toml docs/plans/master.md
  git -C "$repo" commit -qm seed
  run "$repo" record docs/plans/master.md --outcome approved --source agent-session:master-review >/dev/null
  run "$repo" record docs/plans/master.md --outcome approved --source discuss-session:master-human >/dev/null
  run "$repo" record docs/plans/master.md --outcome committing --source agent-session:master-github >/dev/null
  git -C "$repo" commit -qm 'publish master' --allow-empty
  sha="$(git -C "$repo" rev-parse --short HEAD)"
  run "$repo" record docs/plans/master.md --outcome committed --source "commit:$sha" >/dev/null
  run "$repo" record docs/plans/master.md --outcome complete --source pr:1 >/dev/null
}

write_slot_plan() {
  local repo="$1" id="$2" n="$3" file i
  file="$repo/.seams/$(basename "$repo")/$id-CH-009-packet-plan.md"
  cat >"$file" <<PLAN
---
artifact: seam_plan
issue: $(basename "$repo")
seam_id: "$id"
title: "Packet seam $id"
tier: 1
checklist_ids: ["CH-009"]
requires_human_approval: false
seam_kind: implementation
commit_slots: $n
---
# Packet seam

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
PLAN
  for ((i=1; i<=n; i++)); do printf '| c%s | scope %s | file%s | true |\n' "$i" "$i" "$i" >>"$file"; done
  printf '%s' "$file"
}

approve_and_start() {
  local repo="$1" rel="$2" out
  out="$(run "$repo" record "$rel" --outcome approved --source agent-session:packet-review)" || fail "plan approval" "$out"
  out="$(run "$repo" record "$rel" --outcome started --source agent-session:packet-implementer)" || fail "plan start" "$out"
}

capture_run() {
  local repo="$1" id="$2" label="$3" out
  out="$(run "$repo" verify --seam "$id" --label "$label" -- true)" || return $?
  sed -n 's/^run_id: //p' <<<"$out"
}

binding_hash_of() {
  local repo="$1" id="$2"
  (
    cd "$repo"
    # shellcheck source=/dev/null
    SEAMS_SOURCE_ONLY=1 source "$SEAMS"
    seam_binding_hash "$repo" "$repo/.seams/$(basename "$repo")" "$id"
  )
}

packet_json_field() {
  local repo="$1" id="$2" expr="$3"
  run "$repo" diff "$id" --packet --json | yq -p json -oy -r "$expr"
}

evidence_currency() {
  local repo="$1" id="$2" run_id="$3"
  RUN="$run_id" yq -p json -oy -r '.evidence[] | select(.run_id == strenv(RUN)) | .currency' \
    <<<"$(run "$repo" diff "$id" --packet --json)"
}

evidence_integrity() {
  local repo="$1" id="$2" run_id="$3"
  RUN="$run_id" yq -p json -oy -r '.evidence[] | select(.run_id == strenv(RUN)) | .integrity' \
    <<<"$(run "$repo" diff "$id" --packet --json)"
}

scenario_packet_sections_and_determinism() {
  local repo file rel out rid h1 h2 recomputed
  repo="$(make_repo packet-basic)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 1)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  printf 'code v1\n' >"$repo/f1"; git -C "$repo" add f1
  rid="$(capture_run "$repo" 0001 tests)" || fail "verify capture"

  # verify stamped the binding hash into the evidence provenance header
  grep -q '^# binding:  seams-diff-binding-v1 [0-9a-f]\{64\}$' \
    "$repo/.seams/packet-basic/evidence/$rid.log" || fail "verify must stamp the binding hash into the evidence header"

  out="$(run "$repo" diff 0001 --packet)" || fail "packet emission" "$out"
  assert_contains "$out" '# seams packet — seam 0001 (packet-basic)' "packet title"
  assert_contains "$out" 'schema: seams.packet.v1' "packet schema"
  assert_contains "$out" '## binding' "section: binding"
  assert_contains "$out" '## plan binding' "section: plan binding"
  assert_contains "$out" '## slot records' "section: slot records"
  assert_contains "$out" '## evidence ledger' "section: evidence ledger"
  assert_contains "$out" '## review history (refs)' "section: review refs"
  assert_contains "$out" '## reviewable diff' "section: reviewable diff"
  assert_contains "$out" 'scheme: seams-diff-binding-v1' "binding scheme"
  assert_contains "$out" 'mode: staged' "single-slot staged mode"
  assert_contains "$out" 'c1  check: true  (scope: scope 1; files: file1)' "criterion with check command"
  assert_contains "$out" "run: $rid" "evidence run listed"
  assert_contains "$out" '  currency: current' "verify run current"
  assert_contains "$out" 'rule: cite `current` runs as evidence' "incremental rule stated"
  assert_contains "$out" "$rel: rounds=1 (approved) — seams feedback $rel" "review refs by reference"
  assert_contains "$out" '+code v1' "full hunks present"
  assert_not_contains "$out" 'agent-session:packet-review' "no prose/sources beyond machine facts"

  # deterministic: byte-identical modulo the generated_at envelope line
  run "$repo" diff 0001 --packet | grep -v '^generated_at' >"$TMP_ROOT/pkt-a.txt"
  run "$repo" diff 0001 --packet | grep -v '^generated_at' >"$TMP_ROOT/pkt-b.txt"
  cmp -s "$TMP_ROOT/pkt-a.txt" "$TMP_ROOT/pkt-b.txt" || fail "text packet must be byte-identical modulo generated_at"
  run "$repo" diff 0001 --packet --json | yq -p json -o json -I0 'del(.generated_at)' >"$TMP_ROOT/pkt-a.json"
  run "$repo" diff 0001 --packet --json | yq -p json -o json -I0 'del(.generated_at)' >"$TMP_ROOT/pkt-b.json"
  cmp -s "$TMP_ROOT/pkt-a.json" "$TMP_ROOT/pkt-b.json" || fail "json packet must be byte-identical modulo generated_at"

  # json shape + binding hash matches an independent recomputation
  assert_eq "$(packet_json_field "$repo" 0001 '.schema')" "seams.packet.v1" "json schema id"
  assert_eq "$(packet_json_field "$repo" 0001 '.binding.scheme')" "seams-diff-binding-v1" "json binding scheme"
  assert_eq "$(packet_json_field "$repo" 0001 '.plan.criteria[0].check')" "true" "json criterion check"
  assert_eq "$(packet_json_field "$repo" 0001 '.plan.checklist_ids[0]')" "CH-009" "json checklist id"
  assert_eq "$(packet_json_field "$repo" 0001 '.diff.mode')" "staged" "json diff mode"
  h1="$(packet_json_field "$repo" 0001 '.binding.hash')"
  recomputed="$(binding_hash_of "$repo" 0001)"
  assert_eq "$h1" "$recomputed" "packet binding hash equals recomputed seam_binding_hash"

  # --seam flag form is equivalent to the positional form
  h2="$(run "$repo" diff --seam 0001 --packet --json | yq -p json -oy -r '.binding.hash')"
  assert_eq "$h2" "$h1" "--seam flag form equals positional form"
  echo "ok: packet emits all six sections, stable json, and a reproducible binding hash"
}

scenario_packet_currency_flips() {
  local repo file rel rid rid2 out
  repo="$(make_repo packet-currency)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 1)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  printf 'code v1\n' >"$repo/f1"; git -C "$repo" add f1
  rid="$(capture_run "$repo" 0001 tests)" || fail "verify capture"
  assert_eq "$(evidence_currency "$repo" 0001 "$rid")" "current" "fresh run is current"

  # prose edit to a .seams artifact — even staged — must NOT flip currency
  printf '\nextra prose line for the reviewer\n' >>"$file"
  git -C "$repo" add "$rel"
  assert_eq "$(evidence_currency "$repo" 0001 "$rid")" "current" "prose edit must not flip evidence to stale"

  # staged CODE change must flip it
  printf 'code v2\n' >"$repo/f1"; git -C "$repo" add f1
  assert_eq "$(evidence_currency "$repo" 0001 "$rid")" "stale" "staged code change must flip evidence to stale"

  # a new run against the new state is current; ledger-bound integrity intact
  run "$repo" record "$rel" --outcome started --source agent-session:packet-implementer >/dev/null
  rid2="$(capture_run "$repo" 0001 extended)" || fail "second capture"
  run "$repo" record "$rel" --outcome verified --source verifier-session:packet-verifier --evidence "$rid2" >/dev/null \
    || fail "verified record"
  assert_eq "$(evidence_currency "$repo" 0001 "$rid2")" "current" "fresh run current again"
  assert_eq "$(evidence_integrity "$repo" 0001 "$rid2")" "recorded-intact" "ledger-bound evidence intact"
  assert_eq "$(evidence_integrity "$repo" 0001 "$rid")" "unrecorded" "unbound run reads unrecorded"

  # tampering with a ledger-bound evidence file is detected and wins
  printf 'tampered\n' >>"$repo/.seams/packet-currency/evidence/$rid2.log"
  assert_eq "$(evidence_integrity "$repo" 0001 "$rid2")" "tampered" "tampered integrity detected"
  assert_eq "$(evidence_currency "$repo" 0001 "$rid2")" "tampered" "tampered currency wins over binding match"

  # a ledger-referenced evidence file missing from disk is reported
  mv "$repo/.seams/packet-currency/evidence/$rid2.log" "$TMP_ROOT/held.log"
  assert_eq "$(evidence_integrity "$repo" 0001 "$rid2")" "missing" "missing bound evidence reported"
  assert_eq "$(evidence_currency "$repo" 0001 "$rid2")" "tampered" "missing evidence is never current"
  mv "$TMP_ROOT/held.log" "$repo/.seams/packet-currency/evidence/$rid2.log"
  echo "ok: currency flips on staged code, never on prose; tampered/missing evidence detected"
}

scenario_packet_multislot_cumulative() {
  local repo file rel rid1 ridf sha1 out json
  repo="$(make_repo packet-multi)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 2)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"

  printf 'g1\n' >"$repo/g1"; git -C "$repo" add g1
  rid1="$(run "$repo" verify --seam 0001 --slot c1 | sed -n 's/^run_id: //p')" || fail "c1 capture"
  run "$repo" record "$rel" --outcome committing --slot c1 --source agent-session:packet-implementer >/dev/null
  git -C "$repo" commit -qm c1; sha1="$(git -C "$repo" rev-parse HEAD)"
  run "$repo" record "$rel" --outcome committed --slot c1 --source "commit:$sha1" --evidence "$rid1" >/dev/null

  printf 'g2\n' >"$repo/g2"; git -C "$repo" add g2
  ridf="$(capture_run "$repo" 0001 final)" || fail "final capture"

  out="$(run "$repo" diff 0001 --packet)" || fail "multi-slot packet" "$out"
  assert_contains "$out" 'mode: staged_cumulative' "cumulative mode"
  assert_contains "$out" "c1  sha: $sha1  ancestry: in-history" "slot record with ancestry"
  assert_contains "$out" 'scope:        scope 1' "slot row snapshot"

  # reviewable diff == recorded slot commits + staged final slot, exactly
  json="$(run "$repo" diff 0001 --packet --json)"
  yq -p json -oy -r '.diff.patch' <<<"$json" >"$TMP_ROOT/pkt-patch.txt"
  git -C "$repo" diff --cached "$sha1^" >"$TMP_ROOT/git-patch.txt"
  # yq -r strips the trailing newline; compare content-wise
  diff <(cat "$TMP_ROOT/pkt-patch.txt") <(cat "$TMP_ROOT/git-patch.txt") >/dev/null \
    || fail "packet reviewable diff must equal recorded slots + staged final slot"
  assert_contains "$(yq -p json -oy -r '.diff.patch' <<<"$json")" 'g1' "cumulative includes recorded slot"
  assert_contains "$(yq -p json -oy -r '.diff.patch' <<<"$json")" 'g2' "cumulative includes staged final work"

  # mixed evidence states drive the incremental-verification decision:
  # the pre-commit slot run is stale (state moved on), the final run is current.
  assert_eq "$(evidence_currency "$repo" 0001 "$rid1")" "stale" "slot run captured before the slot commit is stale"
  assert_eq "$(evidence_currency "$repo" 0001 "$ridf")" "current" "final-state run is current"
  echo "ok: multi-slot packet resolves the cumulative diff and mixed evidence currency"
}

scenario_packet_guards_and_diff_compat() {
  local repo file rel out rc direct sha
  repo="$(make_repo packet-guards)"; approve_master_for_state "$repo"
  file="$(write_slot_plan "$repo" 0001 1)"; rel="${file#"$repo"/}"; approve_and_start "$repo" "$rel"
  printf 'x\n' >"$repo/x"; git -C "$repo" add x

  if out="$(run "$repo" diff 0001 --json)"; then fail "--json without --packet must fail" "$out"; fi
  assert_contains "$out" '--json requires --packet' "json guard message"
  sha="$(git -C "$repo" rev-parse HEAD)"
  if out="$(run "$repo" diff "$sha" --packet)"; then fail "--packet with a raw ref must fail" "$out"; fi
  assert_contains "$out" '--packet takes a seam id' "raw-ref guard message"
  if out="$(run "$repo" diff 9999 --packet)"; then fail "unknown seam must fail" "$out"; fi
  assert_contains "$out" "no seam '9999'" "unknown seam message"

  # plain `seams diff <id>` is byte-compatible with the legacy rendering
  out="$TMP_ROOT/compat.diff"
  (cd "$repo" && "$SEAMS" diff 0001) >"$out" 2>&1 || fail "plain diff"
  direct="$TMP_ROOT/compat.direct"
  { printf '# seam 0001 — not committed; staged diff:\n\n'; git -C "$repo" diff --cached; } >"$direct"
  cmp -s "$out" "$direct" || fail "plain seams diff must keep legacy bytes"

  # raw git refs still pass through to `git show`
  out="$(run "$repo" diff "$sha")" || fail "ref diff"
  assert_contains "$out" "commit $sha" "git show passthrough"
  echo "ok: packet guards fail loudly and plain diff stays byte-compatible"
}

scenario_packet_sections_and_determinism
scenario_packet_currency_flips
scenario_packet_multislot_cumulative
scenario_packet_guards_and_diff_compat

echo "seams packet scenario tests passed"
