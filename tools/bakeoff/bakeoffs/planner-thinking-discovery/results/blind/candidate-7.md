---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval across every validation entrance"
tier: 3
tier_rationale: "Tier 3 because it changes what `seams record` and `seams plan|report` accept on the field that drives the human approval gate, matching the behavior-change category in **Approval Tiers**."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-human-approval"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "Front matter currently accepts any string in requires_human_approval, so a quoted or mistyped value silently determines whether an artifact stops at the human gate. This seam replaces the string-equality check with one YAML-type contract shared by every artifact kind and every validation entrance."
summary: "One shared static rule: requires_human_approval is either omitted or an unquoted lowercase YAML boolean, enforced identically by matter --check, record, and plan|report."
key_points:
  - "New fm_typed_bool_finding helper replaces the two divergent fm_get string checks in validate_record_artifact and matter_check_file."
  - "The check moves above the seam_scope early return in both entrances, so all four artifact kinds are covered."
  - "Generic --set/--list refuse the reserved key at parse time; --requires-human and the Tier 3 auto-default are untouched."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/front-matter.md
  - CHANGELOG.md
  - tests/seams-record-scenarios.sh
  - tests/seams-author-scenarios.sh
  - build/pi/agents/seam-planner.md
  - build/pi/agents/seam-plan-reviewer.md
  - build/pi/agents/seam-implementer.md
  - build/pi/agents/seam-reporter.md
  - build/pi/agents/seam-report-reviewer.md
  - checksums.txt
risk_flags:
  - validation-acceptance-change
  - human-approval-gate
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0001 - Typed requires_human_approval across every validation entrance

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the "this artifact needs a human sign-off" marker a real typed field
instead of a loosely-checked string, because today a quoted or oddly-spelled
value can pass validation and then be read as "no human needed" — the wrong
direction for a safety gate. It advances VAL-001, the first contract in the
validation-contracts plan. Artifacts that omit the field or write plain `true` /
`false` behave exactly as before; anything else is now refused with one
diagnostic naming the observed YAML type. No new command, no new flag.

Tier 3 detail: the risky change is acceptance behavior on
`requires_human_approval`, the field `artifact_stage` reads at
`bin/seams.sh:1832` to set `ART_REQ_HUMAN`, which decides whether a seam stops
at `plan_human_review` / `report_human_review`. It is carried by the single
Proposed Code Changes entry `bin/seams.sh` → new `fm_typed_bool_finding`, wired
into `validate_record_artifact` and `matter_check_file`. Blast radius: the
accept/reject decision of `seams matter --check`, `seams record`, and
`seams plan|report` on one field. No stored data changes, no ledger or
lifecycle-derivation change, no artifact on disk rewritten.

## Discovery Summary

- The rule already exists twice, with different text and different reach.
  `validate_record_artifact` (`bin/seams.sh:1796-1797`) dies with
  "requires_human_approval must be boolean"; `matter_check_file`
  (`bin/seams.sh:3059-3060`) emits the same with "(got '…')" appended. Both read
  through `fm_get` (`bin/seams.sh:1006`), which returns the string `true` for
  both `true` and `"true"`, and `""` for both an omitted key and an explicit
  `null`. Neither entrance can see a YAML type or distinguish omission from
  null.
- Both entrances `return` for `seam_scope` **before** reaching the check
  (`bin/seams.sh:1791-1794` and `bin/seams.sh:3040-3054`), so scope artifacts
  have no rule at all today.
- Downstream consumers are case-sensitive on the literal `true`:
  `artifact_stage` at `bin/seams.sh:1832` and `plan_supports_report` at
  `bin/seams.sh:1376`. `fm_load`'s `_fm_unquote` (`bin/seams.sh:1023-1031`)
  strips one layer of quotes, so `"true"` reaches those comparisons as `true`
  today — quoting is currently *silently accepted and honored*.
- Surprise that shapes the rule: `yq` v4 tags `TRUE` and `True` as `!!bool`
  (verified against yq v4.53.2). A tag-only rule would accept
  `requires_human_approval: True`, which `bin/seams.sh:1832` then reads as *not*
  requiring a human. The rule must constrain the scalar spelling, not just the
  tag.
- `yq` distinguishes omission from null only via `has()`: for a missing key
  `has(k)` is `false`; for `key:` with no value it is `true` with tag `!!null`.
