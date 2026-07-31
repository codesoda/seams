---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front matter"
tier: 3
tier_rationale: "Tier 3 because the rule changes which artifacts pass validation at the record gate that guards the human approval path, per **Approval Tiers** (behavior change)."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-human-approval"
pr_strategy: "single_pr"
seam_pr_shape: single_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "Today `requires_human_approval` is validated by a string comparison on `fm_get` output, so a quoted boolean, an explicit null, and an empty value all pass, while `fm_load` reads the raw literal and drives the human gate from it. This seam replaces that comparison with one tag-aware rule shared by every validation entrance so the value `fm_load` reads is always a real YAML boolean."
summary: "Replace the string-compare check on requires_human_approval with one tag-aware rule enforced at every artifact kind and every validation entrance."
key_points:
  - "One helper, two call sites: validate_record_artifact and matter_check_file, hoisted above the seam_scope early return."
  - "--set and --list refuse the reserved key at parse time and name --requires-human; no new flag."
  - "Legacy artifacts carrying a quoted value start failing at record time by design; no migration."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/front-matter.md
  - tests/seams-front-matter-scenarios.sh
  - tests/seams-author-scenarios.sh
  - tests/seams-record-scenarios.sh
  - CHANGELOG.md
  - manifest.txt
  - checksums.txt
risk_flags: [validation-contract-tightening, human-gate-derivation, regenerated-distribution-artifacts]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front matter

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

SEAMS decides whether a piece of work needs a human sign-off partly from a
single front-matter field, and today that field is trusted whenever it *looks*
right as text. This seam makes the field strictly typed: it may be left out, or
it may be a real yes/no value, and nothing else is accepted. It matters now
because the value the approval logic actually reads is the raw text, so a value
that merely reads as true can pass validation and still fail to raise the human
gate. Nothing changes for artifacts written by the tool — the observable change
is that a hand-edited or hand-written artifact with a mistyped value is rejected
with one clear message instead of being silently accepted.

**Tier 3 detail.** The behavior change is that `requires_human_approval` values
that pass validation today — `"true"`, `'false'`, `null`, and an empty value —
are rejected from this seam onward, at `seams matter --check`, `seams record`,
and `seams plan|report`. The Proposed Code Changes entry carrying it is
`bin/seams.sh` / `human_approval_findings`, called from
`validate_record_artifact` and `matter_check_file`. Blast radius: which
artifacts pass validation, and only that. No stored data changes, no ledger
schema change, no artifact rewrite, and existing artifacts that omit the field
or spell it `true`/`false` are unaffected.

## Discovery Summary

- The rule already exists twice, in drifted form. `validate_record_artifact`
  (`bin/seams.sh:1796`) and `matter_check_file` (`bin/seams.sh:3059`) each run
  `case "$required" in ""|true|false)` over `fm_get` output, with different
  wordings ("must be boolean" vs "must be boolean (got '…')").
- That comparison is type-blind in exactly the ways VAL-001 names. Measured
  against the `yq v4.53.2` in this checkout, `fm_get` returns `true` for both
  `true` and `"true"`, and `""` for a missing key, an explicit `null`, and an
  empty value — so quoted booleans, null, and empty all pass today.
- Three forms VAL-001 lists already fail today and must keep failing: `0`
  (`fm_get` → `0`), `[a, b]`, and `{a: 1}`. `True` also already fails: `yq`
  preserves scalar text, so `fm_get` returns `True` verbatim.
- Both entrances skip the field entirely for `seam_scope`: each returns before
  the check (`bin/seams.sh:1790-1794` and `bin/seams.sh:3039-3055`).
- The value is read for real work in two places, both through `fm_load`, which
  is pure bash and stores the *raw* literal: `artifact_stage` sets
  `ART_REQ_HUMAN` on `"$FM_requires_human_approval" == "true"`
  (`bin/seams.sh:1832`), and `plan_supports_report` gates a report on the same
  string (`bin/seams.sh:1375`). A `True` that validated would therefore parse
  as a boolean and still leave the human gate unarmed.
