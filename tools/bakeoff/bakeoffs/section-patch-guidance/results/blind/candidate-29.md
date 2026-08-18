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

The deploy runner must not let two processes deploy the same target at once,
even across restarts. Coordination moves to a persistent lease: the runner
acquires a 90-second lease row before deploying and releases it with an owner
token when the deployment finishes. If the lease store is unavailable, the
runner refuses to deploy (fail closed) rather than risking a duplicate
deployment.

## Seam Boundary

Change exactly three files:

- `db/deployment_leases.sql` — schema for the persistent lease table.
- `src/deploy/lease_store.rs` — `DeploymentLeaseStore` acquire/release/inspect.
- `src/deploy/runner.rs` — call the lease store around `run_deployment`.

Do not change deployment execution semantics, runner scheduling, or any module
outside these three files. No in-process caching of lease state is introduced.

## Design Decisions

- Leases are persistent rows in `deployment_leases`, keyed by deployment target,
  storing `owner_token`, `acquired_at`, and `expires_at`.
- Lease duration is pinned at 90 seconds. `expires_at = acquired_at + 90s`.
- Acquisition is a single compare-and-swap: the write succeeds only when no row
  exists for the target or the existing row is expired. Exactly one contender
  can win a given lease generation; losers get a "held" result and do not
  deploy.
- Release is owner-token scoped: a release deletes the row only when the stored
  `owner_token` matches the caller's token. A wrong-owner release is rejected
  and leaves the lease intact.
- Expired leases may be taken over by a new acquirer, which mints a fresh owner
  token; the previous owner's later release is then rejected as wrong-owner.
- Fail closed: if the lease store is unavailable (connection or query error),
  acquisition returns an error and the runner aborts the deployment. Unavailable
  is never treated as "free".

## Proposed Code Changes

- `db/deployment_leases.sql`: create table `deployment_leases` with
  `target` primary key, `owner_token`, `acquired_at`, `expires_at`.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with
  `acquire(target) -> Result<LeaseOutcome, LeaseStoreError>` performing the
  90-second compare-and-swap, and
  `release(target, owner_token) -> Result<ReleaseOutcome, LeaseStoreError>`
  enforcing owner-token matching.
- `src/deploy/runner.rs`: `run_deployment` acquires a lease first, skips when
  the lease is held, aborts on `LeaseStoreError`, and releases with its own
  owner token in all exit paths after a successful acquire.

## Migration and Rollback

Migration: apply `db/deployment_leases.sql` to create the `deployment_leases`
table first, then deploy the runner build that acquires leases. The runner must
never run against a missing table.

Rollback: first deploy a runner build with lease acquisition disabled, confirm
no runner is acquiring or releasing leases, then drop the `deployment_leases`
table. Never drop the table while a lease-acquiring runner is live.

## Test Plan

- `cargo test -p deploy lease_store`
- `cargo test -p deploy runner::tests::lease_contention`

Coverage:

1. One-winner contention: concurrent acquires for one target yield exactly one
   winner; the others observe the lease as held and do not deploy.
2. Expired-lease takeover: after the 90-second lease expires, a new acquirer
   succeeds and receives a fresh owner token.
3. Wrong-owner release rejection: releasing with a non-matching owner token is
   rejected and the lease row remains.
4. Store unavailability: an unavailable lease store makes acquisition fail and
   the runner aborts the deployment (fail closed).

## Identified Risks

- Clock skew between runner hosts can shorten or lengthen the effective 90-second
  lease window; expiry is evaluated by the store to keep one time source.
- A runner killed mid-deployment leaves its lease held until expiry, delaying
  the next deployment by up to 90 seconds. Accepted over duplicate deployment.
- Lease-store outages block all deployments by design (fail closed); this trades
  availability for the duplicate-deployment guarantee.
- Applying migration and rollback steps out of order can leave the runner
  pointing at a missing table; the ordered steps above are mandatory.
