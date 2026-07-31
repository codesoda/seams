---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front-matter contract"
tier: 3
tier_rationale: "Tier 3 because it changes what `seams record` and `seams matter --check` accept, per the Behavior/Schema Change category in **Approval Tiers**."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-approval"
pr_strategy: "single_pr"
seam_pr_shape: single_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "The optional requires_human_approval field currently passes through a string comparison that accepts a quoted boolean and treats every unrecognized form as absent, so an artifact can claim the human gate in a shape the gate reader never honors. This seam makes the field's type a single static contract enforced identically by every public validation entrance."
summary: "One shared helper types requires_human_approval at every validation entrance; omission stays legal, every present non-boolean form is rejected with the observed YAML tag."
key_points:
  - "New `human_approval_findings` in bin/seams.sh is the single rule; `matter_check_file` and `validate_record_artifact` both consume it, including for seam_scope."
  - "`--set`/`--list` reject the reserved key during argument parsing, before any temp file exists, so a rejected author leaves no bytes behind."
  - "Verification is the full scenario suite plus a new direct semantic-matrix suite; `./install.sh` regenerates build/, manifest.txt, checksums.txt."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/front-matter.md
  - CHANGELOG.md
  - tests/seams-typed-approval-scenarios.sh
  - build/pi/agents/seam-planner.md
  - build/pi/agents/seam-implementer.md
  - build/pi/agents/seam-plan-reviewer.md
  - build/pi/agents/seam-reporter.md
  - build/pi/agents/seam-report-reviewer.md
  - manifest.txt
  - checksums.txt
risk_flags: [validation-contract-tightening, cli-rejection-surface]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front-matter contract

Front matter above is the skim index; the sections below are the reviewable body.

## Human Summary

Makes the "this artifact needs a human" flag mean exactly one thing everywhere the tool
checks an artifact. Leaving the flag out stays legal for older artifacts, but writing it in
any shape other than a plain yes/no is now refused with a single, identical message.

Why now: VAL-001 is the first validation-contract item, and this field is the one whose
weak typing can silently drop a human gate.

Observable change: artifacts that already carry a plain `true` or `false`, or omit the field,
behave exactly as before. An artifact that writes the flag as text, as nothing, as a number,
or as a list is rejected by `seams matter --check`, `seams record`, and `seams plan|report`.

Tier 3 detail. The risky change is a rejection-surface change: `validate_record_artifact`
gains a fail-closed type check on `requires_human_approval`, so inputs that `seams record`
accepts today can be refused tomorrow. The one Proposed Code Changes entry carrying it is
`bin/seams.sh` → `human_approval_findings` wired into `validate_record_artifact`. Blast
radius: no stored data changes, no ledger record changes, no artifact is rewritten; the only
behavior delta is which artifact bytes are accepted at the three entrances. Out of scope:
approval semantics, lifecycle-stage derivation, `fm_get`/`fm_load`, and any migration of
existing artifacts.

## Discovery Summary

- The rule already exists twice, weakly and unequally. `bin/seams.sh:1796-1797`
  (`validate_record_artifact`) and `bin/seams.sh:3059-3060` (`matter_check_file`) each run
  `fm_get "$f" '.requires_human_approval'` and accept `""|true|false`. `fm_get` pipes the
  front matter through `yq -r`, so `"true"` (quoted) yields the string `true` and passes.
  Omission and an explicit `null` both yield `""` and are indistinguishable.
- Neither entrance covers `seam_scope`. `matter_check_file` returns at `bin/seams.sh:3056`
  and `validate_record_artifact` returns at `bin/seams.sh:1793`, both **before** the
  `requires_human_approval` case.
- Only two readers consume the value, and both compare bytes: `artifact_stage`
  (`bin/seams.sh:1832`, `[[ ... || "$FM_requires_human_approval" == "true" ]]`) and
  `plan_supports_report` (`bin/seams.sh:1376`). Both are fed by `fm_load`, whose
  `_fm_unquote` (`bin/seams.sh:1023`) strips one layer of quotes — so `"true"` currently
  *does* raise the gate while `TRUE` does *not*. That asymmetry is the concrete defect.
