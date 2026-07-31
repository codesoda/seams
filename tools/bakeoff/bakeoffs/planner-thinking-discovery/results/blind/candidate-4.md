---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front matter"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** behavior-change category: it changes what the CLI accepts for the field that drives the human approval gate."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-0001-typed-requires-human"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "Front matter carries requires_human_approval as untyped text today: fm_get collapses every scalar to a string, so a quoted \"true\", a null, or a sequence passes the boolean check in both validation entrances. This seam replaces that check with one tag-based rule shared by every artifact kind and every public entrance, so the field that decides whether a human gate applies can no longer be written in a form the CLI reads differently than the author wrote it."
summary: "One shared YAML-tag rule rejects every non-boolean present value of requires_human_approval across seams matter --check, seams record, and seams plan|report."
key_points:
  - "New fm_requires_human_finding helper is the single rule; validate_record_artifact and matter_check_file both call it before their seam_scope early return."
  - "Generic --set/--list reserve the field and die at argument-parse time, before the artifact directory is created."
  - "Omission stays legal, fm_get/fm_load/artifact_stage are untouched, and no artifact is rewritten."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/front-matter.md
  - CHANGELOG.md
  - tests/seams-record-scenarios.sh
  - tests/seams-author-scenarios.sh
  - manifest.txt
  - checksums.txt
