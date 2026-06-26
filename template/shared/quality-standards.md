# Quality Standards

Apply to implementer (proactively) and reviewer (validates). Write artifacts per **Writing Style**: terse, tier-proportional depth. **No Fabrication**, **Claims Accuracy**, **Scope Discipline**, **Deferred Cleanup** are universal. Sections marked **(Tier 3)** apply mainly to behavior/schema seams; Tier 1/2 readers skip them.

## No Fabrication

Never claim a command ran or a test passed without the actual output. "Tests passed, no warnings" must be the real result. Fabricated claims block review.

Command fails or surprises → report honestly. Can't run it (sandbox, missing dep) → say so; don't guess.

## Claims Accuracy

Every plan/report claim must be verifiable:

- "Function unused" -- grep before claiming.
- "No behavior change" -- trace callers, confirm.
- "Tests pass" -- show output.
- "File untouched" -- confirm it's not in the diff.

Reviewer checks claims against reality. Inaccurate claims block progress until corrected, even if unintentional.

## Downstream Assumptions (Tier 3)

When a seam changes the semantics of a data path (what a field refers to, what a function returns, what a transaction produces), trace code that runs **after** the changed block:

- Look for comments, log messages, variable names, or notification logic still describing old behavior.
- Check whether downstream code depends on assumptions the change invalidates.
- Flag assumption gaps even if harmless today -- they become bugs when the next seam builds on them.

## Transaction and Loop Consistency (Tier 3)

- Seam writes inside a transaction → verify reads guarding those writes use the **same transaction handle**, not the connection pool. A pool read cannot see uncommitted transaction writes.
- Seam iterates a collection and writes per iteration → check whether a later iteration could produce the same write target as an earlier one. Verify ON CONFLICT or dedup guards handle it, and side effects (emails, logs, counters) are not duplicated.
- Seam writes multiple things inside a transaction → consider what state a mid-sequence failure leaves. Does it commit a half-finished state, or roll back cleanly?

## Contract Changes (Tier 3)

When a seam modifies an API response shape, workflow payload, webhook handler input, or any interface contract:

- Classify as **additive** (new optional field) or **breaking** (renamed/removed field, changed type).
- For breaking changes, verify all callers (frontend, other services, external consumers) are updated in the same seam or tracked as a follow-up with a specific checklist ID.
- Call out contract changes explicitly in plan and report -- easy to miss in a diff.

## Code Organization

- Before adding helpers or logic to an existing module, check it's the right ownership boundary.
- Prefer module ownership by domain or aggregate. Don't add cross-domain helper logic to an unrelated file just because it's open.
- If code belongs in another domain's module, prefer a seam-sized extraction into the owning module.
- If cross-domain placement is intentional for seam-sizing, call it out in the plan/report and name the preferred future home.

## Deferred Cleanup Accountability

Track every piece of temporary code:

- A `// TODO @agent: CH-XXX will remove this` comment naming the specific checklist item responsible.
- An entry in the seam report's Deferred Cleanup section: where it lives, why it exists, which item removes it.
- Reviewer verifies the target checklist item actually covers the cleanup. A generic `// TODO` without a checklist ID is a fail -- the marker must be grep-discoverable by checklist ID.

## Scope Discipline

Stay inside the checklist items the seam claims:

- Don't touch code owned by a later checklist item.
- No features, refactors, or "improvements" beyond the plan.
- Out-of-scope discovery → flag it in the plan/report; don't silently fix it.

## Project Invariants

Respect guardrails in the project's AGENTS.md, CLAUDE.md, or equivalent:

- Don't bypass documented safety checks (tenant scoping, auth gates, validation layers).
- New pattern conflicting with a documented guideline → call it out and justify it.
- Observability rules (e.g. "every error path must log to monitoring") → verify new error paths comply.

## Discovery Before Implementation

Before writing code, investigate:

- Read the relevant code; understand what's there.
- Check the checklist item's assumptions still hold (code may have moved since the plan).
- Report concretely: "CH-005 largely done -- gap is the fallback branch" is useful; "I looked at the code" is not.

Prevents implementing something already done, unneeded, or mis-scoped.
