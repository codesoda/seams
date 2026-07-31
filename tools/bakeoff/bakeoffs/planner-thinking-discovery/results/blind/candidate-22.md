---
artifact: seam_plan
issue: SEAMS-TPL-001
seam_id: "0001"
title: "Single-source the artifact-editing discipline"
tier: 2
tier_rationale: "Tier 2 because this is a mechanical no-behavior-change source move whose delivered agent bytes are unchanged, per **Approval Tiers**."
checklist_ids: ["TPL-001"]
branch: "feat/seams-tpl-001-artifact-editing-discipline"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-template-deduplication.md
description: "The five-rule artifact-editing checklist is copied verbatim into three agent sources, so any change to the discipline must be applied three times or silently drift. This seam extracts it to one shipped shared partial without changing a single byte of any delivered agent prompt."
summary: "Extract the duplicated five-rule editing checklist into template/shared/artifact-editing-discipline.md and include it from the master planner, seam planner, and seam reporter."
key_points:
  - "The partial holds exactly source lines 168-177 of template/pi/agents/master-planner.md; role headings and intro sentences stay in the three sources."
  - "Byte-identity proof is an empty `git status --porcelain -- build/` after `./install.sh`."
  - "Install scenarios gain snapshot and per-project-render assertions for the new partial."
depends_on: []
expected_files:
  - template/shared/artifact-editing-discipline.md
  - template/pi/agents/master-planner.md
  - template/pi/agents/seam-planner.md
  - template/pi/agents/seam-reporter.md
  - build/pi/agents/master-planner.md
  - build/pi/agents/seam-planner.md
  - build/pi/agents/seam-reporter.md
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

Three authoring agents carry the same five-rule checklist for editing an
existing plan or report document. Each copy is maintained by hand, so a wording
fix lands in one agent and rots in the other two.

This seam moves that checklist into one shared file the agents include, so the
rule set has a single owner. Nothing an agent reads changes: the prompts
delivered after the build are byte-for-byte what they are today. Nobody using
SEAMS observes any difference; the only user-visible effect is that one extra
small file ships in the install payload.

## Discovery Summary

The duplicated block is ten lines, and the three copies are already
byte-identical: `sed -n '168,177p' template/pi/agents/master-planner.md`,
`sed -n '152,161p' template/pi/agents/seam-planner.md`, and
`sed -n '97,106p' template/pi/agents/seam-reporter.md` each hash to
`fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f`. No fourth
copy exists: `grep -rl 'Keep \`oldText\` anchors small and unique'` matches only
those three sources, their three `build/` outputs, and the gitignored
`.pi/agents/` bake.

What differs per role is only the heading and the one-line lead-in:
`## Editing master plan markdown` / `Before editing an existing master plan
document:`, and the seam-plan and seam-report equivalents. In all three files
the block sits between a blank line and a blank line, followed by
`## What You Do Not Do`.

The renderer makes an include-only line disappear cleanly. `render_file` in
`bin/seams.sh` emits each included line with `printf '%s\n'` and then skips the
host line entirely when the include consumed it
(`if [[ "$did_include" == 1 && -z "$rest" ]]; then continue; fi`). So a partial
whose bytes equal the extracted block, included from a line containing nothing
else, reproduces the original bytes exactly. `{{@../../shared/how-you-run.md}}`
at `template/pi/agents/master-planner.md:53` is the existing precedent for a
mid-body include under a role-owned heading.

The renderer has no parameter or substitution mechanism — it resolves a path and
inlines a file, nothing more. A partial therefore cannot carry a per-role
heading.

Manifest and checksum plumbing needs no code change. `bin/gen-manifest.sh` ends
with `find template build -type f ... | LC_ALL=C sort`, so a new file under
`template/shared/` is picked up automatically; `gen_checksums` in `install.sh`
hashes whatever the manifest names.

`tests/seams-template-guard-scenarios.sh` scans the roots `template build`
recursively, so the new partial is covered with no fixture edit.

