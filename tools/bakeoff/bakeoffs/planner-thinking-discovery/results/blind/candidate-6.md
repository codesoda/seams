---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front-matter contract"
tier: 3
tier_rationale: "Tier 3 because it changes the acceptance behavior of the human-approval gate field on every artifact kind and every public validation entrance, per **Approval Tiers**."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-human-approval"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "Front matter currently accepts a quoted, null, or empty requires_human_approval as if it were the boolean false, so an artifact can look typed and silently skip the human gate; this seam makes the field's YAML type a static contract enforced identically wherever an artifact is validated."
summary: "One shared static rule makes a present requires_human_approval an unquoted YAML boolean across all four artifact kinds and all public validation entrances."
key_points:
  - "New shared helper human_approval_findings() is consumed by both validate_record_artifact and matter_check_file so the rule cannot drift."
  - "Omission stays legal; --set/--list gain a reserved-key refusal that points at the existing --requires-human flag."
  - "No new flag, no migration, no artifact rewrite; existing fixtures and expected outputs are untouched."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/front-matter.md
  - tests/seams-record-scenarios.sh
  - tests/seams-author-scenarios.sh
  - CHANGELOG.md
risk_flags:
  - approval-gate-acceptance-change
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front-matter contract

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the "this artifact needs a human sign-off" flag mean exactly one thing: it
is either absent, or it is a real yes/no. Today a flag written as text — the
word `true` in quotes, an empty value, or nothing after the colon — is accepted
and then read as "no human needed", so an artifact can look approved-gated and
silently skip the gate. Doing it now closes the last place where a typo in a
metadata field can weaken an approval requirement, and it is the first contract
in the validation-contracts plan document. Correctly written artifacts see no
change at all; malformed ones now fail early with one message naming what was
actually written.

**Tier 3 detail.** The risky change is behavioral: value forms that the CLI
accepts today (`requires_human_approval: "true"`, `: ""`, `:` with nothing
after it, `: null`) start being rejected at `seams matter --check`, `seams
record`, and `seams plan|report`. The single Proposed Code Changes entry
carrying it is `bin/seams.sh` → new `human_approval_findings()`, consumed by
`validate_record_artifact()` and `matter_check_file()`. Blast radius: artifact
acceptance only. No stored data changes, no ledger schema change, no rewrite of
any existing artifact, and no change to how an accepted value is interpreted.
Out of scope: every other front-matter field's typing.

## Discovery Summary

The field is already checked in two places and both checks are the same weak
shape: `validate_record_artifact()` (`bin/seams.sh:1785`) and
`matter_check_file()` (`bin/seams.sh:3022`) each read `fm_get "$f"
'.requires_human_approval'` and test `case "$required" in ""|true|false)`.
`fm_get` is `fm_block | yq -p yaml -oy -r "$2 // \"\""`, which renders the
*value*, not the type. Verified against yq v4.53.2 on this machine, that
pipeline collapses distinct YAML into indistinguishable strings:

| Front matter | `fm_get` result | Today | Required |
| --- | --- | --- | --- |
| field absent | `` | accept | accept |
| `: true` | `true` | accept | accept |
| `: "true"` | `true` | accept | **reject** |
| `: ''` (empty) | `` | accept | **reject** |
| `:` (bare null) | `` | accept | **reject** |
| `: null` / `: ~` | `` | accept | **reject** |
| `: 1` | `1` | reject | reject |
| `: [true]` | `[1]`-style flow | reject | reject |
| `: {a: true}` | flow map | reject | reject |
| `: TRUE` / `: True` | `TRUE` / `True` | reject | **reject** |

Two consequences of that table drove this plan.

First, a quoted or null value is not merely mistyped, it is *wrong in the
dangerous direction*. `artifact_stage()` (`bin/seams.sh:1832`) sets
`ART_REQ_HUMAN=1` only when `ART_TIER == 3 || FM_requires_human_approval ==
"true"`, and `plan_supports_report()` (`bin/seams.sh:1375-1377`) applies the
same literal comparison against `FM_*` filled by `fm_load()`. `fm_load` strips
one layer of quotes, so `"true"` does reach those comparisons as `true` — but
`: ""`, `:`, and `: null` reach them as the empty string and are read as "no
human gate". A Tier 1 or Tier 2 artifact written that way skips the gate with
no diagnostic.

