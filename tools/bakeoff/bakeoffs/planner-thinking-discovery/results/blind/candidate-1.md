---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front-matter contract"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** — a resolution-logic change: every public validation entrance starts rejecting front matter it accepts today."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-VAL-001-typed-approval-front-matter"
pr_strategy: "single_pr"
seam_pr_shape: single_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "The three validation entrances share a requires_human_approval check that cannot see YAML types, so a quoted boolean, a number, or an explicit null all pass while claiming to be a boolean gate. This seam replaces that string check with one tag-based contract so the field either is absent or is a real boolean, everywhere."
summary: "Enforce a typed, unquoted-boolean requires_human_approval across all four artifact kinds and all three validation entrances."
key_points:
  - "One shared helper fm_bool_findings replaces the duplicated string check in validate_record_artifact and matter_check_file."
  - "Omission stays legal; every present non-!!bool value is rejected with the observed YAML tag."
  - "--set/--list refuse the reserved field; --tier 3 and --requires-human stay byte-identical."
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
risk_flags: ["validation-contract-tightening", "rejects-previously-accepted-front-matter"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front-matter contract

Front matter above is the skim index; the sections below are the reviewable body.

## Human Summary

SEAMS artifacts carry a `requires_human_approval` flag that decides whether a
human approval gate applies. Today the CLI claims to check that the flag is a
boolean but cannot tell a boolean from a quoted string, a number, or an
explicit null. This seam makes the flag mean what it says: leave it out, or
write a real YAML boolean — anything else is refused, by the same rule at every
command that validates an artifact. It is the first validation contract on
`docs/plans/2026-08-01-validation-contracts.md`, and the one whose looseness can
silently weaken an approval gate. Artifacts using `true`, `false`, or nothing
behave exactly as before; any other shape now fails `seams matter --check`,
`seams record`, and `seams plan|report` with one message naming the YAML type
found, and `--set` refuses the field and points at the typed flag.

Tier 3 detail: the risky change is that three entrances begin rejecting input
they accept today — the string comparisons at `bin/seams.sh:1796-1797`
(`validate_record_artifact`) and `:3059-3060` (`matter_check_file`) become a
YAML-tag test. Blast radius: acceptance of artifact front matter at record,
lint, and author time. Out of scope: what the flag means once accepted — stage
derivation, gate semantics, the ledger, and every existing artifact file are
untouched.

## Discovery Summary

- The current check cannot make the required distinction. Both entrances read
  the field through `fm_get` (`bin/seams.sh:1006`), which is
  `yq -oy -r '<expr> // ""'`. Verified against yq v4.53.2: `false // ""`
  returns the empty string, so `false`, `null`, `""`, and an omitted key are
  indistinguishable there, and `"true"` prints as `true`. The
  `case "$required" in ""|true|false)` guard therefore accepts every form
  VAL-001 requires it to reject.
- The repository already has the pattern this seam needs. `commit_slots` is
  validated in `slot_lint_findings` (`bin/seams.sh:1704-1719`) with
  `fm_block | yq -e 'has("commit_slots")'` for presence and
  `yq -oy -r '.commit_slots | tag'` for type; its diagnostic reads
  `commit_slots must be an unquoted YAML integer >= 1 (got tag '!!str')`
  (`bin/seams.sh:1708`). This seam mirrors that probe and that wording.
- Three public entrances, two functions. `seams record` calls
  `validate_record_artifact` at `bin/seams.sh:2206`; `seams plan|report` calls
  it on the composed temp file at `bin/seams.sh:2700`; `seams matter --check`
  calls `matter_check_file` at `bin/seams.sh:3138`.
- `seam_scope` is currently exempt: both functions return early for it
  (`bin/seams.sh:1794`, `bin/seams.sh:3056`) before the check is reached. AC1's
  "every supported artifact kind" therefore means hoisting the check above
  those returns, not editing the scope branches.
- Rejection is already non-destructive. `validate_record_artifact` runs 300
  lines before `record_append` (`bin/seams.sh:2506`), and in `cmd_author` it
  runs on `$tmp` before `mv -f "$tmp" "$path"` (`bin/seams.sh:2704`). AC2's
  ledger/destination invariant needs no new guard.
- Surprise: a rejected `cmd_author` leaves its `.author.XXXXXX` temp in the
  artifact directory, because `die` calls `exit 1` and bash does not fire the
  `RETURN` trap registered at `bin/seams.sh:2697` on exit (confirmed with a
  standalone bash reproduction). Pre-existing for every current `cmd_author`
  rejection, and invisible to the read surfaces: `seam_plan_file` globs
  `NNNN-*-plan.md` (`bin/seams.sh:1383`) and `matter --all` globs `[0-9]*.md`
  (`bin/seams.sh:3127`). See Identified Risks.
- The typed-default path already emits unquoted booleans. `cmd_author` composes
  `"requires_human_approval": false` via `yq -n` (`bin/seams.sh:2670`) and
  applies `.requires_human_approval = true` for `--tier 3` / `--requires-human`
  (`bin/seams.sh:2668`, `bin/seams.sh:2679`); reproduced with yq v4.53.2, both
  render unquoted. The new rule accepts them unchanged.
- `--set`/`--list` cannot produce a legal value: both assign with
  `yq '.[strenv(K)] = strenv(V)'` (`bin/seams.sh:2687`, `:2692`), which always
  writes a `!!str`. The precedent reserved-key guard is `commit_slots` at
  `bin/seams.sh:2573` and `:2578`.
- `--requires-human` exists (`bin/seams.sh:2565`) but appears nowhere in
  `usage_full`; the `plan|report` synopsis at `bin/seams.sh:339-341` lists only
  `--set`, `--list`, `--overwrite`, `--allow-long`.
- Nothing asserts the current diagnostic: `must be boolean` occurs only at
  `bin/seams.sh:1797` and `:3060`, and tests mention `requires_human_approval`
  only inside fixture front matter (`tests/seams-record-scenarios.sh:143`,
  `tests/seams-slot-scenarios.sh:118`, `:399`, `:425`), always unquoted `false`.
- Distribution fan-out is bounded. `template/shared/front-matter.md` is inlined
  into exactly five agents — `seam-planner`, `seam-plan-reviewer`,
  `seam-implementer`, `seam-reporter`, `seam-report-reviewer`. `manifest.txt`
  ships `bin/seams.sh`, `template/**`, and `build/**` but no `tests/**` and no
  `CHANGELOG.md` (`bin/gen-manifest.sh`), so the manifest stays byte-identical
  and only `checksums.txt` moves.

## Seam Boundary

- **Smallest slice now**: one shared typed-boolean helper in `bin/seams.sh`,
  wired into `validate_record_artifact` and `matter_check_file`; a reserved-key
  guard for `requires_human_approval` in `cmd_author`'s `--set`/`--list`
  parsing; the `template/shared/front-matter.md` contract line; the
  `[Unreleased]` changelog entry; one new test suite; and the regenerated
  distribution artifacts. One commit.
- **Checklist coverage**: VAL-001 in full.
- **Explicit non-scope**: `fm_get`, `fm_load`, `artifact_stage`'s
  `ART_REQ_HUMAN` derivation (`bin/seams.sh:1830-1832`), `plan_supports_report`
  (`bin/seams.sh:1368`), the ledger record schema, `seams state`/`progress`/
  `info` output, every other front-matter field, and every existing artifact on
  disk. No migration, no rewrite, no new flag.
- **Why this is not smaller**: `checksums.txt` covers `bin/seams.sh` and
  `template/shared/front-matter.md` together (`install.sh:43-50`), so any split
  that lands code without regeneration publishes a commit whose committed
  checksums disagree with its own shipped files — a broken remote install at
  the intermediate commit. Splitting the doc from the enforcement ships a
  contract the binary does not implement, in the opposite order. The two
  entrances share one helper and cannot compile-and-test apart.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3, "Behavior / Schema Change —
  resolution logic changes". The acceptance predicate of `seams record`,
  `seams matter --check`, and `seams plan|report` changes; front matter that is
  recordable today becomes unrecordable.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication (**Review Process**).
- **Risk alignment**: the matrix below has exactly one blast-radius row — newly
  rejected legacy front matter — and it is the reason for the tier. Nothing
  independent is bundled: the doc, changelog, and dist regeneration are the
  same change's obligations, not separate concerns.

## Design Decisions

**1. Type detection: YAML tag probe vs. tightened string match vs. raw-line regex.**
Chosen: `has(<key>)` plus `| tag` through `fm_block | yq`. A tightened string
match cannot work — `fm_get`'s `// ""` collapses `false`, `null`, `""`, and
omission into one value (verified above), so no string predicate can separate
them. A regex over the raw front-matter line would re-implement YAML scalar
resolution outside yq and would disagree with yq on `True`, `~`, and block
scalars. The tag probe is also the established local pattern
(`bin/seams.sh:1705`), and it delegates "what is a boolean" to the same
resolver that every other read of the file already uses.

**2. One helper vs. duplicating the case at both entrances.**
Chosen: one keyed helper, `fm_bool_findings <file> <key>`, called from both.
Duplication is what produced the current defect: two copies of the same case
statement already drifted into two different messages (`bin/seams.sh:1797`
without the observed value, `:3060` with it). AC2 requires one shared rule; a
single function makes that structurally true rather than conventionally true.
The field name is a parameter so the next typed boolean reuses it;
`requires_human_approval` is its only caller in this seam.

**3. Covering `seam_scope`: hoist above the early return vs. check inside the scope branch.**
Chosen: hoist. Both functions validate `artifact` before branching
(`bin/seams.sh:1790`, `:3034-3038`), so one call placed after the kind check and
before the scope early return covers all four kinds with one insertion point per
function. A second call inside each scope branch reintroduces the duplication
decision 2 removes.

**4. Blocking `--set`/`--list` at parse time vs. letting the composed artifact fail validation.**
Chosen: reject at parse time, mirroring `bin/seams.sh:2573`/`:2578`. Failing
downstream would satisfy "cannot write this reserved field" literally, but the
author would get a YAML-type diagnostic about a value they never typed as YAML
and no pointer to the right flag; AC3 requires directing the caller to the typed
path. Parse-time rejection also fires before the body is read from stdin, so a
rejected author call cannot consume the draft.

**5. Documenting `--requires-human` in `usage_full`.**
Chosen: add `[--requires-human]` to the synopsis at `bin/seams.sh:341`. The
`--set` rejection names that flag, and naming an undocumented flag is a dead
end. This documents an existing flag and adds none, per AC3; `seams help --full`
is asserted only by substring (`tests/seams-slot-scenarios.sh:369`, `:626`).

**6. Leaving the read surfaces lenient.**
Chosen: do not touch `fm_load` (`bin/seams.sh:1039`) or the `ART_REQ_HUMAN`
derivation (`bin/seams.sh:1830-1832`), which strips quotes and so still treats
`"true"` as a gate. AC4 fixes this as an invariant, and the leniency now fails
safe: a quoted value can no longer be authored or recorded, and where a legacy
file still carries one the derivation errs toward *demanding* the human gate,
never toward skipping it. Tightening the derivation would change stage output
for existing artifacts — what AC4 forbids.

**7. Unresolvable probe result.**
Chosen: a probe matching none of the three expected shapes produces no finding.
Both callers already prove the block parses as `!!map` (`bin/seams.sh:1788`,
`:3029`) before reaching the helper, so an empty probe means a yq failure, not a
bad artifact; failing open keeps a transient tool error from inventing a
rejection, and malformed YAML is still caught by the guard above.

**8. New test suite vs. extending the existing suites.**
Chosen: a new `tests/seams-frontmatter-scenarios.sh`, discovered by the glob at
`tests/run-all-scenarios.sh:6` with no registration edit. The alternative
spreads one contract across `seams-record-scenarios.sh` (77 KB) and
`seams-author-scenarios.sh`, where the matrix stops reading as a matrix.

**9. One commit vs. declaring `commit_slots`.**
Chosen: one commit, so no `commit_slots` field and no Planned Commits table.
Per **Seam Boundary**, the checksum coupling makes every intermediate commit
internally inconsistent — the opposite of what slot commits are for.

## Proposed Code Changes

### `bin/seams.sh` — shared helper (VAL-001)

New function `fm_bool_findings`, placed with the other front-matter helpers
immediately after `fm_get` (`bin/seams.sh:1006`) so both callers see it. It
prints at most one finding line and returns non-zero when it fires, matching
the `slot_lint_findings` convention (`bin/seams.sh:1684`) that the codebase
already consumes with `if ! findings="$(...)"`.

```
# fm_bool_findings <file> <key> -> stdout: one finding line; rc 1 when it fired
probe = fm_block <file> | KEY=<key> yq -p yaml -oy -r \
  '[(has(strenv(KEY)) | tostring), (.[strenv(KEY)] | tag)] | join(" ")'

"false "*   -> omitted            -> no finding, rc 0   # legacy artifacts stay legal
"true !!bool" -> real boolean     -> no finding, rc 0
"true "*    -> present, wrong type -> finding, rc 1
*           -> unresolvable        -> no finding, rc 0   # see Design Decision 7
```

The one diagnostic, deterministic for a given tag and mirroring
`bin/seams.sh:1708`:

```
requires_human_approval must be an unquoted YAML boolean (got tag '!!str')
```

Observed-tag values this produces, verified against yq v4.53.2 — the semantic
matrix the tests assert:

| Front-matter form | Observed tag | Verdict |
| --- | --- | --- |
| field omitted | *(absent)* | accept |
| `true`, `false`, `True`, `TRUE`, `FALSE` | `!!bool` | accept |
| `"true"`, `'false'`, `""`, `yes`, `no`, `on`, `off`, `y` | `!!str` | reject |
| `null`, `~`, bare `requires_human_approval:` | `!!null` | reject |
| `1`, `0` | `!!int` | reject |
| `1.0` | `!!float` | reject |
| `[true]` | `!!seq` | reject |
| `{a: 1}` | `!!map` | reject |

Case folding of `True`/`FALSE` is yq's core-schema resolution, not a decision of
this seam; the contract is "whatever yq tags `!!bool`", which is the same
resolver the rest of the CLI reads front matter with.

### `bin/seams.sh` — `validate_record_artifact` (VAL-001)

Delete lines 1796-1797 (the `required=` read and its `case`) and the now-unused
`required` local at line 1786. Insert the helper call between the artifact-kind
`case` (line 1790) and the `seam_scope` early return (lines 1791-1795), so all
four kinds are covered:

```
if ! rha="$(fm_bool_findings "$f" requires_human_approval)"; then die "$rha"; fi
```

Ordering is preserved for non-scope kinds: the old check already ran before the
`tier` check at line 1798, and the new call still does. `seam_scope` gains the
rule; nothing else changes order. This entrance serves both `seams record`
(`bin/seams.sh:2206`) and `seams plan|report` (`bin/seams.sh:2700`).

### `bin/seams.sh` — `matter_check_file` (VAL-001)

Delete lines 3059-3060 and the now-unused `required` local at line 3023. Insert
the same call, routed to `_mc` instead of `die`, after the `issue` check
(line 3039) and before the `seam_scope` branch (line 3040):

```
if ! rha="$(fm_bool_findings "$f" requires_human_approval)"; then _mc "$rha"; fi
```

`--check` must accumulate findings rather than stop, which is why `_mc` is the
sink; the printed line becomes `  FAIL requires_human_approval must be an
unquoted YAML boolean (got tag '!!str')`. For a non-scope artifact that also
fails `title`, this finding now prints one position earlier; no test asserts
finding order (`tests/seams-record-scenarios.sh:986-1005` uses
`assert_contains`), and clean artifacts still print exactly `  ok`.

### `bin/seams.sh` — `cmd_author` reserved key (VAL-001)

Add one guard to each of the `--set` (after line 2572) and `--list` (after line
2577) branches, in the shape of the adjacent `commit_slots` guards, with one
literal message used in both:

```
requires_human_approval is set by --requires-human (--tier 3 implies it); --set/--list cannot write it
```

Add `[--requires-human]` to the synopsis at `bin/seams.sh:341`. No other
`cmd_author` behavior changes: the `--tier 3` implication at `bin/seams.sh:2668`,
the `--requires-human` assignment at `bin/seams.sh:2679`, and the composed
default at `bin/seams.sh:2670` are untouched and keep emitting unquoted
booleans.

### `template/shared/front-matter.md` — shipped contract (VAL-001)

Add the typed rule immediately after the `commit_slots` paragraph in
**Seam-plan fields**, phrased in parallel with it: `requires_human_approval` is
optional static identity, an unquoted YAML boolean written by
`seams plan --requires-human` or implied by `--tier 3`; omission is legal and
means false; a present value that is not a YAML boolean — quoted, null, empty,
numeric, sequence, or map — is rejected by `seams matter --check`,
`seams record`, and `seams plan|report` alike, for master plans, seam plans,
seam reports, and seam scopes. Add the matching one-line rule to the **Rules**
list. Do not change `template/shared/seam-plan-format.md` or
`seam-plan-template.md`: both already instruct `requires_human_approval: true`
unquoted, which remains correct.

### `CHANGELOG.md` — `[Unreleased]` (VAL-001)

Add a `### Changed` subsection under `[Unreleased]` (line 8, currently empty)
naming the tightened rule, the three commands, the four artifact kinds, that
omission stays legal, and that `--set`/`--list` now refuse the field. No
`VERSION` bump — releases are cut as their own commit per `AGENTS.md`.

### Regenerated distribution artifacts (VAL-001)

Run `./install.sh` from the repo root, per `AGENTS.md` step 2 of "Workflow when
you change an agent prompt, a shared partial, or a config partial": it calls
`build.sh` and regenerates `manifest.txt` and `checksums.txt`. Expected diff:
the five `build/pi/agents/*.md` files that inline `front-matter.md`, plus
`checksums.txt` rows for those five, for `bin/seams.sh`, and for
`template/shared/front-matter.md`. `manifest.txt` must come back byte-identical
— the new test file lives under `tests/`, which `bin/gen-manifest.sh` does not
ship; a `manifest.txt` diff means something unplanned was added, so stop and
report. If `./install.sh` cannot run because `pi` is absent from PATH
(`install.sh:77`), do not hand-build `checksums.txt`: report the blocker,
because that file is the remote-install integrity surface and a hand-written one
can diverge silently.

## Production Deploy Safety

No deploy target: a shell CLI plus committed prompt text. Safety is the
checksum coupling — `bin/seams.sh`, `template/shared/front-matter.md`, the five
regenerated `build/` agents, and `checksums.txt` land in one commit, or a remote
`curl` install fails verification (`install.sh:130-160`). Merge independently to
`main` after the Tier 3 report gate.

## Test Plan

New suite `tests/seams-frontmatter-scenarios.sh`, auto-discovered by
`tests/run-all-scenarios.sh:6` and invoked as `bash "$suite"`, so file mode does
not matter. Reuses `make_repo` per scenario (`tests/seams-author-scenarios.sh:20`)
and the two-entrance shape of `assert_lint_and_record_reject`
(`tests/seams-slot-scenarios.sh:145`).

- `scenario_bool_matrix` — direct coverage of `fm_bool_findings` over every row
  of the matrix above, loaded via `SEAMS_SOURCE_ONLY=1 source "$SEAMS"` (hook at
  `bin/seams.sh:5191`; precedent `tests/seams-slot-scenarios.sh:155-160`).
  Expected: accept rows produce empty output and rc 0; reject rows produce
  exactly one line carrying the expected tag and rc 1.
- `scenario_entrances_agree` — one representative reject form per tag, for each
  of `master_plan`, `seam_plan`, `seam_report`, `seam_scope`. Expected:
  `matter --check` and `record` both fail with the identical sentence.
- `scenario_omission_and_booleans_pass` — same four kinds with the field
  omitted, `true`, and `false`: lint prints `  ok` and record succeeds.
- `scenario_record_is_atomic` — a rejected record leaves
  `.seams/<issue>/records/ledger.jsonl` byte-identical, including the
  absent-file case.
- `scenario_author_rejects` — `--set requires_human_approval=true` and
  `--list requires_human_approval=true` both fail with the reserved-field
  message naming `--requires-human`, and the destination plan file is absent
  afterwards (`assert_file_absent`, `tests/seams-author-scenarios.sh:17`).
- `scenario_typed_flags_unchanged` — `--tier 3` and `--tier 1 --requires-human`
  both write the exact line `requires_human_approval: true`; `--tier 1` alone
  writes `requires_human_approval: false`; each result lints clean.

Verification commands, in order:

```
bash tests/seams-frontmatter-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-author-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
git status --porcelain            # after ./install.sh: expect no manifest.txt diff
```

The full `run-all-scenarios.sh` sweep is the slow path and is required here:
this seam edits two functions that every artifact-writing scenario in the repo
passes through, so suite-local runs cannot show the compatibility guarantee in
AC6. Existing suites must pass with no edits to their expected output.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A pre-existing artifact carries `requires_human_approval: "true"` and now fails at record time | A live seam stalls until a one-token hand edit; the edit re-opens review via the digest binding | Agent must confirm with user | Addressed — intended by VAL-001; the diagnostic names the tag and the fix is unquoting, not a migration. Surfaced at the Tier 3 plan gate. |
| The tag probe disagrees with yq's resolver on a form nobody enumerated | An artifact is accepted or rejected against the reviewer's expectation | Agent may decide | Addressed — the rule delegates to `yq \| tag`, so probe and resolver are the same code; the matrix test pins the enumerated forms. |
| Hoisting the check above the `seam_scope` early return changes an existing failure message | A scope artifact fails with an unexpected diagnostic | Agent may decide | Addressed — scopes have no `requires_human_approval` in `seam-scope-format.md`, so the helper is silent on every existing scope; no test writes the field on a scope. |
| Finding order in `matter --check` shifts one position | A brittle order-dependent assertion breaks | Agent may decide | Addressed — every existing assertion uses `assert_contains`; verified across `tests/seams-record-scenarios.sh` and `tests/seams-slot-scenarios.sh`. |
| A rejected `seams plan` leaves a `.author.XXXXXX` temp in the artifact folder | Stray dotfile accumulates in `.seams/<issue>/` | Agent must check instructions | Deferred — pre-existing (`die` skips the `RETURN` trap at `bin/seams.sh:2697`), invisible to `seam_plan_file` and `matter --all` globs, and repairing it would change behavior AC3/AC4 require to stay identical. Raise as a follow-up checklist item. |
| `./install.sh` regenerates more than the six expected `build/`+`checksums` entries | Unrelated drift ships inside a Tier 3 commit | Agent must confirm with user | Addressed — `git status --porcelain` is a named verification step; any `manifest.txt` diff or unexpected `build/` file stops the seam. |
