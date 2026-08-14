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
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_file_absent() { [[ ! -e "$1" ]] || fail "$2: unexpected file $1"; }
assert_not_contains() { ! grep -Fq -e "$2" <<<"$1" || fail "$3: unexpectedly found '$2'" "$1"; }
assert_file() { [[ -f "$1" ]] || fail "$2: expected file $1"; }
permission_mode() { stat -f '%Lp' "$1" 2>/dev/null || stat -c '%a' "$1" 2>/dev/null; }
assert_no_author_temps() {
  local dir="$1" message="$2" found
  found="$(find "$dir" -maxdepth 1 \( -name '.author.*' -o -name '.author-input.*' -o -name '.patch-input.*' \) -print)"
  [[ -z "$found" ]] || fail "$message: leaked author temp files" "$found"
}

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

scenario_section_patch() {
  local repo plan report before_fm after_fm before_digest out log
  repo="$(make_repo author-patch)"
  plan="$repo/.seams/author-patch/0001-OPS-01-patch-plan.md"
  report="$repo/.seams/author-patch/0001-OPS-01-patch-report.md"
  author "$repo" $'## Discovery\nold\n\n```md\n## Fenced\n```\n\n## Risks\nkeep' \
    plan --seam 1 --checklist OPS-01 --slug patch --tier 1 --title Patch >/dev/null
  before_fm="$(sed -n '1,/^---$/p' "$plan"; sed -n '2,/^---$/p' "$plan")"
  out="$(author "$repo" $'## Discovery\nnew\n\n````md\n## Still fenced\n```\n~~~\n## Also fenced\n````\n~~~md\n## Tilde fenced\n~~~ trailing text\n## Still tilde fenced\n~~~' plan --seam 1 --patch --section '## Discovery')" \
    || fail 'plan section patch should succeed' "$out"
  assert_contains "$out" 'patched ## Discovery' 'plan patch output'
  assert_contains "$(cat "$plan")" '## Still fenced' 'short closing fence does not expose an H2'
  assert_contains "$(cat "$plan")" '## Also fenced' 'mismatched fence character does not expose an H2'
  assert_contains "$(cat "$plan")" '## Still tilde fenced' 'closing fence with trailing text does not expose an H2'
  assert_contains "$(cat "$plan")" $'## Risks\nkeep' 'unrelated plan section preserved'
  assert_not_contains "$(cat "$plan")" 'old' 'old plan section replaced'
  after_fm="$(sed -n '1,/^---$/p' "$plan"; sed -n '2,/^---$/p' "$plan")"
  [[ "$before_fm" == "$after_fm" ]] || fail 'patch changed front matter'

  author "$repo" $'## Summary\nold report\n\n## Verification\nkeep report' \
    report --seam 1 --checklist OPS-01 --slug patch --tier 1 --title Patch >/dev/null
  author "$repo" $'## Summary\nnew report' report --seam 1 --patch --section '## Summary' >/dev/null
  assert_contains "$(cat "$report")" $'## Summary\nnew report' 'report uses shared patch path'
  assert_contains "$(cat "$report")" $'## Verification\nkeep report' 'report unrelated section preserved'

  before_digest="$(shasum -a 256 "$plan" | awk '{print $1}')"
  for spec in \
    $'wrong|## Wrong\nx|## Discovery|heading does not equal' \
    $'multi|## Discovery\nx\n## Other\ny|## Discovery|exactly one unfenced H2' \
    $'missing|## Missing\nx|## Missing|not found'; do
    IFS='|' read -r _ fragment heading expected <<<"$spec"
    if out="$(author "$repo" "$fragment" plan --seam 1 --patch --section "$heading")"; then fail "$_ patch should fail" "$out"; fi
    assert_contains "$out" "$expected" "$_ patch rejection"
    assert_eq "$(shasum -a 256 "$plan" | awk '{print $1}')" "$before_digest" "$_ patch is atomic"
  done
  if out="$(author "$repo" '' plan --seam 1 --patch --section '## Discovery')"; then fail 'empty patch should fail' "$out"; fi
  assert_contains "$out" 'patch section is empty' 'empty patch rejection'
  if out="$(author "$repo" '## Discovery' plan --seam 1 --patch --section '## Discovery')"; then fail 'heading-only patch should fail' "$out"; fi
  assert_contains "$out" 'section content is empty' 'heading-only patch rejection'
  if out="$(author "$repo" $'## Discovery\n\n \t' plan --seam 1 --patch --section '## Discovery')"; then fail 'blank heading-only patch should fail' "$out"; fi
  assert_contains "$out" 'section content is empty' 'blank heading-only patch rejection'
  if out="$(author "$repo" $'## Discovery\nx\n```md\n## Hidden\n~~~' plan --seam 1 --patch --section '## Discovery')"; then fail 'mismatched unclosed fragment fence should fail' "$out"; fi
  assert_contains "$out" 'unclosed or mismatched fenced code block' 'mismatched fragment fence rejection'
  assert_eq "$(shasum -a 256 "$plan" | awk '{print $1}')" "$before_digest" 'unbalanced fragment rejection is atomic'
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 1 --patch --section '## Discovery' --tier 1)"; then fail 'patch/create combination should fail' "$out"; fi
  assert_contains "$out" 'mutually exclusive' 'patch/create flags rejected'
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 1 --patch --section '## Discovery' --overwrite)"; then fail 'patch/overwrite combination should fail' "$out"; fi
  assert_contains "$out" 'mutually exclusive' 'patch/overwrite rejected'
  if out="$(author "$repo" $'## X\nx' plan --seam 99 --patch --section '## X')"; then fail 'missing target should fail' "$out"; fi
  assert_contains "$out" 'no existing plan to patch' 'missing target rejection'
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 1 --patch --section)"; then fail 'missing section value should fail' "$out"; fi
  assert_contains "$out" '--section requires a value' 'missing section value diagnostic'

  cp "$plan" "$repo/.seams/author-patch/0002-OPS-01-dup-plan.md"
  sed -i.bak 's/seam_id: "0001"/seam_id: "0002"/' "$repo/.seams/author-patch/0002-OPS-01-dup-plan.md"; rm -f "$repo/.seams/author-patch/0002-OPS-01-dup-plan.md.bak"
  cat >>"$repo/.seams/author-patch/0002-OPS-01-dup-plan.md" <<'DUP'

