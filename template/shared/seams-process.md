# SEAMS Process

SEAMS (Supervised Engineering via Adversarial Model Steps): AI workflow for production code changes. Work breaks into small reviewable commit seams -- each a logical slice planned, reviewed, implemented, reviewed again, committed independently. Reviewer, required-human, implementation, commit, and post-commit handoff boundaries are durable records in an append-only ledger, written with `seams record` by whoever owns the evidence and read back with `seams state`, so a fresh coordinator resumes at the next unfinished action. Records bind each artifact's content digest: editing an approved artifact automatically routes it back to review, and no prose, checkbox, or front-matter field ever counts as approval.

You are an agent in a SEAMS session. Follow this process.

## Core Concepts

**Seam**: Single logical reviewable slice -- not a feature or user story. By default it lands as one commit understood and verified on its own; a seam plan may declare `commit_slots: N` with a Planned Commits table (`c1..cN`), and the seam then lands as those N planned commits -- still one plan, one report, one review of the seam's whole diff (cumulative across slot commits on a multi-slot seam; the ordinary staged diff when `commit_slots: 1`). A plan with no `commit_slots` field is a single-commit seam, unchanged.

**Sizing rule**: Carve the largest coherent slice that still represents one outcome a human can approve at one gate and review as one cumulative diff. Do not split merely because smaller compilable changes exist; use `commit_slots` for ordered commits that together complete the same outcome. Split when outcomes are independently approvable, risk domains are unrelated, or the cumulative diff no longer reviews coherently. There is no file, line, or commit-count target.

**Seam Plan**: Artifact describing what a seam will change, why, what risks. Reviewed before implementation.

**Seam Report**: Artifact describing what a seam changed, what was verified, how to review. Reviewed after implementation.

**Checklist**: Ordered seam-sized work items with stable IDs (e.g. `CH-001`). Lives in plan document.

