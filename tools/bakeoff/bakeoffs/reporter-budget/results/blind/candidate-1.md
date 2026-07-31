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
description: "Reports the implemented CH-001 mechanism — per-member advisory locking, DB-clock timestamp guards, and the repo-owned snapshot-member pool op — and records that the Tier 3 e2e requirement was not met."
summary: "Snapshot membership sync is serialized and timestamp-guarded per plan D1-D6; the Rust verification gate passed and the Tier 3 paddock e2e gate did not."
key_points:
  - "Guarded upsert plus locked, clock_timestamp-stamped removal land in relay-db; both loops are thin callers of `sync_snapshot_member`."
  - "Six recorded paddock attempts all FAILED on environment/harness causes; no e2e evidence exists for this seam."
  - "Three files outside `expected_files` are staged, including an unrelated e2e harness flag line."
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
verification_summary: "fmt, sqlx prepare, all three integration suites, and both whitespace checks passed; the Tier 3 paddock e2e run FAILED on all six recorded attempts and remains an open gap."
followups:
  - "Re-run the Tier 3 paddock suite once the storage/disk/provider environment is stable."
  - "Stage or relocate the untracked master plan document."
next_seam: "CH-002 snapshot convergence test"
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 - Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

An org snapshot sync can no longer resurrect a membership that a concurrent
removal deleted while the snapshot was running — removals and snapshot writes
now take turns per member, and a removal that happened after the snapshot
started always wins.

Divergence from plan: the mechanism is implemented per plan (D1-D6, no code
deviations); three files outside the plan's `expected_files` are staged — a
one-line module re-export, two worker test call sites, and one unrelated e2e
harness config line.

Verification: the full Rust gate passed — formatting, query-cache prepare,
all three integration suites (311 tests, 0 failed), and both whitespace
checks. The Tier 3 end-to-end requirement was **not** met: six recorded
paddock attempts all FAILED on disk exhaustion, cold-compile readiness
timeouts, a browser dialog stall, a provider stream timeout, and a storage
service that never came up. None of them reached this seam's code, so there
is no e2e evidence either way.

**Tier 3 — risky change now in the staged diff.** Post-action DB state of
`org_users` changes in three ways: soft-remove stamps `removed_at`/
`updated_at` with DB `clock_timestamp()` while holding a per-(org_id,
user_id) advisory lock; a snapshot upsert skips any membership whose
`removed_at` is at or after the snapshot start instead of reactivating it;
bulk soft-remove only touches rows with `updated_at <
snapshot_started_at`. Carried by the What Changed entries
`crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx`,
`:upsert_snapshot_membership_role_by_user_id_tx`,
`:soft_remove_memberships_absent_from`, and `:sync_snapshot_member`. Blast
radius: stored membership rows and their active/removed status during
onboarding and the scheduled worker sync; a user removed mid-snapshot stays
removed instead of reappearing. The webhook `member_added` path is
deliberately unguarded and still reactivates. `SnapshotInfo.snapshot_at` now
reports the DB-clock snapshot start (display-only). No schema migration, no
auth, billing, or Temporal change. Out of scope: CH-002, CH-003, #317
whole-loop dedup, CH-005/CH-006.

## What Changed

**Membership serialization and guards (CH-001)**

- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` — pub
  key derivation mirroring `identity.rs`, domain tag `b"org_membership\0"`;
  per plan D1.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx`
  — private helper taking `pg_advisory_xact_lock` via a runtime query; its
  doc comment states the identity → membership lock order; per plan D1.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new pub
  tx-level removal that acquires the lock and stamps timestamps with
  `clock_timestamp()`; per plan D3.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool
  function becomes a begin/tx/commit wrapper; signature unchanged; per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` —
  gains a `snapshot_started_at` parameter and an `AND ou.updated_at < $3`
  predicate; timestamp guard only, no per-row lock; per plan D4.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx`
  — new guarded upsert; an EXISTS check on `removed_at >= $3` returns `false`
  and skips a fresh removal, otherwise it delegates to the unguarded upsert;
  the webhook path stays on the unguarded method; per plan D5.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` (with
  `SnapshotMemberSyncInput`) — new repo-owned pool operation composing shadow
  upsert → display-name repair → guarded membership upsert in one
  transaction, repairing the pre-existing route-owned-tx boundary violation;
  per plan D6.
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` —
  now returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at`
  using a runtime `query_scalar`; the file is macro-free so there is no
  `.sqlx` impact; per plan D2.

**Loop callers**

- `crates/relay-api/src/routes/onboarding.rs` — the per-member route-owned
  transaction block is deleted and replaced by one `sync_snapshot_member`
  call; the returned bool splits `members_synced` from
  `members_skipped_fresh_removal`; the captured `snapshot_started_at` is
  threaded into the bulk soft-remove; `SnapshotInfo.snapshot_at` becomes the
  DB-clock start (accepted per plan D2); unused identity imports dropped.
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap;
  `SyncOrgMembersOutput` untouched and the skip count is tracing-only, per
  plan D5.

**Module surface — divergence**

- `crates/relay-db/src/lib.rs` — one added line re-exporting
  `SnapshotMemberSyncInput`. The file is not in the plan's `expected_files`;
  the loop callers do not compile without it.

**Tests**

- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs`
  (new) — the 5 tests named in the plan, plus
  `wait_for_membership_lock_waiter`, which polls `pg_locks` for an ungranted
  waiter on the exact advisory key through the lock-holder's own held
  connection to stay inside the 2-connection pool budget; per plan.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs`
  — `db_now` helper added and `snapshot_started_at` threaded through all 7
  existing call sites; existing assertions unchanged; adds
  `soft_remove_skips_membership_updated_after_snapshot_started`; per plan.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs`
  — 2 call sites take the new `_inner` timestamp parameter. Divergence: file
  not in `expected_files`; mechanical consequence of the loop signature.

**Query cache**

- `.sqlx/` — 3 entries added (the two new guarded query shapes and the
  changed bulk soft-remove) and 3 removed. Two removals are the pre-change
  versions of this seam's own queries. The third,
  `query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json`,
  caches a `pr_metrics_rollup` percentiles SELECT unrelated to this seam; see
  Risk Matrix.

**e2e harness config — divergence**

- `agent-tests/github-oauth-canonical-only.test.toml` — one line extends the
  Chrome launch flags with
  `--disable-blink-features=WebAuthenticationAPI` and
  `--disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI`
  to suppress the GitHub passkey/2FA dialog that stalled the e2e browser.
  Not in `expected_files`, unrelated to CH-001, no application code.

## Seam Boundary Check

- **Approved slice**: the complete CH-001 mechanism in relay-db, the
  repo-owned `sync_snapshot_member` boundary repair, timestamp threading in
  both loops, and the FR-2 regression tests.
- **Implemented slice**: inside that slice for all application code. Three
  staged files sit outside `expected_files`: `crates/relay-db/src/lib.rs`
  (compile-required re-export), the worker test file (mechanical call-site
  threading), and `agent-tests/github-oauth-canonical-only.test.toml`.
- **Checklist remainder**: none of CH-001 is deferred. CH-002, CH-003,
  CH-005, CH-006 and #317 remain untouched, and the webhook `member_added`
  path is deliberately unguarded per plan non-scope.
- **Overscope check**: Pass for the CH-001 mechanism. The harness flag line is
  separable and unrelated — it exists only to unblock the Tier 3 e2e run and
  is flagged for the approval decision rather than assumed accepted.

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove and reactivation semantics
  and post-action DB state of org membership.
- **Actual diff tier**: still Tier 3, unchanged category. No migration, no
  auth/session surface, no new external contract; no new tier-driving surface
  appeared during implementation.
- **Gate status**: plan gates (reviewer approval + human `/discuss`) were
  satisfied before implementation per plan. This report still requires
  report-reviewer approval plus human `/discuss` approval before the final
  commit and any publication.
- **Verification-policy deviation**: the plan's Tier 3 policy requires the
  paddock suite to run before staging. Staging completed at
  `0001-git-cached-check-20260714T204101Z-f6d3` and no paddock run in the
  evidence has passed, so that ordering requirement is unmet. The human gate
  is deciding on an incomplete Tier 3 verification set; the coordinator and
  user agreed after the sixth failure to report the e2e requirement as an
  open gap rather than keep retrying.
