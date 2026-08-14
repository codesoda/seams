# Task 2 — revise three database-worker sections

Read `tasks/common.md` in this experiment first. Use task id `task-2`.

The registered Tier-3 plan describes retry handling in a database-backed worker.
The plan reviewer returned three independent findings:

1. **Design Decisions:** pin the retry budget to exactly two retries after the
   initial attempt. After the budget is exhausted, map the operation to
   `worker_unavailable` with HTTP 503. State that validation errors remain
   non-retryable.
2. **Proposed Code Changes:** correct the implementation anchor to
   `src/policy.rs::evaluate_policy`. State that this function owns the retry
   loop and returns the existing typed error; no new public type is added.
3. **Test Plan:** replace the vague retry-suite instruction with the exact
   command `cargo test -p api policy::tests::retry_budget`. Pin two outcomes:
   two transient failures followed by success returns success, and three
   transient failures return `worker_unavailable` / HTTP 503.

Change exactly these three H2 sections. Preserve front matter plus `Human
Summary`, `Seam Boundary`, and `Identified Risks` byte-for-byte. This is three
bounded section findings, not a structural rewrite.

After revising, package the result exactly as `tasks/common.md` requires.
