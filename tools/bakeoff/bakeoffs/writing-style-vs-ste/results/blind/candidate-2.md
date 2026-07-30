---
artifact: seam_plan
issue: hybrid-seams
seam_id: "0002"
title: "Slot declaration is an authorable, lintable plan contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the lint joins the shared record-validation path, and legacy byte-compatibility is behavior-adjacent."
checklist_ids: ["CH-002"]
branch: "hybrid-seams-0002-slot-declaration-lint"
pr_strategy: "pr_per_seam"
seam_pr_shape: "stacked_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-07-21-hybrid-seams-commit-slots.md
description: "Every later slot behavior — records, verify --slot, state rendering — consumes the contract this seam creates, so the field, the table, the parser, and the lint must land first with legacy compatibility proven."
summary: "Adds the commit_slots field, the Planned Commits table, and their lint to seams plan and seams matter --check."
key_points:
  - "One findings helper backs both matter --check and record-time validation."
  - "A legacy plan runs only a field probe and a heading probe, byte-identically."
  - "The canonical row serialization pinned here is the future FR-5 hash input."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/seam-plan-format.md
  - template/shared/seam-plan-template.md
  - template/shared/front-matter.md
  - build/pi/agents/
  - manifest.txt
  - checksums.txt
  - tests/seams-slot-scenarios.sh
