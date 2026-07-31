---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front-matter contract"
tier: 3
tier_rationale: "Tier 3 because this changes the accept/reject behavior of the gate field that decides whether a human approval is required, per **Approval Tiers** (permission/resolution-logic change)."
commit_slots: 2
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-human-approval"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "Front matter currently accepts four spellings of requires_human_approval that are not booleans — null, a bare key, an empty string, and a quoted \"true\" — because fm_get collapses all of them to the empty string, and seam_scope artifacts skip the check entirely. This seam replaces the string comparison with one tag-based contract shared by every validation entrance so the field that drives the human gate cannot be written in a form the CLI silently reinterprets."
summary: "Replace the string-comparison check on requires_human_approval with one shared YAML-tag contract enforced identically by seams matter --check, seams record, and seams plan|report."
key_points:
  - "New shared helper approval_flag_findings in bin/seams.sh is the single rule; both validate_record_artifact and matter_check_file call it above their seam_scope early return."
  - "Omission stays legal for every artifact kind; every present non-boolean is rejected with the observed YAML tag."
  - "--set/--list refuse the reserved field; typed defaults and --requires-human output stay byte-identical."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-approval-scenarios.sh
  - template/shared/front-matter.md
  - CHANGELOG.md
  - build/pi/agents/seam-planner.md
  - build/pi/agents/seam-plan-reviewer.md
  - build/pi/agents/seam-implementer.md
  - build/pi/agents/seam-reporter.md
  - build/pi/agents/seam-report-reviewer.md
  - checksums.txt
risk_flags:
  - human-approval-gate
  - validation-contract-tightening
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front-matter contract

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the "does this need a human sign-off?" flag on a SEAMS artifact mean
exactly one thing. Today four ways of writing that flag look filled in to a
human but read as blank to the tool, and one way reads as filled in only by
accident; the tool accepts all of them.

Why now: VAL-001 is the first checklist item of the validation-contracts plan,
and this field is the one whose misreading skips a human gate.

Observably: authors who spell the flag wrong now get a rejection naming the
YAML type they actually wrote, instead of silent acceptance. Correctly written
artifacts, and every artifact already in the repository, behave identically.

Tier 3 detail. The risky change is that `requires_human_approval` acquires a
type: present values must carry YAML tag `!!bool` and be spelled `true` or
`false`, where previously `null`, a bare key, `""`, and `"true"` were all
accepted. The one Proposed Code Changes entry carrying it is
`bin/seams.sh` / `approval_flag_findings`, consumed by
`validate_record_artifact` and `matter_check_file`. Blast radius: the
accept/reject decision of `seams matter --check`, `seams record`, and
`seams plan|report` on this one field. Out of scope: what the field *means*
once accepted (`artifact_stage` / `ART_REQ_HUMAN`), every other field, and any
rewrite of existing artifacts.

## Discovery Summary

- `fm_get` (`bin/seams.sh:1006`) is `fm_block | yq … "$2 // \"\""`. yq's `//`
  treats `false` as a missing value, so `fm_get` returns the empty string for
  `requires_human_approval: false`. In the current check
  (`case "$required" in ""|true|false)`, at `bin/seams.sh:1797` and
  `bin/seams.sh:3060`) the `false` arm is therefore dead: `false` is accepted by
  the `""` arm, together with omission, `null`, a bare key, and `""`.
- Verified against the current checkout with `seams matter --check` on a
  synthetic seam plan: `true`, `false`, `null`, `requires_human_approval:`
  (bare key), `""`, `"true"`, and omission all pass; `1`, `[true]`, and `True`
  fail. So the gap is exactly `null` / bare key / `""` / quoted booleans.
- `seam_scope` is not covered at all. Both `validate_record_artifact`
  (`bin/seams.sh:1791-1795`) and `matter_check_file` (`bin/seams.sh:3040-3057`)
  return from a `seam_scope` branch placed *above* the approval check. A scope
  file carrying `requires_human_approval: [1,2]` lints clean today — confirmed
  by running `seams matter --check` on one.
