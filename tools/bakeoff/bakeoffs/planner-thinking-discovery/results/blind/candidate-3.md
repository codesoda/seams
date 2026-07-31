---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front-matter contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because it changes the accept/reject behavior of every artifact validation entrance on the field that carries the human approval gate."
commit_slots: 2
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-approval-front-matter"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "The approval flag is validated today by a string comparison against fm_get output, which silently accepts a quoted boolean, an explicit null, and an empty value on every artifact kind. This seam replaces that comparison with one tag-based rule shared by all three validation entrances, so a present value is either a real YAML boolean or a deterministic rejection."
summary: "Enforce an unquoted lowercase YAML boolean for requires_human_approval at every validation entrance, keeping omission legal."
key_points:
  - "One new helper approval_flag_findings replaces the duplicated case statements in validate_record_artifact and matter_check_file."
  - "Quoted booleans, explicit null, and an empty value move from accepted to rejected; omitted stays legal."
  - "Verification is a new hermetic suite plus the unchanged existing suites and a regenerated distribution."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-approval-scenarios.sh
  - template/shared/front-matter.md
  - CHANGELOG.md
  - build/pi/agents/seam-implementer.md
  - build/pi/agents/seam-plan-reviewer.md
  - build/pi/agents/seam-planner.md
  - build/pi/agents/seam-report-reviewer.md
  - build/pi/agents/seam-reporter.md
  - manifest.txt
  - checksums.txt
risk_flags: [approval-gate-semantics, validation-entrance-behavior-change]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front-matter contract

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the field that marks an artifact as needing a human sign-off accept only a
real yes/no value, and reject anything that merely looks like one. Leaving the
field out stays legal, so nothing already written has to change. This advances
VAL-001, the first of the static validation contracts. Observably, an artifact
whose flag is written as text rather than as a boolean is now refused by the
lint command, by recording, and by the authoring commands, with one message
that names what was found; every other artifact behaves exactly as before.

**Tier 3 detail.** The behavior change is that `requires_human_approval: "true"`,
`: null`, and `:` with no value are accepted today and rejected after this seam.
The single entry carrying it is the new `approval_flag_findings` helper in
`bin/seams.sh`, consumed by `validate_record_artifact` and `matter_check_file`.
Blast radius is validation only: no ledger record, stored artifact, or derived
stage changes, and the seam writes no migration.

## Discovery Summary

The check exists twice today and is weaker than it reads. `validate_record_artifact`
(`bin/seams.sh:1796-1797`) and `matter_check_file` (`bin/seams.sh:3059-3060`)
both compare `fm_get "$f" '.requires_human_approval'` against `""|true|false`.
`fm_get` (`bin/seams.sh:1006`) is `fm_block | yq '.X // ""'`, so a quoted
`"true"` reaches the case as the bare string `true` and passes, and both an
explicit `null` and a key with no value reach it as `""` and pass as omitted.
Numbers, sequences, and maps already fail, through the fall-through arm.

`True` and `TRUE` are rejected today: `fm_get` prints the source spelling, so
they miss the `true` arm. Verified on yq v4.53.2. This matters because a
tag-only rule would newly *accept* them — yq tags `True` as `!!bool`, while
`artifact_stage` (`bin/seams.sh:1832`) and `plan_supports_report`
(`bin/seams.sh:1376`) both test the fm_load value with `== "true"`, so accepting
`True` would drop a human gate that is currently caught at the door.

The precedent for the fix already ships. `slot_lint_findings`
(`bin/seams.sh:1684`) validates `commit_slots` by YAML tag, emits findings on
stdout, and is consumed by both entrances — by `die` at `bin/seams.sh:1810-1812`
and by `_mc` at `bin/seams.sh:3083-3087`. Its message at `bin/seams.sh:1707` is
`commit_slots must be an unquoted YAML integer >= 1 (got tag '!!str')`.
`seam_scope` returns early from both entrances (`bin/seams.sh:1791` and
`bin/seams.sh:3040`) before the approval check, so scope artifacts are
unvalidated for this field today.

Both rejection surfaces are already ordered correctly. `cmd_record` validates at
`bin/seams.sh:2206`, before `record_append` and before `run_hooks seam_start`
(`bin/seams.sh:2527`); `cmd_author` validates a temp file at `bin/seams.sh:2700`
and only then `mv -f`s it into place at `bin/seams.sh:2709`.

Surprise worth pinning: a rejected `seams plan` leaves its `.author.XXXXXX`
temp file behind in the artifact folder, because the cleanup trap at
`bin/seams.sh:2697` is a `RETURN` trap and `die` exits. Reproduced in a scratch
repo with `seams plan ... --set tier=bogus`: the destination is absent and
`.seams/<issue>/.author.7ZYGkP` remains. This is pre-existing.