risk_flags: ["approval-gate-field", "validation-contract-change"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front matter

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the SEAMS tooling reject a human-approval flag written in a form the
tooling would silently misread. Today that flag can be written as quoted text,
as an empty value, or as a list, and the checks let it through. It advances
VAL-001, the first contract in the validation-contracts plan. Observably:
authors who write the flag in a malformed way now get one clear error naming
what they actually wrote, and every existing artifact keeps working, because
leaving the field out stays legal.

Tier 3 detail. The risky change is behavioral: `seams record` and
`seams plan|report` will refuse artifacts they accept today, specifically any
artifact whose `requires_human_approval` resolves to a YAML tag other than
`!!bool`. The Proposed Code Changes entry carrying it is `bin/seams.sh` →
`validate_record_artifact`, which gains the shared `fm_requires_human_finding`
call. Blast radius: what the three validation entrances accept, and nothing
else — the ledger schema, the stage derivation in `artifact_stage`, and the
bytes of every existing artifact are unchanged, and no migration runs.

## Discovery Summary

`fm_get` is `fm_block "$1" | yq -p yaml -oy -r "$2 // \"\""` at `bin/seams.sh:1006`,
and it erases exactly the distinction VAL-001 needs. `-r` makes quoted `"true"`
and unquoted `true` both return the four characters `true`, and `// ""`
collapses `false`, `null`, `~`, absent, and `""` to one empty string. Measured
against yq v4.53.2, the version this checkout resolves.

The existing rule is therefore `case "$required" in ""|true|false)`, written
twice: `validate_record_artifact` at `bin/seams.sh:1796-1797` and
`matter_check_file` at `bin/seams.sh:3059-3060`. Both accept a quoted boolean,
an explicit null, and an empty string. Both sit **after** their `seam_scope`
early return — `validate_record_artifact:1791-1795` and
`matter_check_file:3040-3057` — so `seam_scope` is not checked for this field
at all today. Criterion 1 names `seam_scope`, so the call site moves above
those returns.

`yq` does distinguish every listed form. Measured here: `true` → `!!bool`,
`"true"` → `!!str`, `null` and `~` → `!!null`, `""` → `!!str`, `1` → `!!int`,
`[1]` → `!!seq`, a nested block → `!!map`. `has("requires_human_approval")`
returns `false` for an absent key and `true` for an explicit null, which is the
only way to separate legal omission from an illegal `null`. Two surprises worth
pinning: `TRUE` and `False` are `!!bool` to yq, and `yes` is `!!str`.

`cmd_author` never writes a bad value on its own: it composes
`"requires_human_approval": false` through `yq -n -oy` at `bin/seams.sh:2670`
and flips it with `yq -oy '.requires_human_approval = true'` at `2679`, both
unquoted. The one authoring hole is the generic long tail at
`bin/seams.sh:2683-2688`, which applies `.[strenv(K)] = strenv(V)`. Running
that expression confirms `--set requires_human_approval=true` yields
`requires_human_approval: "true"` and `--list` yields a one-element sequence —
both forms VAL-001 rejects.

Criterion 2's atomicity is already structural.
`validate_record_artifact "$tmp"` runs at `bin/seams.sh:2700`, before
`mv -f "$tmp" "$path"` at `2709`, under `trap "rm -f '$tmp'" RETURN`. In
`cmd_record`, `validate_record_artifact "$file"` runs at `bin/seams.sh:2206`
and the only ledger write, `record_append`, is at `2506`.

Existing fixtures already use the legal form: `tests/seams-record-scenarios.sh:143`
and `tests/seams-slot-scenarios.sh:118,399,425` write unquoted `false`, and
`write_report` omits the field, so no fixture needs editing. `write_scope`
exists only in `tests/seams-route-scenarios.sh`, not in the record suite.
`--requires-human` is absent from `usage_full`.

`template/shared/front-matter.md` is the shipped contract, inlined by
`template/pi/agents/{seam-implementer,seam-plan-reviewer,seam-planner,seam-report-reviewer,seam-reporter}.md`,
so editing it fans out to five files under `build/`. `AGENTS.md` fixes the
regeneration path: `./install.sh`, never `./build.sh` alone, because only
`install.sh` also regenerates `manifest.txt` and `checksums.txt`.
`tests/seams-template-guard-scenarios.sh` greps `template` and `build` for five
stale phrases, so new prose there must avoid `before commit`, `one commit`,
`one seam = one PR`, `staged review before commit`, and
`never runs verification`.

## Seam Boundary

- **Smallest slice now**: one shared typing rule for
  `requires_human_approval`, wired into the three public validation entrances,
  plus the reserved-field guard on `--set`/`--list`, its tests, the shipped
  contract text, the changelog entry, and the regenerated distribution.
- **Checklist coverage**: VAL-001, in full.
- **Explicit non-scope**: every other front-matter field. `tier`, `seam_kind`,
  `commit_slots`, and `checklist_ids` keep their current string-compare checks.
  Typing them is a separate contract in the same plan document.
- **Why this is not smaller**: adding the helper without calling it ships dead
  code, and wiring one entrance without the others breaks criterion 2's single
  shared rule by leaving a path that accepts what its neighbour rejects. Docs
  and the regenerated distribution cannot lag either, because `checksums.txt`
  covers `bin/seams.sh` — `manifest.txt:1`.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3, "Behavior / Schema Change" —
  "resolution logic changes". This changes which artifacts `seams record`
  admits into the ledger, and the field it types is the one
  `artifact_stage:1832` reads to decide whether a human gate applies.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation starts, then report-reviewer approval plus a `/discuss`
  human approval before the final commit and any publication.
- **Risk alignment**: the matrix below has one high-consequence row — a legal
  artifact newly rejected — bounded by the fixture evidence above and the
  "existing tests pass unedited" gate. The tier is driven by the gate-bearing
  field, not by bundled concerns.

## Design Decisions

**How to observe the type.** Options: read the raw scalar text out of
`fm_block` with `awk` or a bash regex; extend `fm_load` to record whether the
value was quoted; ask `yq` for the node's tag plus `has`. Chosen: ask `yq`.
Raw-text matching re-implements YAML scalar resolution in bash and would
disagree with `yq` on `TRUE`, on `~`, and on block scalars, and `yq` is what
reads the value everywhere else, so its resolution is the one that binds.
Extending `fm_load` loses twice: criterion 4 pins `fm_load` unchanged, and
`_fm_unquote` deliberately strips one layer of quotes, destroying the exact
distinction being tested. `has` is required alongside the tag because `fm_get`
cannot separate an absent key from an explicit `null`.

**Accept `!!bool`, or accept only the literals `true` and `false`.** Chosen:
accept any node whose tag is `!!bool`. The stricter literal rule would also
reject `TRUE` and `False`, which criterion 1 does not list among the rejected
forms, and enforcing it needs the raw-text inspection just ruled out. The CLI
emits only lowercase `true`/`false` from `bin/seams.sh:2670,2679`, so the
looser rule costs nothing in practice.

**One generic reserved-boolean helper, or one for this field.** Chosen: one
single-purpose helper, `fm_requires_human_finding`. A key-parameterised version
would need a per-key table of remedy text, because this field's remedy names
`--requires-human`, and no second reserved boolean exists in any artifact kind
today.

**Where the `--set`/`--list` refusal fires.** Options: let the shared rule catch
the composed temp file inside `validate_record_artifact`; refuse in the
argument-parse loop. Chosen: refuse in the parse loop, beside the existing
`[[ "${pair%%=*}" != "commit_slots" ]] || die "use --commit-slots <N>"` guard at
`bin/seams.sh:2573`. The shared rule alone would produce the wrong diagnostic —
it reports an observed YAML tag, while criterion 3 requires the caller be
directed to the typed authoring path. Parse-time refusal also fires before
`mkdir -p "$dir"` at `bin/seams.sh:2615` and before the body is read from
stdin, so the destination and the author's draft are untouched.

**Helper return convention.** Chosen: print the finding on stdout and return 1,
matching `slot_lint_findings` at `bin/seams.sh:1684`. That lets
`validate_record_artifact` hand the text to `die` and `matter_check_file` hand
the same text to `_mc`, so one string serves both report formats. Returning a
bare status and hard-coding the message at each site loses, because criterion
2's single shared rule would then have two copies of the diagnostic.

**Alias nodes.** `yq` returns an empty tag for an alias node, measured here.
Decision rule: any present value whose tag is not `!!bool`, including an empty
tag, is rejected, and an empty tag is reported as `!!unknown`. An alias is not
an unquoted YAML boolean, and this keeps the diagnostic total.

**`seams state` stays permissive.** `artifact_stage:1832` derives
`ART_REQ_HUMAN` from `fm_load`'s quote-stripped value. Options: type it there
too; leave it. Chosen: leave it. Criterion 4 pins lifecycle-stage derivation
unchanged, and `seams state` is a read-only route printer that must not fail on
a file nobody has linted yet. Accepted consequence: a hand-written quoted
`"true"` still reads as a human gate in `seams state` while failing at
`seams record`, which fails safe.

**Commit shape.** Options: two commit slots splitting logic from the
regenerated distribution; one commit carrying everything. Chosen: one commit,
so no `commit_slots` field and no Planned Commits table. `manifest.txt:1` is
`bin/seams.sh`, so a logic-only first slot would publish a `checksums.txt` that
disagrees with the shipped script — the exact failure mode `AGENTS.md` warns
about. The changelog entry lands under `### Changed` rather than `### Added`:
no command, flag, field, or capability is added, since criterion 3 forbids a
new authoring flag.

## Proposed Code Changes

### `bin/seams.sh` — the shared rule (VAL-001)

Add `fm_requires_human_finding` to the front-matter helper block, immediately
after `fm_get` at line 1006, so both callers below it can reach it.

```sh
# fm_requires_human_finding <file> -> stdout: one diagnostic; exit 1 on violation.
# Absent key or !!bool: prints nothing, returns 0. Never writes.
```

- Probes the block once via `fm_block "$1" | yq -p yaml -oy -r` with
  `[(has("requires_human_approval")|tostring), (.requires_human_approval|tag)] | join(" ")`
  — one `yq` fork per validated artifact, presence first, tag second.
- Returns 0 when presence is not `true`, and when the tag is `!!bool`.
- Otherwise prints exactly this line and returns 1, with `<tag>` the observed
  tag verbatim, or `!!unknown` when the observed tag is empty:

  `requires_human_approval must be an unquoted YAML boolean or omitted (got YAML tag <tag>)`

- Callers must already have established that the front matter is a closed,
  valid YAML map; the helper does not repeat those checks.

### `bin/seams.sh` — `validate_record_artifact` (VAL-001)

Serves `seams record` via `bin/seams.sh:2206` and `seams plan|report` via
`bin/seams.sh:2700`.

- Delete lines 1796-1797, the `required=` assignment and its `case`. Drop
  `required` from the function's `local` list; add `rha`.
- Insert the call immediately after the `artifact` kind `case` at line 1790 and
  before the `seam_scope` early return at line 1791, covering all four kinds
  per criterion 1.
- On a finding, `die "$rha"`, which prefixes `[seams] ERROR: ` and exits 1. The
  message text is byte-identical to the lint's.

### `bin/seams.sh` — `matter_check_file` (VAL-001)

Serves `seams matter --check`.

- Delete lines 3059-3060, the `required=` assignment and its `case`. Drop
  `required` from the `local` list; add `rha`.
- Insert the call immediately after the `issue=` check at line 3039 and before
  the `seam_scope` branch at line 3040.
- On a finding, `_mc "$rha"`, which prints `  FAIL <message>` and increments
  `bad`. Do not return early: a scope artifact with a bad `provisional_tier`
  and a bad `requires_human_approval` reports both, and the existing
  `[[ "$bad" -eq 0 ]]` returns at lines 3056 and 3110 carry the exit status.

### `bin/seams.sh` — `cmd_author` reserved field (VAL-001)

- In the `--set` branch at lines 2571-2575 and the `--list` branch at lines
  2576-2581, add one guard each, beside the existing `commit_slots` guard, with
  the same message:

  `requires_human_approval is reserved; Tier 3 sets it automatically and --requires-human sets it on a Tier 1 or Tier 2 artifact`

- No other change to `cmd_author`. `--requires-human` at line 2565, the Tier 3
  auto-set at line 2668, the `yq` compositions at lines 2670 and 2679, the
  length gate, and `usage_full` are untouched — criterion 3 adds no flag.

### Unchanged by construction (criterion 4)

`fm_block`, `fm_get`, `fm_load`, the `FM_*` globals, `artifact_stage`'s
`ART_REQ_HUMAN` derivation at line 1832, `legal_records`, `record_append`, the
ledger record schema, and every other field's diagnostic string. No artifact is
read for migration and none is rewritten.

### Docs, changelog, distribution (criterion 5)

- `template/shared/front-matter.md`: add one bullet to `## Rules` stating that
  `requires_human_approval` is optional, that a present value must be an
  unquoted YAML boolean, that `null`, an empty value, a quoted boolean, a
  number, a sequence, and a map are rejected by `seams matter --check` and at
  record time, and that the field is written by `seams plan|report` rather than
  by `--set` or `--list`. Keep it clear of the five guarded phrases.
- `CHANGELOG.md`: add a `### Changed` subsection under the empty
  `## [Unreleased]` at line 8. Do not bump `VERSION`; `AGENTS.md` reserves that
  for the release commit.
- Run `./install.sh`, which re-renders `build/pi/agents/*.md` and regenerates
  `manifest.txt` and `checksums.txt`. Commit the five regenerated agent files
  named in Discovery with `manifest.txt` and `checksums.txt`. Never hand-edit
  `build/`, and never stage the gitignored `.pi/agents/`.

## Production Deploy Safety

Fresh branch cut from `origin/main`, PR targets `main`, per **Branching
Strategy** default. Nothing deploys; the shipped artifact is a shell script
installed by `install.sh`, and the rollback unit is the single commit.
`checksums.txt` and `manifest.txt` ship in that commit, so a remote install of
any commit on `main` verifies against the script it downloads.

## Test Plan

New coverage, in `tests/seams-record-scenarios.sh`:

- `scenario_requires_human_typing` — the direct semantic matrix. Cross the four
  artifact kinds `master_plan`, `seam_plan`, `seam_report`, `seam_scope` with
  the forms omitted, `true`, `false`, `TRUE`, `"true"`, `'false'`, `null`, `~`,
  empty, `1`, `0`, `[true]`, and a nested map, driving each through
  `seams matter --check`. Expected: the first four forms report `  ok`; every
  other form exits 1 with exactly one `FAIL` line whose tag substring matches
  the planted form — `!!str` for quoted and empty, `!!null` for `null` and `~`,
  `!!int` for the numbers, `!!seq`, `!!map`. The suite has no scope fixture, so
  add a minimal one writing `artifact`, `issue`, a 4-digit `seam_id`,
  `checklist_ids`, `accomplishes`, `boundary`, and `provisional_tier`, per
  **Seam Scope Format**.
- `scenario_requires_human_record_rejected` — CLI integration for `seams record`.
  Author a plan, plant `requires_human_approval: "true"`, record `approved`.
  Expected: exit 1, stderr carries `[seams] ERROR: ` followed by the same
  message text the lint printed, and `records/ledger.jsonl` is byte-identical
  before and after by checksum. Register both in the call list near line 1296.

New coverage, in `tests/seams-author-scenarios.sh`:

- `scenario_reserved_requires_human` — `seams plan --set requires_human_approval=true`
  and `seams plan --list requires_human_approval=true` both exit non-zero with
  the reserved-field message; the destination artifact path does not exist
  afterwards and no `.author.*` temp file remains in the artifact directory.
  Repeat the `--set` leg for `seams report`.
- `scenario_requires_human_flag_unchanged` — a Tier 1 plan authored with
  `--requires-human` and a Tier 3 plan authored without it both contain the
  exact line `requires_human_approval: true`, matched with `grep -Fx`; a Tier 1
  plan without the flag contains `requires_human_approval: false`. This is the
  byte-identity gate for criterion 3.

Existing tests are edited only to add the two call-list lines;
`scenario_matter_check` and every fixture keep their current expected output,
per criterion 6.

Verification to run:

```sh
bash tests/seams-record-scenarios.sh
bash tests/seams-author-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/run-all-scenarios.sh
./install.sh && git status --porcelain
```

`run-all-scenarios.sh` is the extended pass the verifier owns, and
`git status --porcelain` is the evidence that the regenerated distribution is
committed rather than left dirty. Slow-path verification is not recommended:
the suites are hermetic shell scenarios and `run-all-scenarios.sh` already runs
every one of them.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An artifact somewhere carries a quoted or null value and is newly rejected | A live session cannot record until the author edits one line | Agent must confirm with user | Addressed — every fixture in the repository writes unquoted `false` or omits the field, and the diagnostic names the observed tag and the legal forms |
| The call is inserted after the `seam_scope` early return | `seam_scope` silently keeps the old behavior and criterion 1 fails | Agent may decide | Addressed — insertion points pinned above both returns, and the matrix covers `seam_scope` |
| yq resolves a form differently than measured | A rejected form is accepted, or the reverse | Agent must check instructions | Addressed — the matrix asserts the observed tag per form, so a resolution change fails loudly instead of silently |
| The extra `yq` fork slows `seams matter --check --all` | Lint gets slower on large artifact folders | Agent may decide | Addressed — one added fork per artifact against the several `fm_get` forks each check already makes |
| `build/` regenerated by hand or by `./build.sh` alone | `manifest.txt` and `checksums.txt` go stale and remote installs miss the change | Agent must check instructions | Addressed — `./install.sh` pinned as the only regeneration path, with `git status --porcelain` as the check |
| New contract prose trips the stale-phrase guard | `tests/seams-template-guard-scenarios.sh` fails | Agent may decide | Addressed — the five guarded phrases are listed in Discovery and the guard is in the verification set |
