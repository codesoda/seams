# SEAMS

SEAMS — **S**upervised **E**ngineering via **A**dversarial **M**odel **S**teps —
ships a GitHub issue as a sequence of coherent approval outcomes, each one
planned, adversarially reviewed, implemented, verified, reported, re-reviewed, and
committed by a small team of role-specialised agents. Each seam is the largest
coherent slice that still reviews as one cumulative diff; ordered commits within
that outcome use commit slots.

## Run it

```bash
seams <issue-url>   # GitHub issue intake: fetch, surface blockers, confirm once, provision
seams <pr-url>      # PR continuation: resume/adopt its local worktree, or discover
seams "<question>"  # spike session: draft plan stub + burn-up research seams
seams <other-url>   # catch-all intake: scaffold a session with an intake note
seams               # in a session: resume, zero prompts — else first-use prompt
seams run           # launch the coordinator pi session
seams hint "text"   # durable steering hint, injected at every coordinator start
seams state         # phase + durable restart stage + next action
seams progress      # cross-seam rollup: shipped / in flight / anomalies / next
seams tools         # PATH-only snapshot of SEAMS + configured helpers (--json)
seams tool add NAME # idempotently opt in one optional helper
seams handoff       # focused live PR range proof/status (only at stage: handoff)
seams status        # basic setup/session status
seams cleanup       # pick worktree sessions, or remove the current one (--force to override)
seams setup         # scripted setup — escape hatch for scripts/CI
seams --version     # version (+ clone SHA when run from a checkout)
```

Per-seam detail: `seams info <seam_id>`, `seams diff <seam_id|commit>`,
`seams matter <file>` (front matter). See **Context commands** below.

If `.seams/seams.toml` is missing, setup prompts for the GitHub issue/PR (a number,
`#582`, `GH-582`, or URL) or a no-ticket slug, plus a branch prefix. When no plan
exists yet, `seams.plan` is omitted and the first stage enters `needs_master_plan`:
the master planner writes a PRD-grade plan in `docs/plans/`, the coordinator
records its path immediately (`seams set plan`), and reviewer plus `/discuss`
human approval records must be in the ledger before seam carving begins.

The tool registry has one baseline required capability, the `seams` CLI itself;
every project helper is opt-in:

```toml
[tools]
required = ["seams", "gh"]
optional = ["discuss", "inspect"]
```

Setup seeds `seams` first so coordinators pass that availability nudge to every
specialist. Names are validated executable basenames. `seams tools [--json]` performs only
validated PATH lookup: `available` proves an external executable resolved, not
that it is authenticated, current, online, or operational. Missing optional
tools do not fail; missing required tools print the complete packet and exit 1.
`seams tool add <name>` idempotently adds an optional helper and is safe in setup
or session hooks. A selected custom config's `seams.toml` contributes only its
`[tools]` declarations; setup preserves existing session additions and merges
explicit `--config` and accepted `docs/seams_config` identically.

On a fresh setup from a main checkout, setup offers an isolated **worktree**
(recommended; `--worktree-dir <dir>`, default `.worktrees`; `--no-worktree` to
skip) and re-roots into it. If `--config <dir>` is given — or `docs/seams_config`
is detected — setup links that dir's project gating config and runs its optional
`setup-hook.sh` last for project provisioning (DB, build warmup). The hook runs
under `bash -e -o pipefail`: any failing command inside it fails setup, so a
hook cannot swallow a mid-script failure and still report success. Works from
the main checkout or a linked worktree.

## How it works

`seams run` launches the **coordinator** as the main pi session — the only agent
you talk to. It is defined once as a pi-subagents agent in `.pi/agents/coordinator.md`;
`seams.sh` reads that file's front matter into pi flags (`--model`/`--thinking`/
`--tools`) and uses its body as the system prompt. The coordinator boots with
`seams state`, `seams progress`, and the compact `seams tools` snapshot pre-run
into its first message. It trusts and reuses that snapshot until tool config or
PATH changes. Only when the initial durable stage is `handoff`, one separate
`seams handoff` text packet is appended after tools (including its fail-closed
output on exit 1). It then advances the workflow:

