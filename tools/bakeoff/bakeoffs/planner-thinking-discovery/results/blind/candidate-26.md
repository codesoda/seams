---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline partial"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical source move with no behavior change per **Approval Tiers** — delivered agent prompts stay byte-identical."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "Three authoring prompts carry the same five-rule editing checklist verbatim; a fourth copy is one edit away from drifting. This seam extracts it into a shipped shared partial so the rules have one source, while every delivered byte stays where it is."
summary: "Extract the duplicated five-rule editing checklist into template/shared/artifact-editing-discipline.md and include it from the three authoring prompts, with byte-identical build output."
key_points:
  - "Partial holds exactly the ten numbered-rule lines; role headings and intro sentences stay in each source."
  - "Byte-identity of build/pi/agents/*.md is the acceptance gate, proved by pre/post sha256 plus an empty `git status --porcelain -- build/`."
  - "Regenerate with ./install.sh and commit source, build output, manifest.txt, and checksums.txt as one commit."
depends_on: []
expected_files:
  - template/shared/artifact-editing-discipline.md
  - template/pi/agents/master-planner.md
  - template/pi/agents/seam-planner.md
  - template/pi/agents/seam-reporter.md
  - manifest.txt
  - checksums.txt
  - tests/seams-install-scenarios.sh
  - tests/seams-template-guard-scenarios.sh
risk_flags: []
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0001 - Single-source the artifact-editing discipline partial

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Three authoring agents are told the same five rules for editing an existing
markdown artifact, written out three times. This seam gives those rules one
home so a future wording fix lands once instead of three times or, worse, twice.
It advances TPL-001, the first deduplication item on the template plan.
Nothing changes observably: the prompts the agents actually receive keep the
identical bytes they have today, and the install path ships one extra file.

## Discovery Summary

- The duplicated block is `template/pi/agents/master-planner.md:168-177`,
  `template/pi/agents/seam-planner.md:152-161`, and
  `template/pi/agents/seam-reporter.md:97-106`. The three ten-line regions hash
  identically; the preceding heading and intro sentence name the role
  ("master plan" / "seam plan" / "seam report") and differ.
- There is no fourth source copy. Grepping the rule-3 anchor text matches only
  those three sources, their three `build/pi/agents/` outputs, and the
  gitignored `.pi/agents/` bake. Nothing under `docs/` mirrors this text, so
  the AGENTS.md rule about standards duplicated under `docs/` does not apply.
- `render_file` in `bin/seams.sh` suppresses the marker line's own newline only
  when the marker ends the line (`did_include == 1 && -z "$rest"` → `continue`)
  and emits every included line through `printf '%s\n'`. A marker alone on its
  line therefore reproduces the partial's bytes exactly.
- `build.sh` calls `bash "$SEAMS" --no-log render "$src" --out …` with no
  `--config`, so `RENDER_CONFIG_DIR` is empty and the `config/` branch of
  `render_file` re-emits `{{@config/...}}` verbatim. That is why
  `build/pi/agents/seam-planner.md:1030-1034` still carries
  `{{@config/_tiers.md}}`, `{{@config/_verification.md}}`, and
  `{{@config/_branching.md}}`.
- `bin/gen-manifest.sh` ends with `find template build -type f … | LC_ALL=C sort`,
  so a new file under `template/shared/` enters `manifest.txt` with no edit to
  that script. In C order `artifact-editing-discipline.md` sorts before
  `boundary-drift.md`, today's `manifest.txt:64`.
- `install.sh` local mode runs `build.sh`, then `bin/gen-manifest.sh`, then
  `gen_checksums` (install.sh:88-103), which walks the manifest in order.
- `tests/seams-install-scenarios.sh:100` builds its clone with
  `git ls-files -z | xargs -0 tar cf -`. An untracked new partial would be
  invisible to the local-clone scenario and to the mirror built at line 35.
- `tests/seams-record-scenarios.sh:1196` globs `template/shared/*.md` for
  obsolete command vocabulary; the new partial is scanned automatically and
  contains none of those strings. `tests/seams-template-guard-scenarios.sh`
  scans the `template` and `build` roots wholesale; the moved text matches none
  of its five stale-phrase patterns and moves no anchor, so both the STALE and
  DEAD-ANCHOR branches are unaffected.
