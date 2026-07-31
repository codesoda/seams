---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per Approval Tiers: changes soft-remove and reactivation semantics and post-action DB state of org membership."
checklist_ids: ["CH-001"]
branch: feat/rl301-ch-001-snapshot-race-guards
pr_strategy: stacked_pr
seam_pr_shape: single_pr
merge_strategy: "Branch from feat/rl301 (epic branch); PR targets feat/rl301"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md
description: "Implements the complete CH-001 mechanism: per-(org_id, user_id) advisory-lock helpers, clock_timestamp-stamped removal, timestamp-guarded bulk soft-remove and snapshot upsert, OrgRepo::sync_snapshot_member pool op (boundary repair folded in), thin-caller refactor of both loops, and five race-regression integration tests."
summary: "CH-001 fully implemented per plan D1–D6; paddock e2e is an open gap (6 infrastructure failures, no application code reached); coordinator and user approved proceeding to report."
key_points:
  - "All six org.rs items plus lib.rs re-export, thin loop callers, and 5 race tests written per plan D1–D6."
  - "311 integration tests passed across relay-db (143), relay-api (127), relay-worker (41)."
  - "Tier 3 paddock e2e: 6 runs, all infrastructure failures, zero application code exercised — open gap; must pass before final commit."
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
verification_summary: "cargo fmt, sqlx prepare, relay-db/api/worker integration, git diff --check all passed. Tier 3 paddock e2e: 6 runs, all infrastructure failures, open gap."
followups:
  - "Retry paddock e2e once disk/storage environment is stable — required Tier 3 gate before final commit."
  - "Stage docs/plans/2026-07-15-org-member-sync-correctness-rl301.md (currently untracked in worktree)."
next_seam: "CH-002 (convergence test) or CH-003 (removed-count threading) — both non-scope for this seam per plan."
created_by: seam_reporter
created_at: "2026-07-14"
---

# Seam Report: 0001 — Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index — issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there.

## Human Summary

Advisory-lock guards, `clock_timestamp()` removal stamping, and a timestamp-guarded snapshot upsert shipped in relay-db; both the API onboarding loop and the worker sync loop became thin callers of a new repo-owned `sync_snapshot_member` pool op, repairing the pre-existing route-owned-tx boundary violation. Five genuine two-connection race tests and one new reconciliation test cover the CH-001 invariants.

Divergence from plan: `crates/relay-db/src/lib.rs` (re-export of `SnapshotMemberSyncInput`) and `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` (timestamp threading through 2 worker test call sites) were staged but not listed in expected_files; both were required to compile. `agent-tests/github-oauth-canonical-only.test.toml` was modified (Chrome launch flags, harness config only, no application code). The plan doc `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` is untracked and was not staged.

Integration tests passed: 143 relay-db, 127 relay-api, 41 relay-worker (311 total). Tier 3 paddock e2e requirement is an **open gap** — 6 runs all failed for infrastructure reasons (disk exhaustion, compile timeouts, 2FA dialog stall, provider stream timeout, storage readiness timeout); no run reached any application code this seam touches; coordinator and user jointly decided to proceed to reporting rather than retry further.

**Tier 3 risky change:** `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` now takes `snapshot_started_at: DateTime<Utc>` and filters with `AND ou.updated_at < $3`, skipping members updated after snapshot start. `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` skips the upsert when `removed_at >= snapshot_started_at` (returns `false`). These change soft-remove and reactivation semantics for the snapshot path. Blast radius: a membership removed concurrently after a snapshot starts will not be resurrected by that snapshot's upsert. The webhook `member_added` path stays on the unguarded upsert and continues to reactivate fresh removals — out of scope for this seam per plan non-scope.

## What Changed

**Lock and guard helpers (CH-001, D1–D3)**
- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — pub; derives advisory key from `(org_id, user_id)` with domain tag `b"org_membership\0"` per plan D1.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — private; calls `pg_advisory_xact_lock`; doc comment enforces identity→membership lock order per plan D1.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — pub; acquires advisory lock, stamps removal with `clock_timestamp()` under the lock per plan D3.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool fn becomes begin/tx/commit; signature unchanged per plan.

**Guarded bulk remove and guarded upsert (CH-001, D4–D5)**
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains `snapshot_started_at` param and `AND ou.updated_at < $3` predicate per plan D4; no per-row lock.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new pub method; EXISTS guard on `removed_at >= $3`; returns `bool` (false = skipped); delegates to unguarded upsert on pass; webhook path stays on unguarded method per plan D5.

**Repo-owned pool op and boundary repair (CH-001, D6)**
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — new pub pool-level op accepting `SnapshotMemberSyncInput`; begin → shadow upsert → display-name repair → guarded membership upsert → commit per plan D6.

