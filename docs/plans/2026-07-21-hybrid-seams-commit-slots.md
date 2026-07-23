---
artifact: master_plan
issue: hybrid-seams
title: "Hybrid seams: checklist-item seams with planned commit slots"
created_by: design-session-distillation
created_at: "2026-07-21"
---

# Hybrid seams: checklist-item seams with planned commit slots

- **Issue:** hybrid-seams — the full plan/review/report/review cycle per
  commit is expensive and overzealous for multi-commit checklist items.
- **Date:** 2026-07-21
- **Verified against:** `main` @ `2242533` — line numbers may drift; **prefer
  symbol/function names** over line numbers throughout.
- **Rationale:** distilled from a design conversation (pi session,
  2026-07-21). Where a Locked Decision reverses an earlier idea, the
  discarded alternative is named so it is not re-proposed.

## Overview / Problem

Today a seam is defined as **one reviewable commit**, and every seam pays the
full ceremony: seam plan + adversarial plan review, implementation, targeted
verification, seam report + adversarial report review, commit, handoff. For a
checklist item that naturally decomposes into 3–4 small commits, that is 6–8
adversarial review passes plus two artifacts per commit — most of them
re-litigating context the plan review already established.

The expensive part of the loop is not the commits; it is the **review gates**.
The safety property that actually matters is narrower than "every commit is
adversarially reviewed before it exists": it is **nothing leaves the machine
(PR/handoff) without adversarial review**. Intermediate commits on a local
seam branch are cheap to fix or reslice before handoff.

This plan introduces a **hybrid granularity**: the seam becomes the checklist
item. Its seam plan enumerates the ordered commits ("slots") it will produce,
each with its own scope and minimal verification command. The implementer
carves one slot at a time — implement, run the slot's minimal verifier,
commit, record. When every slot is recorded, the seam closes with **one**
extended verification pass, **one** seam report, and **one** adversarial
report review over the cumulative diff, then handoff as today.

A checklist item that is genuinely one commit degenerates to exactly the
current process (one slot), so nothing is lost at the small end.

This plan also sweeps the **residual items from `todo.md`** (the
`seams record` consolidation). That consolidation is substantially shipped —
`seams record`, the single `legal_records_for` routing function, demoted
static front matter, and ledger-derived `seams progress` all exist in
`bin/seams.sh` — but a handful of loose ends remain and are folded into the
checklist here so `todo.md` can be retired.

## Goals

- One plan review and one report review per **checklist item**, not per
  commit, without weakening the handoff gate.
- Each intermediate commit still lands green: every slot names its own
  minimal verification command in the reviewed plan, and the implementer runs
  it before committing.
- Cold-start safety improves: a fresh implementer or coordinator learns
  "which slot am I on" from `seams state` / `seams progress`, derived from
  repeatable ledger records — no memory, no prose.
- The planned-commit list is part of the reviewed, digest-bound plan:
  deviating from it is boundary drift, caught by the same amend/re-review
  mechanism as any other mid-implementation divergence.
- Tier semantics preserved: Tier 3 gets explicit human sign-off on the slot
  list before implementation and the e2e verifier at seam close.
- `todo.md` residuals verified, fixed, and the file retired.

## Non-Goals

- No change to the master-plan lifecycle, burn-up/research mode, or the
  handoff/PR machinery.
- No per-slot adversarial review, per-slot reports, or per-slot artifacts —
  that would rebuild the ceremony this plan removes.
- No new public mutation command. Slots ride on the existing `seams record`
  vocabulary (`committed` becomes repeatable with a `--slot` qualifier).
- No retroactive migration of in-flight seams; existing single-commit seams
  are already the degenerate case.

## Locked Decisions

1. **Seam = checklist item; commits = slots.** A seam plan gains a required
   **Planned Commits** section: an ordered list `c1..cN`, each slot with a
   one-line scope, the files/symbols it touches, and the minimal verification
   command that must pass before that slot's commit. *Discarded alternative:*
   keeping seam = commit and adding a lighter "micro-seam" artifact — that
   creates a second artifact type and a second review lane; the ceremony
   returns under a new name.

