---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** 'Behavior / Schema Change': it adds a hard refusal path to every ledger-backed read and to `seams record`, the one mutating command."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-led-001-ledger-fail-closed"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "The records ledger is the only durable source of lifecycle truth, yet every consumer reaches it through `load_ledger`, whose `yq ... || true` converts a parse failure into an empty result set. A corrupt ledger therefore reads as a fresh session: `seams state` routes to `fresh_seam`, `seams progress` reports nothing shipped, and `seams record` appends a new row onto the damaged file. This seam makes that class of silent misroute impossible and gives the operator a read-only command that names the fault."
summary: "Adds `seams ledger check` and makes every ledger-backed read and `seams record` refuse to proceed on a ledger that is not compatible schema-v1 JSONL."
key_points:
  - "Validation is all-or-nothing and runs before any row is cached, reduced, or displayed."
  - "The gate is placed at public-command entry in the main shell because `die` inside a command substitution does not propagate."
  - "Parser and diagnosis command land in slot c1 and are proven against the live session ledger before any guard is wired."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - CHANGELOG.md
  - checksums.txt
risk_flags:
  - cli_behavior_change
  - ledger_format_contract
  - self_hosting_bootstrap
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Today a damaged workflow-history file makes SEAMS look like a brand-new session
instead of a broken one. The tool then routes work as if nothing had ever been
approved, committed, or shipped, and it will append new history onto the
damaged file. This seam makes SEAMS stop and say so instead, and adds a
read-only command that reports whether the history file is intact and how many
entries it holds.

Why now: LED-001 is the first item of the ledger-integrity plan, and every
later item assumes a trustworthy parse boundary exists.

What changes observably: an operator with an intact history file sees no
difference at all. An operator with a damaged one gets a refusal naming the bad
row and the reason, instead of a confidently wrong status screen.

**Tier 3.** The risky change is behavioral: reads that previously returned a
degraded-but-successful answer on unparseable input now exit non-zero and print
nothing on stdout, and `seams record` gains a new refusal that precedes its
append. The single Proposed Code Changes entry carrying it is `bin/seams.sh` →
`ledger_guard`, invoked from ten call sites. Blast radius: the exit status and
stderr of `seams state`, `progress`, `info`, `diff`, `summary`, `record`,
`record --show`, `feedback`, `matter --check`, and `seams run` when — and only
when — `.seams/<issue>/records/ledger.jsonl` fails validation. No stored data
changes; the command never writes, repairs, or rewrites the ledger. Out of
scope: repair tooling, a ledger schema v2, and any change to what a valid
ledger means for lifecycle reduction.

## Discovery Summary

`load_ledger` (`bin/seams.sh:1150`) is the single TSV choke point, and its
parse is `yq -p json -o tsv '[...]' "$lf" 2>/dev/null || true`. A malformed
ledger makes yq exit 1; the `|| true` discards that, leaving `LEDGER_TSV`
empty. `artifact_lifecycle` then reduces zero rows, `STAGE` becomes
`plan_review` or `fresh_seam`, and `seams record` proceeds to `record_append`
(`bin/seams.sh:2094`), which appends to the damaged file with `>>`. This is the
exact failure LED-001 names, and it is silent: exit status stays 0.

Six readers bypass `load_ledger` and parse `ledger.jsonl` directly with
`yq ea`: `latest_record_details` (1167), `latest_record_evidence` (1181),
`cmd_feedback` (1221), `cmd_record_show` (2117), `slot_row_snapshot` (1503),
and `slot_evidence_ref` (1537). Each ends in `|| true`, so each degrades
silently in the same way. A guard installed only inside `load_ledger` would
miss all six.

Measured yq v4 behavior on JSONL, which fixes the parser contract:

- yq **skips blank lines** entirely: a three-line file with one blank line
  yields two documents. Physical rows and documents therefore disagree, and a
  blank row is invisible to any document-level check.
- yq **accepts pretty-printed multi-document JSON**: a four-line file holding
  two indented objects also yields two documents. Document count alone cannot
  prove the file is line-delimited.
