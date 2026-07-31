---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 because every ledger-backed read and the one mutating record command change behavior on corrupt input, per **Approval Tiers** Tier 3 — Behavior / Schema Change."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-led-001-ledger-fail-closed"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "The records ledger is the only durable source of lifecycle truth, but every consumer reaches it through load_ledger, which discards yq's exit status and keeps whatever prefix yq printed before failing. A truncated or hand-edited ledger therefore reads as fewer records — up to and including zero — and the CLI silently routes the session backwards. This seam adds a validating parser, a read-only seams ledger check command, and a fail-closed gate on every surface that derives, displays, or appends lifecycle state."
summary: "Every ledger-backed read and the record command refuse to proceed when .seams/<issue>/records/ledger.jsonl is not compatible schema-v1 JSONL, and a new seams ledger check diagnoses the file without repairing it."
key_points:
  - "The gate runs in each command's main shell, not only inside load_ledger, because several ledger readers are invoked in command substitutions where die cannot abort the caller."
  - "Validation is type-only against the three field classes record_append writes, so historical rows missing newer nullable fields stay valid."
  - "Missing and zero-byte ledgers remain valid initial state and stay untouched; the new command never writes."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - CHANGELOG.md
risk_flags:
  - lifecycle_state_derivation
  - read_surface_behavior_change
  - golden_output_compatibility
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

The records ledger is the only durable record of what has been reviewed,
approved, implemented, committed, and handed off. Today a corrupt ledger does not
stop the session: the CLI reads whatever it can, treats the rest as absent, and
reports a session further behind than it really is. This seam makes every command
that reads lifecycle state refuse to answer when the ledger is not valid, and adds
`seams ledger check` so an operator can see which row is wrong.

Why now: LED-001 is the integrity floor for the ledger, and no later ledger item
is safe to build on a read surface that silently drops rows.

What changes observably: on a healthy ledger, nothing — every command prints
byte-identical output. On a damaged ledger, `seams state`, `progress`, `info`,
`diff`, `summary`, `record --show`, `feedback`, and `seams record` all stop with a
message naming the failing row instead of showing a plausible wrong answer.

**Tier 3 detail.** The risky change is that ledger parsing becomes
all-or-nothing: a physical row that is blank, not a JSON object, not
`schema_version: 1`, wrong in a field type, or malformed JSON now aborts the read,
where the current code keeps the valid prefix. The Proposed Code Changes entry
carrying it is `bin/seams.sh` → `load_ledger` plus the new `ledger_require` gate.
Blast radius: the exit status and stderr of every ledger-backed command on a
corrupt ledger, and nothing else — no stored data changes, no ledger row is
written, rewritten, or repaired, and behavior on a valid, missing, or zero-byte
ledger is unchanged. Repair tooling, migration of old rows, and any write-side
schema change are out of scope.

## Discovery Summary

`load_ledger` (bin/seams.sh:1150) is the hot-path reader. It runs
`yq -p json -o tsv ... "$lf" 2>/dev/null || true` at bin/seams.sh:1156-1158, and
both halves of that suffix are load-bearing failures: `2>/dev/null` hides yq's
diagnostic and `|| true` discards its exit status. yq streams documents as it
parses them, so on a truncated ledger it prints every valid row to stdout and
*then* exits 1, and command substitution keeps the printed prefix. The cached
`LEDGER_TSV` is therefore a silently truncated ledger that `artifact_lifecycle`
(bin/seams.sh:1288) reduces into LC_* facts as if the missing records never
existed — the exact behavior acceptance criterion 3 forbids. Two further silent
normalizations live in the same call: yq skips blank documents in a JSON stream,
and every field in the projection carries a `// "-"` default, so a bare array or
string row reduces to a record with empty fields instead of an error.

Six surfaces read `.seams/<issue>/records/ledger.jsonl` directly rather than
through `load_ledger`: `latest_record_details` (1167), `latest_record_evidence`
(1181), `cmd_feedback` (1221), `slot_row_snapshot` (1503), `slot_evidence_ref`
(1537), and `cmd_record_show` (2112). Each opens the file with its own `yq ea`
and its own `2>/dev/null || true`, so a gate inside `load_ledger` misses all six.

