# SEAMS

SEAMS — **S**upervised **E**ngineering via **A**dversarial **M**odel **S**teps —
ships a GitHub issue as a sequence of the smallest reviewable commits, each one
planned, adversarially reviewed, implemented, verified, reported, re-reviewed, and
committed by a small team of role-specialised agents.

## Run it

```bash
seams setup     # one-time: wire .seams/ + .pi/agents into this checkout
seams           # same as `seams run` — start/resume the coordinator
seams run       # launch the coordinator pi session
seams state     # print the lean state packet (phase + identifying config)
seams status    # show basic setup/session status
seams cleanup   # remove finished session scaffolding (--force to override)
```

If `.seams/seams.toml` is missing, setup prompts for the GitHub issue/PR (a number,
`#582`, `GH-582`, or URL) or a no-ticket slug, plus a branch prefix. When no plan
exists yet, `seams.plan` is omitted and the first stage enters `needs_master_plan`:
the master planner writes a PRD-grade plan in `docs/plans/`, the master-plan
reviewer adversarially reviews it, and the coordinator records `seams.plan` before
seam carving begins.

Works from the main checkout or a linked worktree.

## How it works

`seams run` launches the **coordinator** as the main pi session — the only agent
you talk to. It is defined once as a pi-subagents agent in `.pi/agents/coordinator.md`;
`seams.sh` reads that file's front matter into pi flags (`--model`/`--thinking`/
`--tools`) and uses its body as the system prompt. The coordinator runs
`seams state` to find the phase, then advances the workflow:

| phase | what the coordinator does |
|-------|---------------------------|
| `needs_master_plan` | runs the master-plan phase (`master-planner` + `master-plan-reviewer`), opens it in `/discuss`, records `seams.plan` |
| `seams_in_progress` | carves and ships **one** seam: plan → review → implement → verify → report → review → commit → PR |
| `finished` | `seams.done = true` is set; nothing left to do |

The coordinator spawns each specialist on demand with the **`Agent` tool** from the
[`pi-subagents`](https://github.com/codesoda/pi-subagents) extension (installed by
`seams setup`), briefs it with exactly what it needs, reads its returned result,
and re-invokes it across revision/fix rounds. Subagents never talk to each other or
to you — every message flows through the coordinator. Each runs with
`persist_session: true`, so its full transcript lands in pi's session store.

**Tier gates:** Tier 1/2 proceed on reviewer approval; **Tier 3** requires explicit
human approval (via `/discuss`) before implementation and before commit.

## Where things live

Everything under `.seams/` is local tooling (gitignored); the specialist agents
live under `.pi/agents/`.

- **`.pi/agents/*.md`** — the pi-subagents specialist agents the coordinator
  spawns (`coordinator`, `master-planner`, `master-plan-reviewer`, `seam-planner`,
  `seam-plan-reviewer`, `seam-implementer`, `seam-verifier`, `seam-e2e-verifier`,
  `seam-reporter`, `seam-report-reviewer`, `seam-github`). Each carries its own
  front matter (model, thinking, tools, `persist_session`) and role contract.
- **`.seams/seams.toml`** — `[seams] issue`, `branch_prefix`, optional `plan`, and
  the `done = true` stop marker. The single source of truth for `seams state`.
- **`.seams/config/_*.md`** — project gating rules: `_tiers.md`, `_review.md`,
  `_ci-review.md`, `_branching.md`, `_verification.md`. Linked from the template
  (overridable per project) and **baked into the agents** at `seams build` time.
- **shared methodology docs** (`template/shared/*.md` — `seams-process.md`,
  `quality-standards.md`, `front-matter.md`, the plan/report formats/templates,
  `writing-style.md`, `boundary-drift.md`) are **inlined into the agents** by the
  dist build, so there is no `.seams/prompts` link — each `.pi/agents/*.md` is
  self-contained.
- **`.seams/<issue>/`** — per-issue seam plans and reports (front matter first,
  body below).

## Commands that drive state

- **`seams state`** — lean read-only state packet (`phase:` + identifying config),
  derived purely from `seams.toml` + git. The coordinator reads it, then pulls any
  detail (git, artifact front matter) on demand.
- **`seams cleanup`** — removes the SEAMS-owned `.pi/agents` links and `.seams/`.
  Refuses an unfinished session unless `--force`. Leaves databases and the
  pi-subagents extension entry untouched.
