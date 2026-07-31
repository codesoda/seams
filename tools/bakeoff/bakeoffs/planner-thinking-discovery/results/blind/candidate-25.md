---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline into a shared partial"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical source move whose delivered agent prompts stay byte-identical, per **Approval Tiers**."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: single_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "The identical five-rule editing checklist is copy-pasted into three authoring agent prompts, so a wording fix has to be applied three times and can silently drift. This seam moves the duplicated rules into one shipped shared partial while leaving every delivered agent prompt byte-identical."
summary: "Extract the five-rule editing checklist duplicated in master-planner, seam-planner, and seam-reporter into template/shared/artifact-editing-discipline.md with zero change to generated output."
key_points:
  - "Only the 10 duplicated list lines move; each role heading and introductory sentence stays in its source prompt."
  - "Byte-identity is proved by an empty `git diff -- build/` after the standard `./install.sh` regeneration."
  - "The install scenario suite gains a render-vs-shipped and remote-vs-local snapshot comparison."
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
created_at: "2026-07-31"
---

# Seam Plan: 0001 - Single-source the artifact-editing discipline into a shared partial

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Three authoring agents carry the same five-rule checklist for editing an existing
markdown artifact, pasted separately into each prompt. This seam moves that
checklist into one shared file the three prompts include, so a future wording fix
is one edit instead of three. Nothing an agent reads changes: the prompts
delivered by the build and by both install paths stay byte-for-byte what they are
today. Nobody operating SEAMS notices anything.

## Discovery Summary

The duplicated block is byte-identical in all three sources: 10 lines, 673 bytes,
at `template/pi/agents/master-planner.md:168-177`,
`template/pi/agents/seam-planner.md:152-161`, and
`template/pi/agents/seam-reporter.md:97-106`. Each block is preceded by a
role-specific `## Editing …` heading and a one-line introduction, and followed by
a blank line and `## What You Do Not Do`. No fourth prompt carries the block:
`grep -rn '^## Editing' template/` returns exactly those three headings.

The renderer in `bin/seams.sh` makes lossless extraction possible. `render_file`
prints the include target's bytes at the marker position, and its
`if [[ "$did_include" == 1 && -z "$rest" ]]; then continue; fi` branch suppresses
the marker line's own newline when the marker is the whole line. A marker alone
on a line plus a partial whose bytes are the block therefore reproduces the block
exactly. `render_file` also appends a newline to a final line that lacks one, so
a missing trailing newline in the partial would not change output.

Two partials already ship without a heading: `template/shared/how-you-run.md` and
`template/shared/research-mode.md` both open with prose. A headless partial is
not a new shape.

The manifest needs no edit. `bin/gen-manifest.sh` ends with
`find template build -type f … | LC_ALL=C sort`, so a new file under
`template/shared/` is picked up automatically and sorts first inside the
`template/shared/` group, ahead of `boundary-drift.md`.

`tests/seams-install-scenarios.sh` builds its remote mirror by running
`bin/gen-manifest.sh` and hashing every manifest entry, and builds its
local-clone fixture with `git ls-files -z | xargs -0 tar cf -`. The new partial
must be `git add`-ed before the suite runs, or the local-clone install dies on
`manifest names a missing file`.

Two other suites touch this material and both stay green by inspection. The
five stale-phrase patterns in `tests/seams-template-guard-scenarios.sh` do not
match any line of the block. `scenario_prompts_have_no_obsolete_commands` in
`tests/seams-record-scenarios.sh` globs `template/shared/*.md` for
`seams transition` and `seams gate `; the block contains neither.

## Seam Boundary

- **Smallest slice now**: create `template/shared/artifact-editing-discipline.md`
  holding the 10 duplicated lines, replace those lines in the three sources with
  an include marker, regenerate `build/` plus `manifest.txt` plus
  `checksums.txt`, and extend the install scenario suite. One commit by default.
- **Checklist coverage**: TPL-001.
- **Explicit non-scope**: the role headings and introductory sentences; every
  other duplicated passage across `template/pi/agents/`; any wording change to
  the five rules; a `docs/` mirror of the new partial; `VERSION` and
  `CHANGELOG.md`.
- **Why this is not smaller**: the partial, the three includes, the regenerated
  output, and the checksums are one atomic unit. Adding the file without the
  includes dedupes nothing. Changing a source without regenerating leaves
  `manifest.txt` and `checksums.txt` stale, which per `install.sh` makes remote
  installs miss the file or fail verification.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 2 — "Mechanical code moves with no
  behavior change". The delivered prompts are unchanged bytes, so no agent
  behavior can move.
- **Gate impact**: plan-reviewer approval starts implementation automatically;
  report-reviewer approval allows the commit. No human `/discuss` gate.
