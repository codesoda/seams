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

The deploy runner must not let two runner processes deploy the same target at
once, and that guarantee has to survive a runner restart. The runner now takes a
persistent deployment lease from a shared store instead of a process-local
cache: it acquires a 90-second lease with a compare-and-swap, holds an owner
token for the duration, and releases the lease with that token when the
deployment finishes. If the lease store is unavailable the runner fails closed
and does not deploy.

## Seam Boundary

Change `db/deployment_leases.sql`, `src/deploy/lease_store.rs`, and
`src/deploy/runner.rs`. The schema file defines the lease table, the lease-store
module owns all lease reads and writes through
`src/deploy/lease_store.rs::DeploymentLeaseStore`, and the runner calls that
store around a deployment. Do not change deployment execution semantics, add
other coordination mechanisms, or touch modules outside these three files.

## Design Decisions

Deployment coordination is a persistent lease, not an in-process cache. State
lives in the `deployment_leases` table defined by `db/deployment_leases.sql` and
is reached only through
`src/deploy/lease_store.rs::DeploymentLeaseStore`.

- Lease duration is pinned at 90 seconds. A lease whose expiry is in the past is
  expired and may be taken over.
- Acquisition is a single compare-and-swap: the insert/update succeeds only when
  no row exists for the deployment key or the existing row is expired. Exactly
  one contender wins; every other contender observes the conflict and does not
  deploy.
- A successful acquisition returns an owner token. Release is authorized by that
  token: a release presenting a different token is rejected and leaves the lease
  intact.
- Behavior is fail-closed. If the lease store is unavailable — connection
  failure, timeout, or query error — acquisition returns an error and the runner
  refuses to deploy rather than proceeding unprotected.

## Proposed Code Changes

- `db/deployment_leases.sql`: create the `deployment_leases` table keyed by
  deployment key, with the owner token and lease expiry timestamp, plus the
  uniqueness constraint that makes compare-and-swap acquisition safe.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with
  `acquire(deployment_key) -> Result<Lease, LeaseError>` performing the
  90-second compare-and-swap acquisition and returning the owner token, and
  `release(deployment_key, owner_token) -> Result<(), LeaseError>` rejecting a
  wrong-owner release. Store errors surface as `LeaseError` and are never
  swallowed.
- `src/deploy/runner.rs`: `run_deployment` acquires a lease before doing any
  deployment work, aborts without deploying when acquisition fails or errors,
  and releases the lease with its owner token when the deployment finishes.

## Migration and Rollback

Migration is ordered so the runner never queries a missing table: apply
`db/deployment_leases.sql` to create the `deployment_leases` table first, verify
the table exists, and only then deploy the runner build that acquires leases.

Rollback is the reverse order: first disable lease acquisition by deploying the
runner build that does not take leases, confirm no runner is still acquiring or
holding leases, and only then drop the `deployment_leases` table. Dropping the
table while a lease-acquiring runner is live would make every acquisition fail
closed and stop deployments.

## Test Plan

Run both commands:

```
cargo test -p deploy lease_store
cargo test -p deploy runner::tests::lease_contention
```

Coverage:

- One winner under contention: concurrent acquisitions for the same deployment
  key yield exactly one successful lease; the others do not deploy.
- Expired-lease takeover: once the 90-second lease has expired, a new contender
  acquires the lease and receives a fresh owner token.
- Wrong-owner release rejection: a release with a token that does not match the
  lease owner is rejected and the lease remains held by its owner.
- Store unavailability: when the lease store cannot be reached, acquisition
  returns an error and the runner fails closed without deploying.

## Identified Risks

- A runner that crashes while holding a lease blocks the deployment key until
  the 90-second lease expires; expired-lease takeover bounds the delay.
- Fail-closed behavior means a lease-store outage stops deployments. This is
  accepted: refusing to deploy is safer than concurrent deploys.
- Clock skew between runners shifts effective expiry; expiry is evaluated by the
  lease store so a single clock governs takeover.
- Migration ordering is a real hazard in both directions — creating the table
  after the runner ships, or dropping it before acquisition is disabled, causes
  a deployment stoppage. The ordering above is required.
