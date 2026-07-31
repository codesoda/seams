---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the implemented diff changes soft-remove and reactivation semantics and the post-action DB state of org membership."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Branch from `feat/rl301` (epic branch); PR targets `feat/rl301`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md
description: "Reports the implemented CH-001 snapshot race mechanism: per-membership advisory lock, DB-clock timestamp guards on removal and snapshot upsert, the repo-owned `sync_snapshot_member` pool op that makes both sync loops thin callers, and the FR-2 race regression tests. Also records the open Tier 3 e2e gap and three staged files outside `expected_files`."
summary: "CH-001 race guards implemented per plan D1-D6 with all unit/integration verification passing; the Tier 3 paddock e2e never completed a run and remains an open gap."
key_points:
  - "Guarded removal + guarded snapshot upsert land behind repo-owned `OrgRepo::sync_snapshot_member`; both loops are now thin callers."
  - "All seven Rust/git verification commands passed; six paddock e2e attempts failed on infrastructure and harness faults, none reaching this seam's code."
  - "Three staged files sit outside `expected_files`, including an `agent-tests/` harness-flag edit no passing run exercises."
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
verification_summary: "fmt, sqlx prepare, relay-db/relay-api/relay-worker integration suites, and both git diff checks passed (7 runs); the Tier 3 paddock e2e failed in all 6 recorded attempts and did not execute this seam's code."
followups:
  - "Tier 3 e2e (`github-oauth-canonical-only.test.toml`) still owes a passing run."
  - "Decide whether the `agent-tests/` Chrome-flag edit belongs in this seam or a separate harness seam."
next_seam: "CH-002 convergence test"
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 - Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

Concurrent org-member removals and snapshot syncs can no longer resurrect a
member who was just removed: removal and snapshot writes now serialize per
member, and a snapshot only revives a membership that was removed before that
snapshot started.

Implemented per plan D1-D6, with three staged files outside the planned file
list: a one-line crate re-export needed to compile, two threaded call sites in
a worker test file, and an unrelated Chrome-launch-flag edit in the e2e harness
config made while debugging a stalled browser.

All seven planned Rust and git verification commands passed, including 143
relay-db integration tests covering the five new race tests. The Tier 3
end-to-end suite never completed: six recorded attempts all failed on disk
exhaustion, cold-compile timeouts, a GitHub 2FA dialog stall, a provider
timeout, and a storage-service timeout — none of them reaching this seam's
code. The Tier 3 e2e requirement is therefore **not met** and is carried into
this gate as an open gap.

**Tier 3 — risky change in the staged diff.** Post-action DB state of org
membership changes: `soft_remove_user_membership_tx` now stamps `removed_at` /
`updated_at` with `clock_timestamp()` while holding a per-(org_id, user_id)
advisory lock, and `upsert_snapshot_membership_role_by_user_id_tx` **skips**
(returns false, writes nothing) any membership whose `removed_at >= snapshot
start` instead of reactivating it. Carried by the `crates/relay-db/src/repos/org.rs`
entries under **DB membership concurrency mechanism**. Blast radius: a member
removed during an in-flight snapshot stays removed rather than reappearing; the
bulk reconciliation soft-remove now skips rows touched after the snapshot start;
`SnapshotInfo.snapshot_at` becomes the DB-clock snapshot start (display-only).
The webhook `member_added` path is deliberately out of scope and still
reactivates fresh removals. No schema migration, no auth, billing, Temporal, or
API-contract change.

## What Changed

**DB membership concurrency mechanism (CH-001)**

- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — derives the per-(org_id, user_id) key with the `b"org_membership\0"` domain tag, mirroring `identity.rs`; per plan D1.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — private helper taking `pg_advisory_xact_lock`; doc comment records the identity → membership lock order; per plan D1.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new public tx-scoped removal that acquires the lock then stamps timestamps with `clock_timestamp()`, closing the long-open-transaction micro-window; per plan D3.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool function becomes a begin/tx/commit wrapper; public signature unchanged.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains a `snapshot_started_at` parameter and the `AND ou.updated_at < $3` predicate; timestamp guard only, no per-row lock; per plan D4.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — new guarded upsert returning `bool`; an EXISTS check on `removed_at >= $3` short-circuits to `false` (skip), otherwise it delegates to the existing unguarded upsert, which the webhook path keeps using; per plan D5.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` + `SnapshotMemberSyncInput` — new pool-level op composing begin → shadow upsert → display-name repair → guarded membership upsert → commit; this is the boundary repair from D6, folded in rather than deferred.

**Snapshot state**

- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — now returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` on a runtime `query_scalar`, making the DB clock the single source of snapshot start; per plan D2. Macro-free file, so no `.sqlx` impact.