The surprise that shapes the design: several ledger readers run inside command
substitutions. `slot_committed_rows` is called as `$(...)` at bin/seams.sh:2248,
3094, 4225, 4247, and 4325, and `seam_effective_source` (which reaches
`load_ledger` through `artifact_superseded_rel`) at bin/seams.sh:4198. `die`
(bin/seams.sh:5) ends with `exit 1`, which terminates only the subshell. Under
`set -euo pipefail` (bin/seams.sh:2), `local x="$(f)"` takes its status from
`local`, so the failure is masked and the caller continues with an empty string.
A gate living only in a leaf reader cannot fail closed at those call sites.

One line pins the whole writer contract. `record_append` (bin/seams.sh:2094)
composes each row with `yq -n -o json -I0` at bin/seams.sh:2101 — so one record
is always one physical line — and appends it at bin/seams.sh:2102. That
expression writes `schema_version` as the literal integer `1`; `issue`,
`artifact`, `digest`, `record`, `role`, `outcome`, `source`, and `recorded_at`
as unconditional `strenv(...)` strings; `target`, `sha`, `details`, `evidence`,
and `evidence_digest` as `strenv(...) | select(. != "") // null`; and `slot` plus
`slot_row` only inside `with(select(strenv(SLOT) != ""); ...)`.

`seams` has no `ledger` subcommand. The dispatch case at bin/seams.sh:5231-5262
ends with `*) route_entry "$@" ;;` at bin/seams.sh:5261, so `seams ledger check`
currently falls into the URL/question intake catch-all rather than erroring.

`SEAMS_SOURCE_ONLY=1` already returns before argument parsing and dispatch
(bin/seams.sh:5191) — the hook for direct parser-contract tests.
`tests/run-all-scenarios.sh:7` discovers suites by the glob
`tests/seams-*-scenarios.sh`, so a new suite needs no harness edit.
`tests/seams-slot-scenarios.sh:1043-1101` holds the byte-identical read-surface
goldens for the legacy and one-slot shapes, comparing against
`tests/expected/read-surfaces-*.txt` and regenerating only under
`READ_SURFACES_REGEN=1`.

## Seam Boundary

- **Smallest slice now**: the three commits in Planned Commits — a validating
  schema-v1 JSONL parser plus the read-only `seams ledger check` command; the
  fail-closed gate wired into every ledger-backed read surface and into
  `seams record`; the operator documentation and changelog entry.
- **Checklist coverage**: LED-001, in full.
- **Explicit non-scope**: any repair, rewrite, truncation, or migration of a
  ledger (`ledger check` diagnoses only); any change to the schema `record_append`
  writes; a `schema_version` greater than 1; adding `seams ledger check` to
  `template/shared/context-commands.md`, because AGENTS.md:29-46 requires running
  `./install.sh` and committing the regenerated `build/pi/agents/*.md`,
  `manifest.txt`, and `checksums.txt` alongside any shared-partial edit, and that
  fan-out is its own seam; regenerating `checksums.txt` for the `bin/seams.sh`
  change, which AGENTS.md:73-76 places at release time.
- **Why this is not smaller**: the parser alone is dead code, and gating a subset
  of the read surfaces would leave `progress` or `feedback` presenting a lifecycle
  conclusion the same invocation of `state` refuses to present. Acceptance
  criterion 4 is satisfiable only across all of them at once.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers**, Tier 3 — Behavior / Schema Change:
  "resolution logic changes". `artifact_lifecycle` is the resolution logic that
  turns ledger rows into the LC_* facts every route decision reads, and this
  seam changes what it does with input it previously accepted. The failure mode
  it closes is a wrong stage, not a crash.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation; that approval covers the declared three-slot list. Then
  report-reviewer approval plus a `/discuss` human approval before the final
  commit and any publication. Slots `c1` and `c2` are recorded on this plan with
  the `committing --slot` / `committed --slot` pair and the run-id evidence from
  `seams verify --seam 0001 --slot c<k>`; `c3` is the ordinary report-owned
  commit.