- `--set requires_human_approval=true` succeeds today and writes
  `requires_human_approval: "true"` (a `!!str`), because `--set` applies
  `.[strenv(K)] = strenv(V)` (`bin/seams.sh:2687`). `fm_load`'s `_fm_unquote`
  strips the quotes, so `artifact_stage` currently honours it. Under the new
  contract that spelling is rejected, which is why the field needs an explicit
  `--set`/`--list` guard rather than a late validation failure.
- `True` / `TRUE` are `!!bool` to yq but are *rejected today* (bash `case` is
  case-sensitive). They are also unsafe: `fm_load` stores the source token and
  `artifact_stage` (`bin/seams.sh:1832`) compares `== "true"`, so `True` would
  mean "no human gate". A tag-only check would newly admit them.
- `slot_lint_findings` (`bin/seams.sh:1684`) is the working precedent for a
  shared typed-field contract: `has()` + `| tag` + a findings-on-stdout,
  return-1 protocol reused by lint and record. Its diagnostic shape is
  `commit_slots must be an unquoted YAML integer >= 1 (got tag '!!str')`.
- No test asserts the current `requires_human_approval must be boolean` text.
  The only `requires_human_approval` lines in `tests/` are four unquoted
  `false` values (`tests/seams-record-scenarios.sh:143`,
  `tests/seams-slot-scenarios.sh:118,399,425`). Scope fixtures in
  `tests/seams-route-scenarios.sh` omit the field.
- The only byte-exact `matter --check` stdout assertion is
  `tests/seams-slot-scenarios.sh:316-317`, on a *clean* legacy plan
  (`"$rel"\n  ok`). Every other assertion is `assert_contains`, so finding
  order is not pinned by any test.
- `template/shared/front-matter.md` is inlined into exactly five agent sources
  (`{{@../../shared/front-matter.md}}` in `template/pi/agents/`:
  `seam-planner`, `seam-plan-reviewer`, `seam-implementer`, `seam-reporter`,
  `seam-report-reviewer`). No shared partial includes another, so the fan-out
  is exactly those five files under `build/pi/agents/`.
- `bin/gen-manifest.sh` ships `bin/seams.sh`, `install.sh`, `build.sh`,
  `VERSION`, `router/**`, `template/**`, and `build/**` — never `tests/**`.
  A new test suite therefore leaves `manifest.txt` byte-identical while
  `checksums.txt` changes (`bin/seams.sh`, the partial, five build agents).
- `docs/` does not duplicate this contract. `docs/seams-in-practice.md:211`
  only points at `template/shared/front-matter.md`, so the AGENTS.md
  "update both" rule for mirrored standards does not apply here.
- `.pi/agents/` is a local `seams build` output and is not committed (it is not
  in `.gitignore`, but it is not tracked and not in the manifest); it is not
  part of this seam's diff.

## Seam Boundary

- **Smallest slice now**: the two commits declared in Planned Commits — one
  shared typed contract plus its three entrances and coverage, then the
  contract doc, changelog, and regenerated distribution.
- **Checklist coverage**: VAL-001, in full.
- **Explicit non-scope**: every other front-matter field's typing;
  `fm_get`/`fm_load` parsing; `artifact_stage`'s `ART_REQ_HUMAN` derivation;
  the ledger record schema; `seams state` routing; any rewrite or migration of
  existing artifacts; the pre-existing orphan `.author.XXXXXX` temp file a
  rejected `seams plan` leaves in the artifact directory.
- **Why this is not smaller**: the contract and its three entrances must land
  together — shipping the helper without rewiring both call sites leaves dead
  code, and rewiring one entrance without the other makes `matter --check`
  disagree with `record`, which is the exact divergence VAL-001 forbids.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers**, Tier 3 — "permission changes" and
  "resolution logic changes". This seam changes how the CLI resolves the field
  that decides whether a `/discuss` human gate applies, and it newly rejects
  four input forms that previously passed.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, and that approval covers the declared two-slot list.
  Report-reviewer approval plus a `/discuss` human approval before the final
  commit (slot `c2`) and any publication. Slot `c1` is a local-only
  intermediate commit sanctioned by the approved table; its `committed --slot
  c1` record requires the run-id from `seams verify --seam 0001 --slot c1`.
