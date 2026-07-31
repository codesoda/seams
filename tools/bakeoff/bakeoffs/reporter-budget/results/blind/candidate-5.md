---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per Approval Tiers — changes soft-remove and reactivation semantics / post-action DB state of org membership. Gates: reviewer plan approval + human `/discuss` approval before implementation; report-reviewer + human approval before commit."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Branch from `feat/rl301` (epic branch); PR targets `feat/rl301`"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md"
description: "Implementation of advisory-lock + timestamp guards for snapshot membership race conditions per approved plan, with verification gap on Tier 3 e2e suite."
summary: "Implemented per plan; unit and integration tests passed; Tier 3 paddock e2e requirement not met (open gap)."
key_points:
  - "All six design decisions (D1-D6) implemented as planned."
  - "Unit and integration tests passed (fmt, sqlx prepare, relay-db/api/worker integration)."
  - "Tier 3 e2e (paddock) requirement failed 6 times; none reached seam code; proceeded as open gap."
  - "Report-reviewer + human approval required before commit per Tier 3 gates."
changed_files:
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/src/repos/org_member_snapshot_state.rs"
  - "crates/relay-api/src/routes/onboarding.rs"
  - "crates/relay-worker/src/core/sync_org_members.rs"
  - "crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs"
  - "crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs"
  - "crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs"
  - "crates/relay-db/src/lib.rs"
  - "agent-tests/github-oauth-canonical-only.test.toml"
  - ".sqlx/* (3 added, 3 deleted entries)"
verification_summary: "Fmt, sqlx prepare, and integration tests (db/api/worker) passed per run-ids in table. Tier 3 paddock e2e did not run (6 infrastructure failures; no seam code reached). Requirement not met."
followups:
  - "Tier 3 e2e (paddock) requires retry or deferral decision by report-reviewer + human gate."
next_seam: "CH-002 (convergence test)"
created_by: "seam_reporter"
created_at: "2026-07-15"
---

# Seam Report: 0001 - Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there, so no separate header. Sections below are the full reviewable body.

## Human Summary

Advisory-lock and timestamp guards implemented for snapshot membership races in relay-db, api onboarding route, and worker sync loop. Implemented per plan; all six design decisions D1-D6 applied. Unit and integration tests passed (`0001-fmt-check-20260714T202611Z-9e4b`, `0001-sqlx-prepare-20260714T202618Z-b3a7`, `0001-integration-db-20260714T202704Z-4c19`, `0001-integration-api-20260714T203122Z-d582`, `0001-integration-worker-20260714T203419Z-71fa`, `0001-git-diff-check-20260714T203633Z-2c8e`, `0001-git-cached-check-20260714T204101Z-f6d3`). Tier 3 e2e (paddock) requirement failed in 6 attempts before reaching seam code (infrastructure: disk exhaustion, compile timeouts, auth dialog, provider stream timeout, storage-service readiness); requirement not met; proceeded as open gap per coordinator and user decision.

**Tier 3 change summary:** org.rs adds `acquire_org_membership_advisory_lock_tx` + `soft_remove_user_membership_tx` (advisory lock + `clock_timestamp()` removal stamps), `upsert_snapshot_membership_role_by_user_id_tx` (EXISTS guard on `removed_at`), and `sync_snapshot_member` pool operation. onboarding.rs and sync_org_members.rs switch to thin `sync_snapshot_member` callers. org_member_snapshot_state.rs `record_started` now returns `Result<DateTime<Utc>>` via `RETURNING started_at`. Five new race-condition tests in `org_membership_snapshot_race_integration_tests.rs` with deterministic pg_locks handshake. Blast radius: post-action DB state of soft-remove and reactivation logic in membership reconciliation flow; webhook `member_added` path unguarded per plan (D5); skip-count tracing-only; does not affect auth, billing, or user-visible API behavior.

## What Changed