- `seams plan|report` never hand-writes the field: `cmd_author` composes front
  matter with `yq` (`bin/seams.sh:2670`), forces `req_human=1` for Tier 3
  (`:2668`), and applies `--requires-human` via
  `.requires_human_approval = true` (`:2679`) — an unquoted boolean in both
  cases. Reports omit the field unless `--requires-human` is passed.
- `--set` is the hole: it assigns with `.[strenv(K)] = strenv(V)`
  (`bin/seams.sh:2645`), so `--set requires_human_approval=true` writes the
  quoted string that today's check accepts. `--list` appends a sequence. Both
  already reserve `commit_slots` at parse time (`:2573`, `:2579`).
- `cmd_author` writes the composed artifact to `$dir/.author.XXXXXX` *before*
  `validate_record_artifact` (`bin/seams.sh:2699-2700`), and `die` exits the
  process, so the `trap … RETURN` at `:2696` never fires on a validation
  failure and the temp file is left in the artifact folder. Pre-existing, and
  the reason the new `--set`/`--list` guard belongs in the parse loop.
- `seams record` validates before it touches the ledger: `cmd_record` calls
  `validate_record_artifact` at `:2206` and `record_append` only at `:2506`.
- No existing test fixture carries a value this rule would newly reject. Every
  fixture uses unquoted `false` (`tests/seams-record-scenarios.sh:143`,
  `tests/seams-slot-scenarios.sh:118,399,425`) or omits the field entirely
  (`tests/seams-route-scenarios.sh:123`, master-plan fixtures).
- The config partials under `template/config/` describe the example downstream
  Rust project (cargo, bugatti), not this checkout. Verification here is the
  shell suites: `tests/run-all-scenarios.sh` globs `tests/seams-*-scenarios.sh`
  (`tests/run-all-scenarios.sh:6`), so a new suite is auto-discovered.

## Seam Boundary

- **Smallest slice now**: one shared typed rule for `requires_human_approval`
  in `bin/seams.sh`, wired into both validation entrances for all four artifact
  kinds; a reserved-key guard for `--set`/`--list` in `cmd_author`; the matching
  contract sentence in `template/shared/front-matter.md`; an `[Unreleased]`
  changelog entry; regenerated distribution artifacts; new matrix and CLI tests.
  One commit.
- **Checklist coverage**: VAL-001, in full.
- **Explicit non-scope**: no other front-matter field is typed by this seam;
  `tier`, `commit_slots`, and `seam_kind` keep their current checks. `fm_get`,
  `fm_load`, `artifact_stage`, `plan_supports_report`, ledger schema, and the
  `seams state` route are untouched. No migration and no rewrite of existing
  artifacts.
- **Why this is not smaller**: `checksums.txt` covers `bin/seams.sh` and every
  `build/pi/agents/*.md` (`manifest.txt:1,66`), so a CLI-only commit would ship
  checksums that contradict its own tree. Landing the rule without its tests
  would also leave a validation tightening unproven at the gate that approves it.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 — "Behavior / schema change …
  permission changes". Input that validates today stops validating, at the
  `seams record` gate that decides whether an artifact may advance toward the
  human approval it declares. Not Tier 1 (this is not docs/config/test-only)
  and not Tier 2 (it is not behavior-preserving).
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication. Single commit, so no
  slot list is under approval.
- **Risk alignment**: the risk matrix has one Tier-3-shaped entry — legacy
  artifacts carrying a quoted value fail at record time. It is a deliberate
  consequence of VAL-001, not a bundled concern, so no split applies.

## Design Decisions

**One shared helper vs two inline checks.**
Options: keep the check inline at both entrances; add one helper both call;
extend `fm_load` to normalize the value.
Chosen: one helper, `human_approval_findings <file>`, placed immediately above
`validate_record_artifact` (currently `bin/seams.sh:1785`), after
`slot_lint_findings`.
Rationale: the two inline copies already drifted in wording, which is the
concrete failure mode "one shared rule" is meant to prevent. Extending
`fm_load` is forbidden by acceptance criterion 4 and would move a lint into the
hot path that `seams state`, `progress`, and `info` all traverse.

**Contract of the helper.** Reads only `fm_block "$1"`. Prints at most one
finding line on stdout. Returns 1 when a finding exists, 0 when the field is
legal or omitted. This mirrors `slot_lint_findings` (`bin/seams.sh:1684`),
consumed as `if ! findings="$(…)"` at `:1810` and `:3086`, so both entrances
reuse a pattern they already implement.

