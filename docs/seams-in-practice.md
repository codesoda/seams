# SEAMS in Practice

This is the operational guide for running SEAMS. It covers installation, the
first session, project policy, the execution loop, recovery, and process
refinement. Read [seams-101.md](seams-101.md) first for the concepts.

## Prerequisites and Installation

You need:

- **Git** and a repository with a clean working tree.
- **Pi** installed from <https://pi.dev> and configured for the models named by
  the SEAMS agents.
- **Bash** and the `yq` v4 CLI on `PATH`.
- Your project's normal build and test tools.
- For GitHub intake and handoff, an authenticated **`gh`** CLI.
- For every implementation session's master-plan human gate (and both Tier 3
  seam gates), the **`discuss`** helper. Register it with `seams tool add
  discuss` or in the project tool config.

You do not need two separate coding-agent CLIs. Pi runs one coordinator and the
SEAMS specialist agents. Configure the author and reviewer roles to use different
model families; independent review matters more than whether they come from two
terminal programs.

Install from a clone (best for contributors):

```bash
git clone https://github.com/codesoda/seams.git ~/projects/seams
cd ~/projects/seams
./install.sh
```

Or install the current distribution without keeping a clone:

```bash
curl -fsSL https://raw.githubusercontent.com/codesoda/seams/main/install.sh | bash
```

Both install `seams` under `~/.local/bin`; make sure that directory is on
`PATH`. Confirm the install with `seams --version`.

## Picking Your First Task

Choose a bounded, real change whose expected outcome is clear and whose tests
already give useful feedback. A modest brownfield bug or one coherent API change
is better than either a two-line typo (too little benefit for the ceremony) or a
multi-week feature (too much to learn on the first run). Prefer a recoverable
Tier 1 or Tier 2 change while learning the workflow.

A **seam is one outcome a human can approve at one gate**, not a file-count or
line-count target. Carve the largest slice that still has that property:

- Too small: the plan's “left for later” text defers work needed to complete the
  same outcome, so the full review ceremony is being paid for a partial result.
- Too broad: the slice contains independently valuable outcomes, crosses
  unrelated risk domains, or cannot be understood as one cumulative diff.
- Several ordered commits can still be one seam. Use a `commit_slots` plan when
  the commits are independently understandable but together complete one
  approval outcome.

## From Zero to the First Seam

The normal entry point is one command, not a manually assembled PRD and file
hierarchy:

```bash
cd ~/projects/my-project
seams https://github.com/acme/my-project/issues/42
```

SEAMS fetches the issue, shows one intake summary for confirmation, offers an
isolated worktree, provisions `.seams/` and `.pi/agents/`, and starts the Pi
coordinator. In a plan-first session, the coordinator launches a master planner
and adversarial reviewer, opens the required human plan gate, commits the
approved master plan, and opens/range-proves its issue-titled base PR before
carving the first implementation seam.

If intake exposes unresolved blockers, SEAMS selects spike-first mode instead of
forcing immediate plan review. You can also start a spike directly:

```bash
seams "Why are checkout retries producing duplicate orders?"
```

This creates a draft-plan session whose research seams burn up uncertainty. The
findings may become an approved implementation plan, or they may be the final
deliverable.

Inside an existing session, `seams` or `seams run` resumes from durable state.
Use `seams setup` directly only for scripts/CI or when you need explicit setup
flags such as `--config`, `--worktree-dir`, or `--no-worktree`.

The generated layout is:

```
project/
├── docs/plans/{issue}-plan.md            # committed master plan
├── .pi/
│   ├── agents/                           # baked SEAMS specialist agents
│   └── settings.json                     # pi-subagents extension
└── .seams/                               # local, gitignored workflow state
    ├── seams.toml                        # issue, plan, branch prefix, hints
    ├── hooks.toml                        # optional lifecycle automation
    ├── config/                           # project policy partials
    └── {issue}/
        ├── 0001-CH-001-slug-scope.md     # carve/routing input
        ├── 0001-CH-001-slug-plan.md      # reviewed intent
        ├── 0001-CH-001-slug-report.md    # reviewed as-built result
        ├── evidence/                     # captured command output
        └── records/ledger.jsonl          # append-only lifecycle truth
```

