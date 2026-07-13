---
artifact: master_plan
issue: spike-first
title: "Spike-first SEAMS: burn-up mode, research seams, and mid-session adoption"
created_by: design-session-distillation
created_at: "2026-07-13"
---

# Spike-first SEAMS: burn-up mode, research seams, and mid-session adoption

- **Issue:** spike-first — SEAMS currently requires a master plan before any
  seam can exist; exploratory work (bug diagnosis, research, feasibility) has
  no honest home in the process.
- **Date:** 2026-07-13
- **Verified against:** `main` @ `d396210` — line numbers may drift; **prefer
  symbol/function names** over line numbers throughout.
- **Burn-up rationale:** this plan was distilled from a design conversation
  (pi session, 2026-07-13) that iterated the model from "convergence-gated
  explore mode" down to the much smaller shape below. Where a Locked Decision
  reverses an earlier idea, the discarded alternative is named so it is not
  re-proposed.

## Overview / Problem

SEAMS assumes the plan precedes the work. `seams state` literally has a
`needs_master_plan` phase (`run_state`, bin/seams.sh), and the ledger will not
unlock seam carving until an approved, digest-bound master plan exists
(`plan_supports_report`). That is the right shape for burn-down execution —
and the wrong shape for the work that *produces* plans: diagnosing a bug,
researching feasibility, answering "what is actually going on here?".

Today that work either happens outside SEAMS entirely (undurable — a crashed
session loses everything, and re-exploration is the most expensive token waste
there is), or it forces a speculative master plan written before the evidence
exists, which the process then treats as truth.

This plan adds a **burn-up mode**: the plan starts as a near-empty draft,
research seams accrete evidence and checklist items into it with zero review
ceremony, and the plan is reviewed **once** — at the moment it is submitted as
executable — after which classic SEAMS burn-down takes over unchanged. A spike
session may also legitimately end *without ever producing a plan*: the
findings are the deliverable.

## Goals

- Exploratory work gets SEAMS durability (ledger records, cold-start recovery,
  digest-bound evidence) without SEAMS ceremony (no per-step review gates
  while a human is in the loop).
- A refuted hypothesis is recorded once and never re-explored by a later
  session (hypothesis ledger).
- The plan-review that does happen is higher quality than today's: every
  checklist item cites a research report already in the ledger.
- Three on-ramps converge on identical state: `seams spike` (structured from
  turn one), master-plan-first (unchanged), and `/seams` mid-session adoption
  (retroactive — ad-hoc chat distilled into a backfill report + draft plan).
- "We never reached plan stage" is a recorded success, not an abandoned
  session.

## Current State (evidence)

- **Phases:** `run_state` computes `bootstrap_incomplete`, `needs_master_plan`,
  `seams_in_progress`, `finished` (bin/seams.sh:`run_state`). An unapproved
  master plan routes to `needs_master_plan` with next-action "get it
  reviewed"; there is no phase in which seams may run against an unapproved
  plan.
- **Seam kinds:** `validate_record_artifact` accepts `seam_kind` of
  `implementation | plan_only` only (bin/seams.sh:`validate_record_artifact`);
  `plan_supports_report` requires `seam_kind == implementation` plus
  digest-current review approval on the plan.
- **Ledger grammar:** `legal_records` (bin/seams.sh:`legal_records`) defines
  per-stage legal outcome/source pairs; evidence prefixes already include
  `agent-session:` — meaningful and resolvable because all 16 agent
  definitions run `persist_session: true` (transcripts kept for review).
- **Session close:** `seams set done true` refuses while any non-superseded
  seam is incomplete; `seam_is_complete` accepts a completed `seam_report` or
  a `plan_only` seam plan.
- **Workflows:** `setup` distinguishes exactly two entry shapes:
  `wf="master-plan-first"` and `wf="existing-plan"` (bin/seams.sh:`setup`).
