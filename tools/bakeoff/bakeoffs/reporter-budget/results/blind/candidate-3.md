---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per Approval Tiers: changes soft-remove and reactivation semantics / post-action DB state of org membership."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Branch from feat/rl301; PR targets feat/rl301"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md
description: "Complete CH-001 mechanism: per-(org_id, user_id) advisory lock, clock_timestamp() removal stamps, snapshot_started_at guard on bulk soft-remove, guarded upsert skipping fresh removals, sync_snapshot_member repo-owned pool op replacing route-owned tx in both loops."
summary: "CH-001 fully implemented; all integration tests pass; Tier 3 paddock requirement not met (6 infrastructure failures, no application code reached)."
key_points:
  - "All CH-001 items implemented per plan D1–D6; one unplanned re-export in lib.rs required to compile."
  - "143/127/41 integration tests passed across relay-db/api/worker; all 5 race tests pass."
  - "Tier 3 paddock requirement is an open gap: 6 runs, all infrastructure failures, none reached application code."
changed_files:
  - crates/relay-db/src/repos/org.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - crates/relay-db/src/lib.rs
  - crates/relay-api/src/routes/onboarding.rs
  - crates/relay-worker/src/core/sync_org_members.rs
  - crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs
  - crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs
  - crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs
  - agent-tests/github-oauth-canonical-only.test.toml
  - .sqlx/ (3 added, 3 deleted)
verification_summary: "cargo fmt/sqlx-prepare/integration tests all passed; paddock not passed (6 failed runs, open gap)."
followups:
  - "Paddock Tier 3 e2e suite must pass before staging."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-14"
---

# Seam Report: 0001 — Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

**What shipped:** Snapshot membership sync in relay now acquires a per-`(org_id, user_id)` advisory lock before soft-removal and upsert, stamps removals with `clock_timestamp()` under the lock, guards the bulk soft-remove with a `snapshot_started_at` timestamp predicate, and skips upsert for members soft-removed after the snapshot started. Both the API onboarding loop and the worker scheduled loop are now thin callers of a new repo-owned `sync_snapshot_member` pool operation, repairing a pre-existing route-owned-tx boundary violation. Five deterministic two-connection race tests and an updated reconciliation suite ship with the change.

**Divergence from plan:** `crates/relay-db/src/lib.rs` adds a `SnapshotMemberSyncInput` re-export not listed in `expected_files` (required for loop callers to compile); `agent-tests/github-oauth-canonical-only.test.toml` adds Chrome WebAuthentication suppression flags (harness config only, added during paddock debugging); `cargo sqlx prepare` collaterally deleted a `pr_metrics_rollup` `.sqlx` cache entry (implementer confirmed the cached SQL is a pre-refactor form no longer in the tree; see Risk Matrix). Master plan doc is untracked and unstaged.

**Verification:** All seven non-paddock verification commands passed. Tier 3 paddock requirement is **not met** — six attempts all failed on infrastructure (disk exhaustion, cold-compile timeouts, 2FA/passkey stall, provider stream timeout, storage-service readiness timeout); no attempt reached `org.rs`, `onboarding.rs`, or `sync_org_members.rs`.

**Tier 3 — exact change and blast radius:** `org.rs:soft_remove_memberships_absent_from` now filters with `AND ou.updated_at < $3` — memberships updated after snapshot start are no longer soft-removed in that sync cycle. `org.rs:upsert_snapshot_membership_role_by_user_id_tx` returns `false` and skips upsert when `removed_at >= $3` — members soft-removed after snapshot start are not resurrected. `org.rs:soft_remove_user_membership_tx` acquires an advisory lock and stamps with `clock_timestamp()`. Blast radius: org membership soft-remove and snapshot-upsert semantics change for both sync loops. Out of scope: webhook `member_added` path stays on the unguarded upsert method and continues reactivating.

## What Changed

**Lock and timestamp mechanism (CH-001)**
- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — new pub fn; key derivation per D1; identity→membership lock order documented in `acquire_org_membership_advisory_lock_tx`. Per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new pub fn; acquires advisory lock; stamps with `clock_timestamp()` per D3. Per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool wrapper now begin/tx/commit; signature unchanged. Per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains `snapshot_started_at` param and `AND ou.updated_at < $3` predicate per D4 (timestamp guard only, no per-row lock). Per plan.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new pub fn; EXISTS guard on `removed_at >= $3`; returns `bool` (false = skipped fresh removal); delegates to unguarded upsert on pass; webhook path stays on unguarded method per D5. Per plan.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — new pub pool-level op with `SnapshotMemberSyncInput`; composes begin → shadow upsert → display-name repair → guarded membership upsert → commit; repairs route-owned-tx boundary violation per D6. Per plan.

