---
artifact: seam_plan
issue: hybrid-seams
seam_id: "0002"
title: "Slot declaration is an authorable, lintable plan contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the lint sits on the `seams matter --check` record path, and every future plan depends on this contract."
checklist_ids: ["CH-002"]
branch: "feat/hybrid-seams-ch-002-slot-declaration-lint"
pr_strategy: "pr_per_seam"
seam_pr_shape: "stacked_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-07-21-hybrid-seams-commit-slots.md
description: "CH-003 cannot enforce a slot lifecycle until a plan can declare its slots and a lint can reject a broken declaration. This seam creates that contract first, with the legacy byte-compatibility rule proven by tests."
summary: "A seam plan can declare commit_slots plus a Planned Commits table, and the CLI authors, lints, and documents that declaration."
key_points:
  - "One new lint function serves authoring, matter --check, and record-time validation, so the rules cannot drift."
  - "A legacy plan (no field, no table) short-circuits before row parsing and keeps byte-identical output."
  - "The canonical TSV row form is fixed here because CH-003 hashes and snapshots exactly this form."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/seam-plan-format.md
  - template/shared/seam-plan-template.md
  - template/shared/front-matter.md
  - build/
  - manifest.txt
  - checksums.txt
  - tests/seams-slot-scenarios.sh
