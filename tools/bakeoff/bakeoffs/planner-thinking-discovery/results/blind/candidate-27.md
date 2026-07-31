---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline into a shared partial"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical source move with no behavior change per **Approval Tiers** — delivered agent prompts stay byte-identical."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "Three authoring-agent prompts carry the same ten-line editing checklist as three independent copies, so a wording fix has to be applied three times and can drift silently. This seam extracts that block into one shipped shared partial and replaces each copy with an include, under a hard constraint that every delivered agent prompt keeps the same bytes."
summary: "Replace the duplicated five-rule editing checklist in three agent prompts with an include of a new shared partial, keeping generated agents byte-identical."
key_points:
  - "New file template/shared/artifact-editing-discipline.md holds exactly the ten duplicated lines; role headings and intro sentences stay in the prompts."
  - "Byte-identity proof is `git status --porcelain -- build/` printing nothing after ./install.sh regenerates build/, manifest.txt, and checksums.txt."
  - "tests/seams-install-scenarios.sh gains one scenario proving both install modes ship the partial as an independent copy and bake identical project-rendered agents."
depends_on: []
expected_files:
  - template/shared/artifact-editing-discipline.md
  - template/pi/agents/master-planner.md
  - template/pi/agents/seam-planner.md
  - template/pi/agents/seam-reporter.md
  - tests/seams-install-scenarios.sh
  - manifest.txt
  - checksums.txt
risk_flags: ["generated-output-must-stay-byte-identical"]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0001 - Single-source the artifact-editing discipline into a shared partial

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Three of the SEAMS authoring agents currently repeat the same instructions for
how to edit an existing artifact document. This seam moves that shared text
into one file that all three pull from, so future wording changes happen once
instead of three times and cannot drift apart. It advances TPL-001, the first
deduplication item in the template plan. Nothing an operator or agent sees
changes: the prompts that ship to users are required to come out of the build
with exactly the same bytes as today, and the seam is not done unless that is
proven.

## Discovery Summary

The duplicated block is exactly ten lines — five numbered rules of two lines
each — and it is byte-identical in all three sources. `template/pi/agents/master-planner.md`
lines 168-177, `template/pi/agents/seam-planner.md` lines 152-161, and
`template/pi/agents/seam-reporter.md` lines 97-106 hash the same. No fourth
copy exists: `grep -rln "Write a short checklist of the exact sections"` over
`template/`, `build/`, and `docs/` returns those three sources plus their three
`build/` twins and nothing else. There is no human-facing `docs/` mirror of
this text, so the AGENTS.md "update both" rule for duplicated standards does
not apply here.

What differs per role, and therefore must stay in the source prompts: the
heading (`## Editing master plan markdown` / `## Editing seam plan markdown` /
`## Editing seam report markdown`) and the introductory sentence (`Before
editing an existing master plan document:` / `... seam plan document:` /
`... seam report document:`). The include boundary is therefore the numbered
list alone.

The renderer makes an own-line marker a clean substitution. In `render_file`
(`bin/seams.sh`), after a line's markers are expanded, `if [[ "$did_include" == 1 && -z "$rest" ]]; then continue; fi`
suppresses the marker line's own newline, and each included line is emitted by
`printf '%s\n'`. A marker alone on its line is therefore replaced by the
partial's content with no added or lost blank line — provided the partial ends
with exactly one trailing newline and no trailing blank line. Every existing
partial follows that convention (`template/shared/how-you-run.md`,
`writing-style.md`, and `quality-standards.md` all end `.` + `\n`).

Two rendering stages, and only the first one touches this seam. `build.sh`
calls `seams render` with no `--config`, so `{{@../../shared/...}}` markers
inline while `{{@config/...}}` markers pass through verbatim (`RENDER_CONFIG_DIR`
empty ⇒ `printf '%s' "${before}{{@${raw}}}"`). Each of the three built agents
currently retains exactly three config markers — `_tiers.md`, `_verification.md`,
`_branching.md` — and zero `{{@../` markers. `bake_agents` is the second stage
and consumes `build/`, so it never sees the new partial.

Manifest and checksums are generated, not hand-maintained. `bin/gen-manifest.sh`
emits `find template build -type f ... | LC_ALL=C sort`, so the new partial is
picked up automatically and sorts first among `template/shared/` entries
(`artifact-...` < `boundary-drift.md`). `install.sh` local mode runs `build.sh`,
regenerates `manifest.txt`, then regenerates `checksums.txt` via `gen_checksums`
over the manifest. Current counts are 81 manifest lines and 81 checksum rows.

`seams setup` links only `template/config/*` into `.seams/config`
(`setup_config` → `link_config_file`); shared partials are baked into agents,
not linked, and `tests/seams-skill-scenarios.sh` asserts that
(`unexpected .seams/prompts (shared is baked, not linked)`). So no setup or
installer code changes.