- yq **accepts non-object documents**: a scalar or array document parses fine
  and returns type `!!str` / `!!seq`. Indexing an array document with a field
  name is a hard error, so any field probe must run after a type check.
- yq **streams valid output before failing**: `yq -p json -o tsv '[(.|type)]'`
  on a file whose second row is malformed prints row 1 to stdout, then errors
  with exit 1. Streaming the validator's output straight through would leak
  exactly the valid prefix criterion 3 forbids.
- Absent keys and explicit `null` are indistinguishable: both report type
  `!!null`. This is what makes the additive writer contract checkable — an
  older row missing `evidence` and a current row carrying `"evidence":null` are
  the same to the validator, as they must be.

yq's TSV writer quotes a field containing a tab or newline but does not escape
it. A tab inside `artifact` therefore adds a column to `LEDGER_TSV`, and
`IFS=$'\t' read -r art record outcome target digest sha source slot` in
`artifact_lifecycle` (1302) silently shifts every later field by one — turning
a `committed` row's `slot` into its `source`. This is a real wrong-conclusion
path, not just noise, so field cleanliness is part of validity.

`slot_row` is the deliberate exception: it stores a canonical Planned Commits
row whose columns are literal tabs, printed by `slot_row_print`'s
`awk -F '\t'` (1546). It is never projected into `LEDGER_TSV`, so it must stay
tab-legal.

Two consumers outside criterion 4's list also read the ledger.
`cmd_matter --check` consults `slot_committed_rows` (3092–3096) to compare
recorded slot snapshots against the current table; on a corrupt ledger it
currently reports a clean lint that `seams record` then rejects.
`run_coordinator` preloads `seams state` and `seams progress` into the
coordinator kickoff as `$( run_state 2>/dev/null || true )` (4773), so a
corrupt ledger reaches the coordinator as the literal string `(unavailable)`
with no explanation.

`bin/seams.sh` is line 1 of `manifest.txt` and line 1 of `checksums.txt`. Any
edit to it leaves the shipped checksum stale, which breaks remote installs
until `./install.sh` regenerates it (AGENTS.md, "Versioning and releases").
`docs/` is not in the manifest, so doc edits carry no checksum obligation.

Test harness: `tests/run-all-scenarios.sh` globs `tests/seams-*-scenarios.sh`,
so a new suite is discovered with no registration. The read-surface goldens in
`tests/expected/read-surfaces-*.txt` are produced by
`scenario_read_surfaces_byte_identical` in `tests/seams-slot-scenarios.sh`,
which regenerates them only under `READ_SURFACES_REGEN=1`.

## Seam Boundary

- **Smallest slice now**: a ledger validator plus `seams ledger check`, then
  `ledger_guard` wired into every command that consumes
  `.seams/<issue>/records/ledger.jsonl`, then hermetic scenarios and operator
  documentation. Three declared commit slots.
- **Checklist coverage**: LED-001 in full.
- **Explicit non-scope**: any repair, rewrite, truncate, or quarantine path;
  a `--json` or `--fix` flag on `ledger check`; validation of
  `.seams/<issue>/records/routes.jsonl` and `usage.jsonl`; validation of
  ledger *semantics* such as slot ordering or outcome legality, which
  `artifact_stage` already owns; any schema version beyond 1.
- **Why this is not smaller**: the parser without the guards is dead code that
  no acceptance criterion exercises, and the guards without the parser cannot
  compile a decision. Splitting the guards from the parser across two seams
  would ship a release in which `seams ledger check` claims a validity contract
  that no other command enforces — the exact false-assurance state LED-001
  exists to remove. The slot boundary inside this seam gives the reviewable
  checkpoint instead.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3, "Behavior / Schema Change" —
  "resolution logic changes" applies directly. `artifact_stage`'s resolution of
  a durable stage gains a precondition, and `seams record`'s accept/reject
  decision gains a new failure that fires before its append.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, and that approval covers the declared c1–c3 slot list.
  After implementation: report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication. Intermediate slot
  commits c1 and c2 are local-only work products and are not pushed.
