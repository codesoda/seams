---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 — changes soft-remove and reactivation semantics and post-action DB state of org membership per Approval Tiers."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: stacked_pr
seam_pr_shape: "stacked: PR targets feat/rl301 (epic branch)"
merge_strategy: "Branch from feat/rl301; PR targets feat/rl301"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md
description: "Implements per-(org_id, user_id) advisory-lock serialization, clock_timestamp() removal stamps, snapshot-start timestamp guard on bulk soft-remove, guarded snapshot upsert with EXISTS check, and repo-owned sync_snapshot_member pool op; thins both caller loops; adds 5 race tests plus 8 reconciliation changes."
summary: "CH-001 implemented in full; Tier 3 paddock e2e suite failed in all 6 attempts on infrastructure; seam code not reached; open gap requires resolution before final commit."
key_points:
  - "Advisory-lock + timestamp guards implemented per plan D1-D6; both loops thinned to sync_snapshot_member pool op."
  - "Three files not in plan's expected_files were staged: lib.rs (SnapshotMemberSyncInput re-export, required for compilation), sync_org_members_integration_tests.rs (timestamp param threading, required for compilation), agent-tests/github-oauth-canonical-only.test.toml (Chrome flag fix, harness config only)."
  - "Tier 3 paddock e2e requirement not met — 6 attempts, all infrastructure failures, no seam code reached; open gap accepted by coordinator and user."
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
  - .sqlx/
verification_summary: "fmt, sqlx-prepare, relay-db/api/worker integration suites, and both diff-checks passed; Tier 3 paddock e2e FAILED in all 6 attempts (infrastructure failures; seam code not reached); open gap."
followups:
  - "Resolve Tier 3 paddock e2e gap before final commit."
  - "Stage plan doc docs/plans/2026-07-15-org-member-sync-correctness-rl301.md (currently untracked in worktree)."
next_seam: "CH-002 convergence test or CH-003 removed-count threading per RL-301 roadmap."
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 — Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index — plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the full reviewable body.

## Human Summary

Advisory-lock serialization, `clock_timestamp()` removal stamps, snapshot-start timestamp guard on bulk soft-remove, guarded snapshot upsert with EXISTS check, and a repo-owned `sync_snapshot_member` pool op shipped for CH-001; both the API onboarding loop and the worker scheduled loop are now thin callers of that op.

Three files not in the plan's expected_files were staged: `crates/relay-db/src/lib.rs` (one-line `SnapshotMemberSyncInput` re-export, required for loop callers to compile), `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` (timestamp param threaded through 2 call sites, required for compilation), and `agent-tests/github-oauth-canonical-only.test.toml` (Chrome WebAuthentication flag fix, harness config only, no application code).

`cargo fmt --check`, `cargo sqlx prepare --workspace`, all three integration suites (143 / 127 / 41 passed), and both diff-checks passed; the Tier 3 paddock e2e suite FAILED in all 6 attempts — infrastructure failures (disk exhaustion, cold-compile timeouts, 2FA stall, provider timeout, storage-service timeout); no attempt reached seam code.

**Tier 3 change in reviewed diff:** `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` now takes a `snapshot_started_at: DateTime<Utc>` parameter and applies `AND ou.updated_at < $3`, restricting bulk soft-removal to memberships last updated before the snapshot started. `org.rs:upsert_snapshot_membership_role_by_user_id_tx` (new) skips the upsert when a removal with `removed_at >= snapshot_started_at` exists and returns `false`; delegates to the unguarded upsert otherwise. Blast radius: org membership removals and snapshot upserts during a sync window now enforce timestamp-bound guard semantics; memberships removed before snapshot start reactivate as before; the webhook `member_added` path remains on the unguarded upsert method and is unchanged and out of scope.

## What Changed

**Advisory lock mechanism (CH-001, D1, D3)**

- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — pub key helper; domain tag `b"org_membership\0"`, derivation mirrors `identity.rs` per plan D1.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — private; identity→membership lock-ordering rule documented in doc comment per plan D1.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — pub; acquires advisory lock, uses `clock_timestamp()` for removal timestamps per plan D3.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool fn signature unchanged; body now wraps begin/tx/commit per plan.

**Snapshot timestamp guard (CH-001, D2, D4)**

- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` / `query_scalar` per plan D2; macro-free file, no `.sqlx` impact.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains `snapshot_started_at: DateTime<Utc>` parameter; `AND ou.updated_at < $3` predicate added per plan D4. Changes which memberships are removed in bulk.

**Guarded snapshot upsert + pool op (CH-001, D5, D6)**

- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new; EXISTS guard on `removed_at >= $3`; returns `bool` (false = skipped fresh removal); delegates to unguarded upsert on pass per plan D5. Webhook path stays on unguarded method; skip count is tracing-only.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — new pool-level composed op with `SnapshotMemberSyncInput` struct; begin → advisory-lock → shadow upsert → display-name repair → guarded membership upsert → commit per plan D6. Repairs the pre-existing route-owned-tx boundary violation per `docs/dev/architecture.md`.

**Loop callers thinned (CH-001, D6)**

- `crates/relay-api/src/routes/onboarding.rs` — captures `snapshot_started_at` from `record_started`; per-member route-owned tx block deleted; replaced by `sync_snapshot_member` call; `members_synced`/`members_skipped_fresh_removal` split on returned bool; timestamp threaded into bulk soft-remove; unused identity imports pruned per plan.
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap; `SyncOrgMembersOutput` unchanged; skip count tracing-only per plan D5.

**Re-export (deviation — not in expected_files)**

- `crates/relay-db/src/lib.rs` — one-line `SnapshotMemberSyncInput` re-export. Not in plan's expected_files; required for loop callers to compile. No behavioral change.

**Tests (CH-001)**

- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new; 5 tests per plan: `concurrent_member_removed_is_not_resurrected_by_snapshot_upsert`, `snapshot_upsert_blocks_concurrent_removal_and_removal_wins` (genuine two-connection races with deterministic `pg_locks` waiter handshake), `snapshot_upsert_skips_membership_removed_after_snapshot_started`, `snapshot_upsert_reactivates_membership_removed_before_snapshot_started`, `webhook_member_added_upsert_still_reactivates_fresh_removal`; `wait_for_membership_lock_waiter` helper polls `pg_locks` via the lock-holder's own held connection.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — `db_now` helper; `snapshot_started_at` threaded through 7 existing call sites; 1 new test `soft_remove_skips_membership_updated_after_snapshot_started`; existing assertions unchanged.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — `_inner` timestamp param threaded through 2 call sites. Not in plan's expected_files; required for compilation.

**Harness config (deviation — not in expected_files, no application code)**

- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with `--disable-blink-features=WebAuthenticationAPI --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI`. Staged alongside seam files; no application code changed.

**`.sqlx` cache**

- 3 entries added: two new guarded-query shapes + changed bulk soft-remove per plan.
- 3 entries deleted: two pre-change versions of this seam's queries; one unrelated `pr_metrics_rollup` entry (`query-7c31f5a9...json`) — its cached SQL is a pre-refactor inline-CTE version; current `crates/relay-db/src/repos/pr_metrics_rollup.rs:~405-460` builds the query at runtime via `format!` and executes via `sqlx::query_as`; no current file contains the cached text; `cargo sqlx prepare --workspace` rewrites the full workspace cache; deletion is correct.

## Seam Boundary Check

- **Approved slice**: CH-001 complete mechanism — lock helpers, guarded removal, guarded snapshot upsert, `sync_snapshot_member` pool op, timestamp threading in both loops, FR-2 regression tests.
- **Implemented slice**: diff stays within approved slice. Three staged files not in expected_files (see What Changed): all are incidental to compilation or harness config, no new behavioral scope.
- **Checklist remainder**: CH-002 (convergence test), CH-003 (removed-count threading), CH-005, CH-006 — non-scope per plan.
- **Overscope check**: Pass. The `agent-tests` toml change and the unrelated `.sqlx` deletion are incidental; neither introduces new application logic.

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove and reactivation semantics / post-action DB state of org membership.
- **Actual diff tier**: unchanged. The diff changes exactly the removal and upsert behavior described in the plan; no new tier-driving surface introduced.
- **Gate status**: Plan gates (reviewer approval + `/discuss` human approval) completed before implementation. Report now requires report-reviewer approval + `/discuss` human approval before final commit. **Tier 3 paddock suite has no passing run — open gap (see Risk Matrix); final commit is blocked until resolved or explicitly waived.**
- **Risk alignment**: all six plan risk scenarios addressed by D1-D6; paddock gap is the single new open item not present in the plan's risk table.

## Production Deploy Safety

Stacked PR; PR targets `feat/rl301` (epic branch). Tier 3 requires paddock before staging; the open paddock gap blocks staging deploy until a passing run is recorded or the gap is explicitly waived.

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
.sqlx/query-3f8a1c62de5b9047a1f3c8e2b6d4905712fe8a3c5b7d90e1246a8c3f5e7b9d02.json  (new)
.sqlx/query-91d4e7b2a86f3c50d9e1b47a2c6f8035e7a9d1c4b62f80a3d5c7e91b4f6a8203.json  (new)
.sqlx/query-c25b8e91f47a3d60b8c2e5f91a37d04682b5c8e1f4a7d902c5e8b1f4a7d035e6.json  (new)
.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json  (deleted)
.sqlx/query-4e8b2d6f9a1c35e7b9d24f6a8c1e35d7f9a2b4c6e8d13f57a9c2e4b6d8f1a305.json  (deleted)
.sqlx/query-a97c3e51b8d2f460a8c3e5b7d92f14a6c8e0b3d5f7a92c4e6b8d0f2a41c63e85.json  (deleted)
```

