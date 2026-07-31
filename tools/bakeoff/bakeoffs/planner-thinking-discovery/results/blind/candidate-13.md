---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 because it changes what every lifecycle read derives from stored records and adds a refusal path to the one mutating command, which is the behavior/data-state category in **Approval Tiers**."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-led-001-ledger-fail-closed"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "A corrupt or truncated records ledger currently reads as a shorter ledger, not as an error: yq streams the valid prefix to stdout and then exits 1, and load_ledger's trailing '|| true' keeps that prefix. Every lifecycle conclusion SEAMS draws — stage, approvals, commits, handoff — can therefore be silently derived from a fragment of the evidence. This seam makes that state unrepresentable and gives the operator one read-only command to diagnose it."
summary: "Adds `seams ledger check` and makes every ledger-backed read and the record write path refuse to proceed unless the whole ledger is valid schema-v1 JSONL."
key_points:
  - "New pure parser contract in bin/seams.sh: ledger_findings / ledger_count / ledger_require, memoized and cleared by ledger_invalidate."
  - "Refusal is all-or-nothing and fires before any lifecycle or audit output is printed; no valid prefix is cached, reduced, displayed, or counted."
  - "Existing valid-ledger behavior is unchanged; tests/expected/read-surfaces-*.txt must pass unregenerated."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
risk_flags:
  - "gates every lifecycle read surface"
  - "new refusal path on seams record"
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

SEAMS keeps every workflow decision — reviewer approvals, human gates, commits,
handoff — in one append-only ledger file per issue. Today, if that file is
damaged, SEAMS reads whatever part of it still parses and reports the result as
if it were the whole truth. This seam makes SEAMS stop and say so instead, and
adds one read-only command that tells the operator exactly what is wrong. Why
now: LED-001 is the integrity floor every later item that trusts recorded
evidence stands on. With a healthy ledger nothing changes; with a damaged one,
`seams state`, `progress`, `info`, `diff`, `summary`, `record --show`,
`feedback`, and `record` all exit non-zero with a diagnostic naming the bad
line, instead of printing a stage.

Tier 3 detail. The risky change: a damaged ledger stops reducing to a lifecycle
stage and becomes an error. Today a truncated ledger yields the stage implied by
its surviving prefix, commonly `fresh_seam`; after this seam it yields exit 1 and
no stage. The Proposed Code Changes entry carrying it is `bin/seams.sh` →
`ledger_require`, called from `load_ledger` and from each public read entry
point. Blast radius: the derived stage, audit, and feedback output of the eight
commands named above, plus `seams record`'s refusal to append. No stored data
changes — this seam never writes to, repairs, truncates, or rewrites
`.seams/<issue>/records/ledger.jsonl`. Out of scope: repair tooling, the agent
prompt surface under `template/`, and the record schema itself.

## Discovery Summary

The corruption path is concrete and verified against `yq` v4.53.2, the parser
`bin/seams.sh` already depends on:

- `load_ledger` runs `yq -p json -o tsv '[...8 fields...]' "$lf" 2>/dev/null
  || true`. On a ledger whose third line is truncated JSON, `yq` prints the TSV
  rows for lines 1-2 to stdout and then exits 1. The `|| true` swallows the
  status, so `LEDGER_TSV` holds a valid prefix, `artifact_lifecycle` reduces it
  into the `LC_*` globals, and every read surface believes it.
- Blanking the prefix is not a fix: an empty `LEDGER_TSV` is indistinguishable
  from "no records", the initial state that routes a seam to `fresh_seam`.
  Corruption must raise, not blank out.
- `yq`'s stream parser is not a JSONL parser. It accepts a pretty-printed
  multi-line object as one document and silently skips blank lines, so a
  whole-file parse can enforce neither one record per physical line nor a
  physical count. On a zero-byte or whitespace-only ledger it emits one all-dash
  row, so `ledger check` must not derive its count from `yq` output.
- `(.absent_field | type)` evaluates to `!!null`, identical to an explicit
  `null`, which is what makes the additive writer contract checkable.

Writer contract, read off `record_append`: every record is one `yq -o json -I0`
object carrying `schema_version` (int `1`), `issue`, `artifact`, `digest`,
`record`, `role`, `outcome`, `target`, `source`, `sha`, `details`, `evidence`,
`evidence_digest`, `recorded_at`, plus the `slot` / `slot_row` pair only when
`--slot` was passed. `target`, `sha`, `details`, `evidence`, and
`evidence_digest` are written as JSON `null` when empty. The ledger shipped with
`schema_version: 1` in the 0.4.0 consolidation (CHANGELOG `[0.4.0]`); the
`evidence*` and `slot*` fields arrived with `seams verify` and commit slots
inside that same version, so an in-the-wild v1 record may lack them.