- **Risk alignment**: the matrix below is dominated by one scenario —
  a previously-valid artifact newly failing. It is bounded by the four input
  forms enumerated in Discovery and by the repository-wide grep showing no
  fixture or test uses them. No independent concerns are bundled.

## Design Decisions

**1. Where the rule lives.**
Options: (a) duplicate the check in both entrances; (b) one findings-emitting
helper both entrances call; (c) push it into `fm_get`/`fm_load`.
Chosen: (b) — a new `approval_flag_findings <file>` in `bin/seams.sh`,
placed immediately after `slot_lint_findings` (i.e. before
`validate_record_artifact` at `bin/seams.sh:1785`).
Rationale: (a) is what produced the current divergence, where `matter --check`
and `record` each carry their own copy and `seam_scope` fell out of both.
(c) is forbidden by acceptance criterion 4 and would be wrong regardless —
`fm_get` is used for ~15 fields and its `// ""` fallback is load-bearing for
them. (b) reproduces the `slot_lint_findings` protocol already proven across
lint, record, and author.

**2. What "boolean" means.**
Options: (a) accept any `!!bool`; (b) accept `!!bool` whose emitted scalar is
exactly `true` or `false`.
Chosen: (b).
Rationale: yq resolves `True` and `TRUE` to `!!bool` but preserves the source
spelling through `-oy -r`. `fm_load` stores that raw token and
`artifact_stage` (`bin/seams.sh:1832`) tests `== "true"`, so under (a) a plan
marked `True` would validate and then silently *not* require the human gate.
(a) also loosens behavior: `True` is rejected today. (b) is the only option
that keeps criterion 3's "byte-identical" promise and criterion 4's "approval
semantics unchanged" promise simultaneously.

**3. Reading omission vs. `null`.**
Options: (a) compare the `fm_get` string; (b) `yq -e 'has("…")'` then `| tag`.
Chosen: (b).
Rationale: (a) is the defect. yq reports tag `!!null` both for an absent key
and for an explicit `null`, so tag alone cannot separate "omitted" (legal for
legacy artifacts) from `null` (must be rejected). `has()` is the only
discriminator, and `slot_lint_findings:1687` already uses it for exactly this
purpose.

**4. Diagnostic shape.**
Options: (a) one message carrying tag and rendered value; (b) two mutually
exclusive messages, both naming the tag.
Chosen: (b).
Rationale: (a) must render the observed value, and `!!map`/`!!seq`/block
scalars render multi-line under `-oy`, which breaks the one-finding-per-line
contract `_mc` depends on. Under (b) the non-`!!bool` branch never reads the
value at all, so a multi-line value is structurally impossible in output.
Exactly one message fires per artifact, so "one deterministic diagnostic" holds.

**5. Blocking `--set`/`--list`.**
Options: (a) rely on the new validation to reject the composed artifact;
(b) an explicit reserved-field guard in the argument loop.
Chosen: (b).
Rationale: (a) fails late with a message about YAML tags, which does not tell
an author that `--requires-human` exists — criterion 3 requires directing the
caller to the typed path. (b) matches the existing `commit_slots` guards at
`bin/seams.sh:2573` and `bin/seams.sh:2579` and fails before `mktemp`, so no
temp file is created at all.

## Proposed Code Changes

### bin/seams.sh — the shared contract (VAL-001)

New function `approval_flag_findings <file>`, inserted after
`slot_lint_findings` ends (`bin/seams.sh:1783`) and before the
`validate_record_artifact` comment block at `:1784`. Same protocol as
`slot_lint_findings`: findings to stdout, `return 1` when any fired, `return 0`
when clean. It never writes and never reads the ledger.

```
approval_flag_findings <file>
  1. fm_block <file> | yq -p yaml -e 'has("requires_human_approval")'
       non-zero  -> return 0                      # omission is legal, all kinds
  2. tag = fm_block <file> | yq -p yaml -oy -r '.requires_human_approval | tag'
       tag != "!!bool" ->
         "requires_human_approval must be an unquoted YAML boolean (got tag '<tag>')"
         return 1                                  # value is never rendered
  3. val = fm_block <file> | yq -p yaml -oy -r '.requires_human_approval'
       val not exactly "true" or "false" ->
         "requires_human_approval must be spelled lowercase true or false (got tag '!!bool' spelled '<val>')"
         return 1
  4. return 0
```