- **Risk alignment**: every plan risk row remains Addressed as planned; the
  open items below are new and none of them are self-approvable at Tier 3.

## Production Deploy Safety

Stacked PR into the epic branch `feat/rl301`; nothing reaches a deployable
branch from this seam alone. No migration, no config or feature-flag change
in application code, so the diff is deploy-order neutral — but the behavior
change is live the moment the epic merges, without an e2e signal behind it.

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

`docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` is untracked in
this worktree and was deliberately left unstaged.

## Verification Completed

Passed:

- `cargo fmt --check` — `0001-fmt-check-20260714T202611Z-9e4b`, exit 0, no
  output.
- `cargo sqlx prepare --workspace -- --tests --features integration` —
  `0001-sqlx-prepare-20260714T202618Z-b3a7`, cache regenerated, 3 entries
  added and 3 removed.
- `cargo test -p relay-db --features integration` —
  `0001-integration-db-20260714T202704Z-4c19`, 143 passed / 0 failed,
  including all 5 tests in
  `org_membership_snapshot_race_integration_tests.rs` and the updated
  reconciliation suite.
- `cargo test -p relay-api --features integration` —
  `0001-integration-api-20260714T203122Z-d582`, 127 passed / 0 failed.
- `cargo test -p relay-worker --features integration` —
  `0001-integration-worker-20260714T203419Z-71fa`, 41 passed / 0 failed.
- `git diff --check` — `0001-git-diff-check-20260714T203633Z-2c8e`, exit 0,
  clean.
- `git diff --cached --check` — `0001-git-cached-check-20260714T204101Z-f6d3`,
  exit 0, clean, after staging.

Failed — Tier 3 e2e, `cd agent-tests && paddock test
github-oauth-canonical-only.test.toml`, six recorded attempts, none passed:

- `20260714-194512-083-a71f` — SIGKILL exit 137 during DB reset/compile; disk
  exhaustion (data volume 98%, 11Gi free); trace stops mid reset-db, no
  `report.md`.
- `20260714-201207-419-58c3` — 180s readiness timeout on a cold-cache
  relay-api compile; `report.md` Status FAILED, "No steps were executed".
- `20260714-201355-662-e90a` — same 180s cold-compile readiness timeout, "No
  steps were executed".
- `20260714-203841-127-3b6d` — steps 0-2 passed (startup, DB check, landing),
  then an indefinite stall on the GitHub 2FA/passkey dialog; killed, no
  finalized `report.md`.
- `20260714-210904-548-77b2` — after the Chrome-flag change it reached the
  GitHub login form, then `PROVIDER ERROR: provider stream error: Request
  timed out` from the harness automation provider.
- `20260714-232217-905-e4c8` — harness readiness timeout on
  `http://localhost:3001/health`; `rustfs-dev-init.sh` never saw the storage
  service at 127.0.0.1:9000, API never started, "No steps were executed".

An additional paddock attempt earlier that evening hit the same disk
exhaustion; it has no row in this seam's evidence, so no run-id is cited for
it.

Not covered:

- **End-to-end behavior of this seam — no evidence at all.** Every failure
  above is environmental or harness-level (disk, cold compile, browser
  dialog, automation provider, storage service). `org.rs`,
  `onboarding.rs`, and `sync_org_members.rs` never executed in any of the six
  runs, so the OAuth/onboarding flow has not been exercised against the
  guarded code. This is the Tier 3 verification requirement and it is unmet.
- **The harness flag change is unverified.** No paddock run has passed with
  the new Chrome flags, so their effect on the passkey dialog is unconfirmed;
  run `20260714-210904-548-77b2` got further but failed for an unrelated
  reason.
- **No cargo run post-dates the harness config edit.** All cargo runs
  finished by 20:34:19Z and the flag edit was made during the paddock window
  that began at 20:38:41Z. The edit touches no application code.
- No staging, paddock-passing, or production check was performed beyond the
  runs listed above.

## Risk Matrix