**Crate exports (divergence — outside `expected_files`)**

- `crates/relay-db/src/lib.rs` — one-line re-export of `SnapshotMemberSyncInput`, required for the loop callers to compile. Not listed in the plan's `expected_files`; no behavior.

**Sync loop callers**

- `crates/relay-api/src/routes/onboarding.rs` — captures `snapshot_started_at` from `record_started`, deletes the route-owned per-member transaction block in favor of one `sync_snapshot_member` call, splits `members_synced` / `members_skipped_fresh_removal` on the returned bool, threads the timestamp into the bulk soft-remove, and drops now-unused identity imports; per plan D6. `SnapshotInfo.snapshot_at` is now the DB-clock start (display-only, accepted in D2).
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap; `SyncOrgMembersOutput` left untouched and the skip count is tracing-only, per plan D5.

**Tests**

- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` — new file with the five planned tests, per plan.
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — polls `pg_locks` for an ungranted waiter on the exact advisory key through the lock holder's own connection, keeping the two-connection race tests within the pool budget; this is the determinism mechanism the plan's flakiness risk called for.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` — adds a `db_now` helper, threads `snapshot_started_at` through the 7 existing call sites with assertions unchanged, and adds `soft_remove_skips_membership_updated_after_snapshot_started`; per plan.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` — threads the new `_inner` timestamp parameter through 2 call sites. Outside `expected_files`; mechanical, no assertion changes.

**Query cache**

- `.sqlx/` — 3 entries added (the two new guarded query shapes plus the changed bulk soft-remove) and 3 removed. Two removals are the pre-change versions of this seam's own queries. The third, `query-7c31f5a9…4a6c8.json`, caches a `pr_metrics_rollup` cycle-time-percentiles SELECT unrelated to this seam; it was investigated and the deletion kept staged — see **Risk Matrix**.

**Test harness config (divergence — outside `expected_files`)**

- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags extended with `--disable-blink-features=WebAuthenticationAPI` and `--disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI` to suppress a GitHub passkey/2FA dialog that stalled the e2e browser. Harness config only, no application code. It was made mid-seam while debugging e2e failures, is outside the approved file list, and **no passing run exercises it** — see **Seam Boundary Check**.

## Seam Boundary Check

- **Approved slice**: the complete CH-001 mechanism — lock helpers, guarded removal, guarded snapshot upsert, the repo-owned `sync_snapshot_member` wrapper with both loops as thin callers, timestamp threading, and the FR-2 regression tests. Single commit.
- **Implemented slice**: the mechanism is inside the slice with no code deviations from the plan's Proposed Code Changes. Three staged files fall outside `expected_files`: `crates/relay-db/src/lib.rs` (one-line re-export, compile-required), `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` (2 threaded call sites, mechanical), and `agent-tests/github-oauth-canonical-only.test.toml` (harness flags).
- **Checklist remainder**: CH-002 convergence test, CH-003 removed-count threading, #317 whole-loop dedup, webhook `member_added` guarding, CH-005 and CH-006 all remain out of this seam per plan Non-scope.
- **Overscope check**: `Pass` for the first two — both are compile/callsite consequences of in-scope signature changes. **Not a pass** for `agent-tests/github-oauth-canonical-only.test.toml`: it is separable from CH-001, unrelated to org membership, and was produced by debugging rather than by the plan. Recommendation: split it into its own harness change, or have the human gate accept it explicitly on the record.
- `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` is untracked in this worktree and was deliberately left unstaged.

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove and reactivation semantics / post-action DB state of org membership.
- **Actual diff tier**: still Tier 3, same category. No new tier-driving surface: no migration, no auth or session change, no API contract change, no billing or Temporal surface. The one public-signature change (`record_started`) is internal to relay-db callers.
- **Gate status**: plan gates (reviewer approval plus human `/discuss`) were satisfied before implementation per plan. This report still requires report-reviewer approval plus human `/discuss` approval before the final commit and any publication. The Tier 3 Verification Policy additionally requires the paddock e2e to run **before staging**; that requirement is unmet — the suite never produced a passing run, and staging (`0001-git-cached-check-20260714T204101Z-f6d3`) proceeded ahead of the later attempts. The coordinator and user jointly decided after the sixth failure to report the e2e as an open gap rather than retry further; that decision needs confirmation at this gate.
- **Risk alignment**: every risk in the plan matrix remains Addressed by the mechanism as planned. The residual risk is entirely in the unmet e2e coverage and the two out-of-scope staged files, both listed below.

## Production Deploy Safety

Stacked PR into the `feat/rl301` epic branch, not into a deploy branch; nothing here reaches production until the epic branch merges, and the change carries no migration or config rollout step.

## Staged Files

- `crates/relay-db/src/repos/org.rs`
- `crates/relay-db/src/repos/org_member_snapshot_state.rs`
- `crates/relay-db/src/lib.rs`
- `crates/relay-api/src/routes/onboarding.rs`
- `crates/relay-worker/src/core/sync_org_members.rs`
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs`
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs`
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs`
- `agent-tests/github-oauth-canonical-only.test.toml`
- `.sqlx/query-3f8a1c62de5b9047a1f3c8e2b6d4905712fe8a3c5b7d90e1246a8c3f5e7b9d02.json` (new)
- `.sqlx/query-91d4e7b2a86f3c50d9e1b47a2c6f8035e7a9d1c4b62f80a3d5c7e91b4f6a8203.json` (new)
- `.sqlx/query-c25b8e91f47a3d60b8c2e5f91a37d04682b5c8e1f4a7d902c5e8b1f4a7d035e6.json` (new)
- `.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json` (deleted)
- `.sqlx/query-4e8b2d6f9a1c35e7b9d24f6a8c1e35d7f9a2b4c6e8d13f57a9c2e4b6d8f1a305.json` (deleted)
- `.sqlx/query-a97c3e51b8d2f460a8c3e5b7d92f14a6c8e0b3d5f7a92c4e6b8d0f2a41c63e85.json` (deleted)

