---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per Approval Tiers — changes soft-remove and reactivation semantics / post-action DB state of org membership."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: stacked_pr
seam_pr_shape: pr_to_epic_branch
merge_strategy: "Branch from feat/rl301; PR targets feat/rl301"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md
description: "Implements CH-001: advisory-lock serialization, clock_timestamp() removal stamps, bulk soft-remove timestamp guard, guarded upsert, and sync_snapshot_member pool op. Three files staged outside expected_files. Tier 3 paddock suite failed all 6 attempts; gate is open."
summary: "CH-001 advisory-lock and timestamp guards implemented; Tier 3 paddock gate is open."
key_points:
  - "All six org.rs items per plan D1-D6 implemented with no code deviations."
  - "Three files staged outside expected_files: lib.rs re-export, worker test call-site threading, harness Chrome flags."
  - "Paddock e2e suite failed all 6 attempts (environmental); Tier 3 gate requirement is open."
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
verification_summary: "cargo fmt, sqlx prepare, all three integration suites (311 tests), and git diff checks passed. Paddock (Tier 3 e2e) failed all 6 attempts with environmental causes; gate open."
followups:
  - "Paddock Tier 3 e2e must pass before commit. Blocked on environment stability."
  - "Reviewer should confirm acceptability of three out-of-plan staged files."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 — Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter is the skim index. Sections below are the full reviewable body.

## Human Summary

Snapshot membership race guards shipped for relay org sync: per-member `pg_advisory_xact_lock` serialization, `clock_timestamp()`-stamped removals under lock, a bulk soft-remove timestamp guard, and a guarded upsert that skips members removed after snapshot start; both the API onboarding loop and the worker loop are now thin callers of a new repo-owned `sync_snapshot_member` pool operation, repairing a pre-existing route-owned-tx boundary violation.

Three files outside the approved expected_files list were staged: `crates/relay-db/src/lib.rs` (one re-export line required for loop-caller compilation), `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` (two call-site timestamp threadings required by updated fn signatures), and `agent-tests/github-oauth-canonical-only.test.toml` (Chrome WebAuthentication flag additions to unblock the 2FA stall). A `pr_metrics_rollup` sqlx cache entry was also deleted as a side effect of workspace-wide `cargo sqlx prepare`.

Seven plan verification commands passed; 311 integration tests across relay-db, relay-api, and relay-worker passed including all 5 named race tests. The Tier 3 paddock suite failed all 6 attempts with environmental causes (disk exhaustion, compile timeouts ×2, 2FA dialog stall, provider stream timeout, storage readiness timeout); no seam code was reached in any failing run. The paddock gate is **open** — coordinator and user agreed to proceed to reporting rather than retry indefinitely; this gap must be resolved before the human `/discuss` pre-commit gate.

**Tier 3 change:** `crates/relay-db/src/repos/org.rs` changes soft-remove semantics — `soft_remove_user_membership_tx` now stamps `removed_at` with `clock_timestamp()` under the advisory lock, and `soft_remove_memberships_absent_from` gains an `AND ou.updated_at < $3` predicate that skips members updated after snapshot start. `upsert_snapshot_membership_role_by_user_id_tx` returns `false` and skips upsert when the target row has `removed_at >= snapshot_started_at`. Blast radius: org membership removal and snapshot sync behavior change in production — a member removed after a snapshot begins will not be re-activated by that snapshot's upsert pass, and bulk removals are now timestamp-gated to the snapshot window. The webhook `member_added` path remains on the unguarded upsert method and is out of scope.

## What Changed

**Advisory lock + serialization (CH-001, D1)**
- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — new pub fn; derives `i64` key with domain tag `b"org_membership\0"`; mirrors `identity.rs` key derivation; per plan.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — new private fn; acquires `pg_advisory_xact_lock`; doc comment enforces identity→membership lock order; per plan D1.

**Soft removal (CH-001, D2, D3)**
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new pub fn; acquires the advisory lock, stamps `removed_at` with `clock_timestamp()` under lock (D3); per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool fn now wraps `soft_remove_user_membership_tx` in begin/tx/commit; signature unchanged; per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains `snapshot_started_at` param; adds `AND ou.updated_at < $3` predicate (timestamp guard only, no per-row lock, per plan D4); per plan.

**Guarded upsert (CH-001, D5)**
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new pub fn; EXISTS check on `removed_at >= snapshot_started_at`; returns `bool` (false = skipped fresh removal); delegates to unguarded upsert on pass; webhook path stays on unguarded method; per plan D5.

**Repo-owned pool op (CH-001, D6)**
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — new pub pool fn; begin → shadow upsert → display-name repair → guarded membership upsert → commit; per plan D6.
- `crates/relay-db/src/repos/org.rs:SnapshotMemberSyncInput` — new struct; per plan.