- The configured `plan_doc` is not among the eight files in `docs/plans/` in
  this checkout, so this plan takes the requirement text from the TPL-001
  checklist item verbatim rather than from a plan section.

## Seam Boundary

- **Smallest slice now**: create the partial, replace the three duplicated
  blocks with include markers, regenerate `build/`, `manifest.txt`, and
  `checksums.txt`, and add the two guard scenarios. One commit.
- **Checklist coverage**: TPL-001 in full.
- **Explicit non-scope**: every other duplicated block in `template/pi/agents/`;
  any wording change to the five rules; the `.pi/agents/` bake; `CHANGELOG.md`
  (the AGENTS.md prompt-change workflow lists template, `./install.sh`, and the
  commit — the changelog gate is the release workflow, and no user-facing
  behavior changes here).
- **Why this is not smaller**: source, generated output, manifest, and
  checksums are one consistency unit. Splitting them leaves a commit where
  `build/` or `checksums.txt` disagrees with `template/`, which is exactly the
  breakage AGENTS.md warns remote installs against.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 2 names "mechanical code moves with
  no behavior change". The delivered surface is `build/pi/agents/*.md`, and its
  bytes are unchanged by construction.
- **Gate impact**: plan reviewer approval, then implementation; report reviewer
  approval, then commit. No human `/discuss` gate.
- **Risk alignment**: the only real failure mode is byte drift, and the risk
  matrix pins a mechanical proof for it.

## Design Decisions

**Include boundary: rules only, headings stay behind.**
Options: (a) partial holds the ten numbered-rule lines only; (b) partial holds
heading + intro + rules with role-neutral wording; (c) three partials, one per
role. (a) chosen. (b) changes delivered bytes, which the acceptance criteria
forbid, and `render_file` has no variable substitution — its only transform is
file inclusion, so a parameterized heading is not expressible. (c) preserves
bytes but keeps three copies of the thing being deduplicated, so it buys
nothing.

**Extraction by byte copy, not retyping.**
Options: (a) generate the partial by copying the exact source region; (b)
retype the rules into the new file. (a) chosen. The block contains U+2014 in
rules 2 and 5 and U+2013 in rule 3; retyping is the realistic path to an ASCII
substitution that survives review and silently changes the shipped prompt.
Ordering invariant: create the partial from one source region first, then prove
the other two regions are byte-equal to it, and only then replace them.

**Marker form: `{{@../../shared/artifact-editing-discipline.md}}`.**
Options: (a) the relative form used by every existing include in
`template/pi/agents/*.md`; (b) the absolute form `render_file` also accepts
(`case "$raw" in /*)`). (a) chosen: relative paths resolve against the
including file's directory and survive the clone/`~/.seams` relocation that
install.sh performs; an absolute path would be baked to one machine's layout.
The marker occupies one line by itself at column 0, replacing the ten rule
lines, with the blank lines above and below left in place.

**Regeneration via `./install.sh`, not `./build.sh`.**
Options: (a) `./install.sh`; (b) `./build.sh` alone. (a) chosen per AGENTS.md:
`build.sh` re-renders `build/` but leaves `manifest.txt` and `checksums.txt`
stale, and a stale checksum breaks the remote install that acceptance criterion
4 covers.

## Proposed Code Changes

**`template/shared/artifact-editing-discipline.md`** (new). Exactly the ten
lines currently at `template/pi/agents/master-planner.md:168-177` — numbered
rules 1 through 5, each a two-line item — with one trailing newline, no heading,
no intro sentence, no leading or trailing blank line, no BOM. Advances TPL-001.

**`template/pi/agents/master-planner.md`**, **`seam-planner.md`**,
**`seam-reporter.md`**. In each, lines 168-177 / 152-161 / 97-106 are replaced
by the single marker line. The `## Editing <artifact> markdown` heading, the
`Before editing an existing <artifact> document:` sentence, and both surrounding
blank lines are untouched. Each file shrinks by nine lines. Advances TPL-001.