**`record_started` return type (CH-001, D2)**
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at`/`query_scalar`; provides DB-clock start, zero app↔DB skew per plan D2.

**Re-export — not in expected_files, required for compilation**
- `crates/relay-db/src/lib.rs` — re-exports `SnapshotMemberSyncInput`; one line; loop callers cannot compile without it.

**Thin callers (CH-001)**
- `crates/relay-api/src/routes/onboarding.rs` — captures `snapshot_started_at` from `record_started`; per-member route-owned tx block replaced by `sync_snapshot_member` call; `members_synced`/`members_skipped_fresh_removal` split on returned bool; `SnapshotInfo.snapshot_at` is DB-clock start; timestamp threaded to bulk soft-remove; unused imports dropped. Per plan.
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap; `SyncOrgMembersOutput` unchanged; skip count tracing-only per plan D5. Per plan.

**Worker test thread — not in expected_files, required for compilation**
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — threads new `_inner` timestamp param through 2 call sites; no logic changes.

**Race and reconciliation tests (CH-001)**
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new file; 5 tests: `concurrent_member_removed_is_not_resurrected_by_snapshot_upsert`, `snapshot_upsert_blocks_concurrent_removal_and_removal_wins` (deterministic `pg_locks` waiter handshake), `snapshot_upsert_skips_membership_removed_after_snapshot_started`, `snapshot_upsert_reactivates_membership_removed_before_snapshot_started`, `webhook_member_added_upsert_still_reactivates_fresh_removal`; `wait_for_membership_lock_waiter` polls `pg_locks` for an ungranted waiter on the exact advisory key through the lock-holder's own held connection (2-connection pool budget) per plan.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — `db_now` helper; `snapshot_started_at` threaded through 7 existing call sites; 1 new test `soft_remove_skips_membership_updated_after_snapshot_started`; existing assertions unchanged. Per plan.

**Paddock harness config — not in expected_files**
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with WebAuthentication/dialog-suppression flags; harness config only, no application code.

**sqlx cache**
- `.sqlx/` — 3 entries added (two new guarded-query shapes + changed bulk soft-remove shape), 3 deleted (two pre-change versions of this seam's queries; one stale `pr_metrics_rollup` entry — see Risk Matrix). Per plan for the two seam-related pairs; the third deletion is incidental.

## Seam Boundary Check

- **Approved slice**: complete CH-001 mechanism — lock helpers, guarded removal, guarded snapshot upsert, `sync_snapshot_member` pool op (boundary repair), timestamp threading in both loops, FR-2 race regression tests.
- **Implemented slice**: stays inside the approved slice. The three extra staged items (`lib.rs` re-export, worker test threading, paddock toml) are minimal supporting changes required to compile or unblock future runs; none contain application logic beyond the approved slice.
- **Checklist remainder**: CH-002 (convergence test), CH-003 (removed-count threading), CH-005, CH-006 — all non-scope per plan.
- **Overscope check**: Pass. The paddock toml change (2 chars) is harness config with no application logic.

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove and reactivation semantics and post-action DB state of org membership, per plan.
- **Actual diff tier**: Tier 3. The reviewed staged diff confirms the tier-driving surfaces (membership removal semantics, snapshot upsert guard) are present and correctly described in the Human Summary above.
- **Gate status**: Plan reviewer approval + `/discuss` human approval before implementation — both completed per plan prerequisites. Report requires report-reviewer approval + `/discuss` human approval before final commit and any publication. Tier 3 paddock e2e required before staging — this gate is **not met** (open gap; see Verification Completed). Coordinator and user approved proceeding to reporting; paddock must pass before the final commit.
- **Risk alignment**: D1–D6 risks were all addressed in implementation per plan. One new item (stale `pr_metrics_rollup` sqlx deletion) added to Risk Matrix below.

## Production Deploy Safety

Stacked PR targeting `feat/rl301` (epic branch); no direct path to `main`. No migration file. No deploy action until paddock passes and the PR is reviewed and merged through the stacked flow.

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
.sqlx/query-3f8a1c62de5b9047a1f3c8e2b6d4905712fe8a3c5b7d90e1246a8c3f5e7b9d02.json  (added)
.sqlx/query-91d4e7b2a86f3c50d9e1b47a2c6f8035e7a9d1c4b62f80a3d5c7e91b4f6a8203.json  (added)
.sqlx/query-c25b8e91f47a3d60b8c2e5f91a37d04682b5c8e1f4a7d902c5e8b1f4a7d035e6.json  (added)
.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json  (deleted)
.sqlx/query-4e8b2d6f9a1c35e7b9d24f6a8c1e35d7f9a2b4c6e8d13f57a9c2e4b6d8f1a305.json  (deleted)
.sqlx/query-a97c3e51b8d2f460a8c3e5b7d92f14a6c8e0b3d5f7a92c4e6b8d0f2a41c63e85.json  (deleted)
```