**Snapshot state record (CH-001, D2)**
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` / runtime `query_scalar`; previously returned `Result<(), DbError>`; required signature change to carry the DB-clock timestamp per D2. Macro-free file; no sqlx cache impact.

**Repo re-export (unplanned, compile dependency)**
- `crates/relay-db/src/lib.rs` — adds `SnapshotMemberSyncInput` re-export; not in expected_files; required for loop callers to compile; single-line change.

**API onboarding loop (CH-001, D6)**
- `crates/relay-api/src/routes/onboarding.rs` — captures `snapshot_started_at` from `record_started`; per-member route-owned tx block deleted; replaced by `sync_snapshot_member` call; `members_synced`/`members_skipped_fresh_removal` split on returned bool; `SnapshotInfo.snapshot_at` now the DB-clock start; timestamp threaded into bulk soft-remove; unused identity imports dropped; per plan.

**Worker sync loop (CH-001, D6)**
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap as API loop; `SyncOrgMembersOutput` unchanged; skip count tracing-only; per plan D5.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — threads new timestamp param through 2 call sites; not in expected_files; required for worker tests to compile against updated fn signatures.

**Tests (CH-001)**
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new file; 5 race tests as named in plan plus `wait_for_membership_lock_waiter` helper (polls `pg_locks` for ungranted waiter on the exact advisory key through the lock-holder's connection, 2-connection pool budget); per plan.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — `db_now` helper added; `snapshot_started_at` threaded through all 7 existing call sites; 1 new test `soft_remove_skips_membership_updated_after_snapshot_started`; existing assertions unchanged; per plan.

**Harness config (unplanned)**
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with `--disable-blink-features=WebAuthenticationAPI --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI`; added to unblock the 2FA/passkey dialog stall during paddock attempts; no application code; harness config only.

**sqlx cache**
- Three entries added: two new guarded-query shapes + the changed bulk soft-remove query.
- Three entries deleted: two are pre-change versions of this seam's modified UPDATE queries. The third (hash `7c31f5...`) is a stale `pr_metrics_rollup` percentiles SELECT whose SQL text does not appear in the current tree — current code in `crates/relay-db/src/repos/pr_metrics_rollup.rs` (~405-460) builds that query at runtime via `format!`/`sqlx::query_as`; no current `.sqlx` entry carries it under any hash. Deletion is the correct workspace-wide `cargo sqlx prepare` outcome; not a CH-001 change.

## Seam Boundary Check

- **Approved slice**: complete CH-001 mechanism — lock helpers, guarded removal, guarded snapshot upsert, `sync_snapshot_member` pool op, timestamp threading in both loops, FR-2 regression tests. Boundary repair (D6) folded in per plan.
- **Implemented slice**: diff stays inside the approved slice. Three files outside expected_files are staged: `crates/relay-db/src/lib.rs` (compile dependency), `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` (call-site update required by fn signature change), and `agent-tests/github-oauth-canonical-only.test.toml` (harness config). None carry application logic outside CH-001's domain; reviewer should confirm acceptability.
- **Checklist remainder**: CH-002 (convergence test), CH-003 (removed-count threading), #317 (whole-loop dedup), CH-005/CH-006 — all out of scope; untouched.
- **Overscope check**: Pass. The `pr_metrics_rollup` sqlx deletion is a cache artifact, not a code change. No separable work requires splitting.

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove and reactivation semantics / post-action DB state of org membership.
- **Actual diff tier**: Tier 3 confirmed. The diff changes soft-remove DB semantics and upsert guard behavior in production; no new tier-driving surface beyond what the plan identified.
- **Gate status**: Plan required reviewer approval + human `/discuss` approval before implementation. Report now requires report-reviewer approval + human `/discuss` approval before final commit. Tier 3 paddock run must pass before staging — this gate is **open**: all 6 paddock attempts failed with environmental causes; coordinator and user agreed to proceed to reporting. The paddock gate must be explicitly addressed at the human `/discuss` pre-commit gate.
- **Risk alignment**: All D1–D6 plan risks addressed as stated in the plan. Two open items in the Risk Matrix below.

## Grounding and Standards

- Lock key derivation follows the existing pattern in `identity.rs` per implementer session ("key derivation mirroring `identity.rs`").
- Lock ordering rule (identity → membership) recorded in `acquire_org_membership_advisory_lock_tx` doc comment per plan D1.
- `record_started RETURNING started_at` follows existing `query_scalar` patterns in relay-db; macro-free file confirmed in session summary.
- `pr_metrics_rollup` sqlx deletion verified against `crates/relay-db/src/repos/pr_metrics_rollup.rs` in the session summary: current code uses runtime `format!`/`sqlx::query_as`, no macro, no current entry under the deleted hash.

## Production Deploy Safety

Stacked PR targeting `feat/rl301` (epic branch); does not merge to main until the epic closes. Tier 3: paddock must pass and report-reviewer + human `/discuss` approvals must be recorded before final commit, push, and PR.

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

Not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` (master plan doc; untracked in this worktree; left unstaged per session summary).

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0001-fmt-check-20260714T202611Z-9e4b`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed; cache regenerated; 3 entries added, 3 removed (`0001-sqlx-prepare-20260714T202618Z-b3a7`)
- `cargo test -p relay-db --features integration` — passed; 143 passed, 0 failed; includes all 5 tests in `org_membership_snapshot_race_integration_tests.rs` and the updated reconciliation suite (`0001-integration-db-20260714T202704Z-4c19`)
- `cargo test -p relay-api --features integration` — passed; 127 passed, 0 failed (`0001-integration-api-20260714T203122Z-d582`)
- `cargo test -p relay-worker --features integration` — passed; 41 passed, 0 failed (`0001-integration-worker-20260714T203419Z-71fa`)
- `git diff --check` — passed, exit 0, clean (`0001-git-diff-check-20260714T203633Z-2c8e`)
- `git diff --cached --check` — passed, exit 0, clean after staging (`0001-git-cached-check-20260714T204101Z-f6d3`)

**Paddock (Tier 3 gate — OPEN):** 6 attempts, all failed with environmental causes; no seam code reached in any run:

| run-id | failure cause | seam code reached? |
|--------|--------------|-------------------|
| `20260714-194512-083-a71f` | OS SIGKILL (disk exhaustion, data volume 98%) during DB reset | No |
| `20260714-201207-419-58c3` | Readiness timeout 180s, cold-compile; no steps executed | No |
| `20260714-201355-662-e90a` | Readiness timeout 180s, cold-compile; no steps executed | No |
| `20260714-203841-127-3b6d` | Steps 0-2 passed; indefinite stall on GitHub 2FA/passkey dialog | No |
| `20260714-210904-548-77b2` | Progressed to GitHub login form; provider stream timeout | No |
| `20260714-232217-905-e4c8` | `rustfs-dev-init.sh` timed out waiting for storage service at 127.0.0.1:9000; API never started; no steps executed | No |

Coordinator and user agreed after the sixth failure to proceed to reporting with paddock as an open gap. This gap must be resolved before the human `/discuss` pre-commit gate.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Paddock Tier 3 e2e gate not cleared before commit | Staging receives untested auth/org-sync e2e path | Agent must confirm with user | **Open** — no passing run; must be addressed at human gate |
| Three out-of-plan files in staged set | Seam boundary wider than approved | Agent must confirm with user | **Open** — functionally required; reviewer should confirm acceptability |
| `pr_metrics_rollup` sqlx entry deleted by `cargo sqlx prepare` | Loss of cached query for out-of-scope rollup query | Agent may decide | Addressed — confirmed stale; current code uses runtime-built query; no static macro; correct deletion |

All plan D1–D6 risk rows per plan — addressed as stated.

## Manual Review Guide

**Read closely:**
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — the EXISTS check predicate (`removed_at >= snapshot_started_at`); confirm `>=` is the correct boundary (not `>`), and that the fn delegates to the unguarded upsert on pass and returns `false` on skip.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — key derivation and the identity→membership lock order doc comment; verify order is consistent at all call sites in the file.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — the `AND ou.updated_at < $3` predicate; confirm correct column (`updated_at`) and operator (`<`).
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — the `pg_locks` polling approach; the two genuine two-connection race tests (`concurrent_member_removed_is_not_resurrected_by_snapshot_upsert`, `snapshot_upsert_blocks_concurrent_removal_and_removal_wins`) depend on this handshake for determinism; confirm the 2-connection pool budget is honored.
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — the `RETURNING started_at` / `query_scalar` path; confirm `DateTime<Utc>` mapping is correct.

**Out-of-plan staged files — confirm scope acceptability:**
- `crates/relay-db/src/lib.rs` — single re-export line; confirm it is the minimal change required.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — 6-line diff; verify only call-site threading with no logic changes.
- `agent-tests/github-oauth-canonical-only.test.toml` — 1-line diff; confirm the added flags are suppression-only and do not disable any test assertion.

**sqlx cache:**
- Confirm the 3 deleted entries are as described: 2 replaced by this seam's new query shapes + 1 stale `pr_metrics_rollup` entry whose SQL does not appear in the current source tree.

**Paddock gate:**
- A passing paddock run-id must be recorded before the human `/discuss` pre-commit gate is cleared.

## If Approved

- Proposed commit message:
  ```
  feat(relay-db): CH-001 advisory-lock + timestamp guards for snapshot races (RL-301)

  - pg_advisory_xact_lock per (org_id, user_id); identity→membership lock order (D1)
  - clock_timestamp() removal stamps under lock (D3)
  - bulk soft-remove snapshot_started_at timestamp guard (D4)
  - guarded upsert skips members removed after snapshot start; returns bool (D5)
  - sync_snapshot_member repo-owned pool op; both loops become thin callers (D6)
  - DB-clock snapshot_started_at via RETURNING started_at (D2)
  - 5 race integration tests + reconciliation suite update

  Closes CH-001. Part of RL-301 (feat/rl301).
  ```
- Next seam candidate: CH-002 (convergence test) or CH-003 (removed-count threading) per the RL-301 master plan; scope to be cut by the seam planner after paddock gate clears and this seam commits.