**Type test: YAML tag, not string comparison.**
Options: compare `fm_get` output (status quo); regex the raw front-matter line
in bash for zero forks; ask `yq` for the tag.
Chosen: one `yq` call over the front-matter block returning three fields joined
by tabs — `has("requires_human_approval")`, `.requires_human_approval | tag`,
and `.requires_human_approval | @yaml`.
Rationale: only the tag separates `true` from `"true"`, and only `has()`
separates an omitted field from an explicit `null` — both return `!!null` on
`yq v4.53.2`. A bash regex would reimplement YAML scalar scanning for comments,
quoting styles, and block scalars. The cost is one `yq` fork per artifact,
against the twelve-plus `fm_get` forks `matter_check_file` already makes per
file. Both callers validate `tag == "!!map"` before this point
(`bin/seams.sh:1788`, `:3028`), so `has()` is always applied to a map.

**Legal iff**: field 1 is `false` (omitted), or field 2 is `!!bool` **and**
field 3 is exactly `true` or `false`.

**Rejecting `True` and `TRUE` although their tag is `!!bool`.**
Options: accept any `!!bool` tag; require the canonical lowercase literal too.
Chosen: require the literal.
Rationale: two independent reasons. First, `fm_get` returns `True` verbatim, so
today's check already rejects it at both entrances — accepting it would be a
loosening, and criterion 3 requires existing behavior to stay identical.
Second, `fm_load` stores the raw literal and both consumers compare it to the
string `true` (`bin/seams.sh:1375`, `:1832`), so a validated `True` would
declare a human gate that `ART_REQ_HUMAN` never arms. Criterion 1's accept list
is exactly "unquoted `true` or `false`", which this satisfies.

**One diagnostic string, emitted by both entrances.**
Chosen text:
`requires_human_approval must be an unquoted YAML boolean written as true or false (got !!str 'true')`
The tag and the literal are the observed values. The literal is the `@yaml`
rendering with newlines collapsed to single spaces, truncated to 40 characters
with a trailing `...` when longer.
Rationale: the tag alone cannot distinguish `True` from `true`, and the raw
literal alone cannot distinguish `"true"` from `true`; both are needed for the
message to name what was actually wrong. Truncation keeps the message
single-line and deterministic for block sequences and maps.
`matter_check_file` emits it through `_mc` (prefix `  FAIL `); the record and
author paths pass the same string to `die`.

**Call sites: hoist above the `seam_scope` early return.**
Options: add the call inside each artifact-kind branch (four sites per
entrance); hoist to one site per entrance.
Chosen: hoist.
Rationale: criterion 1 requires identical treatment across all four kinds, and
one call site per entrance makes that structural rather than a rule repeated
four times. In `validate_record_artifact`, the call goes immediately after the
artifact-kind `case` (`bin/seams.sh:1790`) and before the `seam_scope` branch;
lines `1796-1797` are deleted. In `matter_check_file`, it goes immediately after
the `issue` check (`:3040`) and before the `seam_scope` branch; lines
`3059-3060` are deleted.

Two call sites cover all three entrances: `seams record` reaches the rule via
`cmd_record:2206`, `seams plan|report` via `cmd_author:2700` on the composed
temp file, and `seams matter --check` via `matter_check_file`. Grep finds no
other reader outside `fm_load` and its two consumers.

**`--set`/`--list` guard at parse time, not compose time.**
Options: reject the reserved key while parsing arguments; let the composed
artifact fail the new type rule.
Chosen: parse time, mirroring the `commit_slots` guards at `bin/seams.sh:2573`
and `:2579`.
Rationale: compose-time rejection writes `$dir/.author.XXXXXX` first and then
`die`s, and the `RETURN` trap at `:2696` does not run on process exit — the
rejection would litter the artifact folder. Criterion 3 also asks for a message
that names the typed path, which a generic type diagnostic cannot give. The
guard lives in the argument loop only, so the internal
`set_keys+=("length_waiver")` append at `:2646` is unaffected.