`template/README.md:98` names shared partials by example, not exhaustively — it
omits `context-commands.md`, `how-you-run.md`, `research-mode.md`,
`seam-scope-format.md`, `stacked-pr-format.md`, `support-agent-contract.md`, and
`support-delegation.md`. It is not an inventory that must be updated.

## Seam Boundary

- **Smallest slice now**: create `template/shared/artifact-editing-discipline.md`,
  replace the ten duplicated lines in the three agent sources with an include,
  regenerate `build/` + `manifest.txt` + `checksums.txt` via `./install.sh`, and
  extend `tests/seams-install-scenarios.sh`. One commit.
- **Checklist coverage**: TPL-001 in full.
- **Explicit non-scope**: every other duplicated block in `template/`; the
  wording of the five rules; the renderer; `bin/gen-manifest.sh`; `install.sh`;
  `template/README.md`; any agent other than the master planner, seam planner,
  and seam reporter.
- **Why this is not smaller**: source, generated output, manifest, and checksums
  must land together or the repository is internally inconsistent —
  `AGENTS.md` requires them in one commit, and a checkout with an updated
  `template/` and a stale `manifest.txt` ships a remote install that never
  downloads the new partial.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 2, "Mechanical code moves with no
  behavior change". The delivered artifact is the set of `build/pi/agents/*.md`
  files, and the acceptance criterion is that they are byte-identical.
- **Gate impact**: plan reviewer approval starts implementation; report reviewer
  approval permits the commit. No human `/discuss` gate.
- **Risk alignment**: every risk below is a byte-drift risk detected by one
  deterministic diff, and the risk matrix carries no open row. Nothing here
  touches CLI, renderer, or installer behavior, so the tier is not held up by
  bundling.

## Design Decisions

**What the partial contains.**
Options considered: (a) the whole section including the heading and lead-in,
with per-role text supplied somehow; (b) three partials, one per role; (c) only
the ten numbered-rule lines, included under each role's existing heading and
lead-in.
Chosen: (c).
Option (a) is not implementable — `render_file` inlines a file verbatim and
supports no substitution, so a single partial cannot emit three different
headings. Option (b) stores the identical rule text three times under three
names, which is the duplication the checklist item exists to remove. Option (c)
is the only split that puts every byte that is common in exactly one place and
leaves every byte that differs where it already is, which is also what
acceptance criterion 1 requires.

**Exact block boundaries.**
Options considered: include the surrounding blank lines in the partial, or leave
them in the sources.
Chosen: leave them in the sources; the partial starts at `1. Write a short
checklist` and ends with the newline after `patching within it.`
A partial that began or ended with a blank line would render an extra blank line
adjacent to the blank lines already at `master-planner.md:167` and `:178`,
changing generated bytes. Keeping the partial to the exact extracted range also
lets the pinned digest below be checked against the pre-change sources
directly.

**Where the file lives and how it is referenced.**
`template/shared/artifact-editing-discipline.md` is fixed by the checklist item.
The include marker is `{{@../../shared/artifact-editing-discipline.md}}` — the
relative form every existing `template/pi/agents/*.md` include uses, resolved by
`render_file` against the including file's directory. An absolute or
`{{@config/...}}` form is wrong: the `config/` namespace is deliberately left
unexpanded by `build.sh` for per-project rendering, and this material is not
per-project.

**Regeneration path.**
Options considered: `./build.sh` alone, or `./install.sh`.
Chosen: `./install.sh` from the repository root.
`AGENTS.md` states that `build.sh` alone "re-renders `build/` but leaves
`manifest.txt`/`checksums.txt` stale". Local-clone mode of `install.sh` runs
`build.sh`, then `bin/gen-manifest.sh`, then `gen_checksums` — the three outputs
acceptance criterion 6 requires in one commit. `SEAMS_SKIP_ROUTER_BUILD=1` may
be prefixed when cargo is unavailable; it only skips the router binary build,
which is best-effort and produces no committed file.

**Test placement.**
Options considered: a new scenario suite, or extending
`tests/seams-install-scenarios.sh`.
Chosen: extend the existing suite.
That file already owns both required scenarios — remote install at its
"Happy path" block and local-clone install at its scenario 4 — including the
mirror, the `pi` stub, and the clone-drift snapshot check the new assertions
build on. A new suite would duplicate that harness, and `run-all-scenarios.sh`
globs `tests/seams-*-scenarios.sh` so both choices are discovered equally.

