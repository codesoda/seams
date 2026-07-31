---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** — behavior change: commands that previously succeeded on a corrupt ledger now exit 1 instead of deriving lifecycle state from a truncated prefix."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-LED-001-fail-closed-ledger"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "The records ledger is the only durable source of workflow truth, and every reader currently swallows its parse errors. `load_ledger` (bin/seams.sh:1158), `cmd_record_show` (bin/seams.sh:2120), and `cmd_feedback` (bin/seams.sh:1228) each discard the yq exit code, so a truncated or hand-edited ledger presents as a shorter but clean history. This seam adds one validating parse in front of every consumer plus a read-only `seams ledger check`, so corruption becomes a refusal instead of a fabricated lifecycle."
summary: "Add a read-only `seams ledger check` and make every ledger-backed read and `seams record` refuse to proceed when the ledger is not compatible schema-v1 JSONL."
key_points:
  - "One cached validating scan (`ledger_scan`) gates `load_ledger`, `run_state`, `cmd_feedback`, and `cmd_record_show`; no reader keeps its own tolerance."
  - "Parsing is all-or-nothing: `yq ea` emits nothing on a parse error, and the TSV load is published only after the scan passes."
  - "Missing and zero-byte ledgers stay valid initial state; the new command diagnoses and never writes."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - CHANGELOG.md
  - checksums.txt
