---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 because it pins a read-time schema contract on stored ledger data and changes what every lifecycle route does with it, per **Approval Tiers** 'Behavior / Schema Change'."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-led-001-ledger-fail-closed"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "A malformed records ledger is currently silent: load_ledger uses yq's streaming JSONL form and swallows the parse error, so every lifecycle surface reduces the valid prefix and reports confident state derived from a truncated file. This seam adds one schema-v1 validator, one read-only diagnosis command, and one memoized guard that every ledger-backed read and the single mutating command must pass."
summary: "Adds `seams ledger check` and makes every ledger-backed route refuse to derive, display, or append lifecycle state when `.seams/<issue>/records/ledger.jsonl` is not compatible schema-v1 JSONL."
key_points:
  - "`load_ledger` is the only ledger reader on yq's streaming form; the six direct readers use `yq ea` and are already all-or-nothing, so the prefix leak has exactly one source."
  - "One memoized `ledger_require_valid` guard, called from `load_ledger` plus every command entry that opens the ledger in the main shell — a `die` inside a command substitution cannot propagate."
  - "Byte-identical valid-ledger behavior is proven by re-running the existing read-surface goldens with `READ_SURFACES_REGEN` unset."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - CHANGELOG.md
  - checksums.txt
risk_flags:
  - stored_data_contract
  - fail_closed_refusal
  - read_surface_behavior_change
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

SEAMS keeps every workflow decision — reviewer verdicts, human approvals, commit
SHAs, handoffs — in one append-only file per session. Today, if that file is
truncated or corrupted, the tool reads whatever prefix still parses and reports
confident status from it: a session can look "approved and committed" while the
records proving it were lost. This seam makes the tool stop and say so instead,
and adds one command that tells an operator exactly which line is broken.

Why now: it is the first item of the ledger-integrity plan, and every later
integrity guarantee is meaningless while a partial read is silently accepted.

Observable change: with a healthy session nothing changes at all. With a damaged
records file, every status, audit, and record command refuses with a diagnostic
naming the bad line, instead of answering.

Tier 3 detail. The behavior change is a new read-time schema contract applied to
already-stored data in `.seams/<issue>/records/ledger.jsonl`: rows must be
schema-v1 JSON objects, and a file that fails is refused whole. The single
Proposed Code Changes entry carrying it is `bin/seams.sh` → `ledger_require_valid`,
called from `load_ledger`. Blast radius: every lifecycle read (`state`,
`progress`, `info`, `diff`, `summary`, `record --show`, `feedback`,
`matter --check`) and `seams record` now refuse on an invalid ledger. No stored
data is written, migrated, or repaired by this seam, and no valid-ledger output
changes.

## Discovery Summary

- `load_ledger` is the fail-open site. It runs `yq -p json -o tsv '[...]' "$lf" 2>/dev/null || true`.
  Confirmed against yq v4.53.2: the streaming form writes every row up to the
  first malformed one to stdout and *then* exits 1. The `|| true` discards that
  exit status, so `LEDGER_TSV` is cached with the valid prefix and
  `artifact_lifecycle` reduces it into `LC_*` facts as if the file were whole.
  This is criterion 3's exact failure.
- Every other ledger reader already uses `yq ea` — `latest_record_details`,
  `latest_record_evidence`, `cmd_feedback`, `cmd_record_show`,
  `slot_row_snapshot`, `slot_evidence_ref`. `yq ea` loads all documents before
  emitting, so it prints nothing on a malformed file. Those surfaces do not leak
  a prefix; they fail open differently, by rendering an empty result as a
  conclusion. `cmd_record_show` prints `records: 0` and exits 0;
  `cmd_feedback` prints `No review rounds recorded.` and exits 0.
- `cmd_feedback` and `cmd_record_show` never call `load_ledger`. They open the
  JSONL directly via `records_ledger`. A guard placed only in `load_ledger`
  would miss both, and both are named in acceptance criterion 4.
- yq silently skips blank lines: a three-line file with one blank line parses as
  two documents. Physical row numbers and yq document indices therefore diverge
  the moment a blank row exists. Criteria 1 and 2 are both stated in physical
  rows, so framing must be checked outside yq and before it.
- The written record shape is fixed in one place, `record_append`. It always
  emits `schema_version`, `issue`, `artifact`, `digest`, `record`, `role`,
  `outcome`, `target`, `source`, `sha`, `details`, `evidence`,
  `evidence_digest`, `recorded_at`, and adds `slot` plus `slot_row` only when
  `--slot` was given. Every reader consumes these with a `//` default, so no
  reader today requires any single key to be present.
