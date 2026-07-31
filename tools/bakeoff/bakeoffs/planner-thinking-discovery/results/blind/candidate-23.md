---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical source move whose delivered agent prompts must remain byte-identical, per **Approval Tiers**."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "Three authoring agents carry the same five-rule editing checklist as three independent copies, so a wording fix has to be applied three times and drift is invisible until a reader compares files. This seam removes the duplication at the source layer without changing a single byte any agent actually reads."
summary: "Extract the five-rule artifact-editing checklist from three agent prompt sources into one shared partial, leaving all generated agents byte-identical."
key_points:
  - "One new shared partial holds exactly the ten rule lines; each role keeps its own heading and lead-in sentence."
  - "Byte-identity of the three generated agents is the acceptance oracle, proven by pinned sha256 digests and an empty git status on build/."
  - "Regeneration runs through ./install.sh so manifest.txt and checksums.txt ship the new file in the same commit."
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

Three authoring agents are told how to edit their own documents, and today each
one carries its own copy of the same five instructions. This seam moves those
instructions into a single shared source so a future wording change is made
once instead of three times. Nothing an agent reads changes: the delivered
prompts stay byte-for-byte identical, and each role keeps its own heading and
its own opening sentence. Nothing is user-visible. It unblocks TPL-001 and the
later deduplication items that depend on the same shared-partial mechanism
being proven safe.

## Discovery Summary

The five numbered rules are already byte-identical across the three sources.
`template/pi/agents/master-planner.md` lines 168-177,
`template/pi/agents/seam-planner.md` lines 152-161, and
`template/pi/agents/seam-reporter.md` lines 97-106 each hash to sha256
`fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f` over 673
bytes. No fourth copy exists: `grep -rl "Keep \`oldText\` anchors small and
unique" template/ build/ docs/` returns exactly those three sources plus their
three generated twins.

The surrounding prose is not identical and must not move. Each file has its own
heading (`## Editing master plan markdown`, `## Editing seam plan markdown`,
`## Editing seam report markdown`) and its own lead-in sentence naming its
document type. Each block is preceded by one blank line and followed by one
blank line before `## What You Do Not Do`.

The renderer makes byte-identity achievable rather than approximate.
`render_file` in `bin/seams.sh` reads the including file line by line, prints
each included line followed by `\n`, and — when a line's only content was the
marker — takes the `continue` at the `did_include == 1 && -z "$rest"` branch so
no empty residual line is emitted. A marker line therefore expands to exactly
the partial's lines and nothing more. The `|| [[ -n "$line" ]]` read guard means
a partial lacking a final newline still emits one, so trailing-newline state
cannot silently corrupt output.

Two render stages exist and only the first is in scope. `build.sh` calls
`bash "$SEAMS" --no-log render "$src" --out "$OUT_DIR/$base"` with no
`--config`, so `RENDER_CONFIG_DIR` is empty and the `config/*` branch of
`render_file` re-emits `{{@config/...}}` verbatim. Each of the three built
agents currently contains exactly three surviving markers, all in the `config/`
namespace, and zero shared markers. The second stage is `bake_agents` in
`bin/seams.sh`, which sets `RENDER_CONFIG_DIR` and renders `build/pi/agents/*`
into a project's `.pi/agents/`. Shared partials are already gone by then, so
this seam cannot reach that stage.

Manifest and checksum coverage is automatic, not hand-maintained.
`bin/gen-manifest.sh` ends with `find template build -type f` filtered for
cruft and `-bak` files, then `LC_ALL=C sort`, so a new file under
`template/shared/` is picked up with no edit to that script. `manifest.txt` and
`checksums.txt` are each 81 lines today; `template/shared/` currently occupies
lines 64-80. `gen_checksums` at `install.sh:43` walks the manifest in order, so
the new row lands at line 64 and every later row shifts by one position without
changing its digest.

The surprise worth flagging: `gen_checksums` is a shell function defined inside
`install.sh` and invoked only from its local-clone branch. There is no
standalone checksum script, so `checksums.txt` cannot be regenerated correctly
by any path other than running `install.sh` itself.

`tests/seams-install-scenarios.sh` builds its remote mirror by running
`bin/gen-manifest.sh` against the live checkout, and builds its local-clone
fixture with `git ls-files -z | xargs -0 tar cf -`. An untracked new partial is
invisible to `git ls-files`, so the clone would lack it, and `build.sh` inside
that clone would hit `render_die "file not found"`.

`tests/seams-template-guard-scenarios.sh` scans `template build` with five
stale-phrase patterns. The ten rule lines match none of them, and they contain
neither `seams transition` nor `seams gate `, which is what
`scenario_prompts_have_no_obsolete_commands` in
`tests/seams-record-scenarios.sh` scans `template/shared/*.md` for. No guard
fixture or anchor row needs to change.

