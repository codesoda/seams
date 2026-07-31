---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front-matter contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because it changes the accept/reject behavior of the field that arms the human approval gate, across every artifact kind and every validation entrance."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-human-approval"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "The field that arms the human approval gate is validated today by a string comparison on fm_get output, which coerces away YAML type: quoted booleans, null, and an empty string all pass, seam_scope artifacts are never checked at all, and generic --set can write the field as a string. This seam replaces that with one tag-based rule shared by every validation entrance."
summary: "One shared static contract makes a present requires_human_approval an unquoted lowercase YAML boolean at matter --check, record, and plan|report authoring."
key_points:
  - "New human_flag_findings helper in bin/seams.sh is the single rule; matter_check_file, validate_record_artifact, and cmd_author are its only callers."
  - "Omission stays legal; every present non-boolean form is rejected with one diagnostic naming the observed YAML tag."
  - "Verification is the new tests/seams-frontmatter-scenarios.sh suite plus the full existing suite, unchanged."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/front-matter.md
  - CHANGELOG.md
  - tests/seams-frontmatter-scenarios.sh
  - build/pi/agents/seam-planner.md
  - build/pi/agents/seam-plan-reviewer.md
  - build/pi/agents/seam-implementer.md
  - build/pi/agents/seam-reporter.md
  - build/pi/agents/seam-report-reviewer.md
  - checksums.txt