**`build/pi/agents/master-planner.md`**, **`seam-planner.md`**,
**`seam-reporter.md`**. Regenerated, expected byte-identical. Never hand-edited.

**`manifest.txt`**, **`checksums.txt`**. Generated, never hand-written. The
manifest gains one line, `template/shared/artifact-editing-discipline.md`,
before `template/shared/boundary-drift.md`; 81 lines to 82. `checksums.txt`
gains the matching row and changes three rows for the edited
`template/pi/agents/` sources. All eighteen `build/pi/agents/` rows and every
other row stay identical — that is the machine-readable form of acceptance
criterion 2.

**`tests/seams-template-guard-scenarios.sh`**. New scenario appended after the
dead-anchor scenario: render every `template/pi/agents/*.md` with
`bash bin/seams.sh --no-log render <src> --out <tmp>/<base>` (no `--config`),
then require `diff -r <tmp> build/pi/agents` to be empty. Also assert no
`{{@../` remains in any `build/pi/agents/*.md` and that
`{{@config/_tiers.md}}` still does — one scenario covering both halves of
acceptance criterion 3.

**`tests/seams-install-scenarios.sh`**. New scenario appended after the
clone-drift assertion (currently line 121-122), reusing `$HOME_DIR` (the
verified remote install from scenario 1, left intact by the rollbacks in
scenarios 2 and 3) and `$LOCAL_HOME`. For the new partial and the three built
agents: each must be a regular file, not a symlink, in both homes, and `cmp`
equal across `$ROOT`, `$HOME_DIR`, and `$LOCAL_HOME`. Then render each home's
`build/pi/agents/seam-planner.md` through that home's own `bin/seams.sh` with
`--config <home>/template/config`, assert no `{{@` survives, and `cmp` the two
homes' outputs. Do not read from `$CLONE`: scenario 4 deliberately corrupts it.

## Production Deploy Safety

No runtime deploy surface. Remote installs stay safe because `install.sh`
downloads into a staging dir, verifies every file against the new
`checksums.txt`, and swaps with rollback — so a manifest/checksums pair
committed together is consumed atomically.

## Test Plan

New tests, by name and expected outcome:

- `tests/seams-template-guard-scenarios.sh`, build-render parity scenario — a
  fresh render of `template/pi/agents/` equals committed `build/pi/agents/`
  byte-for-byte; `{{@config/...}}` markers survive in the build output and no
  shared marker does. Passes before and after this seam; fails for anyone who
  edits a source without regenerating.
- `tests/seams-install-scenarios.sh`, shipped-partial snapshot scenario — the
  new partial and the three built agents install as independent regular files
  in both the remote and local-clone homes, are identical across both homes and
  the repo, and render project config to identical bytes.

Verification, in order:

```
shasum -a 256 build/pi/agents/*.md > /tmp/tpl001-pre.sha    # before any edit
./install.sh
shasum -a 256 -c /tmp/tpl001-pre.sha
git status --porcelain -- build/                            # must print nothing
bash tests/seams-template-guard-scenarios.sh
bash tests/seams-install-scenarios.sh
bash tests/run-all-scenarios.sh
```

Slow path: none exists in this repo beyond `run-all-scenarios.sh`, which is
already in the list. No expected fixture under `tests/expected/` changes.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Partial retyped instead of byte-copied (ASCII `-` for U+2014/U+2013) | Shipped prompt text silently changes | Agent may decide | Addressed — extract-then-`cmp` ordering; `shasum -c` on pre-change build hashes |
| Marker indented, or followed by other text on its line | `render_file` emits a prefix before the partial and a stray newline; build bytes drift | Agent may decide | Addressed — marker alone at column 0; same byte proof |
| New partial left untracked at commit time | Local-clone install scenario and the mirror miss it; remote installs ship a broken include | Agent must check instructions | Addressed — `git add` the partial in the same commit; install suite fails loudly if not |
| Only `./build.sh` run | `manifest.txt`/`checksums.txt` stale; remote install cannot fetch or verify the partial | Agent must check instructions | Addressed — `./install.sh` is the pinned regeneration path |
