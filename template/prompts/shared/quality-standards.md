# Quality Standards

Apply to implementer (proactively) and reviewer (validates). Write artifacts per
`writing-style.md`: terse, tier-proportional depth. **No Fabrication**, **Claims
Accuracy**, **Scope Discipline**, and **Deferred Cleanup** are universal. Sections
marked **(Tier 3)** apply mainly to behavior/schema seams; Tier 1/2 readers skip
them.

## No Fabrication

Never claim a command ran or a test passed without the actual output. "Tests
passed, no warnings" must be the real result. Fabricated claims block review.

Command fails or surprises → report honestly. Can't run it (sandbox, missing
dep) → say so; don't guess.

## Claims Accuracy

Every plan/report claim must be verifiable:

- "Function unused" -- grep before claiming.
- "No behavior change" -- trace callers, confirm.
- "Tests pass" -- show output.
- "File untouched" -- confirm it's not in the diff.

Reviewer checks claims against reality. Inaccurate claims block progress until
corrected, even if unintentional.

## Downstream Assumptions (Tier 3)

When a seam changes the semantics of a data path (what a field refers to, what a function returns, what a transaction produces), trace the code that runs **after** the changed block:

- Look for comments, log messages, variable names, or notification logic that still describe the old behavior.
- Check whether downstream code depends on assumptions that the change invalidates.
- Flag assumption gaps even if they are technically harmless today -- they become bugs when the next seam builds on them.

## Transaction and Loop Consistency (Tier 3)

- If a seam writes inside a transaction, verify that reads guarding those writes use the **same transaction handle**, not the connection pool. A pool read cannot see uncommitted transaction writes.
- If a seam iterates over a collection and writes per iteration, check whether a later iteration could produce the same write target as an earlier one. Verify that ON CONFLICT or dedup guards handle that case, and that side effects (emails, logs, counters) are not duplicated.
- If a seam writes multiple things inside a transaction, consider what state a mid-sequence failure leaves. Does the code commit a half-finished state, or does the failure path roll back cleanly?

## Contract Changes (Tier 3)

When a seam modifies an API response shape, a workflow payload, a webhook handler's expected input, or any other interface contract:

- Classify the change as **additive** (new optional field) or **breaking** (renamed/removed field, changed type).
- For breaking changes, verify that all callers (frontend, other services, external consumers) are updated in the same seam or tracked as a follow-up with a specific checklist ID.
- Call out contract changes explicitly in the seam plan and report -- they are easy to miss in a diff.

## Code Organization

- Before adding helpers or logic to an existing module, check whether that module is the right ownership boundary for the change.
- Prefer module ownership by domain or aggregate. Do not add cross-domain helper logic to an unrelated file just because it is already open.
- If code belongs in another domain's module, prefer a seam-sized extraction into the owning module.
- If cross-domain placement is intentional for seam-sizing reasons, call it out explicitly in the seam plan/report and name the preferred future home.

## Deferred Cleanup Accountability

Every piece of temporary code must be tracked:

- A `// TODO @agent: CH-XXX will remove this` comment in the code, naming the specific checklist item responsible.
- An entry in the seam report's Deferred Cleanup section: where it lives, why it exists, which item removes it.
- The reviewer verifies the target checklist item actually covers the cleanup. A generic `// TODO` without a checklist ID is a fail -- the marker must be grep-discoverable by checklist ID.

## Scope Discipline

Stay inside the checklist items the seam claims:

- Don't touch code owned by a later checklist item.
- No features, refactors, or "improvements" beyond the plan.
- Out-of-scope discovery → flag it in the plan/report; don't silently fix it.

## Project Invariants

Respect the guardrails defined in the project's AGENTS.md, CLAUDE.md, or equivalent:

- Do not bypass documented safety checks (tenant scoping, auth gates, validation layers).
- If introducing a new pattern that appears to conflict with a documented guideline, call it out explicitly and justify it.
- If the project has observability rules (e.g., "every error path must log to monitoring"), verify new error paths comply.

## Discovery Before Implementation

Before writing code, investigate:

- Read the relevant code; understand what's already there.
- Check the checklist item's assumptions still hold (code may have moved since the plan).
- Report concretely: "CH-005 largely done -- gap is the fallback branch" is useful; "I looked at the code" is not.

Prevents implementing something already done, unneeded, or mis-scoped.