- The repository already has the exact pattern this seam needs. `slot_lint_findings`
  (`bin/seams.sh:1684`) types `commit_slots` with `has(...)` + `| tag` + a lexical clamp,
  emits findings on stdout, returns non-zero, and is consumed by `matter_check_file`
  (line-by-line `_mc`) and by `cmd_author`/`cmd_record` (`die` with the joined findings).
- `yq` v4.53.2 (mikefarah, go-yaml v3) tags `TRUE` and `True` as `!!bool` and preserves the
  raw scalar in `-r` output. `has("k")` distinguishes an omitted key (`false`) from an
  explicit `null` (`true`, tag `!!null`). Verified against the installed binary.
- `cmd_author` composes front matter with `yq -n` at `bin/seams.sh:2670` and writes
  `requires_human_approval: false`, overridden to `true` by `--requires-human` or by
  `--tier 3` (`bin/seams.sh:2678-2679`). Reports never emit the field at all. So no
  CLI-authored artifact can produce a rejected value except through `--set`/`--list`, which
  assign with `strenv(V)` and therefore always write a **quoted string**.
- Surprise worth pinning: `cmd_author` creates its temp file at `bin/seams.sh:2698` and
  arms `trap "rm -f '$tmp'" RETURN`, then calls `validate_record_artifact` at line 2700.
  A bash `RETURN` trap does not fire on `exit`, and `die` exits — confirmed by direct
  experiment. Any validation `die` after line 2698 leaves a `.author.XXXXXX` file in the
  artifact directory. Rejection must therefore happen before that line.
- `template/shared/front-matter.md` is inlined into exactly five build agents
  (`seam-planner`, `seam-implementer`, `seam-plan-reviewer`, `seam-reporter`,
  `seam-report-reviewer`), so editing it fans out per `AGENTS.md`.
- No fixture or scenario in `tests/` writes the field in a rejected shape; all four
  occurrences are unquoted `false`. Nothing in `tests/expected/` contains
  `matter --check` output, so adding a finding cannot break a golden file.

## Seam Boundary

- **Smallest slice now**: add `human_approval_findings` to `bin/seams.sh`, consume it from
  `matter_check_file` and `validate_record_artifact` (both above their `seam_scope`
  early return), delete the two superseded string checks, reserve the key in `cmd_author`'s
  `--set`/`--list` parsing, document the rule in `template/shared/front-matter.md`, add the
  `[Unreleased]` changelog entry, add `tests/seams-typed-approval-scenarios.sh`, and
  regenerate the distribution artifacts.
- **Checklist coverage**: VAL-001, fully.
- **Explicit non-scope**: typing any other front-matter field; `fm_get` and `fm_load`
  parsing; `ART_REQ_HUMAN` / `plan_supports_report` semantics; the ledger schema; the
  `usage_full` text beyond one bracketed flag; `VERSION`; cutting a release.
- **Why this is not smaller**: the helper without its callers is dead code; a caller without
  the helper re-forks the rule; and `AGENTS.md` requires the `template/` edit, the `build/`
  render, `manifest.txt`, and `checksums.txt` to land together. A split would ship a commit
  whose shipped contract text disagrees with the enforced rule — the exact divergence this
  seam exists to remove.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** → Tier 3, "Behavior / Schema Change". The seam
  changes resolution logic on the accept/reject boundary of `seams record`, the command that
  writes the durable ledger. Not Tier 2: this is not a no-behavior-change move.
- **Gate impact**: plan reviewer approval plus a `/discuss` human plan approval before
  implementation; report reviewer approval plus a `/discuss` human approval before the
  final commit and any publication. Single commit, so no slot list is under approval.
- **Risk alignment**: the risk matrix has exactly one high-consequence row — rejecting an
  artifact shape that a live session depends on. Nothing else in the seam carries independent
  risk, so there is no bundling to split.

