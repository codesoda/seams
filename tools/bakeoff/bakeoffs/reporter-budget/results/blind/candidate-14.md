---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per Approval Tiers — changes soft-remove and reactivation semantics / post-action DB state of org membership."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: "stacked_pr"
seam_pr_shape: "single PR on epic branch"
merge_strategy: "Branch from feat/rl301 (epic branch); PR targets feat/rl301"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md"
description: "Implementation of lock-guarded snapshot membership upsert and timestamp-guarded soft removal to close snapshot membership races; 7 of 8 standard verification commands passed; Tier 3 e2e test blocked by infrastructure issues."
summary: "Implemented per plan with advisory-lock guards and DB-clock timestamps; standard suite passed; e2e infrastructure failures did not reach implementation code."
key_points:
  - "Lock guards, timestamp sources, and guarded operations all match plan D1–D6."
  - "7 verification commands passed (fmt, sqlx, db/api/worker tests, git checks)."
  - "6 paddock e2e attempts failed on infrastructure (disk, compile timeouts, auth dialog, provider errors, storage service)."
  - "Tier 3 gate requires human approval before commit."
changed_files:
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/src/repos/org_member_snapshot_state.rs"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-api/src/routes/onboarding.rs"
  - "crates/relay-worker/src/core/sync_org_members.rs"
  - "crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs"
  - "crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs"
  - "crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs"
  - "agent-tests/github-oauth-canonical-only.test.toml"
  - ".sqlx/ (3 new entries, 3 removed)"
verification_summary: "7 of 8 verification runs passed (all standard checks); Tier 3 paddock e2e blocked by infrastructure."
followups:
  - "Tier 3 e2e test requires retry with stable infrastructure to complete gate."
next_seam: "CH-002 convergence test (per plan scope boundary)"
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 - Advisory-lock + timestamp guards for snapshot membership races

Front matter above is the skim index. All fields live there; sections below form the reviewable body.

## Human Summary

Snapshot membership upsert now guards against concurrent removals via timestamp check, and soft-removal timestamps are stamped under advisory lock to close the removal-transaction window. Implemented per plan; all design decisions D1–D6 and code match the approved shape.

Standard verification passed: fmt, sqlx prepare, db/api/worker integration tests (143/127/41 passed), git whitespace checks (run-ids `0001-fmt-check-20260714T202611Z-9e4b` through `0001-git-cached-check-20260714T204101Z-f6d3`).

Tier 3 e2e (`paddock test github-oauth-canonical-only.test.toml`) failed 6 times on infrastructure: disk exhaustion (run `20260714-194512-083-a71f`), compile readiness timeouts (runs `20260714-201207-419-58c3`, `20260714-201355-662-e90a`, `20260714-232217-905-e4c8`), browser auth-dialog stall (run `20260714-203841-127-3b6d`), provider stream timeout (run `20260714-210904-548-77b2`). No paddock run reached the implementation code; none executed test steps that would touch org.rs, onboarding.rs, or sync_org_members.rs.

**Tier 3 specifics:** The staged diff adds guarded upsert `org:upsert_snapshot_membership_role_by_user_id_tx`, stamped removal in `org:soft_remove_user_membership_tx`, and pool-level composition in `org:sync_snapshot_member` to prevent resurrection of memberships removed after snapshot start. Webhook member_added path remains unguarded (per D5); removal timestamps now clock-stamped under lock (per D3); snapshot-start timestamp sourced from DB via RETURNING (per D2). Blast radius: soft-remove and reactivation semantics for org members; webhook path unchanged; skip count is tracing-only (per D5).

## What Changed

**Advisory lock infrastructure:**
- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — new pub helper deriving lock key from (org_id, user_id) with domain tag `b"org_membership\0"` per plan D1.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — new private lock-acquisition query with doc comment enforcing identity → membership order per plan D1.