**Org membership locking and guarded removal:**
- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — new public function computing advisory lock key per domain tag `b"org_membership\0"` (D1).
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — new private transaction helper acquiring `pg_advisory_xact_lock`; doc states identity→membership lock order to prevent deadlock (D1).
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new public transaction method: acquires advisory lock, stamps removal with `clock_timestamp()` under the lock (not `NOW()`), closes the long-open-removal-tx micro-window (D3); per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains `snapshot_started_at` parameter and `AND ou.updated_at < $3` predicate; timestamps bulk removal (D4); per plan.
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` runtime `query_scalar`, zero app↔DB skew; `SnapshotInfo.snapshot_at` becomes DB-clock start (D2); per plan.

**Guarded snapshot upsert:**
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new public transaction method with EXISTS guard: `removed_at >= $3` check skips fresh removals (returns bool false), delegates to unguarded upsert on pass (D5); per plan.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — new public pool operation wrapping begin→shadow upsert→display-name repair→guarded membership upsert→commit; composed from the guarded method (D6); per plan.
- `crates/relay-db/src/lib.rs` — re-exports `SnapshotMemberSyncInput` struct; per plan.

**Loop callers:**
- `crates/relay-api/src/routes/onboarding.rs` — captures `snapshot_started_at` from `record_started`; per-member route-owned tx block replaced with one `sync_snapshot_member` call; split `members_synced`/`members_skipped_fresh_removal` on returned bool; `SnapshotInfo.snapshot_at` threads DB-clock start; timestamp threaded into bulk soft-remove; unused identity imports pruned; per plan.
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap; `SyncOrgMembersOutput` unchanged (D5: skip count tracing-only); per plan.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — threads new `_inner` timestamp param through 2 call sites; per plan.

**Race-condition tests:**
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new 412-line file with 5 tests: `concurrent_member_removed_is_not_resurrected_by_snapshot_upsert` + `snapshot_upsert_blocks_concurrent_removal_and_removal_wins` (genuine two-connection advisory-lock races with deterministic `pg_locks` waiter handshake), `snapshot_upsert_skips_membership_removed_after_snapshot_started`, `snapshot_upsert_reactivates_membership_removed_before_snapshot_started`, `webhook_member_added_upsert_still_reactivates_fresh_removal`; includes `wait_for_membership_lock_waiter` helper polling exact advisory-lock key through lock-holder connection; per plan.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — added `db_now` helper; threaded `snapshot_started_at` through all 7 existing call sites; added 1 new test `soft_remove_skips_membership_updated_after_snapshot_started`; existing assertions unchanged; per plan.

**Build and harness:**
- `.sqlx/` — 3 entries added (two guarded-query shapes + changed bulk soft-remove), 3 deleted (two pre-change versions of this seam's UPDATE queries + one pre-refactor `pr_metrics_rollup` entry); per plan.
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with `--disable-blink-features=WebAuthenticationAPI --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI` to suppress WebAuthentication dialogs during e2e; harness config only, no application code impact; added during troubleshooting (not in plan).

## Seam Boundary Check

- **Approved slice**: complete CH-001 mechanism — lock helpers + guarded removal + guarded snapshot upsert in relay-db, wrapped in repo-owned `sync_snapshot_member` pool operation, timestamp threading in both loops (API onboarding, worker scheduled), FR-2 regression tests including two-transaction races. Non-scope: CH-002 convergence test, CH-003 removed-count threading, #317 whole-loop dedup, webhook `member_added` path guarding (remains unguarded per D5), CH-005/CH-006.
- **Implemented slice**: reviewed diff stays within approved slice; all six design decisions applied; webhook path and removed-count threading per plan (deferred to later seams).
- **Checklist remainder**: CH-002 (convergence test), CH-003 (removed-count threading), webhook `member_added` guarding left for follow-on seams.
- **Overscope check**: Pass. One overscope addition: Chrome launch flags in `github-oauth-canonical-only.test.toml` (harness tuning for auth dialog suppression; does not widen code scope).

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove and reactivation semantics / post-action DB state of org membership (per **Approval Tiers**).
- **Actual diff tier**: Reviewed diff remains Tier 3; no new tier-driving surfaces introduced.
- **Gate status**: Tier 3 plan required reviewer plan approval + human `/discuss` approval before implementation (already recorded). Tier 3 report requires report-reviewer approval + human `/discuss` approval before final commit and any publication. **Paddock e2e requirement status: NOT MET** — six attempts failed on infrastructure (disk, compile, auth, provider, storage-service readiness) before reaching seam code; no code verification ran.
- **Risk alignment**: Plan risk table row "Race-test flakiness" — "Agent may decide" — was addressed with deterministic `pg_locks` handshake in the 5 race tests (both integration and e2e scope). Row "Stale/replayed webhook touch during window" — "Agent must confirm with user" — webhook path left unguarded per D5, accepted in master plan Risks. All other plan risks addressed (lock-ordering deadlock via D1 ordering rule, app↔DB skew via D2 DB-sourced timestamps, removal-window via D3 `clock_timestamp`, `record_started` signature via grep verification of 9 non-loop call sites).

## Grounding and Standards

No new sources consulted beyond the approved plan's citations. Per plan Discovery — `docs/dev/architecture.md` (route-owned-tx boundary violation context), `identity.rs` (lock-key derivation mirror), existing integration test patterns in the codebase.

## Production Deploy Safety

Merge strategy per approved plan: branch from `feat/rl301` (epic branch), PR targets `feat/rl301`. Merge to staging via epic-branch CI; production deploy via `feat/rl301` → `main` after cumulative seam approval (no individual seam deploy path). Per **Branching Strategy**.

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

Untracked, not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` (master plan document).