## Design Decisions

**1. One shared findings helper vs. duplicating the typed check at each entrance.**

- Options: (a) a shared `human_approval_findings <file>` emitting findings on stdout;
  (b) inline the tag test at both call sites; (c) push the rule into `fm_get`.
- Chosen: (a).
- Rationale: (b) is what the repository has today, and it is precisely why the two entrances
  drifted into covering different artifact kinds. (c) is rejected because `fm_get` is a
  generic accessor used across `state`, `progress`, `info`, and `route`; adding field-specific
  policy there would change read surfaces AC4 forbids touching. (a) matches
  `slot_lint_findings`, whose call-site contract (findings on stdout, non-zero return) both
  entrances already know how to consume.

**2. Tag check plus a lowercase lexical clamp vs. tag check alone.**

- Options: (a) accept any `!!bool`; (b) accept `!!bool` **and** require the raw scalar to be
  exactly `true` or `false`.
- Chosen: (b).
- Rationale: `yq` tags `TRUE`/`True` as `!!bool`, but the two consumers of the value compare
  bytes against the literal `true` (`bin/seams.sh:1376`, `bin/seams.sh:1832`). Under (a) an
  artifact writing `TRUE` parses as boolean-true and still skips the human gate — the seam
  would certify the exact failure it exists to prevent. (b) makes the accepted set equal the
  set the readers understand. This is the same two-step shape `commit_slots` already uses
  (`!!int` plus `^[0-9]+$`, `bin/seams.sh:1704-1712`).

**3. Reserve the key during `--set`/`--list` argument parsing vs. at the front-matter apply loop.**

- Options: (a) reject in the `--set`/`--list` branches of the parse loop
  (`bin/seams.sh:2571-2581`); (b) reject in the apply loop (`bin/seams.sh:2683-2693`);
  (c) let the composed artifact fail `validate_record_artifact`.
- Chosen: (a).
- Rationale: (c) and (b) both die after `mktemp` at `bin/seams.sh:2698`, and the `RETURN`
  trap does not run on `exit`, so both would leave a stray `.author.XXXXXX` file in the
  artifact directory — violating "leave the artifact destination unchanged". (a) also
  matches the existing `commit_slots` reservation on the same two branches, and it leaves
  the internal `set_keys+=("length_waiver")` append at `bin/seams.sh:2665` untouched because
  that append happens after parsing.

**4. New scenario suite vs. extending `tests/seams-record-scenarios.sh`.**

- Options: (a) new `tests/seams-typed-approval-scenarios.sh`; (b) extend the record suite.
- Chosen: (a).
- Rationale: `tests/run-all-scenarios.sh` globs `tests/seams-*-scenarios.sh`, so a new suite
  is discovered with no harness edit, and the matrix needs both a sourced-function harness
  (`SEAMS_SOURCE_ONLY=1 source "$SEAMS"`, as at `tests/seams-slot-scenarios.sh:158`) and CLI
  repos. (b) would bury a 12-case matrix inside a 1,305-line suite about ledger routing.

## Proposed Code Changes

### `bin/seams.sh` — the shared contract (VAL-001)

Add `human_approval_findings` immediately above `validate_record_artifact` (currently
line 1785), beside `slot_lint_findings`:

```
# human_approval_findings <file> -> stdout findings, exit 0 clean / 1 violating
#   absent key                      -> no finding, 0   (legacy artifacts stay legal)
#   tag !!bool and value true|false -> no finding, 0
#   any other present form          -> exactly one finding, 1
```

Rules, in order, using `fm_block "$f" | yq -p yaml ...` (never `fm_get`, which cannot see the
difference between absent and null):

1. `has("requires_human_approval")` false → return 0.
2. `.requires_human_approval | tag` != `!!bool` → emit, verbatim:
   `requires_human_approval must be an unquoted YAML boolean true or false (got tag '<tag>')`
   where `<tag>` is the observed tag (`!!null`, `!!str`, `!!int`, `!!float`, `!!seq`, `!!map`).
