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
once, and that guarantee has to survive a runner restart. This seam replaces the
process-local approach with a persistent deployment lease: a lease row stored in
the deployments database and accessed through a dedicated lease store. A runner
acquires a 90-second lease before deploying, holds it with an owner token, and
releases it by that token when work finishes. If the lease store is unavailable,
the runner fails closed and does not deploy.

## Seam Boundary

In scope:

- `db/deployment_leases.sql` — schema for the persistent lease table.
- `src/deploy/lease_store.rs` — `DeploymentLeaseStore` acquire/release/inspect
  API over that table.
- `src/deploy/runner.rs` — call the lease store around deployment work.

Out of scope: deployment execution semantics, runner scheduling policy, retry
backoff tuning, and any change to how deployment targets are selected. No
in-process caching layer is added or retained.

## Design Decisions

- **Persistent lease, not local state.** Coordination state lives in the
  `deployment_leases` table defined by `db/deployment_leases.sql`, so it is
  shared across runner processes and survives a restart.
- **Lease duration is 90 seconds.** `DeploymentLeaseStore` stamps
  `expires_at = now() + 90s` on acquisition. A lease whose `expires_at` has
  passed is takeable by another runner without manual intervention.
- **Compare-and-swap acquisition.** Acquisition is a single conditional write:
  it succeeds only if no row exists for the target or the existing row is
  expired, matched on the observed prior owner token. Concurrent acquirers
  therefore produce exactly one winner; losers get `LeaseUnavailable` and do not
  deploy.
- **Owner-token release.** Acquisition returns an opaque owner token. Release
  deletes the row only when the stored token equals the presented token. A
  release with a wrong or stale token is rejected and leaves the lease intact,
  so a slow runner cannot free the current holder's lease.
- **Fail closed.** If the lease store is unreachable or returns an error,
  acquisition fails and `src/deploy/runner.rs` aborts the deployment rather than
  proceeding unprotected. Unavailability is never treated as "no lease held".

## Proposed Code Changes

1. `db/deployment_leases.sql`: create table `deployment_leases` keyed by
   deployment target, with columns for owner token, acquired-at, and expires-at,
   plus a uniqueness constraint on the target key.
2. `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with
   `acquire(target) -> Result<LeaseGuard, LeaseError>` performing the 90-second
   compare-and-swap, and `release(target, owner_token) -> Result<(), LeaseError>`
   performing the token-matched delete. Errors distinguish `LeaseUnavailable`
   (held by someone else), `WrongOwner` (token mismatch), and `StoreUnavailable`.
3. `src/deploy/runner.rs`: in `run_deployment`, acquire the lease before any
   deployment work, abort on `LeaseUnavailable` or `StoreUnavailable`, and
   release with the returned owner token on both success and failure paths.

## Migration and Rollback

Migration (forward): apply `db/deployment_leases.sql` to create the
`deployment_leases` table first, and only then deploy the runner build that
acquires leases. The table must exist before the runner uses it, otherwise every
acquisition hits `StoreUnavailable` and, by the fail-closed rule, deployments
stop.

Rollback (reverse order): first deploy a runner build with lease acquisition
disabled, confirm no runner is still acquiring or releasing leases, and only then
drop the `deployment_leases` table. Dropping the table while runners still
acquire leases would fail every deployment closed.

## Test Plan

Commands:

- `cargo test -p deploy lease_store`
- `cargo test -p deploy runner::tests::lease_contention`

Coverage required:

1. **One winner under contention** — concurrent acquisitions for the same target
   yield exactly one successful lease; all others return `LeaseUnavailable`.
2. **Expired-lease takeover** — a lease past its 90-second expiry is acquirable
   by a different runner, and the new owner receives a fresh owner token.
3. **Wrong-owner release rejection** — releasing with a token that does not match
   the stored token returns `WrongOwner` and leaves the lease held by its real
   owner.
4. **Store unavailability** — when the lease store cannot be reached, acquisition
   returns `StoreUnavailable` and `run_deployment` aborts without deploying.

## Identified Risks

- **Clock skew across runners** affects expiry judgement; expiry is evaluated by
  the store using the database clock, not runner-local clocks, to keep the
  90-second window consistent.
- **Deploys longer than 90 seconds** can let a lease expire mid-work and permit a
  takeover. Release is token-matched, so the original runner cannot delete the
  new owner's lease, but long-running deploys must renew or be kept under the
  window; renewal cadence is called out for review.
- **Store outage stops deployments.** Fail-closed is deliberate: a lease store
  outage blocks deploys rather than risking concurrent deployment of the same
  target.
- **Migration ordering mistakes** in either direction cause a full deployment
  outage; the Migration and Rollback section fixes the required order.