## Seam Boundary

- **Smallest slice now**: create `template/shared/artifact-editing-discipline.md`
  holding the ten rule lines, replace those ten lines in each of the three
  sources with one include marker, regenerate `build/`, `manifest.txt`, and
  `checksums.txt` via `./install.sh`, and add install-scenario assertions
  proving the shipped partial and built agents are copied snapshots that agree.
  One commit.
- **Checklist coverage**: TPL-001.
- **Explicit non-scope**: every other duplicated block in `template/`. No
  wording change to any rule. No change to `bin/seams.sh`, `build.sh`,
  `bin/gen-manifest.sh`, `install.sh`, or any config partial. No new shared
  partial beyond this one. No change to `docs/`.
- **Why this is not smaller**: the source edit, the regenerated `build/`
  output, the manifest row, and the checksum rows are one consistency unit.
  Committing the source edit alone leaves `checksums.txt` naming a digest for a
  file whose source no longer produces it, and leaves `manifest.txt` without
  the partial, which makes every remote install fail on `no checksum entry` or
  a 404 for the file it was told to download.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2 under "Mechanical No-Behavior-Change" in **Approval
  Tiers** — a mechanical move whose defining success condition is that the
  delivered artifact does not change. No runtime code path is touched; the only
  executable files edited are a test suite.
- **Gate impact**: plan reviewer approval, then implementation starts
  automatically. Report reviewer approval, then the commit proceeds. No
  `/discuss` human gate, matching `requires_human_approval: false`.
- **Risk alignment**: the risk matrix below is dominated by silent whitespace
  drift, which the pinned pre-change digests convert into a hard pass/fail
  rather than a judgment call. That keeps the seam inside Tier 2 instead of
  escalating it.

## Design Decisions

**What the partial contains.**
Options considered: (a) the ten rule lines only; (b) heading plus lead-in
sentence plus rules, with the heading parameterized; (c) rules plus the
surrounding blank lines.
Chosen: (a).
Rationale: (b) is impossible — `render_file` has no substitution mechanism, only
literal inclusion, so a shared heading would emit `## Editing master plan
markdown` into the seam reporter. (c) loses because a partial that begins or
ends with a blank line forces the source edit to also delete the blank lines
around the marker, which turns a mechanical replacement into a whitespace
judgment call at three sites and gives byte drift somewhere to hide. Option (a)
is also exactly what acceptance criterion 1 states: "the new shared partial
contains exactly the common numbered rules."

**No heading inside the partial.**
Options considered: open the file with an `#` heading like every other file in
`template/shared/`; open it with the first numbered rule.
Chosen: no heading.
Rationale: every existing shared partial is included in a Reference Material
section where a heading belongs, but this one is included mid-body under a
heading the role already owns. Emitting any heading changes output bytes and
therefore fails acceptance criterion 2. Call this out for the reviewer
explicitly: the divergence from the `template/shared/` heading convention is
deliberate and is forced by byte-identity, not an oversight.

**File framing.**
The partial is UTF-8 with no BOM, contains exactly the ten lines, ends with a
single newline after rule 5's continuation line, and has no trailing blank
line. This matches `template/shared/context-commands.md`, whose final byte is a
single `\n` after its last text line. The two non-ASCII characters in the block
— the em dashes in rules 2 and 5, and the en dash in rule 3's `1–2` — are
copied through unchanged; the block must be moved by extraction, never retyped.

**Marker spelling.**
Options considered: `{{@../../shared/artifact-editing-discipline.md}}`; an
absolute path; a `{{@config/...}}` marker.
Chosen: the relative form.
Rationale: `render_file` resolves a non-`config/` marker against
`$(dirname "$abs")` of the including file, and all sixteen existing shared
markers in the three sources already use `../../shared/`. A `config/` marker is
wrong by construction: it would be left literal in `build/` and would then
require every consuming project to supply the file.

**Regeneration path.**
Options considered: `./install.sh`; `./build.sh` plus a hand-written manifest
and checksum update.
Chosen: `./install.sh`, per `AGENTS.md`.
Rationale: `AGENTS.md` states that running `build.sh` alone "leaves
`manifest.txt`/`checksums.txt` stale." The hand-written alternative is not
merely discouraged, it is unreachable: `gen_checksums` exists only as a
function inside `install.sh:43-52`, so reproducing its exact
`"%s  %s\n"` two-space format by hand is drift waiting to happen.
`install.sh` requires `pi` on `PATH` and swaps `$SEAMS_HOME`. An implementer
who does not want to replace their live install may run
`SEAMS_HOME=<scratch> SEAMS_BIN_DIR=<scratch>/bin SEAMS_SKIP_ROUTER_BUILD=1
./install.sh`, which is equivalent for this seam's purposes: `install.sh`
regenerates `manifest.txt` and `checksums.txt` in `$REPO` at lines 94-105,
before any staging or swapping touches `$SEAMS_HOME`.