- The authoring CLI already composes the field correctly — unquoted
  `requires_human_approval: false` from the `yq -n` defaults at
  `bin/seams.sh:2670`, unquoted `true` from `bin/seams.sh:2679` — so no existing
  CLI-authored artifact changes.
- `--set` / `--list` write through `yq '.[strenv(K)] = strenv(V)'`
  (`bin/seams.sh:2687`, `bin/seams.sh:2692`), which always produces a *string*
  (or a string element). `--set requires_human_approval=true` therefore writes
  `"true"` today. A reserved-key precedent already exists two lines up:
  `commit_slots` is refused in both parsers with "use --commit-slots <N>"
  (`bin/seams.sh:2573`, `bin/seams.sh:2578`).
- `cmd_author` registers its temp-file cleanup as a `RETURN` trap
  (`bin/seams.sh:2698-2699`), and `die` calls `exit`, so a `.author.XXXXXX` file
  survives any rejection after `mktemp`. Confirmed by direct reproduction. It is
  invisible to the CLI (dot-prefixed names match neither `seam_plan_file`'s
  `NNNN-*-plan.md` glob at `bin/seams.sh:1383` nor `matter --all`'s `[0-9]*.md`
  glob at `bin/seams.sh:3128`), but it is a reason to reject before `mktemp`.
- No test asserts either current diagnostic string. `scenario_matter_check`
  (`tests/seams-record-scenarios.sh:972-1017`) asserts only with
  `assert_contains`, and `tests/expected/*.txt` holds `state`, `progress`,
  `info`, and `record --show` output only — no `matter --check` transcript.
- Distribution fan-out: `template/shared/front-matter.md` is inlined into five
  built agents (`build/pi/agents/{seam-planner,seam-plan-reviewer,
  seam-implementer,seam-reporter,seam-report-reviewer}.md`) and is manifest
  entry 66. `AGENTS.md` mandates `./install.sh`, not `./build.sh`, because only
  `install.sh` also regenerates `manifest.txt` and `checksums.txt`.

## Seam Boundary

- **Smallest slice now**: one commit that adds the typed check helper, wires it
  into both validation entrances above their `seam_scope` early return, reserves
  the key against `--set`/`--list`, and lands the doc, changelog, test, and
  regenerated distribution artifacts.
- **Checklist coverage**: VAL-001, in full.
- **Explicit non-scope**: the `cmd_author` `RETURN`-trap temp-file leak on
  `die`; a general typed-front-matter schema for other fields; `commit_slots`
  type handling (owned by `slots_declared_n`, `bin/seams.sh:1490`); `fm_load` /
  `_fm_unquote` quote stripping; any migration or rewrite of artifacts on disk.
- **Why this is not smaller**: splitting the helper from its call sites ships
  dead code, and splitting the two entrances ships a checkout where
  `seams record` and `seams matter --check` disagree about the same artifact —
  the exact defect VAL-001 removes. Docs, changelog and regenerated `build/`
  output must ride the same commit per `AGENTS.md`.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** → Tier 3, "Behavior / Schema Change":
  this changes what the CLI accepts on the field that decides whether the human
  gate applies. Not Tier 2, because previously-accepted inputs are now refused.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation; report-reviewer approval plus a `/discuss` human approval
  before the final commit and any publication. Single commit, so no
  `commit_slots` and no Planned Commits table.
- **Risk alignment**: one Tier-3-grade row below — the `True`/`TRUE` spelling
  gap, a false negative on a human gate — closed inside this seam, not deferred.
  Nothing unrelated is bundled in.

## Design Decisions

**1. How the rule reads the value.**
Options considered: (a) keep `fm_get` and widen the `case` list; (b) read
`FM_requires_human_approval` from `fm_load`; (c) grep the raw front-matter line;
(d) one `fm_block | yq` call returning presence, tag, and scalar text.
Chosen: (d).
Rationale: (a) is structurally incapable of the requirement — `fm_get`'s `// ""`
collapses omission and null and its `-r` renders `"true"` and `true` identically.
(b) is worse: `_fm_unquote` (`bin/seams.sh:1023-1031`) exists specifically to
strip the quotes the rule must detect. (c) would need its own YAML subset parser.
(d) asks the YAML parser the question the requirement is about.

