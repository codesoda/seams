---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 because eight public commands change observable behavior — they refuse instead of reporting lifecycle conclusions — which is a behavior change per **Approval Tiers**."
commit_slots: 2
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-led-001-fail-closed-ledger"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main."
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "The records ledger is the only source of lifecycle truth, but every reader currently swallows parse failure: load_ledger ends its yq call with '2>/dev/null || true', and cmd_record_show and cmd_feedback fall back to an empty record set. A truncated or hand-edited ledger therefore produces a confident wrong answer instead of a refusal. This seam adds a read-only parser contract, a diagnosis command, and a fail-closed guard on every ledger-backed public read."
summary: "Adds `seams ledger check` and makes every ledger-backed command refuse to derive, display, or append lifecycle state when the ledger is not compatible schema-v1 JSONL."
key_points:
  - "One parser, `ledger_check_file`, defines the accepted schema-v1 row contract; one guard, `ledger_require_valid`, is called in the main shell at the head of each ledger-backed route."
  - "Parsing is all-or-nothing: LEDGER_TSV is assigned only after the whole file validates, so no valid prefix can be cached, reduced, displayed, or counted."
  - "Missing and zero-byte ledgers stay valid initial state; the command diagnoses and never repairs."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - checksums.txt
risk_flags:
  - behavior_change
  - cross_command_blast_radius
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

SEAMS keeps every workflow decision in one append-only ledger file, and today
that file is read with the parse errors silenced. A ledger truncated by a
crashed write, or corrupted by a hand edit, currently yields a confident
lifecycle answer computed from whatever prefix happened to parse. This seam
makes the tool refuse: a ledger that is not readable as schema-v1 JSONL stops
every command that would derive state, show an audit, or append a record, and a
new read-only `seams ledger check` tells the operator which row is broken.

Why now: LED-001 is the integrity floor the rest of the ledger work stands on,
and nothing else in the plan is safe to build while a partial read can pass for
a complete one.

What changes observably: nothing at all on a healthy or brand-new session, and
a single-line refusal plus a diagnosis command on a corrupted one.

**Tier 3 detail.** The risky change is behavioral, not schematic: eight public
commands (`state` including `--expect`, `progress`, `info`, `diff`, `summary`,
`record`, `record --show`, `feedback`) gain a hard refusal path that did not
exist before. The Proposed Code Changes entry carrying it is
`bin/seams.sh` / `ledger_require_valid`, called at the head of each of those
routes. Blast radius: on a valid ledger no output byte and no exit code
changes, and no stored data changes anywhere — the seam writes nothing, ever.
Out of scope: repairing or rewriting a ledger, and the sibling
`records/routes.jsonl` and `records/usage.jsonl` files.

## Discovery Summary

**The silent-prefix hazard is real and reachable from three separate readers.**
`load_ledger` (bin/seams.sh:1150) ends its projection with
`"$lf" 2>/dev/null || true` (bin/seams.sh:1158). `cmd_record_show`
(bin/seams.sh:2120) and `cmd_feedback` (bin/seams.sh:1226) each end their own
`yq ea` call with `2>/dev/null || printf '[]'`. The two audit surfaces do not
call `load_ledger` at all, so a guard placed only inside `load_ledger` would
leave `seams record --show` and `seams feedback` reporting `records: 0` and
`No review rounds recorded.` over a corrupt file.

**Verified yq behaviors that shape the design** (yq v4.53.2, the binary this
checkout runs):

1. The streaming form `yq -p json -o tsv` — exactly what `load_ledger` uses —
   writes the TSV rows for every document before the malformed one to stdout,
   then exits 1. Command substitution keeps that prefix; `|| true` discards the
   exit status. This is the mechanism by which a valid prefix is cached today.
2. The slurping form `yq ea -p json` writes nothing at all when any document is
   malformed. It is the only safe whole-file gate.
3. yq silently skips blank lines in JSONL: a file of two records with an empty
   line between them parses as exactly two documents. A blank physical row is
   invisible to any yq-only check.
4. yq accepts non-object documents. A row of `"nope"` parses cleanly and only a
   `tag` test rejects it.
5. yq has no `if`/`then`/`else`; the expression `if .a == 1 then "yes" else "no" end`
   fails at the lexer. Row classification cannot live inside the yq expression.