- **Risk alignment**: the only risk in the matrix below is silent byte drift in
  generated output, and it is caught by a mandatory verification command rather
  than by judgment. That keeps the seam at Tier 2 rather than Tier 3.

## Design Decisions

**D1 — Extract the numbered list only, not heading plus intro.**
Options considered: (a) move the heading and introductory sentence into the
partial and parameterize the role noun; (b) ship three near-identical partials,
one per role; (c) extract only the 10 shared lines. Chosen: (c). Option (a) is
not implementable — `render_file` recognizes only `{{@path}}` and `{{@config/…}}`
forms and has no argument or substitution syntax, and it would change the
delivered bytes for at least two of the three roles. Option (b) preserves the
duplication this checklist item exists to remove.

**D2 — The include marker occupies its own full line, in the body, under the
role heading.**
Options considered: relocating the rules to each prompt's `# Reference Material`
block alongside the other shared includes; keeping them in place. Chosen:
keeping them in place. The `# Reference Material` position would move the rules
hundreds of lines away in the rendered prompt and break byte-identity. Sole
occupancy of the line is required by the `did_include == 1 && -z "$rest"` branch
of `render_file`; any prefix or suffix text on that line reintroduces a newline
and breaks the byte match.

**D3 — The partial carries no `# ` heading and no surrounding blank lines.**
Options considered: opening with `# Artifact Editing Discipline` to match the 15
shared partials that start with a heading. Chosen: headless. A heading would be
inlined into the delivered prompt and change its bytes, which acceptance
criterion 2 forbids. `how-you-run.md` and `research-mode.md` are the precedent.
The file ends with exactly one `\n`, matching every other file in
`template/shared/`.

**D4 — Regenerate with `./install.sh`, not `./build.sh`.**
Options considered: `./build.sh` alone; `./build.sh` followed by
`bin/gen-manifest.sh > manifest.txt` and a hand-rolled checksum loop;
`./install.sh`. Chosen: `./install.sh`. `AGENTS.md` names it the workflow step
and states that `./build.sh` alone "leaves `manifest.txt`/`checksums.txt`
stale". `install.sh` local mode calls `build.sh`, regenerates `manifest.txt` from
`bin/gen-manifest.sh`, and regenerates `checksums.txt` via `gen_checksums` over
that manifest, so all three artifacts derive from one checkout in one run. The
hand-rolled variant risks a checksum format or ordering mismatch against the
verification loop in `install.sh` that consumes it.

**D5 — Prove byte-identity with `git diff -- build/`; make sync durable in the
install suite.**
Options considered: committing golden copies of the three pre-change
`build/pi/agents/*.md` files under `tests/expected/`; a new dedicated suite;
the git-diff proof plus install-scenario assertions. Chosen: the last. Golden
copies would need re-blessing on every unrelated prompt edit, which is exactly
the "changing unrelated expected fixtures" acceptance criterion 7 rules out. The
git-diff proof is exact and costs nothing, and the install-scenario assertions
give a permanent guard that ships in the same file acceptance criterion 5 points
at.

**D6 — No `CHANGELOG.md` entry and no `VERSION` bump.**
Options considered: an `### Changed` bullet under `[Unreleased]`. Chosen:
neither. `AGENTS.md` ties the `VERSION` bump to a release commit, and this is not
one. The changelog documents notable changes; the delivered prompts are
byte-identical, so there is no change a user or agent can observe.

## Proposed Code Changes

### New shared partial

`template/shared/artifact-editing-discipline.md` — new file, 10 lines, 673 bytes.
Content is exactly `template/pi/agents/master-planner.md:168-177` as it stands
today: the numbered rules 1 through 5, verbatim, including the en dashes and
backticked `oldText`. No leading blank line, no trailing blank line, no heading,
one terminating newline. Advances TPL-001.

### Three source prompts

Each edit replaces the 10-line block with the single line
`{{@../../shared/artifact-editing-discipline.md}}`. The relative path resolves
from `template/pi/agents/` to `template/shared/`, matching the form of the 72
existing shared includes in that directory. Nothing else in these files changes;
in particular the three `{{@config/…}}` markers per file stay untouched.

| File | Lines replaced | Heading kept above | Intro sentence kept above |
| --- | --- | --- | --- |
| `template/pi/agents/master-planner.md` | 168-177 | `## Editing master plan markdown` | `Before editing an existing master plan document:` |
| `template/pi/agents/seam-planner.md` | 152-161 | `## Editing seam plan markdown` | `Before editing an existing seam plan document:` |
| `template/pi/agents/seam-reporter.md` | 97-106 | `## Editing seam report markdown` | `Before editing an existing seam report document:` |

The blank line between the intro sentence and the block, and the blank line
between the block and `## What You Do Not Do`, are both retained. Advances
TPL-001.

### Generated and distribution files