Four findings that shape the plan:

- `route_entry` is the dispatch default: any unrecognized first token falls
  through to `intake_spike`. `seams ledger check` without a registered `ledger`
  case would start a spike session, not error.
- Not every ledger read goes through `load_ledger`. `latest_record_details`,
  `latest_record_evidence`, `cmd_feedback`, `slot_row_snapshot`,
  `slot_evidence_ref`, and `cmd_record_show` re-read the JSONL directly with
  `yq ea` so multiline `details` survive. `run_state` calls
  `latest_record_details` *after* printing its `## State` block, so a guard
  living only in `load_ledger` cannot satisfy "fails before presenting lifecycle
  conclusions".
- `tests/run-all-scenarios.sh` globs `tests/seams-*-scenarios.sh`, so a new
  suite needs no harness registration.
- `tests/seams-template-guard-scenarios.sh` fails new prose under `template/` or
  `build/` containing `one commit`, `one seam = one PR`, `Staged review before
  commit`, `before commit`, or `never runs verification`. This seam adds no prose
  there; the constraint governs the deferred prompt-surface follow-up.

## Seam Boundary

- **Smallest slice now**: the ledger validity contract, the read-only `seams
  ledger check` command, the refusal gate on every ledger-backed public read and
  on `seams record`, hermetic scenarios, and the operator runbook section.
  Landed as the three declared Planned Commits below.
- **Checklist coverage**: LED-001, fully.
- **Explicit non-scope**: any repair, truncation, or rewrite path; a
  `--json`/machine output mode for `ledger check`; validation of the sibling
  `records/routes.jsonl` and `records/usage.jsonl` ledgers; adding `seams ledger
  check` to `template/shared/context-commands.md` (that edit forces the
  `./install.sh` fan-out across `build/pi/agents/*`, `manifest.txt`, and
  `checksums.txt` per AGENTS.md, which would multiply this diff for one prompt
  line — the guard's own diagnostic already names the command at the moment of
  need); changing the record schema or `record_append`.
- **Why this is not smaller**: the parser alone would ship a command that
  diagnoses a hazard nothing acts on; the gate alone would ship a refusal with
  no way to see why. Splitting the read gate from the write gate would leave a
  window where `seams record` appends onto a ledger the reads already refuse,
  which is a worse intermediate state than either end.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 — "resolution logic changes" and
  behavior driven by stored data state. The stage, approvals, and handoff facts
  every specialist routes on are re-derived here for one input class.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, covering the declared three-slot list; then
  report-reviewer approval plus a `/discuss` human approval before the final
  commit and any publication. Slots c1 and c2 are local-only work products.
- **Risk alignment**: the matrix below concentrates on two risks — a guard that
  fires after output has started, and a validator strict enough to reject a
  healthy in-the-wild ledger. Both belong to this one change; nothing
  independent is bundled in.

## Design Decisions

**1. Where the refusal lives.**
Options: (a) inside `load_ledger` only; (b) an explicit gate at each public read
entry only; (c) both. Chosen: (c). (a) alone fails the ordering requirement,
because `run_state` prints `## State` before calling `latest_record_details`,
which reads the JSONL without `load_ledger`. (b) alone leaves future
`load_ledger` callers ungated. With both, the entry gate owns ordering and the
`load_ledger` gate owns completeness; the memo makes the second call free.

**2. Guard the direct `yq ea` readers, or not.**
Options: guard inside `latest_record_details`, `latest_record_evidence`,
`slot_row_snapshot`, and `slot_evidence_ref`; or rely on their callers. Chosen:
rely on callers. Each is invoked inside `$(...)`, so a `die` there exits a
subshell and surfaces as a truncated substitution rather than a clean refusal.
Every one is reachable only from a command whose entry gate has already run.

**3. Validation strategy: structural line pass plus one whole-file pass.**
Options: parse each physical line with its own `yq` fork; parse the whole file
once with `yq ea`; combine the two. Chosen: combine. Per-line forks cost one
process per record on every `seams state`, against a codebase that deliberately
batches (`load_ledger`'s "one yq parse per invocation", `digest_preload`'s
single `shasum`). A whole-file parse alone sees neither blank rows nor a
pretty-printed record, because `yq` skips the former and merges the latter. The
combination adds a fixed two forks per ledger-touching invocation, independent
of record count.