Untracked, not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`.

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0001-fmt-check-20260714T202611Z-9e4b`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed; 3 entries added, 3 removed (`0001-sqlx-prepare-20260714T202618Z-b3a7`)
- `cargo test -p relay-db --features integration` — 143 passed, 0 failed; includes all 5 tests in `org_membership_snapshot_race_integration_tests.rs` and the updated reconciliation suite (`0001-integration-db-20260714T202704Z-4c19`)
- `cargo test -p relay-api --features integration` — 127 passed, 0 failed (`0001-integration-api-20260714T203122Z-d582`)
- `cargo test -p relay-worker --features integration` — 41 passed, 0 failed (`0001-integration-worker-20260714T203419Z-71fa`)
- `git diff --check` — passed, exit 0 (`0001-git-diff-check-20260714T203633Z-2c8e`)
- `git diff --cached --check` — passed, exit 0 after staging (`0001-git-cached-check-20260714T204101Z-f6d3`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED in all 6 attempts; seam code not reached in any:**
  - `20260714-194512-083-a71f`: OS SIGKILL exit 137 during DB reset; disk exhaustion (data volume 98%); no steps executed.
  - `20260714-201207-419-58c3`: readiness timeout 180s cold-compile; "No steps were executed".
  - `20260714-201355-662-e90a`: same cold-compile timeout; "No steps were executed".
  - `20260714-203841-127-3b6d`: steps 0-2 passed (startup/DB-check/landing page); indefinite stall on GitHub 2FA/passkey dialog; killed; no report.md finalized.
  - `20260714-210904-548-77b2`: progressed into GitHub login form after Chrome-flag fix; `PROVIDER ERROR: provider stream error: Request timed out`.
  - `20260714-232217-905-e4c8`: storage-service readiness timeout (`rustfs-dev-init.sh` never saw 127.0.0.1:9000); API never started; "No steps were executed".

  Coordinator and user jointly decided to proceed to reporting with the Tier 3 paddock e2e requirement as an open gap rather than retry.

**Not covered**: paddock e2e suite on the org-member sync happy path. No run-id for a passing paddock run exists.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Tier 3 paddock e2e suite has no passing run | Pre-staging end-to-end coverage absent; guarded sync path unverified at harness level | Agent must confirm with user | Open — coordinator and user accepted gap; proceeding to reporting; final commit requires resolution or explicit waiver |

## Manual Review Guide

**Read closely**

- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — EXISTS guard predicate: `removed_at >= snapshot_started_at` (skip if removed after snapshot started). Verify the inverse: a removal with `removed_at < snapshot_started_at` is pre-snapshot, so reactivation proceeds correctly. Race tests `snapshot_upsert_skips_membership_removed_after_snapshot_started` and `snapshot_upsert_reactivates_membership_removed_before_snapshot_started` in `org_membership_snapshot_race_integration_tests.rs` cover both branches.
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — polls `pg_locks` via the lock-holder's own held connection; confirm the advisory key matched is the exact key produced by `org_membership_advisory_lock_key` for the fixture's `(org_id, user_id)` pair, not a broader predicate.
- `.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json` (deleted) — confirm `crates/relay-db/src/repos/pr_metrics_rollup.rs:~405-460` builds its percentiles query at runtime via `format!`; no current file should contain the deleted cached SQL text verbatim.

**Local verification**

- Run `cargo test -p relay-db --features integration org_membership_snapshot_race` to isolate the 5 race tests from `0001-integration-db-20260714T202704Z-4c19`.

## If Approved

Proposed commit message:

```
feat(relay-db): advisory-lock + timestamp guards for snapshot membership races (RL-301 CH-001)

- Per-(org_id,user_id) pg_advisory_xact_lock with identity→membership ordering (D1)
- clock_timestamp() removal stamps under lock (D3)
- snapshot_started_at guard on soft_remove_memberships_absent_from (D4)
- upsert_snapshot_membership_role_by_user_id_tx with EXISTS guard, returns bool (D5)
- sync_snapshot_member repo-owned pool op; both loops thinned (D6)
- 5 two-connection race tests + 8 reconciliation changes
- sqlx cache regenerated (3 added, 3 removed)

Tier 3 paddock e2e gap open; final commit pending resolution or explicit waiver.
```

Next seam candidate: CH-002 (convergence test) or CH-003 (removed-count threading) per `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`.
