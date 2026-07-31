---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per Approval Tiers — changes soft-remove and reactivation semantics and post-action DB state of org membership. Gates: reviewer plan approval + human `/discuss` approval before implementation; report-reviewer + human approval before commit."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: "stacked_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Branch from `feat/rl301` (epic branch); PR targets `feat/rl301`"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md"
description: "Seam report for CH-001 (advisory locks and timestamp guards) implementation. Unit and integration tests passed (7 runs). Tier 3 e2e verification not completed (infrastructure failures; seam code not reached)."
summary: "Advisory locks and timestamp guards protect snapshot membership operations from concurrent remove/upsert races; implemented per plan with all unit/integration tests passing."
key_points:
  - "All six org.rs items implemented per plan D1-D6: lock helpers, guarded soft-remove, guarded upsert, pool op, timestamp threading."
  - "143 relay-db integration tests passed including 5 new race tests with deterministic pg_locks handshake."
  - "Tier 3 e2e verification attempted 6 times; all failed on harness/infrastructure issues; seam code never reached."
  - "Decision: proceed to reporting with e2e requirement as open gap."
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
verification_summary: "Unit and integration tests passed (7 runs: fmt, sqlx, relay-db, relay-api, relay-worker, git-diff, git-cached). Tier 3 e2e test (paddock) attempted 6 times; all failed on infrastructure; seam code not executed."
followups:
  - "Tier 3 e2e verification must run before final commit."
  - "CH-002 convergence test or CH-003 removed-count threading as next seam."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 - Advisory-lock + timestamp guards for snapshot membership races

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the reviewable body.

## Human Summary

Advisory locks and guarded timestamps now protect snapshot membership operations from concurrent remove/upsert races, eliminating a pre-existing window where removals could be resurrected by snapshot upserts.

Implemented per plan.

Unit and integration tests passed (7 runs); Tier 3 e2e test attempted 6 times and failed on harness/infrastructure issues, with seam code never reached.

**Tier 3 detail:** `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` and `upsert_snapshot_membership_role_by_user_id_tx` now guard soft-removal and upsert via `pg_advisory_xact_lock` and `clock_timestamp()` under lock. `sync_snapshot_member` pool op composes the transactional sequence. Blast radius: org membership state post-action; affects both API onboarding loop and worker sync loop. No schema migration or auth surface changed.

## What Changed

- **Timestamp and lock infrastructure:** `crates/relay-db/src/repos/org.rs` adds `org_membership_advisory_lock_key` helper and `acquire_org_membership_advisory_lock_tx` per plan D1; `soft_remove_user_membership_tx` stamps removal timestamps with `clock_timestamp()` under the held lock per plan D3 (not before, not after).

- **Guarded bulk soft-remove:** `soft_remove_memberships_absent_from` now accepts `snapshot_started_at` parameter and adds `AND ou.updated_at < $3` predicate per plan D4.

- **Guarded snapshot membership upsert:** new `upsert_snapshot_membership_role_by_user_id_tx` method with EXISTS check on `removed_at >= $3` per plan D5; returns bool to distinguish fresh-removal skips from normal upserts.

- **Snapshot membership sync operation:** new `sync_snapshot_member` pool-level operation per plan D6; wraps begin/tx/commit around shadow upsert, display-name repair, and guarded membership upsert.

- **Loop refactor:** `crates/relay-api/src/routes/onboarding.rs` and `crates/relay-worker/src/core/sync_org_members.rs` become thin callers invoking `sync_snapshot_member`, eliminating pre-existing route-owned-tx boundary violation.

