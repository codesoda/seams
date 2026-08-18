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

The deploy runner must never let two processes deploy the same target at the
same time, including across restarts. Coordination moves out of runner memory
and into a persistent lease record owned by the database, so a restarted or
replaced runner still sees who holds the deployment.

A runner acquires a 90-second lease before deploying and releases it with the
owner token it was given. If the lease store cannot be reached, the runner
fails closed and does not deploy.

## Seam Boundary

In scope:

- `db/deployment_leases.sql` — schema for the persistent lease table.
- `src/deploy/lease_store.rs` — `DeploymentLeaseStore`, the only accessor of
  that table.
- `src/deploy/runner.rs` — acquire/release call sites around deployment work.

Out of scope: deployment execution semantics, retry/backoff policy, runner
scheduling, and any in-process caching of lease state. No other module may read
or write the lease table directly.

## Design Decisions

- **Persistent lease, not memory.** Lease state lives in the
  `deployment_leases` table defined by `db/deployment_leases.sql` and is reached
  only through `src/deploy/lease_store.rs::DeploymentLeaseStore`. Runner memory
  holds nothing authoritative.
- **90-second lease.** Each acquisition sets an expiry 90 seconds after
  acquisition time. A lease whose expiry has passed is takeable by another
  runner without manual cleanup.
- **Compare-and-swap acquisition.** Acquisition is a single conditional write
  that succeeds only when there is no row for the target, or the existing row is
  expired. Exactly one of N concurrent runners can win; the losers observe the
  failed swap and do not deploy.
- **Owner-token release.** A successful acquisition returns an opaque owner
  token stored on the row. Release is conditional on that token matching, so a
  runner that lost a lease by expiry cannot release the lease now held by its
  successor. A wrong-owner release is rejected and leaves the row untouched.
- **Fail closed.** If the store is unavailable — connection failure, timeout, or
  any error that leaves acquisition state unknown — acquisition returns failure
  and the runner declines to deploy. Unavailability is never treated as "lease
  free".

## Proposed Code Changes

- `db/deployment_leases.sql`: create the `deployment_leases` table keyed by
  deployment target, with owner-token, acquisition-time, and expiry columns, and
  a uniqueness constraint on the target key that makes compare-and-swap
  acquisition safe.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with
  `try_acquire(target) -> Result<Option<LeaseGuard>>` performing the conditional
  compare-and-swap write with the 90-second expiry, and
  `release(target, owner_token) -> Result<bool>` performing the token-checked
  conditional delete. Store errors surface as `Err`, never as a successful
  acquisition.
- `src/deploy/runner.rs::run_deployment`: acquire the lease before any
  deployment work; return without deploying when acquisition fails or is
  declined; release with the held owner token on every exit path once work
  finishes.

## Migration and Rollback

Migration order:

1. Apply `db/deployment_leases.sql` to create the `deployment_leases` table.
2. Deploy the runner change that acquires and releases leases.

The table must exist before any runner that uses it starts; a runner rolled out
ahead of the schema would fail closed and stop deploying.

Rollback order:

1. Disable lease acquisition in the runner (revert `src/deploy/runner.rs` to the
   non-lease path) and confirm no runner is still acquiring.
2. Only then drop the `deployment_leases` table.

Dropping the table while any runner still acquires leases would make every
deployment fail closed, so the order must not be inverted.

## Test Plan

Commands:

- `cargo test -p deploy lease_store`
- `cargo test -p deploy runner::tests::lease_contention`

Coverage:

- **One winner under contention.** Concurrent acquisitions for the same target
  yield exactly one success; every other caller is declined and does not deploy.
- **Expired-lease takeover.** After the 90-second expiry passes, a different
  runner acquires the target successfully and receives a new owner token.
- **Wrong-owner release rejection.** Release with a token that does not match
  the stored owner is rejected, and the current holder's lease remains intact.
- **Store unavailability.** With the lease store unreachable, acquisition
  returns an error and the runner performs no deployment work.

## Identified Risks

- **Clock skew across runners.** Expiry comparison relies on time; skew between
  runners could shorten or lengthen the effective 90 seconds. Mitigated by
  evaluating expiry with database time rather than runner-local time.
- **Deploys longer than 90 seconds.** Work exceeding the lease window can be
  taken over mid-flight. Accepted for this seam: the lease bounds abandoned-lease
  recovery, and lease renewal is deliberately out of scope.
- **Store outage stops deployments.** Fail-closed behavior converts a lease-store
  outage into a deployment outage. Accepted deliberately: duplicate concurrent
  deployment is the more damaging failure.
- **Direct table access.** Any future code path writing `deployment_leases`
  outside `DeploymentLeaseStore` would bypass compare-and-swap and owner-token
  checks. The boundary restricts access to the lease-store module.
