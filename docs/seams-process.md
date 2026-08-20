# SEAMS Process

> **Reference copy for plan authors.** This is a copy of the canonical process
> doc (`template/shared/seams-process.md`, the version the SEAMS agents
> actually read). Keep it here so that when you write a master plan you can write
> it *for* SEAMS.
>
> **The one rule to design plans around: a seam is the largest coherent slice that still represents one outcome a human can approve at one gate and review as one cumulative diff — one commit by default, or the `commit_slots: N` planned commits a seam plan may declare (still one plan, one report, one review of the whole diff).** Not a feature, not a checklist item, and not automatically a scope area. A plan's `CH-NNN` scope areas are coarse *outcomes*; one may take one seam or several. So write scope areas as outcomes with verifiable "done when…" criteria — never as prescriptive step-by-step seams — and leave the boundary to live-code carving.

SEAMS (Supervised Engineering via Adversarial Model Steps) is a workflow for making changes in production codebases using AI coding agents. Work is broken into small, reviewable commit seams -- each one a logical slice of work that gets planned, reviewed, implemented, reviewed again, and committed independently. Reviewer, human-gate, implementation, commit, and handoff boundaries are persisted as digest-bound records in an append-only ledger through `seams record`, written by whoever owns the evidence; `seams state` uses them to resume at the next unfinished step after restart, and editing an approved artifact automatically routes it back to review.

You are an agent participating in a SEAMS session. This document describes the process you must follow.

## Core Concepts

**Seam**: A single logical, reviewable slice -- not a feature, not a user story. By default it lands as one commit that is understood and verified on its own; a seam plan may declare `commit_slots: N` with a Planned Commits table (`c1..cN`), and the seam then lands as those N planned commits -- still one plan, one report, one review of the seam's whole diff (cumulative across slot commits on a multi-slot seam; the ordinary staged diff when `commit_slots: 1`). A plan with no `commit_slots` field is a single-commit seam, unchanged.

**Sizing rule**: Carve the largest coherent slice that still represents one outcome a human can approve at one gate and review as one cumulative diff. Do not split merely because smaller compilable changes exist; use `commit_slots` for ordered commits that together complete the same outcome. Split when outcomes are independently approvable, risk domains are unrelated, or the cumulative diff no longer reviews coherently. There is no file, line, or commit-count target.

**Seam Plan**: A written artifact describing what a seam will change, why, and what risks exist. Reviewed before implementation begins.

**Seam Report**: A written artifact describing what a seam actually changed, what was verified, and how to review it. Reviewed after implementation.

**Checklist**: The ordered list of seam-sized work items with stable IDs (e.g., `CH-001`, `CH-002`). Lives in the plan document.

**Plan Document**: The committed source of truth for the work. Contains the checklist, schema changes, and locked decisions. Immutable once approved; progress and traceability are derived from the records ledger by `seams progress`, never written into the document. It is published as the issue-titled base PR, and implementation unlocks only after `seams handoff` proves that OPEN PR's diff range owns the full ledger-recorded plan commit and the handoff is recorded.

## The Execution Loop

For each checklist item, repeat this loop:

### Phase A: Plan and Review

1. **Choose the next checklist item** based on the plan ordering.
2. **Discover** -- investigate the relevant code before proposing changes. Read the files, trace the call sites, understand what's already in place.
3. **Write a seam plan** -- a structured artifact describing what will change, why, which files, what tests, identified risks, and any proposed plan modifications. Save to `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`.
4. **Reviewer reviews the plan** -- a separate agent validates the approach, risk assessment, tier classification, and scope.
5. **Tier gate**:
   - Tier 1/2: Once the implementer and reviewer agree, implementation starts automatically.
   - Tier 3: The coordinator asks the human for explicit approval before implementation begins.

### Phase B: Implement and Review