- `seams ledger` currently falls through the dispatch `case` to `route_entry`,
  which treats an unmatched argument as a URL or a plain-text intake question.
  The subcommand must be added to the dispatch table, not only to the help text.
- `cmd_record`'s first ledger read is `artifact_stage "$root" "$rel"`. Every
  argument, placement, and front-matter error already precedes it, and
  `--details -`'s `details="$(cat)"` stdin read comes well after it. Criterion 5's
  ordering is achievable without reordering existing checks.
- `seams cleanup` reads only `seams.toml`'s `done` key. It never touches the
  ledger, so it survives as the escape hatch when a ledger cannot be repaired.
- `bin/seams.sh` is manifest entry 1 and has a live row in `checksums.txt`; the
  two currently agree. `tests/` and `docs/` are not shipped, and
  `bin/gen-manifest.sh` will not change `manifest.txt` for this seam.
- The configured master plan `docs/plans/2026-08-01-ledger-integrity.md` does not
  exist in this checkout. See **Dependencies**.

## Seam Boundary

- **Smallest slice now**: the three commits in Planned Commits — the schema-v1
  validator plus the `seams ledger check` command, then the fail-closed guard on
  every ledger-backed route, then operator documentation and the changelog entry.
- **Checklist coverage**: LED-001 in full. All seven acceptance criteria land in
  this seam.
- **Explicit non-scope**: no repair, truncation, backup, or rewrite path for a
  damaged ledger, in this seam or a later one — the command diagnoses only.
  No change to the record schema itself or to `record_append`'s writer. No
  update to `template/shared/context-commands.md` or any agent prompt: those are
  inlined into `build/` and would pull a full `build/` re-render into this diff,
  and an agent learns the command from the guard's own diagnostic rather than
  from a prompt. No `VERSION` bump, because AGENTS.md defines a release as its
  own single commit carrying VERSION, changelog section, and regenerated
  checksums together.
- **Why this is not smaller**: the validator alone leaves every read surface
  fail-open, which is the defect; the guard alone has nothing to call. Splitting
  the guard across read surfaces would ship a CLI where `seams state` refuses and
  `seams progress` still answers from a prefix — an incoherent lifecycle contract
  in a released intermediate state.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3, "Behavior / Schema Change".
  The seam defines a validity contract for data already on disk and changes what
  every lifecycle route does when that data fails it. The surface making it
  Tier 3 is `bin/seams.sh`'s ledger read path, not the new command, which is
  additive and read-only.
- **Gate impact**: reviewer approval plus a completed `/discuss` human plan
  approval before implementation, and that approval covers the declared three-slot
  list. Reviewer approval of the report plus a second `/discuss` human approval
  before the final commit and any publication. Intermediate slot commits `c1`
  and `c2` are local-only work products and are not pushed before that gate.
- **Risk alignment**: the risk matrix concentrates on one theme — an over-strict
  accept set locking an operator out of a healthy session. That is one concern,
  not bundled concerns, so the tier reflects blast radius rather than a missed
  split.

## Design Decisions

### D1 — Where the guard is enforced

- **Options considered**: (a) inside `records_ledger`, the single function every
  reader and the writer calls for the path; (b) inside `load_ledger` only;
  (c) inside `load_ledger` plus an explicit call at each command entry that opens
  the ledger; (d) a fixed allowlist of commands checked once in the dispatch
  `case`.
- **Approach chosen**: (c).
- **Rationale**: (a) is the tightest chokepoint but unusable. `records_ledger` is
  almost always invoked as `lf="$(records_ledger "$root")"`, and `die` inside a
  command substitution exits only the subshell; the caller sees an empty string
  and continues. (b) misses `cmd_feedback` and `cmd_record_show`, which read the
  JSONL directly and are both named in criterion 4, and misses `run_state`'s
  no-plan path, which returns before any `artifact_stage` call. (d) is fail-open
  by omission: a future command that reads the ledger is unprotected until someone
  remembers the allowlist. (c) keeps `load_ledger` as the structural backstop for
  every derived reader and makes the precedence locally visible at each entry
  point, in the main shell where `die` terminates the process.

### D2 — Leaving the four display-only helpers unguarded

