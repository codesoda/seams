---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical no-behavior-change extraction whose delivered agent prompts stay byte-identical, per **Approval Tiers**."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "The five-rule artifact-editing checklist is copy-pasted verbatim into three source agent prompts, so any wording fix must be made three times or silently drift. This seam extracts it to one shipped shared partial while holding every delivered agent byte-identical."
summary: "Extract the duplicated five-rule editing checklist from three agent sources into template/shared/artifact-editing-discipline.md with zero change to generated output."
key_points:
  - "The partial carries the ten rule lines only; each role's heading and introductory sentence stay in its source prompt."
  - "Byte-identity is the invariant: after ./install.sh, `git diff --quiet -- build/` must succeed."
  - "Install scenarios gain assertions that both install modes ship the partial and the three built agents as independent, matching copies."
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

# Seam Plan: 0001 - Single-source the artifact-editing discipline

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Three of the authoring agents carry the same five-rule checklist for editing an
existing document, pasted out three times. A wording fix today means three
edits, and a missed one is invisible drift.

This seam moves those five rules into a single shared file that the three
prompts pull in. It advances TPL-001, the first deduplication item on the
template plan.

Nothing an agent sees changes. The prompts that ship are byte-for-byte what
they are today; only the source layout changes.

## Discovery Summary

- The duplicated block is exactly ten lines, byte-identical in all three
  sources: `template/pi/agents/master-planner.md` lines 168-177,
  `template/pi/agents/seam-planner.md` lines 152-161, and
  `template/pi/agents/seam-reporter.md` lines 97-106. `cmp` reports no
  difference between the three extracted ranges.
- The heading and introductory sentence above each block differ per role:
  `## Editing master plan markdown` / `Before editing an existing master plan
  document:`, and the seam-plan and seam-report variants of the same two lines.
- In all three sources the block sits between a blank line and a blank line,
  followed by `## What You Do Not Do`.
- `grep -rln "Write a short checklist of the exact sections"` over `template/`,
  `build/`, `docs/`, `router/`, and `lib/` returns exactly six files: the three
  sources and their three generated twins. There is no fourth copy and no
  `docs/` mirror of this material.
- `render_file` in `bin/seams.sh` (definition at line 90) does no substitution.
  It emits the included file's bytes and recurses only on further `{{@...}}`
  markers. There is no parameter mechanism for a per-role heading.
- When a line is exactly one include marker, `render_file` sets `did_include=1`
  with an empty remainder and `continue`s, so the marker line contributes no
  newline of its own. Byte-identity therefore depends entirely on the partial's
  own bytes.
- `build.sh` calls `seams render` with no `--config`, so `RENDER_CONFIG_DIR` is
  empty and every `{{@config/...}}` marker is re-emitted verbatim into
  `build/pi/agents/`. Confirmed present in the current output, e.g.
  `{{@config/_tiers.md}}` in `build/pi/agents/seam-reporter.md`.
- `bin/gen-manifest.sh` emits `find template build -type f ... | LC_ALL=C sort`
  as one sorted run, and `install.sh:gen_checksums` walks the manifest in
  order. `artifact-editing-discipline.md` sorts before `boundary-drift.md`, so
  both files gain exactly one row at line 64 and grow from 81 to 82 lines.
- `tests/seams-install-scenarios.sh` builds its local-clone fixture with
  `git ls-files -z | xargs -0 tar cf -`. An untracked new partial is invisible
  to that clone.
- `install.sh` invokes the dist build as `if bash "$REPO/build.sh"; then log ...`,
  so a build failure is logged and the install continues with whatever
  `build/pi/agents/` contains. Build breakage does not fail the install.
- The `template/shared/*.md` sweep in `tests/seams-record-scenarios.sh` (line
  1196) picks the new file up automatically; it greps for `seams transition`
  and `seams gate `, neither of which the rules contain.
- Nothing under `tests/expected/` references `template/shared` or
  `build/pi/agents`; the directory holds seams.toml fixtures and
  `read-surfaces-*.txt` CLI output only.
- `template/config/_verification.md` in this checkout is the generic
  cadence/bugatti project config. It does not describe this repository's own
  checks. Verification below uses the repository's own scenario suites.
