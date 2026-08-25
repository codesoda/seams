# AGENTS.md

Orientation for agents working in this repo (the SEAMS distribution itself —
not a project that *uses* SEAMS).

## Bake-offs live under `tools/bakeoff/`

If you are designing, running, judging, analysing or recording a bake-off,
**read `tools/bakeoff/AGENTS.md` and `tools/bakeoff/README.md` in full before
your first write.** Pi loads context files at startup from the repo root and
upwards only, so `tools/bakeoff/AGENTS.md` is *not* in your context unless you
open it (or run an extension such as `pi-subdir-context`). Assume you have not
seen it.

Two rules from that file, restated here because both have been violated and
both were expensive:

- **Judge outputs must be model output.** Never write, patch, post-process or
  "repair" a file in `results/judges/` with a script. A judge that will not
  return valid structured output produces a *failed run*, not a file.
- **Everything an experiment produces stays inside
  `tools/bakeoff/bakeoffs/<experiment>/`** — helper scripts, prompt dumps and
  intermediate JSON included. Never at the repo root, never in `tools/`.

## Editing agent prompts: `template/` is source, `build/` is generated

**Never hand-edit `build/`.** It is compiled output. Edit the sources under
`template/` and rebuild.

The prompt pipeline has three layers:

- **`template/pi/agents/*.md`** — source agent prompts. They pull in shared and
  per-project material with `{{@...}}` include directives, e.g.
  `{{@../../shared/stacked-pr-format.md}}` and `{{@config/_ci-review.md}}`.
- **`template/shared/*.md`** — shared partials (the PR standard, context
  commands, writing style, templates, …). These are **inlined** into `build/`
  at build time.
- **`template/config/*.md`** — per-project config partials (branching, CI/review
  tools, tiers, …). References written as `{{@config/...}}` are **left as
  markers** in `build/` and rendered later, per project, by `seams build`.

Outputs:

- **`build/pi/agents/*.md`** — committed, shared-rendered output. This is what
  ships via the curl install, so it must be regenerated whenever any
  `template/` source it depends on changes. `./build.sh` renders it; but run
  **`./install.sh`** (below), which calls `build.sh` **and** regenerates
  `manifest.txt`, the file the curl/remote install reads to know which files to
  download. Editing sources without updating `manifest.txt` means remote
  installs miss the change.
- **`.pi/agents/*.md`** — a *local, gitignored* per-project install produced by
  `seams build` (bakes in `template/config/*`). Not part of the shipped
  artifact; don't treat it as source of truth.

### Workflow when you change an agent prompt, a shared partial, or a config partial

1. Edit the relevant file(s) under `template/` (never `build/`).
2. Run **`./install.sh`** (local mode re-renders `build/` via `build.sh` and
   regenerates `manifest.txt` **and** `checksums.txt`, which remote installs
   use to verify their downloads). Running `./build.sh` alone re-renders
   `build/` but leaves `manifest.txt`/`checksums.txt` stale — prefer
   `./install.sh`.
3. Commit the `template/` change **and** the regenerated `build/` output
   **and** `manifest.txt` **and** `checksums.txt` together, so the shipped
   artifact stays in sync with source.

Because shared partials are inlined, a one-line edit to e.g.
`template/shared/stacked-pr-format.md` changes several files under `build/`.
That's expected — `./install.sh` handles the fan-out; don't edit those `build/`
files by hand.

If the doc you edited is a human-facing standard duplicated under `docs/` (e.g.
`docs/naming-and-describing-stacked-prs.md` mirrors
`template/shared/stacked-pr-format.md`), update both so the prose reviewers read
matches the partial agents follow.

### Testing a build without replacing the live install

`./install.sh` regenerates `build/`/`manifest.txt`/`checksums.txt` **and, as a
side effect, installs to `~/.seams`** (command shim in `~/.local/bin`). Running
it from a branch, worktree, or agent therefore replaces the user's live install
— and `~/.seams/.previous` keeps only **one** prior generation, so repeated
runs (e.g. parallel agents each running step 2 above) silently destroy the
rollback copy. Both destinations are env-overridable:

```bash
# Regenerate build/ + manifest.txt + checksums.txt WITHOUT touching ~/.seams:
SEAMS_HOME=/tmp/seams-throwaway SEAMS_BIN_DIR=/tmp/seams-throwaway/bin ./install.sh

# Install a branch build side by side and run it against a project explicitly:
SEAMS_HOME=~/.seams-branchtest SEAMS_BIN_DIR=~/.seams-branchtest/bin ./install.sh
SEAMS_HOME=~/.seams-branchtest ~/.seams-branchtest/bin/seams <args>
```

Rules of thumb:

- Agents and CI must **always** override `SEAMS_HOME`/`SEAMS_BIN_DIR` when they
  run `./install.sh`; only a human deliberately updating their machine installs
  to the real `~/.seams`.
- The scenario suites under `tests/` don't need an install at all — they run
  the repo's `bin/seams.sh` directly and are hermetic (`SEAMS_NO_DAEMON=1`).
- To restore the live install after an accidental clobber, run `./install.sh`
  from a clean checkout of the desired ref (use a temp worktree if your
  checkout is dirty): `git worktree add /tmp/restore --detach origin/main &&
  (cd /tmp/restore && ./install.sh) && git worktree remove /tmp/restore`.

## Versioning and releases

The `VERSION` file is the single source of truth (`seams --version` reads it;
the usage log stamps it). Tags are `vX.Y.Z` (annotated) — legacy tags `0.2`
and `0.3` predate this convention; leave them as-is.

Cutting a release is **one commit** that carries all of, together:

1. Bump `VERSION` (semver: new user-facing capability → minor; fixes only →
   patch).
2. Move the `[Unreleased]` changelog content into a dated `[X.Y.Z]` section in
   `CHANGELOG.md` and update the compare links at the bottom.
3. Run `./install.sh` so `checksums.txt` reflects the new `VERSION` file
   (VERSION ships in the install manifest — a stale checksum breaks remote
   installs).

Then tag that commit `vX.Y.Z` and push with the tag. Never tag without
bumping `VERSION` + changelog in the same commit — tags 0.2/0.3 did exactly
that, the file sat at 0.1.0, and a later release was mislabeled as a result
(corrected in `6d5c2c5`).