**2. Tag alone versus tag plus spelling.**
Options considered: accept any `!!bool`; accept `!!bool` whose scalar text is
exactly `true` or `false`.
Chosen: the second.
Rationale: yq tags `TRUE` and `True` as `!!bool`, but `artifact_stage`
(`bin/seams.sh:1832`) and `plan_supports_report` (`bin/seams.sh:1376`) both test
`== "true"`. Accepting `True` would produce an artifact that passes validation
and then skips the human gate — a silent false negative on the one field whose
failure must be loud. The acceptance criterion is literally "unquoted `true` or
`false`", so the narrower rule is also the specified one.

**3. Shared helper versus duplicated case statements versus a merged linter.**
Options considered: (a) copy the new logic into both entrances; (b) one helper
called by both; (c) merge both entrances into a single findings-producing
linter.
Chosen: (b).
Rationale: (a) is the current shape and is exactly what produced the drift this
seam removes — the two entrances already carry different message text and
different artifact-kind reach. (c) is far larger: the functions differ in error
discipline (`die` versus accumulating `_mc`) and in the slot-snapshot work at
`bin/seams.sh:3079-3093`, so merging risks unrelated behavior in a seam that
must keep valid output byte-identical.

**4. Where the call goes relative to the `seam_scope` early return.**
Options considered: keep the check in place and add a second copy inside the
scope branches; hoist one call above both scope returns.
Chosen: hoist.
Rationale: acceptance criterion 1 names `seam_scope` alongside the other three
kinds, a second copy re-creates decision 3's problem, and the point just after
the artifact-kind `case` is the only one all four kinds pass through.

**5. Blocking `--set`/`--list` at parse time versus letting composition fail.**
Options considered: (a) rely on `validate_record_artifact "$tmp"`
(`bin/seams.sh:2700`) to reject the composed string; (b) refuse the reserved key
in both option parsers.
Chosen: (b).
Rationale: (a) reports a *type* error for what is really a *wrong-flag* error and
gives the caller no route to the typed path; it also fails after `mktemp`, and a
`die` there leaks the temp file because the `RETURN` trap never runs (verified).
(b) matches the `commit_slots` reservation already sitting at
`bin/seams.sh:2573` and `bin/seams.sh:2578`, fails before any filesystem work,
and can name `--requires-human` in the message. No new flag is added: the typed
path is the existing `--requires-human`, plus the automatic Tier 3 default at
`bin/seams.sh:2668`.

**6. One diagnostic string versus per-entrance wording.**
Only reasonable call: acceptance criterion 1 requires "one deterministic
diagnostic" and no test or fixture pins either current string (see Discovery).
Framing still differs — `die` prefixes `[seams] ERROR:`, `_mc` prefixes
`  FAIL ` — which is existing, tested formatting and stays.

## Proposed Code Changes

### `bin/seams.sh` — new shared helper (advances VAL-001)

Add `fm_typed_bool_finding` to the front-matter helper block, immediately after
`fm_get` at line 1006.

```
# fm_typed_bool_finding <file> <key>
#   stdout: exactly one finding line when <key> is present and is not an
#           unquoted lowercase YAML boolean; nothing otherwise
#   exit:   1 when a finding was printed, 0 when the field is valid or omitted
```

Implementation contract, not body:

- One `fm_block "$f" | K="$key" yq -p yaml -oy -r '(has(strenv(K)) | tostring),
  (.[strenv(K)] | tag), (.[strenv(K)] | select(tag == "!!bool") | tostring)'`
  pipeline. Line 1 is presence, line 2 is the YAML tag, line 3 is the raw scalar
  and is emitted only for `!!bool`.
- Accept when line 1 is `false` (omitted), or when line 2 is `!!bool` and line 3
  is exactly `true` or `false`.
- Otherwise print the single diagnostic:
  `<key> must be an unquoted YAML boolean 'true' or 'false' when present, or omitted entirely; observed YAML tag <tag>` — with ` spelled '<scalar>'`
  appended when the tag is `!!bool`. `<tag>` is the observed tag verbatim:
  `!!str` for quoted booleans, empty strings and `yes`/`on`; `!!null` for an
  explicit `null` and for `key:` with no value; `!!int` for numbers; `!!seq` for
  sequences; `!!map` for maps.
- The key passes through the environment (`K=`), never interpolated into the yq
  expression, matching the `strenv` discipline at `bin/seams.sh:2687`.