- **Coordinator routing:** `run()` pre-injects `seams state` + `seams
  progress` into the coordinator kickoff; the coordinator routes on phase.
  Specialists share `template/shared/how-you-run.md`; support agents
  (`support-file-finder`, `support-callsite-tracer`, `support-pattern-scout`,
  `support-test-scout`, `support-claim-challenger`) already form a diagnostic
  toolkit but are currently invoked only inside plan-first specialist roles.
- **Plan immutability:** approval records bind the plan file's SHA-256 digest;
  edits make approvals stale and automatically route the plan back to review
  (`artifact_lifecycle` + `lc_*_current`). Immutability of the *approved* plan
  is mechanical; "draft" is simply a plan with no approval records yet.
- **Reports:** front matter is static identity only; lifecycle lives in the
  ledger (template/shared/front-matter.md). Reports carry `next_seam` — an
  existing precedent for emergent, report-driven planning.

## Desired End State

```
seams spike "flusher drops writes under load"
   │  scaffolds .seams/ (if needed); drafts master plan:
   │  goal = the question, CH-001 = "Spike: <question>"; phase: plan_draft
   ▼
burn-up loop — research seams (report-only, question-scoped)
   │  turn/inquiry opens a report with intent, closes it with findings
   │  proposed items accrete into the draft plan: free, no review
   ▼
EITHER  pivot: plan submitted → reviewed once against ledger evidence
   │            → approved → phase: seams_in_progress → classic burn-down
   OR    answered: question resolved, nothing to build
                → done=true from plan_draft; research reports are the deliverable
```

A cold start at any point reconstructs the whole arc from `seams state` +
`seams progress`, including *why* each checklist item exists — which
plan-first SEAMS cannot currently tell you.

## Locked Decisions

1. **Draft is a routing state, not a schema.** An unapproved plan already *is*
   the draft; no `status:` front-matter field, no new artifact type. A new
   `plan_draft` phase in `seams state` makes it workable instead of blocked.
   (Discards: `issue_brief` root artifact, `converged` ledger record, explicit
   explore mode — all from earlier design iterations.)
2. **Draft carving is opt-in per session.** `plan_draft` routing activates
   only when the session was scaffolded spike-first (a `seams.toml` marker set
   by `seams spike`). Plan-first sessions keep today's behavior exactly.
3. **The gate that stays hard:** implementation seams require an approved
   plan; a draft plan hosts research seams only. Draft→executable approval is
   the key that unlocks writing code.
4. **The report is the research seam.** Opened at inquiry start with the
   question in front matter (`started` recorded), closed at inquiry end with
   findings (`complete` recorded). No plan artifact per research seam; the
   declared question is the scope boundary.
5. **Inquiry-boundary granularity, not message-boundary.** A report stays open
   while messages continue one question; a new question closes it and opens
   the next. Pure steering messages produce no artifacts.
6. **Two legitimate exits.** Plan production is a *possible* output of a
   spike, never the goal. `done=true` must be reachable from `plan_draft`
   with zero implementation seams and no plan review ever having happened.
   All CLI/prompt wording must not imply that reaching plan stage is success
   — otherwise agents will manufacture checklist items to "finish properly".
7. **One timeline, one ledger.** Research and implementation seams share the
   id sequence and the records ledger; `seams progress` tells one continuous
   story.
8. **No second coordinator.** Research-mode behavior is a phase-routed prompt
   include, not a new agent (one prompt lineage; see how-you-run partial
   consolidation).
9. **No mutable-plan special-casing.** Draft edits are free precisely because
   drafts have no approvals to invalidate; the existing digest-staleness
   machinery is untouched. Post-approval amendments remain what they are
   today: stale approvals → re-review.
10. **`seams spike` is scaffolding, not mutation.** Like `setup`, it creates
    files and phase context; `seams record` remains the single mutating
    command.
11. **`/seams` mid-session adoption ends with a handoff.** It distills the
    current conversation into a backfill research report (ledger source:
    `agent-session:<current-session-id>`) plus a draft plan, confirms the
    distillate with the user *before* writing (verbal decisions are about to
    become locked decisions), then hands off to `cd <worktree> && seams run`.
    The adopting session does not become the coordinator.
