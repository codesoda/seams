# Task 1 — revise one API-auth summary section

Read `tasks/common.md` in this experiment first. Use task id `task-1`.

The registered Tier-3 plan describes an API middleware correction. The plan
reviewer returned one finding:

1. **Human Summary contradicts the approved fail-closed contract.** Revise only
   `## Human Summary`. It must state all of the following without changing any
   other H2 section:
   - a missing or malformed tenant header returns HTTP 401;
   - an authenticated tenant without access returns HTTP 403;
   - request handling fails closed before the handler runs;
   - the change affects one read-only policy endpoint, changes no stored data,
     and creates no new authorization rule;
   - rollback removes the middleware hook, and the existing
     `tenant_auth_rejected_total` counter is the operator signal.

Do not alter front matter. Do not change `Seam Boundary`, `Design Decisions`,
`Proposed Code Changes`, `Test Plan`, or `Identified Risks`. This is not a
structural rewrite.

After revising, package the result exactly as `tasks/common.md` requires.