- **DB clock timestamp source:** `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` now returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at`, supplying DB-clock start for timestamp guards per plan D2.

- **Tests:** 5 new race tests in `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` (`concurrent_member_removed_is_not_resurrected_by_snapshot_upsert`, `snapshot_upsert_blocks_concurrent_removal_and_removal_wins`, `snapshot_upsert_skips_membership_removed_after_snapshot_started`, `snapshot_upsert_reactivates_membership_removed_before_snapshot_started`, `webhook_member_added_upsert_still_reactivates_fresh_removal`) with deterministic pg_locks handshake; 1 new test + 7 updated call sites in `org_membership_reconciliation_integration_tests.rs`.

- **sqlx cache:** 3 entries added (new guarded query shapes, updated bulk soft-remove); 3 removed (pre-change versions of this seam's queries, one unrelated pr_metrics_rollup entry).

- **Harness config:** `agent-tests/github-oauth-canonical-only.test.toml` extended with `--disable-blink-features=WebAuthenticationAPI --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI` flags to suppress GitHub 2FA/passkey dialogs.

## Seam Boundary Check

- **Approved slice:** complete CH-001 mechanism per plan — lock helpers, guarded removal, guarded snapshot upsert, repo-owned pool op, timestamp threading in both API and worker loops, 5 race tests, 1 new reconciliation test.

- **Implemented slice:** reviewed staged diff matches approved slice exactly. Per plan, CH-002 convergence test, CH-003 removed-count threading, #317 dedup, webhook `member_added` guard, CH-005/CH-006 remain out of scope.

- **Overscope check:** Pass. One-line re-export of `SnapshotMemberSyncInput` added to `crates/relay-db/src/lib.rs` was required to compile loop callers but not listed in expected_files; minimal and separable.

## Tier and Gate Check

- **Approved tier:** Tier 3 per Approval Tiers — changes soft-remove and reactivation semantics and post-action DB state of org membership.

- **Actual diff tier:** Tier 3 maintained. No schema migrations or auth changes in staged diff; guard logic is internal to `org.rs` per plan.

- **Gate status:** Plan required reviewer + human `/discuss` approval before implementation. Report requires report-reviewer + human `/discuss` approval before final commit and publication.

- **Risk alignment:** Plan's risk matrix addressed five scenarios (lock-ordering deadlock, app↔DB clock skew, removal-tx-begun-before-snapshot-start, race-test flakiness, `record_started` caller verification). One scenario (Tier 3 e2e verification) shows as open in Risk Matrix below.

## Grounding and Standards

Per plan Discovery — no new sources consulted beyond approved plan.

## Production Deploy Safety

Merge strategy per approved plan: branch from `feat/rl301` epic branch, PR targets `feat/rl301`, stacked PR strategy.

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

## Verification Completed

- Run `0001-fmt-check-20260714T202611Z-9e4b`: `cargo fmt --check` passed, exit 0.

- Run `0001-sqlx-prepare-20260714T202618Z-b3a7`: `cargo sqlx prepare --workspace -- --tests --features integration` passed; cache regenerated: 3 entries added, 3 removed.

- Run `0001-integration-db-20260714T202704Z-4c19`: `cargo test -p relay-db --features integration` passed; 143 passed, 0 failed (includes all 5 race tests in org_membership_snapshot_race_integration_tests.rs and 7 updated reconciliation call sites).

- Run `0001-integration-api-20260714T203122Z-d582`: `cargo test -p relay-api --features integration` passed; 127 passed, 0 failed.

- Run `0001-integration-worker-20260714T203419Z-71fa`: `cargo test -p relay-worker --features integration` passed; 41 passed, 0 failed.

- Run `0001-git-diff-check-20260714T203633Z-2c8e`: `git diff --check` passed, exit 0, clean.

- Run `0001-git-cached-check-20260714T204101Z-f6d3`: `git diff --cached --check` passed, exit 0, clean (after staging).

- **Tier 3 e2e verification:** Plan requires `paddock test github-oauth-canonical-only.test.toml` before staging. Six attempts made:

  | run-id | failure | outcome |
  |--------|---------|---------|
  | `20260714-194512-083-a71f` | OS SIGKILL during DB reset (data volume 98%, 11Gi free); disk exhaustion. | FAILED — no report.md |
  | `20260714-201207-419-58c3` | cold-cache relay-api compile readiness timeout 180s. | FAILED — no steps executed |
  | `20260714-201355-662-e90a` | cold-cache relay-api compile readiness timeout 180s. | FAILED — no steps executed |
  | `20260714-203841-127-3b6d` | steps 0-2 passed (startup/DB-check/landing); indefinite stall on GitHub 2FA/passkey dialog. | FAILED — killed, no report.md |
  | `20260714-210904-548-77b2` | progressed into GitHub login form; provider stream error (harness automation timeout). | FAILED — provider timed out |
  | `20260714-232217-905-e4c8` | rustfs-dev-init.sh timed out waiting for storage at 127.0.0.1:9000; API never started. | FAILED — no steps executed |

  None of the six failures reached any code this seam touches (`org.rs`, `onboarding.rs`, `sync_org_members.rs` never executed in any failing run). Tier 3 e2e verification requirement remains unmet.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Tier 3 e2e verification (paddock) | Cannot confirm seam's interaction with live membership sync loop under realistic OAuth/browser conditions | Agent must confirm with user | Open — infrastructure/harness issues prevented execution; seam code not reached |

All other scenarios from plan's risk matrix (lock-ordering deadlock, app↔DB clock skew, removal-tx-begun-before-snapshot-start, stale/replayed webhook touch, race-test flakiness, `record_started` signature breakage) are addressed per plan.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — verify domain tag is `b"org_membership\0"` per plan D1.
  - `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — verify identity→membership lock order documented.
  - `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — verify `clock_timestamp()` called under held lock, not before or after.
  - `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — verify EXISTS check guards the fresh-removal window per plan D5; verify bool return type distinguishes skip from normal upsert.
  - `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — verify pool op wraps begin/tx/commit; verify both loop callers (onboarding.rs, sync_org_members.rs) invoke it.
  - `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — verify RETURNING clause supplies `started_at` to DB-clock timestamp guard.

- **Local verification**
  - Rerun: `cargo test -p relay-db --features integration`. Evidence: run `0001-integration-db-20260714T202704Z-4c19` passed, 143 tests including all 5 race tests.
  - Rerun: `cargo test -p relay-api --features integration` and `cargo test -p relay-worker --features integration`. Evidence: runs `0001-integration-api-20260714T203122Z-d582` and `0001-integration-worker-20260714T203419Z-71fa` passed.

## If Approved

- **Proposed commit message:**
  ```
  seam(RL-301/CH-001): Advisory-lock + timestamp guards for snapshot membership races (#310)

  Implement per-membership advisory locks and guarded timestamp checks to prevent
  soft-removal resurrection during concurrent snapshot membership upserts.

  - Add advisory lock helper and guarded soft-remove in org.rs (D1, D3).
  - Guarded snapshot membership upsert with fresh-removal skip detection (D5).
  - Compose sync_snapshot_member pool op for both API and worker loops (D6).
  - Thread DB-clock snapshot_started_at through removal + upsert (D2, D4).
  - 5 new race tests with deterministic pg_locks handshake.
  - Unit and integration tests pass (143 relay-db, 127 relay-api, 41 relay-worker).
  - Tier 3 e2e verification: open gap (infrastructure failures; seam code not reached).

  Fixes RL-301 (CH-001).
  ```

- **Next seam candidate:** CH-002 convergence test (per plan Seam boundary Non-scope section), or CH-003 removed-count threading if CH-002 unblocks it.
