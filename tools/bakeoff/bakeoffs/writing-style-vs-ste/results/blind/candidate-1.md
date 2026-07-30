---
artifact: seam_plan
issue: hybrid-seams
seam_id: "0002"
title: "Slot declaration is an authorable, lintable plan contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: changes validation behavior on the `seams matter --check` and record paths with an absolute byte-compatibility contract every future plan depends on."
checklist_ids: ["CH-002"]
branch: "feat/hybrid-seams-0002-slot-declaration-lint"
pr_strategy: "pr_per_seam"
seam_pr_shape: "stacked_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-07-21-hybrid-seams-commit-slots.md
description: "Every later slot seam (CH-003 records, CH-004 surfaces) builds on a plan contract that must exist and be enforced first — and the canonical row serialization defined here is the one CH-003 hashes and snapshots."
summary: "Adds the commit_slots field, the Planned Commits table, one shared lint enforcing their pairing, and the authoring flag that composes both."
key_points:
  - "One findings function feeds authoring, record-time validation, and matter --check — rules cannot drift."
  - "Legacy plans execute only a field-presence check and heading probe; byte-compat is structural, not tested-in."
  - "Canonical row TSV pinned now; CH-003 hashes exactly this serialization."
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
risk_flags: ["legacy-byte-compat"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-22"
---

# Seam Plan: 0002 - Slot declaration is an authorable, lintable plan contract

Front matter above is the skim index. Sections below are the full reviewable
body.

## Human Summary

A seam plan can now declare, up front, the ordered commits it will produce —
a `commit_slots` count plus a Planned Commits table — and the CLI enforces
that the two agree before any review or record accepts the plan. This is the
first slot seam: without an enforced declaration contract, the CH-003 slot
lifecycle has nothing reviewed to bind records to. Observably: `seams plan`
gains `--commit-slots N`, and `seams matter --check` rejects malformed slot
declarations; plans that declare nothing behave exactly as today.

**Tier 3 change:** new validation on the `seams matter --check` and
record-time paths, carried by `slot_lint_findings` in `bin/seams.sh`, under a
byte-identical guarantee for every existing (legacy) plan. Blast radius:
authoring and lint only — no stage, record type, or ledger fact changes; slot
records, `seams verify --slot`, and row snapshots are CH-003.

## Discovery Summary

- No Planned Commits parsing exists; `seams matter --check` validates static
  identity fields only, printing one finding per line via its `_mc` helper —
  the natural sink for slot findings.
- `cmd_plan` routes through `cmd_author`: body streams from stdin, front
  matter is composed with `yq`, and the artifact is validated
  (`validate_record_artifact`) on a temp file before an atomic `mv` — a
  rejected plan leaves no file. Skeleton composition and authoring lint slot
  in before that `mv`.
- `yq` exposes YAML type tags, so an unquoted integer (`!!int`) is
  distinguishable from `commit_slots: "3"` — the field's typing is
  enforceable, not advisory.
- `cmd_record` already re-validates the artifact file before accepting a
  record; the record-time lint hook lands there, not in a new path.
- Table cells will carry shell commands containing pipes and backticks;
  Markdown-table tokenization is therefore a real design surface, not a
  detail (Design Decision 4).

## Seam Boundary

- **Smallest slice now**: one commit — the declaration contract end to end:
  `--commit-slots` authoring, `commit_slots` field, table parser, shared
  lint, format/template docs, tests. This plan itself is legacy (no
  `commit_slots`): it ships the contract it cannot yet use.
- **Checklist coverage**: CH-002 in full.
- **Explicit non-scope**: slot records and lifecycle (CH-003), `seams
  state`/`progress`/`diff` surfaces (CH-004), process and prompt docs beyond
  the three format files below (CH-005/CH-006).
- **Why this is not smaller**: a field without a parser, or a parser without
  the authoring flag, is an unenforceable half-contract; the compatibility
  rule (FR-11) is only testable with the probe, the lint, and the authoring
  path present together.

## Tier Rationale and Gates

- **Tier evidence**: behavior-adjacent change on the `matter --check` and
  record validation paths, plus a schema-like contract (field + table + lint)
  every future plan consumes — Tier 3 per **Approval Tiers**.
- **Gate impact**: plan-reviewer approval plus `/discuss` human plan approval
  before implementation; report-reviewer approval plus `/discuss` human
  approval before the final commit and any publication.
- **Risk alignment**: the matrix below is dominated by the byte-compat
  guarantee and the serialization CH-003 inherits — both Tier 3 concerns; no
  bundled unrelated scope.

## Design Decisions

1. **One findings function, three consumers.**
   *Options*: per-surface checks (authoring, record, `matter --check`) vs one
   `slot_lint_findings` all three call.
   *Chosen*: one function.
   *Rationale*: same grounds as the `legal_records` single-routing invariant
   (master plan, Invariants) — split rules drift, and FR-2 requires authoring
   and record-time to reject identically.
2. **Legacy detection is probe-first, structural.**
   *Options*: always parse the table and branch on emptiness vs a
   field-presence check + exact-heading count probe that short-circuits
   before any row parsing.
   *Chosen*: probe-first.
   *Rationale*: the compatibility rule (master plan, Desired End State)
   demands row parsing is *never invoked* for legacy plans — byte-compat by
   construction, with existing expected outputs as the net, not the proof.
3. **Canonical row serialization is pinned in this seam.**
   *Options*: defer canonicalization to CH-003 (which hashes rows) vs define
   it here in the parser output.
   *Chosen*: define here — `plan_slot_table` emits the canonical TSV.
   *Rationale*: FR-4/FR-5 mandate one hash scheme end to end; a second
   serialization invented later is exactly the drift the master plan forbids.
   CH-003 hashes this output verbatim.
4. **Tokenizer handles escaping inside the parser, once.**
   *Options*: naive `|` split (breaks on piped shell commands in
   Verification cells) vs full Markdown parsing vs a sentinel-based
   tokenizer.
   *Chosen*: sentinel tokenizer — `\|` maps through a 0x01 sentinel to a
   literal `|`; a raw 0x01 byte in the section is rejected outright.
   *Rationale*: Verification cells are exact shell commands; escaping must
   round-trip, and rejecting the sentinel byte is cheaper and safer than
   collision-proofing it.
5. **Dedicated `--commit-slots` flag; the `--set` long tail is blocked for
   this key.**
   *Options*: reuse `--set commit_slots=N` vs a typed flag.
   *Chosen*: typed flag; `--set`/`--list commit_slots=…` die with
   `use --commit-slots <N>`.
   *Rationale*: `--set` writes strings; the field must be an unquoted YAML
   integer or downstream integer comparisons silently misbehave.
6. **Skeleton composed only when the body lacks the heading.** Only
   reasonable approach: FR-2 says "when absent from the supplied body", and
   overwriting an author-supplied table would destroy reviewed content.

## Proposed Code Changes

### `bin/seams.sh` — parsing and lint (new functions)

- `plan_slot_heading_count <file>`: count of exact `## Planned Commits`
  headings outside front matter. awk, no row parsing — the entire cost a
  legacy plan pays (with the field-presence check).
- `plan_slot_table <file>`: emit the first Planned Commits section's table as
  canonical TSV, one line per data row, 4 cells (slot id, scope, files,
  verification). Canonical cell form: trimmed; `\|` unescaped to `|`;
  interior tabs collapsed to spaces; one surrounding backtick pair stripped.
  Exit codes: `1` no section, `2` bad framing (header not exactly 4 columns,
  invalid `---` separator row, or fewer than 2 pipe rows), `3` raw 0x01 byte
  in the section. Header, separator, and data rows share one tokenizer
  (Design Decision 4).
- `slots_declared_n <value>`: digits-only string → integer, anything else →
  `0`. Shared guard for every consumer of the field.
- `slot_lint_findings <file>`: the single rule source (Design Decision 1).
  Prints one finding per line to stdout; nonzero exit iff any. Rules:
  - `commit_slots` on a non-`seam_plan` artifact → `'commit_slots' belongs
    only in seam plans`.
  - Seam plan, no field, zero headings → clean return, nothing else executed
    (legacy short-circuit, Design Decision 2).
  - Field present: YAML tag must be `!!int` (rejects quoted values), value
    ≥ 1, plain decimal.
  - Field without any heading; heading/table without the field; more than
    one `## Planned Commits` section — each a finding.
  - Table framing errors mapped from `plan_slot_table` exit codes (framing
    message for `2`, control-byte message for `3`).
  - Per row: exactly 4 columns; slot id of row *k* must be `c<k>` (this one
    check rejects non-contiguous, duplicate, and out-of-order ids); scope,
    files, and verification cells non-empty.
  - Row count must equal `commit_slots` when the field parsed valid.

### `bin/seams.sh` — consumer hookups (existing functions)

- `cmd_author` (`cmd_plan` path): accept `--commit-slots <N>`
  (`seam_plan` only, `^[1-9][0-9]*$`); write `commit_slots` as an unquoted
  integer via `yq`; when the streamed body has no `## Planned Commits`
  heading, append the skeleton — `| Slot | Scope | Files | Verification |`
  header, separator, one `c1..cN` row of TODO cells each; block
  `--set`/`--list` for the key (Design Decision 5); run
  `slot_lint_findings` on the composed temp file and die listing findings
  before the atomic `mv` — no partial artifact.
- `validate_record_artifact`: for non-plan artifacts, reject a stray
  `commit_slots` via `slot_lint_findings`.
- `cmd_record`: lint seam plans with `slot_lint_findings` before accepting
  any record; die with the findings block (FR-2 record-time enforcement).
- `cmd_matter --check`: emit each `slot_lint_findings` line through the
  existing `_mc` finding printer. Legacy plans hit only the probe pair, so
  stdout, stderr, and exit code are byte-identical to today.

### Templates (source; regenerate via `./install.sh`)

- `template/shared/seam-plan-format.md`: new **Planned Commits
  (slot-declaring plans)** section — one row per planned commit (slot id,
  one-line scope, files/symbols, minimal verification command); rows exactly
  `c1..cN` matching `commit_slots: N`; required for any declared N including
  1, omitted only by legacy plans; field-without-table, table-without-field,
  and mismatch each rejected; `\|` escaping and backtick-stripping rules;
  more than 5 rows ⇒ the plan reviewer directs a split (review guidance, not
  a CLI limit).
- `template/shared/seam-plan-template.md`: commented `# commit_slots: 2`
  line in the front-matter skeleton plus a `## Planned Commits` section with
  the 4-column header and example rows.
- `template/shared/front-matter.md`: `commit_slots` documented as optional
  static identity — unquoted integer ≥ 1, written by
  `seams plan --commit-slots N`; absence = legacy single-commit seam.
- Commit template sources + regenerated `build/` + `manifest.txt` +
  `checksums.txt` together (Invariants, master plan).

## Production Deploy Safety

Tooling + docs only; no runtime deploy surface. Branch from `origin/main`,
PR targets `main` per **Branching Strategy**. Backout is a revert — the field
is additive front matter and legacy behavior is untouched.

## Test Plan

New hermetic scenario suite `tests/seams-slot-scenarios.sh` (temp-repo style
of `tests/seams-author-scenarios.sh`):

- **Authoring**: `seams plan --commit-slots 3` writes `commit_slots: 3`
  (unquoted `!!int`) and a 3-row skeleton table; a body already carrying the
  section is not overwritten; `--set commit_slots=3` and
  `--list commit_slots=3` rejected; `--commit-slots` on `seams report`
  rejected; `--commit-slots 0` and non-integer rejected; a composed plan
  failing lint leaves no artifact file.
- **Lint positives**: explicit `commit_slots: 1` with its one-row table
  passes `matter --check`; a filled 3-slot plan passes.
- **Lint negatives** (each fails with the specific finding): field without
  table; table without field; `commit_slots: 3` with 2 rows; non-contiguous
  rows (`c1`,`c3`); duplicate rows (`c1`,`c1`); quoted `commit_slots: "3"`;
  `commit_slots: 0`; empty scope/files/verification cell; wrong column
  count; two `## Planned Commits` sections; raw 0x01 byte in the section.
- **Escaping round-trip**: a Verification cell containing `\|` and
  surrounding backticks canonicalizes to the literal command.
- **Byte-compat (FR-11)**: `matter --check` on legacy fixture plans —
  stdout, stderr, exit code identical to pre-change captures; `seams record`
  on a legacy plan unchanged.
- **Record-time**: `seams record` against a mismatched declared plan
  rejected with the findings block.

Verification (per **Verification Policy**, verifier-run):
`bash tests/seams-slot-scenarios.sh`, `bash tests/seams-record-scenarios.sh`,
`bash tests/seams-author-scenarios.sh`,
`bash tests/seams-install-scenarios.sh` (template regeneration),
`bash tests/run-all-scenarios.sh`; shellcheck-clean on `bin/seams.sh`. Slow
path not needed — no external services.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Lint executes on the legacy `matter --check`/record path | Byte-compat guarantee (FR-11) broken; every existing plan drifts | Agent must check instructions | Addressed — probe-first short-circuit (Design Decision 2); existing expected outputs as regression net |
| Canonical TSV form is wrong for CH-003 hashing | Second serialization scheme; ledger snapshots and row hashes mismatch reviewed rows | Agent must check instructions | Addressed — serialization pinned in `plan_slot_table` (Design Decision 3); CH-003 consumes it verbatim |
| Tokenizer diverges between header/separator and data rows | Rows pass authoring but fail later validation | Agent may decide | Addressed — one tokenizer for all rows (Design Decision 4) |
| 0x01 sentinel collides with file content | Corrupt canonical cell accepted silently | Agent may decide | Addressed — raw 0x01 in the section is a hard rejection, never canonicalized |
| Quoted or float `commit_slots` slips through | String-typed field breaks integer comparisons downstream | Agent may decide | Addressed — `!!int` tag check + dedicated flag; `--set` path blocked for the key |
| Skeleton TODO rows pass lint and reach review unfilled | Reviewer wastes a round on placeholder scope | Agent may decide | Addressed — cells are non-empty so lint passes by design; catching placeholders is plan review's job (CH-006 reviewer prompt), not a CLI rule |