3. Tag is `!!bool` but the raw scalar is not exactly `true` or `false` → emit, verbatim:
   `requires_human_approval must be lowercase true or false (got '<value>')`.

Exactly one finding per file; the two messages are the complete diagnostic vocabulary. The
caller supplies context, so these strings are byte-identical at every entrance.

Wire-up:

- `validate_record_artifact` (line 1785): delete the `required` local and the
  `fm_get`/`case` pair at lines 1796-1797. Call the helper **before** the `seam_scope`
  early return at line 1791, so `master_plan`, `seam_plan`, `seam_report`, and `seam_scope`
  are all covered, and after the existing `tag == "!!map"` gate at line 1788 so the helper
  never runs on a non-map block. On a finding:
  `die "front-matter contract violation in $f: $findings"`.
- `matter_check_file` (line 3022): delete the `required` local and the `fm_get`/`case` pair
  at lines 3059-3060. Call the helper after the `issue` check (line 3038) and before the
  `seam_scope` branch (line 3039), reporting each finding through `_mc` — matching how the
  function consumes `slot_lint_findings` at lines 3084-3088. `--check` stays accumulating:
  a typing finding does not suppress the other findings for that file.
- `cmd_author` (line 2545): in the `--set` branch, beside the existing
  `[[ "${pair%%=*}" != "commit_slots" ]]` guard, add
  `[[ "${pair%%=*}" != "requires_human_approval" ]] || die "requires_human_approval is reserved: use --requires-human (automatic at --tier 3); --set writes a quoted string and cannot set it"`.
  Add the identical guard on `${lpair%%=*}` in the `--list` branch. No new flag is added.
- `usage_full` (line 304): add `[--requires-human]` to the `seams plan|report` option line
  at line 341. The rejection message names the flag; a reader of `seams --help` must be able
  to find it. No other usage text changes.

Not touched: `fm_get`, `fm_block`, `fm_load`, `_fm_unquote`, `artifact_stage`,
`plan_supports_report`, `legal_records`, `record_append`, and every `seams state` /
`progress` / `info` output path.

### `template/shared/front-matter.md` — shipped contract

In `## Rules`, add one bullet stating that `requires_human_approval` is optional; when
present it must be an unquoted lowercase YAML boolean; and that a quoted boolean, `null`, an
empty value, a number, a sequence, or a map is rejected by `seams matter --check`,
`seams record`, and `seams plan|report`. Extend the "Agents never hand-write this block"
paragraph (line 74) to say the field is written by `--requires-human` or by `--tier 3`, and
that `--set`/`--list` refuse it. The added prose must not contain any of the five phrases
guarded by `tests/seams-template-guard-scenarios.sh` — in particular `before commit`.

### `CHANGELOG.md`

Under `## [Unreleased]`, add a `### Changed` subsection: `requires_human_approval` is now
type-checked identically by `seams matter --check`, `seams record`, and `seams plan|report`
across all four artifact kinds; omission stays legal; `--set`/`--list` refuse the key. No
`VERSION` bump — this seam does not cut a release.

### Regenerated distribution artifacts

Run `./install.sh` from the repository root per `AGENTS.md` (local-clone mode runs
`build.sh`, then regenerates `manifest.txt` and `checksums.txt`). `pi` must be on `PATH` or
`install.sh` refuses to start. Expected diff: the five `build/pi/agents/*.md` files listed in
`expected_files`, plus `checksums.txt` (entries for `bin/seams.sh`,
`template/shared/front-matter.md`, and those five build files). `manifest.txt` is expected to
be byte-identical because no shipped path is added or removed; if it changes, stop and
report rather than committing an unexplained manifest delta. To avoid overwriting the
developer's live install, `SEAMS_HOME` and `SEAMS_BIN_DIR` may be pointed at scratch
directories — the repository-side regeneration is identical either way.

## Production Deploy Safety

