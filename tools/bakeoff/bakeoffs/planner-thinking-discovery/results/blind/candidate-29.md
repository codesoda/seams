---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical text move with no behavior change per **Approval Tiers** — the delivered agent prompts stay byte-identical."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-shared-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "The five-rule editing checklist is copied verbatim into three authoring prompts, so a wording fix has to be applied three times and silently drifts when it is not. This seam extracts that block into one shipped shared partial while proving the delivered prompts do not change."
summary: "Extract the duplicated five-rule editing checklist from three agent sources into template/shared/artifact-editing-discipline.md with byte-identical generated output."
key_points:
  - "The partial is exactly the ten rule lines: no heading, no blank padding, sha256 fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f."
  - "Byte-identity is proven by an empty `git diff -- build/` after `./install.sh`, not by inspection."
  - "The install suite gains cross-mode snapshot and bake-equality proof; no expected fixture changes."
depends_on: []
expected_files:
  - template/shared/artifact-editing-discipline.md
  - template/pi/agents/master-planner.md
  - template/pi/agents/seam-planner.md
  - template/pi/agents/seam-reporter.md
  - manifest.txt
  - checksums.txt
  - tests/seams-install-scenarios.sh
risk_flags: ["shipped-artifact-regeneration"]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Single-source the artifact-editing discipline

Front matter above is the skim index; the sections below are the reviewable body.

## Human Summary

Three authoring agents currently carry their own private copy of the same
five-rule discipline for editing an existing document. This seam moves that one
block into a single shared source the three agents pull from, so the next
wording improvement is made once instead of three times.

Nothing about how the agents behave changes. The prompts those agents actually
receive come out of the build byte-for-byte identical to today, and that
identity is the acceptance test, not a hope.

It advances TPL-001 and unblocks any later edit to the editing discipline
itself, which is currently a three-file change with no guard against drift.

## Discovery Summary

The duplicated block is byte-identical in all three sources: `sed -n` extraction
of `template/pi/agents/master-planner.md` lines 168–177,
`template/pi/agents/seam-planner.md` lines 152–161, and
`template/pi/agents/seam-reporter.md` lines 97–106 produce the same 673 bytes
(sha256 `fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f`).
`grep -rl "Keep \`oldText\` anchors small and unique"` over the checkout matches
only those three sources, their three `build/pi/agents/` outputs, and the
gitignored `.pi/agents/` bake — there is no fourth copy and no `docs/` mirror,
so the AGENTS.md "duplicated human-facing standard" rule does not apply here.

Each copy sits under a role-specific `## Editing <artifact> markdown` heading
plus a one-line `Before editing an existing <artifact> document:` sentence, and
is followed by a blank line then `## What You Do Not Do`. Only the ten numbered
lines are common.

`template/shared/how-you-run.md` and `template/shared/research-mode.md` are
already heading-less body fragments included under role-specific headings
(`template/pi/agents/master-planner.md:53` under `## How You Run`;
`template/pi/agents/coordinator.md:322` under a phase heading). A heading-less
partial is an established shape here, not a new one.

The renderer suppresses the marker line's own newline when a line is nothing but
an include (`bin/seams.sh`: `if [[ "$did_include" == 1 && -z "$rest" ]]; then
continue; fi` in `render_file`). The included file's own trailing newline
terminates its last line. That pair is what makes a whole-line include
byte-neutral.

Surprise worth pinning: the shipped `template/config/_verification.md` describes
a downstream Rust/bugatti project (`cargo test -p cadence-*`), not this
repository. Verification for this seam is the SEAMS repo's own scenario suites
under `tests/`, run per `tests/run-all-scenarios.sh`.

Second surprise: `tests/seams-install-scenarios.sh` builds its local-clone
fixture with `git ls-files -z | xargs -0 tar cf -`. An untracked new partial is
therefore invisible to that clone, and `build.sh` inside the clone would die on
the missing include *after* its `rm -rf "$OUT_DIR"`, leaving a truncated payload
rather than a clean failure. This constrains the implementer's command order
(see Test Plan).

