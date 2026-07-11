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
seams state     # lean state packet (phase + identifying config)
seams progress  # cross-seam rollup: shipped / in flight / anomalies / next
seams status    # basic setup/session status
seams cleanup   # remove finished session scaffolding (--force to override)
seams --version # version (+ clone SHA when run from a checkout)
```

Per-seam detail: `seams info <seam_id>`, `seams diff <seam_id|commit>`,
`seams matter <file>` (front matter). See **Context commands** below.

If `.seams/seams.toml` is missing, setup prompts for the GitHub issue/PR (a number,
`#582`, `GH-582`, or URL) or a no-ticket slug, plus a branch prefix. When no plan
exists yet, `seams.plan` is omitted and the first stage enters `needs_master_plan`:
the master planner writes a PRD-grade plan in `docs/plans/`, the master-plan
reviewer adversarially reviews it, and the coordinator records `seams.plan` before
seam carving begins.

On a fresh setup from a main checkout, setup offers an isolated **worktree**
(recommended; `--worktree-dir <dir>`, default `.worktrees`; `--no-worktree` to
skip) and re-roots into it. If `--config <dir>` is given — or `docs/seams_config`
is detected — setup links that dir's project gating config and runs its optional
`setup-hook.sh` last for project provisioning (DB, build warmup); a hook failure
fails setup. Works from the main checkout or a linked worktree.

## How it works

`seams run` launches the **coordinator** as the main pi session — the only agent
you talk to. It is defined once as a pi-subagents agent in `.pi/agents/coordinator.md`;
`seams.sh` reads that file's front matter into pi flags (`--model`/`--thinking`/
`--tools`) and uses its body as the system prompt. The coordinator boots with
`seams state` + `seams progress` pre-run into its first message, then advances the
workflow:

| phase | what the coordinator does |
|-------|---------------------------|
| `needs_master_plan` / `needs_master_plan_*` | writes/reviews the master plan, records reviewer + `/discuss` receipts, then records `seams.plan` |
| `needs_seam_*_review` / `ready_to_*` | routes one seam through receipt-backed plan/report gates, implementation, verification, commit, and PR |
| `blocked_human_review` | stops after a failed/cancelled `/discuss`; one diagnostic retry maximum, then asks the user |
| `seams_in_progress` | no artifact is currently gated; carve the next smallest seam |
| `finished` | `seams.done = true` is set; nothing left to do |

The coordinator spawns each specialist on demand with the **`Agent` tool** from the
[`pi-subagents`](https://github.com/codesoda/pi-subagents) extension (installed by
`seams setup`), briefs it with exactly what it needs, reads its returned result,
and re-invokes it across revision/fix rounds. Top-level specialists never talk to
each other or to you — their results flow through the coordinator. For bounded
discovery, planner and plan-reviewer definitions opt into child-safe nested
support agents with runtime-enforced allowlists; the coordinator does not route
or interpret that retrieval. Each specialist and support agent runs with
`persist_session: true` and no `session_dir` override, so its full transcript
lands in Pi's normal session store.

**Enforced gates:** approvals are digest-bound receipts in
`.seams/<issue>/gates/`, created only by `seams gate approve`. Reviewer receipts
are required for plans/reports; **Tier 3** also requires explicit completed
`/discuss` human receipts before implementation and commit. PR descriptions,
checkboxes, chat claims, and front-matter prose are never approval evidence. If
an artifact changes, its receipts become stale. Failed/cancelled `/discuss`
attempts are recorded with `seams gate fail` and remain blocked in `seams state`.

## Where things live

Everything under `.seams/` is local tooling (gitignored); the specialist agents
live under `.pi/agents/`.

- **`.pi/agents/*.md`** — the pi-subagents specialist agents the coordinator
  spawns (`coordinator`, `master-planner`, `master-plan-reviewer`, `seam-planner`,
  `seam-plan-reviewer`, `seam-implementer`, `seam-verifier`, `seam-e2e-verifier`,
  `seam-reporter`, `seam-report-reviewer`, `seam-github`, plus the granular
  `support-file-finder`, `support-callsite-tracer`, `support-pattern-scout`,
  `support-test-scout`, and `support-claim-challenger`). Each carries its own front
  matter (model, thinking, tools, `persist_session`) and role contract.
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
- **`.seams/<issue>/gates/*.json`** — structured, canonical-path and SHA-256-bound
  approval receipts plus non-advancing human-review failure records.
- **`.seams/<issue>/`** — per-issue seam plans and reports (front matter first,
  body below).

## Context commands

The coordinator (and every specialist) reconstructs state from deterministic
commands instead of crawling files — meta and pointers, not file bodies:

- **`seams state`** — lean read-only state packet (`phase:` + identifying config),
  derived purely from `seams.toml` + git.
- **`seams progress`** — cross-seam rollup: shipped / in flight / ⚠ anomalies / next.
- **`seams info <seam_id>`** — one seam: plan+report front-matter meta, file links,
  and a diffstat.
- **`seams diff <seam_id|commit>`** — one seam's full diff (or any git ref).
- **`seams matter <file>`** — an artifact's front matter (`--fields`, `--all`, `--json`).
- **`seams ask --agent <type> "<q>"`** — logged context-request fallback that points
  to the right artifact.
- **`seams cleanup`** — removes the SEAMS-owned `.pi/agents` links and `.seams/`.
  Refuses an unfinished session unless `--force`. Leaves databases and the
  pi-subagents extension entry untouched.

Top-level invocations are logged to `.seams/commands.jsonl` (tag the caller with
`--agent <type>`).