No service deploy. The shipped surface is the curl install, whose integrity is
`manifest.txt` + `checksums.txt`; both are regenerated and committed in the same commit as
`bin/seams.sh` and the rendered `build/` output, so no install can fetch a payload whose
checksums predate the change. Branch cut fresh from `origin/main`; the PR targets `main`.

## Test Plan

New suite `tests/seams-typed-approval-scenarios.sh`, following the conventions of
`tests/seams-slot-scenarios.sh`.

Direct semantic matrix — `SEAMS_SOURCE_ONLY=1 source "$SEAMS"`, then call
`human_approval_findings` on a fixture per row, asserting both the exit status and, for
rejections, the exact diagnostic:

| Front-matter form | Expected |
| --- | --- |
| field omitted | clean |
| `true` | clean |
| `false` | clean |
| `"true"` / `'false'` | reject, tag `!!str` |
| `requires_human_approval:` (empty) | reject, tag `!!null` |
| `null` / `~` | reject, tag `!!null` |
| `""` | reject, tag `!!str` |
| `1` / `0` | reject, tag `!!int` |
| `[true]` | reject, tag `!!seq` |
| `{v: true}` | reject, tag `!!map` |
| `TRUE` / `True` | reject, lowercase diagnostic |
| `yes` / `on` | reject, tag `!!str` |

Every row is run against all four `artifact:` values (`master_plan`, `seam_plan`,
`seam_report`, `seam_scope`) to prove kind-independence.

CLI integration, in temporary git repositories:

- `seams matter --check` fails with the finding, and prints `ok` for the accepted rows.
- `seams record <artifact> --outcome approved --source agent-session:x` fails with the same
  finding, and `.seams/<issue>/records/ledger.jsonl` is byte-identical (SHA-256 compared)
  before and after — including when the ledger does not yet exist, in which case it must
  still not exist afterwards.
- `seams plan --set requires_human_approval=true ...` and
  `seams report --list requires_human_approval=true ...` fail with the reservation message;
  the destination artifact is absent and no `.author.*` file exists in the artifact
  directory afterwards.
- `seams plan --tier 3` still writes unquoted `requires_human_approval: true`, and
  `--tier 1 --requires-human` still writes unquoted `true` — asserted on the raw bytes, not
  on a `yq` round trip.
- A `seam_scope` artifact with a quoted value is rejected by both `matter --check` and
  `record`, proving the check now precedes the scope early return.

Existing suites must pass unchanged, with no edits to their expected strings:

```
bash tests/run-all-scenarios.sh
```

Individually during development:

```
bash -n bin/seams.sh
bash tests/seams-typed-approval-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/seams-author-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/seams-install-scenarios.sh
```

Slow-path verification is not recommended: there is no e2e or browser surface, and
`tests/run-all-scenarios.sh` already exercises every affected command end to end.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An in-flight artifact somewhere carries a quoted or non-boolean value and now fails at `seams record` | A live session is blocked mid-seam until a human edits one line; the edit re-enters review via digest binding | Agent must confirm with user | Addressed — the diagnostic names the field, the observed tag, and the legal forms; no migration is performed, per AC4 |
| The lowercase clamp rejects `TRUE`, which some author considers valid YAML | A legal-looking artifact is refused | Agent must check instructions | Addressed — Design Decision 2; the alternative silently drops the human gate at `bin/seams.sh:1832` |
| Calling the helper before the `seam_scope` early return reorders `matter --check` findings | A test asserting finding order breaks | Agent may decide | Addressed — every assertion in `tests/` is `assert_contains`, and no `tests/expected/` golden holds `matter --check` output |
| `./install.sh` is run without `pi` on `PATH`, or with the developer's real `SEAMS_HOME` | Regeneration aborts, or a live install is overwritten | Agent must check instructions | Addressed — precondition and scratch-directory override pinned in Proposed Code Changes |
| The new front-matter prose trips the stale-phrase guard | `tests/seams-template-guard-scenarios.sh` fails on the repo scan | Agent may decide | Addressed — guarded phrases named in Proposed Code Changes; the suite is in the verification list |