Not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` (untracked master plan doc).

## Verification Completed

Passing runs:

- `cargo fmt --check` — passed, exit 0, no output (`0001-fmt-check-20260714T202611Z-9e4b`).
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed; cache regenerated, 3 entries added and 3 removed (`0001-sqlx-prepare-20260714T202618Z-b3a7`).
- `cargo test -p relay-db --features integration` — passed, 143 passed / 0 failed, including all 5 tests in `org_membership_snapshot_race_integration_tests.rs` and the updated reconciliation suite (`0001-integration-db-20260714T202704Z-4c19`).
- `cargo test -p relay-api --features integration` — passed, 127 passed / 0 failed (`0001-integration-api-20260714T203122Z-d582`).
- `cargo test -p relay-worker --features integration` — passed, 41 passed / 0 failed (`0001-integration-worker-20260714T203419Z-71fa`).
- `git diff --check` — passed, exit 0, clean (`0001-git-diff-check-20260714T203633Z-2c8e`).
- `git diff --cached --check` — passed, exit 0, clean after staging (`0001-git-cached-check-20260714T204101Z-f6d3`).

Failed runs — Tier 3 e2e, `cd agent-tests && paddock test github-oauth-canonical-only.test.toml`:

- `20260714-194512-083-a71f` — SIGKILL exit 137 during DB reset; disk exhaustion (data volume 98%, 11Gi free); trace stops mid reset-db, no `report.md`.
- `20260714-201207-419-58c3` — 180s readiness timeout on cold-cache relay-api compile; `report.md` Status FAILED, "No steps were executed".
- `20260714-201355-662-e90a` — same 180s cold-compile readiness timeout; "No steps were executed".
- `20260714-203841-127-3b6d` — steps 0-2 passed (startup, DB check, landing), then indefinite stall on the GitHub 2FA/passkey dialog; killed, no `report.md` finalized.
- `20260714-210904-548-77b2` — after the Chrome-flag change, reached the GitHub login form, then `PROVIDER ERROR: provider stream error: Request timed out` from the harness automation provider.
- `20260714-232217-905-e4c8` — harness readiness timeout on `http://localhost:3001/health`; `rustfs-dev-init.sh` never saw the storage service at 127.0.0.1:9000, API never started; "No steps were executed".

Not covered:

