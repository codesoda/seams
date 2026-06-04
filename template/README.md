# SEAMS (dispatch)

SEAMS — **S**upervised **E**ngineering via **A**dversarial **M**odel **S**teps —
ships a GitHub issue as a sequence of the smallest reviewable commits, each one
planned, adversarially reviewed, implemented, verified, reported, re-reviewed, and
committed by a small team of role-specialised agents.

## Run it

```bash
bash .seams/seams.sh          # start or continue a session (loops to completion)
bash .seams/seams.sh --once   # advance exactly one stage, then stop
bash .seams/seams.sh --setup-only   # bootstrap .env.seams + config, don't run
```

On first run it prompts for the GitHub issue/PR (a number, `#582`, `GH-582`, or a
`github.com/.../issues/582` URL — all normalize to `GH-582`) and a branch prefix,
writes `.seams/.env.seams`, ensures the dispatch broker is up, then loops.

Works from the main checkout or a linked worktree. In a worktree it symlinks the
shared layer (`prompts`, `config`, `dispatch.config.toml`, `reconstruct-state.sh`,
`seams.sh`, `README.md`) back to the main checkout and keeps `.env.seams`, the
rendered `dispatch-worktree.config.toml`, and `GH-*/` artifacts worktree-local.

## How it works

`seams.sh` owns the **outer loop**. Each iteration it runs
`reconstruct-state.sh` to compute a `phase:`, then launches a **fresh** coordinator
(interactive `claude`) that advances **one** stage and exits:

| phase | what the coordinator does |
|-------|---------------------------|
| `needs_source_plan` | runs the source-plan phase (`source_planner` + `source_plan_reviewer`), opens it in `/discuss`, records `SEAMS_PLAN` |
| `seams_in_progress` | carves and ships **one** seam: plan → review → implement → verify → report → review → commit → PR |
| `finished` | `SEAMS_DONE=1` is set; nothing left to do |

The coordinator is the only agent you talk to. It starts each specialist
**on demand** with `dispatch agent start <name>` and stops it when its phase
converges — no idle daemons. Multi-model by design: Claude plans / coordinates /
verifies / drives GitHub; Codex reviews / implements / reports.

**Tier gates:** Tier 1/2 proceed on reviewer approval; **Tier 3** requires explicit
human approval (via `/discuss`) before implementation and before commit.

## Where things live

- **`seams.sh`** — the loop driver (this is the entrypoint).
- **`reconstruct-state.sh`** — lean read-only state packet (`phase:` + identifying
  config only). The loop reads `phase:`; the coordinator reads it then pulls any
  detail (git, artifact front matter) on demand.
- **`dispatch.config.toml`** — the 11 agents (all `launch = false`); adapter / model
  / lifecycle per role.
- **`config/_*.md`** — project gating rules: `_tiers.md`, `_review.md`,
  `_ci-review.md`, `_branching.md`, `_verification.md`.
- **`prompts/`** → symlink to `~/projects/seams/template/prompts` (shared, reusable):
  - `agents/*.md` — the role contracts (`coordinator`, `source-planner`,
    `seam-*`, …).
  - `shared/*.md` — `dispatch-core.md` (transport, read by every agent) +
    `dispatch-coordinator.md` (on-demand lifecycle + message routing, coordinator
    only), `front-matter.md` (the skimmable artifact index schema), the plan /
    report formats and templates, `source-plan-template.md`, `seams-process.md`.
- **`GH-<n>/`** — per-issue seam plans and reports (front matter first, body below).
- **`.env.seams`** — `SEAMS_ISSUE`, `SEAMS_BRANCH_PREFIX`, `SEAMS_PLAN`, and the
  `SEAMS_DONE=1` stop marker.

Everything under `.seams/` is gitignored — local tooling only.