risk_flags: ["behavior_change", "new_fail_closed_surface"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

A damaged workflow ledger currently reads as a short but healthy one, so a
session can be told it is at an earlier step than it really reached. This seam
makes every command that reads workflow history refuse to answer when the
history file is not intact, and adds a read-only command that says exactly
which line is wrong. Missing and empty history stays normal for a new session.
It matters now because the ledger is the only durable record of approvals and
commits, so a silent truncation can re-run an approved gate or lose a recorded
commit. Operators see one new command, `seams ledger check`, and see the
lifecycle commands exit with an error instead of a plausible wrong answer.

Tier 3 detail. The behavior change is that `seams state`, `state --expect`,
`progress`, `info`, `diff`, `summary`, `record --show`, `feedback`, and `seams
record` exit 1 on a ledger that today yields a truncated lifecycle. The one
Proposed Code Changes entry carrying it is `bin/seams.sh` / `ledger_require_valid`
invoked from `load_ledger`. Blast radius: read paths only. No stored data
changes, the ledger file is never written by any new code path, and behavior on
a valid, missing, or zero-byte ledger is unchanged.

## Discovery Summary

Every fail-open site is a discarded exit code, and there are five of them.
`load_ledger` (bin/seams.sh:1150-1160) builds `LEDGER_TSV` with `yq -p json -o
tsv ... 2>/dev/null || true`. `yq` in streaming mode prints rows for the valid
prefix and *then* exits 1, so a malformed row halfway down the file leaves the
prefix in `LEDGER_TSV` and no error anywhere. `cmd_record_show`
(bin/seams.sh:2120) and `cmd_feedback` (bin/seams.sh:1228) substitute `printf
'[]'` on failure, which renders a corrupt ledger as an empty audit.
`latest_record_details` (bin/seams.sh:1173-1176) and `latest_record_evidence`
(bin/seams.sh:1184-1187) end in `|| true` by design because they are
display-only.

`yq ea` behaves differently from streaming `yq` and that difference is the
mechanism this seam relies on. Verified against yq v4.53.2 on a scratch file
outside this checkout: `yq -p json -o tsv '[.a // "-"]'` on a file whose second
row is truncated prints the first row's value and exits 1, while `yq ea -p json
-o json -I0 '[.] | length'` on the same file prints nothing and exits 1. The
eval-all form cannot leak a valid prefix.

Two `yq` tolerances defeat a naive document-count check. A blank physical row is
skipped silently: a three-line file whose middle line is empty reports two
documents and exit 0. A zero-byte file reports one document, because `yq`
materializes a null document; today that means a zero-byte ledger already
produces one junk `LEDGER_TSV` row of dashes, which never matches an artifact
path and so has never been visible.

Every reader reaches the ledger through one of three doors. `progress` calls
`load_ledger` directly (bin/seams.sh:3994). `info`, `summary`, `diff`, and the
in-flight branch of `state` reach it through `artifact_stage` →
`artifact_lifecycle` → `load_ledger` (bin/seams.sh:1301). `record --show` and
`feedback` bypass the TSV cache entirely and read the JSONL with `yq ea`. One
gate inside `load_ledger` therefore covers two of the three doors.

`run_state` has a bypass. When `seams.toml` carries `done = true` it sets
`phase=finished` at bin/seams.sh:3744 and never touches the ledger, so `seams
state` would still print a lifecycle conclusion over a corrupt ledger. It needs
its own explicit gate.

`seams` dispatches unknown first arguments to `route_entry` (bin/seams.sh:5168),
which sends non-URL text to `intake_spike`. Without a dispatch entry, `seams
ledger check` would not fail — it would start a spike session and create files.
The dispatch case at bin/seams.sh:5231 and the quiet-banner case at
bin/seams.sh:5227 both need the new verb.

The writer is a single expression, `record_append` (bin/seams.sh:2094-2103). It
emits `schema_version: 1` plus `issue`, `artifact`, `digest`, `record`, `role`,
`outcome`, `source`, `recorded_at` as strings; `target`, `sha`, `details`,
`evidence`, `evidence_digest` as string-or-null; and `slot` with `slot_row` only
when a slot is supplied. It uses `-I0`, so one record is always exactly one
physical line. `docs/plans/2026-07-20-capability-routing-and-router-cli.md:927`
documents the earlier row as `{schema_version, issue, artifact, digest, record,
role, outcome, target, source, sha, recorded_at}` — `details`, `evidence`,
`evidence_digest`, `slot`, and `slot_row` are later additions. That is the
additive history the validator must accept.

The read-surface goldens are byte-compared including stderr. `capture_cmd`
(tests/seams-slot-scenarios.sh:23-28) redirects `2>&1` into the compared file,
so any new diagnostic on a valid ledger breaks
`scenario_read_surfaces_byte_identical`. The validator must be silent on success.

`/.seams/` is git-locally-excluded (bin/seams.sh:947), so the ledger is not in
git and cannot be recovered with `git checkout`. The only copy `seams` ever
makes is the `seams cleanup` archive at `~/.seams/archive/<repo>/<issue>-<ts>/`
(bin/seams.sh:4680-4689). Recovery guidance must say that.

## Seam Boundary

- **Smallest slice now**: add `ledger_scan` / `ledger_require_valid` / `cmd_ledger`
  to `bin/seams.sh`, gate the four entry doors, register the `ledger` verb, add
  `tests/seams-ledger-scenarios.sh`, and document diagnosis and recovery in
  `docs/running-a-session.md` and `CHANGELOG.md`. Three commits per Planned
  Commits.
- **Checklist coverage**: LED-001, in full.
- **Explicit non-scope**: no repair, migration, or rewrite path for a damaged
  ledger; no ledger backup or rotation; no validation of `routes.jsonl`,
  `usage.jsonl`, or `commands.jsonl`, which are observability logs and never
  feed lifecycle derivation; no change to `template/shared/context-commands.md`
  or any agent prompt, which would fan out into `build/` regeneration for a
  command whose own error message already carries the remediation; no lifecycle
  consistency checking such as slot pairing, which `slot_snapshot_findings`
  (bin/seams.sh:1551) already owns.
- **Why this is not smaller**: the parser alone changes nothing observable, and
  the gate alone has nothing to call. A plan-only or parser-only seam would ship
  a fail-open CLI at every intermediate commit, which is the defect being fixed.
  The three declared slots are the smallest split that keeps each commit green.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers**, Tier 3 — "Behavior / Schema Change ...
  resolution logic changes". The durable stage that `seams state` resolves is
  the input to every routing decision the coordinator makes, and this seam
  changes that resolution from "derive from whatever parsed" to "refuse". A
  command that exits 0 today exits 1 after this seam on the same bytes.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, and that approval covers the declared three-slot list.
  After implementation: report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication. Intermediate slots `c1`
  and `c2` are recorded on this plan with `committing --slot c<k> --source
  agent-session:<id>` then `committed --slot c<k> --source commit:<sha>
  --evidence <run-id>`.
- **Risk alignment**: the dominant risk in the matrix is a validator stricter
  than some historical row, which would make an existing session unreadable
  rather than merely stricter. That is a human-visible failure mode on live
  operator state, which is what the Tier 3 gate exists to catch. The tier is not
  inflated by bundling: every change here serves the one checklist item.

## Design Decisions

### 1. Where the gate lives

- **Options considered**: (a) call a validator at the top of each of the eight
  public commands; (b) validate inside `records_ledger` (bin/seams.sh:1112);
  (c) validate inside `load_ledger`, plus explicit calls in the three places
  that bypass it.
- **Approach chosen**: (c). `ledger_require_valid` is called first in
  `load_ledger`, and explicitly in `run_state`, `cmd_feedback`, and
  `cmd_record_show`.
- **Rationale**: (a) misses internal consumers that are not public commands —
  `cmd_route` reads `LEDGER_TSV` for prior-failure counts at
  bin/seams.sh:3309-3320 — and it rots, because the next reader added to the
  file has to remember the call. (b) is the tightest choke point but wrong in
  kind: `records_ledger` is a pure path builder with no I/O, and `record_append`
  calls it at bin/seams.sh:2097 to construct the append target, so a corrupt
  ledger would be diagnosed inside the write helper rather than at the command's
  front door. (c) puts the gate on the function that already owns reading the
  file, and the three explicit calls are exactly the three doors Discovery
  enumerated.

### 2. Validating parse separate from the TSV load

- **Options considered**: (a) one pass — keep `load_ledger`'s streaming
  expression and just check its exit code; (b) two passes — a validating `yq ea`
  scan, then the existing TSV load unchanged; (c) rewrite `load_ledger` to
  produce the TSV with `yq ea`.
- **Approach chosen**: (b), with `LEDGER_TSV` assigned from a local that is
  published only when the load exits 0, and the `|| true` at bin/seams.sh:1158
  replaced by a fatal error.
- **Rationale**: (a) cannot report *which* row is wrong or *why*, and
  `seams ledger check` must diagnose, not merely reject. (c) risks the
  byte-identical requirement: `yq ea` changes how documents are enumerated, and
  the goldens in `tests/expected/read-surfaces-*.txt` are compared byte for
  byte, so rewriting the expression that feeds every lifecycle read buys nothing
  and risks output drift. (b) leaves the TSV expression untouched, and the
  capture-then-publish discipline plus the fatal error make the second pass
  incapable of leaking a prefix even if the two expressions ever disagree.

### 3. All-or-nothing enforcement mechanism

- **Options considered**: (a) parse row by row in bash and stop at the first
  bad row; (b) one `yq ea` pass over the whole file; (c) `jq`.
- **Approach chosen**: (b).
- **Rationale**: (a) cannot validate JSON — bash can see that a line starts with
  `{`, not that it is well-formed. (c) adds a dependency the project does not
  have; `yq` is the assumed tool everywhere, and `tests/seams-record-scenarios.sh:12`
  hard-requires it. (b) is also the only option that is structurally
  all-or-nothing: `yq ea` produced no stdout at all on a truncated file in the
  Discovery probe, so there is no prefix to discard.

### 4. Detecting blank and multi-line physical rows

- **Options considered**: (a) grep for whitespace-only lines only; (b) compare
  the physical row count to the parsed document count; (c) both, in a fixed
  order.
- **Approach chosen**: (c). First `grep -n '^[[:space:]]*$'` for the first
  blank row, then the parse, then `physical rows == parsed documents`.
- **Rationale**: (a) alone misses a pretty-printed multi-line object, which
  `yq` accepts and the `-I0` writer can never produce. (b) alone detects the
  blank row but cannot name it, and naming the row is the entire value of the
  diagnostic. The count equality is also what makes the reported row numbers
  trustworthy: document index equals physical row number only once the counts
  match, so every later diagnostic can quote a real line number.

### 5. Which fields are required

- **Options considered**: (a) require every field `record_append` writes today;
  (b) require only `schema_version`; (c) require `schema_version` plus the four
  fields every reader keys on, and type-check the rest when present.
- **Approach chosen**: (c). Required: `schema_version` equal to the integer 1,
  and `artifact`, `record`, `outcome`, `source` as non-empty strings. Everything
  else is optional and checked only if present.
- **Rationale**: (a) rejects the documented earlier row shape at
  `docs/plans/2026-07-20-capability-routing-and-router-cli.md:927`, which has no
  `details`, `evidence`, `evidence_digest`, `slot`, or `slot_row` — that is
  exactly the additive history the acceptance criteria require accepting. (b) is
  too weak: an empty or missing `artifact` silently removes a record from the
  history of every artifact, because `artifact_record_rows`
  (bin/seams.sh:1251-1259) selects rows by exact path match, and an invisible
  lifecycle hole is the failure this seam exists to prevent. (c) requires
  precisely the columns that steer derivation — `artifact` selects,
  `record` and `outcome` drive the reduction in `artifact_lifecycle`
  (bin/seams.sh:1310+), `source` is the evidence the audit displays.
  `digest` stays optional because its absence degrades safely: `lc_current`
  (bin/seams.sh:1351) treats an unmatched digest as stale and routes the
  artifact back to review.

### 6. Command surface and exit codes

- **Options considered**: (a) graded exit codes like `cmd_ci_watch`, which uses
  0/1/2/3; (b) `matter --check` semantics — exit 0 clean, exit 1 on findings,
  `die` for usage errors.
- **Approach chosen**: (b), a `ledger` verb with the single subcommand `check`.
- **Rationale**: `ledger check` is the direct sibling of `matter --check` — a
  read-only lint over a single artifact class with one failure mode — while
  `ci-watch` grades codes because it has three genuinely distinguishable
  terminal outcomes (green, failing, timeout). A caller distinguishes usage
  error from invalid ledger by the printed report, which is stable and pinned
  below. `check` is a subcommand rather than `seams ledger --check` so the verb
  has room for later read-only subcommands without a flag-shaped API.

### 7. Test suite placement

- **Options considered**: (a) extend `tests/seams-record-scenarios.sh`;
  (b) a new `tests/seams-ledger-scenarios.sh`.
- **Approach chosen**: (b).
- **Rationale**: `tests/run-all-scenarios.sh:6` discovers suites by the glob
  `tests/seams-*-scenarios.sh`, so a new file needs no runner edit. The record
  suite is 1305 lines and its helpers build only well-formed ledgers through
  `seams record`; corrupt-ledger scenarios need fixture builders that write
  ledger bytes directly, which is a different helper set. Duplicating `make_repo`
  is the established house pattern — `tests/seams-slot-scenarios.sh` already
  carries its own copy.

## Proposed Code Changes

### `bin/seams.sh` — validator (advances LED-001)

New functions in the `── Durable records ledger ──` block, immediately after
`records_ledger` (bin/seams.sh:1112) and before `digest_preload`.

```
ledger_scan <root>            # cached; always returns 0; sets the globals below
ledger_require_valid <root>   # calls ledger_scan; dies with the diagnosis when invalid
```

`ledger_scan` sets, and is the only writer of:

| Global | Meaning |
| --- | --- |
| `LEDGER_SCAN_FOR` | root the cached verdict belongs to |
| `LEDGER_SCAN_OK` | `1` valid, `0` invalid |
| `LEDGER_RECORDS` | physical record count when valid; empty string when invalid |
| `LEDGER_SCAN_ROW` | 1-based physical row of the first failure; empty when unknown |
| `LEDGER_SCAN_REASON` | one pinned reason string; empty when valid |
| `LEDGER_SCAN_PATH` | project-relative ledger path; empty when no issue is configured |

Fixed check order. The verdict never depends on this order; only which failure
is reported does.

1. `records_ledger "$root"` empty, or the file absent → valid, `LEDGER_RECORDS=0`.
2. Physical rows via `grep -c '' "$lf"`; zero → valid, `LEDGER_RECORDS=0`, and
   no `yq` runs. This is the zero-byte case, and skipping `yq` is what keeps the
   null-document artifact out of the count.
3. First whitespace-only row via `grep -n '^[[:space:]]*$'` → invalid, reason
   `blank physical row`.
4. One `yq ea -p json` pass over the whole file. Non-zero exit → invalid, reason
   `malformed JSON`, row empty.
5. Parsed document count ≠ physical row count → invalid, reason
   `row layout is not one record per line`.
6. Per-document predicate below, lowest document index first. The index is the
   physical row number because step 5 passed.
7. Otherwise valid, `LEDGER_RECORDS` = physical row count.

Schema-v1 record predicate, applied per document:

| Key | Presence | Accepted |
| --- | --- | --- |
| `schema_version` | required | integer `1` |
| `artifact`, `record`, `outcome`, `source` | required | non-empty string |
| `issue`, `digest`, `role`, `recorded_at` | optional | string |
| `target`, `sha`, `details`, `evidence`, `evidence_digest` | optional | string or null |
| `slot`, `slot_row` | optional, independently | string |
| any other key | optional | any value |

Top-level value that is not a map → reason `non-object value`.
`schema_version` present and not `1` → reason `unsupported schema version <v>`.
Required key absent → `missing core field <key>`. Required or optional key of
the wrong type → `core field <key> is <actual>, expected <expected>`.

`ledger_require_valid` prints to stderr and exits 1:

```
[seams] ERROR: records ledger is not compatible schema-v1 JSONL — refusing to derive lifecycle state
  ledger: <rel-path>
  row <n>: <reason>
  diagnose: seams ledger check
```

The `row <n>:` line is omitted when `LEDGER_SCAN_ROW` is empty. Nothing is
printed on the valid path, which is what keeps
`tests/expected/read-surfaces-*.txt` byte-identical.

`ledger_invalidate` (bin/seams.sh:1161) gains `LEDGER_SCAN_FOR=""` so the cached
verdict and count are re-derived after `record_append`.

### `bin/seams.sh` — gating (advances LED-001)

- `load_ledger` (bin/seams.sh:1150): `ledger_require_valid "$root"` becomes the
  first statement, before the `LEDGER_LOADED_FOR` early return. The scan's own
  cache makes the repeat cost a variable comparison.
- `load_ledger`: the TSV `yq` result is assigned to a local; `LEDGER_TSV` is set
  only when that `yq` exits 0. The `|| true` at bin/seams.sh:1158 becomes
  `|| die "records ledger became unreadable after validation: <rel-path>"`.
- `load_ledger`: when `LEDGER_RECORDS` is 0, return with `LEDGER_TSV` empty
  without running `yq`. This removes the null-document dash row a zero-byte
  ledger produces today. No output changes, because that row matched no artifact
  path.
- `run_state` (bin/seams.sh:3709): `ledger_require_valid "$root"` immediately
  after `dir=""; [[ -n "$issue" ]] && dir="$root/.seams/$issue"` (bin/seams.sh:3743)
  and before the phase cascade. This covers the `done = true` branch that never
  reaches `artifact_stage`, and it precedes the `--expect` comparison at
  bin/seams.sh:3857, so `state --expect <stage>` fails on a corrupt ledger
  instead of asserting against a fabricated stage.
- `cmd_feedback` (bin/seams.sh:1208): `ledger_require_valid "$root"` after `lf`
  is resolved, before the `rounds` capture at bin/seams.sh:1226. The existing
  "No records ledger yet" branch for an absent file is unchanged.
- `cmd_record_show` (bin/seams.sh:2112): same placement, before the `recs`
  capture at bin/seams.sh:2120. The existing "No records ledger yet." branch is
  unchanged.
- `cmd_record` (bin/seams.sh:2164): no new call. It reaches `artifact_stage` at
  bin/seams.sh:2231, which gates through `load_ledger`. That placement satisfies
  the required precedence for free: the usage check (bin/seams.sh:2184), the
  `--target` check (bin/seams.sh:2185), the done check, `canonical_regular_file`,
  the placement checks, and `validate_record_artifact` all run first, and the
  `--details -` stdin read at bin/seams.sh:2470 and `record_append` both run
  later. Nothing is consumed and nothing is written.

Consequence to accept deliberately: `seams route` and `seams usage` also read
`LEDGER_TSV` (bin/seams.sh:3309) and therefore fail closed too. A routing
decision computed from prior-failure counts on a corrupt ledger is a lifecycle
conclusion, so refusing is correct even though those commands are outside the
checklist item's enumeration.

### `bin/seams.sh` — `seams ledger check` (advances LED-001)

`cmd_ledger` is added immediately after `cmd_record_show` (bin/seams.sh:2160),
next to the other read-only ledger surface.

Argument contract: the single subcommand `check`; `--agent <type>` accepted and
ignored, matching `cmd_feedback` (bin/seams.sh:1211); any other token or a
missing subcommand → `die "usage: seams ledger check"`. No issue configured →
`die "no issue configured; run 'seams setup' first"`, reusing the exact wording
at bin/seams.sh:2097. That is distinct from a configured session whose ledger
file does not exist yet, which is valid initial state.

It calls `ledger_scan` directly rather than `ledger_require_valid`, because it
must print a report on the failing path rather than a one-line refusal.

Output contract, stdout only, mirroring the `records: … ledger: …` vocabulary of
`cmd_record_show` (bin/seams.sh:2122):

```
# Ledger check — .seams/<issue>/records/ledger.jsonl

records: 12
ok
```

Absent file substitutes `ledger: absent — valid initial state` above `ok`;
zero-byte substitutes `ledger: empty — valid initial state`. Both exit 0.
Invalid exits 1 with:

```
# Ledger check — .seams/<issue>/records/ledger.jsonl

records: unknown — parsing is all-or-nothing, so no partial count is derived
FAIL row 7: unsupported schema version 2
recovery: this file is untracked, so restore it from ~/.seams/archive/<repo>/<issue>-<ts>/ or repair row 7 by hand; seams never rewrites the ledger
```

`FAIL row <n>:` collapses to `FAIL:` when the row is unknown. The command
performs no `mkdir`, creates no file, writes nothing to `records/ledger.jsonl`,
and runs no git command. The pre-existing per-invocation append to
`.seams/commands.jsonl` by `log_invocation` (bin/seams.sh:242-254) applies to
`ledger` exactly as it applies to `state` and `matter`, and is not changed here.

### `bin/seams.sh` — dispatch and help (advances LED-001)

- Quiet-banner case (bin/seams.sh:5227): add `ledger` to the machine-facing
  list, so stdout stays clean to parse.
- Dispatch case (bin/seams.sh:5231): add `ledger) shift; cmd_ledger "$@" ;;`
  before the `*) route_entry "$@"` catch-all. Without this entry `seams ledger
  check` falls through to `intake_spike` and creates a session — a read-only
  diagnostic that provisions infrastructure is the worst possible failure here.
- `usage` (bin/seams.sh:270): one index line, `ledger    check the records
  ledger parses as schema-v1 JSONL (read-only)`.
- `usage_full` (bin/seams.sh:304): the same verb with the exit-code contract and
  the statement that it never repairs.

### `tests/seams-ledger-scenarios.sh` — new suite (advances LED-001)

New executable suite, discovered by the `tests/seams-*-scenarios.sh` glob at
tests/run-all-scenarios.sh:6. Helpers: a local `make_repo` modeled on
tests/seams-record-scenarios.sh:88-113, plus `write_ledger <repo> <<<bytes>` that
writes `.seams/<issue>/records/ledger.jsonl` verbatim, and `valid_row` that emits
one schema-v1 record. Fixtures are byte-authored, never produced by `seams
record`, so malformed shapes are reachable.

### `docs/running-a-session.md` — operator documentation (advances LED-001)

New subsection in "Restart-Safe, Evidence-Backed Records", after the paragraph
ending "are not repeated" (docs/running-a-session.md:86). Content: the ledger is
the only lifecycle source and is read all-or-nothing; `seams ledger check` is
the read-only diagnosis and reports the offending row and reason; every
lifecycle read and `seams record` refuse while the ledger is invalid; missing
and empty ledgers are valid initial state; the boundary is explicit — `seams`
diagnoses and never repairs or rewrites the ledger; recovery is restoring the
file, because `/.seams/` is git-locally-excluded (bin/seams.sh:947) and the only
copy `seams` makes is the `seams cleanup` archive under
`~/.seams/archive/<repo>/<issue>-<ts>/`.

### `CHANGELOG.md` — release note (advances LED-001)

One `### Added` entry under the existing empty `[Unreleased]` heading
(CHANGELOG.md:8), naming the new command and the fail-closed behavior change.
No `VERSION` bump: per AGENTS.md a release is its own single commit.