Second, `TRUE` and `True` are genuine YAML booleans (yq reports tag `!!bool`)
yet `fm_load` yields the literal `TRUE`, which fails the `== "true"` comparison
in both consumers. They are rejected today by the `case` arm, and a tag-only
rule would start accepting them — a regression. The contract therefore has to
be tag **and** canonical lowercase spelling, not tag alone.

`seam_scope` is unchecked entirely: both entrances take an early `return`
inside their `artifact == "seam_scope"` branch before reaching the
`requires_human_approval` arm. The route-suite scope fixture
(`tests/seams-route-scenarios.sh:70-92`) omits the field, so extending the rule
to scope artifacts costs that fixture nothing.

`cmd_author()` composes front matter with `yq -n -oy '{... "requires_human_approval": false ...}'`
(`bin/seams.sh:2670`) and upgrades it with `yq -oy '.requires_human_approval = true'`
when `--requires-human` or `--tier 3` is given (`bin/seams.sh:2673, 2679`) —
both emit an unquoted boolean, so the typed authoring path is already correct.
The hole is the generic long tail: `--set` applies `.[strenv(K)] = strenv(V)`
(`bin/seams.sh:2690`), which writes `requires_human_approval: "true"` — a
quoted string that today validates. `--commit-slots` already has this exact
problem solved with a reserved-key refusal in the flag parser
(`bin/seams.sh:2574, 2580`); that is the pattern to copy.

`slot_lint_findings()` (`bin/seams.sh:1683`) is the precedent for a shared
rule. Its header comment states the intent outright: "Both record-time
validation and matter --check consume this function so the rules cannot
drift." It prints one finding per line to stdout and returns non-zero when any
fired; `validate_record_artifact` turns that into a `die`, `matter_check_file`
into `_mc` findings.

## Seam Boundary

- **Smallest slice now**: one shared findings helper in `bin/seams.sh`, wired
  into the two existing validation entrances, plus the `--set`/`--list`
  reserved-key refusal, plus contract doc, changelog, regenerated distribution
  artifacts, and the two test surfaces.
- **Checklist coverage**: VAL-001 in full.
- **Explicit non-scope**: typing any other front-matter field (`tier`,
  `commit_slots`, `checklist_ids` shape); changing `fm_get` or `fm_load`;
  changing how an accepted value is interpreted by `artifact_stage()` or
  `plan_supports_report()`; any migration, backfill, or rewrite of existing
  artifacts; a normalizing writer that would rewrite `TRUE` to `true`.
- **Why this is not smaller**: the helper without both call sites leaves an
  entrance accepting what the other rejects, which is the exact drift the rule
  exists to prevent. The rule without the `--set` refusal ships a CLI that
  writes artifacts its own validator rejects. Docs, changelog, and regenerated
  `build/` must land in the same commit per `AGENTS.md`.

## Tier Rationale and Gates

- **Tier evidence**: the seam changes the acceptance decision of the field that
  drives `ART_REQ_HUMAN` — the human-approval gate itself. Input previously
  accepted is rejected, so this is a visible behavior change to a
  gate-governing surface, not a docs/config/test change.
- **Gate impact**: plan reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication.
- **Risk alignment**: every row in the risk matrix is a facet of the one
  concern — this seam's acceptance change reaching an artifact or entrance
  unintentionally. Nothing independent is bundled, so there is nothing to
  split.

## Design Decisions

### D1 — Type detection: YAML tag probe vs string inspection

- **Options considered**: (a) keep `fm_get` and add bash pattern matching to
  spot surrounding quotes; (b) one `yq` probe over the front-matter block that
  reports presence, YAML tag, and canonical value.
- **Approach chosen**: (b).
- **Rationale**: (a) cannot work. `fm_get` renders the parsed node, so the
  quotes are gone before bash sees the value — `"true"` and `true` are byte
  identical at that point, as is `: ""` versus `:`. Only the parser knows the
  type. The probe `[(has("requires_human_approval") | tostring),
  (.requires_human_approval | tag), (.requires_human_approval | tostring)] |
  join(" ")` was executed against yq v4.53.2 during discovery and returns
  exactly one line per case: `false !!null null` when absent, otherwise
  `true <tag> <flow-rendered value>`. `tostring` renders sequences and maps in
  flow style, so the probe stays single-line for every rejected form.

### D2 — Accept criterion: tag alone vs tag plus canonical spelling