`template/shared/front-matter.md` is inlined into five built agents:
`seam-implementer`, `seam-plan-reviewer`, `seam-planner`, `seam-report-reviewer`,
`seam-reporter`. `bash bin/gen-manifest.sh` currently reproduces the committed
`manifest.txt` byte-for-byte.

## Seam Boundary

- **Smallest slice now**: two commits — the shared rule with its three entrance
  wirings and the new suite, then the shipped contract, changelog, and
  regenerated distribution.
- **Checklist coverage**: VAL-001 in full.
- **Explicit non-scope**: every other field's typing; `fm_get` and `fm_load`
  parsing; the `.author.XXXXXX` temp leak on a rejected author; any repair or
  rewrite of artifacts already on disk; the `template/shared/seam-plan-format.md`
  sentence about setting the flag for Tier 3, which stays true under the new rule.
- **Why this is not smaller**: the rule and its three call sites must land
  together or a documented shared entrance is not shared. The contract text and
  the built agents carrying it must land together per `AGENTS.md`, or a curl
  install ships prose that contradicts the CLI.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 covers behavior and permission
  changes. Inputs accepted today become hard failures at `seams record`, and the
  field decides whether `ART_REQ_HUMAN` is set at `bin/seams.sh:1832`, which is
  the human gate itself.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation, covering both declared slots; reviewer approval of the report
  plus a `/discuss` human approval before the final commit and any publication.
  Slot `c1` is a local-only work product recorded with `committing` then
  `committed --slot c1 --evidence <run-id>` from `seams verify --seam 0001 --slot c1`.
- **Risk alignment**: one matrix row sits above `Agent may decide`, and it is the
  tightening itself. Nothing unrelated is bundled with it.

## Design Decisions

**One shared findings helper vs. two typed case statements.**
Options: extend both existing `case` statements in place; add one
`approval_flag_findings <file>` helper consumed by both; fold the rule into
`slot_lint_findings`. Chosen: the helper. Extending both loses on evidence that
the duplication already drifted — `bin/seams.sh:1797` says
`requires_human_approval must be boolean` while `bin/seams.sh:3060` appends
`(got '$required')` — so the entrances do not agree on their output today.
Folding into `slot_lint_findings` loses because it returns early for every
artifact that is not a `seam_plan` (`bin/seams.sh:1691-1697`), while this rule
applies to all four kinds.

**YAML tag plus `has()` vs. the `fm_get` string.**
Options: keep `fm_get` and widen the case arms; read the node's tag. Chosen: the
tag. `fm_get`'s `// ""` collapses a quoted boolean onto the same string as a real
one and collapses explicit null onto absent, so no widening of the string case
can distinguish the required forms. `has()` is needed alongside the tag because
an absent key and a present `null` both report `!!null`; verified on yq v4.53.2.

**Tag `!!bool` alone vs. `!!bool` plus lowercase bytes.**
Options: accept any `!!bool`; accept `!!bool` whose scalar is exactly `true` or
`false`. Chosen: the second. `True` and `TRUE` are `!!bool` to yq but are rejected by
today's string case, and both `artifact_stage` (`bin/seams.sh:1832`) and
`plan_supports_report` (`bin/seams.sh:1376`) compare against the literal `true`.
Accepting any `!!bool` would loosen the field in exactly the direction that
silently loses a human gate. No CLI-authored artifact can hit this arm: yq
composes the field at `bin/seams.sh:2670` and `bin/seams.sh:2679` in lowercase.

**Reserved-field guard at parse time vs. relying on the new rule.**
Options: let `--set requires_human_approval=true` compose a string and be caught
by `validate_record_artifact`; reject it in the `--set`/`--list` arms. Chosen:
the parse-time rejection. Both setters write with `strenv(V)`
(`bin/seams.sh:2687` and `bin/seams.sh:2692`), so they can only produce `!!str`,
and the failure would otherwise read as a type complaint about a value the
caller wrote correctly. `commit_slots` already establishes the pattern in the
same two arms (`bin/seams.sh:2573` and `bin/seams.sh:2578`).

**New test suite vs. extending `seams-record-scenarios.sh`.**
Options: extend `scenario_matter_check`; add `tests/seams-approval-scenarios.sh`.
Chosen: the new suite. `tests/run-all-scenarios.sh` discovers suites by the glob
`tests/seams-*-scenarios.sh`, so a new file needs no registration, and the
existing suites keep their current expected output rather than absorbing a
matrix of 4 kinds by 13 forms.

## Proposed Code Changes

### `bin/seams.sh` — the shared rule