## Discovery
second
DUP
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 2 --patch --section '## Discovery')"; then fail 'duplicate target should fail' "$out"; fi
  assert_contains "$out" 'target section is duplicated' 'duplicate target rejection'

  cp "$plan" "$repo/.seams/author-patch/0003-OPS-01-link-source.md"
  ln -s 0003-OPS-01-link-source.md "$repo/.seams/author-patch/0003-OPS-01-link-plan.md"
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 3 --patch --section '## Discovery')"; then fail 'symlink target should fail' "$out"; fi
  assert_contains "$out" 'regular non-symlink' 'symlink target rejection'
  mkdir "$repo/.seams/author-patch/0004-OPS-01-directory-plan.md"
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 4 --patch --section '## Discovery')"; then fail 'non-regular target should fail' "$out"; fi
  assert_contains "$out" 'regular non-symlink' 'non-regular target rejection'

  cp "$plan" "$repo/.seams/author-patch/0005-OPS-01-unclosed-plan.md"
  sed -i.bak 's/seam_id: "0001"/seam_id: "0005"/' "$repo/.seams/author-patch/0005-OPS-01-unclosed-plan.md"; rm -f "$repo/.seams/author-patch/0005-OPS-01-unclosed-plan.md.bak"
  printf '\n```md\n## Ambiguous source heading\n' >>"$repo/.seams/author-patch/0005-OPS-01-unclosed-plan.md"
  before_digest="$(shasum -a 256 "$repo/.seams/author-patch/0005-OPS-01-unclosed-plan.md" | awk '{print $1}')"
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 5 --patch --section '## Discovery')"; then fail 'unclosed source fence should fail' "$out"; fi
  assert_contains "$out" 'section matching is ambiguous' 'unclosed source fence rejection'
  assert_eq "$(shasum -a 256 "$repo/.seams/author-patch/0005-OPS-01-unclosed-plan.md" | awk '{print $1}')" "$before_digest" 'unclosed source rejection is atomic'

  cp "$plan" "$repo/.seams/author-patch/0006-OPS-01-metadata-plan.md"
  sed -i.bak 's/seam_id: "0001"/seam_id: "0006"/' "$repo/.seams/author-patch/0006-OPS-01-metadata-plan.md"; rm -f "$repo/.seams/author-patch/0006-OPS-01-metadata-plan.md.bak"
  awk '{ print; if ($0 ~ /^tier:/) print "status: approved" }' "$repo/.seams/author-patch/0006-OPS-01-metadata-plan.md" >"$repo/.seams/author-patch/.metadata.tmp"
  mv "$repo/.seams/author-patch/.metadata.tmp" "$repo/.seams/author-patch/0006-OPS-01-metadata-plan.md"
  before_digest="$(shasum -a 256 "$repo/.seams/author-patch/0006-OPS-01-metadata-plan.md" | awk '{print $1}')"
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 6 --patch --section '## Discovery')"; then fail 'candidate lifecycle metadata should fail lint' "$out"; fi
  assert_contains "$out" "lifecycle field 'status:'" 'candidate metadata lint rejection'
  assert_eq "$(shasum -a 256 "$repo/.seams/author-patch/0006-OPS-01-metadata-plan.md" | awk '{print $1}')" "$before_digest" 'candidate metadata rejection is atomic'

  cp "$plan" "$repo/.seams/author-patch/0008-OPS-01-scalar-plan.md"
  sed -i.bak 's/seam_id: "0001"/seam_id: "0008"/' "$repo/.seams/author-patch/0008-OPS-01-scalar-plan.md"; rm -f "$repo/.seams/author-patch/0008-OPS-01-scalar-plan.md.bak"
  awk '/^checklist_ids:/{print "checklist_ids: OPS-01"; skip=1; next} skip && /^  - /{next} {skip=0; print}' \
    "$repo/.seams/author-patch/0008-OPS-01-scalar-plan.md" >"$repo/.seams/author-patch/.scalar.tmp"
  mv "$repo/.seams/author-patch/.scalar.tmp" "$repo/.seams/author-patch/0008-OPS-01-scalar-plan.md"
  before_digest="$(shasum -a 256 "$repo/.seams/author-patch/0008-OPS-01-scalar-plan.md" | awk '{print $1}')"
  if out="$(author "$repo" $'## Discovery\nx' plan --seam 8 --patch --section '## Discovery')"; then fail 'scalar checklist_ids should fail lint' "$out"; fi
  assert_contains "$out" 'checklist_ids must be a YAML sequence' 'scalar checklist metadata rejection'
  assert_eq "$(shasum -a 256 "$repo/.seams/author-patch/0008-OPS-01-scalar-plan.md" | awk '{print $1}')" "$before_digest" 'scalar checklist rejection is atomic'

  chmod 640 "$plan"
  author "$repo" $'## Discovery\npermission-safe' plan --seam 1 --patch --section '## Discovery' >/dev/null
  assert_eq "$(permission_mode "$plan")" '640' 'patch preserves permission mode'

  author "$repo" $'## Telemetry\ncreated with overwrite flag' plan --seam 7 --checklist OPS-01 --slug telemetry --tier 1 --title Telemetry --overwrite >/dev/null
  author "$repo" $'## Telemetry\noverwritten' plan --seam 7 --checklist OPS-01 --slug telemetry --tier 1 --title Telemetry --overwrite >/dev/null
  log="$(grep '"exit":0' "$repo/.seams/commands.jsonl" | grep '"author_mode":"create"' | grep '"args":"--seam 7 ' | head -1)"
  [[ -n "$log" ]] || fail 'successful --overwrite create telemetry missing'
  log="$(grep '"exit":0' "$repo/.seams/commands.jsonl" | grep '"author_mode":"overwrite"' | grep '"args":"--seam 7 ' | head -1)"
  [[ -n "$log" ]] || fail 'successful overwrite telemetry missing'

  log="$(grep '"input_bytes":15,"section":"## Discovery"' "$repo/.seams/commands.jsonl" | grep '"exit":1' | head -1)"
  assert_contains "$log" '"artifact":"plan"' 'failed patch telemetry artifact'
  assert_contains "$log" '"author_mode":"patch"' 'failed patch telemetry mode'
  assert_contains "$log" '"section":"## Discovery"' 'failed patch telemetry section'
  assert_contains "$log" '"input_bytes":15' 'failed patch telemetry input bytes'
  assert_contains "$log" '"exit":1' 'failed patch telemetry has nonzero exit'
  log="$(grep '"cmd":"report"' "$repo/.seams/commands.jsonl" | head -1)"
  assert_contains "$log" '"author_mode":"create"' 'create telemetry mode'
  assert_contains "$log" '"input_bytes":51' 'create telemetry bytes'
  echo "ok: plan/report section patch is validated, atomic, preserving, and instrumented"
}