12. **No fixing while diagnosing.** The boundary-drift mirror: a research seam
    that starts editing code must stop and convert the work into an
    implementation seam (which requires the approved plan, per decision 3).

## Invariants & Constraints

- Checklist IDs are append-only forever: never renumbered, never repurposed;
  a dropped item is marked dropped-with-evidence, not deleted.
- The plan's goal / success-criteria preamble is the fixed star; changing it
  after approval is a full re-review event, not a delta.
- Front matter stays static identity only; all new lifecycle facts (research
  seam records, submission) live in the ledger.
- Ledger grammar changes are additive; existing record types and stages are
  untouched.
- `bin/seams.sh` remains bash-3.2 compatible (no associative arrays) and
  keeps the batched hot paths (fm_load / load_ledger / digest_preload) —
  new per-seam work must not reintroduce per-field forks.
- Every state the process can be in must cold-start cleanly from
  `seams state` + `seams progress` alone.

## Definition of Done (applies to every seam)

- Scenario coverage in `tests/seams-skill-scenarios.sh` /
  `tests/seams-record-scenarios.sh` for any CLI behavior change, including
  `seams state --expect` assertions for new phases/stages.
- `./build.sh` renders cleanly after any prompt change; `manifest.txt`
  updated for any new shared file.
- Prompt changes follow writing-style.md and reuse shared partials rather
  than duplicating text into specialists.

## Checklist

> Ordering is a dependency hint (foundational first), not a seam sequence.
> Consistent with this plan's own thesis, CH-001 is expected to amend this
> checklist; amendments are free while this plan is a draft.

- [ ] **CH-001 — Dogfood spike (manual).** Hand-run one real bug-diagnosis
  session in the proposed shape — draft plan stub, question-scoped report-only
  seams, proposed-items accretion — using today's tooling plus hand edits.
  Acceptance: a friction log distilled into amendments to this checklist.
  Likely touches: docs only.
- [ ] **CH-002 — `seam_kind: research`.** Accept `research` in
  `validate_record_artifact`; report-only lifecycle (`started` → `complete`)
  in `legal_records`; document in front-matter.md (incl. `question` /
  `proposed_items` report fields). Acceptance: record scenarios cover the
  research lifecycle; digest-currency semantics for a report that accretes
  after `started` are explicitly resolved (see Risks). Likely touches:
  bin/seams.sh, template/shared/front-matter.md, tests.
- [ ] **CH-003 — `plan_draft` phase.** New phase in `run_state` (active only
  under the spike-first toml marker): legal moves are carve-research-seam and
  submit-plan-for-review. Acceptance: `seams state --expect plan_draft`
  scenario; plan-first sessions byte-identical to today. Likely touches:
  bin/seams.sh:`run_state`, tests.
- [ ] **CH-004 — Carving gate.** Research seams may run against a draft plan;
  implementation seams still require digest-current plan approval.
  Acceptance: record scenario proving an implementation seam is rejected
  under a draft plan and accepted after approval. Likely touches:
  bin/seams.sh (`plan_supports_report` / stage routing), tests.
- [ ] **CH-005 — Done from draft.** `seams set done true` legal from
  `plan_draft` when all research seams are complete; `finished` phase
  reachable with zero implementation seams. Acceptance: scenario for the
  answered-with-no-plan exit. Likely touches: bin/seams.sh, tests.