- **Options considered**: add `ledger_require_valid` to `latest_record_details`,
  `latest_record_evidence`, `slot_row_snapshot`, and `slot_evidence_ref`; or
  leave them unchanged.
- **Approach chosen**: leave them unchanged.
- **Rationale**: all four are invoked as `$(...)` with a trailing `|| true` by
  design — their own comments state they must never break their caller. A `die`
  added inside them would be swallowed by both the subshell and the `|| true`,
  so the call would be decoration rather than enforcement. All four are reachable
  only from `run_state`, `cmd_info`, and `cmd_record_show`, each of which is
  guarded at entry, and each uses `yq ea`, which emits nothing rather than a
  prefix on malformed input. Adding a non-functioning guard would misrepresent
  where the enforcement lives.

### D3 — Required-field set

- **Options considered**: require every key `record_append` writes; require only
  `schema_version`; require `schema_version` plus the keys the reduction routes on.
- **Approach chosen**: require `schema_version`, `artifact`, `record`, and
  `outcome`; type-check every other known key when present; ignore unknown keys.
- **Rationale**: requiring everything `record_append` writes breaks the additive
  historical contract criterion 2 protects — `evidence` and `evidence_digest` are
  newer nullable fields, and every reader already consumes them with a `//`
  default, so a historical row without them is one the current CLI handles
  correctly. Requiring only `schema_version` is too weak: `{"schema_version":1}`
  would pass while being unroutable. The chosen set is exactly what makes a row
  reducible — `artifact_record_rows` filters on `artifact`, `artifact_lifecycle`
  switches on `outcome`, and it disambiguates human from agent verdicts on
  `record` matching `*_human`. A row missing any of the three cannot become a
  lifecycle fact, so accepting it would silently drop a workflow boundary, which
  is the class of failure this seam exists to stop.

### D4 — An absent `schema_version` is rejected

- **Options considered**: treat an absent `schema_version` as v1; reject it.
- **Approach chosen**: reject it.
- **Rationale**: criterion 2 lists exactly what absence must be tolerated —
  "absent newer nullable fields and optional slot fields". `schema_version` is
  neither; it is the version tag itself. `record_append` stamps it unconditionally
  on every row the current CLI writes. Defaulting an absent tag to v1 would make
  any JSON object a candidate lifecycle record. If a real ledger is ever found
  whose rows predate the tag, the resolution is to widen the accept set in a
  follow-up seam and never to add a repair path.

### D5 — Localizing a malformed row by prefix bisection

- **Options considered**: report "malformed JSON somewhere" with no row number;
  re-parse row by row until one fails; binary search over `head -n k` prefixes.
- **Approach chosen**: binary search, run only after the whole-file parse has
  already failed.
- **Rationale**: "the file is broken" without a row number is not a diagnosis, and
  criterion 7's recovery boundaries need a specific line. A linear rescan costs
  one yq fork per row, and this codebase spends real effort on fork economy —
  `load_ledger` batches one yq parse per invocation instead of one per artifact
  lookup, and `digest_preload` batches one `shasum` for a whole directory. "Rows
  1..k fail to parse" is monotone in k, so the first bad row is a binary search
  over prefixes at about ten forks for a thousand-row ledger. The cost is paid
  only on the already-failing path; the valid path stays at one `awk` and one
  `yq` fork.

### D6 — `seams ledger check` takes no path argument

- **Options considered**: `seams ledger check [<path>]`; zero-argument only.
- **Approach chosen**: zero-argument only.
- **Rationale**: the guard and the command must agree on exactly one file — the
  configured session's ledger resolved by `records_ledger`. A path argument invites
  an operator to validate a candidate restore file and conclude that the session is
  healthy while the file the CLI actually reads is still broken. `seams cleanup`
  already archives the whole `.seams/` state, so an out-of-band file is inspected
  with the archive, not with this command.

### D7 — A single exit code for an invalid ledger

- **Options considered**: graded exit codes in the style of `cmd_ci_watch`'s
  0/1/2/3; a single non-zero code.
- **Approach chosen**: exit 1 for both usage errors and an invalid ledger,
  matching the script-wide `die`.
- **Rationale**: `ci-watch` needs graded codes because a caller must distinguish
  a red build from a timeout in order to choose a next action. `ledger check` has
  one failure mode and one next action, and every other command in the CLI exits 1
  on any failure. A second convention would have to be documented and honored by
  every caller for no decision it enables.

## Proposed Code Changes

