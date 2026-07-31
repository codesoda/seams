---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline shared by three authoring agents"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical source move whose delivered agent prompts are byte-identical, per **Approval Tiers** 'Mechanical No-Behavior-Change'."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "Three authoring prompts carry the same ten-line editing checklist verbatim, so any correction must be applied three times or silently drift. This seam extracts those ten lines into a shipped shared partial without changing a single delivered prompt byte."
summary: "Extract the duplicated ten-line editing checklist from three agent prompts into template/shared/artifact-editing-discipline.md, proving byte-identical regeneration."
key_points:
  - "The partial holds exactly the ten common numbered-rule lines; each role's heading and 'Before editing an existing X document:' line stays in its own prompt."
  - "Byte-identity gate: after ./install.sh, `git diff --exit-code -- build/` must be clean for all eighteen generated agents."
  - "Install scenarios extend to prove the new partial is a copied snapshot in both remote and local-clone trees and renders project config identically."
depends_on: []
expected_files:
  - template/shared/artifact-editing-discipline.md
  - template/pi/agents/master-planner.md
  - template/pi/agents/seam-planner.md
  - template/pi/agents/seam-reporter.md
  - manifest.txt
  - checksums.txt
  - tests/seams-install-scenarios.sh
risk_flags: []
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Single-source the artifact-editing discipline shared by three authoring agents

Front matter above is the skim index; the sections below are the reviewable body.

## Human Summary

Three SEAMS authoring agents each carry the same ten-line checklist telling them
how to edit an existing markdown artifact. Today a correction to that checklist
has to be made three times, and nothing detects it when only two copies are
updated. This seam moves those ten lines into one shared file that the three
prompts pull in, so the rule has a single home.

Nothing an agent reads changes. The prompts that ship to users are reassembled
from the shared file and must come out byte-for-byte identical to what ships
today; the build check is exactly that comparison. Nothing user-visible changes.

## Discovery Summary

- The duplicated block is ten lines: `template/pi/agents/master-planner.md:168-177`,
  `template/pi/agents/seam-planner.md:152-161`, and
  `template/pi/agents/seam-reporter.md:97-106`. Extracting the three ranges and
  hashing them yields one identical digest, so the common material is exactly
  those ten lines with no per-role wording inside them.
- The role-specific material sits immediately above each block and differs in
  every copy: headings `## Editing master plan markdown` (`master-planner.md:164`),
  `## Editing seam plan markdown` (`seam-planner.md:148`), and
  `## Editing seam report markdown` (`seam-reporter.md:93`); intro sentences
  `Before editing an existing master plan document:` (`master-planner.md:166`),
  `... seam plan document:` (`seam-planner.md:150`), and `... seam report
  document:` (`seam-reporter.md:95`).
- No fourth copy exists. `grep -rn oldText template/` returns exactly
  `master-planner.md:172`, `seam-planner.md:156`, `seam-reporter.md:101`.
- The renderer collapses a marker-only line. In `render_file` (`bin/seams.sh`),
  after a successful include the loop runs
  `if [[ "$did_include" == 1 && -z "$rest" ]]; then continue; fi`, so a line
  whose entire content is one `{{@...}}` marker contributes the included file's
  bytes and no line of its own. This is why substituting a marker for the ten
  lines can be byte-neutral.
- Non-config includes resolve against the including file's directory
  (`include="$dir/$raw"` in `render_file`), which is why every existing agent
  include is spelled `{{@../../shared/...}}`.
- Config markers survive stage 1. With `RENDER_CONFIG_DIR` empty, `render_file`
  re-emits `{{@config/...}}` verbatim; `build.sh` invokes
  `bash "$SEAMS" --no-log render "$src" --out "$OUT_DIR/$base"` with no
  `--config`, so the three target agents keep exactly three literal
  `{{@config/` markers each in `build/pi/agents/`.
- A headingless shared fragment is established practice:
  `template/shared/how-you-run.md` starts with prose and is inlined under each
  role's own `## How You Run` heading. Every one of the seventeen files in
  `template/shared/` ends with a single newline and no trailing blank line.
- Manifest order is mechanical: `bin/gen-manifest.sh` emits
  `find template build -type f ... | LC_ALL=C sort`, so
  `template/shared/artifact-editing-discipline.md` lands immediately before
  `template/shared/boundary-drift.md` — line 64 of `manifest.txt`, taking both
  `manifest.txt` and `checksums.txt` from 81 to 82 rows.
  `gen_checksums` in `install.sh` walks the manifest in order, so the checksum
  file's row order follows.