Two existing test surfaces already sweep the new file for free and need no
edits: `tests/seams-template-guard-scenarios.sh` greps `template` and `build`
for five stale process phrases, and `scenario_prompts_have_no_obsolete_commands`
in `tests/seams-record-scenarios.sh` iterates `"$ROOT"/template/shared/*.md`.
The five rules contain none of the guarded phrases.

Surprise worth flagging: `docs/plans/2026-08-01-template-deduplication.md` does
not exist in this checkout (`docs/plans/` holds eight files, latest
`2026-07-21-hybrid-seams-commit-slots.md`). The path is carried in front matter
as the carve supplied it. The implementer does not create it and records no
plan-document change.

## Seam Boundary

- **Smallest slice now**: create `template/shared/artifact-editing-discipline.md`
  with the ten duplicated lines, replace those ten lines in the three source
  prompts with one include marker each, add the install-parity scenario, and
  commit the regenerated `build/`, `manifest.txt`, and `checksums.txt` in the
  same commit.
- **Checklist coverage**: TPL-001.
- **Explicit non-scope**: any other duplicated block between agent prompts; any
  wording change to the five rules; the role headings and intro sentences; the
  renderer, installer, `gen-manifest.sh`, `build.sh`, and `bake_agents`; the
  `docs/` prose; `CHANGELOG.md` and `VERSION` (this is not a release cut, and
  AGENTS.md ties the changelog move to the release commit).
- **Why this is not smaller**: source, generated output, manifest, and
  checksums are one consistency unit. Committing the source edit without the
  regenerated `build/` ships a repo whose `build/` no longer corresponds to its
  sources; committing without `manifest.txt` makes remote installs miss the new
  partial; committing without `checksums.txt` makes remote installs fail
  verification on the three changed prompts. Splitting the three prompts across
  seams would mean three regeneration cycles for one mechanical move.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers**, Tier 2 — "Mechanical code moves with
  no behavior change". The strongest available evidence for "no behavior
  change" is that the delivered artifacts (`build/pi/agents/*.md`) are required
  to be byte-identical, which the verification below proves mechanically rather
  than by inspection.
- **Gate impact**: plan reviewer approval unlocks implementation; report
  reviewer approval unlocks the commit. No human `/discuss` gate, matching
  `requires_human_approval: false`.
- **Risk alignment**: the only material risk is byte drift in generated output,
  and it is detected by a command that cannot pass while drift exists, so it
  does not lift the tier. No runtime code, CLI surface, or lifecycle behavior is
  touched.

## Design Decisions

**1. Where the include boundary falls.**

- Options considered: (a) the numbered list only; (b) the intro sentence plus
  the list, with the differing noun parameterized; (c) heading, intro sentence,
  and list, accepting a common heading.
- Approach chosen: (a).
- Rationale: (b) and (c) both change delivered bytes, which the acceptance
  constraint forbids. The renderer has no parameter or variable mechanism —
  `render_file` supports only whole-file inlining of a path — so (b) is not
  expressible without inventing renderer features. (a) is the largest boundary
  that is provably byte-neutral.

**2. Trailing-newline shape of the partial.**

- Options considered: (a) the ten lines ending with one `\n` and no trailing
  blank line; (b) the ten lines plus a trailing blank line, matching the blank
  line that follows the block in each prompt.
- Approach chosen: (a); the blank line before `## What You Do Not Do` stays in
  each source prompt.
- Rationale: `render_file` emits every included line with `printf '%s\n'` and
  drops the marker line's own newline, so (b) would insert a second blank line
  into all three built agents and break byte-identity. (a) also matches every
  existing partial's file ending.

**3. Whether the partial gets its own H1 and a Reference Material slot.**

- Options considered: (a) headingless partial inlined mid-body, like
  `how-you-run.md` under each agent's `## How You Run`; (b) an H1-bearing
  standard appended under `# Reference Material` and referenced by bold name,
  like `seam-plan-format.md`.
- Approach chosen: (a).
- Rationale: (b) relocates the rules to the end of the prompt and adds a
  heading, changing delivered bytes and the position at which the agent reads
  the rules. (a) is the established pattern for headingless mid-body shared
  text and is byte-neutral by construction.

**4. Regeneration path.**

- Options considered: (a) `./install.sh` from the repo root; (b) `./build.sh`
  followed by `bin/gen-manifest.sh > manifest.txt` and a hand-rolled checksum
  loop.
- Approach chosen: (a), with `SEAMS_SKIP_ROUTER_BUILD=1` permitted.
- Rationale: AGENTS.md names `./install.sh` as the workflow step and warns that
  `./build.sh` alone "leaves `manifest.txt`/`checksums.txt` stale". `gen_checksums`
  is defined inside `install.sh` and is not separately invocable, so (b) means
  reimplementing the checksum format and risking a mismatch with what the
  installer expects. `SEAMS_SKIP_ROUTER_BUILD=1` only skips the cargo build of
  `router`; the router binary is not in the manifest and its absence cannot
  affect the four regenerated artifacts.

