---
artifact: seam_plan
issue: hybrid-seams
seam_id: "0002"
title: "Slot declaration is an authorable, lintable plan contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: new validation on the `matter --check`/record path every plan traverses, with a legacy byte-compatibility contract every future plan depends on."
checklist_ids: ["CH-002"]
branch: "seam/0002-slot-declaration-lint"
pr_strategy: "pr_per_seam"
seam_pr_shape: stacked_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-07-21-hybrid-seams-commit-slots.md
description: "Every hybrid-seams outcome depends on plans carrying a reviewed slot contract; this seam lands the contract's authoring and lint layer first so CH-003's lifecycle enforces rows that already parse canonically."
summary: "Adds the commit_slots declaration, the canonical Planned Commits table parser, and the field/table lint enforced at authoring, matter --check, and record time."
key_points:
  - "Legacy plans (no field, no table) short-circuit before any row parsing — byte-identical behavior."
  - "One findings function feeds both lint surfaces so the rules cannot drift."
  - "The parser's canonical TSV is the serialization CH-003 will hash and snapshot (FR-4/FR-5)."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/seam-plan-format.md
  - template/shared/seam-plan-template.md
  - template/shared/front-matter.md
  - build/pi/agents/
  - checksums.txt
  - tests/seams-slot-scenarios.sh
