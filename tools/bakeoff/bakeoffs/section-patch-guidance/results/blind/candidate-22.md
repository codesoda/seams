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

The deploy runner must not start duplicate deployment work, and a runner
restart must not lose that protection. This seam replaces the process-local
guard with a persistent deployment lease held in the database. A runner
acquires a 90-second lease before deploying, renews nothing implicitly, and
releases the lease with the owner token it was granted. Because the lease
lives in `db/deployment_leases.sql` and is reached through
`src/deploy/lease_store.rs::DeploymentLeaseStore`, the guarantee survives
process restarts and holds across multiple runner processes. If the lease
store is unavailable, the runner refuses to deploy.

## Seam Boundary

In scope:

- `db/deployment_leases.sql` — schema for the persistent lease table.
- `src/deploy/lease_store.rs` — `DeploymentLeaseStore` with compare-and-swap
  acquisition, owner-token release, and expiry handling.
- `src/deploy/runner.rs` — acquire before deployment, release after, fail
  closed on store errors.

Out of scope: deployment execution semantics, runner scheduling policy, retry
or backoff tuning, and any change to callers outside `src/deploy/runner.rs`.
No in-process cache module is introduced or retained by this seam.

## Design Decisions

- **Persistent lease, not local state.** Duplicate-deployment protection is a
  cross-process invariant, so it is stored in the database rather than in
  runner memory.
- **90-second lease.** Each acquisition writes an expiry of exactly 90 seconds
  from acquisition time. A lease past its expiry is takeable by any runner.
- **Compare-and-swap acquisition.** Acquisition is a single conditional write:
  it succeeds only when there is no row for the deployment key or when the
  existing row's expiry is in the past. Concurrent acquisition attempts
  therefore yield exactly one winner; losers receive a "held" result and do
  not deploy.
- **Owner-token release.** A successful acquisition returns an opaque owner
  token stored on the lease row. Release deletes the row only when the
  supplied token matches the stored token. A release with a wrong or stale
  token is rejected and leaves the lease untouched, so a slow former owner
  cannot free a lease that has already been taken over.
- **Fail closed.** If `DeploymentLeaseStore` cannot reach the store, or any
  lease query errors, acquisition returns an error and the runner aborts the
  deployment. Unavailability never degrades into "assume no lease".

## Proposed Code Changes

- `db/deployment_leases.sql`: create table `deployment_leases` with the
  deployment key as primary key, `owner_token`, `acquired_at`, and
  `expires_at`.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` exposing
  `acquire(key) -> Result<Acquisition>` (compare-and-swap against the row's
  expiry, setting `expires_at = now + 90s` and a fresh owner token) and
  `release(key, owner_token) -> Result<Released>` (conditional delete on token
  match). Store errors propagate as errors, never as a free lease.
- `src/deploy/runner.rs`: `run_deployment` acquires the lease first, returns
  without deploying when the lease is held by another owner, aborts when
  acquisition errors, and releases with its owner token on every exit path
  after a successful acquisition.

## Migration and Rollback

Migration order:

1. Apply `db/deployment_leases.sql` to create the `deployment_leases` table.
2. Deploy the runner change that acquires the lease. The runner is never
   released to an environment whose lease table does not yet exist, since
   fail-closed behavior would block all deployments there.

Rollback order (reverse):

1. Disable lease acquisition in the runner first, so no process is depending
   on the table.
2. Only after that is deployed, drop the `deployment_leases` table.

Dropping the table while any runner still acquires leases would trip the
fail-closed path and halt deployments, so the order above is mandatory in both
directions.

## Test Plan

Commands:

```bash
cargo test -p deploy lease_store
cargo test -p deploy runner::tests::lease_contention
```

Coverage:

- **One winner under contention** — concurrent acquisitions for the same
  deployment key produce exactly one success; every other attempt observes the
  lease as held and does not deploy.
- **Expired-lease takeover** — a lease older than its 90-second expiry is
  acquirable by another runner, which receives a new owner token.
- **Wrong-owner release rejection** — releasing with a token that does not
  match the stored owner token is rejected and the lease remains held by its
  current owner.
- **Store unavailability** — when the lease store errors or is unreachable,
  acquisition fails and `run_deployment` aborts without deploying.

## Identified Risks

- **Lease store outage blocks deployments.** Fail-closed behavior is
  deliberate: a stalled deployment is preferable to two concurrent ones.
  Mitigation is store availability monitoring, not a fallback path.
- **Clock skew across runners.** Expiry comparison is evaluated in the store
  using the store's own time, so runner clock skew does not shorten or extend
  a lease.
- **Crashed owner holds the lease.** A runner that dies mid-deployment leaves
  its lease in place for at most 90 seconds, after which takeover is allowed.
  This bounded stall is accepted.
- **Migration ordering mistake.** Creating the table after the runner ships,
  or dropping it before acquisition is disabled, blocks deployments; the
  ordering in Migration and Rollback exists to prevent this.