Shared methodology is baked into each agent; there is no `bootstrap.md` or
`.seams/prompts` directory to maintain. Older SEAMS descriptions used
`bootstrap.md` as a cold-start note and `review.md` as a general reviewer prompt.
Those responsibilities are now deterministic and split deliberately:

- `seams state`, `seams progress`, and `seams tools` provide cold-start routing.
- `.seams/config/_review.md` defines artifact review policy.
- `.seams/config/_ci-review.md` defines CI and automated-review completion.
- Role prompts under `.pi/agents/` define who performs each check.

## The Project Working Agreement

The working agreement is the small set of project-specific policy files in
`.seams/config/`; it is not a second project plan. Start with the shipped
defaults, then override only rules that are genuinely project-specific:

| File | Put this in it | Keep this out |
|------|----------------|---------------|
| `_tiers.md` | consequence-based risk categories and hard Tier 3 floors | per-issue details |
| `_verification.md` | canonical fast and extended checks | claimed test results |
| `_branching.md` | branch/stack rules and publication constraints | the current PR number |
| `_review.md` | invariants every artifact reviewer must enforce | duplicate generic methodology |
| `_ci-review.md` | required checks and bot-review completion rules | implementation instructions |
| `_routing.md` + `_routing.toml` | advanced capability-routing policy and model/thinking registry | tier or approval policy |

Project config files are **whole-file replacements**, not fragments merged into
the shipped defaults. Copy the default file, preserve its lifecycle/gate
contract, then add project categories such as:

```markdown
## Project-specific risk floors

- Tier 3: authorization decisions, destructive migrations, production secrets,
  or changes that can charge a customer twice.
- Tier 2: behavior-preserving refactors inside one service.
- Tier 1: docs, test names, and non-runtime configuration.
- If consequences are uncertain, raise the tier; never lower it for convenience.
```

Store complete reusable replacements in `docs/seams_config/` (auto-detected) or
pass another folder with `seams setup --config <dir>`. Keep policy concise: when
the same failure recurs, prefer a lint, hook, or CLI guard over another paragraph.

## The Execution Loop

Each seam has three phases:

```
Phase A: Scope, Plan, and Review
────────────────────────────────
1. Carve seam scope ───── one coherent outcome, boundary, provisional risk
2. Record scope ───────── durable planner/routing input
3. Discover + plan ────── investigate code; write changes, risks, plan deltas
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
5. Verify ─────────────── required targeted + extended checks, recorded evidence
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
9. Mark ready for human review → human merges; coordinator may continue with the next safe seam
```

The plan review and report review are both **iterate-until loops** -- they repeat until the reviewer approves. PR/CI/review handoff is also a loop: failures and feedback are addressed locally and re-pushed until everything is clear.

**Plan-only seams**: Some seams are purely plan corrections with no code changes (e.g., discovery reveals a checklist item is already satisfied). These produce a seam plan but no seam report. They still go through plan review.

**Mid-implementation divergence**: If the implementer discovers during implementation that the approved plan is wrong, it must stop and flag -- not quietly adjust. An amended seam plan is written, re-reviewed, and then implementation continues.

**Multi-slot seams**: A seam plan may declare `commit_slots: N` with a Planned Commits table (`c1..cN`). Intermediate slots are handled one at a time during Phase B, each in the shipped two-phase order: run the slot's reviewed check with `seams verify --seam <id> --slot c<k>`, record the `committing` intent, create the commit, then record `committed` with the commit SHA and verification evidence. The final slot is staged, not committed, and the report review covers the **cumulative diff** -- recorded slot commits plus the staged final slot. Slot commits stay local until report review passes; nothing is pushed or published before it. The ledger snapshot of a recorded slot is immutable, but the table remains intent: the implementer may re-cut content among unrecorded slots without adding scope or weakening verification and must explain the as-built result. Changing the slot count stays inside the approval binding too: it never re-summons the human, and it reopens plan review only when a slot's verification command changes. (Approvals recorded before projection binding are whole-file-bound and stale on any edit.)