New function `approval_flag_findings`, placed immediately before
`validate_record_artifact`, beside `slot_lint_findings`.

```
approval_flag_findings <file>
  stdout: zero or more findings, one per line
  exit:   0 when clean, 1 when any finding fired
```

It reads presence, tag, and — only for a boolean node — the raw scalar in one yq
invocation over `fm_block`, per the fork-cost note at `bin/seams.sh:1011-1015`:

```bash
fm_block "$f" | yq -p yaml -oy -r \
  '(has("requires_human_approval") | tostring), (.requires_human_approval | tag), (.requires_human_approval | select(tag == "!!bool"))'
```

The `select` emits a third line only for a boolean node. Decision table,
exhaustive over the first two lines:

| `has()` | tag | Result |
| --- | --- | --- |
| `false` | any | clean — omission stays legal |
| `true` | `!!bool`, scalar `true` or `false` | clean |
| `true` | `!!bool`, any other scalar | finding 2 |
| `true` | anything else | finding 1 |

The two findings, verbatim, with `%s` bound to the observed tag and the observed
scalar respectively:

```
requires_human_approval must be an unquoted YAML boolean (got tag '%s')
requires_human_approval must be lowercase true or false (got '%s')
```

Exactly one finding fires per file. Observed tags: `!!null` for both an explicit
`null` and an empty value, `!!str` for a quoted boolean and for `yes` and `on`
under yq's YAML 1.2 core schema, `!!int` or `!!float` for a number, `!!seq` for
a sequence, `!!map` for a map.

### `bin/seams.sh` — entrance wiring

`validate_record_artifact` (`bin/seams.sh:1785`): delete the `required` local and
the two lines at `bin/seams.sh:1796-1797`. Call `approval_flag_findings` after
the artifact-kind case at `bin/seams.sh:1790` and before the `seam_scope` early
return at `bin/seams.sh:1791`, so all four kinds are covered. On a non-zero
return, `die` with the captured findings, matching the `slot_lint_findings` call
shape at `bin/seams.sh:1810-1812`.

`matter_check_file` (`bin/seams.sh:3022`): delete the two lines at
`bin/seams.sh:3059-3060` and call the helper after the artifact-kind case,
before the `seam_scope` early return at `bin/seams.sh:3040`. Route the finding
through `_mc`, so output keeps the existing `  FAIL <finding>` shape and the
`bad` counter drives the exit code. Guard both call sites on `$artifact` being
one of the four supported kinds, so a file with a missing or unknown `artifact:`
still reports exactly the one finding it reports today.

`cmd_author` (`bin/seams.sh:2545`): add beside the existing `commit_slots` guard
in the `--set` arm (`bin/seams.sh:2573`) and the `--list` arm
(`bin/seams.sh:2578`):

```
requires_human_approval is typed: use --requires-human (--tier 3 sets it automatically)
```

Nothing else in `cmd_author` changes: the composed default at
`bin/seams.sh:2670` and the Tier 3 promotion and `--requires-human` assignment at
`bin/seams.sh:2679` stay byte-identical, and no flag is added.

Untouched by name: `fm_get` (`bin/seams.sh:1006`), `fm_load`
(`bin/seams.sh:1039`), `artifact_stage` (`bin/seams.sh:1818`),
`plan_supports_report` (`bin/seams.sh:1368`), `record_append`
(`bin/seams.sh:2094`), and the ledger record schema.

### `template/shared/front-matter.md` — the shipped contract

Add one rule bullet to the `## Rules` list: `requires_human_approval` is
optional, and a present value must be an unquoted lowercase `true` or `false`.
Name the rejected forms — quoted boolean, `null`, empty value, number, sequence,
map — the three entrances that reject them, that the field is written by
`--requires-human` or `--tier 3`, and that `--set` and `--list` refuse it. This
file has no `docs/` mirror, so the `AGENTS.md` duplicate-standard rule is moot.

### `CHANGELOG.md` — `[Unreleased]`

Add a `### Changed` entry under `[Unreleased]` naming the three entrances, the
forms that move from accepted to rejected, and that omission stays legal. Do not
bump `VERSION` or open a dated section; per `AGENTS.md` both belong to the
release commit.

### Regenerated distribution

Run `./install.sh` from the repo root: it calls `build.sh` to re-render
`build/pi/agents/*.md` and regenerates `manifest.txt` and `checksums.txt`. The
five built agents that inline `front-matter.md` change. Do not hand-edit
anything under `build/`.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Shared typed rule and its three entrances, plus the new suite | `bin/seams.sh` (`approval_flag_findings`, `validate_record_artifact`, `matter_check_file`, `cmd_author`), `tests/seams-approval-scenarios.sh` | `bash tests/seams-approval-scenarios.sh` |
| c2 | Shipped contract, changelog, and regenerated distribution | `template/shared/front-matter.md`, `CHANGELOG.md`, `build/pi/agents/*.md`, `manifest.txt`, `checksums.txt` | `grep -q 'unquoted lowercase' build/pi/agents/seam-planner.md && diff -q manifest.txt <(bash bin/gen-manifest.sh)` |