**4. Localizing a JSON syntax error.**
`yq`'s message ("bad file ...: unexpected end of JSON input") carries no line
number. Options: report the file-level message only, or re-walk physical lines
one parse at a time. Chosen: name the exact line, paying per-line forks *only on
the failure path*. A corrupt ledger halts the session, so a precise `line N:` is
worth more than the forks; the healthy path never enters this branch.

**5. Which fields are required.**
Options: require every field the current writer emits; require only the fields
the reducer consumes; type-check only. Chosen: the middle. Requiring all would
reject a v1 record written before `evidence_digest` or `slot_row` existed, and
absence is indistinguishable from `null` anyway. Type-checking only would admit
a record with no `outcome`, which reduces to a phantom stage rather than an
error — precisely the class this seam closes.

**6. A record with no `schema_version`.**
Options: treat absent as v1; reject. Chosen: reject. `record_append` has emitted
`"schema_version":1` since the ledger shipped in 0.4.0, so a record without it
was not written by any released `seams record` — it was hand-written or mangled,
which is the door this seam exists to close.

**7. Diagnose only, never repair.**
Options: offer `--repair` truncating to the last valid record; diagnose only.
Chosen: diagnose only, per the checklist item. Truncation would discard recorded
approvals and commit SHAs to make the file parse — this seam's failure mode,
performed deliberately. `git_local_ignore "/.seams/"` keeps the ledger out of
version control, so a wrong repair is not recoverable by `git checkout`.

**8. Command shape.**
Options: `seams ledger check`; `seams ledger --check`; fold the report into
`seams record --show`. Chosen: the `ledger` namespace with a `check` subcommand.
The token must be registered in the dispatch `case` regardless, or `route_entry`
sends it to `intake_spike`; a namespace leaves room for later read-only
subcommands without another top-level token. Folding into `record --show` would
tie a whole-file verdict to a per-artifact audit that must itself be gated.

## Proposed Code Changes

### `bin/seams.sh` — parser contract (LED-001)

Three new functions beside `load_ledger`, in the "Durable records ledger"
section. They take a path, not a root, so scenarios can source the library with
`SEAMS_SOURCE_ONLY=1` and call them directly:

```
ledger_findings <ledger-path>   # prints zero or more findings; 1 if any
ledger_count    <ledger-path>   # prints the physical record count
ledger_require  <root>          # memoized guard; dies with the standard block
```

`ledger_findings` contract. An absent, zero-byte, or whitespace-only file is
valid with no findings. Otherwise every physical line must satisfy all of:

- non-blank, and structurally a single-line JSON object (first non-space
  character `{`, last `}`);
- newline-terminated, including the final line — `record_append` appends with
  `>>`, so an unterminated last line concatenates the next record into malformed
  JSON;
- parses as JSON;
- carries `schema_version` with integer value `1`;
- carries `artifact`, `record`, `outcome`, and `source` as non-empty strings,
  and `digest` as a string (possibly empty);
- for any of `issue`, `role`, `target`, `sha`, `details`, `evidence`,
  `evidence_digest`, `recorded_at`, `slot`, `slot_row` present and not `null`:
  it is a string.

Findings are one per line, ordered by line number, in this vocabulary:

```
line N: blank physical row (schema-v1 JSONL is one record per line)
line N: not a single-line JSON object
line N: final record is not newline-terminated
line N: malformed JSON (<parser message>)
line N: missing schema_version
line N: unsupported schema_version '<v>' (this build reads schema_version 1)
line N: missing required field '<field>'
line N: field '<field>' must be a string (got <type>)
```

`ledger_count` counts physical lines and is never derived from `yq` output.

`ledger_require <root>` resolves `records_ledger "$root"`, returns 0 when the
path is empty or the file is absent, memoizes its verdict per root, and on
findings writes to stderr and exits 1:

```
[seams] ERROR: <rel-ledger-path> is not valid schema-v1 JSONL; refusing to derive lifecycle state from it:
  <findings, indented>
diagnose with: seams ledger check   (read-only; it never repairs the ledger)
Restore the file from a backup or an archived session copy; SEAMS never rewrites it for you.
```

`ledger_invalidate` additionally clears the memo, so the post-append state is
re-validated rather than trusted.

### `bin/seams.sh` — the gate (LED-001)

- `load_ledger`: call `ledger_require "$root"` before the `yq` projection. On
  the valid path `LEDGER_TSV` is assigned exactly as today; there is no path on
  which a partial projection reaches it.
