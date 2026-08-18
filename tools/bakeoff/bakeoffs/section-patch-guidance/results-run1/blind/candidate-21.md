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
and that guarantee has to survive a runner restart. This seam replaces the
discarded in-process cache design with a persistent deployment lease: a row in
`db/deployment_leases.sql` acquired and released through
`src/deploy/lease_store.rs::DeploymentLeaseStore`. A lease is pinned at 90
seconds, acquired by compare-and-swap, and released only by the owner token
that acquired it. If the lease store is unavailable the runner fails closed and
does not deploy.

## Seam Boundary

Implementation is limited to three files:

- `db/deployment_leases.sql` — schema for the lease table.
- `src/deploy/lease_store.rs` — `DeploymentLeaseStore` acquire/release API.
- `src/deploy/runner.rs` — call sites that acquire before deploying and release
  after finishing.

Out of scope: changing the deployment work itself, adding a second coordination
mechanism, retry/backoff policy tuning beyond fail-closed behavior, and any
caller outside `src/deploy/runner.rs`.

## Design Decisions

- **Persistent lease, not process-local state.** Coordination state lives in the
  database so a restarted or second runner observes the same lease.
- **90-second lease duration.** Every acquired lease carries an expiry of
  `now + 90s`. The value is a single named constant in
  `src/deploy/lease_store.rs`; nothing else may choose its own duration.
- **Compare-and-swap acquisition.** Acquisition is one conditional write that
  succeeds only when no lease row exists for the target or the existing row is
  expired. Two concurrent acquirers therefore produce exactly one winner; the
  loser gets a refusal, not a lease.
- **Owner-token release.** Acquisition returns an opaque owner token stored on
  the lease row. Release is conditional on that token matching, so a stale
  holder whose lease already expired and was taken over cannot release the new
  owner's lease. A wrong-owner release is rejected and leaves the lease intact.
- **Expired-lease takeover.** An expired lease is not a permanent block: the
  next acquirer takes it over through the same compare-and-swap and receives a
  fresh owner token, which invalidates the previous token.
- **Fail closed.** If the lease store is unreachable or the acquisition query
  errors, the runner treats this as "lease not held" and refuses to deploy.
  Unavailability never degrades into an unguarded deployment.

## Proposed Code Changes

- `db/deployment_leases.sql`: create the `deployment_leases` table keyed by
  deployment target, with owner token and expiry columns and a uniqueness
  constraint on the target so compare-and-swap is enforced by the database.
- `src/deploy/lease_store.rs`: add `DeploymentLeaseStore` with an acquire
  operation returning either an owner token or a refusal, a release operation
  taking the owner token, the 90-second duration constant, and an error type
  that distinguishes "lease held by another owner" from "store unavailable".
- `src/deploy/runner.rs`: `run_deployment` acquires a lease before starting
  work, aborts without deploying on refusal or store error, and releases with
  its owner token in all exit paths after a successful acquisition.

## Migration and Rollback

Migration is ordered so the runner never queries a table that does not exist:

1. Apply `db/deployment_leases.sql` to create the `deployment_leases` table.
2. Verify the table exists and is readable/writable by the runner's database
   role.
3. Only then deploy the runner build that acquires leases.

Rollback reverses that order so the runner never queries a table that has been
removed:

1. Disable lease acquisition first, by rolling the runner back to the build that
   does not call `DeploymentLeaseStore`.
2. Confirm no runner process is still acquiring or releasing leases.
3. Only then drop the `deployment_leases` table.

## Test Plan

Exact commands:

- `cargo test -p deploy lease_store`
- `cargo test -p deploy runner::tests::lease_contention`

Required coverage:

- **One winner under contention.** Two concurrent acquisitions for the same
  target: exactly one receives an owner token, the other is refused.
- **Expired-lease takeover.** After a lease passes its 90-second expiry, a new
  acquirer succeeds and receives a different owner token.
- **Wrong-owner release rejection.** Releasing with a token that does not match
  the stored owner token is rejected and the lease remains held.
- **Store unavailability.** With the lease store unreachable, `run_deployment`
  fails closed: it returns an error and performs no deployment work.

## Identified Risks

- **Lease store outage stops deployments.** Fail-closed behavior means an
  unavailable store blocks all deploys. Accepted: a blocked deploy is preferable
  to two concurrent deploys, and the failure is loud.
- **Work outliving the 90-second lease.** A deployment longer than the lease can
  have its lease taken over while it is still running. The owner-token release
  check keeps the takeover from being silently undone; contention tests pin this
  behavior so a duration change is a deliberate, reviewed edit.
- **Clock skew across runner hosts.** Expiry comparisons depend on the database
  clock rather than host clocks; all expiry evaluation happens inside the
  compare-and-swap statement to keep a single time source.
- **Ordering mistakes during migration or rollback.** Running the steps out of
  order exposes the runner to a missing table; the ordering above is part of the
  acceptance criteria for this seam, not a suggestion.
