---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical no-behavior-change source move per **Approval Tiers** — the three delivered agent prompts must come out byte-identical."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "The five-rule artifact-editing checklist is copied verbatim into three agent prompts, so any correction has to be applied three times or silently drifts. This seam extracts it into one shipped shared partial and replaces the three copies with include markers, without changing a single delivered byte."
summary: "Extract the duplicated five-rule editing checklist into template/shared/artifact-editing-discipline.md and include it from the three agent sources with zero change to generated output."
key_points:
  - "Partial holds exactly the 10 duplicated rule lines; each role keeps its own heading and intro sentence."
  - "Byte-identity is proved by an empty `git diff -- build/` after the standard `./install.sh` regeneration."
  - "manifest.txt gains one line and checksums.txt gains one row plus three changed source rows; no build/ checksum row may move."
depends_on: []
expected_files:
  - template/shared/artifact-editing-discipline.md
  - template/pi/agents/master-planner.md
  - template/pi/agents/seam-planner.md
  - template/pi/agents/seam-reporter.md
  - manifest.txt
  - checksums.txt
  - tests/seams-install-scenarios.sh
risk_flags: ["generated-byte-identity", "install-manifest-checksums"]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Single-source the artifact-editing discipline

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Three SEAMS authoring agents each carry their own copy of the same five-rule
checklist for safely editing an existing markdown artifact. The rules are
identical, so a fix to one copy leaves the other two wrong.

This seam moves those rules into one shared file that all three agents pull in.
It advances TPL-001, the first of the template-deduplication items.

Nothing observable changes. The prompts the agents actually receive are
byte-for-byte what they are today; only the source layout changes.

## Discovery Summary

The duplicated block is byte-identical in all three sources: 10 lines, 599
bytes, MD5 `abbc033b8a9d33be240cbb8e218c28d0`, at
`template/pi/agents/master-planner.md:168-177`,
`template/pi/agents/seam-planner.md:152-161`, and
`template/pi/agents/seam-reporter.md:97-106`.

The role-specific material sits immediately above each block: headings
`## Editing master plan markdown`, `## Editing seam plan markdown`, and
`## Editing seam report markdown`, each followed by a blank line and its own
intro sentence (`Before editing an existing master plan document:` and its two
siblings), then a blank line. A blank line and `## What You Do Not Do` follow
each block.

`template/shared/how-you-run.md` is already a headless partial included under
the role's own heading (`template/pi/agents/master-planner.md:51-53`). The
target shape therefore has precedent in the repo.

The renderer has no variable substitution. `render_file`
(`bin/seams.sh:90-131`) expands only `{{@path}}` markers, defers
`{{@config/...}}` when `RENDER_CONFIG_DIR` is empty, and — when a marker is
alone on its line — consumes the marker line and emits nothing of its own
(`bin/seams.sh:128`). Every non-marker line is re-emitted with
`printf '%s\n'`.

`bin/gen-manifest.sh` enumerates `find template build -type f` piped through
`LC_ALL=C sort`, so a new `template/shared/*.md` file needs no script change.
`install.sh` regenerates `manifest.txt` then `checksums.txt` from that manifest
in local-clone mode.

Surprise worth acting on: nothing under `tests/` re-runs `build.sh` and
compares its output against the committed `build/`. There is no automated
drift guard, so byte-identity for this seam must be proved explicitly rather
than assumed from a green suite.

Second surprise: `tests/seams-install-scenarios.sh:92` builds its clone with
`git ls-files -z | xargs -0 tar cf -`. An untracked new partial is invisible to
that clone, and `build.sh` inside it would die on the missing include. The new
file must be staged before the install suite runs.

`docs/plans/2026-08-01-template-deduplication.md` is absent from this checkout,
so this plan's boundary comes from the TPL-001 checklist text and the code.
`template/config/_verification.md` is the shipped generic-project example
(cargo, bugatti) and does not describe this repository; the commands below are
this repository's real ones.

## Seam Boundary

- **Smallest slice now**: create `template/shared/artifact-editing-discipline.md`
  containing exactly the 10 duplicated rule lines; replace those 10 lines in
  each of the three sources with `{{@../../shared/artifact-editing-discipline.md}}`;
  regenerate `build/`, `manifest.txt`, `checksums.txt`; add one install-parity
  scenario. One commit.
- **Checklist coverage**: TPL-001 in full.
- **Explicit non-scope**: every other duplicated block the template-deduplication
  effort may target; the rules' wording; the renderer; `install.sh`;
  `bin/gen-manifest.sh`; `CHANGELOG.md`; any fourth agent prompt.
- **Why this is not smaller**: shipping the partial without its consumers puts a
  file in the manifest and a row in `checksums.txt` that nothing reads, and
  leaves all three duplicates in place. Converting one agent per seam repeats
  the full regenerate-and-prove cycle three times for one mechanical move and
  keeps the duplication the checklist item exists to remove.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers**, Tier 2 — "Mechanical code moves with no
  behavior change". The delivered artifact (`build/pi/agents/*.md`) is required
  to be unchanged, which is the strongest possible form of that claim.