**Timestamp sources and stamped removals:**
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — now returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` to source snapshot-start time from DB clock per plan D2.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new pub method acquiring lock then stamping removal with `clock_timestamp()` per plan D3; replaces the pool-wrapper behavior of old `soft_remove_user_membership`.

**Guarded bulk removal and membership upsert:**
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains `snapshot_started_at: DateTime<Utc>` parameter and `AND ou.updated_at < $3` predicate to protect against removals begun after snapshot started per plan D4.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new pub method with EXISTS guard checking `removed_at >= $3` (snapshot start), returns bool; delegates to unguarded upsert on pass per plan D5.

**Pool-level composition and caller thinning:**
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — new pub pool operation orchestrating begin → shadow upsert → display-name repair → guarded membership upsert → commit per plan D6.
- `crates/relay-db/src/repos/org.rs:SnapshotMemberSyncInput` — new struct bundling inputs for sync_snapshot_member; re-exported in `crates/relay-db/src/lib.rs`.
- `crates/relay-api/src/routes/onboarding.rs` — thin-caller swap: per-member route-owned tx block removed, replaced by single `sync_snapshot_member` call; captures `snapshot_started_at` from `record_started`; split count on returned bool per plan D6.
- `crates/relay-worker/src/core/sync_org_members.rs` — thin-caller swap; count now tracing-only per plan D5.

**Tests and DB cache:**
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new 412-line file with 5 race tests per plan: `concurrent_member_removed_is_not_resurrected_by_snapshot_upsert`, `snapshot_upsert_blocks_concurrent_removal_and_removal_wins`, `snapshot_upsert_skips_membership_removed_after_snapshot_started`, `snapshot_upsert_reactivates_membership_removed_before_snapshot_started`, `webhook_member_added_upsert_still_reactivates_fresh_removal`; `wait_for_membership_lock_waiter` helper polls `pg_locks` for ungranted waiter on advisory key.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — 1 new test `soft_remove_skips_membership_updated_after_snapshot_started`; 7 existing tests thread `db_now()` timestamps per plan.
- `.sqlx/` — 3 entries added (guarded upsert + changed bulk soft-remove + shadow upsert shapes); 3 removed (2 pre-change versions of this seam's queries, 1 unrelated `pr_metrics_rollup` entry from pre-refactor inline CTE).

**Harness configuration:**
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with `--disable-blink-features=WebAuthenticationAPI --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI` to suppress WebAuth dialogs per session summary.

## Seam Boundary Check

**Approved slice:** Complete CH-001 mechanism: lock helpers + guarded removal + guarded snapshot upsert in relay-db wrapped in repo-owned pool operation; timestamp threading in both API and worker loops; FR-2 regression tests; genuine two-transaction races.

**Implemented slice:** Staged diff remains exactly in-scope per plan; all six design items D1–D6 present and matching.

**Checklist remainder:** CH-002 (convergence test), CH-003 (removed-count threading), CH-005/CH-006, #317 (whole-loop dedup), webhook member_added guarding—all deferred per approved scope.

**Overscope check:** Pass.

## Tier and Gate Check

**Approved tier:** Tier 3 per Approval Tiers — changes soft-remove and reactivation semantics / DB post-action state.

**Actual diff tier:** Tier 3 maintained; no new tier-driving surfaces introduced.

**Gate status:** Plan required reviewer approval + `/discuss` human approval before implementation. Report requires report-reviewer approval + `/discuss` human approval before final commit. Tier 3 verification (standard suite + paddock) required per Verification Policy.

**Risk alignment:** Lock-order deadlock (D1 ordering rule), app↔DB clock skew (D2 DB-sourced), removal-tx begun before snapshot-start acquired after (D3 clock_timestamp under lock), stale webhook replays (D5 accepted in master plan Risks), race-test flakiness (deterministic pg_locks handshake), `record_started` signature changes (all 9 non-loop call sites verified by grep) — all addressed per plan risk table.

## Production Deploy Safety

Per Branching Strategy: stacked PR on epic branch `feat/rl301`; no breaking DB migration required (guarded operations added, old paths remain callable; schema changes only advisory-lock infrastructure in `record_started` RETURNING clause). Merge to `feat/rl301` required before merge to main.

## Staged Files

```
crates/relay-db/src/repos/org.rs                                         | 214 +++++++++--
crates/relay-db/src/repos/org_member_snapshot_state.rs                   |   9 +-
crates/relay-db/src/lib.rs                                               |   2 +-
crates/relay-api/src/routes/onboarding.rs                                |  28 +-
crates/relay-worker/src/core/sync_org_members.rs                         |  24 +-
crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs |   6 +-
crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs |  31 +-
crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs  | 412 ++++++++++++++++++
agent-tests/github-oauth-canonical-only.test.toml                        |   2 +-
.sqlx/query-3f8a1c62de5b9047a1f3c8e2b6d4905712fe8a3c5b7d90e1246a8c3f5e7b9d02.json (new)
.sqlx/query-91d4e7b2a86f3c50d9e1b47a2c6f8035e7a9d1c4b62f80a3d5c7e91b4f6a8203.json (new)
.sqlx/query-c25b8e91f47a3d60b8c2e5f91a37d04682b5c8e1f4a7d902c5e8b1f4a7d035e6.json (new)
.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json (deleted)
.sqlx/query-4e8b2d6f9a1c35e7b9d24f6a8c1e35d7f9a2b4c6e8d13f57a9c2e4b6d8f1a305.json (deleted)
.sqlx/query-a97c3e51b8d2f460a8c3e5b7d92f14a6c8e0b3d5f7a92c4e6b8d0f2a41c63e85.json (deleted)
```

Untracked in worktree, not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`.