**5. Where the install-parity coverage lives.**

- Options considered: (a) extend `tests/seams-install-scenarios.sh`; (b) a new
  scenario suite file; (c) extend `tests/seams-entry-scenarios.sh`, which
  already exercises `seams build`.
- Approach chosen: (a).
- Rationale: the acceptance criterion is about remote and local-clone installs,
  and that suite is the only place where both a verified remote snapshot
  (`$HOME_DIR`) and a local-clone snapshot (`$LOCAL_HOME`) already exist side by
  side. (b) would duplicate the mirror, checksum, and pi-stub fixture wholesale.
  (c) has no remote install and no second snapshot to compare against.

## Proposed Code Changes

### `template/shared/artifact-editing-discipline.md` (new, TPL-001)

Contains exactly the ten lines currently at
`template/pi/agents/master-planner.md` lines 168-177. Nothing else: no heading,
no intro sentence, no leading or trailing blank line. UTF-8, LF, mode 0644, one
terminating newline.

The content must be **copied byte-for-byte, never retyped**. Rules 2 and 5
contain U+2014 EM DASH and rule 3 contains U+2013 EN DASH; retyping risks
substituting ASCII hyphens, which would silently change the delivered prompts.
Extract with `sed -n '168,177p' template/pi/agents/master-planner.md > template/shared/artifact-editing-discipline.md`
and confirm the result is 673 bytes with SHA-256
`fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f`, which is
what the equivalent extraction from each of the other two sources hashes to
today.

Boundary anchors, if line numbers have shifted: first line starts
`1. Write a short checklist of the exact sections you will change and the`;
last line is `   and replace that full section wholesale instead of patching within it.`.

### `template/pi/agents/master-planner.md`, `seam-planner.md`, `seam-reporter.md` (TPL-001)

In each file, replace the ten-line numbered list with one marker line. Nothing
above or below the replaced range changes.

```
## Editing {role} markdown                          <- unchanged, role-specific
                                                    <- unchanged blank line
Before editing an existing {role} document:         <- unchanged, role-specific
                                                    <- unchanged blank line
{{@../../shared/artifact-editing-discipline.md}}    <- replaces the 10 rule lines
                                                    <- unchanged blank line
## What You Do Not Do                               <- unchanged
```

Ranges replaced: master-planner 168-177, seam-planner 152-161, seam-reporter
97-106. The path is written relative to the including file's directory, which
is how `render_file` resolves a non-`config/` marker (`include="$dir/$raw"`),
and matches the sibling markers already in these files
(`{{@../../shared/writing-style.md}}`). The marker must be the only content on
its line, which is what triggers the newline-suppression branch that makes the
substitution byte-neutral.

Invariant to hold in each of the three files after the edit: exactly one
`{{@../../shared/artifact-editing-discipline.md}}` occurrence, and the count of
other `{{@` markers unchanged.

### `tests/seams-install-scenarios.sh` (TPL-001)

Add one scenario after the existing local-clone scenario 4 and before the
closing `echo "seams-install-scenarios: OK"`. It reuses `$HOME_DIR` (the
verified remote install from scenario 1, which scenarios 2 and 3 assert is
unmodified), `$LOCAL_HOME`, `$CLONE`, and the existing `fail` / `assert_file` /
`sha256_of` helpers. Assertion targets, in order:

1. `template/shared/artifact-editing-discipline.md` exists in both
   `$HOME_DIR` and `$LOCAL_HOME`, and is a regular file, not a symlink.
2. Both copies are byte-identical to each other and to
   `$ROOT/template/shared/artifact-editing-discipline.md`.
3. `diff -r "$HOME_DIR/build/pi/agents" "$LOCAL_HOME/build/pi/agents"` reports
   no difference. The remote snapshot carries the committed `build/`; the local
   snapshot carries what `build.sh` produced inside `$CLONE` during install.
   Equality of the two is the cross-mode proof that the committed generated
   output matches a fresh render.
4. In each install's `build/pi/agents/{master-planner,seam-planner,seam-reporter}.md`:
   zero occurrences of `{{@../`, exactly three occurrences of `{{@config/`, and
   a literal match on the rule-1 anchor line.
5. Snapshot independence: appending to
   `$CLONE/template/shared/artifact-editing-discipline.md` leaves the
   `$LOCAL_HOME` copy's SHA-256 unchanged — the same shape as the existing
   `editing the clone must not affect the installed snapshot` assertion.