- **Gate impact**: plan reviewer approves and implementation starts
  automatically; report reviewer approves and the commit proceeds. No human
  `/discuss` gate. `requires_human_approval: false`.
- **Risk alignment**: the only real risk is a whitespace-level regeneration
  drift, and the verification below turns that into a pass/fail command rather
  than a judgement call.

## Design Decisions

**Partial contents: rules only, no heading.**
Options: (a) the 10 rule lines alone; (b) heading plus intro sentence plus rules
with a role placeholder; (c) three role-specific partials.
Chosen: (a).
Rationale: (b) requires substitution the renderer does not have —
`render_file` (`bin/seams.sh:90-131`) resolves include paths and nothing else —
so it would mean a renderer change, which acceptance criterion 6 forbids.
(c) single-sources nothing. (a) also matches the existing precedent of
`template/shared/how-you-run.md` sitting under the role's own `## How You Run`
heading.

**Include path: relative.**
Options: `{{@../../shared/artifact-editing-discipline.md}}` or an absolute
`{{@/...}}` path.
Chosen: relative.
Rationale: `render_file` resolves a `/*` raw path verbatim
(`bin/seams.sh:119-122`), which would bind the source to one machine's
filesystem and break `tests/seams-install-scenarios.sh`'s clone-based build.
Every existing include in `template/pi/agents/*.md` is relative.

**Byte-identity proof: `git diff` against the index, not a temp snapshot.**
Options: copy `build/pi/agents/*.md` to a scratch directory and `diff -r` after;
or rely on git. Chosen: git, because `build/pi/agents/*.md` is committed and
listed in `manifest.txt`, so the index already holds the exact pre-change bytes.
A scratch copy adds a step that can be skipped or staled.

**No permanent build-drift guard in this seam.**
Options: add a test that runs `build.sh` into a temp dir and diffs against the
committed `build/`; or prove drift-freedom once here.
Chosen: prove once here, record the guard as a follow-up.
Rationale: no such guard exists today, so adding one is new suite behavior
rather than TPL-001's mechanical move, and acceptance criterion 6 bars
unrelated behavior change. The gap is real and belongs to its own seam, where
its failure mode and cost can be reviewed on their own.

**New scenario extends the install suite rather than creating a new one.**
Options: a new `tests/seams-shared-partial-scenarios.sh`, auto-discovered by the
`seams-*-scenarios.sh` glob in `tests/run-all-scenarios.sh:7`; or a scenario
appended to `tests/seams-install-scenarios.sh`. Chosen: extend the install
suite, because acceptance criterion 5 is about remote-versus-local parity and
that suite already stands up both shapes — the `file://` mirror install into
`$HOME_DIR` and the `git ls-files` clone install into `$LOCAL_HOME`. A new suite
would duplicate that fixture to assert one thing.

**No `CHANGELOG.md` entry.** Options: an `[Unreleased]` bullet, or nothing.
Chosen: nothing, because `AGENTS.md` ties changelog movement to release cuts and
the delivered prompts are unchanged, so there is no user-facing change.

## Proposed Code Changes

### `template/shared/artifact-editing-discipline.md` (new)

Exactly the 10 lines currently at `template/pi/agents/master-planner.md:168-177`,
copied byte-for-byte: from `1. Write a short checklist of the exact sections you
will change and the` through `and replace that full section wholesale instead of
patching within it.`.

Invariants this file must satisfy:
- No leading blank line, no trailing blank line, exactly one terminating
  newline. `render_file` re-emits every line with `printf '%s\n'`, so a trailing
  blank line would inject one extra blank line into three shipped agents.
- No `{{@` marker of any kind, so the include stays non-recursive.
- No heading. The heading belongs to each role's prompt.
- Byte length 599, MD5 `abbc033b8a9d33be240cbb8e218c28d0` — the block's current
  value in all three sources, and a sufficient check that the copy is exact.

### `template/pi/agents/master-planner.md`, `seam-planner.md`, `seam-reporter.md`

In each file, replace the 10-line block (`168-177`, `152-161`, `97-106`
respectively) with the single line:

```
{{@../../shared/artifact-editing-discipline.md}}
```

The `## Editing … markdown` heading, its blank line, the role's intro sentence,
the blank line before the block, and the blank line after it are all untouched.
No other line in any of the three files changes. Do not add the partial to the
`# Reference Material` include list at the foot of these files — it belongs
inline, where the rules are read.

### `manifest.txt`, `checksums.txt` (regenerated, never hand-edited)

Regenerated by `./install.sh`. Expected diff shape, which the implementer must
confirm rather than assume:
- `manifest.txt`: exactly one added line,
  `template/shared/artifact-editing-discipline.md`, positioned immediately
  before `template/shared/boundary-drift.md` by the `LC_ALL=C sort` in
  `bin/gen-manifest.sh`.
- `checksums.txt`: one added row for the new partial and three changed rows for
  the three `template/pi/agents/*.md` sources. Zero rows whose path begins with
  `build/` may change.