- **Risk alignment**: the two rows carrying real consequence — a valid ledger
  wrongly rejected, and a subshell-swallowed gate leaving a surface fail-open —
  are both consequences of the one concern this seam addresses. Nothing
  independent is bundled, so splitting further would not lower the tier.

## Design Decisions

### 1. Where the gate runs

**Options considered.** (a) One gate inside `load_ledger`, as the single choke
point. (b) A gate inside `records_ledger` (bin/seams.sh:1112), which every read
and write resolves its path through. (c) An explicit gate in the main shell at the
top of each ledger-backed entry point, plus a `load_ledger` backstop.

**Approach chosen.** (c). `ledger_require <root>` runs in the main shell of
`run_state`, `cmd_progress`, `cmd_info`, `cmd_diff` (seam-id branch only),
`cmd_summary`, `cmd_record_show`, `cmd_feedback`, `cmd_matter`, and `cmd_record`,
before any of them derives or prints anything.

**Rationale.** Options (a) and (b) fail closed only when the reader runs in the
main shell, and the six subshell call sites listed in Discovery Summary would
swallow the `die` and read the empty result as "no slot records". Option (b) is
additionally wrong because `records_ledger` also feeds `record_append`'s append
path (bin/seams.sh:2097) and the `-f` existence probe at bin/seams.sh:3092, where
path resolution must stay side-effect free.

### 2. Validation strategy

**Options considered.** (a) Reuse the existing `load_ledger` TSV and treat an
empty result or a short row count as corruption. (b) Fork `yq` once per physical
row and check each exit status. (c) A shell-side shape and count pass over the
physical rows, then one whole-file `yq` typing pass.

**Approach chosen.** (c). The shell pass reads every physical row and rejects a
blank or whitespace-only row and any row whose first non-whitespace byte is not
`{`; it also counts rows. The `yq` pass emits one line per document containing
only the YAML type tags of the checked fields, and must exit 0 and emit exactly
the counted number of lines. Per-row `yq` forking is used only on the failure
path, to localize the first malformed row for the diagnostic.

**Rationale.** (a) is the fail-open surface itself: a truncated ledger produces a
short but non-empty TSV indistinguishable from a genuinely short ledger. (b)
costs one fork per record on the hot path, against `load_ledger`'s own stated
contract of "one yq parse per invocation" (bin/seams.sh:1146-1149) on a command
the coordinator runs between every step. (c) keeps the healthy path at one extra
fork and one file read and pays the O(records) cost only when the operator is
already blocked. Emitting type tags rather than values also makes the stream
newline-safe, since `details` may contain literal newlines.

### 3. What "compatible schema-v1" means per field

**Options considered.** (a) Require every field `record_append` writes to be
present with the right type. (b) Check types only, treating an absent key and an
explicit `null` as the same thing.

**Approach chosen.** (b). `schema_version` must have YAML type tag `!!int` and
value `1`. Every field in the writer contract — `issue`, `artifact`, `digest`,
`record`, `role`, `outcome`, `source`, `recorded_at`, `target`, `sha`, `details`,
`evidence`, `evidence_digest`, `slot`, `slot_row` — must have tag `!!str` or
`!!null`. Any other tag (`!!int`, `!!bool`, `!!seq`, `!!map`) is an incompatible
core-field type. Unknown keys are ignored.

**Rationale.** `yq '... | type'` returns `!!null` for both an absent key and an
explicit `null`, which is exactly the equivalence the writer asserts with
`select(. != "") // null` at bin/seams.sh:2101. Option (a) would reject rows
written before `evidence_digest`, `slot`, and `slot_row` existed, violating the
additive historical writer contract, and the reducers already tolerate absence
through the `// "-"` defaults at bin/seams.sh:1156-1157. Type checking still
catches the corruption that matters, because every consumer treats these fields
as strings: an `!!seq` `artifact` or an `!!int` `sha` flows straight into TSV
reduction and string comparison. Widening a field out of this set is a schema
contract change and needs its own seam, not an implementer judgement call.

