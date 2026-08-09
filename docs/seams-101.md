# Seams 101

**SEAMS: Supervised Engineering via Adversarial Model Steps**

- **S**upervised = human in the loop, not autonomous
- **E**ngineering = the full process, not just coding
- **A**dversarial = the cross-model review pattern
- **M**odel = AI models doing the work
- **S**teps = one seam at a time

## What Is Seams?

SEAMS is an opinionated workflow for using AI coding agents to make changes in production codebases. It works for greenfield and brownfield alike, but is best suited to **brownfield, complex, or critical** source code -- anywhere a wrong step compounds and can't be easily undone.

It sits on top of the RALPH (Recursive Autonomous Loop with Planning & Human-oversight) concept but adds structure that RALPH alone doesn't provide: explicit approval tiers, small reviewable commits, cross-model review, and a human always in the loop at the right moments.

The name comes from the core idea: instead of asking an agent to deliver a whole user story in one pass, you work **one seam at a time**. Each seam is one coherent outcome a human can approve at one gate -- like a seam in fabric that joins two pieces without trying to be the whole garment. A seam may land as one commit or as a plan-declared `commit_slots` sequence; either way it has one plan, one report, and one review of the cumulative diff.

## Start Here

Prerequisites are Git, Bash, `yq` v4, and [Pi](https://pi.dev) configured for
the models used by the SEAMS agents. GitHub workflows also use an authenticated
`gh` CLI. Install SEAMS, enter a clean repository, and give it an issue:

```bash
curl -fsSL https://raw.githubusercontent.com/codesoda/seams/main/install.sh | bash
cd ~/projects/my-project
seams https://github.com/acme/my-project/issues/42
```

That one intake command confirms the task, offers an isolated worktree,
provisions the coordinator and specialist agents, creates/reviews the master
plan when needed, and routes to the first seam. If the work is still a question,
start with `seams "your question"` to run research seams in spike mode.

The rest of this document explains the model. The complete working agreement,
artifact example, recovery guide, risk-category guidance, and “when not to use
SEAMS” criteria are in [SEAMS in Practice](seams-in-practice.md).

## Where SEAMS Sits

Agentic coding exists on a spectrum:

```
Move fast, break things ◄────────────────────────► Failure is not an option
(Prototypes, MVPs)                                  (Aviation, medical devices)

Vibe coding ──► RALPH ──► SEAMS ──► Safety-critical formal verification
```

SEAMS sits toward the right but it's not at the extreme. It's for projects where **bugs have real consequences but you're not certifying flight software**. Production SaaS, payment systems, auth flows, data migrations -- things where shipping a mistake means angry customers, data loss, or a 3am incident, not a plane falling out of the sky.

The approval tiers are the dial that lets you calibrate where on the spectrum you sit for a given project. More on those below.

## Why SEAMS Exists

Vanilla RALPH works well for greenfield projects where the agent can generate a whole feature from scratch. But as complexity and risk increase:

- The agent doesn't have enough understanding of what's already built to make safe, large changes in one pass.
- Context windows, no matter how large, can't hold every relevant detail about a mature codebase.
- A single bad decision compounds -- the agent keeps building on top of it.
- The human has no visibility into what happened during a multi-hour agent session.

SEAMS addresses this by breaking the "engineering loop" into smaller, inspectable steps with clear decision points about when the agent can keep going and when it must stop for human review.

## The Repeating Pattern

One pattern runs through every phase of SEAMS: **create, then cross-review with a different model until convergence**. It applies to master plans, seam plans, and as-built reports. The human drives creative/divergent context; agents handle convergent refinement. A phase is done when no behavior, boundary, risk, evidence, or real gate blocker remains; precision-only comments become non-blocking notes.

This is not the same as "get a second opinion." It's a structured loop where findings go back to the author for action, the author re-presents, and the reviewer checks again. The goal is convergence on a tighter artifact -- not just a list of suggestions.

## The Process

### Phase 1: Intake and Requirements

Start from a GitHub issue, PR, other URL, or plain-text question. A good issue is
useful input, but a separate PRD artifact and manual model-to-model handoff are
not prerequisites: SEAMS gives the intake to the master-planning loop.

The human supplies divergent context -- desired outcome, constraints, business
meaning, and explicit non-goals. If blockers make an implementation plan
premature, SEAMS enters spike-first mode and opens research seams until the
unknowns are resolved.

### Phase 2: Master Plan, Review, and Working Agreement

The `master-planner` turns intake into an actionable plan with stable checklist
IDs, dependencies, tiers, and merge strategy. A different-family
`master-plan-reviewer` checks the complete plan; findings return to the same
planner until substantive blockers are gone. The human then reviews the plan in
`/discuss`.

After approval, the plan is committed and opened as the issue-titled base PR.
That PR is the stack's landing page. Only then does implementation seam carving
begin.

Project policy stays separate in the working agreement: `_tiers.md`,
`_verification.md`, `_branching.md`, `_review.md`, and `_ci-review.md`. The plan
says what this issue needs; those files say how this project is governed. Review
catches ambiguities before several seams can build on a bad assumption.

### Phase 3: Seam Execution Loop

This is the core loop. An implementation seam normally produces a concise
**scope** for carving/routing plus two review artifacts:

- A **seam plan** -- written before implementation, reviewed before any code is touched. Captures what was discovered, what will change, what risks exist, and any proposed modifications to the plan itself.
- A **seam report** -- written after implementation, reviewed before the final commit and any publication. Captures what actually changed, what was verified, and how to review it.

For each carved seam (a checklist ID may span several seams, and one seam may
advance several IDs):

1. **Carve and record a scope** -- identify one coherent approval outcome, its boundary, provisional tier, risks, and expected surface.
2. **Discover and write a seam plan** -- investigate the code, propose the changes, classify the tier, and assess risks.
3. **Plan review** -- a different model reviews the plan. For Tier 3, the human must also approve before implementation starts.
4. **Implement** the seam per the approved plan.
5. **Verify** -- run the project policy's required targeted and extended checks and capture their evidence.
6. **Write a seam report** -- document what changed, what was verified, how to review.
7. **Report review** -- the reviewer validates claims against the actual diff (cumulative across slot commits on a multi-slot seam).
8. **Commit** after approval -- the final commit on a multi-slot seam; sanctioned intermediate slot commits are already on the branch, local-only until now.
9. **Push PR** -- wait for CI and automated reviewers. Address feedback, re-push until green.
10. **Mark ready for human review.** The human merges; the coordinator may carve or plan the next safe seam while a gate or review is pending.

Each iteration can use a **fresh agent session**. The coordinator catches up from deterministic `seams state`, `seams progress`, and `seams tools` packets, then opens only the plan and relevant artifacts they name. This cold-start pattern prevents context degradation without paying to reread the whole history.

**Plan-only seams** are valid. When discovery reveals a checklist item is already satisfied or the plan needs correcting, the seam is just a plan update -- a seam plan with no corresponding code change or report. It still goes through review and gets a sequence number.

## The Three Approval Tiers

The approval tiers are the dial on the spectrum. They determine how much autonomy the agent gets based on the risk of each change. You configure them for your project's risk profile:

- **Startup MVP?** Most things are Tier 1/2. You rarely block. It feels close to RALPH.
- **Mature product with paying customers?** More Tier 2/3. The agent keeps moving on safe stuff but stops for anything that touches money or user data.
- **Regulated industry?** Almost everything is Tier 3. The agent proposes, the human approves each step.

What counts as "risky" is project-specific. The examples below are illustrative -- you define your own risk categories.

### Tier 1 -- Trivial / Non-Runtime
**What**: Import path fixes, doc updates, test renames, harness config, and test-only changes.

**Policy**: After plan review, required verification, and report review pass, commit and complete PR/CI/review handoff. The human reviews asynchronously.

### Tier 2 -- Mechanical / No Behavior Change
**What**: Mechanical code moves with no behavior change, PR review cleanup, and new integration tests that don't alter runtime code.

**Policy**: The same lifecycle and handoff apply, with review depth proportional to risk. The human reviews asynchronously.

### Tier 3 -- Stage-and-block
**What**: Auth flow changes, schema migrations, resolution logic changes, anything that changes database state after a user action. Anything touching billing or authentication.

**Policy**: Plan review must pass AND the human must approve before implementation starts. Report review must pass AND the human must approve before the final commit and any publication.

**Default**: If unsure which tier, default to Tier 3.

The reviewer agent also critiques the tier classification -- if the implementing agent says Tier 2 but the reviewer thinks it should be Tier 3, that disagreement surfaces before anything is committed.

## Seam Artifacts

Every implementation seam produces structured markdown artifacts saved to `.seams/{issue}/` (gitignored). They are sequentially numbered:

- `0001-CH-001-auth-cleanup-scope.md` -- concise carve and routing input
- `0001-CH-001-auth-cleanup-plan.md` -- reviewed intent (what will change and why)
- `0001-CH-001-auth-cleanup-report.md` -- reviewed as-built result

All share the same sequence number. Research and plan-only seams use narrower artifact shapes.

These are local review artifacts, not committed code. Together with the
append-only ledger and evidence files, they preserve what was planned, reviewed,
and done. Fresh sessions use deterministic context commands to identify the few
artifacts relevant to the current stage rather than rereading the whole history.

## Cross-Model Review

The same adversarial review pattern from Phases 1 and 2 continues into implementation. A second agent, running a **different model**, acts as the reviewer for each seam:

- It reviews **seam plans** before implementation starts -- validating the approach, scope, tier classification, and risk assessment.
- It reviews **seam reports** after implementation -- performing claims-vs-reality validation against the actual code diff.
- Feedback bounces back to the implementing agent for fixes. The implementing agent addresses the findings, updates the artifact, and re-presents.
- This typically takes one or two passes before the seam is clean.

The diversity matters: models are trained differently, so they genuinely catch different things. This is the agent equivalent of diversity of perspective in a human team.

The review is not a rubber stamp. In real sessions, reviewers have flagged stale comments that described pre-refactor behavior, identified cross-provider collision bugs the implementer missed, caught duplicated test infrastructure that should be shared, pushed back on tier classifications, and challenged plan assumptions before any code was written.

## Scope Control and Discovery

During implementation, the agent will inevitably discover things that weren't anticipated in the plan. The SEAMS process handles this explicitly:

- The agent **does not silently add new work** to the checklist. It flags what was discovered, explains why it matters, and states whether it blocks the current seam or should be deferred.
- Proposed scope changes go in the seam plan's "Proposed Plan Changes" section and are reviewed before taking effect.
- The human confirms before anything new enters the checklist. New items get a stable ID and are tracked the same way as everything else.
- The implementing agent is expected to **proactively investigate** before proposing a seam -- reading the relevant code, checking what's already in place, and reporting a concrete assessment before writing any code.

If the implementer discovers mid-implementation that the approved plan is wrong, it must **stop and flag** -- not quietly adjust. An amended seam plan is written, re-reviewed, and then implementation continues.

## Deferred Cleanup Tracking

Brownfield work often requires temporary bridge code -- dual-write logic, compatibility shims, vendor-specific branches that should eventually become trait-driven. SEAMS tracks these explicitly:

- Every piece of temporary code gets a `// TODO @agent: CH-XXX will remove this` comment in the code itself, naming the specific checklist item responsible for cleanup.
- The seam plan identifies temporary code that will be introduced. The seam report lists every instance in a Deferred Cleanup section.
- The reviewer verifies that the target checklist item actually covers the cleanup. If it doesn't, it gets flagged for a plan update.

This creates a chain of accountability across seams. No temporary code exists without a named owner and a removal plan.

## Key Principles

**One approval outcome per seam.** Not one file and not necessarily one commit. Use a plan-declared `commit_slots` sequence when several ordered commits complete one coherent outcome. Carving a partial outcome too small wastes the same review ceremony as useful work; combining independently approvable outcomes makes review unsafe.

**Review before and after.** Seam plans are reviewed before implementation starts. Seam reports are reviewed before the final commit and any publication. This catches bad approaches upstream (cheap to fix) and validates execution downstream (catches reality vs intent gaps).

**Cross-review at every engineering phase.** Master plans, seam plans, and seam reports get adversarially reviewed by a different model. The pattern is always the same: create, review, address findings, re-review, converge.

**The human is the divergent body.** The agent helps converge (implement, refine, review). The human provides creative direction, business context, and final judgment. The review loop is convergent by design -- it tightens, it doesn't wander.

**Every session can be day one.** Durable state and evidence live on disk. Fresh coordinators reconstruct the route from SEAMS context commands, and specialists read only the artifacts named in their briefing. No transcript is the workflow database.

**Supervised, not unattended.** Independent agents review every seam; the human supplies scope authority, Tier 3 verdicts, and merge authority. Tier 1/2 work should not require babysitting. Bots never merge.

**No unreviewed plan edits.** Plan changes flow through reviewed plan-only seams or explicit revision stages. Digest binding makes an edit reopen review instead of silently preserving stale approval.

**Fix upstream, not downstream.** If the agent produces bad plans, don't critique the plan at the implementation step. Go fix how plans get generated. If the agent keeps misclassifying tiers, fix the tier definitions. Push corrections to the source.

**Brownfield is the real test.** Greenfield is easy -- low entropy, the model knows what "average code" looks like. Everything becomes brownfield eventually. SEAMS is designed for the reality that comes after the first few passes.

## How SEAMS Differs from RALPH

SEAMS builds on RALPH, so someone could reasonably say "that's just RALPH." And they'd be right -- in the same way that Scrum is "just iterative development." The primitives are the same: a loop, a plan, fresh sessions. What SEAMS adds is opinion about where the human belongs, when the agent must stop, and how risk flows through each step.

| | RALPH | SEAMS |
|---|---|---|
| **Unit of work** | One user story / spec per iteration | One seam (one commit, or its declared `commit_slots` commits) |
| **When review happens** | After the iteration completes (post-hoc) | Before implementation (plan) and after (report) |
| **Commit policy** | Auto-commit after each iteration | Tiered -- auto-commit trivial changes, block on risky ones |
| **Human involvement** | Human writes specs; loop runs autonomously | Human supervises continuously via structured approval tiers |
| **Plan creation** | Single-pass or interactive with one model | Adversarial cross-model review until convergence |
| **Plan maintenance** | Not a defined step | Plan changes go through seam plans and review |
| **Scope control** | Defined upfront in the spec | Agent proactively flags discoveries mid-flight, human confirms before adding |
| **Risk awareness** | Not a first-class concept | Explicit risk matrix and decision levels per seam |
| **Deferred cleanup** | Not tracked | Tracked with in-code TODO comments and cross-seam accountability |
| **Target environment** | General-purpose (strongest in greenfield) | Designed specifically for brownfield |

The fundamental tension is throughput vs. safety. A pure RALPH loop maximises throughput -- it'll chew through a greenfield plan fast with minimal human attention. SEAMS trades some of that speed for correctness in codebases where a wrong database migration or auth change can't be easily undone.

## What's Next

Read [seams-in-practice.md](seams-in-practice.md) for the operational guide -- how to set up a SEAMS session, the file structure, the roles and agents, the dispatch orchestration layer, and what to expect on your first run.