**Single commit, no `commit_slots`.**
Options: two slots (CLI plus tests, then docs plus regenerated distribution);
one commit.
Chosen: one commit.
Rationale: `checksums.txt` binds `bin/seams.sh` and the rendered agents, and
AGENTS.md requires source and regenerated artifacts in the same commit. Any
split lands an intermediate commit whose committed checksums contradict its
tree, which is exactly the failure the regeneration rule exists to prevent.

## Proposed Code Changes

### `bin/seams.sh` (VAL-001)

- **New `human_approval_findings <file>`**, inserted between
  `slot_lint_findings` and `validate_record_artifact` (currently line 1785).
  Contract, tag test, legality condition, and diagnostic string as pinned in
  Design Decisions. No global state, no writes, no `project_root` dependency.
- **`validate_record_artifact`** — delete lines 1796-1797; call the helper
  after the artifact-kind `case` and before the `seam_scope` branch, on failure
  `die`ing with the helper's finding verbatim. Ordering is unchanged relative
  to the closed-front-matter and `!!map` checks above it.
- **`matter_check_file`** — delete lines 3059-3060; call the helper after the
  `issue` check and before the `seam_scope` branch, routing the finding through
  `_mc` so it counts toward `bad` and prints under the existing `FAIL` prefix.
- **`cmd_author` argument loop** — extend the `--set` case (line ~2570) and the
  `--list` case (line ~2576) to reject the key `requires_human_approval`:
  - `--set` → `die "requires_human_approval is typed: use --requires-human (Tier 3 plans set it automatically); --set writes strings"`
  - `--list` → `die "requires_human_approval is typed: use --requires-human (Tier 3 plans set it automatically); --list writes sequences"`
- **Unchanged, deliberately**: `--requires-human` (`:2565`), the Tier 3
  auto-set (`:2668`), both `yq` front-matter composers (`:2670`, `:2674`), the
  boolean assignment at `:2679`, `fm_get`, `fm_load`, `artifact_stage`,
  `plan_supports_report`, and `usage_full` (no new flag to document).

### `template/shared/front-matter.md` (VAL-001, criterion 5)

Add one bullet to the **Rules** section stating that
`requires_human_approval` may be omitted; that when present it must be an
unquoted `true` or `false`; that quoted booleans, `null`, an empty value,
numbers, sequences, and maps are rejected at `seams matter --check`,
`seams record`, and `seams plan|report`; and that the typed value is written by
`--requires-human` or by the Tier 3 default, never by `--set`. The existing
line 74 paragraph and `seam-plan-format.md:12` remain accurate and are not
edited.

### `CHANGELOG.md` (criterion 5)

Add a `### Fixed` subsection under the existing empty `## [Unreleased]`
(line 8) describing the tightened rule and naming the four forms that stop
validating. No `VERSION` bump — releases are a separate commit per AGENTS.md.

### Regenerated distribution artifacts (criterion 5)

Run `./install.sh` from the repo root, per AGENTS.md. It runs `build.sh`
(re-inlining `front-matter.md` into the five agents that include it —
`seam-planner`, `seam-plan-reviewer`, `seam-implementer`, `seam-reporter`,
`seam-report-reviewer`), then regenerates `manifest.txt` and `checksums.txt`,
which also covers the changed `bin/seams.sh`. `build/pi/agents/*.md` is
generated output and is never hand-edited. `./build.sh` alone is not
sufficient — it leaves both index files stale.

## Production Deploy Safety

No service deploy. Distribution is the curl install, which downloads per
`manifest.txt` and verifies against `checksums.txt`
(`tests/seams-install-scenarios.sh:56-61`), so the commit must carry the
regenerated `build/`, `manifest.txt`, and `checksums.txt`. Branch from
`origin/main`, PR targets `main`; nothing is pushed before the Tier 3 report
gate.

## Test Plan

**New suite `tests/seams-front-matter-scenarios.sh`** — direct semantic matrix
for the shared rule, auto-discovered by `tests/run-all-scenarios.sh`. Hermetic
temp repos in the style of `tests/seams-record-scenarios.sh`.