**Plan Document**: Committed source of truth. Holds checklist, schema changes, locked decisions; progress and traceability are derived from the records ledger (`seams progress`), never written into the document. Once approved it is immutable, committed on the base branch, and opened as the issue-titled **base PR** (the stack's landing page — full stack list, stack-wide context); implementation seams unlock only after `seams handoff` proves that OPEN PR's diff range owns the ledger-recorded plan commit and that handoff is recorded.

## The Execution Loop

For each checklist item, repeat. **Tier-proportional — the tier selects which stages exist** (**Approval Tiers** stage-existence matrix): a **Tier 1 (fixer)** seam skips Phases A and B entirely — scope line (with recorded tier justification) → fix → one executed `seams verify` → `verified --evidence` on the scope → commit → handoff, with no plan/report documents and no review rounds (the ledger records and the verification floor are non-negotiable). **Tier 2** runs the phases minimally (brief plan, one plan-review round max, generated report without Human Summary, one blockers-only pass, no human gate). **Tier 3** runs them in full. Escalation t1→t2→t3 is free and unilateral (a `tier` record); de-escalation requires the human.

### Phase A: Plan and Review

1. **Choose next checklist item** per plan ordering.
2. **Discover** -- investigate relevant code first. Read files, trace call sites.
3. **Write a seam plan** -- what changes, why, which files, what tests, risks, proposed plan modifications. Save to `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`. Acceptance criteria must be **decidable**: each names the exact check command (or concrete observable) that proves it.
4. **Reviewer reviews the plan** -- separate agent validates approach, risk, tier, scope. A criterion with no executable check is a plan-review blocker.
5. **Tier gate** (per **Approval Tiers**): Tier 2 starts on reviewer approval; Tier 3 needs explicit human approval first. (Tier 1 never reaches this phase — it has no plan.)

### Phase B: Implement and Review

6. **Implement the seam** -- code and tests per approved plan. A multi-slot plan (`commit_slots: N > 1`) is implemented slot by slot: for each intermediate slot `c1..c(N-1)`, in order -- run the slot's reviewed check with `seams verify --seam <id> --slot c<k>` (the CLI executes that row's Planned Commits command itself and stamps slot provenance; `--slot` rejects a caller-supplied command), record the `committing --slot c<k>` intent, create the commit, then record `committed --slot c<k> --source commit:<sha> --evidence <run-id>` (evidence validated at record time). `seams state` prints exactly one legal slot command at a time -- copy it; never compute slot numbers. Slot commits are local-only pre-publication work products sanctioned by the approved plan; nothing is pushed or published before report review. The final slot `cN` is implemented and **staged, not committed**.
7. **Verify against the plan's acceptance criteria (evidence-first)** -- the verifier-reporter takes the approved plan + the verification packet (`seams diff <seam-id> --packet`) as its only inputs -- never the implementer's narrative. For each criterion: a `current` passing evidence run is **audited and cited**; anything stale or absent is **executed now** via `seams verify`. Any FAIL routes that row directly to the implementer -- no report exists yet to rewrite. When every required check passes, the verifier-reporter records `verified --evidence <run-id>`; on a multi-slot seam that record becomes legal only once all `N-1` intermediate slots are recorded.
8. **Generate the seam report** -- `seams report --seam <id> --from-verification` assembles it deterministically from the ledger + packet (binding stamp, per-criterion PASS/FAIL/N-A table with evidence run-ids, diff manifest, slot records, evidence runs) at `.seams/{issue}/NNNN-{ids}-{slug}-report.md`. The verifier-reporter then authors exactly two sections via `--patch`: **Human Summary** and **Risk Notes and Deferred Cleanup** (per **Seam Report Format**).
9. **Stage** only files in this seam (multi-slot: the final slot's files).
10. **One adversarial pass, blockers-only** -- a single review with an enumerated four-point charter: evidence authenticity, criteria coverage, scope/blast radius, Human Summary accuracy. Blockers route to the implementer (code) or regenerate + re-author the summary (prose) and re-pass **once**; everything else rides as `approved_with_notes`. Findings outside the charter are illegal; format/length findings are lint territory (`seams matter --check`), never review findings.
11. **Approve and commit** -- after the pass (human for Tier 3), commit with a message explaining the why. On a multi-slot seam this commit **is** the final slot `cN`; the CLI requires every recorded slot SHA to be an ancestor of it.
12. **Propose the next seam** -- name the next checklist item and what its plan covers.

### Plan-Only Seams

Some seams correct the plan, no code -- e.g. discovery reveals a checklist item already satisfied. Still write a seam plan, get it reviewed, apply the update. No seam report -- no code diff.

### Research Seams (burn-up mode)

Spike-first sessions (marker `workflow = "spike-first"` in `seams.toml`) invert the order: the master plan starts as a near-empty **draft** whose goal is a question, and evidence accretes into it. While the plan is a draft (`phase: plan_draft`):

- **The report is the research seam.** No seam plan, no review gate before carving: open a report (`seam_kind: research`, one inquiry per report, the question in front matter) and record `started`; close it with findings and record `complete`. Refuted hypotheses are findings -- recorded once, never re-explored.
- **Inquiry-boundary granularity.** A report stays open while messages continue one question; a new question closes it and opens the next. Pure steering messages produce no artifacts.
- **Proposed items accrete for free.** Findings append checklist items to the draft plan without a review event. Checklist IDs are append-only even in a draft.
- **The gate stays hard.** Implementation (and plan-only) seams still require the approved, digest-current master plan; the ledger rejects them under a draft. Research that starts editing code is boundary drift -- stop and pivot.
- **Two legitimate exits.** Either the draft is submitted for review (every item citing research reports already in the ledger) and the session pivots to classic burn-down, or the question is answered, `done=true` is set, and the research reports are the deliverable. Ending without a plan review is success, not abandonment.

Plan-first sessions are untouched: without the spike-first marker there is no `plan_draft` phase and no research records.

## Cold-Start Protocol

Every session starts fresh. Catch up from deterministic context, then read only
what your role needs:

1. Your role prompt and shared process docs.
2. For the coordinator, the preloaded `seams state`, `seams progress`, and
   `seams tools` packets; for a specialist, the relevant packet lines in its
   coordinator briefing.
3. Config files (tiers, verification, branching, CI review).
4. The plan and relevant seam artifacts named by that context.

At coordinator startup, identify the next action from durable state. Do not run
generic git status, log, or branch probes merely to orient; targeted git
inspection belongs to the stage owner when the actual operation requires it,
especially commit reconciliation. A tools snapshot (or inherited capability
lines) is a closed-world, PATH-only declaration: `seams` is baseline required,
every helper is explicit, and none of the lines proves auth, version, network,
or service readiness. Pass the baseline `seams` line to every specialist and do
not re-probe it.

Cold starts are launch-mode-appropriate: mid-session coordinator starts
reconstruct durable facts from preloaded `seams state` + `seams progress` and
helper presence from preloaded `seams tools` (plus any `seams.toml` hints). Only
when the focused stage is `handoff`, coordinator startup also injects one
separate volatile `seams handoff` packet. Its full-ledger-commit and immutable head/base range proof controls whether to
publish, watch the selected seam PR, record the selected base PR, reconcile a
merge, or fail closed. Branch names
never identify the handoff PR. Resolution is focused-only and does not globally
scan older handoffs hidden by a newer seam. Pre-session starts (no `.seams/`
yet) work from the `seams {url|text}` argument payload and fetched issue/PR
context instead. No launch mode requires the user to re-explain anything already
captured.

This pattern is deliberate: prevents context window degradation, forces documentation good enough for a fresh agent to pick up mid-stream.

## Scope Control

Agents never silently add work to the checklist. On discovering something unexpected:

1. Flag what was discovered.
2. Explain why it matters.
3. State whether it blocks the current seam or defers.
4. Wait for confirmation before adding to the checklist.

New items get stable IDs, tracked like everything else. Proposed scope changes go in the seam plan's "Proposed Plan Changes" section, reviewed before taking effect.

## Plan Maintenance

Plan document is the committed source of truth, and once approved it is **immutable outside the seam process**:

- Plan changes are proposed in seam plans and applied only via an approved `plan_only` seam; any other edit makes the plan's approval stale and forces full re-review (`seams state` routes it back).
- No agent edits the plan document directly outside a reviewed seam.
- Progress, checklist rollup, and traceability are **derived, not written**: each seam plan's static `checklist_ids` plus the ledger's commit/handoff records let `seams progress` report exactly which checklist items shipped, in which seam, at which commit. Ticking a checklist item never requires editing the approved plan.
- Each checklist item in the plan: goal, why it matters, expected code areas, risks/open questions, and a stable `CH-NNN` ID that seam artifacts reference.

## Mid-Implementation Divergence

If the implementer realises mid-implementation the approved plan is wrong -- different approach, unexpected constraint, scope change -- **stop and flag**. Don't quietly adjust. The plan was reviewed; changing direction without re-review undermines the gate.

Write an amended seam plan, get it re-reviewed, then continue.

Slot slicing is a partial exception, because the Planned Commits table is the planner's expected shape rather than part of what the human approved. If implementation shows the slicing is wrong, the implementer may **re-cut the unrecorded slots in flight** -- move work between them, resequence what lands where -- without re-review, provided the seam's scope is unchanged, every commit still carries its own verification evidence, and no slot's reviewed check is weakened. The rows will then diverge from the ledger's `slot_row` snapshots; that divergence is an advisory note, and the seam report explains it.

The **number** of slots follows the approval binding, not a byte rule. Slot ids are positional (`c1..cN` in order) and the CLI holds implementation at `slot_commit` until exactly `N-1` intermediate slots are recorded. Projection-bound approvals exclude `commit_slots` and the Planned Commits section from both approval digests, so merging or splitting **unrecorded** slots never stales the human's approval. The reviewer's digest additionally binds the table's verification-command multiset: a re-cut that adds, drops, or edits any slot command stales the reviewer's approval and routes back to plan review; a re-cut that keeps the same commands re-gates nobody. Any plan edit outside those slot surfaces stales both approvals. (Approvals recorded before projection binding are whole-file-bound; any byte edit stales them.) One record still closes one slot -- no record closes two at once, and no merge-range form exists. Recorded slots stay recorded -- you cannot un-commit -- so if a recorded commit is itself wrong, supersede the seam.

## Deferred Cleanup

Brownfield work often needs temporary bridge code. Track every instance per the `// TODO @agent: CH-XXX` rule in **Quality Standards** ("Deferred Cleanup Accountability"). No temporary code without a named owner and removal plan.

## Completion Criteria

A checklist item is complete only when:

- Seam plan written and reviewed.
- Code implemented (if applicable).
- Every plan acceptance criterion executed or cited (PASS, or N-A with a stated reason), the report generated from that evidence, and the single blockers-only pass recorded (if code changed).
- Verification run.
- Every planned slot's commit recorded (multi-slot seams; the final slot is the post-approval commit).
- Seam staged and committed.
- The PR was proven to own the full ledger-recorded commit range; required CI and automated-review handoff is complete (an OPEN seam PR alone is only watch-ready, while a MERGED PR requires reconciliation).
- Every boundary above recorded in the ledger (`seams record`), so `seams progress` shows the seam as shipped without any plan-document edit.