### `bin/seams.sh` — validator (new, near the `Durable records ledger` block)

Advances LED-001 criteria 1, 2, and 3.

```
LEDGER_SCHEMA_VERSION=1     # the only schema this CLI reads
LEDGER_FINDING_CAP=10       # findings printed before the tail is summarized
LEDGER_VALID_FOR=""         # memo: root whose ledger already validated this run

ledger_record_count <path>   -> stdout: physical row count; 0 for missing/zero-byte
ledger_validate     <path>   -> stdout: findings, one per line; rc 0 valid, 1 invalid
ledger_first_bad_row <path>  -> stdout: 1-based row of the first unparseable row
ledger_require_valid <root>  -> no-op when valid; die with the refusal block otherwise
```

`ledger_record_count` counts physical rows with `awk 'END{print NR}'`, so a final
row without a trailing newline still counts as one row. `wc -l` would undercount
it. A missing file and a zero-byte file both yield 0.

`ledger_validate` is a three-stage pipeline; each stage short-circuits the next.

1. **Framing**, one `awk` fork, no JSON. Every physical row that is empty or
   whitespace-only is a finding. Framing findings stop the pipeline, because yq
   skips blank lines and its document indices would misattribute every later row.
2. **Parse and schema**, one `yq ea -p json` fork. A non-zero exit means malformed
   JSON; `ledger_first_bad_row` then localizes it and the pipeline stops. A zero
   exit means the expression's own output is the finding list.
3. Findings are emitted in ascending physical row order, capped at
   `LEDGER_FINDING_CAP`, followed by `… <k> more finding(s) not shown` when the
   cap truncates.

Because framing runs first, a document index in stage 2 is the physical row
number. That equality is the invariant the diagnostics depend on.

Missing file and zero-byte file are valid: zero findings, rc 0. A file containing
only a newline is **not** empty — it is one blank physical row and is rejected.
Only a zero-byte file is treated as empty initial state.

Field contract enforced by stage 2. Unknown keys are accepted silently; the
contract is additive.

| Field | Presence | Contract when present | Why this line |
| --- | --- | --- | --- |
| `schema_version` | required | JSON integer equal to `LEDGER_SCHEMA_VERSION` | version gate; `"1"` as a string is an incompatible core-field type |
| `artifact` | required | non-empty string | `artifact_record_rows` filters rows on it |
| `record` | required | non-empty string | `artifact_lifecycle` routes `*_human` on it |
| `outcome` | required | non-empty string | `artifact_lifecycle` switches on it |
| `issue`, `role`, `digest`, `source`, `recorded_at` | optional | string | consumed with a `//` default by every reader |
| `target`, `sha`, `details`, `evidence`, `evidence_digest` | optional | string or null | `record_append` writes these as JSON `null` when unset |
| `slot`, `slot_row` | optional | string | written only for slot records |

The top-level value of every row must be a JSON object. An array, string, number,
boolean, or `null` row is rejected.

`slot` is type-checked but not format-checked against `^c[1-9][0-9]*$`. That
format is enforced at write time in `cmd_record`, and re-checking a stored value
at read time would turn a write rule into a lockout over a value the CLI itself
wrote.

Findings use fixed wording, so the scenarios can assert exact strings:

```
row <n>: blank physical row (a records ledger holds exactly one JSON object per line)
row <n>: not a JSON object (found <array|string|number|boolean|null>)
row <n>: malformed JSON (first unparseable row)
row <n>: unsupported schema_version <value> (this CLI reads schema v1)
row <n>: missing required field '<field>'
row <n>: field '<field>' must be a non-empty string
row <n>: field '<field>' must be a string (found <type-word>)
row <n>: field '<field>' must be a string or null (found <type-word>)
```

`<type-word>` is a plain word — object, array, string, number, boolean, null.
yq's `!!seq` and `!!map` tags never reach an operator.

`ledger_require_valid <root>` resolves the path with `records_ledger` and returns
immediately when the path is empty, when the file is absent, or when
`LEDGER_VALID_FOR` already equals `<root>`. Otherwise it runs `ledger_validate`,
sets `LEDGER_VALID_FOR="$root"` on success, and on failure writes to stderr and
exits 1:

```
[seams] ERROR: the records ledger is not valid schema-v1 JSONL: <ledger path relative to root>
  <findings, capped>
Lifecycle state cannot be derived from an unreadable ledger, so this command refuses rather than guess.
Diagnose: seams ledger check   —   seams never repairs the ledger; restore it from version control or from ~/.seams/archive.
```

