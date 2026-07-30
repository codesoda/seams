---
artifact: seam_plan
issue: hybrid-seams
seam_id: "0002"
title: "Slot declaration is an authorable, lintable plan contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the lint enters the validation path every plan crosses, and legacy byte-compatibility is behavior-adjacent."
checklist_ids: ["CH-002"]
branch: "feat/hybrid-seams-0002-slot-declaration-lint"
pr_strategy: "pr_per_seam"
seam_pr_shape: "stacked_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-07-21-hybrid-seams-commit-slots.md
description: "Every later slot feature (CH-003 to CH-006) builds on this declaration contract, so the field, the table, and their lint must land first."
summary: "Adds the commit-slot declaration flag and the static slot lint for seam plans."
key_points:
  - "One lint function feeds authoring, matter --check, and record-time validation."
  - "A legacy plan executes only a field check and a heading probe. Its bytes do not change."
  - "The canonical table serialization is pinned here because CH-003 hashes it."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/seam-plan-format.md
  - template/shared/seam-plan-template.md
  - template/shared/front-matter.md
  - tests/seams-slot-scenarios.sh
  - build/
  - manifest.txt
  - checksums.txt
risk_flags: ["legacy-byte-compat", "shared-validation-path"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-22"
---

# Seam Plan: 0002 - Slot declaration is an authorable, lintable plan contract

The front matter above is the skim index. The sections below are the full
reviewable body.

## Human Summary

A seam plan can now declare how many commits it will produce, with one table
row per commit. The tool checks the declaration at authoring time and before
review, so a broken slot list costs a lint run, not a review round. Later
work items enforce the whole slot lifecycle against this table, so the
contract must land first. A plan with no declaration sees no change in
behavior or output. Tier 3 detail: the risky change is the new lint on the
shared validation path that every plan and every record crosses. The carrying
entry is `slot_lint_findings` in `bin/seams.sh`, called from
`validate_record_artifact` and the `matter --check` path. Blast radius: a
defect can reject valid legacy plans or change their output bytes. Slot
records, slot verification, and lifecycle stages stay out of scope.

## Discovery Summary

- `seams plan` and `seams report` share one author function, `cmd_author`.
  It composes front matter with `yq` from typed flags. Long-tail fields ride
  `--set` and `--list`, which write string scalars. The new field needs a
  dedicated flag because it must carry an unquoted integer.
- `cmd_record` and `cmd_author` both call `validate_record_artifact`, and
  `seams matter --check` delegates each file to `matter_check_file`. One
  findings function can feed all three surfaces.
- `fm_block` and `fm_get` parse front matter with `yq`. `yq` exposes the
  YAML tag, so the lint can tell `3` from `"3"`.
- No slot code exists today, and nothing parses body tables. The legacy byte
  guarantee must be designed in, not retrofitted.
- Test suites are hermetic bash scripts under `tests/` that build temp
  repositories. `tests/expected/` holds byte-compared outputs.

## Seam Boundary

- **Smallest slice now**: the `--commit-slots` authoring flag, the static
  slot lint, and the format docs that define the section. One commit.
- **Checklist coverage**: CH-002 in full.
- **Explicit non-scope**: slot records and reducer facts (CH-003),
  `seams verify --slot` (CH-003), state and progress rendering (CH-004),
  process and prompt contract rewrites (CH-005, CH-006).
- **Why this is not smaller**: the flag without the lint ships an unchecked
  contract. The lint without the format docs gives authors no definition of
  what passes. The negative tests need the flag, the lint, and the docs in
  one reviewable unit.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3 per **Approval Tiers**. The lint enters
  `validate_record_artifact` and `matter --check`, which every artifact
  crosses. A defect there changes behavior for every existing plan, and the
  master plan makes legacy byte-compatibility a normative rule (FR-11).
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation. Report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication.
- **Risk alignment**: the first two risk rows (legacy compatibility, the
  canonical row form) drive the tier. The seam bundles no unrelated
  concerns.

## Design Decisions

1. **One findings function.**
   Options considered: one shared function, or separate checks in authoring,
   lint, and record validation. Approach chosen: one function,
   `slot_lint_findings`, prints one finding per line and returns nonzero on
   any finding. Rationale: three call sites with one rule source cannot
   drift. FR-2 requires authoring-time and record-time results to agree.

2. **Legacy detection runs before any parsing.**
   Options considered: parse the body and then classify, or probe first.
   Approach chosen: probe first. `plan_slot_heading_count` counts exact
   `## Planned Commits` headings. When the field is absent and the heading
   count is 0, the lint returns clean at once. Rationale: the FR-11 byte
   guarantee becomes structural. A legacy plan executes only the
   field-presence check and the heading probe. Row parsing is provably
   unreached.

3. **The canonical table serialization is pinned now.**
   Options considered: an ad-hoc parse per caller, or one tokenizer with a
   canonical cell form. Approach chosen: `plan_slot_table` emits the table
   as TSV, one line per data row. Cell normalization: trim whitespace,
   unescape `\|` to a literal pipe, strip one pair of surrounding backticks,
   map tab characters to spaces. Exit codes: 1 for no section, 2 for
   malformed framing, 3 for a raw 0x01 control byte inside the section.
   Rationale: CH-003 hashes this exact serialization for `slot_row`
   snapshots and evidence stamps (FR-4, FR-5, one hash scheme). Pinning the
   form here prevents a second canonical form later.

4. **`--commit-slots` is a dedicated flag, and the `--set` spelling is
   rejected.**
   Options considered: ride the existing `--set key=value` long tail, or add
   a first-class flag. Approach chosen: the flag. `cmd_author` rejects
   `--set commit_slots=...` and `--list commit_slots=...` with a pointer to
   `--commit-slots`. Rationale: `--set` writes string scalars, and the field
   must carry the YAML `!!int` tag. The CLI owns front-matter correctness,
   so the type hole must close at the only write path.

5. **The skeleton composes only when the body has no table.** `cmd_author`
   appends a TODO table for rows `c1..cN` only when the streamed body has no
   Planned Commits heading. An author-supplied table always wins. This is
   the only reasonable approach because overwriting a supplied table would
   destroy reviewed content.

6. **The 5-row cap stays reviewer guidance.** The CLI validates only
   `N >= 1`, integer, and field/table agreement, per Locked Decision 6. The
   format doc states the split rule for the plan reviewer.

## Proposed Code Changes

**`bin/seams.sh`** (all changes advance CH-002):

- New `plan_slot_heading_count <file>`: prints the count of exact
  `## Planned Commits` headings in the body. It does no row parsing, so a
  legacy plan pays only this probe.
- New `plan_slot_table <file>`: prints the first Planned Commits table as
  canonical TSV per Design Decision 3. It validates a 4-column header row
  and a `---` separator row before it prints anything.
- New `slots_declared_n <value>`: prints the declared integer, or 0 when the
  value is empty or non-numeric.
- New `slot_lint_findings <file>`: the single rule source. The rules, in
  order:
  1. `commit_slots` on any artifact other than a seam plan is a finding.
  2. A seam plan with no field and a heading count of 0 is legacy. Return
     clean with no further work.
  3. `commit_slots` must be an unquoted YAML integer (tag `!!int`), a plain
     decimal, and `>= 1`.
  4. A field without a table is a finding. A table without a field is a
     finding.
  5. More than one Planned Commits heading is a finding.
  6. Each data row must have exactly 4 nonempty cells, and row `k` must
     carry slot id `c<k>`. This one rule rejects non-contiguous, duplicate,
     and out-of-order rows. The row count must equal `N`.
- `validate_record_artifact`: run `slot_lint_findings` and die with the
  findings when it fails. Both `cmd_record` and `cmd_author` reach this
  hook, which satisfies the record-time half of FR-2.
- `matter_check_file`: append each slot finding as an indented `FAIL` line,
  so `seams matter --check` reports the findings and exits 1.
- `cmd_author`: new `--commit-slots <N>` flag, seam plans only, validated
  against `^[1-9][0-9]*$`. It writes `commit_slots` as a YAML number via
  `yq`, rejects the `--set`/`--list` spellings (Design Decision 4), and
  composes the skeleton table when the body lacks the heading (Design
  Decision 5). The lint runs before the atomic move, so a bad declaration
  never lands on disk.

**`template/shared/seam-plan-format.md`**: new section "Planned Commits
(slot-declaring plans)". It defines one row per commit — slot id, scope,
files/symbols, verification command — with rows exactly `c1..cN`. The table
is required whenever the field is declared, for any `N` including 1. It
states the `\|` escape, the optional backticks, and the rule that more than
5 rows directs the plan reviewer to split the seam (guidance, not a CLI
limit).

**`template/shared/seam-plan-template.md`**: a commented `# commit_slots: 2`
line in the front-matter skeleton, a Planned Commits section with the
4-column skeleton, and a Seam Boundary "smallest slice" line that covers a
declared commit sequence.

**`template/shared/front-matter.md`**: document `commit_slots` as optional
static identity — an unquoted integer `>= 1` written by
`seams plan --commit-slots N`. Absence means a legacy single-commit seam.

**`build/`, `manifest.txt`, `checksums.txt`**: regenerated via
`./install.sh` and committed together with the template sources.

## Production Deploy Safety

Branch from `origin/main`, and the PR targets `main` per the merge strategy
in front matter. The seam ships tooling and docs only. It has no runtime
deploy surface.

## Test Plan

New suite `tests/seams-slot-scenarios.sh`, in the existing hermetic
scenario style:

- A 3-slot plan authored via `seams plan --commit-slots 3` carries
  `commit_slots: 3` and the composed table, and it passes the lint.
- An unchanged legacy plan passes `seams matter --check`, and the output is
  compared byte-for-byte against the captured pre-change bytes.
- An explicit `commit_slots: 1` plan with its one-row table passes.
- A field without a table fails. A table without a field fails. A field of
  3 with a 2-row table fails.
- Non-contiguous rows (`c1`, `c3`) fail. Duplicate rows (`c1`, `c1`) fail.
- A quoted `commit_slots: "3"`, a `commit_slots: 0`, and a non-integer
  value each fail.
- `commit_slots` on a seam report fails.
- `--set commit_slots=3` is refused with a pointer to `--commit-slots`.
- An author-supplied table is not overwritten by the skeleton.

Verification commands (per **Verification Policy**):

1. `bash tests/seams-slot-scenarios.sh`
2. `bash tests/seams-author-scenarios.sh`
3. `bash tests/seams-record-scenarios.sh`
4. `bash tests/seams-install-scenarios.sh`
5. `shellcheck bin/seams.sh`

Slow-path verification is recommended: run `bash tests/run-all-scenarios.sh`
once before review, because the lint sits on the shared validation path.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| The lint changes legacy `matter --check` bytes or exit codes | FR-11 compatibility breaks for every existing plan | Agent may decide | Addressed — probe-first design, byte-compare test, existing suites as the net |
| The canonical row form is wrong | CH-003 hashes the wrong serialization and slot evidence breaks later | Agent must check instructions | Addressed — Design Decision 3 pins the form, and the master plan (FR-4, FR-5) is the authority |
| `yq` tag detection differs across versions | The unquoted-integer rule misfires | Agent may decide | Addressed — tag check plus a plain-decimal regex as a second gate, with negative tests for quoted values |
| Template sources and `build/` drift | Checksums fail and the install suite goes red | Agent may decide | Addressed — `./install.sh` in the same commit, install suite in the Test Plan |