- Surprise worth pinning: `tests/seams-install-scenarios.sh` builds its local
  clone with `git ls-files -z | xargs -0 tar cf -`. An untracked new partial is
  therefore absent from the clone, `build.sh` inside that clone dies on
  `file not found` *after* its `rm -rf "$OUT_DIR"`, and the scenario fails in a
  way that does not name the real cause. The file must be `git add`ed before any
  suite runs.
- Byte-neutrality was rehearsed outside this checkout: a scratch copy of
  `template/` plus `bin/seams.sh` with the partial extracted and the three
  markers inserted, rendered exactly as `build.sh` renders, reproduced all
  eighteen `build/pi/agents/*.md` files byte-for-byte (`diff -rq` clean), and a
  second pass with `--config template/config` left zero residual `{{@`.

## Seam Boundary

- **Smallest slice now**: add `template/shared/artifact-editing-discipline.md`
  containing the ten common rule lines, replace those ten lines in the three
  agent sources with one include marker each, regenerate via `./install.sh`,
  extend `tests/seams-install-scenarios.sh` with the snapshot and
  config-render assertions, and land all of it as a single commit.
- **Checklist coverage**: TPL-001 in full.
- **Explicit non-scope**: no other duplicated prose in `template/` is extracted;
  no wording inside the ten lines is edited; `bin/seams.sh`, `build.sh`,
  `bin/gen-manifest.sh`, and `install.sh` are not modified; no `CHANGELOG.md`
  entry; no `docs/` mirror is created.
- **Why this is not smaller**: source, generated output, manifest, and checksums
  are one consistency unit. A commit that adds the partial to `manifest.txt`
  without the matching `checksums.txt` row makes every remote install at that
  SHA die on `no checksum entry for template/shared/artifact-editing-discipline.md`
  (`install.sh`), so splitting the change splits a working installer.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 2 names "mechanical code moves with
  no behavior change". Every delivered artifact — the eighteen files under
  `build/pi/agents/` — is unchanged at the byte level, and the only added test
  code asserts existing installer behavior.
- **Gate impact**: seam plan reviewed by the seam plan reviewer, then
  implementation starts automatically; seam report reviewed, then commit
  proceeds. No human `/discuss` gate; `requires_human_approval: false`.
- **Risk alignment**: the one real hazard is silent byte drift in shipped
  prompts, and it is caught deterministically by a diff gate rather than by
  judgment, which keeps the seam inside Tier 2.

## Design Decisions

**Include boundary — rules only.**
Options: (a) heading + intro + rules in the partial; (b) intro + rules;
(c) the ten rule lines alone. Chosen: (c). (a) and (b) lose because the headings
and intro sentences differ in all three files (`master plan` / `seam plan` /
`seam report`), so hoisting them would either change delivered bytes or force
parameterisation the renderer does not support — it has no variable
substitution, only file inclusion.

**The partial carries no heading of its own.**
Options: open the file with `## Editing artifact markdown`; ship a headingless
fragment. Chosen: headingless. A heading would inject bytes into three built
agents and break byte-identity outright; `template/shared/how-you-run.md`
already establishes the headingless-fragment form for material inlined beneath a
role-owned heading.

**Blank lines stay in the callers.**
Options: absorb the blank line before and after the rules into the partial;
leave both blank lines in each agent source. Chosen: leave them in the source.
The renderer's marker-line collapse only holds when the marker is the whole
line, and keeping the separators outside the partial makes the partial's byte
contract trivially statable: ten lines, final newline, nothing else.

**Relative include path.**
Options: `{{@../../shared/artifact-editing-discipline.md}}`; an absolute path.
Chosen: relative. `render_file` resolves a non-config raw path as `"$dir/$raw"`
against the including file's directory, and an absolute path would be baked to
the author's machine and break in `~/.seams`. Every existing agent include uses
the same `../../shared/` spelling.

**Regeneration via `./install.sh`, not `./build.sh`.**
Options: `./build.sh` then hand-run `bin/gen-manifest.sh`; `./install.sh`.
Chosen: `./install.sh`. It is the path `AGENTS.md` designates, and it is the only
one that runs `build.sh`, regenerates `manifest.txt`, and regenerates
`checksums.txt` in one pass; `build.sh` alone leaves both files stale, which is
precisely the failure this seam must not ship.