It must never print a record count. Criterion 3 forbids counting a malformed
ledger, and a count next to a refusal reads as a partial conclusion.

### `bin/seams.sh` — `load_ledger` and `ledger_invalidate`

Advances criterion 3.

`load_ledger` calls `ledger_require_valid "$root"` before it touches the file.
Its existing TSV expression is unchanged, so `LEDGER_TSV` bytes for a valid
ledger are identical. The `|| true` on the yq call is removed: a non-zero yq exit
is now fatal with `die "failed to read the records ledger: <path>"`, and
`LEDGER_TSV` is left empty. Those are two independent barriers against the prefix
leak — the guard rejects the file, and the reader refuses to cache a partial
parse even if a future edit bypasses the guard.

`ledger_invalidate` additionally clears `LEDGER_VALID_FOR`, alongside the caches
it already clears. `record_append` calls it after every append, so a later read in
the same invocation re-validates the file the append just extended.

### `bin/seams.sh` — guard call sites

Advances criteria 4 and 5. Each call is `ledger_require_valid "$root"` in the main
shell, never inside a command substitution.

| Function | Position | Reason it needs an explicit call |
| --- | --- | --- |
| `run_state` | after `load_toml`, before the phase branch | the `needs_master_plan` path returns without ever calling `artifact_stage`; `--expect` must not assert a stage |
| `cmd_progress` | after the artifact-folder `die`, before `load_ledger` | preserves the existing usage error's precedence |
| `cmd_info` | after the artifact-folder `die` | covers `--mermaid`, which shares the entry |
| `cmd_diff` | inside the seam-id branch only | `seams diff <ref>` is a plain `git show` and reads no ledger |
| `cmd_summary` | after the artifact-folder `die` | same precedence rule |
| `cmd_record` | immediately before `artifact_stage "$root" "$rel"` | makes criterion 5's precedence visible in the source instead of implied by `artifact_stage`'s internals |
| `cmd_record_show` | after `resolve_artifact_rel` | never calls `load_ledger` |
| `cmd_feedback` | after `resolve_artifact_rel` | never calls `load_ledger` |
| `cmd_matter` | in the `--check` branch, before the per-file loop | its slot-snapshot lint reads the ledger through a command substitution and would print `ok` fail-open |

`cmd_matter --check` is beyond criterion 4's enumeration and is included because it
prints an `ok` verdict derived from `slot_row` ledger snapshots. Commands that
reach `load_ledger` only through a main-shell call — `cmd_set done true` via
`all_non_superseded_seams_complete`, `cmd_author`, `cmd_route` — inherit the guard
from `load_ledger` and get no new call.

`cmd_record`'s ordering after this change: argument parsing, `--show` exclusivity,
required-argument check, `--target` validation, session-done check, path
canonicalization, placement check, `validate_record_artifact`, artifact-kind check,
**guard**, `artifact_stage`. The `--details -` stdin read and `record_append` both
sit after `artifact_stage` and are unreachable once the guard fires, so an invalid
ledger is rejected without consuming stdin and without appending a byte.

### `bin/seams.sh` — `cmd_ledger` and dispatch

Advances criterion 1.

`cmd_ledger <subcommand>` accepts `check` and nothing else. Any other or missing
subcommand is `die "usage: seams ledger check"`. It takes no positional path and
no options beyond the global flags the top-level parser already strips.

`cmd_ledger` calls `ledger_validate` and `ledger_record_count` directly and never
calls `ledger_require_valid`. Routing the diagnosis command through the guard
would make it refuse in exactly the case it exists to explain.

It resolves the path with `records_ledger` and dies with
`no issue configured; run 'seams setup' first` when that is empty, matching
`record_append`'s wording. It creates nothing: no `mkdir -p` of the `records/`
directory, no `touch` of the ledger. Its only side effect is the universal usage
log row `log_invocation` appends to `.seams/commands.jsonl`, which every command
writes.

Valid, exit 0:

```
ledger:  .seams/<issue>/records/ledger.jsonl
records: <physical row count>
schema:  v1
```

Missing or zero-byte, exit 0, with `(not created yet)` or `(empty)` appended to
the `ledger:` line and `records: 0`.

