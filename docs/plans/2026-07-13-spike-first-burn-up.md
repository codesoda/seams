---
artifact: master_plan
issue: spike-first
title: "Spike-first SEAMS: burn-up mode, research seams, URL-first entry, and session hints"
created_by: design-session-distillation
created_at: "2026-07-13"
updated_at: "2026-07-14"
---

# Spike-first SEAMS: burn-up mode, research seams, URL-first entry, and session hints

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

A secondary friction point, observed in practice: `seams setup` is a
multi-step ceremony that must complete before any discovery begins. By the
time the coordinator starts and fetches the issue, the user has already
committed to a worktree, branch, and DB tier — without yet knowing whether
the issue is ready for work, blocked on a product decision, or already
tracked by an existing session. The right order is *discover then commit*,
not *commit then discover*. This plan therefore also folds `seams setup`
into the main `seams` entry point: `seams {url|text}` gathers context
deterministically, surfaces blockers before provisioning, and derives all
setup parameters from what it finds.

## Goals

- Exploratory work gets SEAMS durability (ledger records, cold-start recovery,
  digest-bound evidence) without SEAMS ceremony (no per-step review gates
  while a human is in the loop).
- A refuted hypothesis is recorded once and never re-explored by a later
  session (hypothesis ledger).
- The plan-review that does happen is higher quality than today's: every
  checklist item cites a research report already in the ledger.
- Three on-ramps converge on identical state: `seams {url|text}` (structured
  from turn one), master-plan-first (unchanged), and `/seams` mid-session
  adoption (retroactive — ad-hoc chat distilled into a backfill report +
  draft plan).
- "We never reached plan stage" is a recorded success, not an abandoned
  session.
- The `seams setup` ceremony is eliminated as a prerequisite: `seams
  {url|text}` is the universal entry point; context is gathered
  deterministically from the argument, defaults are derived from the
  environment, and provisioning happens silently after a single confirmation
  screen.
- Unresolved blockers (product decisions, missing prerequisites) are surfaced
  during intake — before any worktree or infrastructure is created — so the
  user can decide whether to proceed with zero side effects.
- User-authored hints are durably stored in `seams.toml` and injected into
  every coordinator start, giving the user a persistent mechanism to narrow
  scope, add context, or correct assumptions without editing agent templates.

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
seams "flusher drops writes under load"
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

For mid-session cold starts (`.seams/` exists), the whole arc reconstructs
from `seams state` + `seams progress`, including *why* each checklist item
exists. For pre-session cold starts (no `.seams/` yet), the bootstrap context
is the argument payload and fetched issue or PR data instead — see
URL-First Entry below.

### URL-First Entry

`seams` can be invoked in a few ways. The entry point is always the same
binary; routing happens internally based on what was passed and what the
environment contains.

**Launch paths:**

```
seams https://github.com/.../issues/605   → GitHub issue intake
seams https://github.com/.../pull/123     → GitHub PR continuation
seams https://some-other-url              → catch-all intake agent
seams "memory leak in the flusher"        → spike session
seams              (in worktree)          → resume, zero prompts
seams              (no config)            → first-use prompt
```

**What it checks, in order:**

Before routing anywhere, `seams` reads the environment:

1. Is there a `.seams/seams.toml` reachable from the current directory?
   → resume immediately, no questions asked.
2. What was passed?
   - Recognised URL pattern → fetch context via `gh` CLI
   - Plain text → spike question
   - No argument → "What are we working on?"
3. Does an existing local session already track this issue or PR?
   → offer resume before creating anything new.
4. What does the fetched context reveal? (blockers, session-type signals,
   linked prior work)

All context gathering completes before any infrastructure is created. A blocker
found at intake — unresolved product decision, missing auth, wrong repo — lets
the user exit with zero side effects. Worktree creation is the point of no
return.