### 4. Gate placement inside `cmd_record`

**Options considered.** (a) At the top of `cmd_record`, before argument parsing.
(b) Immediately after `rel` is computed at bin/seams.sh:2213.

**Approach chosen.** (b).

**Rationale.** Acceptance criterion 5 requires existing argument-error precedence
to survive. Placement (a) would make a corrupt ledger mask the usage error for a
missing `--outcome`. Placement (b) keeps every argument, `--target`, session-done,
path-canonicalization, placement, and `validate_record_artifact` error at
bin/seams.sh:2166-2212 firing first, while still preceding all three things the
criterion protects: the spike-first `artifact_stage` at bin/seams.sh:2223, the
stdin drain `details="$(cat)"` at bin/seams.sh:2470, and the append at
bin/seams.sh:2102.

### 5. `seams diff <ref>` stays ungated

**Approach chosen.** `ledger_require` runs only inside the seam-id branch of
`cmd_diff` (bin/seams.sh:4315). The only reasonable call: the `else` branch at
bin/seams.sh:4346 is a bare `git show "$ref"` that reads no ledger and presents no
lifecycle conclusion, and gating it would break `seams diff <sha>` on a repository
whose ledger is unrelated to the ref being inspected.

### 6. New test suite file

**Options considered.** (a) Extend `tests/seams-record-scenarios.sh` (1305 lines).
(b) A new `tests/seams-ledger-scenarios.sh`. **Chosen:** (b). It is discovered
with no harness change, and acceptance criterion 6 requires the existing record
scenarios to pass unchanged — keeping deliberately corrupt fixtures out of that
suite's shared `make_repo`/`record` helpers removes any chance of
cross-contamination.

## Proposed Code Changes

### bin/seams.sh — parser (LED-001)

Three new functions, placed in the "Durable records ledger" section immediately
after `ledger_invalidate` (bin/seams.sh:1161). All three are pure with respect to
the filesystem: none writes, creates a directory, or calls `git`.

```
ledger_rows <path>       # stdout: physical record count; 0 when absent or zero-byte; always rc 0
ledger_findings <path>   # stdout: one finding line per problem; rc 0 when compatible
ledger_require <root>    # main-shell gate: die with findings when incompatible; memoized
```

`ledger_findings` follows the established `slot_lint_findings` contract
(bin/seams.sh:1684): findings go to stdout, the return status carries the verdict,
and it never calls `die`. That keeps it safe inside a command substitution.

Invariants:

- A physical row is one line. The read loop must not drop a final line lacking a
  trailing newline; an undercount there is silent data loss.
- The shell shape pass short-circuits the `yq` pass. When any row is blank or not
  `{`-shaped, `yq` is never invoked, because indexing a non-map document aborts
  the stream mid-output.
- Missing and zero-byte files are both compatible with zero records. An existing
  path that is not a readable regular file is a finding.
- Findings are capped at 10 lines plus `... and <k> more failing rows`.

Fixed finding text: `row <n>: blank physical row (schema-v1 JSONL has exactly one
record per line)`; `row <n>: value is not a JSON object`; `row <n>: malformed
JSON`; `row <n>: unsupported schema_version <value> (this build reads
schema_version 1)`; `row <n>: field '<name>' must be a JSON string or null (got
<tag>)`; `ledger emits <e> JSON values across <n> physical rows (schema-v1 JSONL
has exactly one record per line)`; `ledger is not a readable regular file:
<path>`; and `malformed JSON (the ledger is not a parseable JSON stream)` as the
fallback when the whole-file pass fails but per-row localization finds no single
failing row.

`ledger_require <root>` resolves `records_ledger "$root"`, returns 0 when that
path is empty, memoizes its verdict in a new `LEDGER_OK_FOR` global so repeat
calls in one invocation are free, and on failure calls `die` with the findings
followed by `run 'seams ledger check' for the full diagnosis; SEAMS never repairs
a ledger for you`. That multi-line `die` shape matches the precedent at
bin/seams.sh:2248. Add `LEDGER_OK_FOR=""` to `ledger_invalidate`
(bin/seams.sh:1161) so the verdict is recomputed after `record_append` extends the
file.