`build/pi/agents/*.md` — regenerated, and required to be unchanged. All 18 files
must be byte-identical to their committed versions, including the three whose
sources changed.

`manifest.txt` — regenerated. Exactly one added line,
`template/shared/artifact-editing-discipline.md`, immediately before
`template/shared/boundary-drift.md`. No line removed, no line reordered. Total
goes from 81 to 82 entries.

`checksums.txt` — regenerated. One added row for the new partial in the same
manifest position, and three replaced rows for
`template/pi/agents/{master-planner,seam-planner,seam-reporter}.md`. Every
`build/pi/agents/*.md` row keeps its current hash, which is the checksum-level
restatement of byte-identity.

### Install scenario suite

`tests/seams-install-scenarios.sh` — append a scenario after the existing
local-clone scenario 4, reusing `$HOME_DIR` from the verified remote install and
`$LOCAL_HOME` from the local-clone install. It asserts four things:

1. `template/shared/artifact-editing-discipline.md` exists as a regular file and
   not a symlink under both `$HOME_DIR` and `$LOCAL_HOME`.
2. Both installed copies are identical to each other and to the repository file.
3. For each of the three agents, rendering the installed source reproduces the
   installed built agent:
   `bash "$HOME/bin/seams.sh" --no-log render "$HOME/template/pi/agents/<agent>.md" | cmp - "$HOME/build/pi/agents/<agent>.md"`.
   `render` dispatches without a project root and is on the quiet command list,
   so this runs against a bare install directory.
4. Rendering each built agent with project config —
   `render "$HOME/build/pi/agents/<agent>.md" --config "$HOME/template/config"` —
   produces identical bytes from the remote install and the local-clone install.

The three agents to cover are `master-planner`, `seam-planner`, and
`seam-reporter`. Scenario ordering matters: this block must run after scenario 4,
because scenario 4 deliberately appends drift to `$CLONE/bin/seams.sh` as its
final act. Test scaffolding and helper reuse are the implementer's.

## Production Deploy Safety

Nothing is deployed. The shipped artifact is the install payload, and `install.sh`
verifies every downloaded file against `checksums.txt`, dying on
`no checksum entry for <rel>` or `checksum mismatch for <rel>`. Committing the
sources without the regenerated `manifest.txt` and `checksums.txt` would either
omit the new partial from remote installs or hard-fail them. The commit therefore
carries source, generated output, manifest, and checksums together, per
`AGENTS.md`.

## Test Plan

Run from the repository root, in order:

```bash
git add template/shared/artifact-editing-discipline.md
./install.sh
git diff --stat -- build/
git diff --numstat -- manifest.txt checksums.txt
grep -n 'template/shared/artifact-editing-discipline.md' manifest.txt checksums.txt
bash tests/seams-install-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/run-all-scenarios.sh
```

Expected outcomes:

- `git diff --stat -- build/` prints nothing. This is the acceptance criterion 2
  proof, and it covers unrelated generated agents as well as the three targets.
- `git diff --numstat -- manifest.txt checksums.txt` reports `1 0` for
  `manifest.txt` and `4 3` for `checksums.txt`. Any other counts mean a file
  changed that this seam does not own.
- The `grep` finds one row in each file.
- `tests/seams-install-scenarios.sh` prints `seams-install-scenarios: OK` with
  the new assertions passing.
- `tests/seams-template-guard-scenarios.sh` prints `PASS repo scan` with no
  `STALE[` and no `DEAD-ANCHOR` line.
- `tests/run-all-scenarios.sh` exits 0 with every suite at exit code 0.

No expected fixture under `tests/expected/` is touched. `./install.sh` writes to
`$SEAMS_HOME`, so run it where clobbering the developer's own install is
acceptable, or set `SEAMS_HOME` to a scratch directory — the repository-side
regeneration of `build/`, `manifest.txt`, and `checksums.txt` happens either way.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Partial gains a heading, a leading blank line, or a trailing blank line | Delivered prompts change bytes, violating acceptance criterion 2 | Agent may decide | Addressed — `git diff --stat -- build/` must be empty |
| Include marker shares its line with other text | `render_file` emits an extra newline and `build/` drifts | Agent may decide | Addressed — same empty-diff check |
| New partial left untracked when the suites run | Local-clone scenario's `git ls-files` tar omits it and the install dies on `manifest names a missing file` | Agent may decide | Addressed — `git add` is the first Test Plan step |
| `./build.sh` run instead of `./install.sh` | `manifest.txt` and `checksums.txt` stay stale and remote installs break | Agent may decide | Addressed — D4 and the Test Plan pin `./install.sh` |
| A later edit to the partial fans out to three delivered agents unnoticed | Unintended prompt change across three roles | Agent may decide | Addressed — `AGENTS.md` already documents shared-partial fan-out into `build/` |