Observed tags, pinned: absent key and `null` and a bare `requires_human_approval:`
all yield `!!null` (step 1 separates the absent case); `""`, `"true"`,
`'false'` yield `!!str`; `1` and `0` yield `!!int`; a flow or block sequence
yields `!!seq`; a nested map yields `!!map`. The function is kind-agnostic —
it is the same rule for `master_plan`, `seam_plan`, `seam_report`, and
`seam_scope`.

### bin/seams.sh — entrance 1: `seams record` and `seams plan|report`

`validate_record_artifact` (`:1785`). Delete `required` from the `local`
declaration on `:1786` and delete the two-line check at `:1796-1797`. Insert,
immediately after the `artifact` `case` at `:1790` and **above** the
`seam_scope` early return at `:1791`:

```
local approval_findings
approval_findings="$(approval_flag_findings "$f")" || die "$approval_findings"
```

Position is the contract: above the early return is what brings `seam_scope`
under the rule. Emitted form is `[seams] ERROR: <finding>` via the existing
`die`; the finding text is byte-identical to the lint entrance.

This one edit covers two public entrances. `seams record` calls
`validate_record_artifact` at `bin/seams.sh:2205`, before `artifact_stage`,
before any `record_append`, and before the `seam_start`/`seam_end` hooks at
`:2527`; a rejection therefore leaves `.seams/<issue>/records/ledger.jsonl`
untouched. `seams plan|report` calls it at `bin/seams.sh:2712` on the
`mktemp`ed `.author.XXXXXX` staging file, before the `mv -f "$tmp" "$path"` at
`:2719`; a rejection therefore leaves the canonical destination path
non-existent.

### bin/seams.sh — entrance 2: `seams matter --check`

`matter_check_file` (`:3022`). Delete `required` from the `local` declaration
on `:3023` and delete the two-line check at `:3059-3060`. Insert, immediately
after the `issue` check at `:3030` and **above** the `seam_scope` branch at
`:3031`:

```
local approval_finding
approval_finding="$(approval_flag_findings "$f")" || _mc "$approval_finding"
```

`_mc` prints `  FAIL <finding>` and increments `bad`; the `seam_scope` branch
ends with `[[ "$bad" -eq 0 ]]` (`:3046`), so a scope finding correctly fails
that branch too. This moves the approval finding ahead of the `title` finding
in multi-finding output; no test asserts finding order (see Discovery).

### bin/seams.sh — reserved field in the authoring path

In `cmd_author`'s `--set` arm (`:2571-2575`) and `--list` arm (`:2577-2581`),
add one guard line each, mirroring the adjacent `commit_slots` guards and
using one identical message:

```
[[ "${pair%%=*}"  != "requires_human_approval" ]] || die "requires_human_approval is typed: use --requires-human (Tier 3 plans set it automatically)"
[[ "${lpair%%=*}" != "requires_human_approval" ]] || die "requires_human_approval is typed: use --requires-human (Tier 3 plans set it automatically)"
```

Nothing else in `cmd_author` changes. The `yq -n -oy` composition at `:2670`
already emits a real `!!bool` `false` for plans; `[[ "$tier" == 3 ]] &&
req_human=1` (`:2668`) and `.requires_human_approval = true` (`:2679`) already
emit a real `!!bool` `true`. No new flag is added.

`usage_full` (`:341`): add `[--requires-human]` to the existing
`plan|report` option line so the guard's advice is discoverable. The lean
`usage()` is not touched — `tests/seams-skill-scenarios.sh:298` caps it at
1700 bytes.

### template/shared/front-matter.md