- Entry gates, each placed after the command resolves `root` and before it
  prints anything: `run_state` (covering `--expect`, which dies before its
  `stage:` line), `cmd_progress`, `cmd_info`, `cmd_summary`, `cmd_record_show`,
  `cmd_feedback`.
- `cmd_diff`: gate inside the `^[0-9]{1,4}$` seam-id branch only. The git-ref
  branch never consults the ledger and stays usable while one is broken.
- `cmd_record`: gate immediately after `rel="${file#"$canonical_root"/}"`, ahead
  of the spike-first workflow block whose `artifact_stage` call is the first
  ledger read. Everything before it keeps its precedence: unknown option,
  `--show` exclusivity, the usage check for artifact/outcome/source, `--target`
  validity, the session-done refusal, the regular-file check, the placement
  checks, and `validate_record_artifact`. The `--details -` stdin read stays
  where it is, far below the gate, so an invalid ledger rejects without consuming
  stdin; `record_append`'s `mkdir -p` and append are never reached.

Stated so it is not read as an omission: the `load_ledger` gate also covers
`matter_check_file`'s `slot_committed_rows` call and `cmd_route`'s attempt
counter. Both present ledger-derived conclusions, so failing closed there is
correct.

### `bin/seams.sh` — `seams ledger check` (LED-001)

`cmd_ledger` accepts exactly one subcommand, `check`, and rejects anything else
with `die "unknown ledger subcommand: <arg> (only 'check')"`. It takes no
positional arguments and tolerates the global `--agent`. With no issue
configured it dies with `no issue configured; run 'seams setup' first`, matching
`record_append`. It writes nothing, creates no directory, and calls
`ledger_findings` / `ledger_count` directly rather than `ledger_require` — the
diagnostic command must not be gated by the guard it feeds.

Output, valid — exit 0:

```
# Ledger check — .seams/<issue>/records/ledger.jsonl
status:  valid
records: <n>
```

An absent file reports `status:  valid (absent — valid initial state)` and
`records: 0`; a zero-byte file reports `valid (empty — valid initial state)` and
`records: 0`. Invalid — exit 1, same header, `status:  invalid`, then a
`findings:` block of the indented findings and the recovery line from the guard.

Registration: add `ledger` to the dispatch `case` (`ledger) shift; cmd_ledger
"$@" ;;`) and to the quiet list in the banner `case` — its stdout is parsed by
agents. Add one line to `usage` and a paragraph to `usage_full`.

### `tests/seams-ledger-scenarios.sh` — new suite (LED-001)

Hermetic suite, one temp git repo per scenario, following the `make_repo` /
`assert_eq` / `assert_contains` shape of `tests/seams-record-scenarios.sh`, with
the `SEAMS_SOURCE_ONLY=1 source "$SEAMS"` subshell pattern that
`tests/seams-slot-scenarios.sh` uses for direct function calls.

### `docs/running-a-session.md` — operator runbook (LED-001)

Extend "Restart-Safe, Evidence-Backed Records" with a short subsection: what
fail-closed means, the `seams ledger check` invocation and its output, that the
command never repairs, that a missing or empty ledger is valid initial state,
and the recovery boundary — restore the file from a backup or from a
`~/.seams/archive/<repo>/<issue>-<timestamp>/` copy left by `seams cleanup`
(which does not read the ledger and therefore still works), or re-record the
lifecycle deliberately. `docs/seams-in-practice.md` is a summary, not a runbook,
and is left unchanged.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Parser contract and the read-only `seams ledger check` command; no existing surface is gated yet | `bin/seams.sh` (`ledger_findings`, `ledger_count`, `ledger_require`, `cmd_ledger`, `usage`, `usage_full`, dispatch and banner cases); `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh` |
| c2 | Fail closed on every ledger-backed public read | `bin/seams.sh` (`load_ledger`, `ledger_invalidate`, `run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record_show`, `cmd_feedback`); `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh && bash tests/seams-slot-scenarios.sh` |
| c3 | Fail closed on the `seams record` write path; operator runbook | `bin/seams.sh` (`cmd_record`); `docs/running-a-session.md`; `tests/seams-ledger-scenarios.sh` | `bash tests/run-all-scenarios.sh` |

## Production Deploy Safety

No deploy. Per **Branching Strategy**, the branch is cut fresh from
`origin/main`, the PR targets `main`, and the repo merges with merge commits.
Nothing is pushed or published before the Tier 3 report gate. `VERSION`,
`CHANGELOG.md`, `manifest.txt`, and `checksums.txt` are untouched — this seam is
not a release cut, and it changes no file in the install manifest.

