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

Deployment de-duplication moves from a process-local cache to a persistent lease.
The runner acquires a 90-second lease in a shared store before it starts
deployment work, and releases it with an owner token when the work finishes. A
restarted or second runner process can no longer start a duplicate deployment,
because ownership lives in the store rather than in one process's memory. If the
store cannot be reached, the runner refuses to deploy.

## Seam Boundary

Change exactly three files:

- `db/deployment_leases.sql` — schema for the persistent lease table.
- `src/deploy/lease_store.rs` — `DeploymentLeaseStore`, the only code that talks
  to the lease table.
- `src/deploy/runner.rs` — call the lease store around deployment work.

Out of scope: scheduler changes, deployment execution logic, any second
coordination mechanism, and any in-process caching of lease state.

## Design Decisions

Lease record: one row per deployment key, holding the key, an owner token, and an
expiry timestamp.

- **Lease duration is 90 seconds.** Expiry is stored on the row; a lease whose
  expiry has passed is takeable by any runner.
- **Acquisition is compare-and-swap.** A runner generates a fresh owner token and
  performs a single conditional write that succeeds only when no row exists for
  the key or the existing row is expired. Exactly one concurrent runner wins; the
  losers do not deploy.
- **Release is owner-token checked.** Release deletes the row only when the
  stored owner token equals the caller's token. A release presenting a wrong or
  stale token is rejected and leaves the lease intact, so a runner that lost the
  lease to expiry cannot delete the current owner's lease.
- **Store unavailability fails closed.** Any error reaching the lease store —
  connection failure, timeout, or query error — is treated as "lease not held".
  The runner aborts the deployment rather than proceeding unprotected.

No lease state is cached in the runner process; every acquisition and release
goes to the store.

## Proposed Code Changes

- `db/deployment_leases.sql`: create the `deployment_leases` table keyed by
  deployment key, with `owner_token` and `expires_at` columns.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with
  compare-and-swap acquisition returning an owner token on success, and an
  owner-token release that rejects non-owners. Store errors surface as failures,
  never as success.
- `src/deploy/runner.rs`: in `run_deployment`, acquire the lease before starting
  deployment work, abort when acquisition fails or errors, and release with the
  held owner token when the work finishes.

## Migration and Rollback

**Migration.** Apply `db/deployment_leases.sql` to create the lease table first,
then deploy the runner change. The runner must never reach a build that acquires
leases before the table exists.

**Rollback.** Reverse that order: first disable lease acquisition by reverting
the runner to the pre-lease build, confirm no runner is acquiring leases, and
only then drop the lease table. Dropping the table while lease-acquiring runners
are live would fail every deployment closed.

## Test Plan

Run exactly:

```bash
cargo test -p deploy lease_store
cargo test -p deploy runner::tests::lease_contention
```

Coverage:

- **One winner under contention** — concurrent acquisitions for the same key
  produce exactly one successful lease; the others fail and do not deploy.
- **Expired-lease takeover** — once the 90-second expiry has passed, a new runner
  acquires the lease for the same key.
- **Wrong-owner release rejected** — releasing with a token that does not match
  the stored owner token is rejected and the lease remains held.
- **Store unavailable** — when the lease store cannot be reached, acquisition
  fails and the runner aborts the deployment instead of proceeding.

## Identified Risks

- **Lease held by a crashed runner.** A runner that dies mid-deployment leaves a
  lease that blocks the key for up to 90 seconds. Accepted: the expiry bounds the
  stall.
- **Deployment longer than the lease.** Work exceeding 90 seconds can have its
  lease taken over, allowing a second deployment. Mitigated by owner-token
  release, which stops the original runner from silently clearing the new owner's
  lease; the contention test pins this behavior.
- **Store outage stops deployments.** Fail-closed means a lease-store outage
  blocks all deployments. Accepted deliberately over the duplicate-deployment
  risk of failing open.
- **Migration ordering.** Applying the runner change before the schema, or
  dropping the table before disabling acquisition, breaks deployment; the
  Migration and Rollback ordering is mandatory.