### bin/seams.sh — `seams ledger check` command (LED-001)

New `cmd_ledger` placed after `cmd_record_show` (bin/seams.sh:2112). It accepts
exactly one subcommand, `check`; any other subcommand, extra positional argument,
or unknown option is a usage error. `--agent` is skipped for symmetry with
`cmd_feedback` (bin/seams.sh:1211).

Resolve `project_root`, then `records_ledger`; when that is empty, die with the
existing wording `no issue configured; run 'seams setup' first`
(bin/seams.sh:2097). Otherwise print to stdout and exit 0:

```
ledger:  <root-relative path>
status:  absent | empty | valid
records: <n>
```

`absent` when the file does not exist, `empty` when it exists at zero bytes, both
with `records: 0`; `valid` with the physical record count from `ledger_rows`. On
an incompatible ledger, print nothing to stdout, emit the `ledger_findings` lines
through `die`, and exit 1.

The command creates nothing: no `mkdir -p` of `records/`, no write to
`ledger.jsonl`, no `git`. The only file it causes to be written is the ubiquitous
`.seams/commands.jsonl` invocation log `log_invocation` (bin/seams.sh:242) appends
for every command.

Dispatch, both required: add `ledger` to the quiet-banner command list at
bin/seams.sh:5228 so stdout stays clean to parse, and add
`ledger) shift; cmd_ledger "$@" ;;` to the case at bin/seams.sh:5231-5262 before
`"") run ;;`. Without the second, `seams ledger check` reaches
`*) route_entry "$@" ;;` at bin/seams.sh:5261 and is treated as intake text. Help
text: one line in `usage` (bin/seams.sh:270) after the `record` line at
bin/seams.sh:280, and a `seams ledger check` entry in `usage_full`
(bin/seams.sh:304) stating that it diagnoses and never repairs.

### bin/seams.sh — fail-closed gates (LED-001)

`ledger_require "$root"` is inserted in the main shell of each entry point,
after `root` is resolved and before any lifecycle derivation or output:

| Function | Insertion point | Reader it must precede |
| --- | --- | --- |
| `run_state` (3709) | after `root="$(project_root)"; cd "$root"` | `artifact_stage` (3774, 3820), `latest_record_details` (3892) |
| `cmd_progress` (3981) | before `load_ledger` (3994) | `load_ledger`, `artifact_stage` (4034) |
| `cmd_info` (4183) | after the artifact-folder check | `seam_effective_source` (4198), `artifact_stage` (4208) |
| `cmd_diff` (4311) | inside the seam-id branch (4315) | `artifact_commit_sha` (4322), `slot_committed_rows` (4325) |
| `cmd_summary` (4537) | after the artifact-folder check | `seam_effective_source` (4544), `artifact_stage` (4550) |
| `cmd_record_show` (2112) | before the `yq ea` read (2119) | its own direct ledger read |
| `cmd_feedback` (1208) | before the ledger read (1221) | its own direct ledger read |
| `cmd_matter` (3112) | before per-file checks | `slot_committed_rows` (3094) |
| `cmd_record` (2164) | after `rel=` (2213) | `artifact_stage` (2223, 2235), stdin drain (2470), append (2102) |

`load_ledger` (bin/seams.sh:1150) also calls `ledger_require "$root"` before its
`yq` projection. The `2>/dev/null || true` at bin/seams.sh:1158 stays: once the
gate has run the projection cannot fail, and removing the guard would change the
healthy path. This backstop covers `cmd_author` (bin/seams.sh:2713), `cmd_route`
(3309), `cmd_usage`, and `all_non_superseded_seams_complete` (4352, reached by
`seams set done true`), each of which enters a ledger reader from its main shell.

`run_state --expect <stage>` needs no separate handling: the gate precedes stage
derivation, so the assertion at bin/seams.sh:3857 is unreachable with a corrupt
ledger and the scripted check fails closed.

### docs/running-a-session.md and CHANGELOG.md — documentation (LED-001)