Invalid, exit 1: the refusal block from `ledger_require_valid`'s renderer on
stderr with the first line reading `invalid records ledger: <path>`, and nothing
on stdout. Both surfaces share one finding renderer so the diagnosis an operator
reads from the guard and from the command are the same text.

Dispatch changes, both required:

- Add `ledger) shift; cmd_ledger "$@" ;;` to the main `case "$cmd"` **before**
  `*) route_entry "$@"`. Without it, `seams ledger check` is treated as intake.
- Add `ledger` to the quiet-banner `case` alongside `matter` and `record`, so
  stdout stays parseable.

### `bin/seams.sh` — help text

`usage()` gains one line, `ledger    validate the records ledger (read-only: seams ledger check)`.
`usage_full()` gains a `seams ledger check` entry stating that it validates the
session's records ledger, prints the physical record count, and never repairs.

### `tests/seams-ledger-scenarios.sh` (new)

Advances criterion 7. `tests/run-all-scenarios.sh` globs `tests/seams-*-scenarios.sh`,
so the new suite is discovered without editing the runner. It is a new suite rather
than an extension of `tests/seams-record-scenarios.sh` because it needs neither that
suite's global `SEAMS_PR_VERIFY=off` nor its `gh` stub, and that suite is already
1305 lines.

### `docs/running-a-session.md`

Advances criterion 7. Extend the existing "Restart-Safe, Evidence-Backed Records"
section with the ledger-integrity contract and the recovery boundary. Content to
pin: the ledger must be compatible schema-v1 JSONL; a missing or zero-byte ledger
is valid initial state; `seams ledger check` diagnoses and reports the physical
record count; every lifecycle read and `seams record` refuse while the file is
invalid; the CLI never repairs, truncates, or rewrites the ledger; because the
ledger is append-only, an interrupted append leaves a torn final row, and the
operator's repair is to restore from version control or from the
`~/.seams/archive/<repo>/<issue>-<timestamp>/` copy that `seams cleanup` writes;
`seams cleanup` reads no ledger and therefore still archives a damaged one.

### `CHANGELOG.md`

One `### Added` entry under `[Unreleased]` naming `seams ledger check` and the
fail-closed read contract. `VERSION` is not bumped here — AGENTS.md defines a
release as one commit carrying the version bump, the dated changelog section, and
regenerated checksums together.

### `checksums.txt`

`bin/seams.sh` is manifest entry 1, and `tests/seams-install-scenarios.sh`
scenario 2 proves that a `bin/seams.sh` whose bytes disagree with `checksums.txt`
aborts a remote install. Regenerate it in every slot that edits `bin/seams.sh`,
which is `c1` and `c2`, with:

```
SEAMS_HOME="$(mktemp -d)" SEAMS_BIN_DIR="$(mktemp -d)" SEAMS_SKIP_ROUTER_BUILD=1 ./install.sh
```

The temporary `SEAMS_HOME` keeps the real install untouched while the local-clone
path regenerates `manifest.txt` and `checksums.txt` in the checkout.
`bin/gen-manifest.sh` derives `manifest.txt` from `bin`, `router`, `template`, and
`build`, and this seam adds no file under those, so `manifest.txt` must come back
unchanged. Decision rule for the implementer: after the run, `git status --porcelain`
may show only this seam's own files plus `checksums.txt`. If `build/` or
`manifest.txt` also changed, stop — that is pre-existing drift, out of this seam's
scope, and belongs in the report as a finding rather than in this diff.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Schema-v1 validator plus the read-only `seams ledger check` command and its parser-contract scenarios | `bin/seams.sh` (`ledger_record_count`, `ledger_validate`, `ledger_first_bad_row`, `cmd_ledger`, dispatch, quiet-banner list, `usage`, `usage_full`), `tests/seams-ledger-scenarios.sh`, `checksums.txt` | `bash tests/seams-ledger-scenarios.sh` |
| c2 | Fail-closed guard on every ledger-backed read and on `seams record`, with the malformed-ledger scenarios | `bin/seams.sh` (`ledger_require_valid`, `load_ledger`, `ledger_invalidate`, `run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record`, `cmd_record_show`, `cmd_feedback`, `cmd_matter`), `tests/seams-ledger-scenarios.sh`, `checksums.txt` | `bash tests/run-all-scenarios.sh` |
| c3 | Operator diagnosis and recovery documentation plus the changelog entry | `docs/running-a-session.md`, `CHANGELOG.md` | `bash tests/run-all-scenarios.sh` |