risk_flags: ["legacy-byte-compat", "matter-check-path"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-22"
---

# Seam Plan: 0002 - Slot declaration is an authorable, lintable plan contract

Front matter above is the skim index. The sections below are the full
reviewable body.

## Human Summary

A seam plan can now declare, up front, how many commits it will produce. The
declaration is a count in the plan header and a matching Planned Commits
table in the body. `seams plan` composes the declaration, and the plan lint
rejects a broken one before any reviewer sees it. This unblocks CH-003, which
makes the ledger enforce the slot lifecycle against this declaration. A plan
that declares nothing behaves exactly as today, byte for byte.

Tier 3 detail: the risky change is a new lint call on the `seams matter
--check` and record-validation paths, which every plan crosses. The one
Proposed Code Changes entry that carries it is `slot_lint_findings` (new) in
`bin/seams.sh`, wired into `matter_check_file`. The blast radius is the
authoring and lint of every future seam plan. The ledger, the stages, and the
record types do not change in this seam.

## Discovery Summary

- `cmd_matter --check` routes each file through `matter_check_file`, which
  prints one finding per line and exits 1 on findings. The lint has a natural
  insertion point there.
- `seams plan` and `seams report` dispatch to one function, `cmd_author`. It
  composes front matter from typed flags with yq, takes long-tail values via
  `--set`/`--list`, assembles into a temp file, validates, then moves the file
  atomically. A typed flag can therefore force an integer `commit_slots`.
- `cmd_record` runs `validate_record_artifact` on the target file before it
  appends anything, so record-time rejection needs no new plumbing.
- The scalar front-matter cache in `fm_load` names its keys explicitly.
  `commit_slots` must join that list or `FM_commit_slots` stays empty.
- Surprise: yq reports the YAML tag of a value. The lint can therefore tell
  `commit_slots: 3` from `commit_slots: "3"` and reject the quoted form.
- Test suites are hermetic and build temp git repositories
  (`tests/seams-author-scenarios.sh` is the closest pattern). Expected-output
  fixtures live under `tests/expected/`.

## Seam Boundary

- **Smallest slice now**: the declaration contract only — the `--commit-slots`
  authoring flag, the shared lint, and the format docs. One commit. This plan
  itself is a legacy plan and declares no slots.
- **Checklist coverage**: CH-002.
- **Explicit non-scope**: no `--slot` records, no `seams verify --slot`, no
  `slot_row` snapshots, no stage or `legal_records` changes. CH-003 and
  CH-004 own those (FR-3 through FR-10).
- **Why this is not smaller**: the flag without the lint lets `seams plan`
  write plans that a later lint rejects. The lint without the docs enforces a
  section no author can find defined. The compatibility rule (FR-11) can only
  be reviewed against the whole contract.

## Tier Rationale and Gates

- **Tier evidence**: the seam changes behavior on the `seams matter --check`
  and record-validation paths. FR-11 requires byte-identical legacy output on
  those paths, and every future plan depends on this contract.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation. Then report-reviewer approval plus a `/discuss`
  human approval before the final commit and any publication.
- **Risk alignment**: the matrix below concentrates on legacy
  byte-compatibility and parser correctness. Both belong to one contract, so
  a split would not lower the tier.

## Design Decisions

**One lint function for all three surfaces.**
- Options: one shared function, or separate authoring, check, and record
  validators.
- Chosen: one function, `slot_lint_findings <file>`. It prints one structural
  finding per line and returns non-zero when findings exist. `cmd_author`,
  `matter_check_file`, and the `cmd_record` validation path all call it.
- Rationale: the master plan pins one source per rule so write and read
  surfaces cannot drift (Invariants, "One routing function"). Three
  validators recreate that drift.

**Legacy detection runs before any parsing.**
- Options: probe first and short-circuit, or always parse the body.
- Chosen: probe first. The lint checks field presence with
  `yq 'has("commit_slots")'` on the `fm_block` output, and counts
  `## Planned Commits` headings with a new awk helper,
  `plan_slot_heading_count`. When both are absent, it returns 0 at once.
- Rationale: the compatibility rule says row parsing is never invoked for a
  legacy plan. Only the field-presence check and the heading probe may run
  (FR-11).

**The canonical row form is TSV, and this seam fixes it.**
- Chosen: a new helper, `plan_slot_table <file>`, emits the first Planned
  Commits table as canonical TSV, one data row per line. Tokenizer rules:
  trim each cell, strip one surrounding backtick pair, unescape `\|` to a
  literal pipe, map embedded tabs to spaces, and reject a raw 0x01 byte. The
  helper returns distinct exit codes for an absent section, bad framing, and
  a control byte.
- Rationale: CH-003 hashes and snapshots the reviewed row with one hash
  scheme end to end (FR-4, FR-5). If this seam linted raw markdown lines,
  CH-003 would need a second canonical form. Fixing the TSV form now keeps
  one scheme.

**Strict integer typing for the field.**
- Chosen: the yq tag must be `!!int`, the value must be a plain decimal, and
  the value must be at least 1. Quoted, float, and zero values each fail with
  a named finding.
- Rationale: the front-matter contract says an unquoted integer. A lenient
  parse would accept `"3"` now and hash differently under CH-003.

**The CLI composes the table skeleton.**
- Chosen: when the streamed body has no `## Planned Commits` heading,
  `seams plan --commit-slots N` appends a skeleton table with rows `c1..cN`.
- Rationale: FR-2 requires that an authored 3-slot plan passes its own lint.
  An author must never produce a rejected artifact from a clean run.

## Proposed Code Changes

**`bin/seams.sh`** — all entries advance CH-002:

- `fm_load`: add `commit_slots` to the scalar key list, exposed as
  `FM_commit_slots`.
- New `plan_slot_heading_count <file>`: count `^## Planned Commits` headings
  outside front matter. One awk pass, no table work.
- New `plan_slot_table <file>`: the canonical TSV emitter defined above.
- New `slot_lint_findings <file>`: the full structural contract.
  - Reject `commit_slots` on any non-plan artifact ("belongs only in seam
    plans").
  - Return 0 for a legacy plan (no field, no heading) with no parsing.
  - Fail a field without a table, a table without a field, and more than one
    heading.
  - Fail a bad field type or value per the typing decision.
  - Require a 4-column header row plus a `---` separator row.
  - Require row ids exactly `c1..cN` in order. This one rule rejects
    non-contiguous, duplicate, and out-of-order rows. Also fail any empty
    scope, files, or verification cell, and a row count that disagrees with
    the field.
- `cmd_author`: add the typed flag `--commit-slots <N>` (seam plans only,
  integer ≥ 1). Reject `commit_slots` through `--set` or `--list` with a
  pointer to the flag. Write the field with yq as a number. Compose the
  skeleton table when the heading is absent. Run `slot_lint_findings` on the
  assembled temp file before the atomic move. On failure, remove the temp
  file and print every finding, so no partial artifact survives.
- `matter_check_file`: run `slot_lint_findings` and emit each finding through
  the existing `_mc` reporter. A legacy plan takes the probe-only path, so
  `matter --check` output stays byte-identical for it.
- `validate_record_artifact`: reject `commit_slots` on non-plan artifacts.
- `cmd_record`: lint a seam plan with `slot_lint_findings` before any record
  appends, and die with the findings listed.
- Usage text: document `--commit-slots` and the `matter --check` lint scope.

**`template/shared/seam-plan-format.md`**: define the Planned Commits
section. One row per planned commit: slot id, one-line scope, files/symbols,
and the minimal verification command. Rows are exactly `c1..cN`, matching the
field, for any declared N including 1. More than 5 rows means the plan
reviewer directs a split — review guidance, not a CLI limit. State the `\|`
escape and the backtick-stripping rule.

**`template/shared/seam-plan-template.md`**: add the `## Planned Commits`
skeleton section and a commented `commit_slots` line in the front-matter
skeleton.

**`template/shared/front-matter.md`**: document `commit_slots` as optional
static identity — an unquoted integer ≥ 1, written by
`seams plan --commit-slots N`. Absence marks a legacy single-commit seam.

**`build/`, `manifest.txt`, `checksums.txt`**: regenerate with `./install.sh`
and commit together with the template sources (root `AGENTS.md` invariant).

## Production Deploy Safety

The seam ships tooling and docs only. It touches no schema, billing, or
user-data surface. The branch cuts from `origin/main` and the PR targets
`main`. Backout is a revert of the seam commit, and the new lint leaves no
durable state behind.

## Test Plan

New suite `tests/seams-slot-scenarios.sh`, hermetic temp repositories in the
`seams-author-scenarios.sh` style:

- `authoring_three_slots`: `seams plan --commit-slots 3` writes
  `commit_slots: 3` plus a 3-row skeleton table, and `matter --check` passes.
- `legacy_byte_identical`: `matter --check` on an unchanged legacy plan. The
  stdout bytes and the exit code equal the pre-change expected output.
- `explicit_one_slot_passes`: `commit_slots: 1` with its one-row table passes.
- `field_without_table_fails`, `table_without_field_fails`, and
  `mismatched_pair_fails` (field 3, table with 2 rows) each fail with the
  named finding.
- `non_contiguous_rows_fail` (c1, c3) and `duplicate_rows_fail` (c1, c1).
- `bad_field_values_fail`: quoted `"3"`, `0`, and `1.5` are each rejected.
- `empty_cell_fails`: a row with an empty verification cell is rejected.
- `field_on_report_rejected`: `--commit-slots` on `seams report` dies, and a
  report artifact carrying the field fails the lint.
- `set_flag_rejected`: `--set commit_slots=3` dies with a pointer to
  `--commit-slots`.
- `record_time_lint`: `seams record` against a mismatched plan dies and lists
  the findings.
- `authoring_lint_atomic`: a streamed body with a wrong table leaves no
  artifact file behind.

Verification to run (per **Verification Policy**, verifier-owned):

1. `bash tests/seams-slot-scenarios.sh`
2. `bash tests/seams-record-scenarios.sh`
3. `bash tests/seams-author-scenarios.sh`
4. `./install.sh && bash tests/seams-install-scenarios.sh`
5. `shellcheck bin/seams.sh`

Slow-path verification is recommended: `bash tests/run-all-scenarios.sh`.
The lint sits on a validation path that every suite crosses, so the full run
is the honest FR-11 net.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| The lint call changes `matter --check` output for legacy plans | The FR-11 byte guarantee breaks and existing suites drift | Agent may decide | Addressed — probe-first short circuit plus the `legacy_byte_identical` expected-output test |
| The canonical TSV form disagrees with what CH-003 later hashes | Two hash schemes appear and FR-4 gains a stale-capture hole | Agent may decide | Addressed — CH-003 must consume `plan_slot_table` output verbatim, and this plan records the tokenizer rules as the one canonical form |
| Table edge cases (escaped pipes, backticks, control bytes) tokenize wrongly | The lint gives wrong verdicts on valid or hostile tables | Agent may decide | Addressed — the tokenizer rules are pinned above and each rule has a negative test |
| A yq version reports value tags differently | The integer typing check misfires on valid plans | Agent may decide | Addressed — `bad_field_values_fail` asserts the tag behavior, so drift fails loud in CI |
| Template sources change but `build/` goes stale | Agents receive prompts without the section contract | Agent may decide | Addressed — `./install.sh` regeneration, manifest and checksums committed together, install suite green |