| phase | what the coordinator does |
|-------|---------------------------|
| `needs_master_plan` | runs the master-plan phase (`master-planner` + `master-plan-reviewer`), opens it in `/discuss`, records `seams.plan` |
| `plan_draft` | (spike-first sessions) burn-up mode: opens question-scoped research reports, accretes proposed items into the draft plan; exits by submitting the draft for review — or by `done = true` with the findings as the deliverable |
| `seams_in_progress` | carves and ships **one** seam: plan → review → implement → verify → report → review → commit → PR |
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

**Tier gates:** Tier 1/2 proceed on reviewer approval; **Tier 3** requires explicit
human approval (via `/discuss`) before implementation and before the final commit
and any publication (push or PR). These and the later implementation, commit, and handoff boundaries are persisted as
digest-bound records with `seams record <artifact> --outcome <value> --source
<structured-evidence>` — written by whoever owns the evidence; a restart follows
`seams state`'s `stage:` instead of repeating completed work.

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
- **`.pi/workflows/saved/*.json`** — the canonical saved seam workflows
  (`seam-t1`, `seam-t2`) SEAMS ships for pi-dynamic-workflows: deterministic
  seam executors that bind to the same specialist agents via `agentType`,
  record through the seams CLI, fast-forward against the ledger on relaunch,
  and end at human gates with a structured payload. Installed (and orphan-
  pruned) alongside `.pi/agents/` by `seams setup` / `seams build`.
- **`.seams/seams.toml`** — `[seams]` issue, `branch_prefix`, optional `plan`,
  optional `workflow = "spike-first"` marker, user-authored `hints` (managed by
  `seams hint`; injected as `<user-message>` tags at every coordinator start),
  and the `done = true` stop marker; optional top-level `[tools]` contains the
  ordered required/optional PATH registry. The single source of truth for
  `seams state` and tool declarations (availability itself is never durable).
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

## Context commands

The coordinator (and every specialist) reconstructs state from deterministic
commands instead of crawling files — meta and pointers, not file bodies:

- **`seams state`** — lean read-only state packet (`phase:`, durable `stage:`,
  next action, the exact legal record commands, and identifying config), derived
  from `seams.toml` plus the records ledger. `--expect <stage>` asserts a stage
  for scripts.
- **`seams tools [--json]`** — read-only `seams.tools.v1` PATH snapshot for the
  configured registry. It invokes no configured command and performs no auth,
  version, package-manager, service, or network check.
- **`seams handoff [--json]`** — focused, read-only live PR resolver used only
  at `stage: handoff`. It proves the ledger's full recorded commit belongs to a
  PR's immutable head/base range and routes publication, seam watch, base
  recording, merged reconciliation, or fail-closed repair. It never selects by
  checkout branch, scans older hidden handoffs, polls CI, or adds volatile
  GitHub data to state/progress. It remains separate from tool availability.
- **`seams record <artifact> --outcome <value> --source <evidence>`** — the one
  mutating durable-state command: validated, digest-bound, append-only; rejects
  any outcome/source not legal at the current stage and prints the ones that are.
  Never hand-edit workflow state.
- **`seams progress`** — cross-seam rollup: shipped / in flight / ⚠ anomalies / next.
- **`seams info <seam_id>`** — one seam: plan+report front-matter meta, file links,
  and a diffstat.
- **`seams diff <seam_id|commit>`** — one seam's full diff (or any git ref).
- **`seams matter <file>`** — an artifact's front matter (`--fields`, `--all`, `--json`).
- **`seams ask --agent <type> "<q>"`** — logged context-request fallback that points
  to the right artifact.
- **`seams cleanup`** — from the main checkout, interactively selects registered
  worktree sessions; from a named worktree (or inside one), it removes the
  SEAMS-owned `.pi/agents` links and `.seams/`. Refuses an unfinished session
  unless `--force`. Leaves databases and the pi-subagents extension entry
  untouched.

Top-level invocations are logged to `.seams/commands.jsonl` with their exit
code, wall-clock `duration_ms`, and the seams version+SHA, so sessions can be
measured, not just replayed. Tag the caller with `--agent <type>` (or export
`SEAMS_AGENT=<type>` once per session).
