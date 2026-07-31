---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline shared partial"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical source move with no behavior change per **Approval Tiers**, proven by a byte-identical regeneration of every delivered agent prompt."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "The five-rule artifact-editing checklist is byte-identical in three source agent prompts, so any wording fix must be applied three times or silently drift. This seam makes one shipped shared partial the single source and converts the three copies to include markers, with delivered prompt bytes held constant as the correctness proof."
summary: "Extract the duplicated five-rule editing checklist into template/shared/artifact-editing-discipline.md and include it from the master planner, seam planner, and seam reporter sources."
key_points:
  - "Only the ten numbered-rule lines move; each role's heading and introductory sentence stay in its own source prompt."
  - "Correctness gate is an empty `git status --porcelain -- build/` after `./install.sh`; all 18 generated agents must stay byte-identical."
  - "Install scenarios gain a snapshot-parity check proving both install modes ship the partial as an independent copy that rebuilds and renders identically."
depends_on: []
expected_files:
  - template/shared/artifact-editing-discipline.md
  - template/pi/agents/master-planner.md
  - template/pi/agents/seam-planner.md
  - template/pi/agents/seam-reporter.md
  - manifest.txt
  - checksums.txt
  - tests/seams-install-scenarios.sh
risk_flags: ["prompt-byte-identity"]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Single-source the artifact-editing discipline shared partial

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Three authoring agents carry the same five-rule checklist for editing an
existing markdown artifact, copied word for word into each prompt. This seam
gives that checklist one home so a future wording fix is one edit instead of
three, and so the three copies cannot drift apart unnoticed.

Nothing about how any agent behaves changes: the prompts those agents actually
receive come out of the build byte-for-byte identical to today. This advances
the template-deduplication checklist item that removes shipped duplication
between authoring prompts.

Observably: nothing user-visible.

## Discovery Summary

The three duplicated blocks are already byte-identical. `template/pi/agents/master-planner.md:168-177`,
`template/pi/agents/seam-planner.md:152-161`, and `template/pi/agents/seam-reporter.md:97-106`
each hash to MD5 `abbc033b8a9d33be240cbb8e218c28d0`. Each block is preceded by
a blank line and followed by a blank line, and each sits under a role-specific
`## Editing {master plan|seam plan|seam report} markdown` heading plus a
role-specific `Before editing an existing {master plan|seam plan|seam report}
document:` sentence. Those headings and sentences differ across the three
files, so they cannot move into the partial.

The renderer has no variable substitution. `render_file` (`bin/seams.sh:90-131`)
supports exactly one construct — `{{@path}}` — and resolves a non-`config/`,
non-absolute path against the including file's directory. There is no way to
parameterize a shared heading, which is why the extraction boundary is the
rule list alone.

The renderer's newline handling makes a marker-on-its-own-line substitution
byte-neutral. When a line's only content is an include marker, `render_file`
sets `did_include=1`, finds `rest` empty, and `continue`s without printing a
newline (`bin/seams.sh:129`); the included file's own trailing newline supplies
it. A partial holding exactly the ten rule lines therefore reproduces the
original bytes.

I proved this rather than argued it. Copying `template/shared/*` plus the three
prompts into a scratch tree, replacing each block with the marker, and running
`bash bin/seams.sh --no-log render` over all 18 agent sources produced output
`cmp`-identical to every file in `build/pi/agents/`. The checkout's `build/` is
currently in sync with `template/`, so it is a valid before-image.

`bin/gen-manifest.sh:28-38` globs `find template build -type f` with exclusions
for `.DS_Store`, `.env.seams`, `*-bak`, `*.legacy-bak`, and
`template/config-generic-bak/*`. The new partial is picked up with no edit to
`gen-manifest.sh`; `LC_ALL=C sort` places it at `manifest.txt:64`, immediately
before `template/shared/boundary-drift.md`.

`checksums.txt` is generated in manifest order by `gen_checksums`, a shell
function defined inside `install.sh:43-51`. It is not a separate script, so
`./install.sh` is the only path that regenerates it.