`bin/gen-manifest.sh` itself is not edited — its `find template build -type f`
already covers the new file. `tests/` is not in the manifest, so the new
scenario adds no checksum row.

### `build/pi/agents/*.md`

Regenerated, expected byte-unchanged for all 18 files; never hand-edited
(`AGENTS.md`).

### `tests/seams-install-scenarios.sh`

Append one scenario after the local-clone scenario, before the closing
`echo "seams-install-scenarios: OK"`. It reuses `$HOME_DIR` (remote install,
scenario 1) and `$LOCAL_HOME` (local-clone install, scenario 4) and asserts:
- `template/shared/artifact-editing-discipline.md` exists in both installs, is a
  regular file and not a symlink in either, and the two copies are identical.
- For `master-planner.md`, `seam-planner.md`, and `seam-reporter.md` under
  `build/pi/agents/`: the two installs' copies are identical; each contains the
  rules inline; each contains zero `{{@../` markers and exactly three
  `{{@config/` markers.
- Rendering one built agent from each install with the same config directory
  (`$ROOT/template/config`) via `bash <install>/bin/seams.sh --no-log render
  <agent> --config <dir>` yields identical, marker-free output.
- In the repository tree, the rule text appears in zero files under
  `template/pi/agents/` and exactly one file under `template/shared/`.

Exact scaffolding is the implementer's; reuse the suite's existing
`fail`/`assert_file`/`assert_contains` helpers.

## Production Deploy Safety

Per **Branching Strategy**: branch cut fresh from `origin/main`, PR targets
`main`, merge commit. No stacking.

Source, regenerated `build/`, `manifest.txt`, and `checksums.txt` land in one
commit, so no ref ever exposes a manifest naming a file the tree lacks. A remote
install landing mid-merge is unaffected: `install.sh` pins the ref to a commit
SHA before downloading, and a skewed payload fails closed on `checksum mismatch`
with nothing installed.

## Test Plan

Ordering is load-bearing. Run in this order:

1. `git add template/shared/artifact-editing-discipline.md` — before any test
   run, because `tests/seams-install-scenarios.sh:92` clones via
   `git ls-files`, and an untracked partial would make `build.sh` die inside
   that clone on a missing include.
2. `SEAMS_SKIP_ROUTER_BUILD=1 ./install.sh` — the repository-standard
   regeneration path (`AGENTS.md`): it runs `build.sh`, then regenerates
   `manifest.txt` and `checksums.txt`. The router build is skipped because it is
   orthogonal to this seam and non-fatal either way.
3. `git diff --exit-code -- build/` — **must exit 0.** This is acceptance
   criteria 2 in one command: three agents unchanged, fifteen unrelated agents
   unchanged.
4. `git diff -U0 -- checksums.txt | grep 'build/pi/agents'` — **must print
   nothing.** No generated-agent checksum row moved.
5. `git diff --stat -- manifest.txt checksums.txt` — confirm one added manifest
   line, and one added plus three changed checksum rows.
6. `git status --porcelain` — the only paths present are the six in
   `expected_files` plus `build/` showing no modification.
7. `bash tests/seams-install-scenarios.sh` — remote and local-clone parity,
   including the new scenario.
8. `bash tests/seams-template-guard-scenarios.sh` — the new partial joins the
   `template build` scan roots automatically. None of the guard's five stale
   phrases (`one commit`, `one seam = one PR`, `[Ss]taged review before commit`,
   `before commit\b`, `never runs verification`) occurs in the extracted text,
   so the scan stays clean with no allowlist change.
9. `bash tests/run-all-scenarios.sh` — full suite; every suite must exit 0.

No expected fixture under `tests/expected/` changes.
`tests/seams-record-scenarios.sh:1196` iterates `template/shared/*.md` and picks
up the new file with no edit; it scans for `seams transition` and `seams gate `,
neither of which appears in the extracted rules. Slow-path verification is not
recommended — there is no runtime behavior beyond what these suites cover.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Partial ends with a trailing blank line or an extra leading line | One extra blank line in three shipped prompts; acceptance criterion 2 fails | Agent may decide | Addressed — pinned in Proposed Code Changes; caught by step 3 |
| Copied block differs by a character (em dash, en dash, or trailing space) | Silent prompt drift in shipped agents | Agent may decide | Addressed — MD5/byte-length check plus step 3 |
| Include marker not alone on its line, or blank lines around it disturbed | Marker text leaks into output, or spacing shifts | Agent may decide | Addressed — exact replacement ranges pinned; caught by step 3 |
| `build/` regenerated but manifest/checksums left stale (`build.sh` run instead of `install.sh`) | Remote installs fail checksum verification | Agent must check instructions | Addressed — step 2 pins `./install.sh` per `AGENTS.md` |
| New partial left untracked when the suite runs | `build.sh` dies inside the install suite's clone; confusing unrelated failure | Agent may decide | Addressed — step 1 |
| Build/template drift reintroduced by a later seam | Shipped prompts silently diverge from source | Agent must check instructions | Deferred to a follow-up seam (build-drift guard), per Design Decisions |