risk_flags: ["approval-gate-semantics", "legacy-artifact-rejection"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front-matter contract

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the flag that decides whether a human must approve an artifact mean
exactly one thing: leave it out, or write a real yes/no. Today a value written
in quotes, or left blank, is accepted and then silently read as "no human
needed" — the tool calls the artifact valid while the gate it describes never
fires. Artifacts that already omit the field or write it plainly are
unaffected; malformed values are now refused by name and by type at lint time.

Tier 3 driver: the accept/reject boundary of `requires_human_approval` changes,
and that field is one of the three inputs to `ART_REQ_HUMAN` in
`artifact_stage` (`bin/seams.sh:1830-1832`), the flag that decides whether the
human `/discuss` gate is required. The Proposed Code Changes entry carrying it
is `bin/seams.sh` / new `human_flag_findings`. Blast radius: `seams matter
--check`, `seams record`, and `seams plan|report` newly reject artifacts whose
present value is not an unquoted lowercase boolean, including artifacts already
on disk. No stored state changes, no ledger schema change, no artifact rewrite.
Out of scope: `fm_load`, `artifact_stage`, and every read-only surface
(`state`, `progress`, `info`, `summary`, `matter` without `--check`).

## Discovery Summary

The rule exists twice today and is type-blind in both places. `matter_check_file`
(`bin/seams.sh:3059-3060`) and `validate_record_artifact` (`bin/seams.sh:1796-1797`)
each read the field with `fm_get`, which is `fm_block | yq '<expr> // ""'`
(`bin/seams.sh:1006`). That pipeline erases YAML type: `"true"` returns `true`,
`'false'` returns `false`, and both an explicit `null` and `""` return the empty
string, so all four match the `""|true|false` case and pass. `1`, `[true]`, and
`{a: 1}` are rejected today, but by a string case whose message quotes the
flattened rendering, not the type.

`seam_scope` is not covered at all: both entrances take an early return for
scope artifacts (`bin/seams.sh:1791-1795` and `bin/seams.sh:3040-3055`) before
the field is read.

`cmd_author` composes front matter with `yq`, so `--requires-human` and the
Tier 3 auto-set write an unquoted `true` (`bin/seams.sh:2673`) and the default
writes an unquoted `false` (`bin/seams.sh:2668`). The long-tail escape hatch
does not: `--set` and `--list` assign with `strenv(V)` (`bin/seams.sh:2687`,
`bin/seams.sh:2692`), which always yields a `!!str`. `--set
requires_human_approval=true` therefore writes a quoted boolean that today's
validation accepts and `artifact_stage` reads as not-true.

The exact contract this seam needs already ships for a sibling field.
`slot_lint_findings` validates `commit_slots` by tag — `commit_slots must be an
unquoted YAML integer >= 1 (got tag '!!str')` (`bin/seams.sh:1705-1709`) — then
applies a second lexical check for values carrying the right tag but the wrong
spelling (`bin/seams.sh:1713-1715`, hex), with the matrix at
`tests/seams-slot-scenarios.sh:213-224`. This seam mirrors that shape.

Surprise: an absent key and an explicit `null` are indistinguishable through
`| tag` — `yq` returns `!!null` for both — so presence must be established with
`has()` first, as `slot_lint_findings` does (`bin/seams.sh:1687-1689`).

Second surprise: `True` and `TRUE` resolve to `!!bool` under the installed
`yq` (v4.53.2), while `yes` and `on` resolve to `!!str`. A tag-only rule would
accept `True`, but `fm_load` stores the raw spelling and `artifact_stage`
compares it to the literal `true` (`bin/seams.sh:1832`), so `True` on a Tier 1
or Tier 2 artifact would validate and still leave the human gate disarmed.

No CI workflow directory exists in the checkout; `tests/run-all-scenarios.sh`
globbing `tests/seams-*-scenarios.sh` is the suite runner.

## Seam Boundary

- **Smallest slice now**: one commit adding `human_flag_findings` to
  `bin/seams.sh`, wiring it into the three entrances, reserving the field
  against `--set`/`--list`, updating `template/shared/front-matter.md` and the
  `[Unreleased]` changelog, adding `tests/seams-frontmatter-scenarios.sh`, and
  committing the `./install.sh` regeneration output.
- **Checklist coverage**: VAL-001, in full.
- **Explicit non-scope**: no other front-matter field is retyped in this seam;
  `tier`, `seam_id`, and `checklist_ids` keep their current string-based checks.
- **Why this is not smaller**: `AGENTS.md` requires the `template/` edit, the
  regenerated `build/` output, and the refreshed `checksums.txt` in one commit,
  otherwise remote installs verify-fail against a stale checksum. Splitting the
  CLI rule from its tests would land an unverified validation change, and
  splitting the doc from the rule would ship agents describing a contract the
  CLI does not enforce.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 — "resolution logic changes" and
  "permission changes". The field being retyped feeds `ART_REQ_HUMAN`, which
  selects whether the human gate is mandatory; the seam also changes whether
  existing on-disk artifacts are accepted by `seams record`.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication.
- **Risk alignment**: every row in the risk matrix is a consequence of the same
  single change — one validation rule, three call sites. Nothing independent is
  bundled, so the tier is not inflated by a bad carve.

## Design Decisions

**1. Type detection: YAML tag vs. raw-line regex vs. keeping `fm_get`.**
Options: read `| tag` through `fm_block`; regex the raw front-matter line for
`^requires_human_approval:[[:space:]]*(true|false)[[:space:]]*$`; keep `fm_get`
and add quote-detection. Chosen: `| tag`, with `has()` for presence.
Rationale: the tag is the parser's own verdict, so a value that `yq` resolves
as a string can never be reported as a boolean; `fm_get`'s `// ""` coercion is
precisely the defect being fixed, and re-using it would leave `null` and `""`
indistinguishable from omission. The regex option loses because front matter is
YAML, not lines: it cannot see a flow map, a block sequence, or an anchor, and
`slot_lint_findings` already established the tag idiom for `commit_slots`.

**2. Reject `True`/`TRUE` as well.** Options: accept every `!!bool`; require
tag `!!bool` and lowercase spelling. Chosen: both checks. Rationale: accepting
`True` would certify a value that `artifact_stage` (`bin/seams.sh:1832`) reads
as not-true, so validation would bless an artifact whose human gate is
disarmed. `fm_load` and `artifact_stage` are frozen by the checklist item, so
the strictness has to live in the validator. The precedent is exact:
`commit_slots` accepts `!!int` and then still rejects `0x10` because
`slots_declared_n` needs a plain decimal (`bin/seams.sh:1713-1715`).

**3. One helper, three callers, vs. inline checks.** Options: duplicate the tag
check in `matter_check_file` and `validate_record_artifact`; extract one
helper. Chosen: one helper, `human_flag_findings`. Rationale: the current
duplication is what let the two sites drift into different messages
("...must be boolean" vs. "...must be boolean (got '...')"), and the checklist
item requires one shared rule with one deterministic diagnostic.

**4. Two `yq` invocations vs. one composite.** Options: `has()` then `| tag`
(two forks); a single expression concatenating both (one fork). Chosen: two
invocations, because `slot_lint_findings` uses exactly this pair and
`matter_check_file` already spends roughly twenty `fm_get` forks per file, so
the saved fork is noise against a new string-splitting idiom.

**5. Blocking `--set`/`--list` at parse time vs. letting composition fail.**
Options: let the reserved key through and rely on `validate_record_artifact` to
reject the composed temp file; refuse during argument parsing. Chosen: refuse
during parsing, mirroring the existing `[[ "${pair%%=*}" != "commit_slots" ]] ||
die "use --commit-slots <N>"` guard (`bin/seams.sh:2573`, `bin/seams.sh:2578`).
Rationale: the parse loop runs before `project_root`, `mkdir -p "$dir"`, and the
stdin read (`bin/seams.sh:2612-2634`), so refusal touches no filesystem state;
a generic composition failure would also not name the typed path.

**6. Enforcement stays at the three write/validate entrances.** Only reasonable
approach: the checklist item freezes `fm_get`, `fm_load`, and lifecycle-stage
derivation and forbids migration, and adding the check to `state`, `progress`,
or `info` would fail read-only catch-up on legacy artifacts.

## Proposed Code Changes

### `bin/seams.sh` — new shared rule (VAL-001)

Add `human_flag_findings <file>` immediately after `slot_lint_findings` ends
(`bin/seams.sh:1782`) and before the `validate_record_artifact` comment block
(`bin/seams.sh:1783`). Contract, matching `slot_lint_findings`:

```
human_flag_findings <file>
  stdout : nothing when legal; exactly one finding line when illegal
  return : 0 legal, 1 illegal
  reads  : front matter only, via fm_block; never writes
  caller : must have already established closed front matter that is a !!map
```

Behavior, in order:

1. `fm_block "$f" | yq -p yaml -e 'has("requires_human_approval")'` — false ⇒
   return 0. Omission is legal for every artifact kind.
2. `tag="$(fm_block "$f" | yq -p yaml -oy -r '.requires_human_approval | tag')"`.
   When `$tag` is not `!!bool`, emit and return 1:
   `requires_human_approval must be an unquoted YAML boolean (got tag '!!str')`
3. Otherwise read the raw value and, when it is not exactly `true` or `false`,
   emit and return 1:
   `requires_human_approval must be written lowercase as true or false (got 'True')`

The tag and the value are interpolated; the two strings above are the only two
diagnostic shapes. Both are emitted verbatim by all three callers.

### `bin/seams.sh` — `validate_record_artifact` (`bin/seams.sh:1785`)

Insert the call after the artifact-kind `case` (`bin/seams.sh:1790`) and before
the `seam_scope` early return (`bin/seams.sh:1791`), so all four kinds are
covered by one call site. On a non-zero return, `die "$findings"` — no path
prefix, so the text is byte-identical to the `matter --check` finding. Delete
`bin/seams.sh:1796-1797` and drop `required` from the `local` declaration on
`bin/seams.sh:1786`.

This is the entrance shared by `seams record` (`bin/seams.sh:2206`) and
`seams plan|report` (`bin/seams.sh:2700`). At `bin/seams.sh:2206` the call
precedes `artifact_stage` and every `record_append`, so a rejected record
appends no ledger line and creates no ledger file. At `bin/seams.sh:2700` it
precedes `mv -f "$tmp" "$path"` (`bin/seams.sh:2707`), and the existing `RETURN`
trap removes the temp file, so the destination path is untouched.

### `bin/seams.sh` — `matter_check_file` (`bin/seams.sh:3022`)

Insert the call after the `issue` check (`bin/seams.sh:3039`) and before the
`seam_scope` branch (`bin/seams.sh:3040`), reporting through `_mc "$finding"`
so it increments `bad` and prints as `  FAIL <finding>`. Delete
`bin/seams.sh:3059-3060` and drop `required` from the `local` declaration on
`bin/seams.sh:3023`. Moving the check above `title` reorders findings for an
artifact that fails both; every existing assertion on `--check` output is
`assert_contains`, which is order-independent.

`cmd_matter`'s `--check` loop, exit code, and per-file `ok`/`FAIL` framing are
unchanged.

### `bin/seams.sh` — `cmd_author` reserves the field (`bin/seams.sh:2545`)

Add one guard to the `--set` branch after `bin/seams.sh:2573` and the identical
guard to the `--list` branch after `bin/seams.sh:2578`:

```
[[ "${pair%%=*}" != "requires_human_approval" ]] || die "requires_human_approval is reserved typed front matter: use --requires-human (Tier 3 plans set it automatically); --set/--list would write it as a quoted string"
```

No flag is added. `--requires-human` (`bin/seams.sh:2565`), the Tier 3 auto-set
(`bin/seams.sh:2672`), the `.requires_human_approval = true` assignment
(`bin/seams.sh:2673`), and the composed default `false` (`bin/seams.sh:2668`)
are untouched, so authored front matter stays byte-identical.

### `template/shared/front-matter.md`

Add one paragraph after the `commit_slots` typing paragraph in the seam-plan
field section: the field is optional on every artifact kind; when present it
must be an unquoted lowercase `true` or `false`; `null`, an empty value, quoted
booleans, numbers, sequences, and maps are rejected by `seams matter --check`,
`seams record`, and `seams plan|report` with the observed YAML tag named;
omission reads as no human gate, except master plans and Tier 3 artifacts,
which are gated regardless; `--set`/`--list` cannot write it — use
`--requires-human`. This file is inlined into five agents
(`template/pi/agents/{seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer}.md`),
so the edit fans out to the matching `build/pi/agents/*.md`.

### `CHANGELOG.md`

Add a `### Changed` block under `## [Unreleased]` (currently empty, line 8)
naming the three entrances, the accepted forms, the reserved-field refusal, and
that omission stays legal for existing artifacts. Do not bump `VERSION`; per
`AGENTS.md` the release cut is its own commit.

### Regenerated distribution artifacts

Run `./install.sh` from the repo root — the repository-standard path per
`AGENTS.md`, which calls `build.sh` and regenerates `manifest.txt` and
`checksums.txt`. Expected diff: the five `build/pi/agents/*.md` files above,
plus `checksums.txt` (seven changed entries — those five, `bin/seams.sh`, and
`template/shared/front-matter.md`). `manifest.txt` must be byte-unchanged: it
is generated by `bin/gen-manifest.sh`, which ships `bin/`, `install.sh`,
`build.sh`, `VERSION`, `router/`, `template/**`, and `build/**` — and no file is
added or removed under those roots. `tests/` and `CHANGELOG.md` are not
manifest entries. `./install.sh` also refreshes `$SEAMS_HOME` and may build the
router into `$SEAMS_HOME/.cache`; neither writes into the checkout.

## Production Deploy Safety

There is no deploy. The shipped surface is the curl install, which downloads
per `manifest.txt` and verifies against `checksums.txt`. The commit must
therefore carry the `template/` edit, the regenerated `build/` output, and the
refreshed `checksums.txt` together; a commit missing the regeneration makes
every remote install fail verification on `template/shared/front-matter.md`.
Merge is independent to `main` per **Branching Strategy**.

## Test Plan

New suite `tests/seams-frontmatter-scenarios.sh` — auto-discovered by
`tests/run-all-scenarios.sh` through its `tests/seams-*-scenarios.sh` glob, so
no runner edit is needed. A new suite is chosen over extending the record,
author, and slot suites because the contract spans all three and the checklist
item requires existing tests to pass with unchanged expectations.

Direct semantic matrix (`scenario_typed_flag_matrix`), driving
`human_flag_findings` under `SEAMS_SOURCE_ONLY=1 source "$SEAMS"`
(`tests/seams-slot-scenarios.sh:158`). Cross
each of `master_plan`, `seam_plan`, `seam_report`, `seam_scope` with: absent,
`true`, `false`, `null`, bare `requires_human_approval:`, `""`, `"true"`,
`'false'`, `1`, `[true]`, `{a: true}`, `True`. Expected: the first three exit 0
with empty stdout; every other form exits 1 with exactly one output line —
asserted as a line count of 1, which is the "one deterministic diagnostic"
requirement — carrying `!!null`, `!!str`, `!!int`, `!!seq`, `!!map`, or the
lowercase-spelling finding respectively, identically for all four kinds.

CLI integration:

- `scenario_matter_check_rejects` — `seams matter --check` exits 1 and prints
  `FAIL requires_human_approval must be an unquoted YAML boolean (got tag '!!str')`
  for a quoted-boolean artifact of each kind, `seam_scope` included; a clean
  artifact of each kind still reports `ok`; the artifact's `shasum` is
  identical before and after the failing check.
- `scenario_record_rejects_and_ledger_unchanged` — `seams record <plan>
  --outcome approved --source agent-session:val-1` on a `requires_human_approval:
  null` plan exits non-zero with the `!!null` diagnostic, and
  `.seams/<issue>/records/ledger.jsonl` is byte-identical afterwards (still
  absent when it did not exist).
- `scenario_author_reserves_the_field` — `seams plan ... --set
  requires_human_approval=true` and `... --list requires_human_approval=true`
  both exit non-zero naming `--requires-human`, and the destination
  `.seams/<issue>/0001-*-plan.md` does not exist afterwards.
- `scenario_author_typed_defaults_unchanged` — `--tier 1` writes tag `!!bool`
  value `false`; `--tier 1 --requires-human` writes `!!bool` `true`; `--tier 3`
  writes `!!bool` `true` with no flag; each asserted with
  `yq '.requires_human_approval | tag'`, mirroring the `commit_slots` tag
  assertion at `tests/seams-slot-scenarios.sh:175-176`.

Verification commands, in order:

```
bash -n bin/seams.sh
bash tests/seams-frontmatter-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-author-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
./install.sh && git status --porcelain
```

`git status --porcelain` after `./install.sh` must list only the files in
`expected_files`; any other path means the regeneration was not clean.
Slow-path verification is not recommended — `tests/run-all-scenarios.sh` is the
full suite and there is no service, database, or e2e harness in this
repository. `yq` must be on `PATH`; every scenario suite hard-fails without it.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An artifact already on disk carries a quoted or null value | Its next `seams record` fails until the field is hand-fixed; the edit re-stales the digest and reopens review | Agent must confirm with user | Addressed — decision rule: hand-fix the one line and re-record. No migration and no CLI rewrite, per the checklist item |
| `True`/`TRUE` rejected though the checklist lists only quoted/null/number/seq/map | An author using YAML 1.1 spelling is bounced | Agent must check instructions | Addressed — Design Decision 2; accepting it would validate an artifact whose gate `artifact_stage` leaves disarmed |
| `seam_scope` newly validated | A scope artifact that passed `--check` before now fails on a stray non-boolean value | Agent may decide | Addressed — required by acceptance criterion 1; covered by the matrix and the `matter --check` scenario |
| Finding order in `matter_check_file` changes | A test asserting exact `--check` output would break | Agent may decide | Addressed — every existing assertion is `assert_contains`; the new suite asserts content, not position |
| A future `yq` renames or drops the `!!bool` tag spelling | Every present value is reported as non-boolean | Agent may decide | Addressed — the new matrix pins the tag strings, and `bin/seams.sh:1707` already depends on `!!int` the same way |
| `./install.sh` not run, or its output not committed | Remote installs fail checksum verification on the changed shared partial | Agent must check instructions | Addressed — regeneration is in the single commit and asserted by `git status --porcelain` |

## Dependencies

- `docs/plans/2026-08-01-validation-contracts.md` must exist and be recorded via
  `seams set plan`, then reviewer- and human-approved. Under
  `workflow = "spike-first"`, `cmd_record` refuses every non-research
  implementation record until the master plan reaches `master_plan_approved`
  and is published (`bin/seams.sh:2216-2233`).
- `yq` v4 on `PATH` for both the CLI and the scenario suites.