`c1` is shippable on its own: the new command works and no existing behavior
changes. `c2` is where every read surface changes, which keeps the byte-identity
evidence for criterion 6 in one reviewable commit. `c3` is the report-owned final
commit and touches no shipped file.

## Production Deploy Safety

No service deploys. SEAMS ships through `install.sh`, in local-clone mode from a
checkout and in remote mode by downloading `manifest.txt` files and verifying them
against the committed `checksums.txt`. The merge-safety condition is that the final
commit carries a `checksums.txt` matching its `bin/seams.sh`; a mismatch makes
every remote install abort, as `tests/seams-install-scenarios.sh` scenario 2
asserts. `merge_strategy` is Independent to main per **Branching Strategy**, since
`depends_on` is empty.

There is no data migration. The guard reads stored ledgers and never writes them,
and every ledger written by the current `record_append` satisfies the contract by
construction. The upgrade risk is not corruption but rejection of a healthy
historical ledger; that is Risk R1 below.

## Test Plan

New suite `tests/seams-ledger-scenarios.sh`, hermetic, one temporary git
repository per scenario, following the `make_repo` pattern in
`tests/seams-slot-scenarios.sh`. Scenario names and expected outcomes:

Landing in `c1`:

- `scenario_check_initial_states` — a session with no `records/` directory, and a
  session with a zero-byte ledger. Both exit 0, print `records: 0`, and leave the
  filesystem unchanged; assert the `records/` directory is still absent afterward.
- `scenario_check_valid_counts_physical_rows` — a ledger built by real `seams record`
  calls. Exit 0, and the printed count equals `awk 'END{print NR}'` over the file.
- `scenario_check_rejects_each_defect` — table-driven, one crafted ledger per row:
  blank physical row; whitespace-only row; `[1,2]`; `"a string"`; `null`;
  `schema_version: 2`; `schema_version: "1"`; missing `artifact`; empty-string
  `outcome`; numeric `record`; `target` as a number; truncated JSON on the last
  row; truncated JSON in the middle with valid rows after it. Each exits 1, names
  the correct physical row, emits the exact finding string, and prints no
  `records:` line.
- `scenario_check_accepts_historical_shapes` — exit 0 for rows with no `evidence`,
  `evidence_digest`, or `details` keys at all; rows with `target: null` and
  `sha: null`; rows carrying `slot` and `slot_row`; a row with an unknown extra
  key; a `slot` value not matching the `c<k>` form.
- `scenario_check_finding_cap` — a ledger with fifteen blank rows prints ten
  findings and the `… 5 more finding(s) not shown` tail.
- `scenario_parser_contract_direct` — `SEAMS_SOURCE_ONLY=1 source bin/seams.sh`,
  then call `ledger_validate` and `ledger_record_count` on fixture files, following
  the `run_parser` pattern already in `tests/seams-slot-scenarios.sh`. Asserts exact
  finding strings and return codes, silence plus rc 0 on the valid, missing, and
  zero-byte inputs, a count of 1 for a single row with no trailing newline, and the
  first-bad-row result for a malformed row late in a long file.

Landing in `c2`:

- `scenario_reads_fail_closed` — build a healthy session through plan approval and
  a slot commit, capture each surface's output, then append one malformed row. For
  each of `state`, `state --expect <the stage captured before corruption>`,
  `progress`, `info 0001`, `diff 0001`, `summary 0001`, `record --show <plan>`,
  `feedback <plan>`, and `matter --check <plan>`: exit is non-zero, the diagnostic
  names the ledger path and points at `seams ledger check`, and the output contains
  none of the pre-corruption conclusions — no `stage:` line, no `approved`, no
  `records: <n>`, no commit SHA, no `No review rounds recorded.`. This is the
  regression test for the cached valid prefix.
- `scenario_record_precedence_and_no_write` — against a malformed ledger:
  `seams record` with an unknown option, with no `--source`, and with
  `--target bogus` each fail with the existing argument error and never mention the
  ledger; a fully well-formed `seams record ... --outcome approved --source agent-session:x`
  exits 1 with the ledger diagnostic, the ledger's bytes are byte-identical
  afterward, and `git status --porcelain` is unchanged; and
  `seams record <plan> --outcome changes_requested --target report --details - --source agent-session:x`
  with data piped on stdin exits 1 with the ledger diagnostic while the piped bytes
  remain readable by a subsequent reader on the same stdin, proving the input was
  not consumed.