## Roles

### Planning and Implementing Agents

The `seam-scoper` carves the outcome, the `seam-planner` discovers and writes the reviewed plan, and the `seam-implementer` changes code only after approval. Each reconstructs its task from the coordinator briefing and the named artifacts rather than crawling the whole history. None may silently add scope.

### Reviewing Agent

A different model from the implementer. Reviews both seam plans (before implementation) and seam reports (after implementation):

- **Plan review**: Is the approach sound? Is the tier correct? Are risks identified? Is the scope right?
- **Report review**: Do claims match reality? Is the diff what the report says? Are deferred cleanup markers in place?

Sends numbered, actionable findings. Approves when findings are down to nitpicks.

### Verifier Agents

The targeted and end-to-end verifiers run the exact checks requested in their coordinator brief; they do not substitute a different test plan. `seams verify` captures output under a run ID, then the verifier binds successful evidence with the legal `seams record ... --outcome verified --evidence ...` command (an authorized E2E pass may bind the report path). A prose claim cannot substitute for captured evidence.

### GitHub and Fixer Agents

The `seam-github` agent creates commits/PRs, monitors CI and automated review,
and relays findings without changing code. A bounded mechanical or contained CI
repair may go to `seam-fixer`; broader fixes return to `seam-implementer`.

### Coordinator Agent

The user's proxy inside the agent system, and the parent Pi session. Spawns the other agents as subagents with the `Agent` tool, manages the two-phase review flow, enforces tier gates, and surfaces results, questions, and approval requests to the human. The coordinator is the only agent the user interacts with directly.

### Human Supervisor

Provides what agents cannot:

- **Requirements authority** -- decides what enters the master checklist and resolves escalated scope/boundary decisions; the coordinator and scoper normally carve Tier 1/2 seams without interrupting the human.
- **Domain expertise** -- provides architectural direction and catches semantic errors agents miss.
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

After plan approval, the master-plan commit is published as the issue-titled
**base PR**, which is the landing page for every seam PR. An independent seam
branches from `origin/main` and targets `main`; the base PR's nested stack list
still links it for issue-wide navigation.

### Stacked Seams

When seams have ordering dependencies:

1. Implement Seam A on a branch cut from the base PR's branch; Seam A targets that base branch.
2. Push a draft PR for Seam A.
3. Branch off Seam A's branch for Seam B; Seam B targets Seam A.
4. Add the chain to the base PR's nested stack list; child PRs reference their parent.
5. When the base PR merges, rebase Seam A onto `origin/main`; when Seam A merges, rebase Seam B.

Track the stack in the base PR (e.g., `#444 -> #446 -> #447`).

The seam plan and report headers include a **Merge Strategy** field (`independent to main` or `stack on PR #NNN`) so the GitHub agent knows how to handle the PR.

## Seam Artifacts

An implementation seam normally produces three artifacts in `.seams/{issue}/`
(gitignored and sharing one sequence number):

- **Seam Scope** (`NNNN-{ids}-{slug}-scope.md`) -- concise carve and routing input.
- **Seam Plan** (`NNNN-{ids}-{slug}-plan.md`) -- reviewed intent before implementation.
- **Seam Report** (`NNNN-{ids}-{slug}-report.md`) -- reviewed as-built result before the final commit and any publication.

Research and plan-only seams use narrower artifact shapes. See
`template/shared/seam-scope-format.md`, `seam-plan-format.md`, and
`seam-report-format.md` for the authoritative schemas.

An abbreviated but structurally complete report looks like this (use
`seams report` and the authoritative template rather than copying dates or
policy values literally):

