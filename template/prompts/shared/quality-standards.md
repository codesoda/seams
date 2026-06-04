# Quality Standards

These standards apply to both the implementing and reviewing agents. The implementer must meet them proactively. The reviewer must validate against them.

## No Fabrication

Never claim a command ran without actually running it, or claim a test passed without seeing the output. If you say "tests passed with no warnings," that must be the actual result. Fabricated claims are a blocking review finding.

If a command fails or produces unexpected output, report it honestly. If you cannot run a command (sandbox restriction, missing dependency), say so explicitly rather than guessing at the result.

## Claims Accuracy

Every claim in a seam plan or report must be verifiable:

- "This function is unused" -- verify with a grep before claiming it.
- "No behavior change" -- trace the callers and confirm.
- "Tests pass" -- show the output.
- "This file is untouched" -- confirm it is not in the diff.

The reviewer will check claims against reality. Inaccurate claims, even if unintentional, must be corrected before the seam can progress.

## Downstream Assumptions

When a seam changes the semantics of a data path (what a field refers to, what a function returns, what a transaction produces), trace the code that runs **after** the changed block:

- Look for comments, log messages, variable names, or notification logic that still describe the old behavior.
- Check whether downstream code depends on assumptions that the change invalidates.
- Flag assumption gaps even if they are technically harmless today -- they become bugs when the next seam builds on them.

## Transaction and Loop Consistency

- If a seam writes inside a transaction, verify that reads guarding those writes use the **same transaction handle**, not the connection pool. A pool read cannot see uncommitted transaction writes.
- If a seam iterates over a collection and writes per iteration, check whether a later iteration could produce the same write target as an earlier one. Verify that ON CONFLICT or dedup guards handle that case, and that side effects (emails, logs, counters) are not duplicated.
- If a seam writes multiple things inside a transaction, consider what state a mid-sequence failure leaves. Does the code commit a half-finished state, or does the failure path roll back cleanly?

## Contract Changes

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

Stay within the boundaries of the checklist items the seam claims to cover:

- Do not accidentally touch code that belongs to a later checklist item.
- Do not add features, refactor surrounding code, or make "improvements" beyond what the seam plan describes.
- If you discover something that needs attention but is out of scope, flag it in the seam plan/report -- do not silently fix it.

## Project Invariants

Respect the guardrails defined in the project's AGENTS.md, CLAUDE.md, or equivalent:

- Do not bypass documented safety checks (tenant scoping, auth gates, validation layers).
- If introducing a new pattern that appears to conflict with a documented guideline, call it out explicitly and justify it.
- If the project has observability rules (e.g., "every error path must log to monitoring"), verify new error paths comply.

## Discovery Before Implementation

Before writing any code, investigate:

- Read the relevant code and understand what is already in place.
- Check whether the checklist item's assumptions still hold (code may have changed since the plan was written).
- Report a concrete assessment: "CH-005 is largely already done -- the gap is in the fallback branch" is useful. "I looked at the code and it needs changes" is not.

This prevents implementing something that is already done, not needed, or scoped incorrectly.