- **The Tier 3 e2e requirement is not met.** No paddock run passed. Every failure was infrastructure or harness (disk, cold compile, browser dialog, provider stream, storage readiness); none executed `org.rs`, `onboarding.rs`, or `sync_org_members.rs`, so no e2e run exercised any code this seam touches — and equally, no e2e evidence exists that the OAuth/onboarding flow still works end to end after the loop rewrite. The session log also references an earlier attempt that evening with the same disk-exhaustion cause; it has no row in the run table and is not cited as evidence here.
- The `agent-tests/github-oauth-canonical-only.test.toml` edit is not covered by any run in the table. `git diff --cached --check` ran at 20:41:01Z, before that file was edited (its effect first appears in the 21:09 attempt), and the flag change has never been validated by a passing e2e run.
- Nothing verified the `pr_metrics_rollup` percentiles query at runtime; the evidence that its deleted `.sqlx` entry is safe is the whole-workspace regeneration in `0001-sqlx-prepare-20260714T202618Z-b3a7` plus the code reading below, not an executed query.
- The genuine two-connection race behavior is covered by the relay-db integration run only; there is no load or soak evidence.

## Risk Matrix

Plan matrix rows are unchanged and remain Addressed. New or changed risks:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Tier 3 e2e never passed for this seam | A regression in the onboarding/OAuth loop rewrite ships unseen by any end-to-end check | Agent must confirm with user | **Open** — 6 recorded failures, all infrastructure/harness, none reaching this seam's code; coordinator and user elected to report rather than retry |
| Unrelated `.sqlx` entry `query-7c31f5a9…4a6c8.json` deleted | Offline builds break if that query is still macro-checked | Agent may decide | Addressed — `crates/relay-db/src/repos/pr_metrics_rollup.rs` (~405-460) builds that SQL at runtime with `format!` and executes it via `sqlx::query_as`, the cached text is a pre-refactor variant present in no current source file, and `cargo sqlx prepare --workspace` rewrote the whole cache (`0001-sqlx-prepare-20260714T202618Z-b3a7`) |
| Harness config edited inside an implementation seam | E2E flag drift lands unreviewed and unexercised, outside the approved file set | Agent must confirm with user | **Open** — `agent-tests/github-oauth-canonical-only.test.toml` is staged, outside `expected_files`, and unverified by any passing run |
| Suppressing WebAuthn/passkey flags in the e2e harness | The e2e suite stops covering the passkey path it previously attempted | Agent must confirm with user | **Open** — behavioral scope reduction of the harness, not of the product |

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx` — the EXISTS guard on `removed_at >= $3` and its `false` return; this is the clause that decides resurrect vs. skip, and the webhook path must *not* reach it.
  - `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` — confirm every call site that holds both locks takes identity before membership; this ordering is the only thing preventing deadlock.
  - `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — that stamping uses `clock_timestamp()` and not `NOW()`; `NOW()` would silently reopen the micro-window D3 closes.
  - `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter` — the `pg_locks` handshake polls through the lock holder's own connection; check the two-connection budget assumption still holds if the pool config changes.
  - `crates/relay-api/src/routes/onboarding.rs` — `SnapshotInfo.snapshot_at` now carries the DB-clock snapshot start; confirm no consumer treats it as anything but display.
- **Local verification**
  - The Rust and git evidence is recorded; re-derive from the run-ids above rather than composing equivalent commands — `0001-integration-db-20260714T202704Z-4c19` is the run that covers the five race tests.
  - The only outstanding verification is the Tier 3 e2e (`cd agent-tests && paddock test github-oauth-canonical-only.test.toml`), which has no passing run. Reviewing it needs a host with free disk on the data volume, a warm build cache, and the storage service reachable at 127.0.0.1:9000 — the three distinct causes behind the recorded failures.
- **Database verification**
  - On a live DB, hold `soft_remove_user_membership_tx` open in one session and confirm a concurrent snapshot upsert for the same `(org_id, user_id)` blocks in `pg_locks` on the membership advisory key rather than proceeding.

## If Approved

- Proposed commit message:

```
feat(relay-db): guard snapshot membership writes against removal races (#310)

Serialize per-(org_id, user_id) membership writes with a pg_advisory_xact_lock
and add DB-clock timestamp guards so an in-flight snapshot cannot resurrect a
membership removed after the snapshot started. Move the per-member transaction
behind repo-owned OrgRepo::sync_snapshot_member, making the API onboarding loop
and the worker scheduled loop thin callers. Adds 6 integration tests including
two genuine two-connection races.

Tier 3 e2e (paddock github-oauth-canonical-only) did not complete; carried as an
open gap.

Refs RL-301, CH-001
```

- Next seam candidate: CH-002 convergence test, on the same epic branch and stacked on this PR.
