#!/usr/bin/env bash
set -euo pipefail
export SEAMS_NO_DAEMON=1

# Hermetic coverage for cmd_author body validation and its large-body
# performance guard. Each scenario uses temporary git repositories.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SEAMS="$ROOT/bin/seams.sh"
command -v yq >/dev/null 2>&1 || { echo "yq is required" >&2; exit 1; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/seams-author-scenarios.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT
export SEAMS_PR_VERIFY=off

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_file_absent() { [[ ! -e "$1" ]] || fail "$2: unexpected file $1"; }
assert_not_contains() { ! grep -Fq -e "$2" <<<"$1" || fail "$3: unexpectedly found '$2'" "$1"; }
assert_file() { [[ -f "$1" ]] || fail "$2: expected file $1"; }

make_repo() {
  local name="$1" repo
  repo="$TMP_ROOT/$name"
  mkdir -p "$repo/.seams/$name"
  git init -q "$repo"
  git -C "$repo" config user.name "SEAMS author test"
  git -C "$repo" config user.email "seams-author@example.test"
  cat >"$repo/.seams/seams.toml" <<TOML
[seams]
issue = "$name"
branch_prefix = "feat/$name-"
TOML
  printf '%s' "$repo"
}

author() { local repo="$1" body="$2"; shift 2; (cd "$repo" && printf '%s\n' "$body" | "$SEAMS" "$@" 2>&1); }

assert_body_round_trip() {
  local file="$1" body="$2" message="$3" expected actual bytes
  expected="$TMP_ROOT/expected-body"
  actual="$TMP_ROOT/actual-body"
  printf '%s\n' "$body" >"$expected"
  bytes="$(wc -c <"$expected" | tr -d ' ')"
  tail -c "$bytes" "$file" >"$actual"
  cmp -s "$expected" "$actual" || fail "$message: authored body bytes differ"
}

assert_rejected_body() {
  local name="$1" body="$2" repo out file
  repo="$(make_repo "author-$name")"
  file="$repo/.seams/author-$name/0001-OPS-01-body-plan.md"
  if out="$(author "$repo" "$body" plan --seam 1 --checklist OPS-01 --slug body --tier 1 --title Body)"; then
    fail "$name body should be rejected" "$out"
  fi
  assert_contains "$out" 'the streamed body is empty' "$name rejection"
  assert_file_absent "$file" "$name rejection is atomic"
}

assert_accepted_body() {
  local name="$1" body="$2" repo out file
  repo="$(make_repo "author-$name")"
  file="$repo/.seams/author-$name/0001-OPS-01-body-plan.md"
  out="$(author "$repo" "$body" plan --seam 1 --checklist OPS-01 --slug body --tier 1 --title Body)" \
    || fail "$name body should be accepted" "$out"
  assert_file "$file" "$name acceptance"
  assert_body_round_trip "$file" "$body" "$name acceptance"
}

scenario_body_validation() {
  assert_rejected_body empty ''
  assert_rejected_body spaces '   '
  assert_rejected_body tabs $'\t\t'
  assert_rejected_body newlines $'\n\n'
  assert_rejected_body carriage-returns $'\r\r'
  assert_rejected_body mixed-whitespace $'\t\n\r\v\f'
  assert_accepted_body plain '# Plan'
  assert_accepted_body wrapped $' \t\n# Plan\nBody.\r\t '
  echo "ok: empty and whitespace-only bodies reject while content bodies accept"
}

scenario_malformed_byte_locale() {
  local body old_result glob_result
  body="$(printf '\x80')"
  local LC_ALL=en_US.UTF-8

  if [[ -n "${body//[[:space:]]/}" ]]; then
    old_result=non-empty
  else
    old_result=empty
  fi
  if [[ "$body" == *[![:space:]]* ]]; then
    glob_result=non-empty
  else
    glob_result=empty
  fi

  [[ "$glob_result" == "$old_result" ]] \
    || fail "glob and substitution checks disagree for raw 0x80 in en_US.UTF-8" \
      "old=$old_result glob=$glob_result"
  [[ "$glob_result" == non-empty ]] \
    || fail "raw 0x80 should classify as non-empty in en_US.UTF-8"
  echo "ok: malformed UTF-8 byte has equivalent non-empty classification in a UTF-8 locale"
}

scenario_large_body_perf() {
  local repo size seam body out file start elapsed
  repo="$(make_repo author-large-body)"
  seam=1
  for size in 8192 32768; do
    printf -v body 'x%*s' "$((size - 1))" ''
    start=$SECONDS
    out="$(author "$repo" "$body" plan --seam "$seam" --checklist OPS-01 --slug "body-$size" --tier 1 --title Body)" \
      || fail "$size-byte whitespace-heavy body should be accepted" "$out"
    elapsed=$((SECONDS - start))
    [[ "$elapsed" -lt 5 ]] || fail "$size-byte whitespace-heavy authoring took ${elapsed}s (expected <5s)" "$out"
    file="$repo/.seams/author-large-body/$(printf '%04d' "$seam")-OPS-01-body-$size-plan.md"
    assert_file "$file" "$size-byte artifact"
    assert_body_round_trip "$file" "$body" "$size-byte round trip"
    seam=$((seam + 1))
  done
  echo "ok: 8KB and 32KB whitespace-heavy bodies author in under 5s and round-trip"
}

# ── plan_lint_findings: the mechanical half of plan review, refused at author
# time instead of 40-70 minutes later in a review round. Each check below was a
# repeat finding in a real 33-seam corpus; all four run clean on 32 real plans,
# so a false positive here is a regression, not a taste change.
HUMAN_SUMMARY_OK="## Human Summary

This seam adds a redaction config endpoint so operators can read the active rule
set without a deploy. It changes no stored data and no authorization boundary,
so the blast radius is one read-only route. If it regresses, the endpoint returns
stale configuration and nothing else is affected by the change at all here.

## Seam Boundary

One route, one handler."

scenario_plan_lint_human_summary() {
  local repo out
  repo="$(make_repo "author-lint-hs")"

  # Advisory, never fatal: presence is only half the contract and the half that
  # matters (does the summary match the design?) is not checkable here. The
  # renamed-section case is the real 0001-0006 drift ('## Tier 3 Callout').
  out="$(author "$repo" "## Tier 3 Callout

This seam changes a schema and needs human approval before implementation runs." \
    plan --seam 1 --checklist OPS-01 --slug renamed --tier 3 --title Renamed)" \
    || fail 'a missing Human Summary must warn, not refuse' "$out"
  assert_contains "$out" "warning: no '## Human Summary' section" 'renamed-section warning'
  assert_file "$repo/.seams/author-lint-hs/0001-OPS-01-renamed-plan.md" 'renamed-section still authored'

  # Present but too thin to stand alone at the gate.
  out="$(author "$repo" "## Human Summary

Adds an endpoint." plan --seam 2 --checklist OPS-01 --slug thin --tier 3 --title Thin)" \
    || fail 'a thin Human Summary must warn, not refuse' "$out"
  assert_contains "$out" "is only" 'thin-summary warning'

  # A substantive summary is silent.
  out="$(author "$repo" "$HUMAN_SUMMARY_OK" plan --seam 3 --checklist OPS-01 --slug good --tier 3 --title Good)" \
    || fail 'tier 3 plan with a substantive Human Summary should be accepted' "$out"
  assert_file "$repo/.seams/author-lint-hs/0003-OPS-01-good-plan.md" 'substantive summary accepted'
  assert_not_contains "$out" 'Human Summary' 'substantive summary warns about nothing'

  # Tier 1 is out of scope for the check entirely.
  out="$(author "$repo" '## Seam Boundary

One function.' plan --seam 4 --checklist OPS-01 --slug tier1 --tier 1 --title Tier1)" \
    || fail 'tier 1 plan should not require a Human Summary' "$out"
  assert_not_contains "$out" 'Human Summary' 'tier 1 is not warned about a Human Summary'

  echo "ok: Human Summary warns (not refuses), scoped to Tier 3 / plan_only"
}

scenario_plan_lint_slots() {
  local repo out
  repo="$(make_repo "author-lint-slots")"

  # The CLI-generated TODO scaffold stays authorable — it is a deliberate
  # affordance (tests/seams-slot-scenarios.sh scenario_authoring), so the lint
  # must not forbid the flag that produces it.
  out="$(author "$repo" "$HUMAN_SUMMARY_OK" plan --seam 1 --checklist OPS-01 --slug scaffold \
    --tier 3 --title Scaffold --commit-slots 2)" \
    || fail 'CLI-scaffolded TODO slots should remain authorable' "$out"

  # A verification cell that references another slot instead of giving a command.
  if out="$(author "$repo" "$HUMAN_SUMMARY_OK

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | add route | src/a.rs | V1 then the desktop lane |" \
    plan --seam 2 --checklist OPS-01 --slug label --tier 3 --title Label --commit-slots 1)"; then
    fail 'slot verification naming a label should be refused' "$out"
  fi
  assert_contains "$out" 'references a verification label' 'slot label rejection'

  # Prose instead of a command.
  if out="$(author "$repo" "$HUMAN_SUMMARY_OK

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | add route | src/a.rs | run the db suite |" \
    plan --seam 3 --checklist OPS-01 --slug prose --tier 3 --title Prose --commit-slots 1)"; then
    fail 'prose slot verification should be refused' "$out"
  fi
  assert_contains "$out" 'reads as prose' 'slot prose rejection'

  # A real command — including a leading VAR=value env prefix — is accepted.
  out="$(author "$repo" "$HUMAN_SUMMARY_OK

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | add route | src/a.rs | \`CARGO_INCREMENTAL=0 cargo test -p api --lib routes\` |" \
    plan --seam 4 --checklist OPS-01 --slug realcmd --tier 3 --title RealCmd --commit-slots 1)" \
    || fail 'env-prefixed slot command should be accepted' "$out"

  echo "ok: slot verification cells must be runnable commands, not labels or prose"
}

scenario_plan_lint_lockfile() {
  local repo out
  repo="$(make_repo "author-lint-lock")"

  if out="$(author "$repo" "$HUMAN_SUMMARY_OK" plan --seam 1 --checklist OPS-01 --slug nolock \
    --tier 3 --title NoLock --list expected_files=crates/api/Cargo.toml)"; then
    fail 'manifest without its lockfile should be refused' "$out"
  fi
  assert_contains "$out" 'omits its companion Cargo.lock' 'lockfile rejection'

  out="$(author "$repo" "$HUMAN_SUMMARY_OK" plan --seam 2 --checklist OPS-01 --slug withlock \
    --tier 3 --title WithLock --list expected_files=crates/api/Cargo.toml --list expected_files=Cargo.lock)" \
    || fail 'manifest plus lockfile should be accepted' "$out"

  # A source file that merely lives next to a manifest must not trip the check.
  out="$(author "$repo" "$HUMAN_SUMMARY_OK" plan --seam 3 --checklist OPS-01 --slug srconly \
    --tier 3 --title SrcOnly --list expected_files=crates/api/src/routes/mod.rs)" \
    || fail 'source-only expected_files should be accepted' "$out"

  echo "ok: dependency manifests must bring their lockfile"
}

scenario_body_validation
scenario_malformed_byte_locale
scenario_large_body_perf
scenario_plan_lint_human_summary
scenario_plan_lint_slots
scenario_plan_lint_lockfile

echo "All seams author scenarios passed."
