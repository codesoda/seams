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
- **Date:** 2026-07-21 (revised after master-plan review rounds 1–2)
- **Verified against:** `main` @ `57e0be7` — line numbers may drift; **prefer
  symbol/function names** over line numbers throughout.
- **Rationale:** distilled from a design conversation (pi session,
  2026-07-21), then re-grounded against current `main` after review. Where a
  Locked Decision reverses an earlier idea, the discarded alternative is
  named so it is not re-proposed.

## Overview / Problem

Today a seam is defined as **one reviewable commit** (`template/shared/
seams-process.md` Core Concepts), and every seam pays the full ceremony: seam
plan + adversarial plan review, implementation, verification, seam report +
adversarial report review, commit, handoff. For a checklist item that
naturally decomposes into 3–4 small commits, that is 6–8 adversarial review
passes plus two artifacts per commit — most of them re-litigating context the
first plan review already established.

The expensive part of the loop is not the commits; it is the **review
gates**. The safety property that actually matters is narrower than "every
commit is adversarially reviewed before it exists": it is **nothing leaves
the machine (push/PR/handoff) without adversarial review**. Intermediate
commits on a local seam branch are cheap to fix or reslice before anything is
published.

This plan introduces a **hybrid granularity**: a seam may span a whole
checklist item and declare, in its reviewed plan, the ordered commits
("slots") it will produce — each with its own scope and a minimal
verification command whose evidence is captured and ledger-bound. Slots
`c1..c(N-1)` are committed locally during implementation, one restart-safe
two-phase record pair (slot-named intent, then completion) each. The final slot `cN` lands through the **existing,
unchanged** report-owned commit path: extended verification, one seam report
over the cumulative diff, one adversarial report review, then the final
commit, push, PR, and handoff exactly as today. A legacy plan that declares
no slots keeps today's process: identical exit codes, stdout bytes, stderr
bytes, computed stages, and ledger records — except the FR-15 repair-lane
re-verification, which applies to every implementation seam — with row
parsing never invoked; the only new code executed is the field-presence
check and heading probe that detect the legacy case. No slot records
exist, and every current gate fires in its current place; a plan that
explicitly declares `commit_slots: 1` gains only the authoring lint of its
one-row table, with an identical lifecycle (see the compatibility rule in
Desired End State).

This plan also closes the residual items from `todo.md` (the `seams record`
consolidation) so that file can be retired; the audit is in **Current
State** below.

## Goals

- **One plan review and one report review per seam**, even when the seam
  lands as several commits — measured by the end-to-end fixture walk-through
  in CH-007 (a 3-slot seam completes with exactly two adversarial reviews).
- **Every intermediate commit lands green with durable, validated proof**:
  each slot's reviewed verification command runs through
  `seams verify --slot`, which stamps the canonical hash of the reviewed
  table row it executed into the capture; the slot's `committed` record is
  accepted only when its run-id evidence is a well-formed capture proving
  exit 0 for this seam and this slot **and** the stamped row hash equals
  the hash recomputed from the current digest-approved row at record time
  (FR-4) — a cold-started agent or the report reviewer can audit every
  slot's proof from the ledger alone.
- **The publication gate is unchanged**: no push, no PR, no handoff before
  the report over the cumulative diff is adversarially reviewed and (Tier 3)
  human-approved. The final commit still happens only after report approval.
- **Cold-start safety improves**: "which slot am I on" is derived from the
  ledger and rendered by `seams state` / `seams progress` with a copyable
  next record command — verified by a scripted cold-restart scenario.
- **Backward compatibility is provable**: a legacy plan (no `commit_slots`
  field, no Planned Commits table) keeps identical exit codes, stdout
  bytes, stderr bytes, computed stages, and ledger records, and row
  parsing is never invoked — the only new code executed is the
  field-presence check and heading probe that detect the legacy case. The
  existing scenario suites and their expected outputs pass unchanged —
  with
  one deliberate, cited exception: the repair-lane re-verification contract
  (FR-15) changes `implementation_revision` behavior for all implementation
  seams, and its expected-output diffs are acceptance evidence, not silent
  drift.
- **`todo.md` residuals are closed and the file is deleted** (R1–R4, see
  Current State).

## Current State (evidence)

Verified against `main` @ `57e0be7`. All symbols in `bin/seams.sh` unless
noted.

**Seam granularity is one commit, everywhere.**
`template/shared/seams-process.md` (Core Concepts): "Seam: Single logical
reviewable commit." `template/pi/agents/seam-planner.md`: "A seam is the
smallest practical commit-sized slice." `template/shared/
seam-plan-template.md` Seam Boundary: "Smallest slice now: the exact
commit-sized change this seam makes." `template/shared/front-matter.md`:
"`checklist_ids` … do **not** mean the seam implements the whole checklist
item." `template/shared/stacked-pr-format.md`: "one seam = one PR (one
commit)". `template/shared/master-plan-template.md` (Definition of Done):
global gates each seam must satisfy "before commit". `template/README.md`:
Tier 3 requires human approval "before implementation and before commit".
`docs/seams-process.md`, `docs/seams-101.md`, and
`docs/naming-and-describing-stacked-prs.md` (a seam is "one commit")
restate the one-commit definition for human readers.

**The implementation seam-plan lifecycle** (`artifact_stage`, seam_plan
branch): `plan_review`/`plan_revision` → (Tier 3 / `requires_human_approval`:
`plan_human_review`) → `implementation` (legal record: `started`) →
`implementation_resume` (legal record: `verified`, by
`verifier-session:`) → `report_write`. A live report makes the plan
`plan_locked` (via `RELATED_REPORT_REL`) — no further plan records. For
implementation-kind plans, **no commit records are legal at any stage**; only
`plan_only` plans reach a commit stage of their own.

**The report owns commit and handoff, with a shipped two-phase commit.**
`artifact_stage` (seam_report branch): `report_blocked` (until
`plan_supports_report` — plan approved, human-approved where required,
`verified` current) → `report_review` → approval (+ Tier 3 human) →
commit stage. `legal_records` at stage `commit` emits **both**
`committing` (restart-safe intent, `agent-session:` source) and
`committed --source commit:<sha>`; `artifact_lifecycle` tracks the intent
digest (`LC_COMMITTING_DIGEST`, `lc_committing_current`) and
`artifact_stage` routes a pending intent to `commit_reconcile`. SHA
validation is `resolve_commit_source` in `cmd_record`: 7–40 hex, `git
rev-parse --verify <sha>^{commit}`, and `merge-base --is-ancestor <sha>
HEAD`. A reducer subtlety that shapes the slot design: `artifact_lifecycle`
never clears `LC_COMMITTING_DIGEST` on `committed` — the shipped path stops
consulting the intent only because `LC_COMMIT_SHA` becomes non-empty
(`lc_committing_current` is checked only while `LC_COMMIT_SHA` is empty),
so any record family that must not set the single commit fact needs its own
pending-intent fact with explicit clear-on-completion semantics. The prior
review round's claim that the CLI has "a single `committed`
record" and that two-phase commit was an open decision was **wrong**; todo.md
Design Decision #3's intent record is fully shipped (residual R2 below is
closed with no work).

**Routing is one function named `legal_records`** (not `legal_records_for`):
it emits every legal `record_type|outcome|target|source-hint|use-when` row
per stage, consumed by `print_legal_records`, `seams state`
(`cmd_state`), and the legality loop inside `cmd_record` — write and read
surfaces cannot diverge.

**Commit-SHA semantics for readers**: `artifact_lifecycle` keeps the *first*
`committed` SHA (`[[ -z "$LC_COMMIT_SHA" ]] && LC_COMMIT_SHA="$sha"`);
`cmd_record` treats a matching re-record as a no-op and dies on a
conflicting second SHA; `artifact_commit_sha` returns the first `committed`
row's SHA (used by `seams diff` / `cmd_info`). Any slot design must keep
these single-commit facts unambiguous.

**Handoff is live-verified**: `resolve_pr_source` resolves the PR via `gh`,
requires state OPEN/MERGED, requires the PR head to equal or contain
`LC_COMMIT_SHA` (`merge-base --is-ancestor`), and binds the record to the
observed head SHA. `SEAMS_PR_VERIFY=off` is the hermetic-test escape hatch.

**Repair lanes already exist**: `legal_records` at `report_review`,
`handoff`, and `complete` emits `changes_requested --target
implementation|report`; `artifact_stage` routes `--target implementation` to
`implementation_revision`. But the lane has no re-verification record:
`legal_records` at `implementation_revision` emits only review outcomes, no
`verified` is legal on a non-research report at any stage, and the plan is
`plan_locked` once its report exists — so code repaired after
`changes_requested --target implementation` can reach re-approval and the
final commit on the plan's old, still-digest-current `verified` fact.
Post-commit fixes ride `seam-github.md`'s
`fixup_commit` task, which explicitly does **not** record a second
`committed` (`template/pi/agents/seam-github.md`, "Fixup commit").

**Verification evidence machinery is shipped — but proves capture, not
success**: `cmd_verify` (`seams verify [--seam] [--label] -- <command>`)
captures full output plus a provenance header (`# seam:`, `# run_id:`,
`# executed:`, `# exit:`) to a run-id evidence file under
`.seams/{issue}/evidence/` — and writes it even when the command fails;
`cmd_record --evidence <run-id|path>` adopts and digest-binds any
resolvable regular file into the record (`evidence`, `evidence_digest`
fields in `record_append`) without validating exit code, seam, label, or
command. `record_append` persists artifact, digest, record type, role,
outcome, target, source, SHA, details, and evidence fields — nothing about
the reviewed content of a plan's slot rows — and seam artifacts live in the
gitignored `.seams/` folder, so the ledger is the only durable cold-start
source for anything a record must later prove.