Extend the "Restart-Safe, Evidence-Backed Records" section
(docs/running-a-session.md:73) with: the ledger is compatible schema-v1 JSONL, one
record per line; a missing or empty ledger is valid initial state meaning nothing
is recorded yet; every ledger-backed read and `seams record` refuse to answer when
it is not; `seams ledger check` reports `absent`/`empty`/`valid` with a record
count, or names the failing rows and exits 1. State the recovery boundary
explicitly: SEAMS never edits, truncates, or regenerates a ledger, so recovery is
the operator restoring the file from version control or a backup, and a row is
never reconstructed from prose. Do not introduce the phrases `one commit`,
`one seam = one PR`, `staged review before commit`, `before commit`, or
`never runs verification` — `tests/seams-template-guard-scenarios.sh:29-41` scans
for them.

CHANGELOG.md gets one `### Added` bullet under `## [Unreleased]` (line 8) naming
the new command and the behavior change on a corrupt ledger. No `VERSION` bump —
AGENTS.md:57-77 makes the bump, changelog section move, and `./install.sh` run a
single separate release commit.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Validating parser and the read-only `seams ledger check` command, with dispatch and help text | `bin/seams.sh` (`ledger_rows`, `ledger_findings`, `ledger_require`, `cmd_ledger`, `ledger_invalidate`, `usage`, `usage_full`, dispatch), `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh` |
| c2 | Fail-closed gate on every ledger-backed read surface and on `seams record` | `bin/seams.sh` (`load_ledger`, `run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record_show`, `cmd_feedback`, `cmd_matter`, `cmd_record`), `tests/seams-ledger-scenarios.sh` | `bash tests/run-all-scenarios.sh` |
| c3 | Operator documentation and changelog entry | `docs/running-a-session.md`, `CHANGELOG.md` | `bash tests/run-all-scenarios.sh` |

## Production Deploy Safety

Per **Branching Strategy**, the branch is cut fresh from `origin/main` and its PR
targets `main`; this seam does not stack. Slots `c1` and `c2` are local-only work
products — nothing is pushed or published before the Tier 3 report gate, per
**Approval Tiers**. There is no migration and no runtime service: the artifact is
a shell script installed to `~/.local/bin/seams`, and rollback is reverting the
merge commit. `build/`, `manifest.txt`, and `checksums.txt` are untouched because
no `template/` source changes; `checksums.txt` is regenerated at release time per
AGENTS.md:73-76.

## Test Plan

New suite `tests/seams-ledger-scenarios.sh`, hermetic per the existing pattern —
one `mktemp -d` git repository per scenario, `trap 'rm -rf' EXIT`, no network, no
`gh`.

- `scenario_ledger_check_absent` — no `records/` directory: exit 0, `status:  absent`,
  `records: 0`, and `.seams/<issue>/records/` still absent afterwards.
- `scenario_ledger_check_empty` — zero-byte ledger: exit 0, `status:  empty`,
  `records: 0`, file still zero bytes.
- `scenario_ledger_check_valid` — after a full recorded lifecycle: exit 0,
  `status:  valid`, `records:` equal to the file's physical line count.
- `scenario_ledger_additive_contract` — hand-written rows omitting `evidence`,
  `evidence_digest`, `slot`, and `slot_row`; rows with explicit `null` for
  `target`/`sha`/`details`; and a slot record carrying `slot` and `slot_row`: all
  accepted with the correct count.
- `scenario_ledger_rejects_malformed` — table-driven, one case per reject rule:
  blank row, whitespace-only row, `["x"]` row, `"str"` row, `schema_version: 2`,
  integer `artifact`, array `slot`, truncated JSON on the last row, truncated JSON
  on the first row, two objects concatenated on one line. Each exits 1 and names
  the offending row number.
- `scenario_no_valid_prefix_reduced` — a ledger whose leading rows are a complete,
  valid, shipped seam lifecycle and whose next row is truncated. Assert `state`,
  `state --expect handoff`, `progress`, `info 0001`, `diff 0001`, `summary 0001`,
  `record --show <plan>`, and `feedback <plan>` each exit non-zero and that no
  output carries a stage token, commit SHA prefix, record count, or record row.
  This is the direct test of criteria 3 and 4.