```markdown
---
artifact: seam_report
issue: GH-42
seam_id: "0001"
title: "Extract checkout idempotency lookup"
tier: 2
tier_rationale: "Tier 2: bounded behavior-preserving refactor."
checklist_ids: [CH-001]
branch: "feat/gh42-ch001-idempotency-helper"
pr_strategy: "single_pr"
seam_pr_shape: independent_pr
merge_strategy: "independent to main"
plan_doc: docs/plans/GH-42-plan.md
plan_path: .seams/GH-42/0001-CH-001-idempotency-helper-plan.md
description: "As-built report for extracting the checkout idempotency lookup."
summary: "Checkout idempotency lookup now uses the shared helper with behavior unchanged."
key_points: ["Implemented per plan", "Targeted checkout tests pass"]
changed_files: [src/checkout.rs, src/idempotency.rs]
verification_summary: "Targeted checkout tests pass (run 0001-targeted-...)."
followups: []
next_seam: null
created_by: seam_reporter
created_at: "2026-08-09"
---

# Seam Report: 0001 - Extract checkout idempotency lookup

Front matter above is the skim index; the body below is the reviewable delta
against the approved plan.

## Human Summary
Checkout idempotency lookup now uses the existing shared helper, with no behavior
change. Implemented per plan. Targeted checkout tests pass.

## What Changed
- `src/checkout.rs` -- `create_order` (CH-001): delegate the existing lookup.
- `src/idempotency.rs` -- `find_order` (CH-001): accept the checkout key type.

## Seam Boundary Check
- Approved slice: checkout idempotency lookup refactor only.
- Implemented slice: matches the approved slice.
- Checklist remainder: none.
- Overscope check: Pass.

## Tier and Gate Check
- Approved tier: Tier 2, bounded behavior-preserving refactor.
- Actual diff tier: unchanged.
- Gate status: report-reviewer approval before commit; human review async.
- Risk alignment: no new tier-driving surface.

## Production Deploy Safety
Independent PR to `main`; no migration or rollout ordering requirement.

## Staged Files
- `src/checkout.rs`
- `src/idempotency.rs`

## Verification Completed
- `cargo test checkout_idempotency` -- exit 0; run `0001-targeted-...`.
- Not covered: full workspace suite (CI-owned).

## Manual Review Guide
Compare the arguments passed from `create_order` with the old inline lookup and
confirm `find_order` preserves them unchanged.

## If Approved
- Proposed commit message: `refactor: share checkout idempotency lookup`
- Next seam candidate: none
```

The complete template also defines conditional Grounding and Standards, Risk
Matrix, Deferred Cleanup, and Manual Review Guide sections. Omit those only under
the format's stated omission rules.

Lifecycle truth lives in an append-only records ledger, not in front matter. Each reviewer verdict, required human `/discuss` verdict (including failed or cancelled attempts), implementation/verification boundary, commit SHA, and completed PR/CI/review handoff is recorded with `seams record <artifact> --outcome <value> --source <structured-evidence>` — by whoever owns the evidence (reviewers and verifiers record their own outcomes inside their sessions). Records bind the artifact's content digest, so editing an approved artifact routes it back to review. `seams state` exposes the derived `stage:`, the next action, and the exact legal record commands. A reviewer-approved Tier 3 artifact remains pending human review; a commit remains in flight until handoff is complete. This prevents a restarted CLI from repeating reviewer work, skipping a human/CI gate, or accepting prose as approval.

**Reports are not written for PR fixups.** If CI fails or a reviewer requests changes on an existing PR, the coordinator records `changes_requested` with the right target on the existing report, routes fixes, and re-runs the required report/human gates. No new report is created.

## Process Enforcement

These rules emerged from real sessions and exist because violating them caused problems:

- **No fabrication** -- never claim a command ran without running it. Fabricated claims are a blocking review finding.
- **No unreviewed plan edits** -- plan changes go through a plan-only seam or an explicit revision stage; digest binding reopens review after edits.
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
| `_routing.md` / `_routing.toml` | Advanced capability-routing contract and model registry |

These are whole-file policy inputs. Maintain complete replacements in a selected
project config directory such as `docs/seams_config/`, then run `seams build
--force`; do not hand-edit linked defaults or generated `.pi/agents/` output.