**Verification/tier/review contracts assume the one-commit loop** (these are
the shipped per-project config *templates* this repo distributes):
`template/config/_verification.md`: "The implementer never runs verification
commands directly." `template/config/_tiers.md`: "Each tier requires
verification before staging/commit", "Staged review before commit", Tier 3
report gate: human approval "before commit". `template/config/_review.md`:
the report reviewer reads "The staged diff (`git diff --cached`)".
`template/pi/agents/seam-report-reviewer.md` reviews "against the staged
diff"; `template/pi/agents/seam-github.md` verifies `git diff --cached
--name-only` against the report's staged-files list before creating the one
commit.

**Prompt pipeline**: per root `AGENTS.md`, `template/pi/agents/*.md`,
`template/shared/*.md`, `template/config/*.md` are source; `build/pi/agents/
*.md` is generated. Regeneration is **`./install.sh`** (which runs
`build.sh` *and* regenerates `manifest.txt` and `checksums.txt`); running
`build.sh` alone leaves manifest/checksums stale. Template + build +
manifest + checksums must be committed together.
`tests/seams-install-scenarios.sh` exercises the install path.

**Residual `todo.md` audit (re-verified at `57e0be7`)**:

- **R1 — stale "progress notes" wording — still open.**
  `template/shared/seams-process.md` (Core Concepts → Plan Document) still
  says the plan holds "progress notes", contradicting the
  immutable-plan/derived-progress model stated in the same file's Plan
  Maintenance section. The generated `build/pi/agents/*.md` inherit it.
  `docs/seams-process.md` does *not* contain the phrase (verified by grep) —
  the fix is the template source plus regeneration.
- **R2 — two-phase commit — closed, no work.** The `committing` →
  `committed` intent/reconcile pair, `commit_reconcile` stage, and SHA
  validation are shipped (evidence above). The earlier draft's claim that
  this was undecided was based on a stale tree.
- **R3 — CLI-mediated traceability sync — resolved by Locked Decision 9
  below** (rejected; rationale there).
- **R4 — retire `todo.md` — open**; accepted by CH-007.

## Desired End State

A seam plan may declare `commit_slots: N` (static front matter) and a
matching **Planned Commits** table `c1..cN`. Implementation of a multi-slot
seam proceeds slot by slot; everything from extended verification onward —
report, report review, final commit, push, PR, handoff — is today's
machinery, untouched except where this plan explicitly says otherwise
(repair re-verification, FR-15).

**Compatibility rule (normative).** A plan with neither a `commit_slots`
field nor a Planned Commits table is a **legacy plan**: it means `N = 1`,
bypasses all slot validation, and keeps today's behavior — identical exit
codes, stdout bytes, stderr bytes, computed stages, and ledger records —
with row parsing never invoked; the only new code executed is the
field-presence check and heading probe that detect the legacy case. The
single deliberate exception is the FR-15 repair-lane re-verification,
which applies to every implementation seam regardless of `commit_slots`;
outside that repair lane the guarantee is absolute. A plan
that declares `commit_slots: N` — any value, **including 1** — must carry a
Planned Commits table with exactly rows `c1..cN` and is validated by the
new authoring/lint path; a field without a table, or a table without a
field, is rejected. For `commit_slots: 1` the lifecycle is identical to
legacy (no slot stage, no slot records, same stages, records, and outputs)
— only the authoring lint differs. Every "unchanged" or "byte-identical"
claim in this plan means this rule.

### Slot lifecycle contract (normative)

This is the full artifact/state transition contract every seam must respect.
Stage *names* below are contracts of behavior; a seam may choose different
internal identifiers if `seams state` output remains unambiguous.

**Plan side (implementation kind, `commit_slots: N`)**

1. `plan_review` → approval (+ Tier 3 human) — unchanged. The reviewed,
   digest-bound content now includes the slot table.
2. `implementation` — legal: `started` (implementer session). Unchanged.
3. **`slot_commit` loop** (new; only reachable when `N > 1` and fewer than
   `N-1` slot records exist): for each intermediate slot `c1..c(N-1)`, in
   order:
   - implement the slot; run its reviewed verification via
     `seams verify --seam <id> --slot c<k>` (new flag): `--slot` mode is
     **mutually exclusive with a caller-supplied command** (`--slot`
     combined with `-- <command>` is rejected) — the CLI reads slot
     `c<k>`'s verification command from the plan's Planned Commits table,
     computes the row's canonical hash (the same FR-5 `slot_row` hash),
     executes exactly that command, and stamps `# slot: c<k>` and
     `# slot_row_hash: <digest>` beside the existing seam/executed/exit
     provenance (`# executed:` is the row's command by construction) —
     command honesty is by construction *and* durably bound to the
     reviewed row across the separate verify and record operations;
   - record intent: `committing --slot c<k> --source
     agent-session:<implementer>`. The intent **names its single target
     slot**; only the next unrecorded slot is legal. A pending,
     digest-current slot intent routes the plan to `slot_commit_reconcile`,
     whose only legal record is that same slot's completion ("inspect
     HEAD, record the already-created commit");
   - create the commit; record
     `committed --slot c<k> --source commit:<sha> --evidence <run-id>`.
     The completion clears the pending slot intent in the reducer and
     appends `c<k>` to the plan's ordered slot list. `--evidence` is
     **required and validated** (FR-4: well-formed capture, exit 0,
     matching seam and slot, **and** a stamped `# slot_row_hash:` equal to
     the hash recomputed from the current digest-approved table row for
     `c<k>` — a row amended after the capture, even if re-approved,
     hash-mismatches and the stale capture is rejected); the existing
     `resolve_commit_source` SHA validation applies per slot; the record
     also persists the canonical snapshot of slot `c<k>`'s reviewed table
     row (FR-5 — the same canonical serialization whose hash FR-4 just
     validated).
   - At any moment `legal_records` emits exactly one legal slot row — the
     next slot's `committing` intent, or (while an intent pends) that same
     slot's `committed` completion — so `seams state` stays copyable and
     no agent computes slot numbers. There is no range form: one record,
     one slot.
4. `implementation_resume` — legal: `verified` (verifier session), exactly
   as today, but **only after all `N-1` intermediate slots are recorded and
   every recorded slot's current table row still matches its persisted
   snapshot** (the CLI refuses `verified` earlier). The final slot `cN` is implemented
   and **staged, not committed** — identical to today's pre-report state.
5. `report_write` → the plan becomes `plan_locked` once the report exists —
   unchanged, and safe: all plan-side slot records are complete before the
   report is created.

**Report side — commit and handoff unchanged; repair rounds changed
(below).** `report_review` → approval (+ Tier 3 human) →
`commit` (`committing` → `committed --source commit:<sha>`, recorded by
seam-github as today; this commit **is** slot `cN`) → `handoff` →
`complete`. One new validation: when recording the report's `committed`, the
CLI requires every recorded slot SHA of the related plan to be an ancestor
of the recorded final SHA (catches rebased-away or orphaned slot commits).

**SHA semantics (unambiguous):** slot-bearing records maintain their **own**
reducer facts — an ordered per-plan slot list and a pending-slot-intent
fact with explicit clear-on-completion semantics — and **never** set or
clear `LC_COMMITTING_DIGEST` or `LC_COMMIT_SHA` (`artifact_commit_sha`
stays first-`committed`, slot-less semantics). Separate facts are forced by
shipped reducer behavior: `committed` never clears `LC_COMMITTING_DIGEST`,
and the shipped path stops consulting the intent only once `LC_COMMIT_SHA`
is set — which slot records must not do (Current State). The seam's canonical commit remains the report's
`committed` SHA — handoff PR containment (`resolve_pr_source`) is unchanged
and transitively covers all slots via the new ancestor check. The cumulative
seam diff is `<first-recorded-slot-sha>^ .. <report-committed-sha>`; with no
slot records it degrades to today's single-commit rendering.

**Repair rounds (changed: durable re-verification).** `changes_requested
--target implementation` — from report review, the Tier 3 human gate,
handoff, or a post-handoff PR review — still reopens implementation, and
the fix still rides re-staging into the not-yet-committed final slot
(before the report `committed` record) or the existing `fixup_commit` lane
(after it). Repairs are not slots and never touch the slot list. What
changes: today `implementation_revision` exposes only review outcomes, so
repaired code can be re-approved against the plan's old `verified` fact
(Current State). Under this plan, an implementation-targeted
`changes_requested` on a report invalidates the report's verification fact,
and a **fresh `verified` record on the report** (`--source
verifier-session:<id>`, `--evidence <run-id>` required, digest-bound to the
amended report) must be recorded before re-review outcomes become legal —
fix code → update report → verifier extended pass → `verified` → re-review
(→ Tier 3 human re-approval where required) → commit/handoff. This closes a
hole that exists today and applies to **all** implementation seams, slotted
or not — the one deliberate behavior change to the shipped repair lane
(FR-15; compatibility carve-out in FR-11).

**Plan edits mid-loop.** Editing the plan stales its approval digest and
routes it back to `plan_review` — the existing safety property. Recorded
slot records are *not* digest-gated (the commits are immutable git facts)
and survive re-review; on re-approval the loop resumes at the next
unrecorded slot. Recorded slots' table rows are **immutable and
CLI-enforced**: each slot `committed` record persists a canonical snapshot
of its reviewed table row in a new `slot_row` ledger field (the parsed row
the CH-002 table parser already produces — slot id, scope, files,
verification command); `seams record --show` and `seams info` expose it,
and the CLI rejects any further plan-side record while a recorded slot's
current row disagrees with its snapshot (`matter --check` reports the same
finding) — restore the row verbatim or supersede the seam. The snapshot
lives in the ledger because seam plans are gitignored: an old approval
digest alone gives a cold-started reviewer nothing to diff against. An
amendment may therefore reword only **unrecorded** slots, and the CLI also
rejects a `commit_slots` value smaller than `recorded-intermediate-slots +
1`.

**No in-flight slot restructuring (range merge removed).** An earlier
draft sanctioned closing two adjacent slots with one range record
(`--slot cJ..cK`). That allowance is **removed**: it made the two-phase
contract unrecordable — a pending intent could complete as either the next
single slot or any adjacent remaining range, so `legal_records` could not
emit exactly one legal next command. If implementation shows the slicing
was wrong (too fine, too coarse, wrong order), the answer is always the
Mid-Implementation Divergence rule: stop, amend the plan's **unrecorded**
slots, re-review — or supersede the seam if recorded slots themselves are
wrong.

**Legacy and degenerate cases.** A legacy plan (no field, no table): no
slot validation runs, no slot stage is ever reachable, no slot records are
legal, and every stage, record, and gate is byte-identical to today —
including "the commit happens after report approval". An explicit
`commit_slots: 1` plan must carry its one-row table and passes the new
authoring lint, but its lifecycle is identical to legacy. The only behavior
change that reaches legacy seams is the repair-lane re-verification gate
(FR-15) — deliberate, cited, and separately tested.

### Verification & tier semantics (explicit changes, not "preserved")

- **Slot checks are implementer-run.** The shipped Verification Policy
  template's rule "the implementer never runs verification commands" is
  **narrowed, explicitly**: it continues to govern the *gate-feeding
  extended verification* (verifier-owned, unchanged), while per-slot minimal
  checks are run by the implementer through `seams verify --slot`, which
  refuses any caller-supplied command, executes the reviewed table command
  itself, and stamps the row's canonical hash into the capture; the
  captured, digest-bound run-id is required evidence on the slot record
  and is **validated at record time** (well-formed capture, exit 0,
  matching seam and slot, and stamped row hash equal to the current
  digest-approved row's hash — FR-4). Rationale: the independence property
  matters at review gates; the
  slot check is a fast inner loop whose honesty is enforced by construction
  and record-time validation, then auditable from the ledger at report
  review.
- **Implementation repairs re-verify durably.** After any
  implementation-targeted `changes_requested` on a report, the
  verifier-owned extended pass is re-run and recorded as a fresh `verified`
  on the report (evidence run-id required) before re-review outcomes are
  legal; the plan's old `verified` fact no longer carries a repaired seam
  to approval. A stated behavior change to the shipped repair lane, for all
  implementation seams (FR-15).
- **"Before commit" gates become "before the final commit and before any
  publication".** The Approval Tiers template's "staged review before
  commit" and Tier 3's human report approval "before commit" are restated:
  intermediate slot commits are **local-only pre-publication work
  products**, sanctioned in advance by the approved slot list (which the
  Tier 3 human gate explicitly covers at plan time). Report review (and the
  Tier 3 human report gate) still precede the final commit, the push, and
  the PR — nothing is published before adversarial review.
- **Report review scope widens to the cumulative diff**: recorded slot
  commits plus the staged final slot, with per-slot evidence run-ids
  auditable from the ledger. The Review Process template's "staged diff"
  instruction changes accordingly.

## Locked Decisions

1. **A seam may span a whole checklist item; its commits are declared
   slots.** A plan that declares `commit_slots` — any value, including 1 —
   must carry a **Planned Commits** table: ordered rows `c1..cN`, each slot
   with a one-line scope, the files/symbols it touches, and its minimal
   verification command. A legacy plan declares neither field nor table and
   bypasses slot validation entirely (compatibility rule, Desired End
   State). *Discarded:* a lighter "micro-seam" artifact — a second artifact type and
   review lane; the ceremony returns under a new name.
2. **The slot list is static, digest-bound plan content.** Front matter
   carries `commit_slots: N` (static identity, per the demoted-front-matter
   rule); the body table must agree (validated by `seams plan` at authoring
   and `seams matter --check`). Changing slots = editing the plan = stale
   approval = re-review, enforced by the existing digest binding. Once a
   slot is recorded, its reviewed table row is additionally persisted as a
   canonical snapshot on the slot record (`slot_row`) and becomes
   immutable, CLI-enforced (FR-5) — the ledger, not the gitignored plan
   file, is the durable comparison source.
   *Discarded:* slots in `seams.toml` or a side file — one ledger, one
   truth (same grounds as todo.md Design Decision #1). *Discarded:*
   prose-only "recorded rows stay verbatim" (round-2 review): with no
   persisted snapshot, a cold-started reviewer of a gitignored plan has
   nothing to compare against.
3. **Intermediate slots commit during implementation; the final slot rides
   the existing report-owned commit.** Slots `c1..c(N-1)` are recorded on
   the plan with the same two-phase `committing`/`committed` semantics the
   CLI already ships (restart-safe intent preserved per slot); slot `cN` is
   staged and lands through the unchanged post-report-approval commit,
   keeping the "final commit after report approval" property and the entire
   report/handoff machinery untouched. *Discarded:* committing all N slots
   during implementation — it orphans the report's shipped commit/handoff/
   fixup/PR-containment machinery, breaks `plan_locked` repair rounds, and
   makes the one-slot case genuinely different from today's process.
4. **The publication gate is the safety argument and is unchanged.** No
   push, PR, or handoff before the report over the cumulative diff is
   approved (reviewer, plus human for Tier 3). Intermediate slots are
   local-only; a defective slot is repaired by a later slot or an amended
   plan before anything leaves the machine.
5. **Deviation from the slot list = amended plan + re-review**, via the
   existing Mid-Implementation Divergence rule — with **no** in-flight
   allowance. *Discarded:* advisory slot lists — an unenforced list decays
   into prose and slicing review becomes theater. *Discarded:* the round-1
   adjacent-intermediate merge-range record (`--slot cJ..cK`) — it broke
   the exactly-one-legal-next-record property of the two-phase contract
   (round-2 review); removed, not deferred.
6. **Slot cap: 5** — a plan proposing more is a signal to split the seam (a
   plan-reviewer rule, not a CLI limit). The CLI validates only `N ≥ 1`,
   integer, field/table agreement, the recorded-slots floor, and
   recorded-row snapshot matching (FR-5).
7. **Slot evidence is mandatory, implementer-owned, validated, and durably
   bound to the reviewed row.** Slot `committed` records require
   `--evidence <seams-verify-run-id>`, and the CLI validates the
   referenced capture at record time: well-formed `seams verify`
   provenance, exit 0, matching seam id, matching slot, **and** a stamped
   `# slot_row_hash:` equal to the hash recomputed from the plan's current
   digest-approved row for that slot. `seams verify --seam <id> --slot
   c<k>` refuses any caller-supplied command (`--slot` and `-- <command>`
   are mutually exclusive), executes the reviewed table command itself,
   and stamps `# slot:` plus the row's canonical hash (the same FR-5
   `slot_row` hash — one hash scheme, reused), so the executed command
   equals the reviewed one by construction **and** that equality survives
   the gap between the separate verify and record operations: a row
   amended after the capture — even if re-approved — hash-mismatches, and
   the stale capture cannot close the slot. A capture made without
   `--slot` carries no slot provenance and cannot close a slot. The
   extended close verification stays verifier-owned. This is an explicit,
   documented narrowing of the Verification Policy template (see Desired
   End State) — we do not claim the old text is preserved. *Discarded:*
   existence-only evidence (round-1 draft): `cmd_verify` writes captures
   even on failure and `cmd_record --evidence` digest-binds any regular
   file, so a failed, wrong-seam, or wrong-command run could have closed a
   slot. *Discarded:* seam/slot/exit-only validation without the row hash
   (round-3 review): verify and record are separate operations, so a
   still-unrecorded row could be amended and re-approved between them and
   the old command's capture could still close the slot while FR-5
   snapshots the new row — the ledger would falsely "prove" a command
   that never ran.
8. **Tier gates move from "before commit" to "before final commit +
   publication", explicitly.** Tier 3's human plan gate covers the slot
   list; Tier 3's human report gate still precedes the final commit and any
   push/PR. `_tiers.md` and `_review.md` are rewritten to say so.
   *Discarded:* per-slot reports for Tier 3 — the human gates entry and
   exit; per-slot artifacts add ceremony, not safety.
9. **R3 resolved: the CLI-mediated traceability re-baseline is rejected.**
   No mechanism will regenerate a traceability section inside the committed
   plan and re-baseline its approval digest. Rationale: it reintroduces
   sanctioned mutation of an approved artifact and a second digest
   authority — the exact ambiguity the digest binding exists to kill.
   Cross-clone traceability comes from committed seam artifacts plus
   ledger-derived `seams progress`. This decision is presented for explicit
   human ratification at this plan's own `/discuss` approval (see Risks &
   Open Questions).
10. **No migration; compatibility is structural.** Existing and in-flight
    one-commit seams *are* the legacy case: neither field nor table, no
    slot validation, identical exit codes, stdout bytes, stderr bytes,
    computed stages, and ledger records — except the FR-15 repair lane
    (LD 11) — with row parsing never invoked (compatibility rule, Desired
    End State); no ledger rewrite, no artifact touch-ups. Declaring
    `commit_slots` — including `commit_slots: 1` — opts a plan into the
    table requirement and its lint. Master plans stay
    outcome-level: slot tables exist **only** in seam plans, and the seam
    planner still decides per seam whether an outcome becomes one multi-slot
    seam, several seams, or a single-commit seam.
11. **Implementation repairs record fresh verification on the report — for
    every implementation seam.** After any `changes_requested --target
    implementation` (report review, Tier 3 human gate, handoff, or
    post-handoff), re-review outcomes are illegal until a digest-current
    `verified` (`--source verifier-session:<id>`, `--evidence <run-id>`
    required) is recorded **on the report**. This is the single deliberate
    behavior change to the shipped repair lane; its expected-output diffs
    are cited acceptance evidence (FR-11 carve-out, FR-15). *Discarded:*
    scoping the gate to multi-slot seams — same stage, two behaviors, and
    the stale-verification hole is just as real for one-commit seams.
    *Discarded:* recording repair verification on the `plan_locked` plan —
    the plan deliberately accepts no records once its report exists.

## Invariants & Constraints

Every seam carved from this plan must respect (source cited per rule):

- **`template/` is source; `build/` is generated — never hand-edited.** Any
  seam touching `template/pi/agents/`, `template/shared/`, or
  `template/config/` regenerates via **`./install.sh`** (not `build.sh`
  alone) and commits template + `build/` + `manifest.txt` + `checksums.txt`
  together. (root `AGENTS.md`.)
- **One mutating command.** No new public command families; slots ride
  `seams record` flags (`--slot`, existing `--evidence`). (todo.md
  consolidation decision, shipped in `bin/seams.sh:cmd_record`.)
- **One routing function.** Every new legal record is emitted by
  `legal_records` and consumed by state/rejection surfaces from that single
  source. (`bin/seams.sh:legal_records` header comment.)
- **Front matter stays static identity.** `commit_slots` is written at
  creation by `seams plan`; no lifecycle fields ever enter front matter.
  (`template/shared/front-matter.md`.)
- **The ledger is append-only; evidence owners record their own outcomes.**
  The implementer records its slot commits; the verifier records
  `verified`; seam-github records the final commit/handoff.
  (`template/shared/front-matter.md` Rules; `seam-github.md`.)
- **Digest binding is never weakened.** Plan edits reopen review; approvals
  bind content digests; slot records do not create a bypass.
- **Tests accompany every code change** — scenario coverage in
  `tests/seams-*-scenarios.sh` style with expected outputs, in the same
  seam as the behavior. (Repo test convention; Quality Standards.)
- **Docs mirrors stay in sync**: human-facing `docs/` restatements of the
  process (e.g. `docs/seams-process.md`, `docs/seams-101.md`) are updated
  alongside the template partials they mirror. (root `AGENTS.md`, final
  paragraph.)

## Definition of Done (applies to every seam)

- Behavior-specific regression tests written and green in the same seam;
  existing scenario suites and expected outputs pass unchanged unless the
  change is the point (and then the expected-output diff is cited in the
  report).
- If any `template/` file changed: `./install.sh` run; `build/`,
  `manifest.txt`, `checksums.txt` committed together with the source;
  `bash tests/seams-install-scenarios.sh` green.
- `bash tests/seams-record-scenarios.sh` (and touched siblings) green.
- No hand edits under `build/`; no lifecycle fields in front matter; new
  legal records reachable only via `legal_records`.
- Degenerate-path guard: any CLI seam demonstrates legacy (no field, no
  table) behavior unchanged (existing fixtures as the net) — the FR-15
  repair-lane diffs are the only sanctioned exception, cited per seam.

## Patterns & Utilities to Reuse

- `bin/seams.sh:legal_records` + `print_legal_records` — add slot rows
  here; never a second routing path.
- `bin/seams.sh:artifact_lifecycle` / `lc_*` helpers — extend with slot
  facts (ordered list) beside, not inside, `LC_COMMIT_SHA`.
- `bin/seams.sh:resolve_commit_source` — per-slot SHA validation as-is.
- `bin/seams.sh:cmd_verify` + `--evidence` adoption in `cmd_record` — the
  capture/adoption mechanism exists end to end; this plan adds table-driven
  `--slot` execution (exclusive of a supplied command), `# slot:` /
  `# slot_row_hash:` provenance lines, and record-time provenance +
  row-hash validation on top of it.
- `bin/seams.sh:cmd_plan` `--set`/`--list` long-tail flags — the natural
  home for a `--commit-slots` authoring flag and `matter --check` linting.
- `tests/seams-record-scenarios.sh` + `tests/fixtures/` +
  `tests/expected/` — scenario/fixture harness style; prefer a new fixture
  over mutating `already-setup-one-seam`.
- `template/pi/agents/seam-github.md` fixup lane and staged-files check —
  reuse for the final slot, do not duplicate.

## Functional Requirements

- **FR-1:** A seam plan may declare `commit_slots: N` (integer ≥ 1) in
  static front matter. When declared — any N, including 1 — the body must
  contain a Planned Commits table with exactly contiguous unique rows
  `c1..cN` (slot id, scope, files/symbols, verification command). A plan
  with neither field nor table is legacy: treated as `N = 1`, exempt from
  all slot validation. A field without a table, or a table without a
  field, is rejected.
- **FR-2:** `seams plan` accepts a slot-count flag and composes the field
  plus a table skeleton; `seams matter --check` (and record-time
  validation) fails a declared plan whose field and table disagree, and
  passes a legacy plan byte-identically.
- **FR-3:** For implementation plans with `N > 1`, after `started`, the CLI
  accepts per-slot two-phase records on the plan: `committing --slot c<k>`
  (the intent names its single target; only the next unrecorded
  intermediate slot is legal), then `committed --slot c<k> --source
  commit:<sha> --evidence <run-id>` for that same slot. The completion
  clears the pending slot intent in the reducer; slot intents and
  completions maintain their own lifecycle facts and never set or clear
  `LC_COMMITTING_DIGEST` or `LC_COMMIT_SHA`. Re-recording a recorded slot
  with the same SHA is a no-op; a conflicting SHA is rejected;
  `resolve_commit_source` validation applies per slot. There is no range
  form: one record, one slot.
- **FR-4:** Slot `committed` evidence is required **and validated**, and
  its binding to the reviewed table row is durable across the separate
  verify and record operations. Capture side: `seams verify --seam <id>
  --slot c<k>` rejects any caller-supplied command (`--slot` is mutually
  exclusive with `-- <command>`); it reads the current table row for
  `c<k>` from the plan, computes the row's canonical hash — the **same**
  hash scheme FR-5 uses for `slot_row` snapshots, never a second one —
  executes exactly that row's command, and stamps `# slot: c<k>` and
  `# slot_row_hash: <digest>` into the provenance header (`# executed:`
  is the row's command by construction). Record side: `committed --slot
  c<k> --evidence <run-id>` is rejected unless the evidence resolves to a
  well-formed `seams verify` capture whose provenance shows exit `0`,
  this plan's seam id, this slot, **and** a `# slot_row_hash:` equal to
  the hash recomputed from the plan's current digest-approved row for
  `c<k>` — catching a row edited between verify and record even when the
  edit was re-approved. Missing evidence, a failed run (non-zero exit), a
  wrong-seam capture, a wrong-slot capture, a stale capture (row-hash
  mismatch), and a file that is not a verify capture are each rejected
  with the legal form printed; post-record header tampering stays visible
  via the existing `evidence_digest` binding in `seams record --show`.
- **FR-5:** Each slot `committed` record persists a canonical snapshot of
  that slot's reviewed table row in the ledger (`slot_row`), whose
  canonical serialization and hash are exactly the ones FR-4 stamps at
  capture time and re-validates at record time — one hash scheme end to
  end, so the persisted snapshot is by construction the row whose command
  the accepted evidence proves ran; `seams record
  --show` and `seams info` expose it; any subsequent plan-side record is
  rejected — and `matter --check` reports a finding — while a recorded
  slot's current table row disagrees with its snapshot. Editing a recorded
  row without changing the slot count is therefore rejected, never
  silently accepted.
- **FR-6:** `verified` on a multi-slot plan is illegal until all `N-1`
  intermediate slots are recorded and every recorded row still matches its
  snapshot (FR-5).
- **FR-7:** Slot-bearing `committed` records never set the single commit
  fact (`LC_COMMIT_SHA` / `artifact_commit_sha` semantics unchanged); the
  seam's canonical commit remains the report's `committed` SHA.
- **FR-8:** When the report's `committed` is recorded, every recorded slot
  SHA of the related plan must be an ancestor of the final SHA; otherwise
  the record is rejected with a diagnostic.
- **FR-9:** `seams state` renders the slot loop as a stage with a slot
  fraction (e.g. `implementing (c2/c4 committed)`) and exactly one
  copyable next slot command — the next slot's `committing` intent, or the
  pending slot's `committed` completion — plus the reviewed
  `seams verify --seam <id> --slot c<k>` invocation for the slot in play;
  `seams progress` shows in-flight slot fractions; shipped rollup
  semantics (ship at handoff) are unchanged.
- **FR-10:** `seams diff` / `seams info` render the cumulative seam diff
  `<first-recorded-slot>^..<final-commit>`; with no slot records, current
  behavior byte-identical.
- **FR-11:** For a legacy plan (no field, no table) no new stage, record,
  or output is reachable: existing scenario suites and expected outputs
  pass unchanged, **except** the deliberately changed repair lane (FR-15),
  whose expected-output diffs are updated and cited in the same seam. An
  explicit `commit_slots: 1` plan passes the new authoring lint and then
  follows the byte-identical legacy lifecycle.
- **FR-12:** All process/template/prompt/config contracts listed in CH-005
  and CH-006 state the slot semantics (including the explicit
  verification, tier, and repair restatements of Desired End State);
  regeneration is via `./install.sh` with manifest/checksums committed;
  grep guards prove no stale one-commit contract text survives in
  `template/`, `build/`, `template/README.md`, or the named `docs/`
  mirrors — covering not just the two absolutes ("staged review before
  commit", "never runs verification") but the family of formulations:
  "one commit", "one seam = one PR (one commit)", Tier 3 approval "before
  commit", and Definition of Done gates "before commit"; intentional
  survivals (e.g. history under `docs/plans/`) are explicitly allowlisted
  in the guard test.
- **FR-13:** A scripted end-to-end scenario walks a 3-slot fixture seam via
  only `seams state` copy-paste, with a cold restart between slot records
  and one mid-loop `slot_commit_reconcile` recovery, to handoff.
- **FR-14:** `todo.md` is deleted once R1–R4 are closed; no dangling
  references to it remain outside `docs/plans/` history.
- **FR-15:** After any `changes_requested --target implementation` on a
  seam report (report review, Tier 3 human gate, handoff, or
  post-handoff), the report's verification fact is invalidated and
  re-review outcomes are illegal until a fresh, digest-current `verified`
  (`--source verifier-session:<id>`, `--evidence <run-id>` required) is
  recorded on the report. Applies to every implementation seam regardless
  of `commit_slots`; old-CLI readers are unaffected (non-research report
  stage derivation never consults the implementation fact).

## Scope Areas (backlog — NOT seams)

Dependency-ordered outcomes. Each may be carved into one or several seams
(with or without slots) by the seam planner; "Likely touches" is a hint, not
a lane. Tests ship inside each outcome per the Definition of Done.

- [ ] **CH-001 — The process partial no longer claims the plan holds
  progress notes (R1).** Acceptance: `template/shared/seams-process.md`
  Plan Document text matches the immutable-plan/derived-progress model;
  `grep -r "progress notes" template/ build/` is clean after
  `./install.sh`; docs mirrors stay consistent. Likely touches:
  `template/shared/seams-process.md`, regenerated `build/`, `manifest.txt`,
  `checksums.txt`. (Refs: FR-12, FR-14 groundwork.)

- [ ] **CH-002 — Slot declaration is an authorable, lintable plan
  contract.** Acceptance: a 3-slot plan authored via `seams plan` carries
  `commit_slots: 3` and a matching Planned Commits table; the
  compatibility rule is enforced exactly: an unchanged legacy plan (no
  field, no table) passes `seams matter --check` byte-identically; an
  explicit `commit_slots: 1` plan with its one-row table passes the lint;
  a field without a table, a table without a field, and a mismatched pair
  each fail; negative tests for non-contiguous and duplicate rows;
  format/template docs define the section (one row per commit — slot id,
  scope, files, verification command; \>5 rows = split). Likely touches: `bin/seams.sh` (`cmd_plan`,
  `validate_record_artifact`/`matter --check` path),
  `template/shared/seam-plan-format.md`, `seam-plan-template.md`,
  `front-matter.md`, tests. (Refs: FR-1, FR-2, FR-11.)

- [ ] **CH-003 — The ledger enforces the slot lifecycle contract.**
  Acceptance: scenario tests cover, at minimum — multi-slot happy path
  (started → c1 intent → c1 committed → c2 → verified → report → final
  commit → handoff); **second slot after c1**: once c1's completion is
  recorded the pending intent is cleared, the plan leaves reconcile, and
  the only legal slot command is c2's intent; mid-loop restart reconcile:
  intent for c2 recorded, simulated restart, `seams state` routes to
  exactly that slot's completion; out-of-order, duplicate-conflicting,
  out-of-range, and range-form (`--slot cJ..cK`) records rejected with the
  legal form printed; evidence-validation negatives — missing
  `--evidence`, failed-run capture (exit ≠ 0), wrong-seam capture,
  wrong-slot capture, a non-capture file, and a **stale capture** (run
  `seams verify --slot c1`, amend the still-unrecorded c1 row, re-approve
  the plan, then attempt `committed --slot c1` with the old capture) each
  rejected — the stale case on `slot_row_hash` mismatch; capture-side
  negative — `seams verify --seam <id> --slot c1 -- <some other command>`
  rejected (`--slot` is mutually exclusive with a supplied command);
  row-snapshot
  immutability — editing a recorded slot's table row **without changing
  the count** causes the next plan-side record and `matter --check` to
  reject, citing the persisted snapshot; `verified` rejected before the
  last intermediate slot; report `committed` rejected when a slot SHA is
  not an ancestor of the final SHA; plan-edit mid-loop routes to
  `plan_review` while slot records survive and the `commit_slots` floor is
  enforced; **repair rounds** — pre-final implementation repair (report
  `changes_requested --target implementation` → re-review illegal until a
  fresh `verified` with evidence is recorded on the report → re-approval →
  final commit) and Tier 3 reapproval (human-targeted implementation
  repair → fresh `verified` → report re-review → human re-approval →
  commit); legacy plans run the existing suites byte-identically except
  the deliberately updated FR-15 repair-lane expected outputs. Likely
  touches: `bin/seams.sh` (`cmd_record`, `cmd_verify` (`--slot`),
  `legal_records`, `artifact_lifecycle`, `artifact_stage`, `record_append`
  (`slot`, `slot_row` fields), record TSV cache),
  `tests/seams-record-scenarios.sh` or a sibling, fixtures. (Refs:
  FR-3–FR-8, FR-11, FR-15.)

- [ ] **CH-004 — Cold starts read slot progress from the CLI, not
  memory.** Acceptance: `seams state` on a mid-loop fixture prints the
  slot-fraction stage and the exact next slot command — intent or pending
  completion, matching `legal_records` output — plus the reviewed
  `seams verify --slot` invocation; `seams record --show`/`seams info`
  expose each recorded slot's `slot_row` snapshot and evidence;
  `seams progress` shows the in-flight fraction;
  `seams diff`/`seams info` render the cumulative diff for a slotted seam
  and are byte-identical for legacy (slotless) fixtures; expected-output
  tests for each. Likely touches: `bin/seams.sh` (`cmd_state`, `cmd_progress`,
  `cmd_info`, diff helpers), `tests/expected/`. (Refs: FR-9, FR-10,
  FR-11.)

- [ ] **CH-005 — The shared process and artifact-format contracts teach the
  hybrid loop.** Acceptance: `seams-process.md` seam definition, Execution
  Loop Phase B, Completion Criteria ("every planned slot's commit recorded"
  + unchanged handoff bar + the FR-15 repair re-verification), and
  Mid-Implementation Divergence (no in-flight restructuring — the
  merge-range allowance does not exist) match the slot lifecycle contract;
  `stacked-pr-format.md` no longer says "one seam = one PR (one commit)" —
  it stays one PR per seam, whose branch may carry recorded slot commits
  plus the final commit; `front-matter.md` documents
  `commit_slots`, slot records, and reworded `checklist_ids` semantics (a
  multi-slot seam commonly covers a full item; partial coverage stays
  legal); `seam-report-format.md`/`seam-report-template.md` define the
  cumulative-diff report (recorded slots + staged final slot, per-slot
  evidence cited by run-id); the single-slot reading of every changed doc
  is today's process verbatim in substance; human-facing `docs/` mirrors
  updated — including `docs/naming-and-describing-stacked-prs.md`, whose
  "one commit" seam definition is restated slot-aware; regenerated via
  `./install.sh`. Likely touches:
  `template/shared/` (seams-process, front-matter, seam-plan-format,
  seam-plan-template, seam-report-format, seam-report-template,
  stacked-pr-format),
  `docs/seams-process.md`, `docs/seams-101.md`, `docs/running-a-session.md`,
  `docs/seams-in-practice.md`, `docs/naming-and-describing-stacked-prs.md`,
  `build/`, manifest/checksums. (Refs: FR-12.)

- [ ] **CH-006 — Config partials and every affected agent prompt carry the
  new gate semantics.** Acceptance: `_verification.md` states the
  implementer-run slot-check carve-out (with record-time evidence
  validation), the verifier-owned extended pass, and the FR-15 repair
  re-verification contract;
  `_tiers.md` states the "before final commit + before publication" gate
  restatement (Tier 3 plan gate covers the slot list; Tier 3 report gate
  precedes final commit and push/PR, and Tier 3 implementation repairs
  need the FR-15 fresh `verified` before human reapproval); `_review.md` instructs cumulative-
  diff report review with slot-evidence audit; prompts updated:
  `seam-planner`, `seam-scoper` (slot scoping, cap 5), `seam-plan-reviewer`
  (slicing coherence, per-slot verification commands; on amendments,
  compares recorded rows against their `slot_row` snapshots via
  `seams record --show`), `seam-implementer` (slot loop,
  `seams verify --slot`, records own slot commits, stop-and-amend),
  `seam-verifier`/`seam-e2e-verifier` (extended close pass; never
  satisfied by slot-level runs; owns the FR-15 repair `verified` on the
  report),
  `seam-reporter` (cumulative diff, per-slot run-id citations),
  `seam-report-reviewer` (cumulative diff, slot-records-vs-branch
  cross-check), `seam-github` (final-slot commit ownership; refuse when
  intermediate slots are unrecorded; ancestor validation), `coordinator`
  (slot-aware narration, no new decisions), `master-planner` +
  `master-plan-reviewer` (outcomes stay outcome-level; no slot tables in
  master plans; the 5-slot cap bounds seams, not CH items), and
  `template/shared/master-plan-template.md` gains the one-line
  outcome-not-slots note **and** its Definition of Done gate text ("before
  commit") restated as "before the final commit and any publication", and
  the shipped `template/README.md` tier summary ("human approval … before
  implementation and before commit") restated to the final-commit/
  publication gate. Grep guards (broadened): no stale one-commit or
  before-commit contract formulations survive in `template/`, `build/`, or
  `template/README.md` — the sweep covers "one commit", "one seam = one PR
  (one commit)", "staged review before commit", Tier 3 approval "before
  commit", and "never runs verification", with intentional survivals
  explicitly allowlisted in the guard test; regeneration via
  `./install.sh`; install scenario test green. Likely touches:
  `template/config/_verification.md`, `_tiers.md`, `_review.md`,
  `template/pi/agents/*.md`, `template/README.md`,
  `template/shared/master-plan-template.md`, `build/`, `manifest.txt`,
  `checksums.txt`, tests. (Refs: FR-12, FR-15.)

- [ ] **CH-007 — System-level validation, and todo.md is retired (R4).**
  Acceptance: the FR-13 end-to-end scenario exists and is green (3-slot
  fixture, cold restarts, reconcile recovery, only `seams state`
  copy-paste); all scenario suites plus the install suite green at once;
  `todo.md` deleted and `grep -r "todo.md" --exclude-dir=docs/plans .`
  clean of live references; CHANGELOG entry describes the hybrid loop.
  Likely touches: `tests/`, fixtures, `todo.md` (delete), `CHANGELOG.md`.
  (Refs: FR-13, FR-14.)

> Ordering is a dependency hint (contract before enforcement before
> surfaces before docs), not a seam sequence.

## Out of Scope (Non-Goals)

- No change to the master-plan lifecycle, burn-up/research mode, seam-scope
  routing, or the handoff/PR machinery (`resolve_pr_source` gains no new
  behavior beyond the FR-8 ancestor check at report-commit time).
- No per-slot adversarial reviews, per-slot reports, or per-slot artifacts.
- No new public mutation command. `seams verify` gains only the `--slot`
  flag (mutually exclusive with a supplied command) and the additive
  `# slot:` / `# slot_row_hash:` provenance header lines; no other
  capture-format changes.
- No repair-lane mechanics changes beyond the FR-15 re-verification gate
  (the `fixup_commit` lane itself is untouched).
- No retroactive migration of existing ledgers, artifacts, or in-flight
  seams; no ledger schema-version bump beyond the additive `slot` and
  `slot_row` fields.
- No CLI-mediated traceability re-baseline (Locked Decision 9).
- No changes to consuming projects' already-installed config partials —
  this repo ships new defaults; existing installs update when they
  re-install (see Rollback / Safety).

## Risks & Open Questions

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| A bad early slot contaminates later slots during the longer unreviewed runway | Rework across several local commits before report review catches it | Agent may decide | Addressed — per-slot evidence-bound checks, Decision 5 stop-and-amend, publication gate bounds blast radius to the local branch |
| **Accidental publication of local slots** (push/PR before report approval) | Unreviewed commits leave the machine | Agent must check instructions | Addressed — seam-github is the only push/PR owner and refuses without report approval (CH-006); handoff `complete` is CLI-verified against the live PR; prompts state intermediate slots are never pushed. Residual: git itself cannot be fenced — called out in `_review.md` as a reviewer check |
| **Stale/duplicate `commit_slots` metadata** (field vs table drift, plan copies) | Loop length disagrees with the reviewed table | Agent may decide | Addressed — FR-2 authoring/lint validation + record-time check (CH-002/CH-003) |
| **Rebase after slots are recorded** | Recorded slot SHAs vanish from the branch; FR-8 ancestor check fails at final commit | Agent must check instructions | Addressed — implementer prompt forbids rewriting recorded slot commits; recovery is amend-and-re-review (supersede if history is unrecoverable); FR-8 makes the drift loud, not silent |
| Slot lists decay into vague scope lines | Slicing review becomes theater | Agent may decide | Addressed — plan-reviewer slicing/verifier-honesty dimensions + cap 5 (CH-006) |
| `--slot`/TSV-cache changes regress single-commit flows | Every existing flow breaks | Agent may decide | Addressed — FR-11 byte-compat requirement; existing suites as the regression net; cache is derived and regenerable |
| Mid-loop pressure to merge/split slots without re-review | Unreviewed scope lands | Agent must check instructions | Addressed — the range allowance is removed; the only paths are amend-and-re-review (unrecorded slots) or supersede, and FR-5 row snapshots make quiet rewording impossible |
| **Mixed-version installs** (new templates + old CLI, or inverse) | Agents instructed to record slots the CLI rejects, or CLI ready but templates silent | Agent may decide | Addressed — fails loud, never silent: old CLI rejects `--slot` as an unknown option; new CLI with old templates sees only legacy plans (no field, no table). install.sh ships CLI+templates+manifest+checksums atomically (CH-006, Rollback) |
| **Report-review repair after slots** misunderstood as "add a slot" | Static slot list violated ad hoc | Agent must check instructions | Addressed — contract: repairs ride re-staging or the fixup lane, never slots, and need the FR-15 fresh report-side `verified` before re-review (Desired End State; CH-005/CH-006 prompts) |
| **FR-15 repair-lane change regresses slotless repair flows** | Existing repair scenarios drift silently | Agent may decide | Addressed — the change is deliberate and narrow (one new gate record on the report); CH-003 repair scenarios cover reviewer-, human-, and post-handoff-targeted repairs; expected-output diffs are cited, not absorbed |
| First/final SHA ambiguity in readers | Wrong diff base or wrong PR containment | Agent may decide | Addressed — slot records excluded from `LC_COMMIT_SHA`; canonical commit = report SHA; FR-8/FR-10 pin selection |

**Open questions**

- **Ratification of Locked Decision 9 (R3 rejection).** Owner: the human,
  at this plan's own `/discuss` approval gate. Non-blocking rationale: the
  rejection is the working default and nothing in CH-001–CH-007 depends on
  the alternative; overturning it later is an additive `plan_only`
  amendment introducing its own CH item. It is surfaced here so approval of
  this plan is explicit ratification, not silent inheritance.
- None other. Every previously open design point (slot-named two-phase
  intents, evidence validation, row-snapshot immutability, repair
  re-verification, SHA selection, tier/verification semantics) is locked
  above; the round-1 merge-range idea is removed, not open.

## Verification Strategy & Success Metrics

- **Per-seam**: scenario tests beside each behavior change (Definition of
  Done); `bash tests/seams-record-scenarios.sh` and touched siblings;
  `bash tests/seams-install-scenarios.sh` whenever `template/` changes;
  shellcheck-clean per repo conventions.
- **End-to-end bar (CH-007 / FR-13)**: scripted 3-slot fixture walk —
  plan (3 slots) → approve → started → `seams verify --slot c1` + c1 →
  cold restart → c2 with a `committing --slot c2`-then-restart reconcile →
  verified → report →
  approve → final commit → handoff (`SEAMS_PR_VERIFY=off`), driven solely
  by copy-pasting `seams state` output.
- **Success metrics**:
  - The 3-slot walk-through completes with exactly **2** adversarial
    reviews (1 plan, 1 report) — versus 6 under the per-commit model.
  - **0** diffs in existing expected outputs for legacy fixtures, beyond
    the cited FR-15 repair-lane updates (FR-11).
  - Every slot record in the walk-through carries resolvable,
    digest-current, **validated** evidence — exit 0, matching seam and
    slot, stamped row hash equal to the recorded row's — plus its
    `slot_row` snapshot (`seams record --show` audit clean).
  - `grep` guards for stale contract text (FR-12) pass in `template/`,
    `build/`, `template/README.md`, and the named `docs/` mirrors;
    `checksums.txt` verifies after `./install.sh`.

## Rollback / Safety

No schema, billing, or user-data surface — this is tooling + docs. Still:

- **Backout**: revert the seam commits. The ledger `slot` and `slot_row`
  fields are additive JSONL; reverted-CLI reads of a ledger *without* slot
  records are unaffected, and report-side FR-15 `verified` records are
  harmless to an old CLI (non-research report stage derivation never
  consults the implementation fact).
- **Downgrade constraint**: an old CLI reading a ledger that already
  contains slot records would fold the first slot SHA into `LC_COMMIT_SHA`
  (first-`committed`-wins) and misroute the seam. Downgrading mid-flight on
  a multi-slot seam is therefore unsupported: finish or supersede the seam
  first. Between seams, downgrade is clean.
- **Deploy ordering**: within this repo, CLI + template sources + `build/`
  + `manifest.txt` + `checksums.txt` ship together via `./install.sh` in
  each prompt-touching seam (root `AGENTS.md`); the curl install therefore
  never serves templates ahead of their checksums. For consuming projects,
  version skew fails loud (Risks table, mixed-version row).
- **Kill switch**: none needed — projects that never author
  `commit_slots > 1` plans never enter the multi-slot lifecycle and never
  produce slot records (FR-11): a legacy plan executes only the
  field-presence check and heading probe before short-circuiting, and an
  explicit `commit_slots: 1` plan adds only the authoring/lint path with a
  legacy-identical lifecycle; the only universally reached change is the
  FR-15 repair gate, which is a refusal-until-verified, not a new
  mutation.

## Progress Log

Append-only as seams land (seam ID → what shipped → commit).

- *(none yet)*