- `docs/plans/2026-08-01-template-deduplication.md` is not present in this
  checkout. The front-matter value is the recorded pointer for the issue; do
  not create the file as part of this seam.

## Seam Boundary

- **Smallest slice now**: create
  `template/shared/artifact-editing-discipline.md` holding the ten rule lines;
  replace the ten-line block in each of the three sources with one include
  marker; regenerate `build/`, `manifest.txt`, and `checksums.txt`; add
  install-scenario assertions for the new partial. One commit.
- **Checklist coverage**: TPL-001.
- **Explicit non-scope**: no other duplicated material in `template/shared/` or
  `template/pi/agents/` is extracted; no wording is edited; no renderer,
  installer, manifest-generator, or CLI behavior changes; no `docs/` file,
  `template/README.md`, or `CHANGELOG.md` edit.
- **Why this is not smaller**: source, generated output, manifest, and
  checksums are one consistency unit. A commit that changes a source without
  the regenerated `build/` ships stale agents; one that changes `manifest.txt`
  without `checksums.txt` makes remote installs fail verification.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 2, "Mechanical code moves with no
  behavior change". The delivered artifact is `build/pi/agents/*.md`, and its
  required end state is byte-identical to the pre-change files.
- **Gate impact**: plan reviewer approval, then implementation starts
  automatically. Reviewer approves the report, commit proceeds, human reviews
  asynchronously. No `/discuss` human gate.
- **Risk alignment**: every row in the risk matrix below is a build-hygiene
  failure caught by a deterministic check in the Test Plan, not a judgment
  call. Tier 3 would apply if any delivered byte changed; the plan forbids it.

## Design Decisions

**Include boundary: rules only, heading and intro stay in the source.**

- Options considered: (a) move the whole section, heading and intro included,
  into the partial; (b) keep the heading in the partial and vary it per role;
  (c) partial carries only the ten numbered-rule lines.
- Approach chosen: (c).
- Rationale: (a) is impossible without changing output, because all three
  headings and all three intro sentences differ verbatim, and criterion 1
  requires preserving them. (b) is impossible because `render_file`
  (`bin/seams.sh:90`) has no substitution or parameter facility — it emits
  included bytes and recurses on markers only.

**The partial carries no `# Heading` line, unlike every other file in
`template/shared/`.**

- Options considered: open the partial with `# Artifact Editing Discipline`
  for consistency with its sixteen siblings; emit rule lines only.
- Approach chosen: rule lines only.
- Rationale: every byte in the partial lands in three delivered agents. A
  heading line would insert a second `##`-level topic under each role's
  existing heading and break byte-identity. Reviewers should read the missing
  heading as deliberate, not as an omission.

**Regeneration by `./install.sh`, with `git add` before it.**

- Options considered: run `./build.sh` and hand-append the manifest and
  checksum rows; run `./install.sh`.