## Proposed Code Changes

### `template/shared/artifact-editing-discipline.md` (new)

Contains exactly this, and nothing else — no heading, no leading or trailing
blank line, one final newline. Reproduced verbatim because byte-exactness is
the safety property of this seam:

```markdown
1. Write a short checklist of the exact sections you will change and the
   acceptance criterion for each.
2. Re-read each target section immediately before editing — never edit from
   memory of an earlier read.
3. Keep `oldText` anchors small and unique (a heading plus 1–2 adjacent lines,
   not whole sections); batch disjoint changes into one edit call.
4. Stay within the checklist. If you discover more that needs changing, surface
   it to the coordinator/reviewer rather than expanding the edit silently.
5. If an edit fails twice on the same region, stop retrying — re-read the file
   and replace that full section wholesale instead of patching within it.
```

The em dashes in rules 2 and 5, the en dash in rule 3, and the backticks around
`oldText` are part of the content. Authoritative invariant:
`shasum -a 256 template/shared/artifact-editing-discipline.md` must print
`fcb54281197f5b6762ae6d86f097974b11ef58f418e362ea86fa6548958d9b9f`. Produce the
file by extracting the range rather than retyping it.

### `template/pi/agents/master-planner.md`

Replace lines 168-177 with the single line
`{{@../../shared/artifact-editing-discipline.md}}`. Line 164
(`## Editing master plan markdown`), line 166 (`Before editing an existing
master plan document:`), and the blank lines at 165, 167, and 178 are unchanged.
File goes from 205 to 196 lines. Advances TPL-001.

### `template/pi/agents/seam-planner.md`

Same replacement at lines 152-161, under `## Editing seam plan markdown` and
`Before editing an existing seam plan document:`. File goes from 195 to 186
lines. Advances TPL-001.

### `template/pi/agents/seam-reporter.md`

Same replacement at lines 97-106, under `## Editing seam report markdown` and
`Before editing an existing seam report document:`. File goes from 132 to 123
lines. Advances TPL-001.

The include line must contain no leading or trailing whitespace. A trailing
space leaves `rest` non-empty after expansion, `did_include` no longer short-
circuits, and the renderer emits an extra line.

### `build/pi/agents/master-planner.md`, `seam-planner.md`, `seam-reporter.md`

Regenerated, never hand-edited. Required state: unchanged content. `build.sh`
does `rm -rf "$OUT_DIR"` and re-renders all 18 agents, so all 18 files get new
mtimes; only content is asserted. Each of the three must still contain exactly
three `{{@config/...}}` markers and zero `{{@../../shared/` markers, unchanged
from today.

### `manifest.txt`

Regenerated. Expected diff: exactly one added line,
`template/shared/artifact-editing-discipline.md`, sorting ahead of
`template/shared/boundary-drift.md` under `LC_ALL=C sort`. No other line moves.

### `checksums.txt`

Regenerated. Expected diff: one added row for the new partial in the same sorted
position, and three changed hash rows for the three `template/pi/agents/*.md`
sources. All 18 `build/pi/agents/*.md` rows are unchanged, which is acceptance
criterion 4's real content.

### `tests/seams-install-scenarios.sh`

Extend two existing scenarios. Assertion targets only; scaffolding follows the
file's established `assert_file` / `diff -q` / `sha256_of` helpers.

Remote scenario 1, after the installed-`VERSION` check:

- `$HOME_DIR/template/shared/artifact-editing-discipline.md` exists, is a
  regular file, and is not a symlink.
- It is byte-equal to `$ROOT/template/shared/artifact-editing-discipline.md`.
- `$HOME_DIR/build/pi/agents/master-planner.md` is byte-equal to the `$ROOT`
  copy, and still holds three literal `{{@config/` markers — the marker-literal
  half of acceptance criterion 3, asserted on the shipped artifact.
