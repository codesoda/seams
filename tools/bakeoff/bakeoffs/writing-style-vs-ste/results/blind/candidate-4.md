---
artifact: seam_plan
issue: hybrid-seams
seam_id: "0002"
title: "Slot declaration is an authorable, lintable plan contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because the lint sits on the legacy `matter --check` and record paths that every plan crosses."
checklist_ids: ["CH-002"]
branch: "hybrid-seams/0002-ch-002-slot-declaration-lint"
pr_strategy: "pr_per_seam"
seam_pr_shape: stacked_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-07-21-hybrid-seams-commit-slots.md
description: "Later slot seams consume this parser and lint, and the legacy byte-compatibility rule must hold before any lifecycle code lands."
summary: "The CLI authors, parses, and lints the `commit_slots` field and its Planned Commits table."
key_points:
  - "`seams plan --commit-slots N` writes the field and composes the table skeleton."
  - "One lint function feeds authoring, `matter --check`, and record time."
  - "A legacy plan executes only a field check and a heading probe."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/seam-plan-format.md
  - template/shared/seam-plan-template.md
  - template/shared/front-matter.md
  - tests/seams-slot-scenarios.sh
risk_flags: ["legacy-byte-compatibility"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-21"
---

# Seam Plan: 0002 - Slot declaration is an authorable, lintable plan contract

Front matter above is the skim index. The sections below are the full
reviewable body.

## Human Summary

This seam lets a plan author declare, in the reviewed plan, the ordered
commits a seam will produce. A planner gains `seams plan --commit-slots N`,
and `seams matter --check` validates the declared table before review.
Every later hybrid-seams seam builds on this contract, so it must land
first. Existing plans see no change: a plan without the declaration behaves
exactly as today, byte for byte.

Tier 3 addendum. The risky change is new validation on the shared plan
paths: `slot_lint_findings` in `bin/seams.sh`, called from
`matter_check_file`, `cmd_author`, and `cmd_record`. The blast radius is
every legacy plan: a lint bug could reject valid plans or change
`matter --check` output. No stored data changes, and no slot lifecycle
records exist after this seam.

## Discovery Summary

- `cmd_author` composes front matter with `yq` from typed flags, then calls
  `validate_record_artifact` on a temp file before the atomic move. Its
  `--set`/`--list` long tail would let an author write `commit_slots` as a
  quoted string, so the new flag must claim that key.
- `matter_check_file` accumulates `  FAIL <finding>` lines per file, and
  `cmd_matter --check` prints `  ok` and exits 0 on a clean file. Legacy
  byte-identity therefore means: the lint adds zero output lines.
- `cmd_record` calls `validate_record_artifact` before stage derivation, so
  record time already has a validation hook.
- `fm_load` whitelists scalar keys. An unlisted `commit_slots` parses as
  empty, so the whitelist and both `FM_*` reset lines need the key.
- Surprise: no current code reads a plan body below the front matter. The
  table parser is the first body reader and must skip the front-matter
  block itself.
- `fm_block | yq` exposes the YAML tag, so the parser can tell the integer
  `3` from the string `"3"`. The int-not-string rule is checkable.

## Seam Boundary

- **Smallest slice now**: the `commit_slots` field, the Planned Commits
  table parser, the lint on all three surfaces, the authoring flag with
  skeleton composition, the three format docs, and tests. One commit.
- **Checklist coverage**: CH-002.
- **Explicit non-scope**: no slot records, no `--slot` flag on `record` or
  `verify`, no `legal_records` or stage change, no `slot_row` snapshot
  (CH-003). No `state`/`progress`/`diff` rendering (CH-004). No process or
  prompt rewrites beyond the three format files (CH-005, CH-006).
- **Why this is not smaller**: the acceptance binds authoring, lint, and
  record-time checks to one rule set. A parser without an authoring flag
  fails FR-2. A lint without record-time enforcement lets a declared,
  broken plan enter the lifecycle.

## Tier Rationale and Gates

- **Tier evidence**: the lint runs on the `matter --check` and
  `cmd_record` paths of every artifact, and the master plan pins CH-002 at
  Tier 3 because every future plan depends on this contract. This is the
  behavior-adjacent-shared-path category of **Approval Tiers**.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, and report-reviewer approval plus a `/discuss`
  human approval before the final commit and any publication.
- **Risk alignment**: the risk matrix centers on one concern, legacy
  regression. Nothing is bundled that would inflate the tier.

## Design Decisions

**One lint authority.** Options: one check per surface, or one shared
function. Chosen: `slot_lint_findings <file>` prints one finding per line
and fails when any finding exists. All three surfaces consume it.
Rationale: this mirrors the `legal_records` single-routing invariant —
write and read surfaces cannot drift. `matter --check` needs findings
text, and author/record need a fatal error, so a findings emitter serves
both.

**Legacy detection is a field check plus a heading probe.** Options:
always parse the body, or short-circuit. Chosen: when the field is absent
and the heading count is zero, the lint passes before any table read.
Rationale: the compatibility rule (FR-11) requires that row parsing is
never invoked for a legacy plan. The probe is the only new code a legacy
plan executes.

**One awk parser emits the canonical row form.** Options: regex per
consumer, or one tokenizer that emits canonical TSV. Chosen:
`plan_slot_table` validates framing, then emits one tab-separated line per
data row. Rationale: CH-003 hashes and snapshots the reviewed row (FR-4,
FR-5, one hash scheme), so the canonical serialization must be born here,
once. Cell canonicalization makes the future hash insensitive to cosmetic
table alignment.

**A positional slot-id rule covers contiguity and duplicates.** Row `k`
must carry the slot id `c<k>`. This one rule rejects non-contiguous,
duplicate, and out-of-order ids, and it yields a precise finding. This is
the only reasonable approach: a set-based check needs three rules and
produces worse messages.

**Skeleton composition is conditional.** `cmd_author` appends the header
and N placeholder rows only when the streamed body has no
`## Planned Commits` heading. FR-2 says the CLI composes the skeleton. An
author who writes the table gets it linted, not duplicated.

**Non-plan artifacts reject the field.** A report, master plan, or scope
that carries `commit_slots` fails `validate_record_artifact` and
`matter --check`. The field is seam-plan identity. Silence would invite
copy-paste drift into reports.

## Proposed Code Changes

**`bin/seams.sh`** — new helpers land beside `front_matter_is_closed`,
before `validate_record_artifact`. Advances CH-002.

- `fm_load`: add `commit_slots` to the scalar whitelist and add
  `FM_commit_slots=""` to both reset lines.
- New `plan_slot_heading_count <file>`: print the count of
  `## Planned Commits` headings outside the front-matter block.
- New `plan_slot_table <file>`: emit the first Planned Commits table as
  canonical TSV, four cells per data row — slot id, scope, files,
  verification. Exit contract: 0 with TSV on stdout, 1 when no section
  exists, 2 on bad framing (header, separator, or column count), 3 when
  the section carries a raw 0x01 byte (the internal escape sentinel).
  Cell canonicalization: trim whitespace, strip one surrounding backtick
  pair, unescape `\|` to a literal pipe, map tabs to spaces.
- New `slots_declared_n <value>`: print the declared count as plain
  decimal, or `0` for a non-numeric value.
- New `slot_lint_findings <file>`: the single lint authority. Rules, in
  order: (1) `commit_slots` on a non-seam_plan artifact is a finding, and
  that is the only rule for those artifacts; (2) no field and zero
  headings passes silently — the legacy short-circuit; (3) the field must
  carry the YAML `!!int` tag, plain decimal, value >= 1; (4) more than one
  heading is a finding; (5) a field without a heading fails, and a
  heading without the field fails; (6) framing errors from
  `plan_slot_table` map to findings; (7) row `k` must have four cells,
  slot id exactly `c<k>`, and no empty scope, files, or verification
  cell; (8) the row count must equal the declared N.
- `validate_record_artifact`: after the existing kind checks, run the lint
  for non-seam_plan artifacts and die with
  `slot contract violation(s) in <file>:` plus the findings.
- `cmd_record`: after `validate_record_artifact`, run the lint on seam
  plans and die with the same message shape. A legacy plan passes with no
  new output.
- `cmd_author`: accept `--commit-slots <N>` (seam plans only, `N` matches
  `^[1-9][0-9]*$`). Reject `commit_slots` through `--set` or `--list`
  with a pointer to the flag. Write the field as a YAML number via
  `yq ... tonumber`. When the body lacks the heading, append the skeleton:
  header `| Slot | Scope | Files | Verification |`, a separator row, and
  rows `| c<k> | TODO scope | TODO files/symbols | TODO verification
  command |` for `k` in 1..N. Lint the composed temp file before the
  atomic move.
- `matter_check_file`: append each lint finding as a `  FAIL` line. A
  clean legacy plan adds zero lines, so its output stays byte-identical.
- `usage_full`: document `--commit-slots <N>` on the `seams plan` line.

**`template/shared/seam-plan-format.md`** — new section "Planned Commits
(slot-declaring plans)": one row per planned commit with slot id, one-line
scope, files/symbols, and minimal verification command. Rows are exactly
`c1..cN` and match `commit_slots: N`. The table is required for any
declared N, including 1, and is omitted only on legacy plans.
Field-without-table, table-without-field, and a mismatched pair are each
rejected. More than 5 rows means the plan reviewer directs a split — review
guidance, not a CLI limit. Document the `\|` escape and the optional
backtick stripping.

**`template/shared/seam-plan-template.md`** — a commented `commit_slots`
line in the front-matter skeleton, a `## Planned Commits` section with an
example two-row table, and the omit-for-legacy note. The Seam Boundary
"smallest slice" line gains the declared-sequence alternative.

**`template/shared/front-matter.md`** — seam-plan fields section documents
`commit_slots` as optional static identity: an unquoted integer >= 1,
written by `seams plan --commit-slots N`, requiring the matching table.
When absent, the artifact is a legacy single-commit seam.

**Build outputs** — run `./install.sh` and commit `build/`,
`manifest.txt`, and `checksums.txt` together with the template sources
(root `AGENTS.md` invariant).

## Production Deploy Safety

This seam ships CLI and docs only — no schema, billing, or user-data
surface. Branch from `origin/main`, PR targets `main`. A revert of the one
commit restores the previous CLI byte for byte.

## Test Plan

New `tests/seams-slot-scenarios.sh`, hermetic temp-repo style of
`tests/seams-record-scenarios.sh`. Names and expected outcomes:

- `scenario_author_three_slots` — `seams plan --commit-slots 3` writes an
  unquoted `commit_slots: 3` and a composed c1..c3 skeleton, and
  `matter --check` passes.
- `scenario_author_own_table` — a streamed body with its own table is not
  duplicated (heading count stays 1) and passes.
- `scenario_author_flag_validation` — `--commit-slots 0`,
  `--commit-slots x`, the flag on a report, and `--set commit_slots=3`
  each die.
- `scenario_legacy_byte_identical` — a plan with no field and no table:
  `matter --check` stdout equals the exact pre-change bytes and exits 0.
- `scenario_explicit_one_slot` — `commit_slots: 1` with its one-row table
  passes the lint.
- `scenario_field_table_mismatch` — field without table, table without
  field, and `commit_slots: 2` with three rows each fail with a finding
  that names the rule.
- `scenario_row_shape` — non-contiguous (c1, c3), duplicate (c1, c1),
  out-of-order (c2, c1), an empty verification cell, and a three-column
  row each fail.
- `scenario_field_type` — a quoted `"3"`, `0`, `-1`, and `1.5` each fail
  the integer rule.
- `scenario_non_plan_field` — a report and a master plan with the field
  fail `matter --check` and are rejected at record time.
- `scenario_record_time_lint` — `seams record` on a mismatched declared
  plan dies with the findings, and a legacy plan records exactly as
  before.

Verification to run (per **Verification Policy**):

1. `bash tests/seams-slot-scenarios.sh`
2. `bash tests/seams-record-scenarios.sh`
3. `bash tests/seams-install-scenarios.sh`
4. `shellcheck bin/seams.sh`

Slow-path verification: run the full scenario-suite set once. The lint
sits on every record path, so the whole net is the regression proof.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Legacy `matter --check` output drifts | The byte-compatibility promise (FR-11) breaks | Agent may decide | Addressed — legacy short-circuit before any table read, plus the byte-equality scenario |
| The tokenizer canonicalization changes later | CH-003 row hashes will not match CH-002 tables | Agent must check instructions | Addressed — the canonical TSV and cell rules are pinned here as the one serialization, and CH-003 consumes them |
| `--set commit_slots=...` bypasses the integer rule | A quoted field passes authoring and fails downstream | Agent may decide | Addressed — `--set`/`--list` reject the key and point to `--commit-slots` |
| Record-time lint blocks in-flight legacy seams | Existing sessions stall mid-loop | Agent may decide | Addressed — the lint is silent with no field and no heading, and the existing record suite stays green |
| Escaped pipes or backticks alter row identity | Cosmetic edits change future row hashes | Agent may decide | Addressed — canonicalization strips backticks and unescapes `\|`, and the 0x01 sentinel is rejected |