## How Orchestration Works

SEAMS runs as a single Pi session. The **coordinator** is the parent; every other role is a **subagent** it launches with Pi's `Agent` tool. There is no broker and no message bus — a subagent is spawned with a task, does the work, and returns one final result the coordinator reads.

- **Coordinator-driven** -- the coordinator decides which subagent to spawn for the current phase and routes results between them.
- **Cold-start subagents** -- each subagent starts fresh, reads its prompt + the artifacts it needs, returns one message. The durable state lives in the plan and `.seams/{issue}/` artifacts, not in any agent's memory.
- **Per-agent models** -- source definitions and optional project routing config bake model/thinking into `.pi/agents/<agent>.md`, so authors and reviewers can use independent model families.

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
| `seam-scoper` | Carve the next coherent approval outcome and routing input |
| `seam-planner` / `seam-plan-reviewer` | Discover, write, and review the next seam plan |
| `seam-implementer` | Implement one approved seam plan |
| `seam-verifier` / `seam-e2e-verifier` | Run targeted and broader verification |
| `seam-reporter` / `seam-report-reviewer` | Write and review the seam report |
| `seam-github` / `seam-fixer` | Ship the PR and perform only bounded eligible repairs |
| `support-file-finder`, `support-callsite-tracer`, `support-pattern-scout`, `support-test-scout`, `support-claim-challenger` | Nested read-only discovery and claim checking |

Each generated agent is baked from `template/pi/agents/` plus shared and selected
project config sources. Distribution contributors edit `template/` and run
`./install.sh`; consumer projects maintain complete config replacements and run
`seams build --force`. Never hand-edit generated `.pi/agents/` output.

## Session Lifecycle

### Cold Start

Every newly launched or restarted session can catch up from deterministic context:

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

### Session Rollover

Specialist transcripts persist for targeted resume/revision loops, but durable workflow state never depends on one long coordinator transcript. The coordinator rolls at safe handoff boundaries and `seams work` relaunches it from `seams state`/`seams progress`. Start a fresh process freely after a crash or context-heavy run; do not reconstruct state from memory.

### Process Evolution

The config files are living documents. When the human corrects a process gap, the relevant config file is updated. Future sessions inherit the correction automatically since agents re-read configs at startup.

## Review Prompts and Convergence

The installed specialist prompts already run the cross-review loops; newcomers
should not have to invent prompts or relay findings between terminals. When
manually testing or adapting the roles, preserve this shape:

- **Plan review:** “Review only; do not edit. Verify code claims against the
  repository. Return one consolidated, numbered list. Separate blockers from
  non-blocking notes.”
- **Revision:** “Address every numbered finding while preserving the approved
  boundary. State exactly what changed and what evidence supports it.”
- **Report review:** “Validate the report against the cumulative diff, ledger,
  and verification evidence. An unexplained divergence is a finding; a
  well-explained scope-neutral re-cut is not.”

Do not wait for “no possible stylistic criticism.” A blocker changes behavior,
boundary, risk, or a gate that could otherwise pass falsely. Later review rounds
should converge on blockers; precision-only notes can be approved with notes.

## Defining Project Risk Categories

Start from **consequences**, then map the code surfaces that can cause them. Do
not copy the auth/schema/billing examples blindly.

| Project | Example Tier 3 consequence | Likely surfaces |
|---------|----------------------------|-----------------|
| Frontend | users cannot consent, pay, or recover access correctly | auth state, checkout, destructive actions, accessibility-critical flows |
| Data pipeline | silent loss, duplication, corruption, or privacy leakage | schemas, replay/idempotency, retention, PII transforms |
| Developer library | downstream breaking change or unsafe default | public API/ABI, serialization, compatibility behavior |
| Infrastructure | outage, privilege expansion, or irreversible state change | IAM, networking, migrations, production apply paths |

Use Tier 2 for bounded changes whose consequences are understood and reversible;
use Tier 1 for changes that cannot alter runtime behavior. Default upward when
uncertain. After several sessions, compare actual reviewer escalations and
escaped risks with the category definitions; tighten or relax based on evidence,
not convenience.