- Callers must already have established that the front matter parses as a map;
  both do (`bin/seams.sh:1788`, `bin/seams.sh:3029`).
- Fork cost is the same `awk` + `yq` pair the replaced `fm_get` call spent, so
  non-scope validation is fork-neutral and scope validation gains one pair.

### `bin/seams.sh` — `validate_record_artifact` (record + author entrance)

- Delete lines 1796-1797 (the `fm_get` + `case` pair).
- Call the helper immediately after the artifact-kind `case` at line 1790 and
  before the `seam_scope` branch at line 1791; on a finding, `die` with the
  helper's line.
- Entrance coverage follows: `seams record` calls this at `bin/seams.sh:2206`,
  before `artifact_stage` and before any ledger append, and `seams plan|report`
  calls it at `bin/seams.sh:2700`, before `mv -f "$tmp" "$path"`. Rejection
  leaves ledger and destination untouched with no extra work.

### `bin/seams.sh` — `matter_check_file` (`seams matter --check` entrance)

- Delete lines 3059-3060.
- Call the helper immediately after the `issue:` presence check and immediately
  before the `seam_scope` branch at line 3040; on a finding, pass the line to
  `_mc` so it joins the accumulated findings and the non-zero exit.
- Finding *order* changes for artifacts that fail several checks at once: this
  finding now precedes the `title:` finding. `--check` remains non-mutating.

### `bin/seams.sh` — `cmd_author` reserved key

- In the `--set` parser (lines 2570-2574) and the `--list` parser (lines
  2575-2579), add a guard beside the existing `commit_slots` guard:
  `[[ "${pair%%=*}" != "requires_human_approval" ]] || die "requires_human_approval is typed: use --requires-human (Tier 3 sets it automatically); --set/--list cannot write it"`,
  with the `lpair` twin for `--list`.
- Nothing else in `cmd_author` changes: the Tier 3 auto-set at line 2668, the
  `yq -n` defaults at line 2670, and the `--requires-human` assignment at line
  2679 stay exactly as they are.

### `template/shared/front-matter.md` — shipped contract

In the paragraph at line 74 ("Agents never hand-write this block…"), add the
typed rule: `requires_human_approval` is optional; when present it must be an
unquoted `true` or `false`; quoted booleans, `null`, empty strings, numbers,
sequences and maps are rejected by `seams matter --check` and at record time;
the typed authoring path is `--requires-human` or `--tier 3`, and `--set` /
`--list` refuse the key. Two sentences, same register as the neighbouring
`commit_slots` paragraph.

### `CHANGELOG.md` — `[Unreleased]`

Add a `### Changed` entry under `## [Unreleased]` (line 8) describing the typed
contract, the four covered artifact kinds, the three covered entrances, that
omission stays legal, and that `--set`/`--list` now refuse the key. Do not bump
`VERSION` — `AGENTS.md` binds the version bump to the release commit.

### Regenerated distribution artifacts

Run `./install.sh` from the clone root, per `AGENTS.md` step 2. Expected diff:
the five `build/pi/agents/*.md` files that inline `front-matter.md`, plus
`checksums.txt` entries for `bin/seams.sh`, `template/shared/front-matter.md`
and those five files. `manifest.txt` should be byte-identical because no file is
added or removed; if it changes, commit it too. Never hand-edit `build/`.

## Production Deploy Safety

No service deploy. The shipped surface is the curl install, which reads
`manifest.txt` and verifies downloads against `checksums.txt`
(`install.sh:150-177`); a commit carrying `bin/seams.sh` with stale checksums
breaks remote installs. Safety condition: the `template/` edit, the regenerated
`build/` output, `manifest.txt` and `checksums.txt` land in this seam's single
commit together, per `AGENTS.md` step 3. Merge independently to `main`.

## Test Plan

New, in `tests/seams-record-scenarios.sh` (uses the existing `make_repo`,
`write_plan`, `write_report`, `record_out`, `expect_record_fail` helpers):