I rendered the proposed edit in a scratch copy outside the checkout: the three
rendered outputs `cmp` clean against the committed
`build/pi/agents/{master-planner,seam-planner,seam-reporter}.md`. The
byte-identity claim below is measured, not assumed.

## Seam Boundary

- **Smallest slice now**: create
  `template/shared/artifact-editing-discipline.md`, replace the ten duplicated
  lines in the three sources with one include marker each, regenerate `build/`,
  `manifest.txt`, and `checksums.txt` via `./install.sh`, and extend
  `tests/seams-install-scenarios.sh` with the distribution proofs. One commit.
- **Checklist coverage**: TPL-001 in full.
- **Explicit non-scope**: no wording change to the five rules; no other
  duplicated block in `template/` (this seam touches only the editing
  discipline); no change to `bin/seams.sh`, `build.sh`, `bin/gen-manifest.sh`,
  `install.sh`, or any agent other than the three named; no new standing
  "build/ is in sync with template/" drift guard.
- **Why this is not smaller**: source, generated output, manifest, and checksums
  are one consistency unit. Splitting them lands an intermediate commit whose
  `checksums.txt` disagrees with `template/`, which is exactly the state that
  breaks a remote `curl` install.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 2, "Mechanical code moves with no
  behavior change". The moved bytes are prompt text, the delivered prompts are
  unchanged, and no CLI, installer, or renderer code path is touched.
- **Gate impact**: plan reviewer approval starts implementation; report reviewer
  approval clears the commit. No `/discuss` human gate.
- **Risk alignment**: the risk matrix below is entirely about regeneration
  discipline, not about behavior. Nothing is bundled that would justify Tier 3.

## Design Decisions

**Partial content boundary.** Options: (a) the ten rule lines only; (b) heading
plus intro plus rules, with per-role text parameterized; (c) three separate
partials, one per role. Chosen: (a). (b) is not implementable — `render_file`
in `bin/seams.sh` supports file inclusion only, with no substitution mechanism,
and acceptance criterion 1 requires the role-specific heading and intro to stay
in the source anyway. (c) preserves the duplication this seam exists to remove.

**Blank lines stay in the sources.** The partial starts at `1. Write a short
checklist…` and ends with `…patching within it.` plus exactly one newline. The
blank line before the heading text and the blank line before
`## What You Do Not Do` remain in each source. Moving them into the partial
would be byte-neutral but would couple three files' prose spacing to a shared
file, and would violate "contains exactly the common numbered rules".

**Include path form.** Chosen: `{{@../../shared/artifact-editing-discipline.md}}`
on its own line. `render_file` resolves a non-`config/` marker against the
including file's directory (`include="$dir/$raw"`), which is the form every
existing shared include uses. The absolute form (`/*`) is supported by the same
`case` but would break the moment the tree is copied into `~/.seams`.

**Regeneration path.** Options: `./build.sh`, or `./install.sh`. Chosen:
`./install.sh`. `install.sh` runs `build.sh`, then `bin/gen-manifest.sh` into
`manifest.txt`, then `gen_checksums` into `checksums.txt`, in that order;
`build.sh` alone leaves both metadata files stale, which AGENTS.md names as the
failure mode where "remote installs miss the change".

**Manifest mechanism.** Options: add an explicit `emit` line to
`bin/gen-manifest.sh`, or rely on its existing
`find template build -type f … | LC_ALL=C sort`. Chosen: rely on `find`. The new
file matches none of the exclusions (`.DS_Store`, `.env.seams`, `*-bak`,
`*.legacy-bak`, `template/config-generic-bak/*`), and an explicit `emit` would
duplicate the row. Expected manifest diff: exactly one added line,
`template/shared/artifact-editing-discipline.md`, sorted immediately before
`template/shared/boundary-drift.md`.