- **Risk alignment**: the dominant risk in the matrix is a validator false
  positive bricking a live session, which is a single concern with a single
  mitigation chain (minimal required-field set, parser-before-guards slot
  ordering, live-ledger proof at c1). The tier is not inflated by bundling —
  the parser, the guards, and the diagnosis command are one indivisible
  behavior.

## Design Decisions

### Where the gate is installed

**Options considered.** (a) Inside `load_ledger` only, as the single choke
point. (b) At the entry of each public command, in main-shell context.
(c) Both.

**Approach chosen.** (c): `ledger_guard "$root"` at ten named entry points as
the primary gate, plus removing the `|| true` from `load_ledger`'s parse as a
backstop that dies rather than caching a partial result.

**Rationale.** Option (a) is unsound in this codebase. `load_ledger` is reached
from inside command substitutions — `[[ -n "$(slot_committed_rows "$root" "$rel")" ]]`
in `cmd_record` (2237) and `slot_committed_rows` in `cmd_diff` (2323 region)
are both such calls. `die` inside `$( )` exits only the subshell; inside
`[[ ]]` the non-zero status is discarded entirely, so the caller would read an
empty result and take the "no slots recorded" branch. That is the same silent
misroute this seam removes. Option (b) alone leaves the six direct-`yq`
readers and any future `load_ledger` caller unguarded. (c) costs one extra
function and makes the invariant true by construction from both directions.

### What "compatible schema-v1 JSONL" means

**Options considered.** (a) Strict: every field `record_append` writes is
required. (b) Structural only: valid JSON objects, one per line. (c) Tiered:
required fields are exactly those whose absence or wrong type can change a
lifecycle conclusion; every other field is tolerated when absent or null.

**Approach chosen.** (c). Required and non-null: `schema_version` (integer,
value 1), `artifact`, `record`, `outcome`, `source` (non-empty strings), and
`digest` (string, may be empty). Nullable-or-absent: `target`, `sha`, `slot`,
`slot_row`, `details`, `evidence`, `evidence_digest`, `role`, `issue`,
`recorded_at`. Unknown keys accepted.