- Rendering `$HOME_DIR/build/pi/agents/master-planner.md` through
  `$HOME_DIR/bin/seams.sh render ... --config $HOME_DIR/template/config` is
  byte-equal to the same render performed against the `$ROOT` copies, and the
  rendered output contains no `{{@` sequence.

Local-clone scenario 4, after the preserved-user-state check:

- The same three assertions against `$LOCAL_HOME`, plus the existing loop's
  "must not symlink" property extended to
  `template/shared/artifact-editing-discipline.md`.
- Cross-mode equality: `$LOCAL_HOME` and `$HOME_DIR` copies of both the partial
  and `build/pi/agents/master-planner.md` are byte-equal to each other.
- Snapshot independence, alongside the existing `bin/seams.sh` clone-drift
  check: appending to `$CLONE/template/shared/artifact-editing-discipline.md`
  must not change the digest of the installed copy. Do this after all other
  assertions on the clone, since scenario 4 is the last block in the file.

Scenario 4 copies the clone with `git ls-files`, so the new partial must be
`git add`ed before this suite passes.

## Production Deploy Safety

Independent branch cut from `origin/main`, single PR targeting `main`, per
**Branching Strategy**. Nothing is deployed. The shipped surface changes only by
gaining one file in the install payload; existing installs are unaffected until
their next `install.sh` run, and that run produces identical agent bytes.

## Test Plan

Pre-regeneration, to isolate a rendering error from a regeneration error:

```bash
for a in master-planner seam-planner seam-reporter; do
  bash bin/seams.sh --no-log render "template/pi/agents/$a.md" \
    | diff -u - "build/pi/agents/$a.md" || echo "DRIFT: $a"
done
```

All three diffs must be empty while `build/` is still the pre-change committed
output. This is the byte-identity proof of acceptance criterion 2, taken before
anything in `build/` is touched.

Then, per `AGENTS.md`:

```bash
./install.sh                       # or: SEAMS_SKIP_ROUTER_BUILD=1 ./install.sh
git status --porcelain -- build/   # must be empty
git diff --numstat -- manifest.txt checksums.txt   # 1 0 manifest.txt; 4 3 checksums.txt
git diff -- checksums.txt | grep 'build/pi/agents'  # must match nothing
```

`4 3` for `checksums.txt` is three rewritten source rows plus one added row.
`grep` matching nothing on the `build/` rows is acceptance criterion 4 stated as
a command.

Suites, all expected green with no fixture edits:

```bash
bash tests/seams-install-scenarios.sh
bash tests/seams-template-guard-scenarios.sh
bash tests/run-all-scenarios.sh
```

`seams-install-scenarios.sh` carries the new assertions;
`seams-template-guard-scenarios.sh` proves the new partial introduces no stale
process phrase, since it scans `template build` recursively; the full sweep
proves no unrelated suite regressed. `seams-record-scenarios.sh` iterates
`template/shared/*.md` for obsolete command vocabulary and will now include the
new file — expected to pass, since the extracted text names no `seams`
subcommand.

Slow-path verification is not recommended. The tests are shell scenarios with no
long-running path, and `run-all-scenarios.sh` is already the full sweep.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Partial gains a leading or trailing blank line | Generated agents drift by one blank line | Agent may decide | Addressed — `git status --porcelain -- build/` non-empty; digest check fails |
| Rules retyped instead of extracted, altering an em/en dash | Silent character-level drift in three shipped prompts | Agent may decide | Addressed — pinned sha256 on the partial |
| Include line carries trailing whitespace | Renderer emits an extra line into all three agents | Agent may decide | Addressed — pre-regeneration render diff |
| `./build.sh` run instead of `./install.sh` | Manifest and checksums stale; remote installs never fetch the partial | Agent must check instructions | Addressed — `AGENTS.md` workflow pinned; `git diff --numstat` gate |
| New partial not `git add`ed before testing | Local-clone scenario copies via `git ls-files` and installs an incomplete tree | Agent may decide | Addressed — named in the test plan |
| An unrelated `build/` agent changes | Regeneration was not byte-neutral | Agent must check instructions | Addressed — `git status --porcelain -- build/` covers all 18 |