**No standing build-freshness guard.** A scenario that re-renders `template/`
into a temp dir and diffs it against `build/` would be a genuine regression net,
but it is new test capability beyond TPL-001, and this seam's own byte-identity
is already proven by an empty `git diff -- build/`. Deferred to its own
checklist item rather than smuggled in here.

**Branch name.** `feat/seams-tpl-001-shared-editing-discipline` follows the
`{prefix}-{checklist-id}-{short-slug}` shape from **Branching Strategy**; the
`gh{issue}` element does not apply because the issue id is not a bare GitHub
number. If `.seams/seams.toml` carries a `branch_prefix`, take the branch
`seams plan` composes from it verbatim and do not hand-edit front matter.

## Proposed Code Changes

### New file — `template/shared/artifact-editing-discipline.md`

Exactly the ten lines currently at `template/pi/agents/master-planner.md`
168–177, copied byte-for-byte. First line is `1. Write a short checklist of the
exact sections you will change and the`; last line is `   and replace that full
section wholesale instead of patching within it.`. No heading, no leading blank
line, no trailing blank line, one terminating newline.

Invariant, checkable before anything else runs:

```
shasum -a 256 template/shared/artifact-editing-discipline.md
# fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f  (673 bytes, 10 lines)
```

The file must contain no `{{@` sequence; the renderer recurses on includes, and
a nested marker would change expansion depth.

### `template/pi/agents/master-planner.md`

Replace lines 168–177 with the single line
`{{@../../shared/artifact-editing-discipline.md}}`. Line 164
(`## Editing master plan markdown`), line 166 (`Before editing an existing master
plan document:`), the blank lines around them, and `## What You Do Not Do` are
untouched.

### `template/pi/agents/seam-planner.md`

Same replacement at lines 152–161, under `## Editing seam plan markdown`.

### `template/pi/agents/seam-reporter.md`

Same replacement at lines 97–106, under `## Editing seam report markdown`.

### Generated and metadata files

- `build/pi/agents/master-planner.md`, `build/pi/agents/seam-planner.md`,
  `build/pi/agents/seam-reporter.md`: regenerated, expected **unchanged**. Each
  keeps its three `{{@config/_branching.md}}` / `{{@config/_tiers.md}}` /
  `{{@config/_verification.md}}` markers literal, because `build.sh` calls
  `seams render` without `--config`, which leaves `RENDER_CONFIG_DIR` empty and
  makes `render_file` re-emit the marker verbatim.
- `manifest.txt`: one added row, as pinned above.
- `checksums.txt`: exactly four changed rows — new row for the partial, and
  updated hashes for the three `template/pi/agents/*.md` sources (currently
  `994ae08794…`, `968e6fb19a…`, `838ddd849c…`). The three build rows
  (`e130ccf795…`, `3f4fac243c…`, `35ef785821…`) must be unchanged; any movement
  there means the extraction was not byte-neutral.

### `tests/seams-install-scenarios.sh`

Extended in place; see Test Plan for the assertion list and insertion points.

## Production Deploy Safety

No runtime deploy. Per **Branching Strategy** this repo merges with merge
commits and this seam branches from `origin/main` with a PR targeting `main`.
The only publication surface is the `curl` install, whose safety condition is
that `manifest.txt` and `checksums.txt` land in the same commit as the
`template/` change — a manifest row without a matching checksum row makes
`install.sh` `die` with "no checksum entry", refusing the install.

## Test Plan

**Command order is load-bearing.** `git add` the new partial before running any
suite: `tests/seams-install-scenarios.sh` builds its clone from `git ls-files`,
so an untracked partial produces a clone whose `build.sh` fails mid-loop and a
misleading result. Run `./install.sh` first (it regenerates `build/`,
`manifest.txt`, `checksums.txt` from the working tree, which `find` sees
regardless of tracking), then stage, then test.

Byte-identity and metadata checks, all executed from the repo root:

