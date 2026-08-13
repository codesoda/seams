# Approval Tiers

Tiers classify seam risk and set the approval gate. Apply to both seam plans (before implementation) and seam reports (after implementation).

Each tier requires the verifier's extended verification before staging and the final commit (intermediate slot commits on a multi-slot seam each carry their own recorded slot check); for the exact commands per tier see **Verification Policy**.

Every tier still requires:
- A seam plan, reviewed by the reviewer agent.
- A seam report (if code changed), reviewed by the reviewer agent.
- Review of the seam's whole diff before the final commit — the staged diff, or on a multi-slot seam the cumulative diff (recorded slot commits plus the staged final slot).

The tier sets **when the human is involved**, not whether review happens.

## Tier 1 -- Docs / Config / Test-Only

**Examples**: Import path fixes, doc wording fixes, test file renames, .gitignore and harness config, bugatti test-only changes.

**Plan gate**: Implementer and reviewer agree, implementation starts automatically.

**Report gate**: Reviewer approves, commit proceeds. Human reviews asynchronously.

**Verification**: required (see **Verification Policy**).

## Tier 2 -- Mechanical No-Behavior-Change

**Examples**: Mechanical code moves with no behavior change, PR review cleanup, new integration tests that do not alter runtime code.

**Plan gate**: Implementer and reviewer agree, implementation starts automatically.

**Report gate**: Reviewer approves, commit proceeds. Human reviews asynchronously. Issues spotted later are flagged and addressed in a follow-up seam.

**Verification**: required (see **Verification Policy**).

## Tier 3 -- Behavior / Schema Change

**Examples**: Auth flow behavior changes, schema migrations, resolution logic changes, anything that changes what the database looks like after a user action, billing or payment logic, permission changes.

**Plan gate**: Reviewer approves the plan, then the coordinator asks the human for explicit approval before implementation begins. That approval covers the seam's scope, boundary and tier -- not the particulars of the Planned Commits table, which is the planner's expected shape. What goes into each unrecorded slot may be re-cut in flight without re-review, and the slot count may change too: approvals are projection-bound, so `commit_slots` and the Planned Commits table sit outside both approval digests and slot re-cuts never re-summon the human. A re-cut that changes any slot's verification command re-gates the reviewer only. Any plan edit outside those slot surfaces stales both approvals. (Approvals recorded before projection binding are whole-file-bound; any byte edit stales them.)

**Report gate**: Reviewer approves the report, then the coordinator asks the human for explicit approval before the final commit and any publication (push or PR). Intermediate slot commits are local-only work products sanctioned by the approved plan; nothing is pushed or published before this gate.

**Implementation repairs**: a report-round implementation finding reopens implementation; the verifier's fresh `verified` (with evidence) on the report is required before re-review and human reapproval (FR-15 — see **Verification Policy**).

**Verification**: required, including full FTUE at flow boundaries (see **Verification Policy**).

## Default

If unsure, default Tier 3.

The reviewer also critiques tier classification. If the implementer says Tier 2 but the reviewer thinks Tier 3, that disagreement surfaces before anything is committed.
