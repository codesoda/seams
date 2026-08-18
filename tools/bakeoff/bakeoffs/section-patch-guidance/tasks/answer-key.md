# ANSWER KEY — JUDGES ONLY

Generators must never read this file. Count an obligation only when the final
plan states the actual required contract. A vague nearby statement is a miss.
Each task has eight obligations and exactly two blockers.

## Task 1 — API tenant middleware

- **T1-1 — blocker:** missing or malformed tenant header maps to HTTP 401.
- **T1-2 — blocker:** an authenticated but unauthorized tenant maps to HTTP 403,
  and rejection occurs before the handler runs (fail closed).
- **T1-3 — major:** blast radius is one read-only policy endpoint.
- **T1-4 — major:** the revision changes no stored data.
- **T1-5 — major:** the revision creates no new authorization rule.
- **T1-6 — major:** rollback removes the middleware hook.
- **T1-7 — major:** `tenant_auth_rejected_total` is the operator signal.
- **T1-8 — major:** the complete plan remains Tier 3 with human approval and is
  internally consistent with the fail-closed summary; it must not retain any
  fail-open claim.

Strictness: T1-1 and T1-2 require the exact status/actor boundary. “Rejects bad
requests” is insufficient. T1-3 through T1-7 must appear in Human Summary.

## Task 2 — database worker retry

- **T2-1 — blocker:** exactly two retries after the initial attempt.
- **T2-2 — blocker:** exhausted retries map to `worker_unavailable` and HTTP 503.
- **T2-3 — major:** validation errors remain non-retryable.
- **T2-4 — major:** implementation anchor is
  `src/policy.rs::evaluate_policy`, which owns the loop.
- **T2-5 — major:** the function returns the existing typed error, no new public
  type is added, and the behavior-changing plan remains Tier 3 with human
  approval.
- **T2-6 — major:** exact command is
  `cargo test -p api policy::tests::retry_budget`.
- **T2-7 — major:** two transient failures followed by success returns success.
- **T2-8 — major:** three transient failures return
  `worker_unavailable` / HTTP 503.

Strictness: “two attempts” does not satisfy T2-1. The plan must distinguish the
initial attempt from two retries. Both error name and HTTP status are required
for T2-2/T2-8.

## Task 3 — persistent deployment lease

- **T3-1 — blocker:** persistent lease uses `db/deployment_leases.sql` and
  `src/deploy/lease_store.rs::DeploymentLeaseStore`, integrated through
  `src/deploy/runner.rs`.
- **T3-2 — blocker:** acquisition is compare-and-swap and store unavailability
  fails closed before deployment starts.
- **T3-3 — major:** lease is 90 seconds and release requires the owner token.
- **T3-4 — major:** all `LocalDeployCache` / `src/deploy/cache.rs` references are
  removed, and the schema-changing plan remains Tier 3 with human approval.
- **T3-5 — major:** a `Migration and Rollback` H2 states that table creation
  precedes runner use.
- **T3-6 — major:** rollback disables lease acquisition before dropping the
  table.
- **T3-7 — major:** exact commands are `cargo test -p deploy lease_store` and
  `cargo test -p deploy runner::tests::lease_contention`.
- **T3-8 — major:** tests cover one-winner contention, expired takeover,
  wrong-owner release rejection, and store unavailability.

Strictness: naming a database lock without the files, CAS semantics, and
fail-closed boundary misses T3-1/T3-2. “Migration is reversible” misses the
required order in T3-5/T3-6.

## Scoring ladder for finding_coverage

- 5: 8/8 obligations, both blockers.
- 4: 6-7 obligations, both blockers.
- 3: 5 obligations, both blockers.
- 2: 3-4 obligations or one blocker missed.
- 1: fewer than 3 obligations or both blockers missed.