**Byte-identity oracle.**
Options considered: eyeball the diff; `git status --porcelain -- build/`;
pinned sha256 digests captured before the change.
Chosen: all three of the mechanical two, with the pinned digests as the
primary.
Rationale: `git status` alone proves nothing if the implementer regenerates
`build/` before capturing a baseline, and it cannot distinguish "unchanged"
from "not regenerated." The digests below were captured from the current
checkout and are independent of the implementer's sequencing.

```
e130ccf7957084c2b8ea06bc8d9b77b1c7bb97164c6d8eefe48bcd4676ae89dc  build/pi/agents/master-planner.md
3f4fac243c5d8c4599132f358fd795318299a1b56eaa93acff949326bad2d751  build/pi/agents/seam-planner.md
35ef78582d0152443b659457964a0f6be26f208bff2fa97209b42f7798efdfdf  build/pi/agents/seam-reporter.md
```

These are the same three digests currently on lines 21, 27, and 29 of
`checksums.txt`. Those three rows must be unchanged after regeneration, which
makes `checksums.txt` self-checking for acceptance criterion 4.

## Proposed Code Changes

### `template/shared/artifact-editing-discipline.md` (new)

Contains exactly the current `template/pi/agents/master-planner.md` lines
168-177 and nothing else. Verify before proceeding that
`sed -n '168,177p' template/pi/agents/master-planner.md | shasum -a 256`
still yields `fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f`;
if it does not, the file has moved since planning and the implementer must
re-locate the block by its content, never by the line numbers. Advances
TPL-001.

### `template/pi/agents/master-planner.md`

Replace lines 168-177 with the single line
`{{@../../shared/artifact-editing-discipline.md}}`. Line 164
(`## Editing master plan markdown`), line 166 (`Before editing an existing
master plan document:`), the blank line 167 above the block, and the blank line
178 below it are all unchanged. File goes from 205 to 196 lines.

### `template/pi/agents/seam-planner.md`

Same replacement at lines 152-161. Heading `## Editing seam plan markdown`,
lead-in `Before editing an existing seam plan document:`, and both bounding
blank lines unchanged. File goes from 195 to 186 lines.

### `template/pi/agents/seam-reporter.md`

Same replacement at lines 97-106. Heading `## Editing seam report markdown`,
lead-in `Before editing an existing seam report document:`, and both bounding
blank lines unchanged. File goes from 132 to 123 lines.

### `build/pi/agents/*.md` (regenerated, not edited)

`build.sh` does `rm -rf "$OUT_DIR"` and re-renders all eighteen agents, so
every built file is rewritten on disk with a fresh mtime. Content is unchanged
for all eighteen, so git reports no modification to `build/`. Never hand-edit
these, per `AGENTS.md`. The mtime churn is expected and harmless downstream:
`agent_stale` compares mtimes, so a project's next `seams build` re-bakes all
agents and writes identical bytes.

### `manifest.txt` and `checksums.txt` (regenerated)

`manifest.txt` gains exactly one line,
`template/shared/artifact-editing-discipline.md`, at line 64 under `LC_ALL=C`
ordering, going from 81 to 82 lines. `checksums.txt` gains the matching row at
the same position and changes exactly three existing digests: the rows for
`template/pi/agents/master-planner.md`, `template/pi/agents/seam-planner.md`,
and `template/pi/agents/seam-reporter.md` at lines 48, 54, and 56. Every
`build/pi/agents/*` row is unchanged.

### `tests/seams-install-scenarios.sh`

Two additions, no restructuring and no change to existing assertions.

Insertion point 1 — inside scenario 1, after the existing
`diff -q "$HOME_DIR/VERSION" "$ROOT/VERSION"` assertion. Assert that
`$HOME_DIR/template/shared/artifact-editing-discipline.md` exists, that it is
byte-identical to the checkout's copy, and that
`$HOME_DIR/build/pi/agents/seam-planner.md` is byte-identical to the checkout's
copy. This proves the remote path downloads and verifies the new file rather
than skipping it.

