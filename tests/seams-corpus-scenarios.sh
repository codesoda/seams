#!/usr/bin/env bash
# Regression coverage for tools/plan-corpus-stats.py (the #34/#35 measurement
# instrument) and the tools/implementer-context-stats.py arg contract.
#
# Fixtures under tests/fixtures/corpus/ are fully synthetic: fake issue/seam
# ids and relative paths only, zero private absolute paths. Nothing here reads
# the analyst-local measurement roots; those appear only as a one-time recipe
# in docs/performance.md.
set -euo pipefail
export SEAMS_NO_DAEMON=1
export SEAMS_SKIP_PI_EXTENSION=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
CORPUS_TOOL="$ROOT/tools/plan-corpus-stats.py"
CTX_TOOL="$ROOT/tools/implementer-context-stats.py"
C="$ROOT/tests/fixtures/corpus"
command -v python3 >/dev/null 2>&1 || { echo "python3 required" >&2; exit 1; }

fail() { printf 'Assertion failed: %s\n' "$1" >&2; [[ -n "${2:-}" ]] && printf -- '--- context ---\n%s\n---------------\n' "$2" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -Fq -e "$2" <<<"$1" || fail "$3: missing '$2'" "$1"; }
assert_not_contains() { grep -Fq -e "$2" <<<"$1" && fail "$3: unexpected '$2'" "$1"; return 0; }

corpus() { python3 "$CORPUS_TOOL" "$@" 2>&1; }

# Two synthetic roots union into one corpus; plans and reports are counted
# separately.
test_multi_root_and_report_scan() {
  local out
  out="$(corpus "$C/rootA" "$C/rootB")" || fail "multi-root run failed" "$out"
  assert_contains "$out" 'Artifacts: 5 unique (4 plans, 1 reports)' "multi-root union count"
  assert_contains "$out" 'REPORTS per-tier' "report artifacts scanned separately from plans"
  assert_contains "$out" 'PLANS per-tier' "plan tier section present"
  echo "ok: multi-root union aggregates plans and reports separately"
}

# An identical copy of the same logical artifact collapses to one record.
# The deduped count (post-collapse) must be reported everywhere: the manifest's
# "deduped N of RAW" and "N unique" must equal the headline "Artifacts: N unique"
# and satisfy RAW = unique + collapsed + excluded. Passing the pre-dedup set to
# report_manifest regresses this into a self-contradictory "4 raw, 4 unique;
# 1 collapsed" line, so we assert the corrected, mutually consistent counts.
test_dedup_collapse() {
  local out
  out="$(corpus "$C/rootA" "$C/superseded")" || fail "dedup run failed" "$out"
  assert_contains "$out" 'Artifacts: 3 unique' "headline unique count after collapse"
  assert_contains "$out" 'deduped 3 of 4 artifacts' "manifest deduped/raw line reflects collapse"
  assert_contains "$out" '4 raw, 3 unique' "manifest raw/unique counts reflect collapse"
  assert_contains "$out" '1 identical artifact copies collapsed' "identical-copy collapse count"
  # The pre-fix bug printed the pre-dedup count as unique; guard against its return.
  assert_not_contains "$out" '4 unique' "manifest must not overstate unique with collapsed dupes"
  assert_not_contains "$out" 'deduped 4 of 4' "manifest must not report pre-dedup count as deduped"
  assert_contains "$out" 'collapsed duplicates (dropped -> canonical)' "collapse manifest present"
  echo "ok: identical superseded artifact copy collapses to one record"
}

# Collapse AND exclude together must satisfy RAW = unique + collapsed + excluded
# with all three quantities non-zero. rootA(3) + superseded(1 dup) + divergent(1)
# = 5 raw; --exclude drops divergent; the superseded copy hash-collapses; 3 unique.
test_dedup_and_exclude_invariant() {
  local out
  out="$(corpus "$C/rootA" "$C/superseded" "$C/divergent" --exclude '*divergent*')" \
    || fail "dedup+exclude run failed" "$out"
  assert_contains "$out" 'Artifacts: 3 unique' "headline unique after collapse+exclude"
  assert_contains "$out" 'deduped 3 of 5 artifacts' "manifest deduped/raw with collapse+exclude"
  assert_contains "$out" '5 raw, 3 unique' "manifest raw/unique with collapse+exclude"
  assert_contains "$out" '1 identical artifact copies collapsed' "collapse counted alongside exclude"
  assert_contains "$out" '1 excluded by pattern' "exclude counted alongside collapse"
  echo "ok: dedup + exclude together keep raw = unique + collapsed + excluded"
}

# A near-identical divergent copy does NOT hash-collapse and is only dropped by
# an explicit --exclude pattern.
test_exclude_divergent() {
  local before after
  before="$(corpus "$C/rootA" "$C/divergent")" || fail "no-exclude run failed" "$before"
  assert_contains "$before" '0 identical artifact copies collapsed' "near-identical does not collapse"
  after="$(corpus "$C/rootA" "$C/divergent" --exclude '*divergent*')" || fail "exclude run failed" "$after"
  assert_contains "$after" 'deduped 3 of 4 artifacts' "exclude reduces unique count"
  assert_contains "$after" '1 excluded by pattern' "exclude pattern count"
  assert_contains "$after" 'excluded by --exclude pattern' "exclude manifest present"
  echo "ok: --exclude drops a near-identical divergent duplicate that will not hash-collapse"
}