- Approach chosen: `./install.sh`, per `AGENTS.md` ("Running `./build.sh`
  alone re-renders `build/` but leaves `manifest.txt`/`checksums.txt` stale").
  Track the new partial with `git add` before running it and before running any
  suite.
- Rationale: `install.sh` local mode runs `build.sh`, then regenerates
  `manifest.txt` from `bin/gen-manifest.sh` and `checksums.txt` from
  `gen_checksums`, keeping all three in sync in one pass. Hand-editing two
  generated files invites the row-order and count mistakes that criterion 4
  scores. The `git add` ordering is required because the install suite's
  local-clone fixture is materialized from `git ls-files`; an untracked partial
  makes `build.sh` die inside that clone, and `install.sh` swallows that
  failure behind its `if` guard, yielding a silently truncated agent set.

**Install proof goes into `tests/seams-install-scenarios.sh`; no new
build-freshness suite.**

- Options considered: add a permanent suite asserting `build/` is current with
  respect to `template/`; extend the existing install scenarios only.
- Approach chosen: extend the install scenarios only.
- Rationale: criterion 5 is about install-mode snapshot semantics, which is
  exactly what that suite already asserts for `bin/seams.sh`, `VERSION`, and
  the router sources — the assertions belong beside them. A build-freshness
  guard is a different concern with its own design question (it must render
  into a temp dir to avoid mutating the tree) and would fail for reasons
  unrelated to this seam; adding it here violates criterion 6's no-unrelated-
  change rule. Byte-identity for this change is proved once, by `git`, in the
  Test Plan.

## Proposed Code Changes

**`template/shared/artifact-editing-discipline.md`** (new)

- Content: the ten lines currently at `template/pi/agents/master-planner.md`
  168-177, copied byte-for-byte. First line `1. Write a short checklist of the
  exact sections you will change and the`; last line `   and replace that full
  section wholesale instead of patching within it.`
- Invariants: exactly ten lines; no heading; no leading or trailing blank line;
  one trailing newline (`0a` as the final byte, matching every sibling in
  `template/shared/`); LF endings; the existing en-dash, em-dash, and backtick
  characters preserved; no `{{@` marker anywhere in the file.
- Copy the lines out of a source file; do not retype them.

**`template/pi/agents/master-planner.md`**

- Replace lines 168-177 with the single line
  `{{@../../shared/artifact-editing-discipline.md}}`.
- Lines 164-167 (`## Editing master plan markdown`, blank, `Before editing an
  existing master plan document:`, blank) and the blank line plus
  `## What You Do Not Do` that follow are unchanged.
- Path form matches the file's existing markers, e.g.
  `{{@../../shared/writing-style.md}}` at line 199.

**`template/pi/agents/seam-planner.md`**

- Same substitution at lines 152-161. Heading `## Editing seam plan markdown`
  and intro `Before editing an existing seam plan document:` unchanged.

**`template/pi/agents/seam-reporter.md`**

- Same substitution at lines 97-106. Heading `## Editing seam report markdown`
  and intro `Before editing an existing seam report document:` unchanged.

**`build/pi/agents/*.md`** (regenerated, must not change)

- All 18 files are re-rendered by `build.sh`. The required outcome is that none
  of them differ from the committed versions. This is the seam's primary
  invariant, not an incidental effect.

**`manifest.txt`** and **`checksums.txt`** (regenerated)

- `manifest.txt`: exactly one added line,
  `template/shared/artifact-editing-discipline.md`, at line 64, immediately
  before `template/shared/boundary-drift.md`. 81 lines to 82.
- `checksums.txt`: one added row at line 64 for the new partial, and exactly
  three modified rows — `template/pi/agents/master-planner.md`,
  `template/pi/agents/seam-planner.md`, `template/pi/agents/seam-reporter.md`.
  Every `build/pi/agents/*.md` row is unchanged. 81 rows to 82.
- Neither file is hand-edited.

**`tests/seams-install-scenarios.sh`**

- Add one helper, `assert_shared_editing_partial <install-home> <label>`,
  defined beside the existing `assert_file` / `assert_contains` helpers. For
  the given install home it asserts:
  - `template/shared/artifact-editing-discipline.md` exists, is not a symlink,
    and is byte-identical to `$ROOT`'s copy;
  - each of `build/pi/agents/{master-planner,seam-planner,seam-reporter}.md` is
    not a symlink and is byte-identical to `$ROOT`'s copy;
  - each of those three built agents contains the literal marker
    `{{@config/_tiers.md}}` and contains the rule text `1. Write a short
    checklist of the exact sections you will change and the`;
  - none of the three contains the literal
    `{{@../../shared/artifact-editing-discipline.md}}`.
- Call it once for the remote install home, placed immediately after the
  scenario-1 assertions and before the scenario-2 mirror tampering, and once
  for the local-clone home inside scenario 4, after the existing
  copy-not-symlink loop and before the clone-drift check.
- Add a cross-mode equality check at the end of scenario 4: the remote home's
  and the local home's copies of the new partial and of the three built agents
  are byte-identical to each other. `$HOME_DIR` at that point still holds the
  scenario-1 payload, because scenarios 2 and 3 roll back.
- Add a project-config render check, once, in scenario 4: rendering
  `build/pi/agents/seam-reporter.md` from each install home through that home's
  own `bin/seams.sh` with `--no-log render ... --config "$ROOT/template/config"`
  produces identical bytes for both homes. `--no-log` is accepted before the
  subcommand and suppresses invocation logging.
- No assertion string may be added to the `run_guard` stale-phrase families in
  `tests/seams-template-guard-scenarios.sh`; the rule text matches none of the
  five patterns.
- No file under `tests/expected/` or `tests/fixtures/` changes.

## Production Deploy Safety

Per **Branching Strategy**: fresh branch cut from `origin/main`, PR targets
`main`, merge commit (not squash). No runtime deploy surface.

The distribution safety property is atomicity of the commit. `install.sh`
remote mode verifies every downloaded file against the same snapshot's
`checksums.txt` and dies on mismatch. A commit carrying a source change without
its regenerated `manifest.txt` and `checksums.txt` breaks remote installs at
that ref. Source, `build/`, `manifest.txt`, and `checksums.txt` land together
or not at all.

## Test Plan

Start from a clean tree; `git status --porcelain` must be empty before the
first edit.

1. `git add template/shared/artifact-editing-discipline.md` — required before
   step 2, per Design Decisions.
2. `SEAMS_SKIP_ROUTER_BUILD=1 ./install.sh` — repo-standard regeneration. The
   flag skips the cargo router build, which this seam does not touch.
3. `git diff --quiet -- build/ && echo BUILD-IDENTICAL` — must print
   `BUILD-IDENTICAL`. This is criterion 2 in one command: it proves every
   regenerated agent, including the three touched and the fifteen untouched,
   matches its committed pre-change bytes.
4. `git status --porcelain` — must list exactly seven paths: the new partial,
   the three `template/pi/agents` sources, `manifest.txt`, `checksums.txt`, and
   `tests/seams-install-scenarios.sh`.
5. `git diff -- manifest.txt` — exactly one added line, no removals.
   `git diff -- checksums.txt` — exactly one added row and three changed rows,
   all three under `template/pi/agents/`; no `build/pi/agents/` row appears.
6. `bash tests/seams-install-scenarios.sh` — expected `seams-install-scenarios: OK`.
   Covers criteria 3 and 5 through the new assertions, and criterion 4's ship
   requirement by walking the regenerated manifest in both modes.
7. `bash tests/seams-template-guard-scenarios.sh` — expected `PASS repo scan`
   plus the two rejection passes. The new file joins the `template build` scan
   roots.
8. `bash tests/run-all-scenarios.sh` — every suite exit code 0. Requires `yq`
   on PATH. Confirms no unrelated suite, including the `template/shared/*.md`
   sweep in `tests/seams-record-scenarios.sh`, regressed.

Slow-path verification is not recommended: there is no runtime behavior to
exercise, and step 8 is already the full suite.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Partial written with a trailing blank line, missing final newline, or re-wrapped text | The three delivered agents gain or lose bytes; criterion 2 fails | Agent may decide | Addressed — step 3 fails loudly; copy lines, never retype |
| Marker path typo, e.g. wrong `../../` depth | `render_file` calls `render_die`, `build.sh` aborts, and `install.sh` logs but continues with a truncated `build/pi/agents/` | Agent may decide | Addressed — step 3 detects deleted or stale built agents; step 6's per-agent diffs detect them again |
| New partial left untracked when the install suite runs | Scenario 4's `git ls-files` clone omits it, reproducing the truncated-build failure inside a test that might still pass | Agent may decide | Addressed — `git add` is step 1, ahead of both regeneration and tests |
| `build/` regenerated with a config dir, expanding `{{@config/...}}` early | Per-project rendering is destroyed for every downstream project; criterion 3 fails | Agent may decide | Addressed — `build.sh` passes no `--config`; step 6 asserts the literal `{{@config/_tiers.md}}` survives in all three built agents |
| `manifest.txt` regenerated without `checksums.txt`, or rows hand-edited | Remote install dies with "no checksum entry" or "checksum mismatch" at that ref | Agent may decide | Addressed — `install.sh` regenerates both in one pass; step 5 pins the exact expected row deltas |