- **Options considered**: (a) accept any `!!bool`; (b) accept `!!bool` whose
  rendered value is exactly `true` or `false`.
- **Approach chosen**: (b).
- **Rationale**: (a) newly admits `TRUE` and `True`, which yq tags `!!bool` but
  `fm_load` surfaces as `TRUE`/`True`. Both downstream consumers compare
  literally against `"true"` (`bin/seams.sh:1376, 1832`), so those spellings
  would validate while silently failing to arm the gate — strictly worse than
  today, where the `case` arm rejects them. Acceptance criterion 3 forbids
  changing those consumers, so the validator must carry the constraint. (b)
  also keeps the accepted set byte-identical to what `cmd_author` composes.

### D3 — Where the shared rule lives

- **Options considered**: (a) duplicate the check in both entrances;
  (b) one `*_findings` helper both entrances consume.
- **Approach chosen**: (b), named `human_approval_findings`.
- **Rationale**: (a) is what the codebase has today and is precisely why the
  two entrances have identical weak logic that must now be corrected twice.
  `slot_lint_findings` already establishes the shared-helper contract for this
  file, and its header comment names anti-drift as the reason. Acceptance
  criterion 2 requires "one shared rule"; a helper makes that structural rather
  than a convention.

### D4 — Blocking `--set` / `--list`: validator-only vs parser refusal

- **Options considered**: (a) rely on `validate_record_artifact` rejecting the
  composed temp file; (b) refuse the reserved key in the flag parser with a
  message naming `--requires-human`.
- **Approach chosen**: (b), keeping (a) as the backstop it already is.
- **Rationale**: (a) alone produces a type diagnostic about a file the caller
  never wrote, with no hint that `--requires-human` is the answer. Acceptance
  criterion 3 requires directing the caller to the typed path. `--commit-slots`
  already solves the identical problem this way at `bin/seams.sh:2574` and
  `2580`, so (b) is the established local pattern. The refusal must sit on the
  parser's `$pair`/`$lpair` inspection, not on the later `set_keys` loop,
  because `cmd_author` pushes `length_waiver` onto `set_keys` internally
  (`bin/seams.sh:2666`) and that path must stay open.

### D5 — Scope of the semantic-matrix test

- **Options considered**: (a) add the `seam_scope` row to
  `scenario_scope_artifact` in `tests/seams-route-scenarios.sh` and the other
  three kinds to `tests/seams-record-scenarios.sh`; (b) one matrix in
  `tests/seams-record-scenarios.sh` with a locally written scope fixture.
- **Approach chosen**: (b).
- **Rationale**: one rule with four kinds and eleven value forms should have
  one failure site; splitting a matrix across suites is how the two entrances
  drifted in the first place. `tests/seams-route-scenarios.sh` owns capability
  routing and its scope fixture exists to exercise the router. A local fixture
  writer is ~15 lines and leaves the route suite byte-unchanged.

## Proposed Code Changes

### `bin/seams.sh` — shared rule (VAL-001)

New helper, inserted immediately after `slot_lint_findings()` ends
(`bin/seams.sh:1681`) and before the `# Static identity validation only.`
comment block preceding `validate_record_artifact()`:

```bash
# Print the one requires_human_approval typing finding, or nothing.
# Both record-time validation and matter --check consume this function so
# the rules cannot drift. Omission is legal (legacy artifacts).
human_approval_findings() {   # <file> -> stdout findings; 1 when any fired
```

Contract:

- One `yq` invocation over `fm_block "$f"` emitting the D1 probe; read only the
  first line with `IFS=' ' read -r present tag value`.
- `present == false` ⇒ no output, return 0. This is the legacy-omission arm.
- `tag == "!!bool"` and `value` exactly `true` or `false` ⇒ no output, return 0.
- Otherwise emit exactly this one line and return 1, with the observed `tag`
  substituted for `!!str`:

  ```
  requires_human_approval must be an unquoted YAML boolean true or false (observed YAML tag !!str)
  ```

  The value is never interpolated: it can be arbitrary text, and the tag is the
  deterministic fact acceptance criterion 1 asks for.
- A front-matter block that is not a valid YAML map is out of contract here —
  both entrances already reject that earlier (`bin/seams.sh:1789`, `3030`).

Two call sites replace the two existing `case "$required"` checks:

- `validate_record_artifact()` — delete `bin/seams.sh:1796-1797` and the now
  unused `required` local; call the helper **before** the `if [[ "$artifact"
  == "seam_scope" ]]` early return at `bin/seams.sh:1792` so all four kinds are
  covered, mapping a finding to `die "<finding>"`.
- `matter_check_file()` — delete `bin/seams.sh:3059-3060`; call the helper
  before the `seam_scope` branch at `bin/seams.sh:3043`, mapping a finding to
  `_mc "<finding>"` so it joins the file's finding list and the existing
  `[[ "$bad" -eq 0 ]]` return.

Invariant preserved: `cmd_record` calls `validate_record_artifact "$file"`
(`bin/seams.sh:2206`) long before `record_append` (`bin/seams.sh:2506`), and
`die` exits, so a rejected record appends nothing to `ledger.jsonl`.

### `bin/seams.sh` — reserved-key refusal in `cmd_author()` (VAL-001)

In the `--set` arm (`bin/seams.sh:2571-2575`) and the `--list` arm
(`bin/seams.sh:2576-2581`), add one guard each, immediately after the existing
`commit_slots` guard, with identical text:

```
requires_human_approval is reserved; use --requires-human
```

Invariant preserved: `cmd_author` writes to `mktemp` and only `mv -f`s after
`validate_record_artifact "$tmp"` succeeds (`bin/seams.sh:2717-2723`), with a
`RETURN` trap removing the temp file — so a rejected author leaves the
destination path untouched. The composed defaults at `bin/seams.sh:2670` and
the `--requires-human` upgrade at `2679` are not edited, so Tier 3 auto-`true`
and Tier 1/2 `false` stay byte-identical.

### `template/shared/front-matter.md` — shipped contract (VAL-001)

In the **Rules** list, add one bullet: `requires_human_approval` may be
omitted; when present it must be an unquoted YAML boolean `true` or `false`,
written lowercase — a quoted, null, empty, numeric, sequence, or map value is
rejected by `seams matter --check`, `seams record`, and `seams plan|report`,
and `--set`/`--list` refuse the key in favour of `--requires-human`. Applies to
`master_plan`, `seam_plan`, `seam_report`, and `seam_scope`.

### Distribution artifacts

`template/shared/front-matter.md` is inlined into `build/pi/agents/*.md` at
build time. Per `AGENTS.md`, run `./install.sh` — it calls `build.sh`, then
regenerates `manifest.txt` via `bin/gen-manifest.sh`, then `checksums.txt`.
Expected result: `build/pi/agents/*.md` changes for each agent that includes
the partial (`seam-planner`, `seam-plan-reviewer`, `seam-implementer`,
`seam-reporter`, `seam-report-reviewer`); `manifest.txt` is byte-identical
because no file is added or removed; `checksums.txt` changes. Commit all of it
with the source change. Do **not** bump `VERSION` — that belongs to a release
cut, not a seam.

### `CHANGELOG.md`

Under `## [Unreleased]`, add a `### Changed` entry: `requires_human_approval`
is now type-checked wherever an artifact is validated; omission stays legal for
legacy artifacts, a present value must be an unquoted lowercase YAML boolean,
and the diagnostic reports the observed YAML tag.

## Production Deploy Safety

Branch from `origin/main`, PR targets `main`, listed in the base PR's stack
list. Nothing is deployed: the change ships in `bin/seams.sh` and the rendered
`build/` payload, which existing `~/.seams` installs pick up only on the next
`install.sh`. Forward-compatible with artifacts already on disk — omission
remains legal and every CLI-authored artifact already carries an unquoted
boolean.

## Test Plan

**Semantic matrix — `tests/seams-record-scenarios.sh`**, new
`scenario_requires_human_approval_typing`, registered in the bottom call list
next to `scenario_matter_check`. Table-driven over four artifact kinds
(`master_plan`, `seam_plan`, `seam_report`, `seam_scope`) crossed with the
Discovery Summary value forms. Existing `write_plan`/`write_report`/
`docs/plans/master.md` fixtures supply the first three; add a local
`write_scope_fixture` helper for the fourth. Expected outcomes:

- Omitted, `true`, and `false` ⇒ `seams matter --check` exits 0 and prints
  `ok`, for all four kinds.