Add one bullet under `## Rules`, after the `tier_rationale` bullet and before
`**No lifecycle fields.**`: `requires_human_approval` is either omitted or an
unquoted lowercase YAML boolean; `null`, an empty string, a quoted `"true"`,
numbers, sequences, and maps are rejected by `seams matter --check` and at
record time with the observed YAML tag; `seams plan`/`seams report` write it
(auto-`true` for Tier 3, `--requires-human` otherwise) and `--set`/`--list`
refuse it because they would quote it.

The `seam-plan-fields` YAML block in the same file already shows
`requires_human_approval: false` unquoted and stays as-is. Neither
`seam-plan-format.md` nor `seam-plan-template.md` changes — both already show
the correct spelling.

### CHANGELOG.md

Under the existing empty `## [Unreleased]`, add a `### Changed` subsection with
one entry naming: the four artifact kinds, the three entrances, the four input
forms that newly fail, the tag-reporting diagnostic, and the `--set`/`--list`
refusal.

### Distribution regeneration

Run `./install.sh` from the repo root, per AGENTS.md. It calls `build.sh`
(re-inlining the edited partial into the five `build/pi/agents/*.md` files),
regenerates `manifest.txt` (expected byte-identical — no shipped file is added
or removed), and regenerates `checksums.txt` (expected to change for
`bin/seams.sh`, `template/shared/front-matter.md`, and the five build agents).
`build/` is never hand-edited.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Shared typed contract, all three entrances, `--set`/`--list` guard, usage line, and full new coverage | `bin/seams.sh` (`approval_flag_findings`, `validate_record_artifact`, `matter_check_file`, `cmd_author`, `usage_full`); `tests/seams-approval-scenarios.sh` | `bash tests/run-all-scenarios.sh` |
| c2 | Shipped contract doc, changelog entry, and regenerated distribution | `template/shared/front-matter.md`; `CHANGELOG.md`; `build/pi/agents/*.md`; `checksums.txt` | `diff -u manifest.txt <(bash bin/gen-manifest.sh) && bash tests/run-all-scenarios.sh` |

## Production Deploy Safety

Branch `feat/seams-val-001-typed-human-approval` is cut from `origin/main` and
its PR targets `main` (**Branching Strategy**, Default: Fresh Branch Per Seam).
Nothing is pushed before the Tier 3 report-stage human approval. The change is
a CLI-local validation tightening with no service, schema, or data-state
component; rollback is `git revert` of the two commits. The only forward-facing
hazard is a downstream checkout whose artifacts use a now-rejected spelling —
`seams matter --check` on that repository's artifacts is the pre-merge probe,
and the rejection is a lint failure, never a data change.

## Test Plan

New suite `tests/seams-approval-scenarios.sh` — auto-discovered by
`tests/run-all-scenarios.sh`'s `seams-*-scenarios.sh` glob.

**Direct semantic matrix.** Source the CLI with
`SEAMS_SOURCE_ONLY=1 source "$SEAMS"` (the pattern at
`tests/seams-slot-scenarios.sh:158`) and call `approval_flag_findings` on
generated fixture files, with no repository and no ledger. One row per input,
asserting exit code and finding text:

| front-matter line | expected |
| --- | --- |
| field omitted | rc 0, no output |
| `requires_human_approval: true` | rc 0, no output |
| `requires_human_approval: false` | rc 0, no output |
| `requires_human_approval:` | rc 1, `got tag '!!null'` |
| `requires_human_approval: null` | rc 1, `got tag '!!null'` |
| `requires_human_approval: ""` | rc 1, `got tag '!!str'` |
| `requires_human_approval: "true"` | rc 1, `got tag '!!str'` |
| `requires_human_approval: 'false'` | rc 1, `got tag '!!str'` |
| `requires_human_approval: 1` | rc 1, `got tag '!!int'` |
| `requires_human_approval: 0` | rc 1, `got tag '!!int'` |
| `requires_human_approval: [true]` | rc 1, `got tag '!!seq'` |
| `requires_human_approval: {a: true}` | rc 1, `got tag '!!map'` |
| `requires_human_approval: True` | rc 1, `spelled 'True'` |
| `requires_human_approval: TRUE` | rc 1, `spelled 'TRUE'` |

