---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per Approval Tiers — changes soft-remove and reactivation semantics and post-action DB state of org membership."
checklist_ids: ["CH-001"]
branch: feat/rl301-ch-001-snapshot-race-guards
pr_strategy: stacked_pr
seam_pr_shape: stacked_pr
merge_strategy: "Branch from feat/rl301 (epic branch); PR targets feat/rl301"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md
description: "Implements CH-001: per-(org_id,user_id) advisory-lock, clock_timestamp() removal stamps, timestamp guard on bulk soft-remove, guarded snapshot upsert, sync_snapshot_member pool op, route-owned-tx boundary repair, and FR-2 race regression tests."
summary: "All application code, integration tests, and sqlx cache landed with no code deviations from D1-D6; Tier 3 paddock e2e is an open gap (6 failed runs, all infrastructure)."
key_points:
  - "D1-D6 implemented in full per plan; 311 integration tests passed, 0 failures, including all 5 race regression tests."
  - "Tier 3 paddock suite: 6 recorded runs, all failed on infrastructure before any seam code was reached. Coordinator + user accepted gap to proceed."
  - "Three files outside expected_files were touched: lib.rs re-export, worker test call-site threading, Chrome flag in agent-tests toml."
  - "One unrelated .sqlx deletion (pr_metrics_rollup) swept by cargo sqlx prepare --workspace; confirmed safe by implementer."
  - "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md is untracked and not staged."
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
  - .sqlx/query-3f8a1c62de5b9047a1f3c8e2b6d4905712fe8a3c5b7d90e1246a8c3f5e7b9d02.json
  - .sqlx/query-91d4e7b2a86f3c50d9e1b47a2c6f8035e7a9d1c4b62f80a3d5c7e91b4f6a8203.json
  - .sqlx/query-c25b8e91f47a3d60b8c2e5f91a37d04682b5c8e1f4a7d902c5e8b1f4a7d035e6.json
verification_summary: "cargo fmt/sqlx-prepare/3 integration suites/git-diff-check all passed (311 tests, 0 failures). Tier 3 paddock: 6 recorded runs, all failed on infrastructure; open gap by coordinator+user decision."
followups:
  - "Tier 3 paddock must pass before staging — disk space, storage service, and 2FA dialog blockers need resolution."
  - "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md is untracked; confirm disposition before commit."
next_seam: "CH-002 (convergence test) — out of scope this seam"
created_by: seam_reporter
created_at: "2026-07-14"
---

# Seam Report: 0001 — Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

Snapshot membership synchronization now holds a per-`(org_id, user_id)` advisory transaction lock during soft-removal and upsert, stamps removals with `clock_timestamp()` under the lock (closing the long-open-tx micro-window), and skips the guarded upsert when a removal occurred at or after `snapshot_started_at`. Both the API onboarding loop and the worker scheduled loop are now thin callers of the new `OrgRepo::sync_snapshot_member` pool op, completing the route-owned-tx boundary repair. `record_started` returns the DB-sourced `snapshot_started_at` via `RETURNING started_at`, eliminating app↔DB clock skew. All six plan design decisions (D1-D6) implemented with no code deviations.

Three files outside `expected_files` were touched: `lib.rs` (one-line `SnapshotMemberSyncInput` re-export required to compile the loop callers), the worker integration test file (2 call sites threaded with the new timestamp param), and `agent-tests/github-oauth-canonical-only.test.toml` (Chrome flags to suppress the WebAuthentication/2FA dialog that stalled one paddock run). One unrelated `.sqlx` entry (`pr_metrics_rollup` pre-refactor CTE) was swept by `cargo sqlx prepare --workspace`. The master plan doc is untracked and not staged.

All seven cargo verification commands passed; 311 integration tests, 0 failures, including all 5 race regression tests. The Tier 3 paddock e2e suite is an open gap: 6 recorded runs, all failed on infrastructure before any seam code was reached; coordinator and user jointly decided to proceed to reporting.

**Tier 3 blast radius:** `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` now elides membership rows where `updated_at >= snapshot_started_at` (timestamp guard, no per-row lock per D4). `org.rs:upsert_snapshot_membership_role_by_user_id_tx` now returns false and skips the upsert when `removed_at >= snapshot_started_at` (D5). These two changes alter which membership rows survive a snapshot sync: members soft-removed during a live snapshot run are no longer resurrected; members concurrently updated are no longer stale-stamped. The webhook `member_added` path remains on the unguarded upsert method and still reactivates fresh removals. CH-002, CH-003, #317, and CH-005/CH-006 are out of scope.

## What Changed

**Lock and timestamp infrastructure**
- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — new pub helper; key derivation mirrors `identity.rs`, domain tag `b"org_membership\0"`. Advances CH-001 (D1). Per plan.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — new private helper; doc comment states identity→membership lock ordering rule. Per plan D1.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new pub method; acquires advisory lock, stamps `removed_at` with `clock_timestamp()`. Advances CH-001 (D3). Per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool fn now wraps begin/tx/commit; external signature unchanged. Per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains `snapshot_started_at` param; adds `AND ou.updated_at < $3` predicate; no per-row lock (D4). Advances CH-001. Per plan.