**Byte-identity proved by `git diff`, not by a stored hash list.**
Options: capture `shasum -a 256 build/pi/agents/*.md` before the edit and
re-check after; assert `git diff --exit-code -- build/` is clean after
regeneration. Chosen: the git check. `build/` is committed, so the working tree
already holds the authoritative pre-change bytes; an external hash file adds a
step that can be skipped or staged wrong. The checksum rows for
`build/pi/agents/*` inside `checksums.txt` give a second, independent witness.

**Extend `tests/seams-install-scenarios.sh` rather than add a suite.**
Options: a new `tests/seams-partial-scenarios.sh`; extend the install suite.
Chosen: extend. That suite already stands up both proof surfaces — a file://
mirror driven by `bin/gen-manifest.sh` and a `git ls-files` clone install — and
a new suite would duplicate roughly forty lines of that scaffolding to assert
the same tree. `tests/run-all-scenarios.sh` globs `tests/seams-*-scenarios.sh`,
so discovery is unaffected either way.

**No `CHANGELOG.md` entry.**
Options: add an `[Unreleased]` line; add none. Chosen: none. The changelog
records notable changes to SEAMS behavior, and every prompt a user's agents read
is unchanged to the byte; the only user-observable difference is one extra file
in `~/.seams/template/shared/`.

## Proposed Code Changes

### `template/shared/artifact-editing-discipline.md` (new)

Contains exactly the ten lines currently at `template/pi/agents/master-planner.md:168-177`,
copied verbatim — numbered items 1 through 5 with their continuation lines,
including the `oldText` backticks and the en dashes. Byte contract:

- first line begins `1. Write a short checklist`;
- last line ends `patching within it.` followed by exactly one `\n`;
- no leading blank line, no trailing blank line, no heading, no front matter.

### `template/pi/agents/master-planner.md`

Replace lines 168-177 with the single line
`{{@../../shared/artifact-editing-discipline.md}}` — no leading whitespace, no
trailing whitespace. Line 164 (`## Editing master plan markdown`), line 166
(`Before editing an existing master plan document:`), the blank lines at 165,
167 and 178, and `## What You Do Not Do` at 179 are untouched. File goes from
205 to 196 lines.

### `template/pi/agents/seam-planner.md`

Same substitution at lines 152-161; heading at 148 and intro at 150 untouched.
File goes from 195 to 186 lines.

### `template/pi/agents/seam-reporter.md`

Same substitution at lines 97-106; heading at 93 and intro at 95 untouched.
File goes from 132 to 123 lines.

### `manifest.txt` and `checksums.txt` (generated — do not hand-edit)

Produced by `./install.sh`. Expected shape of the diff:

- `manifest.txt`: one added row, `template/shared/artifact-editing-discipline.md`,
  at line 64; 82 rows total.
- `checksums.txt`: one added row in the same position plus three rewritten rows
  for `template/pi/agents/{master-planner,seam-planner,seam-reporter}.md`;
  82 rows total. No row naming a `build/pi/agents/` path may change.

### `build/pi/agents/**` (generated)

Zero diff. This is the acceptance surface, not a change surface.

## Production Deploy Safety

Per **Branching Strategy**, this branches from `origin/main` and targets `main`
with a merge commit. There is no runtime, migration, or service surface. The
deploy hazard is distribution integrity: `install.sh` in remote mode downloads
every path named in the manifest at a pinned SHA and verifies each against that
same SHA's `checksums.txt`. Any commit in which `template/shared/artifact-editing-discipline.md`
appears in one of those files but not the other, or in which a shipped file's
checksum is stale, breaks `curl | bash` installs at that commit. Source,
`build/`, `manifest.txt`, and `checksums.txt` therefore land together in one
commit, with no intermediate commit that is individually installable-broken.

## Test Plan

Existing suites, expected to pass with no fixture edits:

- `tests/seams-template-guard-scenarios.sh` — scans `template` and `build`. The
  ten moved lines contain none of the five stale phrases and none of the three
  content anchors, so the repo scan stays clean and no anchor goes dead.
- `tests/seams-record-scenarios.sh` — `scenario_prompts_have_no_obsolete_commands`
  globs `template/shared/*.md` and now reads the new partial; it contains
  neither `seams transition` nor `seams gate `.
- `tests/seams-slot-scenarios.sh` — greps
  `build/pi/agents/seam-plan-reviewer.md` for split guidance; that file is
  byte-identical, so the assertion is untouched.
- Nothing under `tests/expected/` changes; those fixtures capture
  `seams state` / `info` / `progress` output, which this seam does not touch.