## Recovery When Things Go Wrong

Do not improvise a second state machine. Start with:

```bash
seams state                 # exact durable stage, next action, legal records
seams progress              # cross-seam anomalies and pending work
seams feedback <artifact>   # complete review history
seams record --show <file>  # evidence/source audit
seams evidence <run-id>     # inspect captured verification output
```

- **Agent goes off track:** stop the launch, leave unapproved output unrecorded,
  add a durable `seams hint`, and resume from `seams state`. Supersede a scope or
  artifact when its boundary is wrong; do not edit ledger JSONL.
- **Tier or plan is wrong before implementation:** revise the plan and let digest
  binding reopen review. A Tier 3 plan must pass the human gate again.
- **Discovery invalidates the plan during implementation:** stop changing code,
  record/route the blocker, amend and re-review the plan, then resume. Do not hide
  scope growth in the report.
- **Reviewer and author do not converge:** determine whether the remaining point
  changes behavior, boundary, risk, or a real gate. Escalate a genuine design
  disagreement to the human; record precision-only items as notes instead of
  spending endless full rounds.
- **Crash around a commit:** rerun `seams state`. `commit_reconcile` means inspect
  the existing commit/index and record what already happened; do not create a
  duplicate commit.
- **Verification failed or evidence is missing:** rerun the command through
  `seams verify`; never reconstruct a passing record from transcript prose.
- **CI or review changes after handoff:** record the post-handoff finding against
  the existing artifact and target implementation or report. Do not create a
  replacement report merely for a PR fixup.

## Improving the Process Over Time

Treat repeated friction as data:

1. Find the recurring failure in review records, command logs, hook logs, or
   verification evidence.
2. Fix the earliest layer that can prevent it: master-plan checklist, project
   policy, artifact template, deterministic lint, lifecycle hook, then CLI guard.
3. Prefer generated facts and executable checks over longer prompts.
4. Re-measure review rounds, human interruptions, elapsed time, and escaped
   defects after the change.
5. Remove rules that add ceremony without catching real failures.

Update `_tiers.md` when consequences were classified wrongly, `_verification.md`
when required evidence was missing, and `_review.md` when a project invariant was
missed. Do not add the same instruction to every agent prompt.

## When Not to Use SEAMS

Use ordinary development for a truly trivial, reversible change when the full
plan/review/report trail costs more than the risk it controls: a typo, a local
format-only edit, a throwaway prototype, or an emergency mitigation whose first
priority is restoring service. Follow the emergency with normal review and a
SEAMS remediation session if durable work remains.

SEAMS is most valuable when at least one is true: the change spans decisions or
commits, mistakes compound, evidence matters, another human must review the PR,
or the work must survive agent/session restarts. If the goal is only to answer a
question, use SEAMS spike mode rather than forcing an implementation seam.

## Common Mistakes

- **Manually building the PRD/plan before trying intake.** Give the issue or
  question to `seams`; the master-plan loop exists to make it implementation-ready.
- **Optimizing seam size by files or lines.** Optimize for one coherent approval
  outcome; use slots for its ordered commits.
- **Rubber-stamping reviews.** Tier controls human gates, not whether independent
  review happens.
- **Crawling every artifact on restart.** Trust `seams state` and `seams progress`,
  then open only the artifacts they name.
- **Over-engineering config upfront.** Start with defaults and add project rules
  only after evidence reveals a gap.

## What to Expect

Your first SEAMS run will feel slow. That's normal. You're building the muscle memory for:

- Providing issue/intake context that makes outcomes and non-goals explicit.
- Evaluating whether the master plan and carved seams are coherent.
- Reading seam plans and reports critically.
- Knowing when convergence has been reached.

By your third or fourth issue, the overhead drops significantly. Intake and master-plan review get faster because project constraints become explicit. The seam loop gets faster because you learn to recognize one coherent approval outcome and turn recurring review failures into policy or deterministic checks.