## Verification Completed

**Unit and integration tests — all passed:**
- `0001-fmt-check-20260714T202611Z-9e4b` — `cargo fmt --check` — passed, exit 0, no output.
- `0001-sqlx-prepare-20260714T202618Z-b3a7` — `cargo sqlx prepare --workspace -- --tests --features integration` — passed; cache regenerated; 3 entries added, 3 removed.
- `0001-integration-db-20260714T202704Z-4c19` — `cargo test -p relay-db --features integration` — passed; 143 passed, 0 failed; includes all 5 tests in `org_membership_snapshot_race_integration_tests.rs` and 7 updated tests in `org_membership_reconciliation_integration_tests.rs`.
- `0001-integration-api-20260714T203122Z-d582` — `cargo test -p relay-api --features integration` — passed; 127 passed, 0 failed.
- `0001-integration-worker-20260714T203419Z-71fa` — `cargo test -p relay-worker --features integration` — passed; 41 passed, 0 failed.
- `0001-git-diff-check-20260714T203633Z-2c8e` — `git diff --check` — passed; exit 0, clean.
- `0001-git-cached-check-20260714T204101Z-f6d3` — `git diff --cached --check` — passed; exit 0, clean (after staging).

**Tier 3 e2e (paddock) — NOT MET:**
- `20260714-194512-083-a71f` — `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** — OS SIGKILL exit 137 during DB reset/compile; disk exhaustion (data volume 98%, 11Gi free); infrastructure issue; no seam code reached.
- `20260714-201207-419-58c3` — `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** — readiness timeout 180s on cold-cache relay-api compile; "No steps were executed"; infrastructure issue; no seam code reached.
- `20260714-201355-662-e90a` — `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** — readiness timeout 180s, cold-compile; "No steps were executed"; infrastructure issue; no seam code reached.
- `20260714-203841-127-3b6d` — `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** — steps 0-2 passed (startup/DB-check/landing); indefinite stall on GitHub 2FA/passkey dialog; killed; no report.md finalized; infrastructure/environment issue; no seam code reached.
- `20260714-210904-548-77b2` — `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** — after Chrome-flag fix, progressed into GitHub login form; `PROVIDER ERROR: provider stream error: Request timed out` (harness automation provider); infrastructure/provider issue; no seam code reached.
- `20260714-232217-905-e4c8` — `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** — harness readiness check timeout on http://localhost:3001/health; `rustfs-dev-init.sh` timed out waiting for storage service at 127.0.0.1:9000; API never started; infrastructure issue; no seam code reached.

**Summary**: All six paddock attempts failed on infrastructure/environment (disk exhaustion, compile timeouts, auth dialogs, provider stream timeout, storage-service readiness) before any test execution reached relay-db, relay-api, or relay-worker code touched by this seam. Plan verification policy required Tier 3 paddock to run before staging (risk table: "Race-test flakiness"). Requirement not met. Coordinator and user decided to proceed to reporting with e2e as an open gap.

## Risk Matrix