**Guarded upsert and pool op**
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new pub method; EXISTS guard on `removed_at >= $3`; returns `bool` (false = skipped fresh removal); delegates to unguarded upsert on pass (D5). Advances CH-001. Per plan.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — new pub pool-level op; begin → shadow upsert → display-name repair → guarded membership upsert → commit; composed with `SnapshotMemberSyncInput` struct (D6). Advances CH-001. Per plan.

**Snapshot state**
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — now returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` / runtime `query_scalar` (D2; zero app↔DB skew). Macro-free file; no `.sqlx` impact from this change. Advances CH-001. Per plan.

**Re-export (minor divergence from expected_files)**
- `crates/relay-db/src/lib.rs` — adds one-line `SnapshotMemberSyncInput` re-export. Not in `expected_files`; required to compile the loop callers. No behavior change.

**API onboarding loop**
- `crates/relay-api/src/routes/onboarding.rs` — captures `snapshot_started_at` from `record_started`; per-member route-owned tx block removed; replaced by one `sync_snapshot_member` call per member; `members_synced`/`members_skipped_fresh_removal` split on returned bool; `SnapshotInfo.snapshot_at` now the DB-clock start (display-only); timestamp threaded into bulk soft-remove; unused identity imports dropped. Advances CH-001 (D2, D6). Per plan.

**Worker loop**
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap; `SyncOrgMembersOutput` unchanged; `members_skipped_fresh_removal` added to final tracing only (D5, tracing-only per plan). Advances CH-001. Per plan.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — 2 call sites threaded with the new `snapshot_started_at` inner param (minor divergence: not in `expected_files`; required for worker integration suite to compile). 6-line change.

**Race regression tests**
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new file (+412 lines); 5 tests as named in the plan; `wait_for_membership_lock_waiter` polls `pg_locks` for an ungranted advisory waiter on the exact key via the lock-holder's held connection (deterministic 2-connection handshake). Advances CH-001. Per plan.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — `db_now()` helper added; `snapshot_started_at` threaded through all 7 existing call sites; 1 new test `soft_remove_skips_membership_updated_after_snapshot_started`; existing assertions unchanged. Per plan.

**Test harness config (minor divergence from expected_files)**
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with `--disable-blink-features=WebAuthenticationAPI --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI` to suppress the 2FA/passkey dialog that stalled run `20260714-203841-127-3b6d`. Harness config only; no application code. The flag change did not unblock the suite (provider stream timeout followed on the next run).

**SQLx cache**
- `.sqlx/` — 3 entries added (two new guarded-query shapes + the changed bulk soft-remove); 3 deleted. Two deleted entries are the pre-change versions of this seam's two modified UPDATE queries. Third deleted entry (`query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json`) is a stale `pr_metrics_rollup` cycle-time-percentiles SELECT caching a pre-refactor inline CTE; no file in the current tree contains that SQL text under any hash; its removal is a side-effect of `cargo sqlx prepare --workspace` sweeping the full workspace cache. Swept by `0001-sqlx-prepare-20260714T202618Z-b3a7`.

## Seam Boundary Check

- **Approved slice:** Full CH-001 mechanism — lock helpers, guarded removal, guarded snapshot upsert, `sync_snapshot_member` pool op, timestamp threading in both loops, FR-2 race regression tests, boundary repair.
- **Implemented slice:** Matches the approved slice. All six plan items in `org.rs` implemented; both loops converted to thin callers; all 5 race tests + 1 reconciliation test written; sqlx cache regenerated. Stays inside scope.
- **Checklist remainder:** CH-002 (convergence test), CH-003 (removed-count threading), CH-005/CH-006, and #317 (whole-loop dedup) remain for future seams.
- **Overscope check:** Pass. Three out-of-scope-file touches (`lib.rs`, worker test, harness toml) are mechanical compile requirements and harness config; no logic beyond CH-001 added.

## Tier and Gate Check

- **Approved tier:** Tier 3. Changes soft-remove and reactivation semantics / post-action DB state of org membership per Approval Tiers.
- **Actual diff tier:** Tier 3 confirmed. Staged diff changes which membership rows survive a snapshot sync run and under what conditions (guarded upsert + timestamp predicate on bulk removal). No new tier-driving surface beyond what the plan identified.
- **Gate status:** Plan required reviewer + `/discuss` human approval before implementation — complete. Report requires report-reviewer approval + `/discuss` human approval before final commit. **Tier 3 paddock (before staging) is an open gap** — 6 recorded runs, all failed on infrastructure; coordinator + user accepted this gap; paddock must pass before staging per Tier 3 policy.
- **Risk alignment:** All six plan risk rows addressed by implementation. New open risk: Tier 3 paddock suite never completed (see Risk Matrix).

## Production Deploy Safety

PR targets `feat/rl301` (epic branch), not `main`. No staging deploy until Tier 3 paddock passes and report is approved, per Tier 3 policy and merge strategy.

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

Not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` (untracked in worktree; left unstaged per implementer decision).

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0001-fmt-check-20260714T202611Z-9e4b`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed; cache regenerated, 3 entries added, 3 removed (`0001-sqlx-prepare-20260714T202618Z-b3a7`)
- `cargo test -p relay-db --features integration` — passed; 143 passed, 0 failed; includes all 5 tests in `org_membership_snapshot_race_integration_tests.rs` and the updated reconciliation suite (`0001-integration-db-20260714T202704Z-4c19`)
- `cargo test -p relay-api --features integration` — passed; 127 passed, 0 failed (`0001-integration-api-20260714T203122Z-d582`)
- `cargo test -p relay-worker --features integration` — passed; 41 passed, 0 failed (`0001-integration-worker-20260714T203419Z-71fa`)
- `git diff --check` — passed, exit 0, clean (`0001-git-diff-check-20260714T203633Z-2c8e`)
- `git diff --cached --check` — passed, exit 0, clean after staging (`0001-git-cached-check-20260714T204101Z-f6d3`)

**Tier 3 paddock (required before staging) — OPEN GAP:**

| run-id | failure cause | application code reached? |
|--------|--------------|--------------------------|
| `20260714-194512-083-a71f` | OS SIGKILL exit 137 during DB reset; disk exhaustion (data volume 98%) | No |
| `20260714-201207-419-58c3` | Readiness timeout 180s on cold-cache relay-api compile | No ("No steps were executed") |
| `20260714-201355-662-e90a` | Readiness timeout 180s, same cold-compile cause | No ("No steps were executed") |
| `20260714-203841-127-3b6d` | Steps 0-2 passed (startup/DB-check/landing); indefinite 2FA/passkey dialog stall | No (steps 0-2 only) |
| `20260714-210904-548-77b2` | After Chrome-flag fix, progressed into GitHub login form; provider stream timeout | No |
| `20260714-232217-905-e4c8` | Storage service readiness timeout (`rustfs-dev-init.sh` never saw 127.0.0.1:9000); API never started | No ("No steps were executed") |

In all 6 recorded runs, none of the seam's source files (`org.rs`, `onboarding.rs`, `sync_org_members.rs`) executed. Coordinator and user jointly decided to proceed to reporting after the sixth attempt, accepting the paddock gap as an open item that must be resolved before staging.

## Risk Matrix

Six plan risk rows remain addressed as planned. One new row:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Tier 3 paddock suite never completed | Seam staged without e2e verification of snapshot sync behavior, reactivation semantics, and auth flow | Agent must confirm with user | Open — 6 recorded infrastructure failures; coordinator + user accepted gap to proceed to reporting; paddock must pass before staging per Tier 3 policy |

## Manual Review Guide

**Read closely**
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — the EXISTS guard uses `removed_at >= $3`; verify the `>=` boundary: a membership removed at the exact snapshot start instant is treated as a fresh removal and skipped (confirm this matches plan D5 intent).
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — the timestamp predicate uses `AND ou.updated_at < $3` (strict `<`); verify a membership updated exactly at `snapshot_started_at` is correctly retained.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — doc comment states identity→membership ordering; confirm no call site in this seam acquires a membership lock before an identity lock.
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — polls `pg_locks` for an ungranted advisory waiter using the lock-holder's own held connection within a 2-connection pool budget; verify the handshake is deadlock-free and deterministic under the test's concurrency model.
- `.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json` (deleted) — the unrelated `pr_metrics_rollup` entry; verify no current `.sqlx` file carries this query's SQL text under any hash and no current source file contains the pre-refactor inline CTE that this entry cached.
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome flag addition; confirm `--disable-blink-features=WebAuthenticationAPI` and the related `--disable-features` flags are additive only and do not suppress behavior the canonical OAuth test depends on.

**Local verification**
- Tier 3 paddock must run and pass before staging: `cd agent-tests && paddock test github-oauth-canonical-only.test.toml`. Resolve disk space, storage service startup, and provider timeout blockers before retry.
- Reviewer may independently reproduce the race test results: `cargo test -p relay-db --features integration` (recorded evidence: `0001-integration-db-20260714T202704Z-4c19`).

## If Approved

Proposed commit message:
```
feat(rl301/ch-001): advisory-lock + timestamp guards for snapshot membership races

Implements CH-001 per approved plan D1-D6:
- pg_advisory_xact_lock per (org_id, user_id); identity→membership lock order (D1)
- clock_timestamp() under lock for removal stamps; closes long-open-tx window (D3)
- Timestamp guard on bulk soft-remove: AND updated_at < snapshot_started_at (D4)
- Guarded upsert: skips if removed_at >= snapshot_started_at; returns bool (D5)
- OrgRepo::sync_snapshot_member pool op; both loops become thin callers (D6)
- DB-clock snapshot_started_at via RETURNING started_at; zero app<>DB skew (D2)
- 5 deterministic race regression tests (pg_locks waiter handshake)
- 8 updated reconciliation test call sites; 1 new reconciliation test
- sqlx cache regenerated (3 added, 3 removed)

NOTE: Tier 3 paddock e2e open gap (6 infra failures); must pass before staging.
```

Next seam candidate: CH-002 (convergence test) — out of scope this seam per approved plan.
