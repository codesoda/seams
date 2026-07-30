---
artifact: seam_plan
issue: hybrid-seams
seam_id: "0002"
title: "Slot declaration is an authorable, lintable plan contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: new validation on the shipped `matter --check`/record path with a byte-compatibility guarantee every legacy plan and every future slot seam depends on."
checklist_ids: ["CH-002"]
branch: "feat/hybrid-seams-ch-002-slot-declaration-lint"
pr_strategy: "pr_per_seam"
seam_pr_shape: stacked_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-07-21-hybrid-seams-commit-slots.md
description: "First CLI seam of the hybrid-seams plan: without an enforced slot declaration contract, CH-003's records, evidence, and snapshots have nothing reviewed to bind to."
summary: "seams plan authors commit_slots plus a Planned Commits table; one shared lint enforces the compatibility rule at matter --check and record time."
key_points:
  - "One lint function feeds both matter --check and record-time validation, so the rules cannot drift."
  - "Legacy plans execute only a field-presence check and a heading probe — byte-compatibility is structural, not empirical."
  - "The canonical table serialization CH-003 will hash and snapshot is defined here, once."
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
risk_flags: ["legacy-byte-compat", "canonical-serialization"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-21"
---

# Seam Plan: 0002 - Slot declaration is an authorable, lintable plan contract

Front matter above is the skim index; sections below are the full reviewable
body.

## Human Summary

A seam plan can now declare, up front, the ordered list of commits it will
produce — and the tooling checks the declaration instead of trusting prose.
Authoring a plan with N slots writes the slot count and a matching Planned
Commits table; a malformed declaration is rejected before anyone reviews or
acts on it. Plans that never declare slots see no change at all. This is the
contract every later hybrid-seams behavior (slot records, evidence, progress
rendering) validates against — nothing else in the master plan can start until
it exists.

Tier 3 driver: new validation runs on the shipped artifact-validation path
(`seams matter --check` and every `seams record`), with an absolute
byte-compatibility guarantee for legacy plans (master plan FR-11). Carried by
`bin/seams.sh` `slot_lint_findings` and its two hooks. Blast radius: seam-plan
authoring and lint only — no lifecycle stages, no ledger records, no
report-side behavior changes.

## Discovery Summary

- Both enforcement surfaces have a single insertion point each:
  `matter --check` delegates per-file linting to `matter_check_file` (findings
  accumulate via `_mc`, exit 1 when any), and `cmd_record` validates the
  artifact through `validate_record_artifact` before legality routing. No
  other path reads plan bodies at validation time.
- `seams plan` and `seams report` share one author function (`cmd_plan` /
  `cmd_report` → the shared authoring lane): flags → yq-composed front
  matter, body from stdin, temp file validated then atomically `mv`ed. A new
  flag rides this path and gets validation for free — but only if the
  composed artifact is re-linted before placement.
- yq is already a hard dependency and exposes YAML tags, so `commit_slots: 3`
  (tag `!!int`) is distinguishable from `commit_slots: "3"` (`!!str`) without
  new tooling — strict typing is cheap.
- `fm_load`, the zero-fork bash front-matter parser, recognizes only a
  whitelist of scalar keys; `commit_slots` must be added there or later seams
  (CH-003/CH-004 stage computation) pay a yq fork per read.
- Test harness: `tests/seams-*-scenarios.sh` are hermetic (per-scenario temp
  git repos, `assert_eq`/`assert_contains` helpers); `tests/expected/` holds
  byte-expected outputs — the right net for the byte-identity acceptance.

## Seam Boundary

- **Smallest slice now**: the slot declaration contract end to end —
  `--commit-slots` authoring, the shared lint, its two enforcement hooks, and
  the format/template/front-matter docs defining the section. One commit.
- **Checklist coverage**: CH-002.
- **Explicit non-scope**: slot records and lifecycle (`--slot`, reducer facts,
  `legal_records` rows, evidence validation — CH-003); state/progress/diff
  surfaces (CH-004); process and prompt rewrites (CH-005/CH-006); the FR-15
  repair gate.
- **Why this is not smaller**: the lint is untestable against acceptance
  without both hooks and the authoring flag, and the docs define the exact
  section the lint enforces — splitting either off leaves the other
  unreviewable against nothing.

## Tier Rationale and Gates

- **Tier evidence**: behavior change on a shipped validation path plus a
  compatibility guarantee ("legacy passes `matter --check` byte-identically")
  that every existing and future plan depends on — behavior/schema per
  **Approval Tiers**.
- **Gate impact**: reviewer approval plus human `/discuss` plan approval
  before implementation; report-reviewer approval plus human approval before
  commit and any publication (**Review Process**).
- **Risk alignment**: the matrix concentrates on the compat guarantee and the
  canonical serialization — one concern, no bundling to split.

## Design Decisions

1. **One lint function, two consumers.** New `slot_lint_findings <file>`
   prints one structural finding per line, non-zero exit when any;
   `matter_check_file` forwards each line through `_mc`, and the record path
   dies listing the same lines. *Option rejected:* independent checks per
   surface — the two rule sets drift, which is exactly the write/read
   divergence `legal_records` exists to prevent (master plan, Patterns to
   Reuse). One source, two renderings.
2. **Legacy detection is a cheap probe; row parsing never runs.** Field
   presence via `fm_block | yq 'has("commit_slots")'`; body probe via new
   `plan_slot_heading_count` (awk: skip front matter, count exact
   `^## Planned Commits[[:space:]]*$` headings). Neither present ⇒ return 0
   immediately. That probe pair is the only new code a legacy plan executes,
   so FR-11's byte-identity is structural — provable by inspection, confirmed
   by tests, never dependent on parser behavior on legacy input. *Option
   rejected:* parse-then-classify — it makes byte-identity an empirical
   accident of the parser.
3. **The canonical table serialization is decided here, once.** New
   `plan_slot_table <file>` emits the first Planned Commits table as
   canonical TSV: 4 trimmed cells per data row; escaped pipe `\|` → literal
   `|` (via a 0x01 sentinel); surrounding backticks stripped; embedded tabs →
   spaces; output buffered — no bytes unless the whole section passes framing.
   Exit contract: 0 ok / 1 no section / 2 framing failure (header ≠ 4
   columns, separator cells not `:?-+:?`, fewer than 2 pipe rows) / 3 raw
   0x01 byte in the section (sentinel collision — refuse, never mangle).
   Rationale: CH-003's FR-4 row hashes and FR-5 `slot_row` snapshots must use
   exactly this serialization ("one hash scheme end to end", Locked
   Decision 7); defining it in the parser now means CH-003 consumes, never
   redefines. *Option rejected:* ad-hoc regex checks without a tokenizer —
   escape handling diverges between header, separator, and data rows.
4. **`commit_slots` typing is strict.** Tag must be `!!int`, value a plain
   decimal ≥ 1; a quoted `"3"`, float, zero, or negative fails with the tag
   or value named in the finding. *Option rejected:* coercion — two spellings
   of one fact, and CH-003's recorded-slots floor does arithmetic on it.
5. **Authoring composes; it never edits.** The plan lane gains
   `--commit-slots <N>`: seam-plan only (`seams report` rejects it),
   `^[1-9][0-9]*$`; the field enters composed front matter via yq `tonumber`
   (guaranteed unquoted int); when the streamed body lacks a
   `## Planned Commits` heading the CLI appends a skeleton — 4-column header,
   separator, one `| c<k> | TODO scope | TODO files/symbols | TODO
   verification command |` row per slot; a body already carrying the heading
   gets no second table. `--set commit_slots=…` and `--list commit_slots=…`
   are rejected with `use --commit-slots <N>`. The composed artifact is
   re-linted with `slot_lint_findings` before the atomic `mv`, so `seams
   plan` cannot author a file `matter --check` rejects (FR-2's "composes"
   half).
6. **Non-plan artifacts refuse the field.** `commit_slots` on a master plan,
   report, or scope artifact is the finding `'commit_slots' belongs only in
   seam plans` — the compatibility rule stays a single-artifact contract.

## Proposed Code Changes

**`bin/seams.sh`** (all new functions beside the existing front-matter
helpers; advances CH-002):

- `plan_slot_heading_count <file>` — new; per Design Decision 2.
- `plan_slot_table <file>` — new; serialization and exit contract per Design
  Decision 3.
- `slot_lint_findings <file>` — new; per Design Decisions 1/2/4/6. Complete
  finding set: field on a non-plan artifact; `commit_slots` not `!!int` /
  not plain decimal / < 1; field declared but no `## Planned Commits` table;
  table present but no field; multiple `## Planned Commits` sections;
  framing failure; raw 0x01 byte; per data row — wrong column count, slot id
  ≠ `c<row>` (this one check rejects non-contiguous, duplicate, and
  out-of-order rows), empty scope/files/verification cell; row count ≠
  `commit_slots`. Each finding names the offending value.
- `validate_record_artifact` — run `slot_lint_findings` for non-`seam_plan`
  artifacts; die on findings (Design Decision 6).
- `cmd_record` — after `validate_record_artifact`, lint `seam_plan` artifacts
  via `slot_lint_findings`; die listing every finding (FR-2 record-time
  half).
- `matter_check_file` — forward `slot_lint_findings` lines through `_mc`.
- Authoring lane (`cmd_plan`) — flag parsing, validation, front-matter
  composition, skeleton, `--set`/`--list` guard, post-compose lint per
  Design Decision 5. Usage text gains the flag and the `--check` mention.
- `fm_load` — add `commit_slots` to the scalar key whitelist
  (`FM_commit_slots`). Groundwork only; no consumer this seam.

**Templates + docs** (advances CH-002; regenerated via `./install.sh` — never
`build.sh` alone — with `build/`, `manifest.txt`, `checksums.txt` committed
together, per **Invariants & Constraints**):

- `template/shared/seam-plan-format.md` — new "Planned Commits" section: one
  row per planned commit (slot id, scope, files/symbols, verification
  command); rows exactly `c1..cN` in order, matching `commit_slots: N`;
  required for any declared N including 1; omission legal only for legacy
  plans; field-without-table, table-without-field, and mismatch each
  rejected; more than 5 rows ⇒ the plan reviewer directs a split (review
  guidance, not a CLI limit — Locked Decision 6); `\|` escape and
  optional-backtick canonical form noted.
- `template/shared/seam-plan-template.md` — commented `# commit_slots: N`
  front-matter line plus the Planned Commits skeleton section.
- `template/shared/front-matter.md` — `commit_slots` as optional static
  identity: unquoted integer ≥ 1, written by `seams plan --commit-slots N`;
  declaring it requires the table; absent ⇒ legacy single-commit seam.

## Production Deploy Safety

Tooling and docs only; no deploy surface. Fresh branch from `origin/main`, PR
targets `main`, per **Branching Strategy**.

## Test Plan

New `tests/seams-slot-scenarios.sh` (hermetic per-scenario repos, existing
harness style):

- **Authoring**: `seams plan --commit-slots 3` writes unquoted
  `commit_slots: 3` plus a 3-row skeleton; a body already containing the
  heading gets no second table; `seams report --commit-slots` rejected;
  `--set commit_slots=3` rejected with the redirect message.
- **Accepts**: unchanged legacy plan (no field, no table) passes
  `matter --check` with byte-identical output and exit code (byte assert
  against pre-change capture); explicit `commit_slots: 1` with its one-row
  table passes; 3-slot plan passes.
- **Rejects — each asserted at both `matter --check` and record time**:
  field without table; table without field; mismatched pair (field 2, one
  row); non-contiguous rows (c1, c3); duplicate rows (c1, c1); out-of-order
  rows (c2, c1); wrong column count; empty cell; quoted, float, zero, and
  missing-value `commit_slots`; multiple `## Planned Commits` sections;
  malformed header/separator; raw 0x01 byte; `commit_slots` on a non-plan
  artifact.
- **Canonical bytes**: escaped pipes, backtick stripping, and tab flattening
  produce the expected TSV bytes; exit codes 1/2/3 emit zero bytes;
  trailing-whitespace variants canonicalize identically.

Verification to run (per **Verification Policy**): `bash
tests/seams-slot-scenarios.sh`; `bash tests/seams-record-scenarios.sh`,
`bash tests/seams-author-scenarios.sh`, and `bash tests/run-all-scenarios.sh`
with zero expected-output diffs (FR-11); `bash
tests/seams-install-scenarios.sh` (template changes); shellcheck clean on
`bin/seams.sh`. Slow-path verification: not recommended — no external
surface; the hermetic suites are the whole blast radius.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| New lint on the shared validation path perturbs legacy output | FR-11 broken; every existing suite red | Agent may decide | Addressed — probe-only legacy path (Design Decision 2); existing suites plus the byte-assert scenario |
| Canonical TSV form proves wrong for CH-003 hashing | Hash-scheme churn after slot records exist; recorded contracts re-reviewed | Agent must check instructions | Addressed — serialization and exit codes pinned here (Design Decision 3); CH-003 consumes, never redefines |
| awk portability (BSD vs GNU) diverges on the parser | Same plan lints differently across machines | Agent may decide | Addressed — POSIX awk only, sentinel via `sprintf("%c",1)`; canonical-bytes scenario locks exact output |
| Escape/backtick edge cases mangle a verification command cell | The command CH-003 later executes differs from the reviewed intent | Agent must check instructions | Addressed — sentinel escape, and a raw 0x01 byte is refused (exit 3) rather than mangled |
| Skeleton TODO rows survive to review | Placeholder verification commands get approved | Agent may decide | Addressed — CLI validates structure only, deliberately; row quality is plan-reviewer surface (Locked Decision 6), stated in the format doc |