scenario_patch_path_safety() {
  local original repo plan out outside marker heading

  original="$(make_repo author-apostrophe)"
  repo="$TMP_ROOT/repo'; touch PWNED; #"
  mv "$original" "$repo"
  marker="$repo/PWNED"
  plan="$repo/.seams/author-apostrophe/0001-OPS-01-safe-plan.md"
  author "$repo" $'## Safe\nold' plan --seam 1 --checklist OPS-01 --slug safe --tier 1 --title Safe >/dev/null
  author "$repo" $'## Safe\nnew' plan --seam 1 --patch --section '## Safe' >/dev/null
  if out="$(author "$repo" '## Safe' plan --seam 1 --patch --section '## Safe')"; then fail 'apostrophe-path failed patch should reject' "$out"; fi
  assert_file_absent "$marker" 'apostrophe path cannot execute trap shell code'
  assert_no_author_temps "$repo/.seams/author-apostrophe" 'apostrophe path cleanup'
  assert_contains "$(cat "$plan")" $'## Safe\nnew' 'apostrophe path patch succeeds'
  if out="$(author "$repo" '## Safe' --no-log plan --seam 1 --patch --section '## Safe')"; then fail 'no-log failed patch should reject' "$out"; fi
  assert_contains "$out" 'section content is empty' 'no-log failure diagnostic'
  assert_no_author_temps "$repo/.seams/author-apostrophe" 'no-log failure cleanup'

  original="$(make_repo author-backslash)"
  repo="$TMP_ROOT/repo\\backslash"
  mv "$original" "$repo"
  heading='## Literal \ heading'
  plan="$repo/.seams/author-backslash/0001-OPS-01-backslash-plan.md"
  author "$repo" "$heading"$'\nold' plan --seam 1 --checklist OPS-01 --slug backslash --tier 1 --title Backslash >/dev/null
  author "$repo" "$heading"$'\nnew literal \\ content' plan --seam 1 --patch --section "$heading" >/dev/null
  assert_contains "$(cat "$plan")" "$heading" 'literal backslash heading round trips'
  assert_contains "$(cat "$plan")" 'new literal \ content' 'literal backslash fragment path/content round trips'
  assert_no_author_temps "$repo/.seams/author-backslash" 'backslash path cleanup'

  repo="$(make_repo author-parent-link)"
  author "$repo" $'## Safe\nold' plan --seam 1 --checklist OPS-01 --slug safe --tier 1 --title Safe >/dev/null
  outside="$TMP_ROOT/author-parent-link-outside"
  mv "$repo/.seams/author-parent-link" "$outside"
  ln -s "$outside" "$repo/.seams/author-parent-link"
  if out="$(author "$repo" $'## Safe\nnew' plan --seam 1 --patch --section '## Safe')"; then fail 'outside artifact parent symlink should fail' "$out"; fi
  assert_contains "$out" 'artifact directory resolves outside the canonical project root' 'outside artifact parent rejection'
  assert_contains "$(cat "$outside/0001-OPS-01-safe-plan.md")" $'## Safe\nold' 'outside artifact remains unchanged'

  repo="$(make_repo author-state-link)"
  outside="$TMP_ROOT/author-state-link-outside"
  mv "$repo/.seams" "$outside"
  rm -rf "$outside/author-state-link"
  ln -s "$outside" "$repo/.seams"
  if out="$(author "$repo" $'## Safe\nnew' plan --seam 1 --checklist OPS-01 --slug safe --tier 1 --title Safe)"; then fail 'outside .seams symlink should fail' "$out"; fi
  assert_contains "$out" '.seams state directory must be a real directory' 'outside .seams rejection'
  assert_file_absent "$outside/commands.jsonl" 'unvalidated .seams receives no command log'
  assert_file_absent "$outside/author-state-link" 'unvalidated .seams receives no artifact directory'

  echo "ok: author paths are injection-safe, byte-safe, canonical, and cleaned"
}