The shipped partial is inert at consumer runtime but load-bearing for a
re-build. `bake_agents` (`bin/seams.sh:169`) renders `~/.seams/build/pi/agents/*.md`,
where shared material is already inlined, so a consumer bake never opens
`template/shared/`. But `build.sh` ships in the manifest and computes its roots
from its own location, so `bash ~/.seams/build.sh` re-renders from
`~/.seams/template/pi/agents/`. A missing partial there would hit
`render_die "file not found"`.

`install.sh:92` runs the dist build as `if bash "$REPO/build.sh"; then log …; fi`.
A failing `build.sh` is swallowed by the `if`, and `build.sh:17` has already
run `rm -rf "$OUT_DIR"`. A local-clone install whose `template/shared/` is
missing the partial therefore produces a truncated payload instead of an error.
This matters for test ordering, below.

`template/config/*.md` describes a Rust consumer project (`cargo test -p cadence-*`,
`bugatti`). It is shipped configuration, not this repository's verification
surface. This repository verifies through `tests/seams-*-scenarios.sh`.

`docs/plans/2026-08-01-template-deduplication.md` does not exist in this
checkout. Nothing in this seam reads it; it is a traceability pointer only.

## Seam Boundary

- **Smallest slice now**: create `template/shared/artifact-editing-discipline.md`
  holding the ten duplicated rule lines, replace those ten lines in the three
  source prompts with one include marker each, extend
  `tests/seams-install-scenarios.sh` with a snapshot-parity scenario, and
  regenerate `build/`, `manifest.txt`, and `checksums.txt` via `./install.sh`.
  One commit.
- **Checklist coverage**: TPL-001.
- **Explicit non-scope**: every other duplicated span across
  `template/pi/agents/*.md`; the wording of the five rules; adding the rules to
  agents that do not have them today (`seam-scoper`, `seam-implementer`,
  `seam-fixer`, the reviewers); `docs/` mirrors; `CHANGELOG.md`; any change to
  `bin/seams.sh`, `build.sh`, `bin/gen-manifest.sh`, or `install.sh`.
- **Why this is not smaller**: the partial, the three includes, the manifest,
  and the checksums are one atomic unit. Committing the partial without the
  includes ships a dead file; committing the includes without the regenerated
  manifest means remote installs download prompts whose marker cannot resolve
  on a re-build. Splitting by agent would leave two copies of the rules and one
  include, which is the drift this item removes.

## Tier Rationale and Gates

- **Tier evidence**: "Mechanical code moves with no behavior change" under
  Tier 2 in **Approval Tiers**. The moved bytes are prompt text; the delivered
  prompts are unchanged; the one added test asserts install-time properties and
  alters no runtime code.
- **Gate impact**: reviewer approves the plan, implementation starts
  automatically; reviewer approves the report, commit proceeds; the human
  reviews asynchronously. No `/discuss` gate. `requires_human_approval: false`.
- **Risk alignment**: the sole material risk is byte drift in delivered
  prompts, and that risk is closed by a mechanical check (`git status
  --porcelain -- build/` must print nothing), not by judgment. A risk that a
  command can settle does not lift the tier.

## Design Decisions

**Extraction boundary — rules only, headings and intro sentences stay.**

- *Options considered*: (a) move heading + intro sentence + rules into the
  partial and let each prompt include the whole section; (b) move only the ten
  numbered rule lines.
- *Approach chosen*: (b).
- *Rationale*: (a) is not expressible. The three headings and the three intro
  sentences differ per role, and `render_file` (`bin/seams.sh:90-131`) supports
  no substitution — a shared section would force one wording on all three and
  change delivered bytes, breaking acceptance criterion 2. The checklist item
  independently requires preserving each role-specific heading and introductory
  sentence.

**New shared file rather than folding into an existing partial.**

- *Options considered*: (a) append the rules to `template/shared/writing-style.md`;
  (b) append to `template/shared/quality-standards.md`; (c) a new
  `template/shared/artifact-editing-discipline.md`.