2. **Slot count is static, digest-bound plan content.** The plan's front
   matter carries `commit_slots: N` (static identity metadata, consistent
   with the demoted-front-matter rule). The CLI validates `--slot cX` against
   `1 <= X <= N` and enforces order (c2 cannot be recorded before c1).
   Changing the slot list means editing the plan, which stales its approval
   digest and routes it back to review — the existing safety property does
   the enforcement for free. *Discarded alternative:* tracking slots in
   `seams.toml` or a side file — rejected for the same reason checklist state
   was (todo.md Design Decision #1): one ledger, one truth.

3. **`committed` becomes repeatable with `--slot`.** Ledger vocabulary:
   `seams record <plan> --outcome committed --slot cN --source commit:<sha>`,
   with the existing SHA validation (`rev-parse` + ancestor check). One
   `started` record opens the seam as today; there is **no** per-slot
   `started` (the next unrecorded slot is unambiguous from the ledger).
   `legal_records_for` emits exactly one legal `committed` invocation at any
   time — the next slot — so `seams state` stays copyable and agents never
   compute slot numbers. When slot cN is recorded, routing advances to
   extended verification → report, exactly where today's single `committed`
   routes. For `commit_slots: 1` (or the field absent, the default) the
   `--slot` flag is not required and behavior is byte-compatible with today.

4. **The handoff gate is unchanged and is the safety argument.** No PR, no
   push, no handoff record until the seam report over the cumulative diff
   (`merge-base..HEAD` of the seam branch) is adversarially reviewed and
   approved. Intermediate slots are local-only; a defective slot is repaired
   by a later slot or an amended plan before anything leaves the machine.

5. **Deviation from the slot list = amended plan, re-review.** Needing a
   commit not in the list, or materially re-scoping a slot, triggers the
   existing Mid-Implementation Divergence rule: stop, amend the plan,
   re-review. The one sanctioned in-flight flexibility: **merging two
   adjacent remaining slots into one commit** when implementation shows the
   split was artificial — recorded via `--details` on the `committed` record,
   no re-review. Splitting a slot, adding a slot, or reordering always
   re-reviews. *Discarded alternative:* fully advisory slot lists — rejected;
   an unenforced list decays into prose, and the plan reviewer's scrutiny of
   the slicing becomes theater.

6. **Slot cap: 5.** A plan proposing more than 5 slots is a signal the
   checklist item should be split; the seam plan reviewer rejects it. This is
   a review rule, not a CLI hard limit.

7. **Tier interaction.** Tier 1/2: hybrid by default; slot minimal verifiers
   per slot, extended verify (seam-verifier) at close. Tier 3: the human
   approval that already gates Tier 3 implementation explicitly covers the
   slot list; seam close adds the e2e verifier per existing Verification
   Policy. Tier 3 seams get no exemption from Decision 5 — any slot deviation
   returns to the human. *Discarded alternative:* keeping per-commit reports
   for Tier 3 — the human gates entry and the e2e verifier gates exit; a
   per-slot report between them adds artifacts, not safety.

8. **Extended verification is a distinct close step.** After the final slot:
   run the full verification loop (and e2e verifier where tier demands),
   record `verified`, then write the seam report. Slot-level minimal
   verification never substitutes for it, and the report reviewer checks that
   the extended pass actually ran (verifier session evidence in the ledger).

## Design

### Artifact and template changes

**`template/shared/seam-plan-format.md`** — new required section after
*Proposed Code Changes*:

```markdown
### Planned Commits

Ordered slots this seam will land. One row per commit.

| Slot | Scope (one line) | Files/symbols | Minimal verification |
|------|------------------|---------------|----------------------|
| c1   | ...              | ...           | `<command>`          |

Single-commit seams: one row. More than 5 rows: split the checklist item.
```

**`template/shared/front-matter.md`** — add `commit_slots: N` to the
seam-plan static fields (identity/description, written at creation, never a
lifecycle field). Default/absent means 1.

**`template/shared/seams-process.md`** — rewrite the Core Concepts seam
definition ("Seam: one checklist item landing as an ordered series of
planned, individually-green commits, reviewed as a unit at its boundaries")
and Phase B of the Execution Loop to the slot loop:

```
6. For each planned slot, in order:
   a. Implement the slot per the approved plan.
   b. Run the slot's minimal verification command.
   c. Stage only that slot's files; commit.
   d. Record: seams record <plan> --outcome committed --slot cN --source commit:<sha>
7. Run extended verification (full loop; e2e verifier per tier). Record verified.
8. Write one seam report over the cumulative diff. …(unchanged from here)
```

Completion Criteria gains "every planned slot's commit recorded in the
ledger".

**Agent prompts** (`template/pi/agents/`):
- `seam-planner` / `seam-scoper`: produce the Planned Commits section; slot
  scoping guidance (each slot independently green, ≤5 slots).
- `seam-plan-reviewer`: new review dimensions — is the slicing coherent, is
  each slot's minimal verifier honest and sufficient, is the count sane.
- `seam-implementer`: the slot loop; the merge-adjacent-slots allowance; the
  stop-and-amend rule for any other deviation; records its own `committed`
  per slot (evidence-owner rule).
- `seam-verifier` / `seam-e2e-verifier`: framed as the seam-close extended
  pass; must not be satisfied by slot-level minimal runs.
- `seam-report-reviewer`: validates the report against the cumulative diff
  and checks slot records line up with actual commits on the branch.
- `coordinator`: slot-aware progress narration; no new decisions.

Rebuild `build/pi/agents/` after template changes.

### CLI changes (`bin/seams.sh`)

- **Front-matter parse:** read `commit_slots` from the seam plan (default 1).
- **`cmd_record`:** accept `--slot cN` on `--outcome committed`; require it
  when `commit_slots > 1`; ignore/allow an explicit `--slot c1` when
  `commit_slots` is 1 or absent; reject out-of-range, out-of-order, and duplicate slots (idempotent re-record
  of the same slot+SHA stays a no-op, matching current behavior). Existing
  SHA validation applies per slot.
- **`legal_records_for`:** while unrecorded slots remain, emit the single
  next `committed --slot cN` invocation (use-when names the slot's scope line
  if cheaply available, else the slot id); after the last slot, route to
  `verified` exactly as the current post-commit path does.
- **`seams state`:** seam stage shows `implementing (c2/c4 committed)`;
  next_action is the copyable next-slot record command.
- **`seams progress`:** in-flight rows show slot fraction; shipped rollup
  unchanged (a seam ships at handoff, not per slot).
- **`seams diff` / report tooling:** cumulative seam diff = first slot's
  parent → last recorded slot (falls back to today's single-commit behavior).

### Ledger record shape

Reuses the existing JSONL record; `--slot` lands as a `slot` field on
`committed` records only. No schema version bump needed if absent-field reads
stay tolerant (they do — readers select on `outcome`).

## Residual `todo.md` items (audited 2026-07-21)

Verified already shipped (no work): `seams record` + routing function;
public `gate`/`transition`/`checkpoint` families absent from bin, templates,
build; front matter demoted (`template/shared/front-matter.md` rewritten);
`approved_with_notes`, `changes_requested --target`, `superseded`, `verified`
outcomes in the CLI; ledger-derived `seams progress`; record scenario tests
(`tests/seams-record-scenarios.sh`).

Still open, folded into the checklist below:

- **R1 — stale "progress notes" wording.** `template/shared/seams-process.md`
  (Core Concepts, Plan Document) still says the plan holds "progress notes",
  contradicting the immutable-plan/derived-progress model. Sweep docs/ for
  the same phrasing.
- **R2 — two-phase commit decision undocumented.** todo.md Design Decision #3
  called for porting `commit-started` → `commit-recorded`; the shipped CLI
  has a single `committed` record. Either implement the intent record or
  (preferred, given SHA validation makes reconciliation cheap) document the
  simplification as a locked decision and close it. The hybrid slot work
  touches the same code path, so decide before CH-003.
- **R3 — CLI-mediated traceability sync unresolved.** todo.md Design
  Decision #1's escape hatch (regenerate a marked traceability section in
  the committed plan + re-baseline digest atomically) was neither built nor
  rejected. Decide explicitly; if rejected, record why (cross-clone
  traceability comes from committed seam artifacts + `seams progress`).
- **R4 — retire `todo.md`.** Once R1–R3 are closed, replace the file with a
  pointer to this plan and the shipped state, or delete it.

## Checklist

- [ ] **CH-001 — Close todo.md residuals R1–R3.**
  Goal: fix the stale "progress notes" wording (template + docs), record the
  two-phase-commit simplification (or implement the intent record), and
  resolve the traceability-sync decision. Why: R2 blocks the `committed`
  code-path changes in CH-003; the rest is cheap while context is loaded.
  Areas: `template/shared/seams-process.md`, `docs/seams-process.md`,
  `todo.md` (decision notes), `bin/seams.sh` only if R2 lands as code.
  Risks: R3 may need a user call on cross-clone traceability — flag, don't
  assume.

- [ ] **CH-002 — Planned Commits in plan format and front matter.**
  Goal: `seam-plan-format.md` gains the Planned Commits section; front
  matter gains static `commit_slots`; `seam-plan-template.md` updated.
  Why: the reviewed slot list is the contract everything else enforces.
  Areas: `template/shared/seam-plan-format.md`, `front-matter.md`,
  `seam-plan-template.md`. Risks: none material — additive, default 1.

- [ ] **CH-003 — Slot-aware `committed` records.**
  Goal: `--slot` on `cmd_record`, `commit_slots` front-matter parse,
  order/range/duplicate validation, `legal_records_for` next-slot emission.
  Why: the ledger is the single source of slot progress; copyable
  next_action is what keeps agents out of the state machine.
  Areas: `bin/seams.sh` (`cmd_record`, `legal_records_for`,
  `artifact_lifecycle` readers). Risks: byte-compatibility for
  `commit_slots: 1` / absent-field plans must be provably unchanged
  (existing record scenarios as regression net).

- [ ] **CH-004 — Slot-aware read surfaces.**
  Goal: `seams state` slot-fraction stage + next-slot command; `seams
  progress` in-flight slot fractions; cumulative-diff support in the seam
  diff tooling. Why: cold-start "which slot am I on" is the headline
  restart-safety win. Areas: `bin/seams.sh` (`cmd_state`, `cmd_progress`,
  diff helpers). Risks: diff base selection when slot c1's parent is not the
  branch point (rebases) — pin to first recorded slot's parent SHA from the
  ledger.

- [ ] **CH-005 — Process doc rewrite.**
  Goal: `seams-process.md` (template + docs/) Execution Loop Phase B as the
  slot loop; seam definition, Completion Criteria, Mid-Implementation
  Divergence (merge-adjacent-slots allowance) updated. Why: the process doc
  is what every agent cold-starts from. Areas: `template/shared/
  seams-process.md`, `docs/seams-process.md`, `docs/seams-101.md`,
  `docs/running-a-session.md` where they restate the loop. Risks: keep the
  degenerate single-slot path reading exactly like today's process.

- [ ] **CH-006 — Agent prompt updates + rebuild.**
  Goal: planner/scoper produce slots; plan reviewer scrutinizes slicing and
  per-slot verifiers; implementer runs the slot loop and records own
  `committed` per slot; verifiers framed as seam-close extended pass; report
  reviewer checks slots vs branch commits. Rebuild `build/pi/agents/`.
  Areas: `template/pi/agents/*.md`, `build.sh`. Risks: prompt bloat — add
  the slot loop by reference to the process doc, not by duplication.

- [ ] **CH-007 — Tests.**
  Goal: scenario coverage — multi-slot happy path (record c1..c3, verified,
  report, handoff); out-of-order/duplicate/out-of-range slot rejection;
  `commit_slots: 1` and absent-field byte-compatibility; state/progress slot
  rendering; grep test that baked prompts mention slots only via the process
  doc. Areas: `tests/seams-record-scenarios.sh` (extend or sibling file),
  `tests/expected/`, fixtures. Risks: fixture churn — prefer a new fixture
  over mutating `already-setup-one-seam`.

## Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Longer unreviewed runway lets a bad early slot contaminate later slots | Rework across several commits before report review catches it | Agent may decide | Addressed — per-slot minimal verifiers + Decision 5 stop-and-amend; handoff gate bounds blast radius |
| Slot lists decay into vague scope lines the reviewer rubber-stamps | Slicing review becomes theater | Agent may decide | Addressed — CH-006 gives the plan reviewer explicit slicing/verifier dimensions; cap of 5 |
| `--slot` validation breaks single-commit compatibility | Every existing flow regresses | Agent may decide | Addressed — CH-003/CH-007 byte-compat requirement + existing scenarios |
| Merge-adjacent-slots allowance abused to skip re-review of real scope change | Unreviewed scope lands | Agent must check instructions | Addressed — allowance limited to adjacent *remaining* slots, `--details` required, report reviewer cross-checks |
| R3 traceability decision needs product input | Wrong default for cross-clone consumers | Agent must confirm with user | Open question |

## Verification

- `bash tests/seams-record-scenarios.sh` (and siblings) green, including new
  slot scenarios.
- `./build.sh` reproduces `build/` from templates; grep checks pass.
- Manual: a fixture seam with `commit_slots: 3` walked end-to-end via only
  `seams state` copy-paste, cold-restarting between slots.