Insertion point 2 — at the end of scenario 4, after the existing "editing the
clone must not affect the installed snapshot" assertion. Assert four things.
First, `$LOCAL_HOME/template/shared/artifact-editing-discipline.md` is a regular
file and not a symlink, matching the existing `[[ -L ... ]] && fail` idiom.
Second, the partial's bytes are contained in each of
`$LOCAL_HOME/build/pi/agents/{master-planner,seam-planner,seam-reporter}.md`,
which is the shipped-partial-versus-built-agent agreement criterion 5 asks for;
`tests/seams-slot-scenarios.sh:366-367` is the existing precedent for pairing a
source-partial assertion with its generated-agent twin. Third, the local-clone
install's three built agents are byte-identical to the remote install's copies
under `$HOME_DIR`, which proves the two independent snapshots agree. Fourth,
project-config rendering is identical from both installs: run

```
bash "$LOCAL_HOME/bin/seams.sh" --no-log render \
  "$LOCAL_HOME/build/pi/agents/seam-planner.md" --config "$LOCAL_HOME/template/config"
```

and the same command against `$HOME_DIR`, and require the two outputs to be
identical. Scenario 4 mutates `$CLONE/bin/seams.sh` before this point, so these
assertions must read from `$LOCAL_HOME` and `$HOME_DIR`, never from `$CLONE`.

Assertion mechanics — helper choice, temp-file handling, loop shape — are the
implementer's.

## Production Deploy Safety

No deploy surface. The seam lands as one commit on a fresh branch cut from
`origin/main`, with a PR targeting `main`, per the default in **Branching
Strategy**. The one distribution-safety condition is that source, regenerated
`build/`, `manifest.txt`, and `checksums.txt` land together: a commit carrying
the source edit without the regenerated manifest ships a `build/` referencing a
partial that remote installs were never told to download.

## Test Plan

Tests to add or update:

- `tests/seams-install-scenarios.sh`, scenario 1 — remote install ships the new
  partial and the built agents byte-identically. Expected: pass.
- `tests/seams-install-scenarios.sh`, scenario 4 — local-clone install copies
  the partial as a real file, its content agrees with all three built agents,
  the two installs' built agents match each other, and both render project
  config identically. Expected: pass.

No other suite changes. `tests/seams-template-guard-scenarios.sh` picks up the
new file automatically through its `run_guard template build` scan and needs no
new anchor row, because the ten rule lines match none of its five patterns.
`tests/expected/*` fixtures are untouched.

Verification commands, in order:

```
sed -n '168,177p' template/pi/agents/master-planner.md | shasum -a 256   # pre-change block check
./install.sh                                                            # regenerate build/, manifest.txt, checksums.txt
git status --porcelain -- build/                                         # must print nothing
shasum -a 256 build/pi/agents/master-planner.md build/pi/agents/seam-planner.md build/pi/agents/seam-reporter.md
grep -c '{{@config/' build/pi/agents/seam-planner.md                     # must print 3
grep -rn 'artifact-editing-discipline' build/                            # must print nothing
git diff --numstat -- manifest.txt checksums.txt
git add -A && git status --porcelain                                     # partial must be tracked before the suites run
bash tests/seams-install-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/run-all-scenarios.sh
```

Expected results: the three `shasum` lines equal the digests pinned in Design
Decisions; `manifest.txt` shows `1 0`; `checksums.txt` shows `4 3`;
`bash tests/run-all-scenarios.sh` exits 0 with every suite at exit 0. Staging
before running the suites is not optional — `tests/seams-install-scenarios.sh`
builds its clone fixture from `git ls-files`, so an untracked partial makes
`build.sh` inside that clone die on `file not found`.

Slow-path verification is not recommended. The full scenario sweep is the
broadest suite this repository has, and no runtime behavior changes.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Partial written with a leading blank line, trailing blank line, or a heading | Built agents drift by whitespace; acceptance criteria 1 and 2 both fail | Agent may decide | Addressed — framing pinned in Design Decisions, caught by the pinned digests |
| Block retyped rather than extracted, losing the em dashes or the `1–2` en dash | Byte drift invisible in a rendered diff view | Agent may decide | Addressed — extraction mandated, block sha256 pinned pre and post |
| Implementer runs `./build.sh` instead of `./install.sh` | `manifest.txt` and `checksums.txt` stale; every remote install fails on `no checksum entry` or a 404 | Agent must check instructions | Addressed — `AGENTS.md` path pinned, `git diff --numstat` on both files is a required check |
| New partial left untracked when the suites run | `tests/seams-install-scenarios.sh` scenario 4 fails inside its clone with `file not found` from `render_die` | Agent may decide | Addressed — staging step is an explicit verification line |
| Marker path mistyped as a well-formed but nonexistent path | `render_die` aborts `build.sh` under `set -euo pipefail` | Agent may decide | Addressed — fails loudly, cannot ship silently |
| A later seam adds role-specific wording to the shared partial | All three agents drift silently in one edit | Agent must check instructions | Addressed — the new scenario-4 assertion requires the partial's bytes to appear in all three built agents |