- `scenario_cleanup_survives_invalid_ledger` — `seams cleanup` on a session with a
  malformed ledger still archives `.seams/`, including the damaged file. This pins
  the recovery boundary the documentation states.

Existing suites run unchanged and are not regenerated:

- `tests/seams-record-scenarios.sh` — the full record lifecycle.
- `tests/seams-slot-scenarios.sh` — includes `scenario_read_surfaces_byte_identical`,
  which compares `state`, `progress`, `info`, `record --show`, and `diff` against
  `tests/expected/read-surfaces-*.txt` for both the legacy and the explicit
  one-slot shape. `READ_SURFACES_REGEN` must stay unset. Regenerating these goldens
  would destroy criterion 6's evidence, so a diff in them is a defect in this seam,
  never a golden to refresh.

Verification commands, run from the repository root:

```
bash tests/seams-ledger-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
shellcheck -S error bin/seams.sh tests/seams-ledger-scenarios.sh
git diff --check && git diff --cached --check
```

`shellcheck -S error` is the right severity: the repository is clean at that level
for `bin/seams.sh` and every file in `tests/` today, while the default severity
carries pre-existing SC2155, SC2128, and SC1010 warnings that this seam neither
introduces nor should be asked to fix.

Slow-path verification is not recommended. `tests/run-all-scenarios.sh` is the full
suite for this repository, it covers every affected surface, and there is no
separate integration tier.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| R1 — a real historical ledger contains rows this validator rejects | A healthy in-flight session becomes unusable on upgrade; every read and every record refuses | Agent must confirm with user | Addressed: required set is the minimal routable triple plus `schema_version` (D3); `seams cleanup` reads no ledger, so an operator is never trapped; the resolution rule is to widen the accept set in a follow-up seam and never to add a repair path (D4) |
| R2 — the guard changes a valid-ledger output byte | Existing goldens fail, or agents parsing `seams state` break silently | Agent must check instructions | Addressed: `load_ledger`'s TSV expression is untouched, the guard prints nothing on success, and `scenario_read_surfaces_byte_identical` is re-run with `READ_SURFACES_REGEN` unset |
| R3 — a guard placed inside a command substitution is silently swallowed | A read surface still answers from a truncated ledger; the seam appears done and is not | Agent must check instructions | Addressed: every call site in the table is in the main shell, D1 and D2 record why, and `scenario_reads_fail_closed` exercises all nine surfaces rather than trusting placement |
| R4 — blank rows shift yq document indices so a finding names the wrong row | An operator edits or restores the wrong line while trying to recover | Agent may decide | Addressed: framing runs first and short-circuits, which makes document index equal physical row; `scenario_check_rejects_each_defect` asserts row numbers for defects placed after valid rows |
| R5 — `seams record` rejects an invalid ledger only after consuming stdin or appending | Feedback text is lost on a restart, or a partial record extends an already-broken file | Agent must check instructions | Addressed: the guard precedes `artifact_stage`, which precedes both the `--details -` read and `record_append`; `scenario_record_precedence_and_no_write` asserts stdin is still readable and the file is byte-identical |
| R6 — `./install.sh` re-renders `build/` and pulls unrelated drift into the diff | The seam's diff stops matching its plan and the report's changed-files list | Agent may decide | Addressed: the decision rule under `checksums.txt` requires the implementer to stop and report drift rather than absorb it |
| R7 — the bisection localizer is slow or wrong on a very large damaged ledger | A recovery diagnosis takes noticeably long or names the wrong row | Agent may decide | Addressed: bisection is about ten forks per thousand rows, runs only after the parse has already failed, and `scenario_parser_contract_direct` asserts the located row in a long file |

## Dependencies

- `docs/plans/2026-08-01-ledger-integrity.md` does not exist in this checkout. It
  must be written, recorded with `seams set plan docs/plans/2026-08-01-ledger-integrity.md`,
  reviewer-approved, human-approved, committed, and its base PR handoff recorded
  before `seams state` reaches `phase: seams_in_progress` — `run_state` holds the
  session in `needs_master_plan` or `base_pr` until then, so no record on this plan
  is reachable earlier.
- `yq` on `PATH`. The CLI already requires it, and the validator relies on `yq ea`
  being all-or-nothing across a multi-document JSONL input, verified against
  v4.53.2.
- `shellcheck` on `PATH` for the verification command above.
</content>
</invoke>