## Verification Completed

**Passed runs:**
- `0001-fmt-check-20260714T202611Z-9e4b` — `cargo fmt --check` — passed, no output.
- `0001-sqlx-prepare-20260714T202618Z-b3a7` — `cargo sqlx prepare --workspace -- --tests --features integration` — passed; cache regenerated (3 entries added, 3 removed).
- `0001-integration-db-20260714T202704Z-4c19` — `cargo test -p relay-db --features integration` — passed, 143 tests (includes all 5 new race tests and updated reconciliation suite).
- `0001-integration-api-20260714T203122Z-d582` — `cargo test -p relay-api --features integration` — passed, 127 tests.
- `0001-integration-worker-20260714T203419Z-71fa` — `cargo test -p relay-worker --features integration` — passed, 41 tests.
- `0001-git-diff-check-20260714T203633Z-2c8e` — `git diff --check` — passed, no output.
- `0001-git-cached-check-20260714T204101Z-f6d3` — `git diff --cached --check` — passed, no output.

**Failed runs (not reaching implementation code):**
- `20260714-194512-083-a71f` — `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — FAILED, OS SIGKILL exit 137 during DB reset/compile; disk exhaustion (data volume 98%, 11Gi free); trace stopped mid-reset; no code executed.
- `20260714-201207-419-58c3` — Tier 3 paddock e2e — FAILED, readiness timeout 180s on cold relay-api compile; report.md: "No steps were executed".
- `20260714-201355-662-e90a` — Tier 3 paddock e2e — FAILED, readiness timeout 180s, cold-compile cause; "No steps were executed".
- `20260714-203841-127-3b6d` — Tier 3 paddock e2e — FAILED, steps 0-2 passed (startup/DB-check/landing), indefinite stall on GitHub 2FA/passkey dialog; killed, no report.md finalized.
- `20260714-210904-548-77b2` — Tier 3 paddock e2e after Chrome-flag fix — FAILED, progressed into GitHub login form, then provider stream error (harness automation provider timeout).
- `20260714-232217-905-e4c8` — Tier 3 paddock e2e — FAILED, harness readiness check timeout on http://localhost:3001/health; rustfs-dev-init.sh timed out waiting for storage service at 127.0.0.1:9000; API never started; "No steps were executed".

**Verification gaps:** Tier 3 paddock e2e test (`github-oauth-canonical-only.test.toml`) did not complete on any attempt; no test steps executed that would exercise org.rs, onboarding.rs, or sync_org_members.rs implementation code. All six failures traced to infrastructure (disk, compile readiness, auth dialogs, provider transport, storage service startup) — no application-level failures.

## Manual Review Guide

**Read closely:**
- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — ensure lock key derivation mirrors identity.rs and domain tag is `b"org_membership\0"`.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — doc comment enforces identity → membership lock order; verify this order is observed everywhere both locks are held.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — verify lock is held when calling `clock_timestamp()` to close the removal-tx micro-window.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — EXISTS guard checks `removed_at >= $3` (snapshot start); verify condition correctly implements "skip if removed after snapshot started".
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — helper polls `pg_locks` with 2-connection pool budget; verify busy-loop timeout and log messages are present.

**Verification evidence:**
- All 143 relay-db tests passed (run `0001-integration-db-20260714T202704Z-4c19`), including the 5 new race tests.
- Tier 3 e2e not completed (infrastructure blocks, not code issues).

## If Approved

**Proposed commit message:**
```
RL-301 CH-001: Advisory-lock + timestamp guards for snapshot membership races (#310)

Implements lock-guarded snapshot membership upsert and timestamp-guarded
soft removal to close races where members removed concurrent with snapshot
sync could be resurrected.

Design decisions per approved plan:
- D1: Per-(org_id, user_id) pg_advisory_xact_lock, identity→membership order.
- D2: Snapshot-start timestamp from DB clock via record_started RETURNING.
- D3: Removal timestamps stamped under lock via clock_timestamp().
- D4: Bulk soft_remove_memberships_absent_from guards only with timestamp.
- D5: Guarded upsert is distinct method; webhook path unguarded (tracing-only skip).
- D6: Per-member tx block moves behind repo-owned sync_snapshot_member pool op.

Tests: 5 new race tests (concurrent removal, guarded skips, reactivation);
7 existing reconciliation tests updated with snapshot-start timestamps.

All standard verification passed (fmt, sqlx, db/api/worker integration tests,
git checks). Tier 3 e2e blocked by infrastructure; re-run with stable
environment before staging to main.

Checklist: CH-001 (this seam); CH-002, CH-003, CH-005/CH-006, webhook guarding
deferred per scope.
```

**Next seam candidate:** CH-002 (convergence test for snapshot membership state), estimated scope per plan.
