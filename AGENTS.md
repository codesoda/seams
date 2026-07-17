# AGENTS.md

Orientation for agents working in this repo (the SEAMS distribution itself —
not a project that *uses* SEAMS).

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