**Snapshot start timestamp (CH-001)**
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` / `query_scalar` per D2; macro-free file; no `.sqlx` impact. Per plan.

**Unplanned: lib.rs re-export**
- `crates/relay-db/src/lib.rs` — adds `SnapshotMemberSyncInput` re-export (one line). Not in `expected_files`. Required for both loop callers to compile; no new API surface change beyond exposing the struct.

**Loop callers (CH-001)**
- `crates/relay-api/src/routes/onboarding.rs` — captures `snapshot_started_at` from `record_started`; per-member route-owned tx block deleted, replaced by one `sync_snapshot_member` call; `members_synced`/`members_skipped_fresh_removal` split on returned bool; `SnapshotInfo.snapshot_at` now the DB-clock start; timestamp threaded into bulk soft-remove; unused identity imports dropped. Per plan.
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap; `SyncOrgMembersOutput` unchanged; skip count tracing-only. Per plan.

**Tests (CH-001)**
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new file (+412 lines); all 5 tests as named in the plan; `wait_for_membership_lock_waiter` polls `pg_locks` for an ungranted waiter on the exact advisory key via the lock-holder's held connection (2-connection pool budget). Per plan.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — `db_now` helper added; `snapshot_started_at` threaded through all 7 existing call sites; 1 new test `soft_remove_skips_membership_updated_after_snapshot_started`; existing assertions unchanged. Per plan.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — threads new `_inner` timestamp param through 2 call sites. Not in `expected_files`; required by the loop signature change.

**Unplanned: harness config**
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with `--disable-blink-features=WebAuthenticationAPI --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI`. Harness config only; no application code changed.

**sqlx cache**
- `.sqlx/` — 3 entries added (two new guarded-query shapes + changed bulk soft-remove); 2 pre-change entries for this seam's modified queries deleted; 1 `pr_metrics_rollup` cycle-time-percentiles entry deleted as collateral — `crates/relay-db/src/repos/pr_metrics_rollup.rs` builds that query at runtime via `format!` / `sqlx::query_as::<_, _>(&percentiles_sql)`; no file in the current tree carries that SQL text; `cargo sqlx prepare` found no current entry for it under any hash.

## Seam Boundary Check

- **Approved slice**: complete CH-001 mechanism — lock helpers, guarded removal, guarded snapshot upsert, `sync_snapshot_member` pool op, timestamp threading in both loops, FR-2 regression tests including genuine two-connection races.
- **Implemented slice**: stays inside the approved slice. The two unplanned staged items (`lib.rs` re-export, Chrome flag line in `github-oauth-canonical-only.test.toml`) and the collateral `.sqlx` deletion introduce no application logic beyond D1–D6.
- **Checklist remainder**: CH-002 (convergence test), CH-003 (removed-count threading), CH-005, CH-006 are deferred per plan. Webhook `member_added` guarding excluded per plan.
- **Overscope check**: Pass. Unplanned items are a compile-required re-export, a harness-only config line, and a cache sweep side-effect; none constitute separable feature work.

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove and reactivation semantics / post-action DB state of org membership.
- **Actual diff tier**: Tier 3. The staged diff changes `removed_at`-stamping behavior, snapshot guard predicates, and the tx boundary pattern for both sync loops. No new tier-driving surface beyond the plan's justification.
- **Gate status**: Plan required reviewer + `/discuss` human approval before implementation (both obtained). Report requires report-reviewer approval + `/discuss` human approval before the final commit. Tier 3 verification policy requires paddock before staging — **paddock is an open gap** (6 failed runs; see Verification Completed).
- **Risk alignment**: D1–D6 all implemented; all plan risk table entries resolved in the diff. Paddock gap is a process gate issue, not a new code risk introduced by the diff.

## Production Deploy Safety

Stacked PR targeting `feat/rl301` (epic branch); no direct push to trunk. Per branching strategy.

## Staged Files

```
crates/relay-db/src/repos/org.rs
crates/relay-db/src/repos/org_member_snapshot_state.rs
crates/relay-db/src/lib.rs
crates/relay-api/src/routes/onboarding.rs
crates/relay-worker/src/core/sync_org_members.rs
crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs
crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs
crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs
agent-tests/github-oauth-canonical-only.test.toml
.sqlx/query-3f8a1c62de5b9047a1f3c8e2b6d4905712fe8a3c5b7d90e1246a8c3f5e7b9d02.json (new)
.sqlx/query-91d4e7b2a86f3c50d9e1b47a2c6f8035e7a9d1c4b62f80a3d5c7e91b4f6a8203.json (new)
.sqlx/query-c25b8e91f47a3d60b8c2e5f91a37d04682b5c8e1f4a7d902c5e8b1f4a7d035e6.json (new)
.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json (deleted)
.sqlx/query-4e8b2d6f9a1c35e7b9d24f6a8c1e35d7f9a2b4c6e8d13f57a9c2e4b6d8f1a305.json (deleted)
.sqlx/query-a97c3e51b8d2f460a8c3e5b7d92f14a6c8e0b3d5f7a92c4e6b8d0f2a41c63e85.json (deleted)
```

Untracked, NOT staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`.

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0001-fmt-check-20260714T202611Z-9e4b`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed; cache regenerated, 3 entries added, 3 removed (`0001-sqlx-prepare-20260714T202618Z-b3a7`)
- `cargo test -p relay-db --features integration` — 143 passed, 0 failed; includes all 5 tests in `org_membership_snapshot_race_integration_tests.rs` and the updated reconciliation suite (`0001-integration-db-20260714T202704Z-4c19`)
- `cargo test -p relay-api --features integration` — 127 passed, 0 failed (`0001-integration-api-20260714T203122Z-d582`)
- `cargo test -p relay-worker --features integration` — 41 passed, 0 failed (`0001-integration-worker-20260714T203419Z-71fa`)
- `git diff --check` — passed, exit 0 (`0001-git-diff-check-20260714T203633Z-2c8e`)
- `git diff --cached --check` — passed, exit 0, clean after staging (`0001-git-cached-check-20260714T204101Z-f6d3`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **NOT PASSED (open gap).** Six runs in the verification table:
  - `20260714-194512-083-a71f`: FAILED — OS SIGKILL exit 137 during DB reset; disk exhaustion (data volume 98%); trace stops mid-reset, no steps executed, no report.md.
  - `20260714-201207-419-58c3`: FAILED — readiness timeout 180s on cold-cache relay-api compile; "No steps were executed".
  - `20260714-201355-662-e90a`: FAILED — readiness timeout 180s, same cold-compile cause; "No steps were executed".
  - `20260714-203841-127-3b6d`: FAILED — steps 0–2 passed (startup/DB-check/landing), then indefinite stall on GitHub 2FA/passkey dialog; killed, no report.md finalized.
  - `20260714-210904-548-77b2`: FAILED — after Chrome-flag fix, progressed into GitHub login form; `PROVIDER ERROR: provider stream error: Request timed out`.
  - `20260714-232217-905-e4c8`: FAILED — harness readiness check timeout; `rustfs-dev-init.sh` timed out waiting for storage service at 127.0.0.1:9000; API never started; "No steps were executed".

  None of the six failures reached `org.rs`, `onboarding.rs`, or `sync_org_members.rs`. Coordinator and user jointly decided to proceed to reporting with this as an open gap rather than retry indefinitely. Paddock must pass before staging.

## Risk Matrix

One new risk not in the plan's matrix (all plan risks remain addressed in the diff per D1–D6):

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Collateral `.sqlx` deletion of `pr_metrics_rollup` entry hides a live query | Active query loses offline type-check coverage; could allow a schema-breaking migration to pass `sqlx prepare` undetected | Agent may decide | Addressed — implementer confirmed no file in the current tree contains that cached SQL text; `pr_metrics_rollup.rs` builds the query at runtime via `format!` and `sqlx::query_as::<_, _>(&percentiles_sql)`; `cargo sqlx prepare` produced no new entry for it under any hash |

## Manual Review Guide

**Read closely**
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — verify identity→membership lock-order rule is present in the doc comment and that the key derivation matches `identity.rs`.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — the EXISTS guard condition (`removed_at >= $3`) is the core of the skip logic; verify the inequality direction correctly excludes only post-snapshot removals and that false = skipped is propagated correctly to the caller's skip counter.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — confirm `$3` binds `snapshot_started_at` sourced from DB clock (not app clock) and the predicate is `updated_at < $3` (not `<=`).
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — confirm the `pg_locks` poll uses the lock-holder's own held connection and does not open a third connection (pool budget is 2).

**Verification gate**
- Paddock Tier 3 suite must pass before staging. Record the passing run-id when filing report approval.

**sqlx cache spot-check**
- Grep `7c31f5a9` (from the deleted entry hash) across the codebase to confirm no source file references it. If found, the deletion must be reverted before the PR is opened.

## If Approved

- Proposed commit message:
  ```
  feat(rl-301/ch-001): advisory-lock + timestamp guards for snapshot membership races

  Implements CH-001: per-(org_id, user_id) pg_advisory_xact_lock with
  identity→membership order, clock_timestamp() removal stamps, snapshot_started_at
  guard on bulk soft-remove, guarded upsert returning bool (skips fresh removals),
  sync_snapshot_member repo-owned pool op repairing route-owned-tx boundary.

  Both sync loops (API onboarding, worker scheduled) are now thin callers.
  5 deterministic race tests + updated reconciliation suite.
  relay-db: 143 passed, relay-api: 127 passed, relay-worker: 41 passed.
  Paddock must pass before staging.

  Closes: #310 (CH-001)
  Issue: RL-301
  ```
- Next seam candidate: CH-002 (convergence test) or CH-003 (removed-count threading), per master plan priority order.
