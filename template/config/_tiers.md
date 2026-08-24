# Approval Tiers

Tiers select **which stages exist**, not how carefully stages run. A tier drops *documents and judgment*, never *execution and records*: every tier keeps ledger records and executed verification, so resumability and auditability hold at every tier.

## Stage-Existence Matrix (normative)

| Stage | t1 (fixer) | t2 (minimal) | t3 (full) |
|---|---|---|---|
| Scope record | one line + tier justification | yes | yes |
| Seam plan doc | **none** | brief; decidable acceptance criteria required | full; decidable criteria required |
| Plan review | **none** | 1 round max | 2 rounds max |
| Implementation | fixer-style, on the scope | normal | normal |
| Verification | **1 executed run, evidence recorded** | evidence-bound (packet semantics) | evidence-bound |
| Report | auto-generated ledger record only | generated, no Human Summary | generated + hand-authored Human Summary |
| Adversarial pass | **none** | 1 round, blockers-only | ≤2 rounds, blockers-only |
| Human gate | none | none | `/discuss` approval |
| Commit + handoff | ledger-recorded | ledger-recorded | ledger-recorded |

**The t1 floor is non-negotiable**: even t1 keeps (a) a ledger record and (b) one executed verification with captured evidence (`seams verify` → `verified --evidence <run-id>` on the scope). The CLI enforces both.

## Tier 1 — Fixer

**Examples**: doc/comment/config one-liners, mechanical renames, import path fixes, .gitignore and harness config, master-plan text amendments (t1 **by definition** — plan-digest staling routes through a t1 fix, never a full-ceremony seam).

Just make the change. The whole lifecycle rides the scope artifact: scope line → fix → one `seams verify` → `verified --evidence` → commit → handoff, all ledger-recorded. No plan document, no review rounds, no report document, no human gate. `seams state` routes the t1 lane (`t1_fix`) and never prints plan/report record commands for a t1 seam.

## Tier 2 — Minimal Ceremony

**Examples**: single-area code changes with tests, mechanical no-behavior-change moves, new integration tests that do not alter runtime code, PR review cleanup.

Brief plan with decidable acceptance criteria; **one** plan-review round max. Evidence-bound verification. Generated report (`seams report --from-verification`) with **no Human Summary** — the generated sections are the record. **One** blockers-only adversarial pass. No human gate: commit proceeds on reviewer approval; the human reviews asynchronously.

## Tier 3 — Full Ceremony

**Examples**: behavior changes, contracts, schema migrations, auth/authz, billing or payment logic, permission changes, anything that changes what the database looks like after a user action, security surface.

Full plan with decidable criteria; at most **two** plan-review rounds. Generated report plus the hand-authored **Human Summary**. At most **two** blockers-only adversarial rounds.

**Plan gate**: Reviewer approves the plan, then the coordinator asks the human for explicit approval before implementation begins. That approval covers the seam's scope, boundary and tier -- not the particulars of the Planned Commits table, which is the planner's expected shape. What goes into each unrecorded slot may be re-cut in flight without re-review, and the slot count may change too: approvals are projection-bound, so `commit_slots` and the Planned Commits table sit outside both approval digests and slot re-cuts never re-summon the human. A re-cut that changes any slot's verification command re-gates the reviewer only. Any plan edit outside those slot surfaces stales both approvals. (Approvals recorded before projection binding are whole-file-bound; any byte edit stales them.)

**Report gate**: Reviewer approves the report, then the coordinator asks the human for explicit approval before the final commit and any publication (push or PR). Intermediate slot commits are local-only work products sanctioned by the approved plan; nothing is pushed or published before this gate.

**Implementation repairs**: a report-round implementation finding reopens implementation; the verifier's fresh `verified` (with evidence) on the report is required before re-review and human reapproval (FR-15 — see **Verification Policy**).

**Verification**: required, including full FTUE at flow boundaries (see **Verification Policy**).

## Tier Assignment

- The tier is **proposed at scope time** with a one-line justification, recorded in the ledger (`seams record <scope> --outcome recorded --details "<justification>"`). Cheap to audit, **never itself a review surface** — the tier decision must never cost a round. The reviewer may flag a misclassification as a note, not a round.
- **Escalation is free and unilateral**: any agent that discovers complexity mid-seam promotes the seam (t1→t2→t3) by recording it — `seams record <artifact> --outcome escalated --target <2|3> --source agent-session:<id> --details "<reason>"` — and work continues under the higher tier from that point. No approval needed.
- **De-escalation requires the human**: the CLI rejects `deescalated` without a human source (`--source human:<who>`).
- Asymmetric friction is the design: misclassification is cheap to recover from upward, so nobody argues about it downward.

**Default guidance**: doc/comment/config one-liners and mechanical renames → t1; single-area code changes with tests → t2; behavior changes, contracts, migrations, security surface → t3. If genuinely unsure between two tiers, take the higher one — but chronic over-tiering (everything t2/t3) is a smell the coordinator should flag; `seams progress` reports the tier distribution per run.

## Interlocks

- Tier sets the review round caps and severity-floor strictness (see **Review Feedback Rules**).
- Tier sets whether the adversarial pass exists (t1: no) and whether the Human Summary is authored (t3 only).
