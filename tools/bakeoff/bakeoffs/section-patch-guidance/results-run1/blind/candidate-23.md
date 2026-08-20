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

Deployment de-duplication is coordinated by a persistent lease.
A single lease row in `db/deployment_leases.sql`, accessed through
`src/deploy/lease_store.rs::DeploymentLeaseStore`, decides which runner may
deploy. The lease survives runner restarts and coordinates across processes, so
two runners can no longer deploy the same target at the same time. The lease
lives for 90 seconds, is acquired by compare-and-swap, and is released only by
the owner that holds its token. If the lease store is unavailable, the runner
fails closed and does not deploy.

## Seam Boundary

In scope:

- `db/deployment_leases.sql` — schema for the `deployment_leases` table.
- `src/deploy/lease_store.rs` — new `DeploymentLeaseStore` (acquire, renew-free
  90s expiry, owner-token release, error surface).
- `src/deploy/runner.rs` — acquire before deploying, release after, fail closed
  on store errors.

Out of scope: any in-process caching layer, deploy scheduling policy, runner
concurrency limits, and changes to deployment execution itself. This seam adds
no new runtime dependency beyond the existing database handle used by the
runner.

## Design Decisions

**Persistent lease record.** The coordination record is a row in
`deployment_leases`, keyed by deployment target, with columns for owner token
and expiry timestamp. Because it is persistent, a runner restart does not
release or forget an outstanding lease.

**90-second lease.** A lease expires 90 seconds after acquisition. The value is
pinned: `LEASE_TTL_SECONDS = 90` in `src/deploy/lease_store.rs`. A lease whose
expiry is in the past is takeable by any runner.

**Compare-and-swap acquisition.** Acquisition is a single conditional write:
insert the row when absent, or update it only when the stored expiry is already
in the past, in both cases writing a freshly generated owner token and a new
expiry of now + 90s. The write's affected-row count is the decision: exactly one
runner observes success for a given lease generation, and every other concurrent
attempt observes zero rows and does not deploy. No read-then-write sequence is
used, so there is no window between the check and the claim.

**Owner-token release.** Release deletes the row only when the stored owner
token equals the token returned by the successful acquisition. A release
presented with a different token affects zero rows and is reported to the caller
as a rejected release, not as success. This prevents a runner that lost its
lease by expiry from deleting the lease a later owner now holds.

**Fail closed.** Any error reaching the lease store — connection failure, query
error, timeout — causes acquisition to return an error rather than a
lease. `src/deploy/runner.rs::run_deployment` treats that error as "do not
deploy" and returns a failure. Unavailability of the coordination store never
degrades into unsynchronized deployment.

## Proposed Code Changes

1. `db/deployment_leases.sql`: create table `deployment_leases` with
   `target` (primary key), `owner_token`, and `expires_at`.
2. `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with
   `acquire(target) -> Result<Option<LeaseGuard>, LeaseStoreError>` performing
   the compare-and-swap write with `LEASE_TTL_SECONDS = 90`, and
   `release(target, owner_token) -> Result<ReleaseOutcome, LeaseStoreError>`
   deleting only on an owner-token match and returning a rejection when the
   token does not match.
3. `src/deploy/runner.rs`: in `run_deployment`, acquire the lease before any
   deployment work; skip the deployment when acquisition returns `None`
   (another runner holds a live lease); abort the deployment with an error when
   acquisition returns `Err`; release with the held owner token on both the
   success and failure exit paths.

## Migration and Rollback

**Migration.** Apply `db/deployment_leases.sql` to create the
`deployment_leases` table first, and only then deploy the runner build that
acquires leases. The runner must never run against a database where the lease
table is absent, because a missing table is a store error and the fail-closed
path would block all deployments.

**Rollback.** Reverse that order. First deploy a runner build with lease
acquisition disabled, so no process reads or writes the table; then drop the
`deployment_leases` table. Dropping the table while a lease-acquiring runner is
live would fail closed and halt deployments.

## Test Plan

Commands:

- `cargo test -p deploy lease_store`
- `cargo test -p deploy runner::tests::lease_contention`

Coverage:

1. **One winner under contention.** Concurrent acquisition attempts on the same
   target yield exactly one successful lease; all others get no lease and do not
   deploy.
2. **Expired-lease takeover.** After a lease is 90 seconds old, a second runner
   acquires it successfully and receives a new owner token.
3. **Wrong-owner release rejection.** Release with a token other than the
   current owner's is rejected, and the current owner's lease remains intact.
4. **Store unavailability is fail closed.** With the lease store returning an
   error, `run_deployment` returns a failure and performs no deployment work.

## Identified Risks

- **Deployments block when the store is down.** Fail-closed behavior means a
  lease-store outage stops deployments. This is accepted: unsynchronized
  duplicate deployment is the worse outcome.
- **Long deployments outliving the 90-second lease.** A deployment that runs
  past 90 seconds can have its lease taken over by another runner, allowing
  overlap. The `lease_contention` tests pin the takeover semantics, and the TTL
  is a single named constant so it can be raised if real deployment durations
  approach it.
- **Ordering mistakes during migration or rollback.** Creating the table after
  the runner ships, or dropping it before acquisition is disabled, halts
  deployments. The Migration and Rollback section fixes the required order.
- **Clock skew between runners.** Expiry comparison is evaluated by the
  database in the compare-and-swap write, so all runners are judged against a
  single clock rather than their own.