6. Project-config render parity: two temporary `git init -q` repos, each with
   `.seams/config` populated by `cp "$ROOT"/template/config/* .seams/config/`,
   baked with `SEAMS_HOME=$HOME_DIR bash "$HOME_DIR/bin/seams.sh" --no-log build`
   and `SEAMS_HOME=$LOCAL_HOME bash "$LOCAL_HOME/bin/seams.sh" --no-log build`
   respectively. Then `diff -r` of the two `.pi/agents` directories reports no
   difference, the baked `seam-planner.md` contains no `{{@`, and it contains
   both the rule-1 anchor line and `^# Approval Tiers`.

The temporary repos are `git init -q` because `cmd_build` calls
`git_local_ignore_global`, which writes to the repo's `info/exclude`; running
outside a repo is the untested path and is avoided for hermeticity, matching
`make_repo` in `tests/seams-entry-scenarios.sh`.

Scenario 4 builds `$CLONE` with `git ls-files`, so the new partial must be
`git add`ed before this suite is run; an untracked partial makes the local
install fail on `manifest names a missing file`.

### `manifest.txt`, `checksums.txt` (generated, TPL-001)

Not hand-edited. `./install.sh` regenerates both. Expected deltas:
`manifest.txt` gains exactly one line, `template/shared/artifact-editing-discipline.md`,
positioned immediately before `template/shared/boundary-drift.md` (81 → 82
lines). `checksums.txt` gains the matching row and changes exactly the three
`template/pi/agents/` rows for the edited prompts (81 → 82 rows). Every
`build/pi/agents/` row is unchanged; that is criterion 4's byte-identity
signal at the checksum level.

## Production Deploy Safety

Per **Branching Strategy**, a fresh branch cut from `origin/main` with a PR
targeting `main`; no stacking, since `depends_on` is empty. Merge commit, not
squash, per the repo's stated merge strategy. Nothing is deployed: the shipped
artifact changes only in `template/` sources, and consumers who reinstall
receive byte-identical agent prompts. Existing installs are unaffected until
their next install, and a reinstall is safe in either direction because
`install.sh` stages and swaps with rollback.

## Test Plan

New test, in `tests/seams-install-scenarios.sh`: **shared partial and built
agents are independent, matching snapshots in both install modes** — expected
outcome pass, with the six assertion targets listed above. No existing scenario
is modified and no file under `tests/expected/` is touched.

Verification commands, in order:

```bash
./install.sh                                   # regenerate build/, manifest.txt, checksums.txt
git status --porcelain -- build/                # MUST print nothing
git diff --name-only                            # exactly the 3 prompts + manifest.txt + checksums.txt (+ tests/ once edited)
git diff -U0 -- checksums.txt | grep '  build/' # MUST print nothing (exit 1)
git add template/shared/artifact-editing-discipline.md
bash tests/seams-install-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/run-all-scenarios.sh
```

`git status --porcelain -- build/` printing nothing after regeneration is the
whole of criterion 2: `build/` is committed, so an empty status means the fresh
render reproduced the committed bytes for all eighteen agents, not just the
three in scope. `bash tests/run-all-scenarios.sh` requires `yq` on PATH (five
suites hard-fail without it) and must end with every suite at exit 0.

Slow-path verification is not recommended. The project's slow paths in
**Verification Policy** are the cargo suite and bugatti, neither of which exists
in this repository; the scenario suites are the full path here and they are all
run.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Partial written with a trailing blank line, or the marker sharing its line with other text | All three built agents gain or lose a blank line; delivered prompts are no longer byte-identical | Agent may decide | Addressed — Design Decision 2 pins the file ending; `git status --porcelain -- build/` fails loudly |
| Rules retyped instead of copied, converting U+2014/U+2013 to ASCII hyphens | Silent one-byte prompt drift that reads correctly to a human reviewer | Agent must check instructions | Addressed — extraction command and the 673-byte/SHA-256 check pinned in Proposed Code Changes |
| Source edited but `./install.sh` not run, or only `./build.sh` run | Remote installs miss the partial or fail checksum verification on the three changed prompts | Agent must check instructions | Addressed — AGENTS.md path pinned in Design Decision 4; `git diff --name-only` must list manifest and checksums |
| New partial not `git add`ed before the install suite runs | Local-clone scenario dies on `manifest names a missing file`, looking like an installer regression | Agent may decide | Addressed — staging step pinned in the verification sequence |
| Include boundary widened to absorb the intro sentence during implementation | Role-specific prose lost from one or more prompts; delivered bytes change | Agent must confirm with user | Addressed — boundary fixed at the numbered list; any widening is a plan change, not an implementation call |
| A future wording change to the rules now fans out to three built agents at once | Expected and desirable; a reviewer seeing three `build/` files change in one edit may read it as scope creep | Agent may decide | Addressed — AGENTS.md already documents this fan-out for shared partials |