```
./install.sh
git diff --name-only -- build/            # must be empty
git diff -- manifest.txt                  # exactly one added row
git diff -- checksums.txt                 # exactly 4 changed/added rows, none under build/
shasum -a 256 template/shared/artifact-editing-discipline.md
```

Suites:

```
bash tests/seams-install-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/run-all-scenarios.sh
```

No file under `tests/expected/` changes. Two existing suites already cover the
new file without edits, and both must keep passing unchanged:
`tests/seams-template-guard-scenarios.sh` scans `template build` recursively and
the moved text matches none of its five stale-phrase patterns and carries none
of its three content anchors; `scenario_prompts_have_no_obsolete_commands` in
`tests/seams-record-scenarios.sh` iterates `$ROOT/template/shared/*.md` and picks
the partial up automatically.

New assertions in `tests/seams-install-scenarios.sh` — names and expected
outcomes only, scaffolding is the implementer's:

1. *Remote install ships the partial* — in scenario 1, after the existing
   `assert_file "$HOME_DIR/manifest.txt"`: the partial exists under
   `$HOME_DIR/template/shared/`, `cmp`s clean against the repo copy, and has a
   row in `$HOME_DIR/checksums.txt`. (The suite's existing "verified" assertion
   already proves it was checksum-verified in transit; this covers presence.)
2. *Local-clone install copies, never links* — in scenario 4, alongside the
   existing symlink loop: `$LOCAL_HOME/template/shared/artifact-editing-discipline.md`
   exists and is not a symlink.
3. *The two install modes agree byte-for-byte* — `cmp` between `$HOME_DIR` and
   `$LOCAL_HOME` for the partial and for
   `build/pi/agents/{master-planner,seam-planner,seam-reporter}.md`.
4. *Snapshot independence* — appending drift to
   `$CLONE/template/shared/artifact-editing-discipline.md` leaves the installed
   copy's sha256 unchanged, mirroring the suite's existing `bin/seams.sh` drift
   assertion.
5. *Both installs render project config identically* — new scenario. Two temp
   `git init` repos, each `.seams/config` populated from its own install's
   `template/config/*.md`; bake each with
   `(cd "$repo" && SEAMS_HOME="$home" "$home/bin/seams.sh" --no-log build)`, the
   invocation shape used at `tests/seams-entry-scenarios.sh:284`. Expected: the
   three baked `.pi/agents/*.md` `cmp` clean across the two repos; each contains
   no `{{@` marker and does contain `# Approval Tiers` (the assertion pair used
   at `tests/seams-skill-scenarios.sh:98-99`); and each contains the string
   `Keep \`oldText\` anchors small and unique` exactly once, which catches a
   double-expanded include.

The suite already exports `SEAMS_SKIP_ROUTER_BUILD=1`; `cmd_build` neither
compiles the router nor installs the pi extension, so scenario 5 stays hermetic
with no new environment guard.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Partial gains a heading, a trailing blank line, or a missing final newline | The three shipped prompts drift by 1+ bytes; acceptance criterion 2 fails | Agent may decide | Addressed — sha256 pin plus required-empty `git diff -- build/` |
| Implementer runs `./build.sh` instead of `./install.sh` | `manifest.txt` and `checksums.txt` stale; remote installs miss the partial or refuse as unverifiable | Agent must check instructions | Addressed — regeneration path pinned to `./install.sh`, metadata diffs asserted |
| Partial still untracked when the install suite runs | Clone lacks the include, `build.sh` dies after `rm -rf` of the output dir, suite result is meaningless | Agent may decide | Addressed — `git add` ordering pinned in Test Plan |
| A `{{@config/...}}` marker gets expanded during the dist build | Per-project rendering breaks for every downstream install | Agent must check instructions | Addressed — `build.sh` renders without `--config`; empty `build/` diff proves markers survived |
| A future editor treats the shared partial as role-specific and edits it | All three agents change at once, silently | Agent must check instructions | Addressed — AGENTS.md already documents shared-partial fan-out; no new bridge introduced |