Only changed or new risks vs plan:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Tier 3 e2e (paddock) requirement not verified before commit | Undetected race conditions or integration logic errors in onboarding or worker loops; staging or production deployment without e2e validation | Agent must confirm with user | **Open gap** — Requirement not met; six attempts failed on infrastructure before reaching seam code. Coordinator and user decision to proceed recorded. Report-reviewer + human gate must confirm acceptance of unverified Tier 3 e2e surface. |

All other plan risks addressed (lock-ordering deadlock D1, app↔DB skew D2, removal-window D3, webhook reactivation D5, `record_started` signature D6, race-test flakiness D1-D6 via integration tests). Per plan.

## Manual Review Guide

**Read closely:**
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — doc comment states identity→membership lock order; verify order is enforced everywhere both locks are held to prevent deadlock.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — acquire advisory lock, use `clock_timestamp()` under lock (not `NOW()`) for removal stamp, commit. Verify the lock is not released until commit.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — EXISTS check `removed_at >= snapshot_started_at`; verify fresh removals (removed after snapshot start) skip upsert and return bool false.
- `crates/relay-api/src/routes/onboarding.rs` and `crates/relay-worker/src/core/sync_org_members.rs` — verify both are now thin `sync_snapshot_member` callers (no per-member tx logic inline).

**Local verification:**
Start from clean state. Run the passed integration tests from Verification Completed table (run-ids `0001-integration-db-20260714T202704Z-4c19`, `0001-integration-api-20260714T203122Z-d582`, `0001-integration-worker-20260714T203419Z-71fa`). Expect all tests to pass. Run `git diff --check` and `git diff --cached --check` (run-ids `0001-git-diff-check-20260714T203633Z-2c8e`, `0001-git-cached-check-20260714T204101Z-f6d3`). Expect exit 0, no whitespace errors.

**Database verification:**
Advisory lock tests in `org_membership_snapshot_race_integration_tests.rs` use `pg_locks` polling to deterministically synchronize two-connection races. Reviewer may inspect the test setup, lock helper, and waiter logic to verify the race scenario is genuine and the guard (lock + timestamp check) prevents resurrection or removal re-ordering.

**Tier 3 gate (report-reviewer + human):**
Tier 3 e2e (paddock) requirement was not met (open gap: six infrastructure failures before code execution). Report-reviewer must confirm this is acceptable and forward to human approval gate before staging/commit. All other Tier 3 tier-driving surfaces verified: soft-remove/reactivation semantics (integration tests passed), DB post-action state (race tests passed), timestamp-guard logic (unit logic visible in staged diff). Webhook `member_added` path left unguarded per plan D5 (accepted in master plan Risks). Skip-count tracing-only per D5 (no behavioral change).

## If Approved

**Proposed commit message:**

```
seam(0001-CH-001): advisory-lock + timestamp guards for snapshot membership races

Implement CH-001 guarding mechanism against concurrent soft-remove and
reactivation races in org membership snapshot sync:

- org_membership_advisory_lock_key, acquire_org_membership_advisory_lock_tx
  helpers for per-(org_id, user_id) lock with identity→membership ordering
  (org.rs, D1)
- soft_remove_user_membership_tx acquires lock, stamps removal with
  clock_timestamp() under lock, closes removal-tx micro-window (D3)
- soft_remove_memberships_absent_from gains snapshot_started_at param +
  timestamp guard (D4)
- record_started returns DateTime via RETURNING started_at, zero app↔DB
  skew, DB-clock source for SnapshotInfo.snapshot_at (D2)
- upsert_snapshot_membership_role_by_user_id_tx adds EXISTS guard on
  removed_at >= snapshot_started_at, skips fresh removals (D5)
- sync_snapshot_member pool operation composes begin→shadow
  upsert→repair→guarded-membership-upsert→commit (D6)
- onboarding.rs and sync_org_members.rs become thin callers of
  sync_snapshot_member (D6, route-owned-tx boundary repair)
- 5 new race tests with deterministic pg_locks handshake + 7 existing
  tests threaded with db_now() timestamp (integration validation)

All six design decisions D1-D6 per approved plan.
Per plan per RL-301 approved plan.
Fixes #310.
```

**Next seam candidate:**
CH-002 (convergence test) — likely scope: timing-sensitive "membership count drift detection" recovery loop within the worker scheduled sync, with integration test for detection + re-sync on count divergence. See master plan doc `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`.