6. **Implement the seam** -- write the code and tests as described in the approved plan. A multi-slot plan (`commit_slots: N > 1`) is implemented slot by slot: for each intermediate slot `c1..c(N-1)`, in order -- run the slot's reviewed check with `seams verify --seam <id> --slot c<k>` (the CLI executes that row's Planned Commits command itself and stamps slot provenance; `--slot` rejects a caller-supplied command), record the `committing --slot c<k>` intent, create the commit, then record `committed --slot c<k> --source commit:<sha> --evidence <run-id>` (evidence validated at record time). `seams state` prints exactly one legal slot command at a time -- copy it; never compute slot numbers. Slot commits are local-only pre-publication work products sanctioned by the approved slot list; nothing is pushed or published before report review. The final slot `cN` is implemented and **staged, not committed**.
7. **Run verification** -- the smallest loop that gives meaningful confidence for this seam. The gate-feeding extended verification stays verifier-owned and unchanged; on a multi-slot seam its `verified` record becomes legal only once all `N-1` intermediate slots are recorded.
8. **Write a seam report** -- a structured artifact describing what actually changed, verification results, and how to review. Save to `.seams/{issue}/NNNN-{ids}-{slug}-report.md`.
9. **Stage** only the files that belong in this seam (multi-slot: the final slot's files).
10. **Reviewer reviews the report** -- validates claims against the actual diff -- for a multi-slot seam, the cumulative diff: recorded slot commits plus the staged final slot -- checks scope, deferred cleanup, risk matrix.
11. **Approve and commit** -- after reviewer approval (and human approval for Tier 3), commit with a message that explains the why. On a multi-slot seam this commit **is** the final slot `cN`; the CLI requires every recorded slot SHA to be an ancestor of it.
12. **Propose the next seam** -- state the next logical checklist item and what the next seam plan will likely cover.

### Plan-Only Seams

Some seams are purely plan corrections with no code changes -- for example, when discovery reveals a checklist item is already satisfied. These still go through the process: write a seam plan, get it reviewed, apply the plan update. No seam report is needed because there is no code diff.

## Cold-Start Protocol

Every agent session starts fresh. Catch up from deterministic context, then read only what your role needs:

1. Your role-specific prompt and the shared process docs.
2. For the coordinator, the preloaded `seams state`, `seams progress`, and `seams tools` packets; for a specialist, the relevant packet lines in its coordinator briefing.
3. The config files (tiers, verification, branching, CI review).
4. The plan and relevant seam artifacts named by that context.

At coordinator startup, identify the next action from durable state. Do not run generic git status, log, or branch probes merely to orient; targeted git inspection belongs to the stage owner when the actual operation requires it, especially commit reconciliation. A tools snapshot or inherited capability lines are a closed-world, PATH-only declaration: `seams` is baseline required, every helper is explicit, and none of the lines proves auth, version, network, or service readiness. Pass the baseline `seams` line to every specialist and do not re-probe it. Only at the focused `stage: handoff`, coordinator startup also supplies one separate volatile `seams handoff` packet: it proves ownership from the ledger's full commit and immutable GitHub head/base compare ranges, then routes publication, seam watch, base recording, merged reconciliation, or a fail-closed repair. The checkout branch is diagnostic only. The resolver is focused-only and does not scan older handoffs hidden by a newer focused seam. `seams state` and `seams progress` remain local and contain no live GitHub fields.

This cold-start pattern is deliberate. It prevents context window degradation and forces the documentation to be good enough for a fresh agent to pick up mid-stream.

## Scope Control

The agent does not silently add work to the checklist. When something unexpected is discovered:

1. Flag what was discovered.
2. Explain why it matters.
3. State whether it blocks the current seam or should be deferred.
4. Wait for confirmation before adding to the checklist.

New items get stable IDs and are tracked like everything else. Proposed scope changes go in the seam plan's "Proposed Plan Changes" section and are reviewed before taking effect.

## Plan Maintenance

The plan document is the committed source of truth. It is only modified through the seam process:

- Plan changes are proposed in seam plans and applied after review.
- No agent edits the plan document directly outside of a reviewed seam.
- Progress, checklist rollup, and traceability are derived, not written: `seams progress` reports which checklist items shipped, in which seam, at which commit, from each seam plan's `checklist_ids` plus the ledger's commit/handoff records (`committed` + `complete`). Ticking a checklist item never requires editing the approved plan.
- Each checklist item includes: the goal, why it matters, expected code areas, risks or open questions, and a stable `CH-NNN` ID that seam artifacts reference.

## Mid-Implementation Divergence

If the implementer realises during implementation that the approved seam plan is wrong -- different approach needed, unexpected constraint found, scope needs to change -- it must **stop and flag**. Do not quietly adjust. The plan was reviewed; changing direction without re-review undermines the gate.

Write an amended seam plan, get it re-reviewed, then continue.

Slot slicing follows a narrower rule. Content may move among **unrecorded** slots in flight (no added scope, no weakened checks). Record mechanics stay fixed: no record closes two slots at once, and no merge-range form exists. Changing the slot count edits `commit_slots`; under projection-bound approvals this never re-summons the human, and it re-gates the reviewer only when a slot's verification command changes. Recorded slots are immutable -- if a recorded slot itself is wrong, supersede the seam.

## Deferred Cleanup

Brownfield work often requires temporary bridge code. Every instance must be tracked:

- Add a `// TODO @agent: CH-XXX will remove this` comment in the code, naming the specific checklist item responsible for cleanup.
- List every instance in the seam plan's risk section and the seam report's deferred cleanup section.
- The reviewer verifies the target checklist item actually covers the cleanup.

No temporary code exists without a named owner and a removal plan.

## Completion Criteria

A checklist item is only complete when:

- The seam plan was written and reviewed.
- The code is implemented (if applicable).
- The seam report was written and reviewed (if code was changed).
- Verification has been run.
- Every planned slot's commit recorded (multi-slot seams; the final slot is the post-approval commit).
- The seam has been staged and committed.
- The PR was proven to own the full ledger-recorded commit range; required CI and automated-review handoff is complete (an OPEN seam PR alone is only watch-ready, while a MERGED PR requires reconciliation).
- Every boundary above is recorded in the records ledger (`seams record`), so `seams progress` shows the seam as shipped without any plan-document edit.