The coordinator bootstrap context is launch-mode-appropriate:
- **Pre-session** (no `.seams/` yet): URL/text argument + fetched issue or PR
  payload + hints from `seams.toml` (if it was written during intake)
- **Mid-session** (`.seams/` exists): `seams state` + `seams progress` + hints
- **Resume**: same as mid-session

**Where each path lands:**

For a **GitHub issue URL**:

```
seams https://github.com/.../issues/605
  │
  ├─ fetch: title, labels, comments (gh CLI)
  ├─ existing local session for GH-605?
  │     YES → "Found existing session at <path> — resume? [Y]"
  │     NO  → confirmation screen with derived defaults:
  │             Branch:   feat/gh605
  │             Worktree: .worktrees/gh-605
  │             Config:   docs/seams_config  [auto-detected]
  │             Type:     spike  [recommended — unresolved decision detected]
  │             Hint:     __________________________ (optional, enter to skip)
  ├─ provision: worktree, agent bake, setup hook
  └─ start coordinator with hints injected
```

Blockers (e.g. "unresolved product decision" in labels or comments) are
surfaced on the confirmation screen before the worktree is created.

For a **GitHub PR URL**:

```
seams https://github.com/.../pull/123
  │
  ├─ fetch: PR details, branch name, status (gh CLI)
  ├─ local worktree for PR branch?
  │     WITH .seams/ and master_plan set → resume immediately
  │     WITH .seams/ but no master_plan  → "no plan yet — continue setup? [Y]"
  │     WITHOUT .seams/                  → "adopt this PR into SEAMS? [Y]"
  │     NOT FOUND locally                → "create worktree, or read-only discovery?"
  └─ proceed on confirmation
```

For an **unrecognised URL**:

```
seams https://some-other-url
  │
  ├─ unrecognised → catch-all intake agent
  │     → explore, scaffold .seams/ with intake note or first research seam
  │       entry (agent must leave an artifact; exiting empty is a bug)
  └─ "Session created at <path> — run 'seams' to continue."
```

For **plain text**, the argument becomes the spike question; a draft plan stub
is written with it as the goal and `CH-001 = "Spike: <question>"`.

### Session Hints

A `hints` array in `seams.toml` persists user-authored context across every
coordinator start for the session:

```toml
hints = [
  "Focus on TeamDetail surface first — ignore org-level for now",
  "Schema from GH-582 (merged) is the relevant prior work"
]
```

Hints are injected as `<user-message>` blocks in the coordinator bootstrap:

```
In addition to these instructions, the user has also said:
<user-message>Focus on TeamDetail surface first — ignore org-level for now</user-message>
<user-message>Schema from GH-582 (merged) is the relevant prior work</user-message>
```

At coordinator start, `[seams] injecting N user hint(s)` is logged when N > 0;
no log line when the array is absent or empty.

Commands:

```
seams hint "text"   → append to hints[] in seams.toml
seams hint          → interactive manager: list, add, mark for removal, apply
```

The interactive `seams hint` UI: numbered list, space or number toggles a
removal mark, `a` adds a new hint inline, enter applies (hard-deletes marked
items from `seams.toml`), `q` cancels with zero changes. Mark-then-apply:
no mutations until the user confirms with enter.

## Locked Decisions

1. **Draft is a routing state, not a schema.** An unapproved plan already *is*
   the draft; no `status:` front-matter field, no new artifact type. A new
   `plan_draft` phase in `seams state` makes it workable instead of blocked.
   (Discards: `issue_brief` root artifact, `converged` ledger record, explicit
   explore mode — all from earlier design iterations.)
2. **Draft carving is opt-in per session.** `plan_draft` routing activates
   only when the session was scaffolded spike-first (a `seams.toml` marker
   set during intake when the session type resolves to `spike`). Plan-first
   sessions keep today's behavior exactly.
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
10. **Intake scaffolding is not mutation.** Creating files, the draft plan
    stub, and phase context during intake (URL-first or plain-text) are setup
    operations; `seams record` remains the single mutating command for all
    post-start state transitions.