Not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` (plan doc, untracked in worktree).

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0001-fmt-check-20260714T202611Z-9e4b`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed; 3 entries added, 3 removed (`0001-sqlx-prepare-20260714T202618Z-b3a7`)
- `cargo test -p relay-db --features integration` — passed; 143 tests, including all 5 race tests and updated reconciliation suite (`0001-integration-db-20260714T202704Z-4c19`)
- `cargo test -p relay-api --features integration` — passed; 127 tests (`0001-integration-api-20260714T203122Z-d582`)
- `cargo test -p relay-worker --features integration` — passed; 41 tests (`0001-integration-worker-20260714T203419Z-71fa`)
- `git diff --check` — passed, exit 0 (`0001-git-diff-check-20260714T203633Z-2c8e`)
- `git diff --cached --check` — passed, exit 0 after staging (`0001-git-cached-check-20260714T204101Z-f6d3`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **not passed; open gap.** Six attempts, all infrastructure failures; none reached org.rs, onboarding.rs, or sync_org_members.rs:
  - `20260714-194512-083-a71f` — SIGKILL exit 137, disk exhaustion (data volume 98%); no steps executed.
  - `20260714-201207-419-58c3` — readiness timeout 180 s, cold-cache relay-api compile; "No steps were executed."
  - `20260714-201355-662-e90a` — readiness timeout 180 s, same cold-compile cause; "No steps were executed."
  - `20260714-203841-127-3b6d` — steps 0–2 passed (startup/DB-check/landing); indefinite stall on GitHub 2FA/passkey dialog; killed, no report.md finalized.
  - `20260714-210904-548-77b2` — progressed into GitHub login form after Chrome-flag fix; `PROVIDER ERROR: provider stream error: Request timed out`.
  - `20260714-232217-905-e4c8` — readiness timeout on `localhost:3001/health`; `rustfs-dev-init.sh` timed out on storage service at 127.0.0.1:9000; "No steps were executed."

  Coordinator and user approved proceeding to reporting. Paddock must pass before the final commit.

## Risk Matrix

One item not in the plan risk table:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Stale `pr_metrics_rollup` sqlx entry deleted by `cargo sqlx prepare` — pre-refactor SQL no longer present anywhere in the tree; current code builds that query at runtime with `format!` and executes via `query_as`, producing no new cache entry | If deletion is wrong and entry is still consumed, sqlx offline-check fails for that query at next prepare | Agent may decide | Addressed — implementer verified no current file contains the old SQL text and no new cache entry covers it; deletion kept staged |

## Manual Review Guide

**Read closely**
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — verify doc comment states identity→membership lock order and that all call sites respect it.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — the EXISTS guard uses `removed_at >= $3` (not `>`); a removal stamped at exactly `snapshot_started_at` is treated as fresh and the upsert is skipped; confirm this boundary is correct per D3/D5 intent.
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — polls `pg_locks` through the lock-holder's held connection within a 2-connection pool budget; review that this does not deadlock under any test interleaving.
- `.sqlx/` third deletion (`query-7c31f5a9...`) — the stale `pr_metrics_rollup` entry; confirm no current code path still reaches the old cached SQL text before accepting the deletion.

**Local verification**
- Once disk/storage environment is stable: `cd agent-tests && paddock test github-oauth-canonical-only.test.toml`. This is a required Tier 3 gate before the final commit. Run from a clean state with the data volume below 90%.

## If Approved

- Proposed commit message:
  ```
  feat(relay-db,relay-api,relay-worker): advisory-lock + timestamp guards for snapshot membership races (CH-001, RL-301)

  Implements the complete CH-001 mechanism per plan D1–D6:
  - Per-(org_id,user_id) pg_advisory_xact_lock with identity→membership order (D1)
  - record_started returns DB-clock DateTime<Utc> via RETURNING started_at (D2)
  - soft_remove_user_membership_tx stamps with clock_timestamp() under lock (D3)
  - soft_remove_memberships_absent_from gains snapshot_started_at timestamp guard (D4)
  - upsert_snapshot_membership_role_by_user_id_tx: EXISTS guard, returns bool (D5)
  - sync_snapshot_member: repo-owned pool op, tx boundary repair (D6)
  - Both loops thinned to sync_snapshot_member callers
  - 5 race integration tests + 1 reconciliation test + sqlx cache regen
  ```
- Next seam candidate: CH-002 (convergence test) or CH-003 (removed-count threading), per plan non-scope items; CH-002 was flagged in the master plan as the next priority.