- [ ] **CH-006 — `seams spike` command.** Scaffolds setup (worktree per
  existing setup flow), writes the draft plan stub (goal = question, CH-001
  spike item), sets the spike-first marker; `wf="spike-first"` joins the
  workflow naming; help text carries the contract wording ("you may never
  reach plan stage; the findings may be the deliverable"). Acceptance:
  scenario from empty repo to `plan_draft` state. Likely touches:
  bin/seams.sh, tests, README.
- [ ] **CH-007 — Coordinator research mode.** Phase-routed include covering:
  inquiry boundaries (when to open/close a report; steering produces no
  artifact), proposed-items accretion, the two exits, no-fixing-while-
  diagnosing, breadth-first support-agent use. Acceptance: rendered
  coordinator carries the include only via the shared partial; build clean.
  Likely touches: template/pi/agents/coordinator.md, template/shared/ (new
  partial), build/, manifest.txt.
- [ ] **CH-008 — Progress rollup for research.** `seams progress` collapses
  completed research seams to a summary line ("research (n): …") and keeps
  open inquiries visible; optional expansion-vs-burn-down trend derived from
  ledger timestamps. Acceptance: byte-stable output scenarios. Likely
  touches: bin/seams.sh:`cmd_progress`, tests.
- [ ] **CH-009 — `/seams` mid-session adoption skill.** Setup + backfill
  research report (source `agent-session:<id>`) + distilled draft plan +
  user confirmation + handoff message. Acceptance: skill doc ships; one
  hand-run adoption session recorded as evidence. Likely touches: skill
  definition, docs.
- [ ] **CH-010 — Docs pass.** seams-process.md, front-matter.md,
  master-plan-template.md (draft accretion rules, append-only CH ids,
  fixed-preamble rule), README workflow matrix. Acceptance: docs match
  shipped behavior; no doc references review-before-carving for research
  seams. Likely touches: template/shared/, README.

## Out of Scope (Non-Goals)

- A second coordinator agent (decision 8).
- An `issue_brief` root artifact, convergence records, or any explore-mode
  state beyond the `plan_draft` phase (decision 1).
- Post-approval mutable-plan mechanics beyond what digest staleness already
  provides (decision 9).
- Automated turn classification (which messages warrant a report) beyond
  prompt guidance — coordinator judgment, revisited only if CH-001 shows it
  failing.
- Multi-issue / concurrent-spike sessions.

## Risks & Open Questions

- **Digest currency on accreting reports.** `started` binds a digest that
  goes stale as the report grows. Research seams avoid `verified`, but
  CH-002 must confirm `artifact_lifecycle` treats a stale `started` digest as
  harmless for the `complete` path, or relax it explicitly for
  `seam_kind: research`.
- **Report proliferation.** If inquiry-boundary judgment is poor, the skim
  index fills with confetti reports. CH-008's rollup mitigates display;
  CH-001 measures whether the prompt guidance is enough.
- **Plan tier at the pivot.** Does a plan synthesized from cited research
  default to a lower review tier (evidence already vetted) or the same tier
  as today? Resolve during CH-001/CH-003.
- **Do research reports need any review?** Current bet: no (human is in the
  loop during burn-up). If unattended spike sessions become a use case, the
  ceremony question reopens.
- **`/seams` distillation quality.** Items synthesized from chat risk vibes-
  based planning; the skill must mark unconfirmed items as needing a
  confirming spike. Claim-challenger at pivot review is the backstop.
- **Marker naming.** Exact `seams.toml` key for the spike-first marker
  (`workflow = "spike-first"` vs `mode`) — decide at CH-006, keep additive.

## Verification Strategy & Success Metrics

- Scenario tests for every new phase, stage, record, and gate (state
  `--expect`, record-scenarios for research lifecycle and both exits).
- Byte-diff discipline: plan-first sessions must produce byte-identical
  `state`/`progress` output before and after this work.
- One end-to-end dogfood spike session (CH-001) and one `/seams` adoption
  session (CH-009) recorded as evidence in this plan's ledger.
- Success metric: a cold session resuming a half-finished spike answers
  "what was already ruled out?" from `seams progress` alone, with zero
  re-exploration.

## Rollback / Safety

Fully additive: new phase and seam kind activate only under the spike-first
marker; no schema migration; existing sessions and plan-first workflows are
untouched. Rollback = stop scaffolding spike-first sessions; existing spike
sessions remain readable (ledger grammar is additive, never reinterpreted).

## Progress Log

(append-only; maintained through the seam process)