New assertions, all in `tests/seams-install-scenarios.sh`:

1. **Remote install ships the partial** — in scenario 1, after the existing
   `assert_file "$HOME_DIR/checksums.txt"`: the installed
   `$HOME_DIR/template/shared/artifact-editing-discipline.md` exists, is a
   regular file and not a symlink, and is byte-equal to the repository copy.
   Expected outcome: pass; failure means the manifest or checksum row is
   missing, since verification would have aborted the install first.
2. **Local-clone install copies the partial** — add
   `template/shared/artifact-editing-discipline.md` to scenario 4's existing
   non-symlink path loop, assert byte-equality against the clone copy, then
   extend the existing clone-drift check: append a line to
   `$CLONE/template/shared/artifact-editing-discipline.md` and assert the
   installed copy's digest is unchanged. Expected outcome: the install is a
   frozen snapshot, matching the guarantee already asserted for `bin/seams.sh`.
3. **Cross-tree equivalence and identical config rendering** — a new scenario
   appended after scenario 4, using only the two install trees (`$HOME_DIR` from
   the remote path, `$LOCAL_HOME` from the clone path) and never `$CLONE`, whose
   partial and `bin/seams.sh` were deliberately drifted by earlier scenarios.
   It asserts: the partial is byte-equal across both trees and against `$ROOT`;
   `build/pi/agents/{master-planner,seam-planner,seam-reporter}.md` are
   byte-equal across both trees; each of those built agents contains the rule
   text once and exactly three literal `{{@config/` markers; and rendering each
   tree's built agent with that tree's own config —
   `bash "$LOCAL_HOME/bin/seams.sh" --no-log render <agent> --config <tree>/template/config`
   — yields byte-equal output across the two trees with zero residual `{{@`.
   Expected outcome: pass, establishing that stage 1 expanded the shared
   material and stage 2 still owns every config marker.

Verification commands, in order (per **Verification Policy**, smallest loop that
gives real confidence for a distribution-artifact seam):

```
git add template/shared/artifact-editing-discipline.md
SEAMS_SKIP_ROUTER_BUILD=1 ./install.sh
git diff --exit-code -- build/
grep -n 'template/shared/artifact-editing-discipline.md' manifest.txt
git diff --numstat -- manifest.txt checksums.txt
git diff -- checksums.txt | grep 'build/pi/agents'
wc -l manifest.txt checksums.txt
bash tests/seams-install-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/run-all-scenarios.sh
git diff --check && git diff --cached --check
```

Expected results, each a hard gate: `git diff --exit-code -- build/` exits 0 with
no output; the `grep` prints `64:`; `git diff --numstat` prints `1 0 manifest.txt`
and `4 3 checksums.txt`; the `checksums.txt` grep prints nothing; `wc -l` reports
82 for both files; every suite exits 0. The first `git add` is mandatory before
the suites — scenario 4 builds its clone from `git ls-files`, and an untracked
partial makes that install fail for the wrong reason.

Slow-path verification is not recommended: this repository has no cargo or
bugatti surface, and `tests/run-all-scenarios.sh` is the full suite.
`./install.sh` replaces the operator's `~/.seams` with a snapshot of this
checkout, which is the documented consequence of the standard workflow in
`AGENTS.md`.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Partial gains a heading, a leading blank line, or a trailing blank line | Delivered prompt bytes shift in three built agents | Agent may decide | Addressed — byte contract pinned above; `git diff --exit-code -- build/` is the gate |
| Include marker line carries leading or trailing whitespace | `render_file` stops collapsing the line and emits a stray blank line | Agent may decide | Addressed — marker must be the sole content of the line |
| New partial left untracked before the suites run | Clone-based local install scenario fails after `build.sh` has already cleared `build/pi/agents` | Agent may decide | Addressed — `git add` is the first verification step |
| `./build.sh` used instead of `./install.sh` | `manifest.txt` and `checksums.txt` go stale; remote installs never fetch the partial | Agent may decide | Addressed — regeneration command pinned |
| Manifest and checksums land in different commits | Remote install at the intermediate SHA dies on `no checksum entry` | Agent may decide | Addressed — single-commit boundary stated in Production Deploy Safety |
| A later edit to the partial now changes three prompts at once | Intended coupling, but a careless edit fans out further than before | Agent may decide | Addressed — the fan-out is visible as three changed `checksums.txt` rows plus three changed built agents in every future diff |