Run the whole matrix once per `artifact:` value — `master_plan`, `seam_plan`,
`seam_report`, `seam_scope` — and assert the output bytes are identical across
all four. That equality is the "one shared rule across every supported kind"
assertion; the `seam_scope` column is the regression guard for the gap found
in Discovery. Also assert every rejecting case produces exactly one output
line, which is the no-multi-line-value guarantee.

**CLI integration**, in a hermetic temp repo built like
`tests/seams-slot-scenarios.sh`'s `make_repo`:

1. `seams matter --check` exits 0 and prints `  ok` for each of the four kinds
   with the field omitted, `true`, and `false`; exits 1 with the `!!str`
   finding for `"true"`, including on a `seam_scope` file.
2. `seams record <plan> --outcome approved --source agent-session:val-001` on a
   plan carrying `requires_human_approval: "true"` exits non-zero with the same
   finding text as the lint entrance, and
   `.seams/<issue>/records/ledger.jsonl` has an identical `shasum` before and
   after (and stays absent when it did not exist).
3. `seams plan … --set requires_human_approval=true` and
   `… --list requires_human_approval=true` each exit non-zero containing
   `use --requires-human`, with the destination
   `.seams/<issue>/0NNN-…-plan.md` absent afterwards.
4. Typed defaults, byte-asserted on the authored file: `--tier 1` writes the
   line `requires_human_approval: false`; `--tier 3` writes
   `requires_human_approval: true`; `--tier 1 --requires-human` writes
   `requires_human_approval: true`. Each also asserts yq tag `!!bool`, matching
   the `commit_slots` tag assertion at `tests/seams-slot-scenarios.sh:172`.
5. A failing `seams matter --check` leaves the artifact's `shasum` unchanged,
   mirroring `tests/seams-record-scenarios.sh:1013-1017`.

**Compatibility.** `bash tests/run-all-scenarios.sh` must pass with zero edits
to any existing suite's expected output, including the byte-exact
`matter --check` stdout assertion at `tests/seams-slot-scenarios.sh:316-317`
and the `tests/expected/read-surfaces-*.txt` snapshots.

**Verification to run** (`seams verify --seam 0001 -- <cmd>` for evidence):
`bash tests/run-all-scenarios.sh` is the full pass and is fast enough to be the
default here. Slow-path verification is not applicable — this repository has no
bugatti or cargo surface.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An artifact somewhere uses `null`, a bare key, `""`, or `"true"` and starts failing | That artifact cannot be recorded until the spelling is fixed; no data loss | Agent must confirm with user | Addressed — repo-wide grep found only four unquoted `false` values, all in `tests/`; the doc and changelog state the new rule |
| `True`/`TRUE` treated as valid because the tag is `!!bool` | A Tier 1/2 artifact silently skips the human gate, since `artifact_stage` compares `== "true"` | Agent must confirm with user | Addressed — Design Decision 2 requires the exact lowercase spelling; matrix rows cover both |
| Helper inserted below the `seam_scope` early return in either entrance | `seam_scope` keeps its current gap and criterion 1 fails silently | Agent may decide | Addressed — insertion points pinned above both early returns; the matrix asserts identical bytes for `seam_scope` |
| `!!map`/`!!seq` value rendered into a finding, breaking one-line output | `matter --check` output becomes unparseable and `_mc`'s per-line contract breaks | Agent may decide | Addressed — the non-`!!bool` branch never reads the value; the matrix asserts one output line per rejection |
| `--set` guard omitted, so the field fails late with a tag message | Author is told the YAML type is wrong but not that `--requires-human` exists | Agent must check instructions | Addressed — explicit guards in both arms, mirroring the `commit_slots` precedent |
| `build/` regenerated by hand or `./build.sh` alone instead of `./install.sh` | `checksums.txt` goes stale and remote installs fail verification | Agent must check instructions | Addressed — AGENTS.md path pinned; slot `c2` verification diffs the regenerated manifest |
| Finding-order change in `matter_check_file` breaks a byte-exact assertion | An existing suite fails and tempts an expected-output edit, violating criterion 6 | Agent may decide | Addressed — the only byte-exact `matter --check` assertion is on a clean artifact; every other is `assert_contains` |