- `scenario_requires_human_typed_matrix` — direct semantic matrix over
  `seams matter --check`. Rows: omitted, `true`, `false`, `"true"`, `'false'`,
  `TRUE`, bare `requires_human_approval:`, `null`, `""`, `1`, `[true]`,
  `{a: b}`. Columns: `master_plan` (the `docs/plans/master.md` fixture),
  `seam_plan`, `seam_report`, and a `seam_scope` written inline in the shape used
  at `tests/seams-route-scenarios.sh:70-88`. Expected: the first three rows exit
  0 and print `  ok`; every other row exits 1 and prints one finding naming the
  observed tag (`!!str`, `!!null`, `!!int`, `!!seq`, `!!map`, and `!!bool` with
  the spelling `TRUE`). Expected additionally: the artifact's shasum is
  unchanged across a failing check, mirroring the assertion at
  `tests/seams-record-scenarios.sh:1012-1016`.
- `scenario_requires_human_record_atomicity` — CLI integration. A plan carrying
  `requires_human_approval: "true"` is refused by `seams record --outcome
  approved`; expected: non-zero exit, the diagnostic naming `!!str`, the
  ledger's line count unchanged, and `seams state` reporting the same stage as
  before the attempt.

New, in `tests/seams-author-scenarios.sh` (uses `make_repo`, `author`,
`assert_contains`, `assert_file_absent`, `assert_file`):

- `scenario_reserved_human_flag` — expected: `seams plan --set
  requires_human_approval=true` and `--list requires_human_approval=true` both
  exit non-zero naming `--requires-human`, and the destination
  `NNNN-…-plan.md` does not exist afterwards.
- `scenario_typed_defaults_unchanged` — expected: a Tier 1 plan writes
  `requires_human_approval: false`, `--requires-human` on a Tier 1 plan writes
  `requires_human_approval: true`, a Tier 3 plan writes
  `requires_human_approval: true` without the flag, and all three pass
  `seams matter --check`.

Register each new scenario in its suite's bottom call list
(`tests/seams-record-scenarios.sh:1284-1302` and
`tests/seams-author-scenarios.sh:122-124`).

Verification to run, in order:

```
bash -n bin/seams.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-author-scenarios.sh
bash tests/seams-route-scenarios.sh
bash tests/run-all-scenarios.sh
```

`tests/seams-route-scenarios.sh` is named explicitly because it is the only
suite driving `seam_scope` through `matter --check` and `record`
(`tests/seams-route-scenarios.sh:123`, `:129`), the path the hoisted check now
covers. `tests/run-all-scenarios.sh` is the full pass and is required before the
report; no slow path exists beyond it in this repository. After `./install.sh`,
`git status --short` must show only the regenerated files listed above.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| `TRUE` / `True` accepted as `!!bool` while `bin/seams.sh:1832` compares `== "true"` | Artifact passes validation, then silently skips the human gate | Agent must confirm with user | Addressed — Design Decision 2 requires the exact lowercase spelling |
| Hoisting above the `seam_scope` early returns newly validates scope artifacts | A legacy scope carrying the field would start failing `seams record --outcome recorded` | Agent must check instructions | Addressed — `template/shared/seam-scope-format.md` defines no such field, so the affected population is empty; acceptance criterion 1 requires the coverage |
| `matter --check` finding order changes for multi-failure artifacts | A brittle assertion could break | Agent may decide | Addressed — no fixture holds `matter --check` output and `scenario_matter_check` uses `assert_contains` only |
| An existing caller passes `--set requires_human_approval=…` | That call now fails instead of writing a quoted string | Agent must confirm with user | Addressed — the string it wrote today is exactly what VAL-001 outlaws; the message names `--requires-human` and the changelog records the break |
| `./install.sh` writes to `~/.seams` on the implementer's machine | Local install advanced to this checkout | Agent must check instructions | Addressed — `AGENTS.md` step 2 mandates `./install.sh` as the regeneration path |
| Helper adds a `yq` fork per validated artifact under `matter --check --all` | Slower lint on large artifact folders | Agent may decide | Addressed — it replaces the `fm_get` pair it removes, so only scope artifacts gain one pair |

## Dependencies

- `docs/plans/2026-08-01-validation-contracts.md` must exist, be registered with
  `seams set plan`, and carry both approvals in the ledger before this seam can
  record: when `.seams/seams.toml` sets `workflow = "spike-first"`,
  `cmd_record` refuses non-research seams until the master plan reaches
  `master_plan_approved` (`bin/seams.sh:2599-2612`).
- `yq` v4 on `PATH`. Every suite already asserts this at startup (for example
  `tests/seams-record-scenarios.sh:11`), and the tag/`has()` behavior the helper
  relies on was confirmed against v4.53.2.