- *Approach chosen*: (c).
- *Rationale*: `writing-style.md` is included by ten source prompts
  (`coordinator`, both reviewers, `seam-fixer`, `seam-github`, `seam-implementer`,
  `seam-scoper`, `seam-report-reviewer`, plus the two planners and the
  reporter); `quality-standards.md` is included by `seam-implementer` and
  `seam-planner`. Either fold would inject the rules into agents that do not
  carry them today, changing their `build/` bytes and violating acceptance
  criterion 2's "changes no unrelated generated agent". A dedicated partial
  reaches exactly the three includers.

**Heading-less fragment with no surrounding blank lines.**

- *Options considered*: (a) give the partial its own `##` heading like
  `context-commands.md` and `support-delegation.md`; (b) ship it as a bare
  fragment starting at `1. Write a short checklist…`.
- *Approach chosen*: (b).
- *Rationale*: (a) emits an extra heading into all three rendered prompts and
  breaks byte-identity. Heading-less fragments are already precedent in this
  directory: `template/shared/how-you-run.md` and
  `template/shared/research-mode.md` both open mid-prose.

**Regenerate with `./install.sh`, not `./build.sh` plus a hand-rolled checksum pass.**

- *Options considered*: (a) `./build.sh` then `bash bin/gen-manifest.sh > manifest.txt`
  then a hand-written sha256 loop; (b) `./install.sh`.
- *Approach chosen*: (b).
- *Rationale*: `gen_checksums` is a function inside `install.sh:43-51` with no
  standalone entry point, so (a) means reimplementing installer logic in the
  seam — exactly the "installer changes" acceptance criterion 6 forbids in
  spirit. `AGENTS.md` names `./install.sh` as the repository-standard path and
  states that `./build.sh` alone leaves `manifest.txt` and `checksums.txt`
  stale. `./install.sh` also refreshes `~/.seams`; that is outside the
  repository and is the documented cost of the standard path.
  `SEAMS_SKIP_ROUTER_BUILD=1` may be exported to skip the cargo step, which
  touches only `~/.seams` and never the checkout.

**Extend `tests/seams-install-scenarios.sh` rather than add a suite.**

- *Options considered*: (a) a new `tests/seams-partial-scenarios.sh`; (b)
  extend the existing install suite.
- *Approach chosen*: (b).
- *Rationale*: acceptance criterion 5 is stated in terms of the remote and
  local-clone install scenarios, and both installed homes (`$HOME_DIR`,
  `$LOCAL_HOME`) already exist there with the `file://` mirror, the `pi` stub,
  and `SEAMS_SKIP_ROUTER_BUILD=1` set up. A new suite would duplicate that
  scaffolding for no added coverage. `tests/run-all-scenarios.sh` globs
  `tests/seams-*-scenarios.sh`, so either choice runs; only (b) avoids the
  duplication.

**No `CHANGELOG.md` entry.**

- *Approach chosen*: leave `CHANGELOG.md` untouched; only reasonable option.
- *Rationale*: `AGENTS.md` "Workflow when you change an agent prompt, a shared
  partial, or a config partial" enumerates exactly the `template/` change, the
  regenerated `build/`, `manifest.txt`, and `checksums.txt` — no changelog step.
  Delivered prompts are unchanged, so there is no notable change to record.

## Proposed Code Changes

### New: `template/shared/artifact-editing-discipline.md`

Exactly the ten lines currently at `template/pi/agents/master-planner.md:168-177`,
with a single trailing newline and no leading or trailing blank line. First line
is `1. Write a short checklist of the exact sections you will change and the`;
last line is `   and replace that full section wholesale instead of patching within it.`

**Produce this file by copying bytes, never by retyping.** The rules contain an
em dash (`—`) and an en dash (`1–2`); a retyped copy that normalizes either one
fails byte-identity. Acceptance contract for the new file:

```
wc -c    -> 673
shasum -a 256 -> fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f
```