**Rationale.** (a) contradicts criterion 2's additive writer contract:
`evidence`, `evidence_digest`, `slot`, and `slot_row` are visibly later
additions — `record_append` attaches `slot`/`slot_row` only under
`with(select(strenv(SLOT) != ""); ...)`, so they are absent on most rows by
design. (b) fails criterion 2's rejection list, which requires catching an
unsupported schema version and an incompatible core-field type. The (c) line is
drawn on evidence: `artifact` is the row-selection key in
`artifact_record_rows` (1252); `record` and `outcome` are the reduction keys in
`artifact_lifecycle`'s case statement (1310); `source` is the structured
evidence every legal record command in `print_legal_records` (2060) emits, and
`cmd_record` validates its prefix against the legal-record table; `digest`
drives `lc_current` staleness and is contractual from the start per
**Seam Front Matter** ("Every record binds the artifact's canonical path and
its SHA-256 content digest"). By contrast `role`, `issue`, and `recorded_at`
are read only for display in `cmd_record_show` and `cmd_feedback`, both of
which already tolerate absence with `// ""`, so requiring them would reject
old ledgers for no conclusion-bearing reason.

The `slot` *value* is deliberately not pattern-checked. `cmd_record` already
rejects a malformed `--slot` at write time, and a garbage stored value fails
its `[[ "$slot" == "$SLOT_NEXT" ]]` comparison in the safe direction.

### Framing: how "one JSON object per physical row" is proven

**Options considered.** (a) Count documents with `yq ea '[.] | length'`.
(b) Fork one `yq` per line. (c) Compare the physical row count to the count of
rows yq emits in a single line-per-document projection.

**Approach chosen.** (c), plus a required trailing newline and a ban on `\r`.

**Rationale.** (a) is provably insufficient: measured above, a file with a
blank row and a file with a pretty-printed object both yield a document count
that is smaller than the physical row count, and (a) never sees the physical
count. (b) is O(rows) forks against a file `seams state` reads on every
coordinator turn, which contradicts `load_ledger`'s own stated design ("one yq
parse per invocation instead of one per artifact lookup") and
`docs/performance.md`. (c) needs two forks total and detects both defects with
one comparison, because `yq -p json -o tsv '[(. | type)]'` emits exactly one
line per document and its cell values can never contain a newline.

Requiring the final byte to be `\n` is what makes the physical count exact:
`wc -l` counts terminators, so a file whose last row lacks one would be
undercounted, and criterion 1 requires the reported count to be the physical
record count. `record_append`'s `yq -n -o json -I0 ... >> "$lf"` always emits a
terminator, so a missing one means a torn write. Rejecting `\r` follows the
same logic from the other side: the writer never emits one, and a `\r` at end
of line survives into `LEDGER_TSV`'s last column, where `source` and `slot`
comparisons would silently fail.

### Exit code and output surface of `seams ledger check`

**Options considered.** (a) Exit 1 through the existing `die` path. (b) A
distinct exit code such as 2 for "invalid ledger" versus 1 for usage errors.

**Approach chosen.** (a).

**Rationale.** Every failure in `bin/seams.sh` is `die`'s exit 1, including
`seams state --expect`'s stage assertion, which is the closest existing
scripted-assertion analogue. `seams ci-watch` is the one command with a graded
code space, and it grades *outcomes of a watched external system*, not its own
input validity. A second convention would fork the scripting contract for a
consumer that does not exist; the finding text already distinguishes the cases.

### Slot ordering: parser before guards

**Options considered.** (a) One commit. (b) Guards first, parser second.
(c) Parser and diagnosis command first, guards second, docs last.

**Approach chosen.** (c).

**Rationale.** SEAMS drives its own development through `seams record`, so from
the moment the guards land, this seam's own
`.seams/SEAMS-LEDGER-001/records/ledger.jsonl` is subject to the new validator.
A false positive after (b) or (a) would make the seam unable to record its own
slot commits, with no `ledger check` output available to diagnose why. Under
(c), slot c1 ships the validator and the read-only command with no enforcement
anywhere, and c1's verification includes running `seams ledger check` against
the live session ledger — a real, current, non-hermetic ledger — before any
guard exists to act on the verdict.

## Proposed Code Changes

### `bin/seams.sh` — ledger validator (new block, immediately after `records_ledger` at 1112)

Four new functions and one global, placed above `load_ledger` so every later
consumer can call them.

```
LEDGER_VALIDATED_FOR=""                       # memoized per project root

ledger_check_findings <ledger_path>  -> findings on stdout, one per line; empty = valid; always returns 0
ledger_record_count   <ledger_path>  -> physical row count on stdout
ledger_guard          <root>         -> no-op when valid/absent; otherwise calls ledger_fail_closed
ledger_fail_closed    <rel> <findings> -> prints the refusal block to stderr; exit 1
```

`ledger_check_findings` runs these checks in order and stops at the first
that produces findings:

1. File absent, or present and zero bytes → no findings. This is criterion 1's
   valid initial state.
2. Final byte is not `\n` → `truncated final row: the ledger does not end with a newline`.
3. File contains any `\r` (0x0D) → `carriage return at row N: the ledger writer never emits CR`.
4. **Framing and document type**, one `yq` fork:
   `yq -p json -o tsv '[(. | type)]' "$lf"`, output captured into a variable
   before its exit status is read, never streamed. Non-zero exit →
   `malformed JSON: <yq stderr, first line>`. Output row count ≠ physical row
   count → `not one JSON value per physical row: N rows, M JSON documents`.
   Any emitted type ≠ `!!map` → `row N: not a JSON object (found <type>)`.
5. **Schema and field contract**, one `yq` fork, reached only when every
   document is a map so field indexing cannot error. One TSV row per record
   carrying `schema_version`'s value, the type tag of each contract field, and
   one boolean per row that is true when any of the eight fields projected by
   `load_ledger` — `artifact`, `record`, `outcome`, `target`, `digest`, `sha`,
   `source`, `slot` — contains U+0009 or U+000A. Findings:
   - `row N: missing schema_version` / `row N: schema_version must be an integer`
   - `row N: schema_version <v> is not supported by this seams (expected 1)`
   - `row N: <field> is required and must be a non-empty string` for
     `artifact`, `record`, `outcome`, `source`
   - `row N: digest is required and must be a string`
   - `row N: <field> must be a string or null` for every nullable field
   - `row N: <field> contains a tab or newline, which corrupts the ledger row grid`

Findings are capped at the first 10, followed by `… and K more` when the cap
is hit. `slot_row` and `details` are exempt from the tab/newline rule; the
Discovery Summary records why `slot_row` must stay tab-legal.

`ledger_record_count` is the count of `\n` bytes. Rule 2 guarantees this equals
the record count on any valid ledger, so the three counts — physical rows, JSON
documents, records — are provably identical whenever the file validates.

`ledger_guard` returns immediately when `LEDGER_VALIDATED_FOR` equals `$root`,
when `records_ledger "$root"` is empty (no issue configured), or when the file
is absent or zero bytes. Otherwise it validates once, sets
`LEDGER_VALIDATED_FOR="$root"` on success, and calls `ledger_fail_closed`
otherwise. This caps the cost at two `yq` forks per CLI invocation regardless of
how many artifacts a command reduces. `ledger_invalidate` (1161) must **not**
clear `LEDGER_VALIDATED_FOR`: the only in-process mutation is `record_append`'s
own well-formed write, and re-validating after it would double the cost of every
`seams record`.

`ledger_fail_closed` writes to stderr and nothing to stdout:

```
[seams] ERROR: records ledger is not compatible schema-v1 JSONL: <rel>
  row 7: not a JSON object (found !!seq)
  row 9: schema_version 2 is not supported by this seams (expected 1)
seams never repairs the ledger. Restore it from version control or a backup:
  git -C <root> log --oneline -- <rel>
Full diagnosis: seams ledger check
```

### `bin/seams.sh` — `cmd_ledger` (new, beside `cmd_record_show` at 2112)

`cmd_ledger <subcommand>` accepts exactly `check`, plus `--agent <type>`
consistent with `cmd_record`'s parser (2175). Any other subcommand or option
dies with `usage: seams ledger check`. On a valid ledger it prints to stdout
and exits 0:

```
# Ledger check — .seams/<issue>/records/ledger.jsonl
status: valid
records: 12
```

The `status:` line becomes `valid (no ledger file — initial state)`,
`valid (empty ledger — initial state)`, or
`valid (no session configured — no ledger)` in those three cases, each with
`records: 0`. On an invalid ledger it calls `ledger_fail_closed`, so the
diagnosis format is identical everywhere and stdout stays empty.

The command never creates a directory or file. `records_ledger` only composes a
path; `mkdir -p` lives in `record_append` alone. Criterion 1's "without writes"
is scoped to `.seams/<issue>/records/`: the universal invocation log at
`.seams/commands.jsonl` still records the call, exactly as it does for every
command, and `--no-log` suppresses it.

### `bin/seams.sh` — dispatch, banner suppression, help

- Dispatch (5230–5259): add `ledger) shift; cmd_ledger "$@" ;;` after the
  `record` and `feedback` rows.
- Quiet-banner list (5227): add `ledger`, so stdout stays clean for scripts.
- `usage()` (270): add `ledger    read-only ledger integrity check` after the
  `feedback` row.
- `usage_full()` (306): add the `seams ledger check` entry after the
  `seams record --show` entry, stating that it diagnoses only and never
  repairs.

### `bin/seams.sh` — `ledger_guard` call sites

Each call is in the command's own main shell, before that command's first
ledger touch, and after every pre-existing error path so precedence is
unchanged.

| Site | Anchor | Note |
| --- | --- | --- |
| `run_state` (3709) | after the `load_toml` block that sets `issue`, before the first `artifact_stage` | covers `state` and `--expect`; `--expect`'s stage assertion is unreachable on a corrupt ledger |
| `cmd_progress` (3981) | replaces the position of `load_ledger "$root"` (3994) | guard first, then the existing `load_ledger`/`digest_preload` pair |
| `cmd_info` (4183) | after the `no artifact folder` check (4195) | before `seam_effective_source` |
| `cmd_diff` (4311) | inside the numeric-seam branch only, after the folder check | the `git show <ref>` branch is not ledger-backed and stays unguarded |
| `cmd_summary` (4537) | after the folder check (4541) | before `artifact_stage` |
| `cmd_record_show` (2112) | after `rel="$(resolve_artifact_rel ...)"`, before the `-f "$lf"` test | |
| `cmd_feedback` (1208) | after `rel="$(resolve_artifact_rel ...)"`, before the `-f "$lf"` test | |
| `cmd_record` (2164) | immediately before the spike-first carving gate (2216) | see precedence note below |
| `cmd_matter` (3112) | inside the `seam_plan` branch, at the `-f "$(records_ledger "$root")"` test (3092) | a corrupt ledger currently yields a clean lint that record-time then rejects |
| `run_coordinator` (4745) | after the `command -v pi` check, before `run_hooks session_start` (4755) | its `$( run_state 2>/dev/null \|\| true )` preload would otherwise reach the coordinator as `(unavailable)` |

**`cmd_record` precedence.** The guard sits after argument parsing, the
`--show` conflict check, the usage check, the `--target` enum check, the
session-done check, `canonical_regular_file`, the artifact-placement checks,
and `validate_record_artifact` — so criterion 5's "existing argument-error
precedence" holds by position. It sits before the spike-first gate because that
gate itself calls `artifact_stage` on the master plan and would read the ledger
first. It is far ahead of `--details -`'s `details="$(cat)"` (2470), so stdin is
never consumed, and ahead of `record_append` (2506), so no byte is written.

### `bin/seams.sh` — `load_ledger` backstop (1150)

Change the parse from `... 2>/dev/null || true` to capture-then-check: on a
non-zero yq status, `die` with the fail-closed message rather than assigning
partial output to `LEDGER_TSV`. Capturing before checking is load-bearing —
Discovery measured yq emitting valid rows to stdout before erroring, so
streaming into the cache would violate criterion 3's "no valid prefix may be
cached". This backstop is unreachable in normal operation because the ten entry
points validate first; it exists so a future `load_ledger` caller added without
a guard fails loudly instead of silently.

### `tests/seams-ledger-scenarios.sh` (new)

Auto-discovered by `tests/run-all-scenarios.sh`'s
`tests/seams-*-scenarios.sh` glob. Uses the same hermetic pattern as
`tests/seams-record-scenarios.sh`: `set -euo pipefail`, one `mktemp -d` root
with an EXIT trap, `SEAMS_PR_VERIFY=off`, and per-scenario git repos.

### `docs/running-a-session.md`

Extend the "Restart-Safe, Evidence-Backed Records" section (lines 74–86) with a
short subsection covering: what a valid schema-v1 ledger is, the `seams ledger
check` output and exit codes, the explicit statement that SEAMS diagnoses and
never repairs, that a missing or empty ledger is valid initial state, and the
recovery boundary — restore from version control or a backup, since an
append-only digest-bound ledger cannot be reconstructed from prose.

### `CHANGELOG.md`

One `### Added` entry under `[Unreleased]` for `seams ledger check` and the
fail-closed reads.

### `checksums.txt`

Regenerated by `./install.sh`. `bin/seams.sh` is line 1 of both `manifest.txt`
and `checksums.txt`; leaving the checksum stale breaks remote installs per
AGENTS.md. `manifest.txt` itself is unchanged because this seam ships no new
distributed file — `tests/` and `docs/` are not in the manifest.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Validator, `seams ledger check`, dispatch/help, and direct parser-contract scenarios. No guard wiring. | `bin/seams.sh` (`ledger_check_findings`, `ledger_record_count`, `ledger_guard`, `ledger_fail_closed`, `cmd_ledger`, dispatch, `usage`, `usage_full`); `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh && bin/seams.sh ledger check` |
| c2 | Wire `ledger_guard` into the ten call sites, harden `load_ledger`, add the fail-closed surface scenarios. | `bin/seams.sh` (`run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record_show`, `cmd_feedback`, `cmd_record`, `cmd_matter`, `run_coordinator`, `load_ledger`); `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh && bash tests/seams-record-scenarios.sh && bash tests/seams-slot-scenarios.sh` |
| c3 | Operator documentation, changelog, and regenerated install checksums. | `docs/running-a-session.md`; `CHANGELOG.md`; `checksums.txt` | `bash tests/run-all-scenarios.sh` |

`bin/seams.sh ledger check` in c1's cell runs against this checkout's own live
session ledger, which is the parser-before-guards proof from the Design
Decisions. It exits 0 on a healthy ledger and is therefore a valid slot check.

`checksums.txt` is deliberately stale at c1 and c2 and correct at c3. Per
**Approval Tiers**, intermediate slot commits are local-only work products and
nothing is pushed before the Tier 3 report gate, so no stale checksum is ever
published.

## Production Deploy Safety

Independent to main per **Branching Strategy**'s default: `depends_on` is empty
and no ordering dependency exists on another seam. The seam PR targets `main`
and is listed in the base PR's nested stack list. There is no migration, no
stored-data change, and no deploy step — SEAMS ships as a shell script whose
distribution is gated by `checksums.txt`, which c3 regenerates. Rollback is
`git revert` of the seam commit; no state survives a revert because the seam
writes nothing.

## Test Plan

New scenarios in `tests/seams-ledger-scenarios.sh`:

- `scenario_check_missing_and_empty` — a repo with no `records/` directory and
  a repo with a zero-byte `ledger.jsonl` each exit 0, print `records: 0`, and
  leave the filesystem unchanged (`records/` still absent in the first case).
- `scenario_check_counts_physical_rows` — a ledger driven by real `seams
  record` calls reports `records: N` equal to `wc -l < ledger.jsonl`.
- `scenario_parser_accepts_additive_contract` — hand-written rows all exit 0: a
  minimal row carrying only `schema_version`, `artifact`, `record`, `outcome`,
  `source`, `digest`; a row with every nullable field absent; the same row with
  those fields explicitly `null`; a row carrying `slot` and a tab-bearing
  `slot_row`; a row carrying `details` with an embedded newline; a row with an
  unknown extra key.
- `scenario_parser_rejects` — one case per rejection, each exiting 1 with a
  finding naming the row and reason: blank physical row; final row without a
  trailing newline; CRLF line ending; scalar document; array document;
  pretty-printed multi-line object; `schema_version: 2`; `schema_version: "1"`;
  `artifact: 42`; `outcome: null`; absent `source`; malformed JSON on the first
  row; malformed JSON on the last row; tab inside `artifact`; newline inside
  `source`.
- `scenario_no_valid_prefix_leaks` — three valid rows followed by a malformed
  row: `seams ledger check`, `seams state`, and `seams progress` each produce
  **empty stdout**, exit 1, and never print any record field, artifact path, or
  count.
- `scenario_read_surfaces_fail_closed` — against one corrupt ledger, each of
  `state`, `state --expect implementation_resume`, `progress`, `info 0001`,
  `diff 0001`, `summary 0001`, `record --show <plan>`, `feedback <plan>`, and
  `matter --check <plan>` exits 1 with the fail-closed message on stderr and
  empty stdout. Corruption is never rendered as a lifecycle stage or a review
  round.
- `scenario_record_precedence_and_no_mutation` — with a corrupt ledger present:
  `seams record --outcome approved` (no artifact) still fails with the usage
  error, and `seams record <plan> --outcome approved --target bogus` still fails
  with the `--target` error, proving argument precedence survives. A
  well-formed record command then fails with the ledger message, and the
  ledger's SHA-256 and byte length are identical before and after. The same
  command with `--details -` and no stdin redirection fails with the ledger
  message rather than the details-required error, proving the gate fires before
  `details="$(cat)"`.
- `scenario_valid_ledger_check_across_lifecycle` — `seams ledger check` exits 0
  at every checkpoint of a normal seam: after plan approval, after `started`,
  after `verified`, after `committed`, and after `complete`.

Unchanged and must pass as-is: `tests/seams-record-scenarios.sh` and
`tests/seams-slot-scenarios.sh`, including
`scenario_read_surfaces_byte_identical` against the existing
`tests/expected/read-surfaces-*.txt` goldens. `READ_SURFACES_REGEN` must not be
set at any point in this seam; the goldens are evidence that the valid path is
byte-identical, and regenerating them would destroy that evidence.

Verification commands:

```bash
bash tests/seams-ledger-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh          # extended pass
```

Slow-path verification is recommended and required here: `ledger_guard` is
wired into `run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`,
`cmd_record`, `cmd_record_show`, `cmd_feedback`, `cmd_matter`, and
`run_coordinator`, which are exercised by every suite in `tests/`. Only the
full `tests/run-all-scenarios.sh` sweep can show that the valid path is
untouched across all ten sites, so it is c3's slot verification and the
verifier's extended pass.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The validator rejects a legitimately-written historical ledger | Every read and every record refuses; the operator has no repair path because the command diagnoses only, and the session cannot be resumed | Agent must confirm with user | Addressed: required fields limited to the six that can change a lifecycle conclusion, absent and null treated identically for all others, unknown keys accepted, and c1 proves the parser against this checkout's live ledger before any guard exists |
| `die` fires inside a command substitution and the caller reads an empty result | The corrupt ledger routes as "no records" — the exact bug LED-001 removes | Agent must check instructions | Addressed: guards are at main-shell command entry; `[[ -n "$(slot_committed_rows ...)" ]]` in `cmd_record` is named in Design Decisions as the concrete instance |
| yq streams valid rows to stdout before erroring on a later row | A valid prefix is cached, reduced, or displayed, breaking criterion 3 | Agent must check instructions | Addressed: every yq result is captured into a variable and its exit status read before any use, in both the validator and `load_ledger` |
| A tab or newline inside a TSV-projected field shifts `LEDGER_TSV` columns | `artifact_lifecycle` reads a `committed` row's `slot` as its `source` and derives a wrong stage | Agent may decide | Addressed: the eight projected fields are rejected when they contain U+0009 or U+000A; `slot_row` and `details` are exempt with the reason recorded |
| The guard changes output bytes on the valid path | The read-surface goldens fail, or worse, are regenerated and the regression is hidden | Agent must check instructions | Addressed: the guard prints nothing on success, and `scenario_read_surfaces_byte_identical` runs unchanged with `READ_SURFACES_REGEN` unset |
| Two extra yq forks per invocation slow `seams state`, which the coordinator calls every turn | Session latency regression across every command | Agent may decide | Addressed: `LEDGER_VALIDATED_FOR` memoizes per root, capping cost at two forks per CLI invocation; `ledger_invalidate` deliberately does not clear it |
| `checksums.txt` is left stale after editing `bin/seams.sh` | Remote curl installs fail verification | Agent must check instructions | Addressed: c3 runs `./install.sh` and commits the regenerated file; AGENTS.md is the cited constraint |
| Guarding `run_coordinator` blocks the operator from starting a session on a broken checkout | The operator cannot reach the shell SEAMS launches to restore the file | Agent may decide | Addressed: `seams setup`, `git`, and `seams ledger check` remain available and are the recovery path; launching a coordinator that will misroute is the worse outcome |

## Dependencies

None beyond the Tier 3 plan gate.
