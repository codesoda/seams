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

The deploy runner must never run two deployments for the same target at once,
including across process restarts and across multiple runner hosts. Mutual
exclusion is held in a persistent lease row rather than in process memory, so a
restarted or crashed runner cannot lose the exclusion it was relying on.

## Seam Boundary

Change `db/deployment_leases.sql`, `src/deploy/lease_store.rs`, and
`src/deploy/runner.rs`. The schema file defines the lease table, the lease-store
module owns all lease reads and writes, and the runner acquires and releases the
lease around a deployment. Do not change deployment execution logic, scheduling,
or any other module in this seam.

## Design Decisions

Persist deployment exclusion in a lease row defined by
`db/deployment_leases.sql` and accessed only through
`src/deploy/lease_store.rs::DeploymentLeaseStore`.

- Lease duration is pinned at 90 seconds. Expiry is stored as an absolute
  timestamp written at acquisition time.
- Acquisition is a compare-and-swap: a lease is granted only if no row exists
  for the target or the existing row is expired, and the swap is conditioned on
  the observed row state. Exactly one concurrent caller can win; losers get a
  not-acquired result rather than an error.
- Each successful acquisition mints an opaque owner token. Release requires the
  matching owner token; a release presenting a wrong or stale token is rejected
  and leaves the existing lease untouched.
- Behavior is fail-closed. If the lease store is unavailable or a lease
  operation errors, the runner does not deploy; it aborts the attempt and
  surfaces the failure.

## Proposed Code Changes

- `db/deployment_leases.sql`: create the `deployment_leases` table keyed by
  deployment target, with owner token, acquired-at, and expires-at columns, and
  a uniqueness constraint on the target.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with
  `try_acquire(target) -> Option<LeaseGuardToken>` implementing the 90-second
  compare-and-swap acquisition, and `release(target, owner_token)` enforcing
  owner-token match. Store errors are returned to the caller, never swallowed.
- `src/deploy/runner.rs`: `run_deployment` acquires the lease before any
  deployment work, skips when the lease is held by another owner, releases with
  its owner token on both success and failure paths, and aborts without
  deploying when the store is unavailable.

## Migration and Rollback

Migration: apply `db/deployment_leases.sql` to create the `deployment_leases`
table first, and only then deploy the runner change that acquires leases. The
table must exist before any runner attempts acquisition, otherwise fail-closed
behavior halts deployments.

Rollback: reverse that order. First disable lease acquisition in the runner by
deploying the previous runner build, confirm no runner is acquiring or releasing
leases, and only then drop the `deployment_leases` table. Dropping the table
while lease acquisition is still enabled would fail closed and stop all
deployments.

## Test Plan

Run exactly:

```bash
cargo test -p deploy lease_store
cargo test -p deploy runner::tests::lease_contention
```

Coverage required:

- One-winner contention: concurrent acquisition attempts for the same target
  yield exactly one holder; the others observe not-acquired.
- Expired-lease takeover: after the 90-second lease expires, a new caller
  acquires the lease and receives a fresh owner token.
- Wrong-owner release rejection: a release with a token that does not match the
  stored owner is rejected and the lease remains held.
- Store unavailability: when the lease store cannot be reached, acquisition
  fails closed and the runner performs no deployment.

## Identified Risks

- Clock skew across runner hosts can shorten or lengthen the effective 90-second
  lease; expiry is evaluated against the store's clock to keep one authority.
- Lease-store outage stops all deployments by design. This is accepted: halted
  deployments are preferable to concurrent ones.
- A runner killed mid-deployment leaves a lease held until expiry, delaying the
  next attempt by at most 90 seconds; expired-lease takeover bounds the stall.
- Migration ordering mistakes (runner before table, or table drop before
  disabling acquisition) block deployments until corrected.