risk_flags: ["legacy-byte-compat"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-22"
---

# Seam Plan: 0002 - Slot declaration is an authorable, lintable plan contract

Front matter above is the skim index; sections below are the reviewable body.

## Human Summary

A seam plan can now declare, up front and in its reviewed content, how many
commits it will land as — a small table with one row per planned commit: what
the commit does, what it touches, and the check that proves it works. Plan
authors get a flag that scaffolds the table; malformed declarations are
rejected at authoring time, by the artifact linter, and at record time.
Plans that declare nothing behave exactly as before. This is the first CLI
seam of the hybrid-seams plan: recording, state rendering, and process docs
(CH-003..CH-006) all build on this contract. Tier 3 driver: new validation on
the `seams matter --check` and record path that every plan traverses, carried
by the new `slot_lint_findings` function wired into `validate_record_artifact`
in `bin/seams.sh`. Blast radius: static seam-plan validation only — no stages,
records, ledger fields, or lifecycle change (those are CH-003).

## Discovery Summary

- `seams plan|report` is one function, `cmd_author`: typed flags plus a
  `--set`/`--list` long tail, body from stdin, composed front matter via yq,
  and `validate_record_artifact` on the assembled temp file before the
  atomic `mv`. A lint inside `validate_record_artifact` therefore gates
  authoring and recording from one insertion point — `cmd_record` calls the
  same function on every record.
- `matter --check` is `matter_check_file`, printing `  FAIL <finding>` lines
  via its `_mc` helper and returning non-zero on any finding — the natural
  second consumer for a findings-per-line lint function.
- `fm_load` (pure-bash front-matter parser) cannot see YAML type tags; the
  `commit_slots: 3` vs `commit_slots: "3"` distinction requires
  `fm_block | yq`. The lint must go through yq; no `fm_load` change is
  needed in this seam.
- No table parsing exists anywhere in `bin/seams.sh`; the Planned Commits
  tokenizer is net-new and, per FR-4/FR-5, its output serialization becomes
  the canonical form CH-003 hashes and snapshots — so its cell grammar is a
  contract decided here, not later.
- `build/pi/agents/*.md` inline the `template/shared/` partials; changing
  the three shared docs requires `./install.sh` regeneration (root
  `AGENTS.md`), with `checksums.txt` recommitted (`manifest.txt` only
  changes when the file list does — it does not here).

## Seam Boundary

- **Smallest slice now**: the static declaration contract — `commit_slots`
  front-matter field, Planned Commits table grammar and parser, the
  field/table lint on all three surfaces, `seams plan --commit-slots N`
  authoring/skeleton, the three shared-doc definitions, and tests. One
  commit.
- **Checklist coverage**: CH-002 in full.
- **Explicit non-scope**: slot records, `--slot` flags, lifecycle stages,
  ledger fields, row snapshots (CH-003); state/progress/diff rendering
  (CH-004); process-doc and prompt/config rewrites (CH-005/CH-006). A
  `commit_slots: 3` plan authored after this seam lints clean but gains no
  slot lifecycle yet — records behave exactly as today.
- **Why this is not smaller**: field lint without table lint (or either
  without the parser) ships a state the master plan's compatibility rule
  rejects — a field without a table must fail, so both sides and the parser
  they share must land together; the docs must land with the lint or
  authors cannot write what the CLI enforces.

## Tier Rationale and Gates

- **Tier evidence**: behavior-adjacent per **Approval Tiers** — new rejection
  paths on `matter --check` and `seams record` validation that every current
  and future plan traverses, and the legacy byte-compatibility rule (master
  plan, Desired End State) is the contract at stake.
- **Gate impact**: plan-reviewer approval plus `/discuss` human approval
  before implementation; report-reviewer approval plus `/discuss` human
  approval before the final commit and any publication (**Review Process**).
- **Risk alignment**: every matrix row below is the compatibility or
  canonical-form contract — one concern, not bundled seams.

## Design Decisions

1. **One findings function, two consumers.** Options: per-surface checks in
   `matter_check_file` and `validate_record_artifact`, vs one
   `slot_lint_findings` both call. Chosen: one function. FR-2 requires the
   lint and record surfaces to agree exactly; duplicated rules drift. Same
   grounds as the `legal_records` single-routing invariant (master plan,
   Invariants).
2. **Legacy detection is a presence probe, never a parse.** Options: always
   parse the body table, vs check field presence + count `## Planned
   Commits` headings and return before any row tokenization when both are
   absent. Chosen: probe-first. The compatibility rule demands row parsing
   is *never invoked* for legacy plans and output stays byte-identical; the
   probe is one awk pass with no output.
3. **The canonical tokenizer lands now, not in CH-003.** Options: a minimal
   row-count check here and a real parser later, vs the full canonical-TSV
   tokenizer here. Chosen: full tokenizer. FR-4 hashes and FR-5 snapshots
   "the parsed row the CH-002 table parser already produces" — one cell
   grammar end to end; CH-003 consumes this serialization and never
   redefines it. Consequence: escaping rules (`\|`, backtick stripping,
   tab flattening) are decided in this seam.
4. **`commit_slots` must be an unquoted YAML integer ≥ 1.** Options: lenient
   coercion of `"3"`, vs strict `!!int` tag check via yq. Chosen: strict.
   Front matter is machine-read by two parsers (yq and pure-bash
   `fm_load`); lenient string acceptance lets the two readers disagree
   later. Quoted, null, zero, and non-decimal values are findings, not
   warnings.
5. **First-class `--commit-slots N` flag; `--set`/`--list` smuggling
   rejected.** Options: ride the existing `--set` long tail, vs a dedicated
   typed flag. Chosen: dedicated flag — `--set` writes strings (would fail
   decision 4 by construction) and the flag also drives skeleton
   composition. `--set commit_slots=…` and `--list commit_slots=…` die with
   a pointer to the flag.
6. **Contiguity is positional: row k must be slot `c<k>`.** Options: collect
   ids then check set properties, vs assert each row's id in order. Chosen:
   positional — non-contiguous, duplicate, and out-of-order rows all reduce
   to one rule with a deterministic per-row finding.

## Proposed Code Changes

**`bin/seams.sh` — new helpers** (beside the canonical-path/front-matter
helpers, above `validate_record_artifact`); advances CH-002:

- `plan_slot_heading_count <file>` — count of exact
  `^## Planned Commits[[:space:]]*$` lines outside front matter.
- `plan_slot_table <file>` — first Planned Commits section as canonical
  TSV, one data row per line: `slot⇥scope⇥files⇥verification`. Canonical
  cell form: trimmed; `\|` unescaped to `|`; surrounding backticks
  stripped; embedded tabs flattened to spaces. Exit codes: `0` rows
  emitted; `1` no section; `2` malformed framing (header or separator row
  missing or not 4 columns, separator cells not `:?-+:?`); `3` raw `0x01`
  byte in the section (it is the tokenizer's escape sentinel). Output is
  buffered — nothing is emitted on non-zero exit.
- `slots_declared_n <value>` — the declared N as a plain decimal, else `0`.
- `slot_lint_findings <file>` — prints one finding per line, non-zero exit
  on any; silent success. Findings, in check order: `commit_slots` on any
  artifact other than a seam plan; invalid field (tag not `!!int`, value
  < 1, non-decimal); multiple Planned Commits sections; field without
  table; table without field; framing/control-byte failures from
  `plan_slot_table`; per-row findings — wrong column count, row k not
  `c<k>`, empty scope/files/verification cell; row count ≠ a validly
  declared N. Legacy short-circuit per Design Decision 2 precedes all
  table work.

**`bin/seams.sh` — wiring:**

- `validate_record_artifact`: after the existing kind/tier checks, run
  `slot_lint_findings` and `die` listing every finding — this single call
  covers `seams record` (record-time validation) and `cmd_author`
  (authoring), whose temp-file validation and preserved-draft-on-failure
  behavior are unchanged.
- `matter_check_file`: run `slot_lint_findings`; emit each finding through
  `_mc` so `seams matter --check` reports them as ordinary `FAIL` lines,
  exit 1.
- `cmd_author`: parse `--commit-slots <N>` (seam plans only; `N` matching
  `^[1-9][0-9]*$`); reject the key via `--set`/`--list` (Design
  Decision 5); write the field with yq as a number so the YAML tag is
  `!!int`; when the streamed body contains no Planned Commits heading,
  append the section skeleton — 4-column header, separator, and N
  placeholder rows `c1..cN`; when the body already carries the section,
  leave it untouched and let the lint judge it. Usage text for
  `seams plan|report` gains `[--commit-slots <N> (plan only)]`.

**`template/shared/` — the section's definition** (advances CH-002; docs
authors and reviewers read):

- `seam-plan-format.md`: new `### Planned Commits (slot-declaring plans)`
  subsection — one row per planned commit (slot id, scope, files/symbols,
  minimal verification command); rows exactly `c1..cN` matching
  `commit_slots: N`; table required for any declared N including 1,
  omission legal only for legacy plans; field-without-table,
  table-without-field, and mismatch rejected by `seams matter --check` and
  at record time; more than 5 rows ⇒ the plan reviewer directs a split
  (review guidance — the CLI accepts any N ≥ 1); the escaping grammar of
  Design Decision 3.
- `seam-plan-template.md`: commented `# commit_slots: 2` line in the
  front-matter skeleton plus a `## Planned Commits` example section.
- `front-matter.md`: `commit_slots` as optional static identity — unquoted
  integer ≥ 1 written by `seams plan --commit-slots N`; absent means legacy
  single-commit seam; slot records and lifecycle are documented by later
  seams (CH-005 owns the full rewrite).
- Regenerate via `./install.sh`; commit template sources + `build/` +
  `checksums.txt` together (root `AGENTS.md`).

## Production Deploy Safety

Tooling-and-docs repo; no deploy surface. Branch from `origin/main`, PR
targets `main` per the front-matter `merge_strategy` and **Branching
Strategy**.

## Test Plan

New suite `tests/seams-slot-scenarios.sh` (harness style of
`seams-record-scenarios.sh`); names and expected outcomes:

- `authoring_composes_field_and_skeleton` — `seams plan --commit-slots 3`
  writes `commit_slots: 3` with YAML tag `!!int` and a 3-row skeleton;
  a body already carrying the section gets no second one.
- `explicit_one_slot_passes` — `commit_slots: 1` with its one-row table
  passes authoring, `matter --check`, and record validation.
- `author_mismatch_refused` — `--commit-slots 3` with a 2-row body dies
  citing the row-count finding; no file is written.
- `field_without_table`, `table_without_field`, `mismatched_pair` — each
  fails `matter --check` and record time with the same finding (FR-2).
- `non_contiguous_rows` (`c1,c3`), `duplicate_rows` (`c1,c1`) — rejected
  citing the expected slot id per Design Decision 6.
- `invalid_field_values` — quoted `"3"`, `null`, `0`: each rejected on the
  tag/floor findings of Design Decision 4.
- `malformed_table` — missing separator, wrong column count, empty cell,
  multiple sections, raw `0x01` byte: one finding each.
- `commit_slots_on_non_plan` — a seam report carrying the field is
  rejected.
- `legacy_byte_identical` — `seams matter --check` on a legacy plan (no
  field, no table): exit 0 and byte-identical stdout/stderr versus the
  pre-change output (FR-11).

Verification (per **Verification Policy**, verifier-run):

- `bash tests/seams-slot-scenarios.sh`
- `bash tests/seams-record-scenarios.sh`, `bash tests/seams-entry-scenarios.sh`,
  `bash tests/seams-route-scenarios.sh` — unchanged expected outputs are the
  legacy-compat net
- `bash tests/seams-install-scenarios.sh` — template regeneration
- `shellcheck bin/seams.sh`

Slow path not needed: no lifecycle, ledger, or git-facing behavior changes.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Lint fires on a legacy plan (false positive) | Byte-compat broken; every existing flow fails validation | Agent may decide | Addressed — legacy short-circuit (Design Decision 2); existing suites unchanged as the regression net |
| Canonical cell grammar redefined when CH-003 lands hashing | FR-4's stale-capture defense hashes different bytes than FR-5 snapshots | Agent may decide | Addressed — tokenizer and grammar land here (Design Decision 3); CH-003 consumes, never redefines |
| awk/yq dialect drift across dev machines (macOS awk, yq versions) | Parser or tag check behaves differently per machine | Agent may decide | Addressed — POSIX awk only, same yq invocation patterns as existing helpers; scenario suite pins observable behavior |
| Escaping grammar surprises authors (`\|`, backticks) | Rows silently canonicalize to something other than what was reviewed | Agent must check instructions | Addressed — grammar documented in `seam-plan-format.md`; empty-cell/framing/control-byte lints fail loud, never coerce |