### `checksums.txt` — regenerated

`bin/seams.sh` is manifest line 1 and its digest is checksums.txt line 1, so the
file goes stale the moment this seam edits the CLI. Regenerate by running
`./install.sh` in the final slot and committing the result. `manifest.txt` and
`build/` are expected to be unchanged, because no file under `template/` is
touched; a diff in either means something outside this seam's boundary moved.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Validator, gating at the four doors, `seams ledger check`, dispatch and help | `bin/seams.sh`: `ledger_scan`, `ledger_require_valid`, `cmd_ledger`, `load_ledger`, `ledger_invalidate`, `run_state`, `cmd_feedback`, `cmd_record_show`, dispatch + quiet cases, `usage`, `usage_full` | `bash tests/seams-record-scenarios.sh && bash tests/seams-slot-scenarios.sh` |
| c2 | Hermetic malformed-ledger scenarios and direct parser-contract coverage | `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh` |
| c3 | Operator documentation, changelog entry, regenerated checksums | `docs/running-a-session.md`, `CHANGELOG.md`, `checksums.txt` | `bash tests/run-all-scenarios.sh` |

c1's verification is deliberately the two existing suites: its only externally
visible claim is that valid-ledger behavior and the read-surface goldens are
untouched.

## Production Deploy Safety