- `"true"`, `'false'`, `""`, bare `:`, `null`, `~`, `1`, `[true]`, `{a: true}`,
  `TRUE`, `True` ⇒ exit 1 with exactly one
  `FAIL requires_human_approval must be an unquoted YAML boolean` line, for all
  four kinds.
- Tag reporting is exact: `"true"` ⇒ `observed YAML tag !!str`; `1` ⇒ `!!int`;
  `null` ⇒ `!!null`; `[true]` ⇒ `!!seq`; `{a: true}` ⇒ `!!map`; `TRUE` ⇒
  `!!bool`.

**CLI integration — `tests/seams-record-scenarios.sh`**, same scenario:
`seams record` on a plan whose field is `"true"` exits non-zero with the same
finding text, and `.seams/<issue>/records/ledger.jsonl` is byte-identical before
and after (compare `shasum`, mirroring the `--check never mutates the artifact`
assertion at `tests/seams-record-scenarios.sh:1013-1017`).

**CLI integration — `tests/seams-author-scenarios.sh`**, new
`scenario_reserved_front_matter_keys`:

- `seams plan --set requires_human_approval=true` exits non-zero with
  `requires_human_approval is reserved; use --requires-human` and the
  destination file does not exist (`assert_file_absent`). Same for `--list`,
  and same for `seams report`.
- `--tier 3` writes the exact line `requires_human_approval: true`; `--tier 1`
  writes exactly `requires_human_approval: false`; `--tier 1 --requires-human`
  writes `requires_human_approval: true`. Grep the literal lines so a quoted
  value fails the assertion.
- A long body still records `length_waiver` through the internal `set_keys`
  path (existing assertion at `tests/seams-record-scenarios.sh:367` stays
  green), proving the guard did not close that door.

**Verification to run**: `bash tests/run-all-scenarios.sh` — full suite, since
the helper is reachable from `record`, `matter`, `plan`, `report`, `state`,
`progress`, and `route`. Targeted loop while iterating:
`bash tests/seams-record-scenarios.sh` and
`bash tests/seams-author-scenarios.sh`. Also `git status --porcelain` after
`./install.sh` to confirm the regenerated set is exactly
`build/pi/agents/*.md` plus `checksums.txt`. Slow-path verification is not
recommended: this repository has no e2e harness, and
`tests/run-all-scenarios.sh` is the full pass.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A tag-only rule admits `TRUE`/`True` | Artifact validates but `FM_requires_human_approval == "true"` is false, so a Tier 1/2 human gate silently never arms — worse than today | Agent must confirm with user | Addressed by D2; asserted in the matrix with `!!bool` tag reporting |
| An existing on-disk artifact carries a now-illegal value | A committed seam stops validating and its owner is blocked mid-flight | Agent must confirm with user | Addressed: omission stays legal, `cmd_author` has always composed unquoted booleans, and no repository fixture or template uses a quoted form (`bin/seams.sh:2670`, `tests/seams-slot-scenarios.sh:118`, `tests/seams-record-scenarios.sh:143`, `template/shared/seam-plan-template.md:31`) |
| Helper placed after the `seam_scope` early return in either entrance | `seam_scope` keeps accepting every form, silently failing acceptance criterion 1 | Agent must check instructions | Addressed: insertion point pinned before the branch at `bin/seams.sh:1792` and `3043`; matrix covers `seam_scope` |
| `--set` guard placed on the `set_keys` loop instead of the parser | The internal `length_waiver` push at `bin/seams.sh:2666` breaks the `--allow-long` path | Agent may decide | Addressed by D4; the existing `length_waiver` assertion guards it |
| `build/` regenerated by `build.sh` alone | `manifest.txt`/`checksums.txt` go stale and remote installs fail verification | Agent must check instructions | Addressed: `./install.sh` pinned per `AGENTS.md`, with the expected regenerated set stated |
| A rejected `record` still appends to the ledger | Acceptance criterion 2's "leaves the ledger unchanged" is violated | Agent may decide | Addressed: `validate_record_artifact` runs at `bin/seams.sh:2206`, `record_append` at `2506`; asserted by ledger digest comparison |
| yq version on a contributor machine reports different tags | The rule silently loosens or tightens off-repo | Agent must check instructions | Open question for the reviewer: the probe was verified against yq v4.53.2 and the repository pins no yq version anywhere; the decision rule is that the matrix test is the contract — if it fails on another yq, pin a minimum version in a follow-up rather than weakening the rule |
