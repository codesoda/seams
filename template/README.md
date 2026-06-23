# SEAMS

SEAMS — **S**upervised **E**ngineering via **A**dversarial **M**odel **S**teps —
ships a GitHub issue as a sequence of the smallest reviewable commits, each one
planned, adversarially reviewed, implemented, verified, reported, re-reviewed, and
committed by a small team of role-specialised agents.

## Run it

```bash
./seams run              # compatibility run loop (loops to completion)
./seams run --once       # compatibility loop, advance exactly one stage
./seams run --pi-rpc     # experimental Pi RPC coordinator/workers runtime
./seams run --pi-rpc --monitor  # run Pi RPC runtime and serve monitor on :8384
./seams run --pi-rpc --script commands.txt  # scripted runtime commands for tests/replay
./seams status           # print the lean state packet
./seams monitor          # serve the SEAMS monitor web UI on :8384
./seams cleanup          # remove finished session scaffolding

# Legacy shims remain during migration:
./seams.sh
./.seams/cleanup.sh
```

The `/seams` skill normally creates `.seams/seams.toml` before this script runs. If no clear
plan/PRD already exists on the branch, `seams.plan` is intentionally omitted and the first loop
enters `needs_source_plan`: the source planner creates a PRD-grade plan in `docs/plans/`, the source
plan reviewer adversarially reviews it, and the coordinator records `seams.plan` before seam carving.
If setup is run directly without `seams.toml`, it prompts for the GitHub issue/PR (a number, `#582`,
`GH-582`, or URL) or a no-ticket slug, plus a branch prefix.

Works from the main checkout or a linked worktree. Setup symlinks the shared layer
(`prompts`, `config/*`, `reconstruct-state.sh`, `cleanup.sh`, `seams.sh`, `README.md`) back to the
SEAMS template and keeps `seams.toml`, the rendered `dispatch.config.toml`, and `GH-*/` artifacts
checkout-local.

## How it works

`seams.sh` owns the **outer loop**. Each iteration it runs
`reconstruct-state.sh` to compute a `phase:`, then launches a **fresh** coordinator
(interactive `claude`) that advances **one** stage and exits:

| phase | what the coordinator does |
|-------|---------------------------|
| `needs_source_plan` | runs the source-plan phase (`source_planner` + `source_plan_reviewer`), opens it in `/discuss`, records `seams.plan` |
| `seams_in_progress` | carves and ships **one** seam: plan → review → implement → verify → report → review → commit → PR |
| `finished` | `seams.done = true` is set; nothing left to do |

The coordinator is the only agent you talk to. In the compatibility runtime it
starts each specialist **on demand** with `dispatch agent start <name>` and stops
it when its phase converges — no idle daemons. The Rust `seams` binary also has a
Pi RPC runtime path modeled on Dispatch's registry/routing/event-log approach:
it registers workers on demand, records redacted runtime events, and directly
injects tasks into long-lived Pi RPC worker sessions instead of requiring workers
to run `dispatch listen`. Each Pi RPC subprocess is wrapped by `PiRpcSession`
(`src/pi_rpc.rs`), which owns spawn arguments, stdin JSONL commands, stdout event
parsing, abort/stop, logs, and registry state. The migration runtime also writes
SEAMS-native `.seams/agents.toml`, `.seams/workflow.toml`, and `.seams/state.toml`:
these define Pi RPC defaults, the singleton human-facing coordinator, reusable
worker agents/pools, workflow nodes, gates, and checkpoints for the first-class
`seams` runtime. In `./seams run --pi-rpc`, the runtime starts the coordinator as
a Pi RPC session and can directly inject work into worker sessions with
`/worker <agent> <task>`; workers do not run message listeners.

**Tier gates:** Tier 1/2 proceed on reviewer approval; **Tier 3** requires explicit
human approval (via `/discuss`) before implementation and before commit.

## Where things live

- **`seams`** — first-class command surface (`setup`, `run`, `status`, `cleanup`, `attach`).
- **`seams.sh`** — legacy loop driver used by `seams run` during compatibility migration.
- **`cleanup.sh`** — local teardown helper used by `/seams cleanup`; stops this checkout's broker,
  removes root `.seams` symlinks, then removes `.seams/` (does not drop databases).
- **`reconstruct-state.sh`** — lean read-only state packet (`phase:` + identifying
  config only). The loop reads `phase:`; the coordinator reads it then pulls any
  detail (git, artifact front matter) on demand.
- **`agents.toml`** — SEAMS-native Pi RPC agent/pool definitions; Pi RPC is the default runtime and the coordinator is `human_facing = true`, `singleton = true`.
- **`workflow.toml`** — selected source-plan-first or existing-plan workflow definition.
- **`state.toml`** — durable workflow checkpoint file for the first-class runtime.
- **`dispatch.config.toml`** — legacy compatibility config for the current broker-backed run loop.
- **`config/_*.md`** — project gating rules: `_tiers.md`, `_review.md`,
  `_ci-review.md`, `_branching.md`, `_verification.md`.
- **`prompts/`** → symlink to `~/projects/seams/template/prompts` (shared, reusable):
  - `agents/*.md` — the role contracts (`coordinator`, `source-planner`,
    `seam-*`, …).
  - `shared/*.md` — `dispatch-coordinator.md` (the coordinator's dispatch comms +
    on-demand lifecycle + message routing, coordinator only), `front-matter.md`
    (the skimmable artifact index schema), the plan / report formats and templates,
    `source-plan-template.md`, `seams-process.md`. (Sub-agents carry their own
    dispatch comms inline; the generic loop comes from the user-installed
    `dispatch` skill.)
- **`GH-<n>/`** — per-issue seam plans and reports (front matter first, body below).
- **`seams.toml`** — `[seams] issue`, `branch_prefix`, optional `plan`, and the
  `done = true` stop marker.

Everything under `.seams/` is gitignored — local tooling only.