No deploy. Per **Branching Strategy** the branch is cut fresh from
`origin/main`, the PR targets `main`, and it is listed in the issue-titled base
PR's nested stack list. Nothing is pushed or published before the Tier 3 report
gate. The shipped surface is `bin/seams.sh` via `install.sh`, so the safety
requirement is that `checksums.txt` is regenerated in the same commit series —
a stale checksum breaks remote installs, per AGENTS.md.

## Test Plan

New scenarios in `tests/seams-ledger-scenarios.sh`, names and expected outcomes:

- `scenario_check_initial_and_valid` — `seams ledger check` on a configured
  session with no ledger file exits 0 and reports `records: 0`; on a zero-byte
  ledger exits 0 and reports `records: 0`; on a ledger of N records written by
  `seams record` exits 0 and reports `records: N`. After each run the ledger
  file is still absent or still byte-identical, and `git status --porcelain` in
  the fixture repo is unchanged.
- `scenario_check_diagnoses_each_rejection` — one invocation per malformed
  fixture, each exiting 1 with the pinned reason and, where a row is knowable,
  the correct row number: blank physical row, top-level JSON string, a record
  with `schema_version: 2`, a record whose `artifact` is an integer, a record
  missing `outcome`, and a file truncated mid-object on its last row.
- `scenario_check_accepts_additive_history` — a ledger whose rows carry only the
  documented earlier field set, with no `details`, `evidence`,
  `evidence_digest`, `slot`, or `slot_row`, exits 0; a row with `target: null`
  and `sha: null` exits 0; a row carrying `slot` and `slot_row` exits 0; a row
  carrying an unknown future key exits 0.