# Equal bodies do not deduplicate unless kind, issue, and seam identity also
# match. This prevents legitimate short/stub artifacts from disappearing.
test_dedup_identity_safety() {
  local out
  out="$(corpus "$C/rootA" "$C/collision")" || fail "identity collision run failed" "$out"
  assert_contains "$out" 'Artifacts: 5 unique (3 plans, 2 reports)' "cross-issue/cross-kind bodies remain distinct"
  assert_contains "$out" '0 identical artifact copies collapsed' "body hash alone never deduplicates"
  echo "ok: dedup requires matching artifact identity as well as body"
}

# --since/--until filter on created_at. An undated artifact cannot be placed in
# a bounded cohort and is excluded for either boundary direction.
test_date_windowing() {
  local out
  out="$(corpus "$C/rootA" "$C/rootB" "$C/undated" --since 2026-08-01 --until 2026-08-06)" || fail "window run failed" "$out"
  assert_contains "$out" 'Artifacts: 3 unique (2 plans, 1 reports)' "date window trims out-of-window and undated artifacts"
  assert_not_contains "$out" 'undated-plan.md' "bounded scan excludes undated artifact"
  assert_contains "$out" 'since=2026-08-01 until=2026-08-06' "window echoed"
  out="$(corpus "$C/undated" --until 2026-08-06)" || fail "until-only undated run failed" "$out"
  assert_contains "$out" 'Artifacts: 0 unique' "until-only scan also excludes undated artifact"
  echo "ok: date windowing includes only dated in-window artifacts"
}

# Over-2x-cap artifacts split by whether a length_waiver front-matter key exists.
test_waiver_audit() {
  local out
  out="$(corpus "$C/rootA" "$C/rootB")" || fail "waiver run failed" "$out"
  assert_contains "$out" '2/4 plans over 2x cap: 1 waived (length_waiver present), 1 silent over-cap' "plan waiver split"
  assert_contains "$out" '0/1 reports over 2x cap: 0 waived (length_waiver present), 0 silent over-cap' "report waiver split"
  assert_contains "$out" 'SILENT T1' "silent over-cap named"
  assert_contains "$out" '0002-CH-002-beta-plan.md' "silent artifact is the unwaived one"
  assert_not_contains "$out" 'SILENT.*gamma' "waived artifact is not flagged silent"
  echo "ok: hard-cap audit separates waived from silent over-cap artifacts"
}

# --json emits one deduped record per artifact with the documented shape.
test_json_shape() {
  local out
  out="$(corpus "$C/rootA" "$C/rootB" --json)" || fail "json run failed" "$out"
  python3 - "$out" <<'PY' || fail "json record shape/content" "$out"
import json, sys
recs = json.loads(sys.argv[1])
assert isinstance(recs, list) and len(recs) == 5, f"expected 5 records, got {len(recs)}"
required = {"path", "kind", "issue", "seam_id", "tier", "created_at", "nlines", "fenced",
           "fence_share", "section_shares", "waiver", "over_cap"}
for r in recs:
    assert required <= set(r), f"missing keys: {required - set(r)}"
    assert r["kind"] in ("plan", "report")
    assert isinstance(r["section_shares"], dict)
by = {r["path"].split("/")[-1]: r for r in recs}
gamma = next(r for k, r in by.items() if "gamma" in k)
assert gamma["waiver"] is True and gamma["over_cap"] is True, "gamma should be waived+over_cap"
alpha = next(r for k, r in by.items() if "alpha-plan" in k)
assert alpha["waiver"] is False, "alpha should not be waived"
print("json ok")
PY
  echo "ok: --json emits one deduped record per artifact with stable shape"
}

# Single positional root stays back-compatible with the pre-change interface.
test_single_root_back_compat() {
  local out
  out="$(corpus "$C/rootA")" || fail "single-root run failed" "$out"
  assert_contains "$out" 'Artifacts: 3 unique (2 plans, 1 reports)' "single-root still works"
  echo "ok: single positional root remains supported"
}

# implementer-context-stats.py: no baked-in absolute paths — session dirs come
# from argv. --help works; a missing positional is a usage error; an empty dir
# yields empty groups without crashing.
test_ctx_arg_contract() {
  local out rc tmp
  out="$(python3 "$CTX_TOOL" --help 2>&1)" || fail "ctx --help failed" "$out"
  assert_contains "$out" 'session_dirs' "ctx help documents session_dirs positional"
  ! grep -q 'chrisraethke' "$CTX_TOOL" || fail "ctx tool still hardcodes a private absolute path"
  ! grep -q 'SESS_DIRS' "$CTX_TOOL" || fail "ctx tool still defines a baked-in session dir default"
  rc=0; python3 "$CTX_TOOL" >/dev/null 2>&1 || rc=$?
  assert_eq "$rc" 2 "ctx with no positional args exits 2 (argparse usage error)"
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/seams-ctx.XXXXXX")"; trap 'rm -rf "$tmp"' RETURN
  out="$(python3 "$CTX_TOOL" "$tmp" 2>&1)" || fail "ctx on empty dir crashed" "$out"
  assert_contains "$out" 'SEAM-IMPLEMENTER (0 sessions)' "ctx handles an empty session dir"
  echo "ok: implementer-context-stats takes session dirs from argv with no baked-in paths"
}

test_multi_root_and_report_scan
test_dedup_collapse
test_dedup_and_exclude_invariant
test_exclude_divergent
test_dedup_identity_safety
test_date_windowing
test_waiver_audit
test_json_shape
test_single_root_back_compat
test_ctx_arg_contract

echo "seams-corpus-scenarios: OK"