scenario_patch_length_gate() {
  local repo plan out before i fragment
  repo="$(make_repo author-patch-length)"
  fragment='## Main'
  for i in $(seq 1 105); do fragment+=$'\n'"line $i"; done
  fragment+=$'\n\n## Tail\nold'
  author "$repo" "$fragment" plan --seam 1 --checklist OPS-01 --slug length --tier 1 --title Length >/dev/null
  plan="$repo/.seams/author-patch-length/0001-OPS-01-length-plan.md"
  before="$(shasum -a 256 "$plan" | awk '{print $1}')"
  fragment='## Tail'; for i in $(seq 1 20); do fragment+=$'\n'"extra $i"; done
  if out="$(author "$repo" "$fragment" plan --seam 1 --patch --section '## Tail')"; then fail 'unwaived over-cap patch should fail' "$out"; fi
  assert_contains "$out" 'without an existing length_waiver' 'patch hard-cap refusal'
  assert_contains "$out" 'full rewrite with --overwrite --allow-long' 'patch hard-cap fallback'
  assert_eq "$(shasum -a 256 "$plan" | awk '{print $1}')" "$before" 'hard-cap patch is atomic'

  fragment='## Main'; for i in $(seq 1 125); do fragment+=$'\n'"line $i"; done
  author "$repo" "$fragment" plan --seam 2 --checklist OPS-01 --slug waived --tier 1 --title Waived \
    --allow-long 'necessary test fixture inventory' >/dev/null
  out="$(author "$repo" $'## Main\nshorter but still intentionally over cap' plan --seam 2 --patch --section '## Main')" \
    || fail 'existing waiver should authorize patch' "$out"
  assert_contains "$(cat "$repo/.seams/author-patch-length/0002-OPS-01-waived-plan.md")" 'length_waiver: necessary test fixture inventory' 'patch preserves waiver'
  echo "ok: patch length gate refuses new over-cap bodies and honors existing waiver"
}

scenario_body_validation
scenario_malformed_byte_locale
scenario_large_body_perf
scenario_plan_lint_human_summary
scenario_plan_lint_slots
scenario_plan_lint_lockfile
scenario_section_patch
scenario_patch_path_safety
scenario_patch_length_gate

echo "All seams author scenarios passed."