11. **`/seams` mid-session adoption ends with a handoff.** It distills the
    current conversation into a backfill research report (ledger source:
    `agent-session:<current-session-id>`) plus a draft plan, confirms the
    distillate with the user *before* writing (verbal decisions are about to
    become locked decisions), then hands off to `cd <worktree> && seams run`.
    The adopting session does not become the coordinator.
12. **No fixing while diagnosing.** The boundary-drift mirror: a research seam
    that starts editing code must stop and convert the work into an
    implementation seam (which requires the approved plan, per decision 3).
13. **URL-first entry absorbs `seams setup`.** `seams {url|text|nothing}` is
    the single user-facing entry point; `seams setup` is demoted to a
    documented escape hatch for scripts and CI. The command infers intent
    from the argument — it never presents a blank "what do you want to do?"
    prompt when the argument provides enough signal.
14. **Discover before commit.** Context gathering (URL fetch, `gh` CLI,
    worktree scan) completes before any infrastructure is created. A blocker
    found at intake — unresolved product decision, wrong repo, missing auth —
    can be declined with zero side effects. Worktree creation is the
    point of no return.
15. **Resume-first.** When a URL or issue reference is provided, the first
    action is checking whether an existing local session already tracks it.
    If found, resume is offered before new-session creation. `seams` with no
    args inside a worktree with `seams.toml` resumes immediately with zero
    prompts.
16. **One confirmation screen, not sequential prompts.** All derived setup
    parameters are displayed simultaneously; the user confirms in one
    keystroke or edits specific fields. The hint field appears inline at the
    bottom of the same screen (optional). A sequential prompt-waterfall is a
    regression.
17. **Hints are durable session context, not one-time messages.** Stored as a
    `hints` array in `seams.toml`, injected at every coordinator start (not
    only the first) as `<user-message>` tags. Managed via `seams hint`:
    `seams hint "<text>"` appends; no-arg `seams hint` opens the interactive
    manager.
18. **Hints are true-deletable.** Unlike ledger records, hints are steering
    notes, not evidence; they are not append-only and not ledger-tracked.
    The `seams hint` manager may hard-delete them from `seams.toml`.
    `git log seams.toml` provides history for anyone who needs it.