Verify both before touching anything else. If they do not match, the extraction
is wrong and no later step can detect it more cheaply.

### `template/pi/agents/master-planner.md`, `template/pi/agents/seam-planner.md`, `template/pi/agents/seam-reporter.md`

In each file, replace the ten-line rule block with one line:

```
{{@../../shared/artifact-editing-discipline.md}}
```

Invariants for all three edits:

- The marker is the entire line, at column 0, with no leading or trailing
  whitespace. A marker sharing a line with other text takes a different branch
  in `render_file` and emits an extra newline.
- The blank line above the block and the blank line below it are preserved and
  not doubled. Current anchors: `master-planner.md:167`/`:178`,
  `seam-planner.md:151`/`:162`, `seam-reporter.md:96`/`:107`.
- The `## Editing … markdown` heading and the `Before editing an existing …
  document:` sentence stay in the source prompt, unchanged.
- Relative form only. `render_file` treats a leading `/` as an absolute path
  (`bin/seams.sh:119-122`), which would not resolve inside `~/.seams`.

Line numbers are the current checkout's; anchor on the rule text if they have
shifted. This advances TPL-001.

### `tests/seams-install-scenarios.sh`

Add one scenario after the existing scenario 4 (local-clone install), using
`$HOME_DIR` (remote snapshot) and `$LOCAL_HOME` (local-clone snapshot) at their
post-scenario-4 state. Assertions, in order:

1. In each home, `template/shared/artifact-editing-discipline.md` exists, is not
   a symlink (`[[ -L … ]]` must be false), and is `diff -q`-equal to
   `$ROOT/template/shared/artifact-editing-discipline.md`.
2. The two homes' copies of the partial are `diff -q`-equal to each other, as
   are their copies of `build/pi/agents/master-planner.md`,
   `build/pi/agents/seam-planner.md`, and `build/pi/agents/seam-reporter.md`.
3. No file under either home's `build/pi/agents/` contains the literal string
   `{{@../../shared/artifact-editing-discipline.md}}` — shared material expanded
   at distribution-build time.
4. Each of those three built agents in each home still contains the literal
   `{{@config/_tiers.md}}` — project-config markers stayed literal.
5. `bash "$home/build.sh"` succeeds in each home and
   `diff -r "$home/build/pi/agents" "$ROOT/build/pi/agents"` is empty. This is
   the assertion that fails if the partial is missing from the shipped payload.
6. For each of the three agents and each home,
   `bash "$home/bin/seams.sh" --no-log render "$home/build/pi/agents/<agent>.md" --config "$home/template/config"`
   succeeds; the two homes' outputs are equal; each output contains the first
   rule line and contains zero occurrences of `{{@`.
7. Appending drift to `$CLONE/template/shared/artifact-editing-discipline.md`
   leaves `$LOCAL_HOME`'s copy's sha256 unchanged — the same snapshot-independence
   pattern the suite already applies to `bin/seams.sh`.

Use the suite's existing `fail`, `assert_file`, `assert_contains`, and
`sha256_of` helpers. Do not change scenarios 1-4, the mirror construction, or
any existing assertion.

### Generated and metadata files

`./install.sh` regenerates these; do not hand-edit any of them.

- `build/pi/agents/*.md` — must come out byte-identical. Expected diff: none.
  `AGENTS.md` forbids hand-editing `build/`.
- `manifest.txt` — one added line, `template/shared/artifact-editing-discipline.md`,
  at line 64. File goes from 81 to 82 lines.
- `checksums.txt` — one added row for the new partial plus three changed rows
  for the three `template/pi/agents/` sources. The three
  `build/pi/agents/{master-planner,seam-planner,seam-reporter}.md` rows must
  keep their current digests `e130ccf7957084c2b8ea06bc8d9b77b1c7bb97164c6d8eefe48bcd4676ae89dc`,
  `3f4fac243c5d8c4599132f358fd795318299a1b56eaa93acff949326bad2d751`, and
  `35ef78582d0152443b659457964a0f6be26f208bff2fa97209b42f7798efdfdf`.