New or changed versus the plan's matrix. All plan rows remain Addressed as
written there.

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Tier 3 e2e never exercised the guarded code | An onboarding/OAuth-path regression in the new `sync_snapshot_member` flow ships unobserved | Agent must confirm with user | Open — six FAILED runs, all environmental, none reached this seam's code |
| Deleted `.sqlx` entry `query-7c31…a6c8` is still needed | An `SQLX_OFFLINE` build breaks on the `pr_metrics_rollup` percentiles query | Agent may decide | Addressed — the current `crates/relay-db/src/repos/pr_metrics_rollup.rs` builds that SQL at runtime with `format!` and `sqlx::query_as`, the cached text matches no file in the tree, and `cargo sqlx prepare --workspace` rewrites the whole cache (`0001-sqlx-prepare-20260714T202618Z-b3a7`) |
| Chrome WebAuthn suppression hides a real passkey flow | A passkey-dependent step silently stops being tested in the e2e suite | Agent must check instructions | Open — no passing run confirms the flags' effect, and the change was not in the approved plan |
| Master plan document untracked and unstaged | A reviewer on this branch cannot read the plan doc the seam cites | Agent may decide | Open — deliberately left unstaged |

## Manual Review Guide

**Read closely**

- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx`
  — the EXISTS predicate boundary. `removed_at >= $3` means a removal stamped
  exactly at the snapshot start is treated as fresh and skipped; confirm that
  inclusive edge is the intended tie-break.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` —
  strict `AND ou.updated_at < $3` with no per-row lock (plan D4). Check that
  any row touched by a concurrent write inside the window is correctly left
  alone rather than removed.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx`
  and `:sync_snapshot_member` — the doc comment declares identity → membership
  lock order; verify the composed pool op actually acquires in that order at
  every point where both are held.
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter`
  — polls `pg_locks` through the lock-holder's own connection to stay within
  the 2-connection budget. This handshake is what makes the two genuine race
  tests deterministic; a wrong key or predicate here would make them pass
  vacuously.
- `crates/relay-api/src/routes/onboarding.rs` — `SnapshotInfo.snapshot_at` is
  now the DB-clock snapshot start rather than an app-clock value (plan D2,
  display-only); confirm no consumer treats it as an app-side timestamp.

**Local verification**

- The Rust gate is already recorded; cite
  `0001-fmt-check-20260714T202611Z-9e4b`,
  `0001-sqlx-prepare-20260714T202618Z-b3a7`,
  `0001-integration-db-20260714T202704Z-4c19`,
  `0001-integration-api-20260714T203122Z-d582`,
  `0001-integration-worker-20260714T203419Z-71fa`,
  `0001-git-diff-check-20260714T203633Z-2c8e`, and
  `0001-git-cached-check-20260714T204101Z-f6d3` rather than re-deriving
  commands.
- The Tier 3 e2e evidence is the six FAILED runs listed under Verification
  Completed. Before re-running, confirm free space on the data volume and a
  warm build cache — four of the six failures were disk or cold-compile
  causes.

**Query-cache verification**

- Inspect the three deleted `.sqlx` entries in the staged diff. Two are the
  pre-change versions of this seam's queries; the third is the
  `pr_metrics_rollup` entry. Confirm independently that no macro-based call
  site needs it before approving the deletion.

## If Approved

- Proposed commit message:

```
feat(relay-db): guard snapshot membership sync against removal races

Serialize per-(org_id, user_id) membership writes with a
pg_advisory_xact_lock and stamp removals with clock_timestamp() under
that lock. Snapshot upserts now skip memberships removed at or after the
snapshot start, and bulk soft-remove is bounded by snapshot_started_at,
so a concurrent removal is no longer resurrected. Both loops become thin
callers of the repo-owned OrgRepo::sync_snapshot_member pool operation,
repairing the route-owned-transaction boundary violation. The webhook
member_added path stays unguarded and continues to reactivate.

Adds 5 race regression tests, including two genuine two-connection races
with a deterministic pg_locks waiter handshake.

Tier 3 e2e (paddock github-oauth-canonical-only) did not pass; six
attempts failed on environment and harness causes without reaching this
code.

Issue: RL-301
Checklist: CH-001
Refs: #310
```

- Next seam candidate: CH-002 — the snapshot convergence test, which builds
  directly on the guarded upsert and the race-test helpers landed here.