19. **Unknown URLs fall through to a catch-all intake agent.** Unrecognised
    URL types are not errors; they route to a general intake agent that must
    explore context, scaffold `.seams/` with findings (at minimum an intake
    note or first research seam entry), and emit a specific handoff message
    naming the created path. A catch-all that exits with no artifact is a
    bug, not an edge case.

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
- Every state the process can be in must cold-start cleanly from context
  appropriate to its launch mode: `seams state` + `seams progress` + hints
  for mid-session starts; the argument payload (URL/text) and any fetched
  issue or PR data + hints for pre-session starts. No launch mode requires
  the user to re-explain anything already captured.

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
- [ ] **CH-006 — Plain-text spike intake.** When `seams` receives a plain-text
  argument: derive a branch slug from the text; write a draft plan stub (goal
  = question, CH-001 = "Spike: <question>"); set the spike-first marker
  (`wf="spike-first"` in `seams.toml`); carry contract wording in help text
  and confirmation screen ("you may never reach plan stage; the findings may
  be the deliverable"). This is the destination for the plain-text routing
  branch in CH-011. Acceptance: scenario from plain-text arg to `plan_draft`
  state. Likely touches: bin/seams.sh, tests, README.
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
- [ ] **CH-011 — URL-first universal entry point.** `seams [url|text|nothing]`
  detects argument type and routes: known URL → dedicated handler; no-arg in
  worktree with `seams.toml` → resume; no-arg with no config → first-use
  prompt; plain text → spike; unknown URL → catch-all. `seams setup` demoted
  to escape hatch with updated help text ("for scripts/CI — prefer `seams`
  directly"). Acceptance: scenario for each routing branch; `--help` updated.
  Likely touches: bin/seams.sh, README, tests.
- [ ] **CH-012 — GitHub issue intake.** On issue URL or bare issue ref: fetch
  via `gh issue view`; extract title, labels, comments; derive branch prefix,
  branch name, worktree path; detect project config from repo root; infer
  session type (spike vs full SEAMS) from label and comment signals (e.g.
  "needs-decision" label or unresolved-decision language in comments). Single
  confirmation screen replaces sequential prompts. Acceptance: scenario from
  issue URL to `plan_draft` state via one-screen confirm; blocker-signal test
  (label/comment pattern triggers spike recommendation). Likely touches:
  bin/seams.sh, tests.
- [ ] **CH-013 — GitHub PR continuation.** On PR URL: fetch PR details and
  branch name via `gh pr view`; scan for existing local worktree matching the
  branch; route: found with `.seams/` and `master_plan` set → resume; found
  with `.seams/` but no `master_plan` → prompt to complete setup; found
  without `.seams/` → adoption prompt; not found locally → offer
  worktree-create or read-only discovery. Acceptance: scenario for each of
  the four branches. Likely touches: bin/seams.sh, tests.
- [ ] **CH-014 — Unknown URL catch-all.** Unrecognised URL routed to a general
  intake agent that must: explore context, scaffold `.seams/` with an intake
  note or first research seam entry, and emit a specific handoff message
  naming the created path. A catch-all that exits leaving no artifact is a
  test failure. Acceptance: scenario with a non-GitHub URL that produces a
  verifiable scaffold and a specific handoff message. Likely touches:
  bin/seams.sh, agent definition or coordinator phase, tests.
- [ ] **CH-015 — Session hints.** `hints` array in `seams.toml`; `seams hint
  "<text>"` appends; hints injected as ordered `<user-message>` tags in
  coordinator bootstrap at every start; `[seams] injecting N user hint(s)`
  log line emitted when N > 0; no tag and no log line when array is absent or
  empty; hint field (optional) collected inline at end of setup confirmation
  screen. Acceptance: round-trip test (add hint → toml persists → coordinator
  bootstrap includes tag); empty-hints test (no tag, no log line). Likely
  touches: bin/seams.sh, coordinator bootstrap template, seams.toml spec,
  tests.
- [ ] **CH-016 — `seams hint` interactive manager.** No-arg `seams hint`
  shows numbered hint list; space or number toggles a removal mark; `a` opens
  inline add prompt; enter applies (hard-deletes marked items from
  `seams.toml`); `q` cancels with zero changes to the file. Acceptance: add
  scenario; remove scenario; cancel scenario (toml byte-identical after
  cancel). Likely touches: bin/seams.sh, tests.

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
- `seams setup` as a primary user-facing entry point (CH-011 demotes it to a
  documented escape hatch for scripts and CI).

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
- **`gh` CLI auth dependency.** Issue and PR intake requires `gh` to be
  authenticated. The CLI must detect missing or expired auth at intake time
  and surface a clear error with remediation steps, not fail silently at
  worktree-create time. Likely resolution: `gh auth status` check before any
  `gh` call; graceful fallback to manual entry if `gh` is absent.
- **Conflicting sessions for the same issue.** Two worktrees on the same
  machine (or two machines) may independently track the same issue URL.
  Resume-first mitigates the within-machine case; cross-machine conflicts are
  out of scope, but `seams.toml` should record the canonical worktree path so
  `seams state` can warn if the CWD does not match.
- **Catch-all agent quality.** If the handoff message is vague or the scaffold
  incomplete, the `seams` relaunch feels disconnected from prior work. The
  "must leave an artifact" rule is the guard, but the artifact content matters
  as much as its presence; a near-empty intake note is technically compliant
  but practically useless.
- **Hint injection ordering.** If hints accumulated over time contradict each
  other, later hints must take precedence. The array is append-ordered; later
  hints appear lower in the injected block. If ordering confusion arises,
  the `seams hint` manager should display timestamps and allow reordering.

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

- **2026-07-14 — implementation pass (CH-002…CH-008, CH-010…CH-016).**
  - CH-002: `seam_kind: research` accepted on seam reports; report-only
    `started` → `complete` lifecycle in `legal_records`; stale `started`
    digest explicitly harmless on the accreting-report path; documented in
    front-matter.md (`question` / `proposed_items`).
  - CH-003: `plan_draft` phase in `run_state`, active only under
    `workflow = "spike-first"`; `seams state --expect plan_draft` covered;
    plan-first routing untouched (spike marker gates every branch).
  - CH-004: carving gate in `seams record` — under a spike-first draft plan,
    non-research seam records are rejected with remediation; accepted after
    approval (scenario covers both sides).
  - CH-005: `seams set done true` legal from `plan_draft` once research seams
    are complete; `finished` reachable with zero implementation seams and no
    plan review.
  - CH-006: plain-text intake (`seams "<question>"`): slug derivation, draft
    plan stub (goal = question, `CH-001 — Spike: <question>`), spike marker
    `workflow = "spike-first"` (marker naming resolved: `workflow`).
  - CH-007: `template/shared/research-mode.md` partial (inquiry boundaries,
    accretion, two exits, no-fixing-while-diagnosing, breadth-first support
    use) included from the coordinator's `plan_draft` phase; build clean.
  - CH-008: `seams progress` collapses completed research seams into one
    `research (n): …` line; open inquiries stay visible in **In flight**;
    research seams excluded from burn-down anomaly ordering.
  - CH-009 (partial): `template/skills/seams-adopt/SKILL.md` shipped
    (distill → confirm-before-writing → scaffold → hand off); the hand-run
    adoption session remains outstanding.
  - CH-010: docs pass — seams-process.md (research seams, launch-mode
    cold-start invariant), front-matter.md, master-plan-template.md (draft
    accretion rules, append-only CH ids, fixed-preamble rule),
    master-plan-reviewer prompt (pivot review expectations), template README
    workflow matrix.
  - CH-011: universal entry router — issue/PR/catch-all/plain-text/no-arg
    routing; `seams setup` demoted to a scripts/CI escape hatch in all help
    text; `SEAMS_NO_RUN=1` stops intake after provisioning for scripts/tests.
  - CH-012: GitHub issue intake — `gh auth` guard with remediation,
    title/labels/comments fetch, blocker signals (labels + comment text)
    surfaced on the one confirmation screen, spike recommendation, derived
    branch/worktree/config defaults, optional inline hint, resume-first scan.
  - CH-013: PR continuation — all four branches (resume with plan / continue
    setup without plan / adopt without `.seams/` / create discovery worktree).
  - CH-014: catch-all intake — unrecognised URLs scaffold a session with an
    intake note (the artifact guarantee) and emit a specific handoff naming
    the created path.
  - CH-015: `hints[]` in seams.toml; `seams hint "text"` appends; ordered
    `<user-message>` injection into every coordinator kickoff;
    `[seams] injecting N user hint(s)` log line (none when empty); optional
    hint collected at the intake confirmation screen.
  - CH-016: interactive `seams hint` manager — numbered list, toggle marks,
    inline add, mark-then-apply hard delete, cancel leaves the file
    byte-identical.
  - Verification: `tests/seams-record-scenarios.sh` (new spike-first burn-up +
    plan-first guard scenarios), `tests/seams-skill-scenarios.sh` (help
    contract updated), new `tests/seams-entry-scenarios.sh` (intake routing,
    stubbed `gh`/`pi`, hint round-trip and manager) — all green; `./build.sh`
    clean; `manifest.txt` updated (research-mode partial, adoption skill).
  - Outstanding: CH-001 (manual dogfood spike) and the hand-run adoption
    session for CH-009 — both require a human-in-the-loop session.