## Production Deploy Safety

Nothing deploys. The shipped artifact is the git tree that `install.sh` reads:
a remote install pins `SEAMS_REF` to a commit SHA, downloads every
`manifest.txt` entry into staging, verifies each against `checksums.txt`, and
swaps with rollback. A commit that updates `template/` without `manifest.txt`
and `checksums.txt` in the same commit breaks that verification, so all seven
files land as one commit on a branch cut from `origin/main`, targeting `main`
per **Branching Strategy**.

## Test Plan

Ordering constraint, not optional: `tests/seams-install-scenarios.sh:94` builds
its clone with `git ls-files -z | xargs -0 tar cf -`, which reads the index. An
unstaged `template/shared/artifact-editing-discipline.md` is invisible to that
clone, `build.sh` then fails inside the swallowing `if` at `install.sh:92`, and
the suite reports a confusing downstream failure rather than the real cause.
Run `git add -A` before the install suite. The remote mirror is built from the
working tree by `bin/gen-manifest.sh`, so it does not share this constraint —
which is exactly why the failure looks asymmetric if staging is skipped.

Tests updated:

- `tests/seams-install-scenarios.sh` — new snapshot-parity scenario as specified
  above. Expected outcome: pass, and `seams-install-scenarios: OK` still printed
  last. No existing expected fixture under `tests/expected/` changes.

Verification, in order:

```bash
shasum -a 256 template/shared/artifact-editing-discipline.md   # pinned digest above
SEAMS_SKIP_ROUTER_BUILD=1 ./install.sh
git status --porcelain -- build/                               # must print nothing
git diff --numstat -- manifest.txt                             # 1  0  manifest.txt
git diff --numstat -- checksums.txt                            # 4  3  checksums.txt
grep -n 'artifact-editing-discipline' manifest.txt             # 64:template/shared/...
grep -rl 'artifact-editing-discipline' build/                  # must print nothing
grep -E 'build/pi/agents/(master-planner|seam-planner|seam-reporter)\.md$' checksums.txt
bash tests/seams-template-guard-scenarios.sh
git add -A
bash tests/seams-install-scenarios.sh
bash tests/run-all-scenarios.sh
```

`git status --porcelain -- build/` printing nothing is the whole of acceptance
criteria 2 and 3: it proves all 18 generated agents are unchanged, which in
turn proves shared material still expanded and every `{{@config/…}}` marker
stayed literal. `grep -rl` returning nothing proves the new marker itself was
expanded rather than passed through.

Slow-path verification is not recommended. `template/config/_verification.md`
describes a consumer Rust project; it has no applicable command here. The
scenario suites are this repository's full loop and `tests/run-all-scenarios.sh`
already runs all of them.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Partial retyped instead of copied, normalizing the em dash or en dash | Delivered prompts drift; acceptance criterion 2 fails | Agent may decide | Addressed — pinned 673-byte length and sha256 checked before regeneration |
| Partial gains a trailing blank line or loses its final newline | Extra or missing newline in all three built agents | Agent may decide | Addressed — `git status --porcelain -- build/` must be empty |
| Include marker indented or left on a line with other text | `render_file` takes the non-empty-`rest` branch and emits an extra newline | Agent may decide | Addressed — marker pinned as the entire line at column 0 |
| Install suite run before `git add` | Clone lacks the partial; `install.sh:92` swallows the `build.sh` failure and stages a truncated payload | Agent must check instructions | Addressed — staging pinned as a step in the Test Plan |
| A later role-specific tweak edits the shared partial in place | One role's wording change silently rewrites all three delivered prompts | Agent must check instructions | Addressed — the fan-out is already documented in `AGENTS.md`; a role-specific rule belongs in that role's own prompt, beneath the include |
| `build/` hand-edited to force byte-identity | Generated output diverges from source; next `./install.sh` reverts it | Agent must check instructions | Addressed — `AGENTS.md` forbids it; regeneration is the only allowed path |
