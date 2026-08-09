# SEAMS in Practice

This is the operational guide for running SEAMS. It covers setup, the concrete workflow, roles, artifacts, and how the Pi coordinator orchestrates its subagents. Read [seams-101.md](seams-101.md) first for the concepts.

## Prerequisites

You need:

- **Git** -- SEAMS is commit-oriented. You need a repo with a clean working tree.
- **Pi** -- the coordinator runs as a Pi session and spawns subagents. Configure the implementer and reviewer subagents as different models (e.g., Claude + Codex) in `.pi/agents/`; the cross-model diversity is what makes adversarial review effective.
- **A terminal** -- SEAMS runs in your shell.

Beyond your normal dev tooling you need **Pi** installed and on PATH (https://pi.dev). SEAMS runs as one Pi session — a parent coordinator that spawns specialist subagents with the `Agent` tool — so the coordination is automated for you. SEAMS is a process, not a platform; the multi-model split (implementer vs reviewer) is configured per subagent in `.pi/agents/`.

## Picking Your First Task

Choose something with these properties:

- **Small scope** -- a bug fix, a single API endpoint, a config change. Not a multi-week feature.
- **Real codebase** -- SEAMS works on greenfield and brownfield alike, but your first run will be more instructive on brownfield code where existing complexity gives the process something to do.
- **Low blast radius** -- your first run is about learning the workflow, not shipping something critical. Pick something where a mistake is recoverable.

## Setting Up

### 1. Write a PRD

Even for a small task, write a short PRD. This forces you to be explicit about what you're changing and why:

1. Open a session with your implementing model. Describe the task, let it ask questions.
2. Produce a short PRD covering: what's broken or missing, what the fix looks like, what's out of scope.
3. Send the PRD to your reviewing model: *"Review this PRD. Be picky. Flag ambiguities and unstated assumptions."*
4. Address the feedback, re-present. Stop when the reviewer is down to trivial nitpicks.

For a small task, this usually takes 1-2 rounds.

### 2. Create a Plan

Turn the PRD into a checklist:

1. Break the work into the smallest meaningful reviewable slices. Each one is a seam -- one commit by default, or the `commit_slots: N` planned commits its seam plan may declare.
2. Give each item a stable ID (e.g., `CH-001`, `CH-002`).
3. Order by dependency -- what must exist before the next thing can be built.
4. Classify each item by tier (1/2/3) and merge strategy (independent or stacked).
5. Cross-review the plan with your second model until convergence.

Save the plan to `docs/plans/{issue}-plan.md`. The plan is a committed file -- it's the shared source of truth.

### 3. Set Up the File Structure

Run setup, then fill in the session config:

```bash
cd ~/projects/my-project
seams setup          # links template, installs subagents + pi-subagents extension
```

`seams setup` creates `.seams/`, symlinks the shared template layer, installs the SEAMS specialist subagents into `.pi/agents/`, and writes `.seams/seams.toml`. On a fresh main-checkout setup it also offers an isolated git worktree (recommended; `--worktree-dir`/`--no-worktree`) and, if the repo provides `<config dir>/setup-hook.sh`, runs it last for project provisioning (DB, build warmup) under `bash -e -o pipefail`, so any failing command inside the hook fails setup instead of being silently swallowed. Edit `.seams/seams.toml` for your session:

```toml
[seams]
issue = "GH-42"
branch_prefix = "feat/gh42-"
# plan = "docs/plans/example.md" # omit to run master-plan creation first
```

The resulting structure:

```
project/
├── docs/plans/
│   └── {issue}-plan.md                  # The plan with checklist
├── .pi/
│   ├── agents/                          # SEAMS specialist subagents (from template)
│   └── settings.json                    # pi-subagents extension (gives the Agent tool)
└── .seams/                              # gitignored (except the symlinks below)
    ├── seams.toml                       # Session configuration (real local file)
    ├── prompts → template/prompts       # shared methodology docs (symlink)
    ├── config/                          # overridable settings, _-prefixed (symlinks)
    └── {issue}/
        ├── 0001-CH-001-slug-plan.md     # Seam plans
        ├── 0001-CH-001-slug-report.md   # Seam reports
        └── ...
```

## The Execution Loop

Each seam has three phases:

```
Phase A: Plan and Review
─────────────────────────
1. Choose next item
2. Discover ──────────── investigate code before touching it
3. Write seam plan ────── what will change, why, risks, plan changes
   ┌─────────────────┐
   │ Reviewer reviews │
   │ the plan         │   ← approach, scope, tier, risks
   │                  │
   │ Tier 1/2: auto   │   ← reviewer approves → go
   │ Tier 3: human    │   ← human must approve before work starts
   └─────────────────┘

Phase B: Implement and Review
──────────────────────────────
4. Implement ──────────── code + tests per approved plan
5. Verify ─────────────── smallest loop giving meaningful confidence
6. Stage + seam report ── what actually changed, verification results
   ┌─────────────────┐
   │ Reviewer reviews │
   │ the report       │   ← claims vs reality, tier, deferred
   │                  │     cleanup, risk matrix
   └─────────────────┘
7. Approve → commit

Phase C: PR and CI
───────────────────
8. Push PR ────────────── to main or stack
   ┌─────────────────┐
   │ Wait for CI +    │
   │ reviewers        │   ← resolve locally, iterate with
   │                  │     reviewer, push again, rewait
   └─────────────────┘
9. Merge → next seam
```

The plan review (step 3) and report review (step 6) are both **iterate-until loops** -- they repeat until the reviewer approves. Step 8 is also a loop -- CI failures and reviewer feedback are addressed locally and re-pushed until everything is green.

**Plan-only seams**: Some seams are purely plan corrections with no code changes (e.g., discovery reveals a checklist item is already satisfied). These produce a seam plan but no seam report. They still go through plan review.

**Mid-implementation divergence**: If the implementer discovers during implementation that the approved plan is wrong, it must stop and flag -- not quietly adjust. An amended seam plan is written, re-reviewed, and then implementation continues.

**Multi-slot seams**: A seam plan may declare `commit_slots: N` with a Planned Commits table (`c1..cN`). Intermediate slots are handled one at a time during Phase B, each in the shipped two-phase order: run the slot's reviewed check with `seams verify --seam <id> --slot c<k>`, record the `committing` intent, create the commit, then record `committed` with the commit SHA and verification evidence. The final slot is staged, not committed, and the report review covers the **cumulative diff** -- recorded slot commits plus the staged final slot. Slot commits stay local until report review passes; nothing is pushed or published before it. Recorded slots are immutable and there is no in-flight restructuring -- an amendment may reword only unrecorded slots, and if a recorded slot itself is wrong the seam is superseded.

## Roles

### Implementing Agent

Runs the seam loop: discovers, writes seam plans, implements, verifies, writes seam reports, stages. Starts each session cold by reading its prompt, the plan, all prior seam artifacts, and git state. Does not silently add scope -- flags discoveries and waits for confirmation.

### Reviewing Agent

A different model from the implementer. Reviews both seam plans (before implementation) and seam reports (after implementation):

- **Plan review**: Is the approach sound? Is the tier correct? Are risks identified? Is the scope right?
- **Report review**: Do claims match reality? Is the diff what the report says? Are deferred cleanup markers in place?

Sends numbered, actionable findings. Approves when findings are down to nitpicks.

### Test Runner Agent

Executes verification commands on behalf of the implementer and reports results honestly. Does not implement code or interpret results -- just runs commands and returns exact output. This separation means the implementer cannot fabricate test results.

### GitHub Agent

Manages the PR lifecycle: creates branches and PRs via `gh` CLI, monitors CI checks, handles automated review feedback (Copilot comments, Sentry reports, linter output), and reports status back to the coordinator.

### Coordinator Agent

The user's proxy inside the agent system, and the parent Pi session. Spawns the other agents as subagents with the `Agent` tool, manages the two-phase review flow, enforces tier gates, and surfaces results, questions, and approval requests to the human. The coordinator is the only agent the user interacts with directly.

### Human Supervisor

Provides what agents cannot:

- **Scope authority** -- decides what goes in each seam, splits seams, defers items.
- **Domain expertise** -- provides architectural direction, catches semantic errors agents miss.
- **Tier 3 approval** -- must explicitly approve before implementation starts and before the final commit and any publication.
- **Merge authority** -- bots never merge.

The human is the divergent body. Agents converge (implement, refine, review). The human provides creative direction, business context, and final judgment.

## Approval Tiers

| Tier | Risk Level | Plan Gate | Report Gate |
|------|-----------|-----------|-------------|
| **1** | Trivial (docs, imports, test renames) | Reviewer approves → go | Reviewer approves → commit |
| **2** | Mechanical (refactors, no behavior change) | Reviewer approves → go | Reviewer approves → commit |
| **3** | Behavioral (auth, schema, billing) | Reviewer approves → **human approves** → go | Reviewer approves → **human approves** → commit |

**Default**: If unsure, default to Tier 3.

**Key nuance**: Even Tier 1 seams go through cross-agent review. The tier determines when the human is involved, not whether review happens.

## Branching Strategy

### Independent Seams

Branch from `origin/main`, implement, push, PR, merge. Each seam is a standalone branch.

### Stacked Seams

When seams have ordering dependencies:

1. Implement Seam A on a branch from `origin/main`.
2. Push a draft PR for Seam A.
3. Branch off Seam A's branch for Seam B.
4. Push a draft PR for Seam B.
5. When Seam A merges, rebase Seam B onto main.

Track the stack reference in the plan (e.g., `#444 -> #446 -> #447`).

The seam plan and report headers include a **Merge Strategy** field (`independent to main` or `stack on PR #NNN`) so the GitHub agent knows how to handle the PR.

## Seam Artifacts

Each seam produces up to two artifacts in `.seams/{issue}/` (gitignored, sequentially numbered, never overwritten):

- **Seam Plan** (`NNNN-{ids}-{slug}-plan.md`) -- reviewed before implementation.
- **Seam Report** (`NNNN-{ids}-{slug}-report.md`) -- reviewed before the final commit and any publication.

Both share the same sequence number. See `template/shared/front-matter.md`, `seam-plan-format.md`, and `seam-report-format.md` for the schemas and body formats.

Lifecycle truth lives in an append-only records ledger, not in front matter. Each reviewer verdict, required human `/discuss` verdict (including failed or cancelled attempts), implementation/verification boundary, commit SHA, and completed PR/CI/review handoff is recorded with `seams record <artifact> --outcome <value> --source <structured-evidence>` — by whoever owns the evidence (reviewers and verifiers record their own outcomes inside their sessions). Records bind the artifact's content digest, so editing an approved artifact routes it back to review. `seams state` exposes the derived `stage:`, the next action, and the exact legal record commands. A reviewer-approved Tier 3 artifact remains pending human review; a commit remains in flight until handoff is complete. This prevents a restarted CLI from repeating reviewer work, skipping a human/CI gate, or accepting prose as approval.

**Reports are not written for PR fixups.** If CI fails or a reviewer requests changes on an existing PR, the coordinator records `changes_requested` with the right target on the existing report, routes fixes, and re-runs the required report/human gates. No new report is created.

## Process Enforcement

These rules emerged from real sessions and exist because violating them caused problems:

- **No fabrication** -- never claim a command ran without running it. Fabricated claims are a blocking review finding.
- **No direct plan edits** -- plan changes go through seam plans and review. No agent modifies the plan document outside of a reviewed seam.
- **Discovery before implementation** -- read the code and assess before writing anything.
- **Scope discipline** -- flag discoveries, don't silently add work.
- **Staging discipline** -- seam artifacts are gitignored, never committed. Only code changes are staged.
- **Deferred cleanup accountability** -- every temporary code block gets a `// TODO @agent: CH-XXX` marker. The reviewer verifies the target item covers the cleanup.

## Configurable Defaults

The template includes config files (prefixed with `_`) that are designed to be edited per-project:

| File | What to customize |
|------|-------------------|
| `_tiers.md` | Tier definitions, what counts as Tier 3 for your project |
| `_verification.md` | Test commands, format/lint commands, fast-path vs slow-path |
| `_branching.md` | Branch naming, default to stacking or independent, squash-merge rules |
| `_review.md` | Review process, depth by tier, project-specific invariants |
| `_ci-review.md` | Your CI checks, review bot behaviors, what "all clear" means |

These files are loaded by agents at startup. Edit them to match your project's tooling and risk profile.

## How Orchestration Works

SEAMS runs as a single Pi session. The **coordinator** is the parent; every other role is a **subagent** it launches with Pi's `Agent` tool. There is no broker and no message bus — a subagent is spawned with a task, does the work, and returns one final result the coordinator reads.

- **Coordinator-driven** -- the coordinator decides which subagent to spawn for the current phase and routes results between them.
- **Cold-start subagents** -- each subagent starts fresh, reads its prompt + the artifacts it needs, returns one message. The durable state lives in the plan and `.seams/{issue}/` artifacts, not in any agent's memory.
- **Per-agent models** -- each `.pi/agents/<agent>.md` sets its own model/thinking, so the implementer and reviewer can be different models (the cross-model diversity that makes adversarial review work).

### What the coordinator automates

| Manual hand-off | With the coordinator |
|-----------------|----------------------|
| Human copies seam plan/report to a reviewer session | Coordinator spawns the reviewer subagent with the artifact |
| Human relays reviewer findings back | Coordinator routes findings to the planner/implementer subagent |
| Human monitors CI and relays failures | github subagent checks CI and reports back to the coordinator |
| Human asks for verification | Coordinator spawns the verifier subagent and feeds results back |
| Human shuttles context between sessions | Subagents read the shared artifacts; the coordinator routes results |

### What it does not replace

- **Tier 3 approval** -- the human must still explicitly approve.
- **Scope authority** -- the human decides what enters the checklist.
- **Domain judgment** -- architectural decisions, business context.
- **Merge authority** -- bots never merge.

### The subagents

`seams setup` installs the specialist subagents into `.pi/agents/` (the coordinator is the parent session; the rest are spawned on demand):

| Subagent | Role |
|----------|------|
| `master-planner` / `master-plan-reviewer` | Create and adversarially review the master plan |
| `seam-planner` / `seam-plan-reviewer` | Cut the next seam plan and review it |
| `seam-implementer` | Implement one approved seam plan |
| `seam-verifier` / `seam-e2e-verifier` | Run targeted and broader verification |
| `seam-reporter` / `seam-report-reviewer` | Write and review the seam report |
| `seam-github` | Prepare commits and the GitHub PR hand-off |

Each is defined by one markdown file with front matter (model, thinking, tools) and a body (its role prompt). Edit those files to tune behavior; the coordinator picks them up via the `Agent` tool.

## Session Lifecycle

### Cold Start

Every agent session starts fresh. It catches up from deterministic context:

1. Its role-specific prompt and the shared docs it references.
2. For the coordinator, preloaded `seams state`, `seams progress`, and `seams
   tools`; for a specialist, the baseline `seams` capability line plus any
   relevant helper lines in its briefing.
3. The config files (tiers, verification, branching, CI review).
4. The plan and relevant seam artifacts named by that context.

Durable state determines coordinator startup routing, so the coordinator does
not run generic git status, log, or branch probes merely to orient. Targeted git
inspection remains with the stage owner when an operation such as commit
reconciliation requires it.

### Long-Lived Sessions

In practice, implementing sessions often run long (days, hundreds of turns). Context compaction happens automatically. The plan document and seam artifacts are the durable state that survives compaction -- the agent can always re-read them.

### Process Evolution

The config files are living documents. When the human corrects a process gap, the relevant config file is updated. Future sessions inherit the correction automatically since agents re-read configs at startup.

## Common Mistakes

- **Skipping the PRD for "simple" tasks.** The PRD loop is where you catch misunderstandings. Skipping it means the agent guesses, and you catch the problem three seams later.
- **Making seams too large.** If a seam touches more than 3-4 files or takes more than one conceptual step, split it. The review is only useful if the diff is small enough to actually read.
- **Rubber-stamping reviews.** If you're approving every seam without reading the plan or report, you're not doing SEAMS -- you're running an autonomous loop with extra steps. The review is the point.
- **Not reading seam artifacts in order.** When you come back after a break, read the plans and reports from the beginning. They're the narrative of what happened and why.
- **Over-engineering config upfront.** Start with the defaults. Add rules when you encounter a problem the defaults didn't cover. The config files are living documents.

## What to Expect

Your first SEAMS run will feel slow. That's normal. You're building the muscle memory for:

- Writing PRDs that are tight enough for an agent to implement from.
- Breaking work into seam-sized pieces.
- Reading seam plans and reports critically.
- Knowing when convergence has been reached.

By your third or fourth issue, the overhead drops significantly. The PRD and plan phases get faster because you develop an instinct for what level of detail the agent needs. The seam loop gets faster because you learn to scope seams well on the first try.