## Test Plan

Scenarios in `tests/seams-ledger-scenarios.sh`, names and expected outcomes:

- `scenario_check_missing_and_empty` — with no ledger, exit 0 and `records: 0`,
  and the `records/` directory is still absent afterward. With a zero-byte
  ledger: exit 0, `records: 0`, file size still 0.
- `scenario_check_valid_counts` — after a recorded approval sequence, exit 0 and
  the reported `records:` equals `wc -l` of the ledger.
- `scenario_parser_contract` — direct `ledger_findings` calls over a fixture
  matrix. Accepts: `evidence`/`evidence_digest` absent; the same fields present
  as `null`; no `slot`/`slot_row`; both present. Rejects, each asserting the
  exact line number and finding text: blank physical row; bare scalar row; array
  row; `schema_version: 2`; `schema_version` absent; `outcome` as a number;
  `artifact` as `null`; truncated JSON on the final line; one record
  pretty-printed across four lines; a valid final record with no trailing
  newline.
- `scenario_reads_fail_closed` — from a valid ledger ending in an approval,
  append a truncated record. Then for `state`, `state --expect <stage>`,
  `progress`, `info 0001`, `diff 0001`, `summary 0001`, `record --show <plan>`,
  and `feedback <plan>`: exit non-zero, stderr names the ledger path and
  `line 4:`, and stdout carries no `stage:`, no `# Record audit`, and no
  `# Review history`. Asserts specifically that `seams state` never prints the
  prefix-derived stage — the all-or-nothing requirement.
- `scenario_diff_ref_still_works` — with the same broken ledger, `seams diff
  <sha>` exits 0 and shows the commit.
- `scenario_record_precedence_and_refusal` — with a broken ledger: `seams record
  <plan> --bogus` still fails with `unknown record option`; a call missing
  `--source` still fails with the usage line; a well-formed `--outcome approved
  --source agent-session:x` fails with the ledger diagnostic; and `printf
  'findings' | seams record ... --details -` fails with the ledger diagnostic
  rather than a details error. In every case the ledger's byte count and SHA-256
  are unchanged, as is `git status --porcelain`.
- `scenario_record_creates_missing_ledger` — with no ledger, a legal `seams
  record` still succeeds and creates it.

Verification to run, per **Verification Policy** (smallest loop first):

```bash
bash tests/seams-ledger-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
```

`tests/seams-slot-scenarios.sh` carries `scenario_read_surfaces_byte_identical`,
which byte-compares `state`, `progress`, `info`, and `record --show` for the
legacy and one-slot shapes against `tests/expected/read-surfaces-*.txt`. Run it
with `READ_SURFACES_REGEN` unset, and let no file under `tests/expected/` appear
in the seam diff — that pairing is the acceptance evidence for unchanged
valid-ledger output. Slow-path verification is not recommended: the change is
confined to `bin/seams.sh` and hermetic scenario suites that the `run-all` pass
already covers end to end.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A guard fires after a command has begun printing | A stage or audit line is presented from a fragment, defeating the seam | Agent must check instructions | Addressed — entry gates precede all output; `scenario_reads_fail_closed` asserts empty stdout for all eight surfaces |
| Rejecting `schema_version`-less or unterminated-final-line records is stricter than the enumerated criteria | A real in-the-wild ledger becomes unreadable with no repair path | Agent must confirm with user | Addressed by Design Decisions 6 and 7; called out explicitly at the Tier 3 human gate |
| The validator drifts from `record_append`'s writer contract | New nullable fields cause false rejections on the next schema addition | Agent must check instructions | Addressed — absent and `null` are one case; only reducer-consumed fields are required |
| Validation runs on every `seams state` | Latency regression on the hottest command | Agent may decide | Addressed — fixed two extra forks per invocation; per-line parsing only on the failure path |
| Read-surface goldens regenerated to make the suite pass | Byte-identity acceptance silently lost | Agent must check instructions | Addressed — `READ_SURFACES_REGEN` stays unset; `tests/expected/` must be absent from the diff |
| `seams record` gate placed below the `--details -` stdin read | Piped feedback consumed on a call that then refuses | Agent must check instructions | Addressed — gate pinned above the spike-first block; asserted by `scenario_record_precedence_and_refusal` |
| A corrupt ledger locks the operator out of archiving the session | Evidence lost during recovery | Agent may decide | Addressed — `run_cleanup` does not read the ledger and keeps working; documented as the recovery path |