risk_flags: ["legacy-byte-compat", "shared-validation-path"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-22"
---

# Seam Plan: 0002 - Slot declaration lint

Front matter above is the skim index. The sections below are the full
reviewable body.

## Human Summary

This seam lets a plan author declare, in the plan itself, the ordered list of
commits the seam will produce. The tool then checks that the declaration and
its table agree before any review starts. This is the first code seam of the
hybrid-seams plan, and every later slot behavior builds on this contract.
Authors get a new slot-count flag and a lint. A plan that declares nothing
behaves exactly as before.

Tier 3 detail: the risky change is new validation on the shared artifact-check
path in `bin/seams.sh` — `matter_check_file` and `validate_record_artifact`
gain slot findings. The blast radius is the authoring and lint of
slot-declaring plans only. A legacy plan runs only a field probe and a heading
probe, with byte-identical output. No record, stage, commit, or handoff
behavior changes.

## Discovery Summary

- `seams plan` dispatches to `cmd_author seam_plan`. That function composes
  front matter with `yq`, streams the body from stdin, and runs
  `validate_record_artifact` on the assembled temp file before placement. The
  authoring path therefore inherits any record-time lint for free.
- The two check surfaces differ in shape. `matter_check_file` prints one
  indented `FAIL` finding per problem and backs `cmd_matter --check`.
  `validate_record_artifact` dies on the first problem and gates `cmd_record`.
  They share no slot logic today, so a single findings helper can serve both.
- On a clean legacy plan, `seams matter --check` prints exactly the file path
  line and one `  ok` line, then exits 0. That exact byte shape is the
  compatibility target.
- `cmd_author --set` writes every value as a YAML string. An unquoted integer
  field therefore needs its own dedicated flag.
- No suite covers authoring today. `tests/seams-record-scenarios.sh` defines
  the hermetic temp-repository style, with `fail`/`assert_eq`/
  `assert_contains` helpers, to copy for a new sibling suite.

## Seam Boundary

- **Smallest slice now**: this seam ships the whole `commit_slots` contract —
  the front-matter field, the Planned Commits table, the parser, the lint on
  both check surfaces, the authoring flag with skeleton composition, the
  format docs, and the tests. It lands as one commit.
- **Checklist coverage**: CH-002.
- **Explicit non-scope**: slot records and the slot lifecycle (CH-003),
  `seams verify --slot` (CH-003), state/progress/diff rendering (CH-004),
  process docs and agent prompts (CH-005/CH-006), and the FR-15 repair gate.
- **Why this is not smaller**: a field without its lint is an unenforced
  contract. A lint without the authoring flag cannot compose a valid plan to
  test. The format docs define the exact section the lint enforces, so both
  must land together.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3 per the master plan parameters. The lint runs
  inside `validate_record_artifact`, so a defect there blocks or corrupts
  every artifact check. The legacy byte-compatibility guarantee is
  behavior-adjacent, and every future plan depends on this contract.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation. Then report-reviewer approval plus a `/discuss`
  human approval before the final commit and any publication.
- **Risk alignment**: the matrix below concentrates on the shared check path
  and the canonical row shape. The concerns are one theme, not a bundle, so
  no split is needed.

## Design Decisions

**One findings helper, two check surfaces.**
- Options considered: duplicate the slot checks in `matter_check_file` and
  `validate_record_artifact`, or write one shared `slot_lint_findings` helper.
- Approach chosen: the shared helper. `matter_check_file` prints every
  finding. `validate_record_artifact` dies on the first finding.
- Rationale: the two surfaces must never disagree — the same argument that
  keeps `legal_records` the single routing function. Because `cmd_author`
  validates its composed temp file through `validate_record_artifact`,
  authoring inherits the lint with no extra call.

**Legacy detection is a field probe plus a heading probe, then stop.**
- Options considered: always scan the body for a table, or short-circuit on
  the legacy case.
- Approach chosen: `slot_lint_findings` first reads the `commit_slots` field
  and counts `## Planned Commits` headings. When both are absent, it prints
  nothing and returns before any row parse.
- Rationale: the compatibility rule in the master plan is normative. Row
  parsing must never run for a legacy plan, and the byte-identical
  `matter --check` output follows directly.

**The canonical row shape is pinned now and reused by CH-003.**
- Options considered: the raw markdown line as the canonical form, or a
  normalized serialization.
- Approach chosen: the parser emits one line per row in the form
  `slot<TAB>scope<TAB>files<TAB>verification`. The canonical cell form trims
  outer whitespace, strips one surrounding backtick pair, and unescapes `\|`
  to `|`.
- Rationale: the CH-003 `slot_row` snapshot and the FR-4/FR-5 hash consume
  this exact serialization. The master plan requires one hash scheme end to
  end, so a second canonical form later would be a defect. The raw-line
  option fails because whitespace or backtick styling would change the future
  hash without a change in meaning.

**A dedicated `--commit-slots` flag, not `--set`.**
- Only reasonable approach: `--set` writes strings, and the front-matter
  contract requires an unquoted integer ≥ 1. The flag composes the field as a
  YAML number. The lint independently rejects a non-integer value, so a
  string smuggled through `--set` fails loud.

**Skeleton composition is append-only and probe-guarded.**
- Approach chosen: when the plan declares N and the streamed body has no
  `## Planned Commits` heading, `cmd_author` appends the section with rows
  `c1..cN` and placeholder cells. When the heading exists, the CLI composes
  nothing and the lint judges the author's table.
- Rationale: the CLI never rewrites an author's section. Placeholder cells
  are non-empty, so they pass the structural lint, and the plan reviewer —
  not the CLI — judges scope quality.

**More than 5 rows stays review guidance.**
- Only reasonable approach: Locked Decision 6 fixes this. The CLI validates
  only structure, and the plan reviewer directs a split above 5 rows.

## Proposed Code Changes

### `bin/seams.sh` — parser and lint helpers (new, placed near `front_matter_is_closed`)

- `slots_declared_n <file>` — prints the raw `commit_slots` front-matter
  value via `fm_get`, or the empty string when the field is absent.
- `plan_slot_heading_count <file>` — prints the count of `## Planned Commits`
  headings in the body below the closed front matter.
- `plan_slot_table <file>` — prints one TSV line per data row:
  `slot<TAB>scope<TAB>files<TAB>verification`, each cell in the canonical
  form pinned above. It skips the header and separator rows and stops at the
  first non-table line. It prints nothing when no heading exists.
- `slot_lint_findings <file>` — prints one finding per line, and prints
  nothing when the plan is clean or legacy. The finding contract, in check
  order:
  1. Field absent and heading count 0: no output, immediate return, no row
     parse (the legacy short-circuit).
  2. Field present but not an integer ≥ 1: `commit_slots must be an integer
     >= 1 (got '<value>')`.
  3. Field present, heading count 0: `commit_slots: <N> declared but the body
     has no '## Planned Commits' table`.
  4. Heading present, field absent: `a Planned Commits table requires
     'commit_slots:' in front matter`.
  5. Heading count > 1: `duplicate '## Planned Commits' sections`.
  6. A row without exactly four cells: `malformed Planned Commits row:
     <line>`.
  7. Row count differs from N: `commit_slots: <N> but the Planned Commits
     table has <M> rows`.
  8. Slot ids not exactly `c1..cN` in order: one finding that names the first
     offending id. This covers duplicate, non-contiguous, and out-of-order
     rows.
  9. An empty cell: one finding that names the slot id and the column.

### `bin/seams.sh` — check surfaces

- `matter_check_file`: after the existing lifecycle-field loop, when
  `artifact == seam_plan`, feed each `slot_lint_findings` line through the
  local `_mc` printer. The legacy path executes only checks 1 above.
- `validate_record_artifact`: when `artifact == seam_plan`, die with the
  first `slot_lint_findings` line. This gates `cmd_record` and the
  `cmd_author` temp-file validation in one place.

### `bin/seams.sh` — authoring

- `cmd_author`: accept `--commit-slots <N>` for `seam_plan` only, and die
  for `seam_report`. Validate `^[0-9]+$` and N ≥ 1 at flag-parse time.
  Compose `.commit_slots = <N>` as a YAML number in the existing `yq`
  front-matter expression. After the body read, when N is declared and
  `plan_slot_heading_count` on the body is 0, append the `## Planned
  Commits` section with the four-column header and rows `c1..cN`. The
  existing `validate_record_artifact "$tmp"` call then lints the assembled
  artifact before placement.
- `usage` / `usage_full`: document `--commit-slots N` on the `plan` line.

### `template/shared/` — format docs (advances CH-002 doc acceptance)

- `seam-plan-format.md`: add a `### Planned Commits (slot-declaring plans)`
  section. It defines one row per planned commit — slot id, one-line scope,
  files/symbols, minimal verification command. Rows are exactly `c1..cN`, in
  order, matching `commit_slots: N`. The table is required for any declared
  N, including 1. Omission is legal only for a legacy plan with no field. A
  field without a table, a table without a field, and a mismatched pair each
  fail `seams matter --check` and record-time validation. More than 5 rows
  means the plan reviewer directs a split — review guidance, not a CLI
  limit. The section also states the `\|` escape and the backtick-stripping
  rule.
- `seam-plan-template.md`: add a commented `# commit_slots: 2` line to the
  skeleton front matter, add the `## Planned Commits` section with the
  header and two example rows, state the omit rule, and reword the Seam
  Boundary "smallest slice" line to allow a declared commit sequence.
- `front-matter.md`: document `commit_slots` under the seam-plan fields as
  optional static identity — an unquoted integer ≥ 1 written by
  `seams plan --commit-slots N`. Declaring it requires the matching table.
  When absent, the plan is a legacy single-commit seam. Slot record
  semantics stay out of this seam — later checklist items document them.
- Regeneration: run `./install.sh`, then commit `build/`, `manifest.txt`,
  and `checksums.txt` together with the sources.

### Tests

- New `tests/seams-slot-scenarios.sh` in the hermetic temp-repository style
  of `tests/seams-record-scenarios.sh`. Scenario list in the Test Plan.

## Production Deploy Safety

This seam changes the SEAMS tooling and its templates only. The branch starts
from `origin/main` and the PR targets `main` per the merge strategy. There is
no runtime service deploy. Merge safety rests on the compatibility rule: the
legacy path is proven byte-identical by the unchanged existing suites, and
the new behavior is opt-in through the flag.

## Test Plan

Tests to add in `tests/seams-slot-scenarios.sh` (name and expected outcome):

- `scenario_author_three_slots` — a plan authored with
  `seams plan --commit-slots 3` carries `commit_slots: 3` as an unquoted
  integer and a composed `c1..c3` skeleton, and `matter --check` passes.
- `scenario_legacy_byte_identical` — for a legacy plan, `matter --check`
  stdout is exactly the path line plus `  ok`, stderr is empty, exit is 0.
- `scenario_explicit_one_slot` — `commit_slots: 1` with its one-row table
  passes the lint.
- `scenario_field_without_table` — fails with the declared finding, exit 1.
- `scenario_table_without_field` — fails with the declared finding, exit 1.
- `scenario_mismatched_pair` — `commit_slots: 3` with a two-row table fails.
- `scenario_non_contiguous_rows` — rows `c1, c3` fail.
- `scenario_duplicate_rows` — rows `c1, c1` fail.
- `scenario_out_of_order_rows` — rows `c2, c1` fail.
- `scenario_bad_field_value` — `commit_slots: 0` and a quoted string value
  each fail.
- `scenario_record_time_lint` — `seams record` on a field-without-table plan
  dies with the same finding text.
- `scenario_supplied_table_not_doubled` — a body that already carries the
  section gets no composed skeleton and no duplicate heading.
- `scenario_report_rejects_flag` — `seams report --commit-slots 2` dies.

Verification to run (per **Verification Policy**, verifier-owned):

- `bash tests/seams-slot-scenarios.sh`
- `bash tests/seams-record-scenarios.sh`
- `bash tests/seams-entry-scenarios.sh`
- `bash tests/seams-route-scenarios.sh`
- `bash tests/seams-skill-scenarios.sh`
- `./install.sh && bash tests/seams-install-scenarios.sh`
- `shellcheck bin/seams.sh`

Slow-path verification is not recommended. The suites are hermetic and cover
the whole changed surface, and no external service is involved.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| The slot lint fires on the shared record path for legacy plans | Every existing flow breaks | Agent may decide | Addressed — the field-and-heading short-circuit runs before any row parse, and the unchanged existing suites are the regression net (FR-11) |
| The canonical cell form drifts when CH-003 adds hashing | Stale-capture detection (FR-4/FR-5) weakens silently | Agent may decide | Addressed — this plan pins the TSV serialization, and CH-003 reuses `plan_slot_table` output verbatim |
| `--set commit_slots=3` writes a quoted string | The field diverges from the integer contract | Agent may decide | Addressed — the lint rejects non-integer values regardless of the writer |
| The composed skeleton collides with an author-supplied table | A duplicate section confuses the lint findings | Agent may decide | Addressed — the heading probe gates composition, and a duplicate heading is its own finding |
| Later wording churn in `matter --check` output | The byte assertion becomes brittle | Agent may decide | Addressed — the byte assertion targets only the legacy ok path, which the compatibility rule freezes |