- `scenario_requires_human_matrix` — for each artifact kind (`master_plan`,
  `seam_plan`, `seam_report`, `seam_scope`) × each value form, assert the
  verdict at both `seams matter --check` and `seams record`:
  - omitted, `true`, `false` → pass.
  - `"true"`, `'false'`, `""` → fail, tag `!!str`.
  - `null`, empty value → fail, tag `!!null`.
  - `0`, `1` → fail, tag `!!int`.
  - inline `[true]` and a block sequence → fail, tag `!!seq`.
  - `{a: 1}` → fail, tag `!!map`.
  - `True`, `TRUE` → fail, tag `!!bool`, literal named in the message.
  - `yes` → fail, tag `!!str`.
- `scenario_single_diagnostic` — a rejected artifact produces the diagnostic
  exactly once per `matter --check` run, identically worded at both entrances.
- `scenario_no_side_effects` — after a rejected `seams record`, artifact bytes,
  ledger bytes, and ledger line count are unchanged; a rejected `matter --check`
  leaves the artifact byte-identical (assertion shape as
  `tests/seams-record-scenarios.sh:1011-1016`).

**`tests/seams-author-scenarios.sh`** — CLI integration for the authoring path.

- `scenario_requires_human_typed_authoring` — `--tier 3` writes
  `requires_human_approval: true` unquoted; `--tier 1 --requires-human` writes
  `true`; `--tier 1` alone writes `false`; a report omits the field by default
  and writes `true` under `--requires-human`. Each authored front-matter block
  is compared byte-for-byte against the block the current binary produces, so
  criterion 3's "byte-identical" claim is asserted, not assumed.
- `scenario_reserved_authoring_key` — `--set requires_human_approval=true` and
  `--list requires_human_approval=true` both exit non-zero, both messages
  contain `--requires-human`, no artifact is created at the canonical path, and
  no `.author.*` file remains in the artifact folder.

**`tests/seams-record-scenarios.sh`** — one addition to `scenario_matter_check`:
a plan edited to `requires_human_approval: "true"` fails `--check` with the
tag-bearing diagnostic. Existing assertions in that scenario are unchanged.

**Verification commands.**

```
bash -n bin/seams.sh
bash tests/seams-front-matter-scenarios.sh
bash tests/seams-author-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/run-all-scenarios.sh
bash bin/gen-manifest.sh | diff -u manifest.txt -
```

The full suite is the gate: `seams-slot-scenarios.sh`,
`seams-route-scenarios.sh`, and `seams-e2e-scenarios.sh` all drive artifacts
through `record` and must pass with unchanged expected output. Slow-path
verification is not recommended — this checkout has no harness beyond those
shell suites, and the rule is fully observable from the CLI.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A legacy artifact on disk carries `requires_human_approval: "true"` or `null` | It stops recording mid-flight; fixing the field by hand changes the digest and stales prior approvals | Agent must confirm with user | Addressed — criterion 4 forbids a migration; the diagnostic names field, tag, and literal, and `seams state` prints the route after the fix |
| Hoisting the call adds the rule to `seam_scope`, which has never carried the field | A hand-written scope with a mistyped value newly fails at `record` and `--check` | Agent may decide | Addressed — omission stays legal; the matrix covers `seam_scope` explicitly |
| `True`/`TRUE` rejected although `yq` tags them `!!bool` | A caller believes a legal YAML boolean was refused | Agent must check instructions | Addressed — matches today's rejection and prevents the `fm_load` / `ART_REQ_HUMAN` mismatch; the message quotes the literal |
| One extra `yq` fork per artifact at both entrances | `seams matter --check --all` slows on a large seam folder | Agent may decide | Addressed — one fork per artifact against the twelve-plus `fm_get` forks `matter_check_file` already makes |
| `./install.sh` also refreshes `~/.seams` and `~/.local/bin` | The implementer's local install is replaced as a side effect of regenerating committed artifacts | Agent may decide | Addressed — AGENTS.md prescribes this path; inside the repo it touches only `build/`, `manifest.txt`, and `checksums.txt` |
| The commit lands without regenerated `checksums.txt` | Remote `curl` installs fail verification against a stale digest for `bin/seams.sh` | Agent must check instructions | Addressed — single commit, and `bash bin/gen-manifest.sh \| diff -u manifest.txt -` is in the verification set |
