---
artifact: seam_plan
issue: REV-PATCH-3
seam_id: "0001"
title: Persistent deployment lease store
tier: 3
checklist_ids:
  - REV-003
seam_pr_shape: null
depends_on: []
expected_files:
  - db/deployment_leases.sql
  - src/deploy/lease_store.rs
  - src/deploy/runner.rs
risk_flags: []
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-14"
---

## Human Summary

The deploy runner needs single-writer protection that survives process restart.
This seam replaces in-process coordination with a persistent deployment lease
held in a database table. A runner acquires a 90-second lease before it starts
deployment work and releases it with an owner token when the work finishes. If
the lease store is unavailable the runner fails closed and does not deploy, so
two runners can never deploy the same target at once and a crashed runner's
lease expires instead of blocking forever.

## Seam Boundary

Change exactly three files:

- `db/deployment_leases.sql` — schema for the persistent lease table.
- `src/deploy/lease_store.rs` — `DeploymentLeaseStore`, the only code that
  reads or writes the lease table.
- `src/deploy/runner.rs` — acquire before deploying, release after.

Out of scope: any other coordination mechanism, changes to deployment execution
itself, and any process-local caching layer. No in-memory cache module is
introduced or retained by this seam.

## Design Decisions

- **Persistent lease, not a cache.** Lease state lives in
  `db/deployment_leases.sql`, keyed by deployment target, with columns for
  owner token, acquired-at, and expires-at. State survives runner restart.
- **90-second lease duration.** Every acquisition sets `expires_at` to
  acquisition time plus 90 seconds. The value is a single constant in
  `src/deploy/lease_store.rs` and is not configurable in this seam.
- **Compare-and-swap acquisition.** `DeploymentLeaseStore::acquire` performs a
  single conditional write that succeeds only when no row exists for the target
  or the existing row is expired. Concurrent acquisition attempts therefore
  produce exactly one winner; losers receive a "lease held" result and do not
  deploy.
- **Owner-token release.** `acquire` returns a freshly generated owner token.
  `DeploymentLeaseStore::release` deletes the row only when the supplied token
  matches the stored owner token. A release with a wrong or stale token is
  rejected and leaves the lease intact for its current owner.
- **Expired-lease takeover.** An expired lease is takeable by compare-and-swap
  without any manual clearing step; takeover mints a new owner token, which
  invalidates any late release from the previous owner.
- **Fail closed.** If the lease store is unreachable or a lease query errors,
  `acquire` returns an error and `src/deploy/runner.rs` aborts the deployment.
  Unavailability is never treated as "no lease held".

## Proposed Code Changes

- `db/deployment_leases.sql`: create the `deployment_leases` table with the
  target key as primary key plus `owner_token`, `acquired_at`, and `expires_at`
  columns.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with `acquire`
  (compare-and-swap, 90-second expiry, returns owner token) and `release`
  (owner-token-checked delete). Store errors surface to the caller as errors.
- `src/deploy/runner.rs`: `run_deployment` calls `DeploymentLeaseStore::acquire`
  before starting work, aborts when acquisition fails or errors, and calls
  `release` with the returned owner token when work finishes or fails.

## Migration and Rollback

**Migration.** Apply `db/deployment_leases.sql` to create the
`deployment_leases` table first, and only then deploy the runner build that
acquires leases. The table must exist before any runner attempts acquisition,
otherwise fail-closed behavior halts all deployments.

**Rollback.** Reverse that order: first deploy a runner build with lease
acquisition disabled, confirm no runner is still acquiring or releasing leases,
and only then drop the `deployment_leases` table. Dropping the table while a
lease-acquiring runner is live would fail all deployments closed.

## Test Plan

Run exactly:

```bash
cargo test -p deploy lease_store
cargo test -p deploy runner::tests::lease_contention
```

Coverage:

- **One winner under contention** — concurrent acquisitions for the same target
  yield exactly one successful lease; the others are refused and do not deploy.
- **Expired-lease takeover** — once a 90-second lease has expired, a new
  acquisition succeeds and issues a new owner token.
- **Wrong-owner release rejected** — `release` with a token that does not match
  the stored owner token fails and leaves the lease in place.
- **Store unavailable** — when the lease store errors or is unreachable,
  acquisition fails and `run_deployment` aborts without deploying.

## Identified Risks

- **Lease store outage stops deployments.** Fail-closed behavior is deliberate:
  blocked deployments are preferred over concurrent ones. Accepted.
- **Crash between acquire and release.** The deployment target is unavailable
  for at most the remaining 90 seconds of the lease, after which takeover is
  automatic. Accepted.
- **Long deployments exceeding 90 seconds.** A deployment running past the lease
  expiry can have its lease taken over. This seam pins a fixed 90-second lease;
  renewal for long-running deployments is out of scope and is flagged for a
  follow-up seam.
- **Clock skew between runners.** Expiry comparison must be evaluated by the
  store, not by runner-local clocks, so skew cannot grant two runners the same
  lease.