- `scenario_record_precedence_and_no_write` — against that same ledger:
  `seams record <plan> --source agent-session:x` with no `--outcome` still fails
  with the existing usage message, proving argument precedence; the same command
  with `--outcome approved --details -` run as `{ seams record ...; cat; } < input`
  fails with the ledger error while the trailing `cat` still emits the full input,
  proving stdin was not consumed; the ledger's SHA-256 and `git status --porcelain`
  are identical before and after every attempt.
- `scenario_parser_contract` — `SEAMS_SOURCE_ONLY=1` source of `bin/seams.sh`
  (bin/seams.sh:5191), then `ledger_findings` and `ledger_rows` called directly on
  fixtures. One case per accept and reject rule, asserting exact finding text and
  return status; that `ledger_findings` returns rather than exiting in the test
  shell; that a fixture whose last row lacks a trailing newline is still counted;
  and that no fixture file is modified.

Per criterion 6, `tests/seams-record-scenarios.sh` and
`tests/seams-slot-scenarios.sh` pass unchanged, `tests/expected/read-surfaces-*.txt`
must not appear in the diff, and `READ_SURFACES_REGEN` must not be set by any
command run during this seam.

Verification commands:

```bash
bash tests/seams-ledger-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
git status --porcelain tests/expected/
```

Slow-path verification is not recommended: there is no service, migration, or
end-to-end flow. `tests/run-all-scenarios.sh` is the full suite for this
repository and is the gate-feeding extended pass.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A gate is placed in a function that only ever runs inside `$(...)` | `die` kills the subshell, the caller reads an empty result, and that surface stays fail-open — the exact bug this seam closes | Agent must check instructions | Addressed: gates are pinned to main-shell entry points in the Proposed Code Changes table; `scenario_no_valid_prefix_reduced` asserts a non-zero exit on all eight surfaces |
| Field validation is stricter than the historical writer, so a real ledger written by an older build is rejected | A healthy session is bricked; the operator is told a valid ledger is corrupt and there is no repair path | Agent must confirm with user | Addressed: type-only checking accepting `!!null` for absence, per Design Decision 3; `scenario_ledger_additive_contract` pins it; widening a field out of the checked set is a schema change and a separate seam |
| The extra parse changes output bytes on a valid ledger | The legacy and one-slot goldens fail, or worse, are regenerated and the regression is baked in | Agent must check instructions | Addressed: the gate is silent on success and the `yq` projection at bin/seams.sh:1156-1158 is unchanged; `tests/expected/read-surfaces-*.txt` must not appear in the diff |
| The validating pass measurably slows `seams state` | The coordinator calls `state` between every step; a per-record fork would compound across a session | Agent may decide | Addressed: one whole-file `yq` pass plus one shell read loop, memoized per invocation in `LEDGER_OK_FOR`; per-row forking only on the failure path, per Design Decision 2 |
| `seams ledger check` creates `records/` or an empty `ledger.jsonl` as a side effect | The diagnosis tool manufactures the state it is meant to report, defeating criterion 1 | Agent must check instructions | Addressed: no `mkdir`, no write, no `git` in `cmd_ledger`; `scenario_ledger_check_absent` asserts the directory still does not exist |
| The gate in `cmd_record` lands before argument validation | A corrupt ledger masks usage errors, changing established error precedence | Agent must check instructions | Addressed: pinned to bin/seams.sh:2213 per Design Decision 4; `scenario_record_precedence_and_no_write` asserts the usage error still wins |
| `seams matter --check` is gated where criterion 4 did not name it | A lint that previously ran on a corrupt ledger now fails | Agent may decide | Addressed: `matter_check_file` derives a slot-snapshot conclusion from the ledger at bin/seams.sh:3092-3098, so it is a ledger-backed read; behavior on a valid ledger is unchanged |
| A ledger row legitimately contains a newline inside `details` | A value-carrying validation stream would split one record across lines and report a false failure | Agent may decide | Addressed: the `yq` pass emits YAML type tags only, never field values |