6. `-o tsv` emits one line per *document*. An array-of-arrays collapses onto a
   single tab-joined line, so the existing per-document projection expression
   cannot be folded into a slurping pass without changing `LEDGER_TSV` bytes.
7. `.foo | tag` returns `!!null` for an absent key; `has("foo")` is the only way
   to separate absent from explicitly null.

**Every record is one physical row by construction.** `record_append`
(bin/seams.sh:2094) emits through `yq -n -o json -I0`, and JSON string encoding
escapes embedded newlines — a `--details` body of two lines produces
`"details":"line one\nline two"` on a single row. A physical row that does not
both start with `{` and end with `}` is therefore not a record this writer
produced, and that test needs no fork.

**The writer contract is additive.** `record_append` always emits
`schema_version`, `issue`, `artifact`, `digest`, `record`, `role`, `outcome`,
`source`, `recorded_at`; emits `target`, `sha`, `details`, `evidence`,
`evidence_digest` as JSON `null` when empty; and adds `slot` and `slot_row`
only under `with(select(strenv(SLOT) != ""))`. The ledger and
`schema_version: 1` shipped together in 0.4.0 (CHANGELOG `[0.4.0]`, "the records
ledger consolidation"), and `record_append` is the only writer in the tree, so
no released build ever wrote a row without `schema_version`.

**`set -e` does not make a nested guard reliable.** `die` exits, so a failure
inside an ordinary function call terminates the process. Inside a command
substitution used as a *condition* — for example
`[[ -n "$(slot_committed_rows "$root" "$rel")" ]]` in `artifact_stage` — the
non-zero status is masked and the caller continues with an empty result. Each
such site is currently preceded by a main-shell ledger read, so today the order
happens to be safe; relying on that ordering for a correctness guarantee is not.

**Existing hooks the seam reuses.** `SEAMS_SOURCE_ONLY=1` (bin/seams.sh:5191)
returns before argument parsing and dispatch, and `tests/seams-slot-scenarios.sh:154`
already uses it to unit-test `plan_slot_table` directly. `tests/run-all-scenarios.sh`
globs `tests/seams-*-scenarios.sh`, so a new suite file needs no wiring.
`tests/expected/read-surfaces-*.txt` are byte goldens regenerated only under
`READ_SURFACES_REGEN=1` (tests/seams-slot-scenarios.sh:1086).

**`checksums.txt` is currently in sync** with `bin/seams.sh`
(`ec466b94…1db51` in both), and `bin/gen-manifest.sh` ships `bin/seams.sh` but
neither `tests/` nor `docs/`. So this seam changes exactly one checksum row and
zero manifest rows.

## Seam Boundary

- **Smallest slice now**: the two commits declared in Planned Commits — the
  read-only parser plus `seams ledger check`, then the fail-closed guard on the
  ledger-backed routes with its tests and operator documentation.
- **Checklist coverage**: LED-001 in full.
- **Explicit non-scope**: repairing, truncating, or rewriting a ledger; any
  validation of `records/routes.jsonl` or `records/usage.jsonl`; validating the
  *semantic* legality of a record sequence, which `artifact_stage` already owns;
  surfacing `seams ledger check` in `template/shared/context-commands.md`, which
  would fan out into `build/**` and `manifest.txt` per AGENTS.md and belongs in
  its own docs seam.
- **Why this is not smaller**: the guard is meaningless without the parser and
  the parser is unreachable without a command, so the two commits ship in one
  PR under one review of the cumulative diff. Splitting the eight routes across
  commits would leave an intermediate tree where some public reads fail closed
  and others do not — a state no reviewer should have to reason about.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers**, "Tier 3 — Behavior / Schema Change".
  Eight public commands acquire a new refusal path, and `seams record` acquires
  a new rejection that precedes its stdin read. That is a change in what the
  tool does, not a mechanical move.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, and that approval covers the declared two-slot list.
  After implementation, report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication. The `c1` commit is
  local-only work sanctioned by the approved slot list.
- **Risk alignment**: every entry in the risk matrix is a facet of one concern —
  how strict "compatible schema-v1 JSONL" is, and what a false rejection would
  cost. Nothing independent is bundled in, so the tier is not inflated by
  packaging.

## Design Decisions

### D1. Where the refusal lives

**Options considered.** (a) One `die` inside `load_ledger` and nothing else.
(b) An explicit guard call in the main shell at the head of each ledger-backed
route, plus a `die` inside `load_ledger` as a backstop. (c) A check at every
individual ledger-reading call site.

**Approach chosen.** (b).

**Rationale.** (a) cannot work: `cmd_record_show` and `cmd_feedback` never call
`load_ledger`, so the two evidence-audit surfaces would keep reporting an empty
ledger over a corrupt file. (a) is also positionally fragile — inside a command
substitution used as a condition the `die` status is masked and the caller
proceeds with empty data, and inside `run_state` a guard that fires below
`latest_incomplete_seam_id` would fire after the stage has already been chosen.
(c) multiplies the same rule across roughly a dozen sites and guarantees drift;
the repository's own precedent is the opposite, with `slot_lint_findings`
declaring "Both record-time validation and matter --check consume this function
so the rules cannot drift" (bin/seams.sh:1682). (b) puts the failure before any
output, before the `--expect` comparison, and before any subshell, while keeping
one rule in one function.

### D2. How a ledger is validated

**Options considered.** (a) Check the exit status of the existing streaming
projection in `load_ledger`. (b) Fork `yq` once per physical row. (c) An `awk`
pre-pass over physical rows plus one slurping `yq ea` pass that emits per-row
facts, with classification in shell.

**Approach chosen.** (c).

**Rationale.** (a) is free but blind: per Discovery findings 3 and 4 it cannot
see a blank row or a non-object row, and it cannot see a wrong field type or an
unsupported `schema_version` at all. (b) sees everything but costs one process
per record on a file that `seams state` reads on every coordinator turn, against
a codebase that deliberately batches to "One yq parse per invocation instead of
one per artifact lookup" (bin/seams.sh:1145). (c) keeps the added cost at one
`yq` process per invocation, memoized. Classification must live in shell
regardless, because yq has no conditional operator (Discovery finding 5).

### D3. Publishing rows only after the whole file validates

**Options considered.** (a) Validate and project in one pass. (b) Validate
first, then run the existing projection unchanged.

**Approach chosen.** (b). `load_ledger` calls `ledger_require_valid "$root"`
before the assignment to `LEDGER_TSV`; the projection expression at
bin/seams.sh:1156-1158 is not touched except to drop `|| true`.

**Rationale.** (a) is impossible without changing `LEDGER_TSV` bytes: `-o tsv`
collapses an array-of-arrays onto one tab-joined line (Discovery finding 6), so
a slurping projection would not be row-per-record. (b) also gives acceptance
criterion 3 for free — the assignment is never reached on an invalid ledger, so
there is no prefix to cache, reduce, display, or count.

### D4. What schema v1 accepts

**Options considered.** (a) Accept any JSON object and check nothing else.
(b) Require the full current writer key set on every row. (c) A three-way
contract: core-required, optional-nullable, and optional slot fields, with
unknown keys accepted.

**Approach chosen.** (c). Required, and each a JSON string: `artifact`,
`digest`, `record`, `outcome`, `source`, `recorded_at`. Required, and the JSON
integer `1`: `schema_version`. Optional — may be absent, may be JSON `null`,
must be a string otherwise: `issue`, `role`, `target`, `sha`, `details`,
`evidence`, `evidence_digest`, `slot`, `slot_row`. Unknown keys are accepted and
ignored.

**Rationale.** (a) fails acceptance criterion 2, which requires rejecting an
incompatible core-field type. (b) breaks the additive writer contract: the
`with(select(...))` guard in `record_append` means most rows legitimately carry
no `slot`, and a build that predates `evidence_digest` wrote rows without that
key. (c) draws the required line exactly at the fields `artifact_lifecycle`
reduces or `cmd_record_show` audits without a usable default, and accepting
unknown keys keeps a ledger written by a *newer* build readable by an older one,
which is the direction the additive contract exists to protect.

`schema_version` is required rather than defaulted because it is the only
version signal in the format; `record_append` is the sole writer, and the ledger
shipped with `schema_version: 1` in 0.4.0, so a row without it was not produced
by any released SEAMS.

### D5. One finding, not a finding list

**Options considered.** (a) Report every bad row. (b) Report the first bad row
and stop.

**Approach chosen.** (b).

**Rationale.** Parsing is all-or-nothing, so the first defect is already
decisive for every caller. More importantly, enumeration is not achievable
past a JSON syntax error: `yq ea` yields nothing at all once any document is
malformed (Discovery finding 2), so a "list" would be truthful for type errors
and silently truncated for syntax errors. This departs from `slot_lint_findings`,
which does enumerate — that function checks independently repairable table rows,
whereas here one bad byte invalidates the file.

### D6. Attributing a line number to malformed JSON

**Options considered.** (a) Report malformed JSON with no line number.
(b) Parse each row separately to find the offender. (c) Re-run the streaming
projection on the failure path only and count the rows it emitted before dying.

**Approach chosen.** (c). Emitted-row count `k` means the failure is at physical
row `k + 1`.

**Rationale.** (a) makes the operator bisect by hand, which is the whole job the
command exists to do. (b) costs one fork per row, on a path where the file is
already known to be broken but which is also the path an operator runs
repeatedly while recovering. (c) turns the hazard from Discovery finding 1 into
the diagnostic: the truncated prefix that must never reach `LEDGER_TSV` is
exactly the counter needed here. The count is exact because blank rows and
multi-row records are already rejected by the `awk` pre-pass, so physical rows
and documents correspond one-to-one by the time this runs.

### D7. Where the gate sits inside `seams record`

**Options considered.** (a) At the top of `cmd_record`. (b) Immediately after
`rel` is resolved (bin/seams.sh:2213) and before the spike-first block and
`artifact_stage` (bin/seams.sh:2235).

**Approach chosen.** (b).

**Rationale.** Acceptance criterion 5 requires existing argument-error
precedence to be preserved, so the gate must sit below option parsing,
`--target` validation, placement checks, and `validate_record_artifact`. It must
sit above the spike-first block, because that block calls `artifact_stage` on
the master plan and would otherwise be the first ledger read. Position (b) also
satisfies "without consuming input or changing repository state": the
`--details -` stdin read is at bin/seams.sh:2470, evidence adoption and
`mkdir -p` are further down still, and the comment at bin/seams.sh:2461-2467
already documents the validate-first, stream-second ordering this preserves.

### D8. `seams diff <ref>` stays unguarded

**Options considered.** (a) Guard `cmd_diff` unconditionally. (b) Guard only
the numeric-seam branch.

**Approach chosen.** (b) — the guard goes after the artifact-folder check at
bin/seams.sh:4317 and before `artifact_commit_sha` at bin/seams.sh:4322.

**Rationale.** The `else` branch is `git -C "$root" show "$ref"` and reads no
ledger, so guarding it would refuse a command that presents no lifecycle
conclusion. It would also remove the operator's most useful recovery tool at the
worst moment: inspecting the commit that corrupted the ledger.

### D9. A new scenario suite

**Options considered.** (a) Extend `tests/seams-record-scenarios.sh`.
(b) Add `tests/seams-ledger-scenarios.sh`.

**Approach chosen.** (b).

**Rationale.** The record suite is already 1305 lines and covers legality of
lifecycle transitions, whereas this coverage is a file-format contract plus a
cross-command refusal matrix. `tests/run-all-scenarios.sh` discovers
`tests/seams-*-scenarios.sh` by glob, so the new file costs no wiring, and every
existing suite is self-contained with its own helpers rather than sourcing a
shared library.

### D10. `checksums.txt`

**Options considered.** (a) Leave it stale and let the next `./install.sh`
regenerate it. (b) Update the `bin/seams.sh` row in the same commit.

**Approach chosen.** (b), in `c2`.

**Rationale.** AGENTS.md requires the shipped artifact to stay in sync, and a
stale checksum breaks remote install verification (install.sh:164-177). Only the
`bin/seams.sh` row changes, because `bin/gen-manifest.sh` ships neither `tests/`
nor `docs/`, so `manifest.txt` is untouched and no `build/` re-render is needed —
no `template/` file is edited.

## Proposed Code Changes

### bin/seams.sh — the parser (LED-001)

Three new functions and two new globals, placed in the "Durable records ledger"
block immediately after `records_ledger` (bin/seams.sh:1112).

```
LEDGER_COUNT=""        # physical record count from the last successful check
LEDGER_VALID_FOR=""    # memo key: project root whose ledger already validated

ledger_check_file <file>   # 0 => valid, LEDGER_COUNT set; 1 => one finding on stdout
ledger_require_valid <root># 0 => valid or no ledger; otherwise dies (exit 1)
```

`ledger_check_file` is the whole schema-v1 contract and the only place the rules
live. Behavior:

- Absent path, or a regular file of zero bytes: set `LEDGER_COUNT=0`, print
  nothing, return 0.
- Path exists but is not a regular file: return 1 with the finding
  `not a regular file`.
- `awk` pre-pass over physical rows in order. A row that is empty or
  whitespace-only yields `line <N>: blank physical row`. A row that does not
  both begin with `{` and end with `}` yields
  `line <N>: not a single-line JSON object`. The pass also produces the physical
  row count.
- One `yq ea -p json` pass emitting one fact line per document: the document's
  tag, whether `schema_version` is present, its tag and value, and the tag of
  each contract field named in D4. Non-zero exit from this pass yields
  `line <k+1>: malformed JSON`, with `k` from the D6 counting pass.
- Document count must equal the physical row count, otherwise
  `ledger row count <N> does not match parsed record count <M>`.
- Shell classification over the fact lines, first offending row wins. Findings,
  as a closed vocabulary: `not a JSON object (<tag>)`;
  `missing schema_version`; `schema_version must be an integer (<tag>)`;
  `unsupported schema_version <value> (this build reads 1)`;
  `missing <field>`; `<field> must be a string (<tag>)`;
  `<field> must be a string or null (<tag>)`. Each is prefixed `line <N>: `.
- On success set `LEDGER_COUNT` to the physical row count and return 0.

A complete final row with no trailing newline is valid. The row's JSON is the
test; a partial write that loses the terminator also loses the closing brace and
is caught by the pre-pass.

`ledger_require_valid` is the guard. It returns immediately when
`LEDGER_VALID_FOR` already equals the root. It resolves the file with
`records_ledger "$root"`, returns 0 when there is no issue configured, calls
`ledger_check_file`, sets the memo on success, and on failure dies with:

```
[seams] ERROR: invalid records ledger: <root-relative path>
  <finding>
seams cannot derive lifecycle state from an unreadable ledger, and never repairs one.
Diagnose with: seams ledger check
Recover by restoring the file from version control or a backup; nothing under .seams/ is rewritten.
```

`ledger_invalidate` (bin/seams.sh:1161) additionally clears `LEDGER_VALID_FOR`
and `LEDGER_COUNT`, because `record_append` has just extended the file.

### bin/seams.sh — the command (LED-001)

`cmd_ledger` implements `seams ledger check`. It takes the literal subcommand
`check` and nothing else; any other subcommand, any option, and any positional
argument die with `usage: seams ledger check`. It resolves `project_root`, calls
`ledger_require_valid`, and prints to stdout:

```
ledger:  <root-relative path>
records: <LEDGER_COUNT>
status:  ok
```

`status:` is `ok (no ledger yet)` when the file is absent and
`ok (empty ledger)` when it is zero bytes; both print `records: 0` and exit 0.
The invalid path is the `ledger_require_valid` diagnostic on stderr with exit 1,
so the command and the guard cannot describe the same file differently. The
command opens no file for writing and creates no directory.

Dispatch: add `ledger) shift; cmd_ledger "$@" ;;` to the command `case`
(bin/seams.sh:5232-5262), and add `ledger` to the quiet list at
bin/seams.sh:5228 so its stdout stays clean to parse. Add one line to `usage`
(bin/seams.sh:270) and a three-line entry to `usage_full` (bin/seams.sh:304)
stating that it diagnoses and never repairs.

### bin/seams.sh — fail-closed reads (LED-001)

`load_ledger` calls `ledger_require_valid "$root"` before assigning
`LEDGER_TSV`, and its projection loses `|| true` (bin/seams.sh:1158). This is
the backstop for readers not listed below, including `cmd_route`
(bin/seams.sh:3309) and the `all_non_superseded_seams_complete` path behind
`seams set done true`.

Each route below gains one `ledger_require_valid "$root"` call, in the main
shell, at the stated insertion point:

| Route | Insertion point | Precedes |
|---|---|---|
| `run_state` | after bin/seams.sh:3741 (`dir=` assignment) | the master-plan `artifact_stage`, `latest_incomplete_seam_id`, and the `--expect` comparison |
| `cmd_progress` | between bin/seams.sh:3993 and :3994 | `load_ledger` and `digest_preload` |
| `cmd_info` | after bin/seams.sh:4195 | `seam_effective_source` and `artifact_stage` |
| `cmd_diff` | after bin/seams.sh:4317, inside the numeric branch only | `artifact_commit_sha` and `slot_committed_rows` |
| `cmd_summary` | after bin/seams.sh:4540 | `seam_effective_source` and `artifact_stage` |
| `cmd_record_show` | after the missing-ledger early return at bin/seams.sh:2118 | the `yq ea` audit read at bin/seams.sh:2120 |
| `cmd_feedback` | after the missing-ledger early return at bin/seams.sh:1222 | the `yq ea` rounds read at bin/seams.sh:1226 |
| `cmd_record` | after bin/seams.sh:2213 (`rel=`) | the spike-first block, `artifact_stage`, the stdin read at bin/seams.sh:2470, evidence adoption, and `record_append` |

No route's success path prints anything new, and no existing message, format
string, or exit code is edited. `--expect` still prints only `stage: <stage>` on
a valid ledger.

### docs/running-a-session.md — operator documentation (LED-001)

Append a `### Ledger Integrity and Recovery` subsection to
`## Restart-Safe, Evidence-Backed Records`, after the "routing facts, not bulky
evidence" paragraph and before `## The Working Session`. It states: the ledger
must be compatible schema-v1 JSONL end to end; a missing or empty ledger is
valid initial state; `seams ledger check` reports the record count or the first
bad row and exits non-zero; every lifecycle read and `seams record` refuse
rather than answer from a partial parse; SEAMS never edits a ledger to repair
it, so recovery is restoring the file from version control or a backup and
re-running `seams ledger check`.

### tests/seams-ledger-scenarios.sh — new suite (LED-001)

See Test Plan.

### checksums.txt

Update the `bin/seams.sh` row only, per D10.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Read-only parser contract and `seams ledger check`; no existing call site changes behavior | `bin/seams.sh` (`ledger_check_file`, `ledger_require_valid`, `cmd_ledger`, dispatch, `usage`, `usage_full`), `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh` |
| c2 | Fail-closed guard on all eight ledger-backed routes, `load_ledger` hardening, operator docs, checksum refresh | `bin/seams.sh` (`load_ledger`, `ledger_invalidate`, `run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record_show`, `cmd_feedback`, `cmd_record`), `tests/seams-ledger-scenarios.sh`, `docs/running-a-session.md`, `checksums.txt` | `bash tests/run-all-scenarios.sh` |

## Production Deploy Safety

No service is deployed. The CLI ships through `install.sh`, which verifies
downloads against `checksums.txt`, so the checksum row updated in `c2` is the
only release-facing artifact this seam touches. Per **Branching Strategy**, the
branch is cut fresh from `origin/main` and its PR targets `main` while being
listed in the base PR's stack list. The `c1` commit is local-only; nothing is
pushed or published before the Tier 3 report gate.

## Test Plan

New suite `tests/seams-ledger-scenarios.sh`, hermetic, one temporary git
repository per scenario, following the `make_repo` / `write_plan` /
`approve_master` helper shape of `tests/seams-record-scenarios.sh:86-186`.
Corrupt ledgers are produced by recording real lifecycle outcomes through
`seams record` and then mutating the resulting file, never by hand-writing a
ledger the writer could not have produced.

- `scenario_check_missing_and_empty` — `seams ledger check` with no ledger and
  with a zero-byte ledger. Expect exit 0, `records: 0`, the matching `status:`
  line, and no `records/` directory created by the run.
- `scenario_check_valid_counts` — after a five-record lifecycle. Expect exit 0
  and `records: 5`.
- `scenario_parser_contract` — direct calls to `ledger_check_file` under
  `SEAMS_SOURCE_ONLY=1`, mirroring `run_parser` at
  tests/seams-slot-scenarios.sh:154. Accepted, each expecting return 0 and the
  right `LEDGER_COUNT`: a current writer row; a row with no `evidence`,
  `evidence_digest`, or `details` key; a slot row carrying `slot` and
  `slot_row`; a row with `target` and `sha` explicitly `null`; a row carrying an
  unknown future key; a valid final row with no trailing newline. Rejected, each
  expecting return 1 and the exact finding line: a blank interior row; a
  trailing blank line; `[1,2]`; `"nope"`; `schema_version: 2`;
  `schema_version: "1"`; a row with no `schema_version`; `outcome` as an
  integer; a truncated final row; a malformed row following two valid rows; one
  record split across two physical rows.
- `scenario_reads_fail_closed` — for a truncated ledger and for a ledger with a
  blank interior row, run `state`, `state --expect <the stage the intact prefix
  would have produced>`, `progress`, `info 0001`, `diff 0001`, `summary 0001`,
  `record --show <plan>`, `feedback <plan>`, and
  `record <plan> --outcome approved --source agent-session:x`. Each expects exit
  1, `invalid records ledger` on stderr, empty stdout, and — proving criterion 3
  — no substring of any stage name, record count, or seam title in the output.
- `scenario_no_writes_on_refusal` — the same matrix, asserting the ledger's
  bytes and mtime are unchanged and that `find .seams/<issue>` lists the same
  paths before and after.
- `scenario_record_argument_precedence` — against a corrupt ledger,
  `record --outcome approved` with no `--source`, with an unknown option, and
  with `--target bogus` each still fail with their existing argument message
  rather than the ledger message; `record ... --details -` with a piped heredoc
  fails with the ledger message while the piped bytes are left unread.
- `scenario_diff_ref_still_works` — with a corrupt ledger, `seams diff HEAD`
  exits 0 and matches `git show HEAD`, pinning the D8 carve-out.

Verification to run, in order:

```bash
bash -n bin/seams.sh
shellcheck bin/seams.sh tests/seams-ledger-scenarios.sh
bash tests/seams-ledger-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
[ "$(shasum -a 256 bin/seams.sh | awk '{print $1}')" = "$(awk '$2=="bin/seams.sh"{print $1}' checksums.txt)" ]
git diff --cached --name-only | grep -q '^tests/expected/' && echo GOLDEN-REGEN-VIOLATION
```

`tests/seams-slot-scenarios.sh` is the byte-golden gate for acceptance criterion
6: it runs `state`, `progress`, `info`, `record --show`, and `diff` against
`tests/expected/read-surfaces-*.txt` for both the legacy and one-slot shapes.
It must pass with `READ_SURFACES_REGEN` unset, and the last command above is the
assertion that no golden was regenerated. `shellcheck` is run because
shellcheck-clean is a stated repository convention
(docs/plans/2026-07-21-hybrid-seams-commit-slots.md:929).

Slow-path verification is not recommended and not applicable: there is no
service, no database, and no browser harness in this repository. The full
scenario sweep is the extended pass.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A real in-the-wild ledger lacks `schema_version` or carries a field type the D4 contract rejects | An operator's healthy session becomes unreadable with no in-tool repair path | Agent must confirm with user | Addressed by D4 and raised explicitly at the Tier 3 human gate: `record_append` is the sole writer and shipped with `schema_version: 1` in 0.4.0 |
| The blank-row rule rejects a ledger whose only defect is a stray trailing newline | A cosmetically damaged but semantically intact ledger blocks the whole session | Agent must confirm with user | Deliberate, per acceptance criterion 2; `seams ledger check` names the exact line so the fix is one edit |
| A guard is placed below a route's first ledger read or inside a subshell | The route answers from a partial parse and criterion 4 silently fails | Agent must check instructions | Addressed by the pinned insertion-point table and by `scenario_reads_fail_closed` asserting empty stdout |
| The added validation pass changes `LEDGER_TSV` bytes or output ordering | Existing read-surface goldens break and lifecycle reduction shifts | Agent may decide | Addressed by D3 keeping the projection expression untouched; gated by `tests/seams-slot-scenarios.sh` with `READ_SURFACES_REGEN` unset |
| The extra `yq` process per invocation slows the coordinator's per-turn `seams state` | Session latency regresses across every turn | Agent may decide | Addressed by memoizing on `LEDGER_VALID_FOR`, taking ledger-backed commands from one `yq` ledger parse to two |
| `seams record` gains the ledger gate above an existing argument check | Criterion 5's precedence contract breaks and error messages change | Agent must check instructions | Addressed by D7's insertion point and `scenario_record_argument_precedence` |
| `ledger_invalidate` does not clear the validation memo | A post-append read trusts a stale validation of a file that has since grown | Agent may decide | Addressed in Proposed Code Changes |