## Production Deploy Safety

Nothing is deployed; the shipped artifact is the curl install. Branch from
`origin/main` and target `main` per **Branching Strategy**. The
`template/shared/front-matter.md` edit and the regenerated `build/`,
`manifest.txt`, and `checksums.txt` must land in commit `c2` together —
`AGENTS.md` states a source edit without a regenerated `manifest.txt` means
remote installs miss the change, and a stale `checksums.txt` fails download
verification outright.

## Test Plan

New suite `tests/seams-approval-scenarios.sh`: hermetic, per-scenario temp git
repos, following the conventions in `tests/seams-record-scenarios.sh`.

- `scenario_rule_matrix` — direct coverage of `approval_flag_findings` via
  `SEAMS_SOURCE_ONLY=1 source "$SEAMS"` in a subshell, the pattern already used
  at `tests/seams-slot-scenarios.sh:157`. All four artifact kinds crossed with
  the forms omitted, `true`, `false`, `True`, `TRUE`, `null`, empty, `"true"`,
  `'false'`, `yes`, `1`, `[true]`, `{a: true}`. Expected: exit 0 and no output
  for omitted, `true`, and `false` in every kind; exit 1 with exactly one line
  otherwise, naming the observed tag, or the lowercase finding for `True` and
  `TRUE`.
- `scenario_matter_check_entrance` — `seams matter --check` exits 1 and prints
  the finding under a `  FAIL ` prefix for one rejected form per artifact kind,
  prints `  ok` for the omitted and unquoted-boolean forms, and leaves the
  artifact's `shasum` unchanged across a failing check, matching
  `tests/seams-record-scenarios.sh:1012-1016`.
- `scenario_record_entrance` — `seams record <plan> --outcome approved` on a
  quoted-boolean plan exits non-zero, prints the finding, and leaves
  `.seams/<issue>/records/ledger.jsonl` byte-identical; the clean-form plan
  records normally afterward.
- `scenario_author_entrance` — `seams plan --set requires_human_approval=true`
  and `--list requires_human_approval=true` each exit non-zero with the
  `use --requires-human` message and leave the destination absent. Asserts the
  destination only; the `.author.XXXXXX` temp is pre-existing and out of scope.
- `scenario_typed_path_unchanged` — `--tier 3` and `--tier 1 --requires-human`
  each write `requires_human_approval: true` unquoted, plain `--tier 1` writes
  `false` unquoted, and all three pass `seams matter --check`.

Verification commands, in order:

```bash
bash tests/seams-approval-scenarios.sh
bash tests/run-all-scenarios.sh
./install.sh && git status --porcelain
```

`bash tests/run-all-scenarios.sh` is the extended pass the verifier owns and
must exit 0 with every suite at exit 0; it covers the record, author, slot, and
route suites that assert existing front-matter behavior. `./install.sh` followed
by an empty `git status --porcelain` proves the regenerated distribution is
committed rather than stale. No slow-path verification beyond the full suite is
recommended: the seam adds no runtime path.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An artifact in a live project carries a quoted, null, or empty flag | Its next `seams record` is refused until a human retypes one line | Agent must confirm with user | Addressed — this is the intended tightening, and the diagnostic names the observed tag and the legal forms, and VAL-001 permits no migration or artifact rewrite |
| The rule is placed after the `seam_scope` early returns | `seam_scope` silently keeps today's weak check, so VAL-001's every-kind requirement is unmet | Agent must check instructions | Addressed — insertion points pinned at `bin/seams.sh:1790` and `bin/seams.sh:3040`, and the matrix covers all four kinds |
| A tag-only rule is implemented and `True` becomes legal | `artifact_stage` reads `True != "true"`, dropping the Tier 3 human gate | Agent may decide | Addressed — the lowercase clause and its dedicated finding are pinned, with `True` and `TRUE` in the matrix |
| `c2` lands without the regenerated `build/`, `manifest.txt`, `checksums.txt` | Curl installs ship a contract the CLI does not enforce, and download verification fails | Agent must check instructions | Addressed — `./install.sh` is the required path and the slot verification diffs `manifest.txt` |
| The new suite name does not match the discovery glob | The matrix never runs in `run-all-scenarios.sh` | Agent may decide | Addressed — `tests/seams-approval-scenarios.sh` matches `tests/seams-*-scenarios.sh` |