- `scenario_reads_fail_closed` — against one corrupt ledger, each of `state`,
  `state --expect fresh_seam`, `progress`, `info 0001`, `diff 0001`,
  `summary 0001`, `record --show <plan>`, and `feedback <plan>` exits non-zero,
  prints the refusal, and prints no `stage:`, `## Shipped`, or `# Record audit`
  line.
- `scenario_no_valid_prefix_survives` — a ledger whose first three rows are
  valid and whose fourth is truncated: `progress` exits non-zero and its
  combined output contains neither the artifact path nor the commit SHA carried
  by the first three rows. This is the regression test for the streaming-`yq`
  prefix leak.
- `scenario_record_precedence_and_no_side_effects` — with a corrupt ledger,
  `seams record` with no `--outcome` still fails with the usage message and not
  the ledger message; `seams record <artifact> --outcome bogus --target sideways`
  still fails on `--target`; a well-formed `seams record` invocation fails with
  the ledger refusal, the ledger file's bytes are unchanged, and a here-doc piped
  to `--details -` is left unread on stdin.
- `scenario_ledger_verb_is_not_intake` — `seams ledger check` in a session
  creates no `.worktrees` entry and no new `.seams` artifact; `seams ledger` and
  `seams ledger repair` both exit non-zero with the usage line.
- `scenario_parser_contract_direct` — direct parser coverage using the existing
  `SEAMS_SOURCE_ONLY=1 source "$SEAMS"` hook (bin/seams.sh:5190), following the
  `run_parser` pattern at tests/seams-slot-scenarios.sh:154-162. Calls
  `ledger_scan` against each fixture in a subshell and asserts `LEDGER_SCAN_OK`,
  `LEDGER_RECORDS`, `LEDGER_SCAN_ROW`, and `LEDGER_SCAN_REASON` exactly,
  including that `LEDGER_RECORDS` is empty on every rejection.

Existing coverage that must pass unchanged, not regenerated:

- `bash tests/seams-record-scenarios.sh` — all scenarios, unchanged file.
- `bash tests/seams-slot-scenarios.sh` — in particular
  `scenario_read_surfaces_byte_identical`, which byte-compares
  `tests/expected/read-surfaces-{state,progress,info,record-show}-{staged,shipped}.txt`.
  It must be run with `READ_SURFACES_REGEN` unset; regenerating the goldens
  would destroy the evidence the acceptance criteria ask for.

Verification commands, in order:

```
bash -n bin/seams.sh
bash tests/seams-ledger-scenarios.sh
bash tests/run-all-scenarios.sh
```

Slow-path verification is not recommended and there is none to run: this repo
has no build or e2e tier beyond the scenario suites, and
`tests/run-all-scenarios.sh` is the full suite.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The predicate is stricter than some row an older `seams` wrote | An existing live session becomes unreadable on every command, turning a fix into an outage | Agent must confirm with user | Addressed — the required set is `schema_version` plus the four fields readers key on; every later field is optional and null-tolerant, matching the documented earlier shape at `docs/plans/2026-07-20-capability-routing-and-router-cli.md:927` |
| A new diagnostic reaches stdout or stderr on a valid ledger | `scenario_read_surfaces_byte_identical` fails, because `capture_cmd` folds stderr into the compared bytes | Agent must check instructions | Addressed — the validator is silent on the valid path, and c1's verification is the two existing suites |
| The extra `yq` fork slows the coordinator's `seams state` loop | Per-step latency on the hottest command in the workflow | Agent may decide | Addressed — the verdict is cached per root in `LEDGER_SCAN_FOR`, and steps 1 and 2 return before any `yq` runs for a missing or zero-byte ledger |
| `seams route` and `seams usage` fail closed although the checklist item does not name them | A corrupt ledger blocks routing telemetry as well as lifecycle reads | Agent must check instructions | Addressed — deliberate; both derive from `LEDGER_TSV` at bin/seams.sh:3309, and the plan records the consequence rather than carving an exception |
| The `ledger` verb is added to `usage` but not to the dispatch case | `seams ledger check` silently starts a spike session and provisions a worktree | Agent may decide | Addressed — both cases are pinned as one change, and `scenario_ledger_verb_is_not_intake` asserts it |
| An operator reads the refusal as an instruction to hand-edit the ledger back into shape | A repaired-by-hand ledger loses records or breaks digest binding | Agent must confirm with user | Addressed — the check names the row and reason, states that `seams` never rewrites the ledger, and points at the `seams cleanup` archive as the restore source |
| `install.sh` is run and `build/` or `manifest.txt` come back changed | The seam ships an unreviewed prompt or manifest diff under a CLI-only PR | Agent may decide | Addressed — no `template/` file is in scope, so any diff outside `checksums.txt` stops the commit and returns to review |
