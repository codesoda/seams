---
artifact: seam_report
issue: RL-301
seam_id: "0001"
title: "Advisory-lock + timestamp guards for snapshot membership races (#310)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** — the implemented diff changes soft-remove and reactivation semantics and the post-action DB state of org membership."
checklist_ids: ["CH-001"]
branch: "feat/rl301-ch-001-snapshot-race-guards"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Branch from `feat/rl301` (epic branch); PR targets `feat/rl301`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0001-CH-001-snapshot-race-guards-plan.md
description: "Reports the implemented CH-001 mechanism: per-member advisory locking, DB-clock snapshot timestamps, timestamp-guarded removal and snapshot upsert, the repo-owned `sync_snapshot_member` pool operation both sync loops now call, and the race regression tests. Also records three files touched outside `expected_files` and the Tier 3 e2e requirement that never passed."
summary: "CH-001 snapshot race guards implemented per plan D1-D6 with all seven local verification runs green and the Tier 3 e2e suite unpassed after six recorded failed attempts."
key_points:
  - "Snapshot upsert now refuses to reactivate a membership removed after the snapshot's DB-clock start; webhook path stays unguarded per D5."
  - "Tier 3 e2e gate is an open gap: six recorded paddock runs failed, none reaching this seam's code."
  - "Three files outside `expected_files` are staged, including an unrelated `.sqlx` cache entry deleted by workspace-wide prepare."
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
verification_summary: "7 of 8 planned commands passed (fmt, sqlx prepare, three integration suites, both git diff checks); the Tier 3 paddock e2e suite failed on all six recorded attempts and did not pass before staging."
followups:
  - "Run the Tier 3 e2e suite `github-oauth-canonical-only.test.toml` to completion on a host with free disk, a warm build cache, and a reachable storage service."
  - "Confirm the deleted `pr_metrics_rollup` `.sqlx` entry is genuinely orphaned before merge."
  - "Track and commit the untracked master plan document `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`."
next_seam: "CH-002 convergence test"
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 - Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Org member sync no longer resurrects a person who was removed from an
organization while a membership sync was running. Two removal paths and the
snapshot write are now serialized per member, and a snapshot write that arrives
after someone's removal is skipped instead of reactivating them. Implemented per
plan, with three files touched beyond the planned set and one unrelated cached
query entry deleted by the workspace-wide query-cache regeneration.
Verification: every local check passed — formatting, query-cache prepare, all
three integration suites, and both whitespace checks. The Tier 3 end-to-end
browser suite did **not** pass; six recorded attempts all failed on
infrastructure, so its coverage is an open gap and the seam was staged without
it.

**Tier 3 — risky change in the reviewed diff.** The diff changes stored
membership state: a snapshot-sourced membership upsert whose row was soft-removed
at or after the snapshot's start timestamp is now skipped, so `removed_at` stays
set where it previously would have been cleared and the role re-applied
(`crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx`,
returning `false` for the skip). Removal timestamps are now stamped with
`clock_timestamp()` inside a per-`(org_id, user_id)` advisory lock
(`crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx`), and the bulk
soft-remove only touches rows older than the snapshot start
(`crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from`). Blast
radius: users removed mid-sync stay removed instead of flickering back; the
onboarding API response field `SnapshotInfo.snapshot_at` now reports the DB-clock
snapshot start rather than an app clock, display-only. Out of scope: the webhook
`member_added` path still reactivates fresh removals by design (D5), and no
schema migration is in this diff.

## What Changed

**Concurrency and removal semantics — CH-001**

- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` and
  `:acquire_org_membership_advisory_lock_tx` — per-`(org_id, user_id)`
  `pg_advisory_xact_lock` with the `identity.rs` key derivation, per plan D1. The
  private helper's doc comment records the identity → membership lock order.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new public
  tx-level removal that takes the lock and stamps with `clock_timestamp()`, per
  plan D3. The pool-level `soft_remove_user_membership` becomes a
  begin/tx/commit wrapper; its signature is unchanged.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains
  the `snapshot_started_at` parameter and the `AND ou.updated_at < $3` predicate,
  timestamp guard only and no per-row lock, per plan D4.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx`
  — new guarded upsert with an `EXISTS` check on `removed_at >= $3`; returns
  `bool`, delegates to the unguarded upsert when the guard passes, per plan D5.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` plus
  `SnapshotMemberSyncInput` — new repo-owned pool operation composing shadow
  upsert, display-name repair, and guarded membership upsert in one transaction,
  per plan D6. This is the boundary repair for the route-owned transaction
  called out in the plan against `docs/dev/architecture.md`.

**Snapshot timestamps — CH-001**

- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — now
  returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at`, per plan
  D2. Macro-free runtime `query_scalar`, so no `.sqlx` entry.

**Callers — CH-001**

- `crates/relay-api/src/routes/onboarding.rs` — per-member route-owned
  transaction block deleted; the loop is now a thin `sync_snapshot_member`
  caller. Splits its counters into `members_synced` and
  `members_skipped_fresh_removal` on the returned bool, threads the snapshot
  timestamp into the bulk soft-remove, and drops now-unused identity imports.
  `SnapshotInfo.snapshot_at` becomes the DB-clock start, per plan D2.
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap.
  `SyncOrgMembersOutput` is unchanged and the skip count is tracing-only, per
  plan D5.

**Crate surface — deviation**

- `crates/relay-db/src/lib.rs` — one line re-exporting
  `SnapshotMemberSyncInput`. Not in the plan's `expected_files`; required for the
  loop callers to compile. No other export changed.

**Tests — CH-001**

- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs` (new,
  +412) — the 5 tests named in the plan, plus
  `wait_for_membership_lock_waiter`, which polls `pg_locks` for an ungranted
  waiter on the exact advisory key through the lock holder's own connection to
  stay inside the 2-connection pool budget.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` —
  `db_now` helper, `snapshot_started_at` threaded through all 7 existing call
  sites, existing assertions unchanged, plus the planned new test
  `soft_remove_skips_membership_updated_after_snapshot_started`.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` —
  threads the new `_inner` timestamp parameter through 2 call sites. Not in the
  plan's `expected_files`; mechanical compile fix for the worker signature
  change.

**Query cache and harness config — deviations**

- `.sqlx/` — 3 entries added (the two new guarded shapes and the changed bulk
  soft-remove) and 3 deleted. Two deletions are the pre-change versions of this
  seam's own queries. The third,
  `query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json`,
  caches a `pr_metrics_rollup` cycle-time-percentiles SELECT unrelated to this
  seam. Its cached SQL is a pre-refactor form with an inline `merged_prs` CTE;
  `crates/relay-db/src/repos/pr_metrics_rollup.rs` (~405-460) now builds that
  query with `format!` and runs it through `sqlx::query_as`, so no source file
  or current cache entry carries that text. `cargo sqlx prepare --workspace`
  rewrites the whole cache, which explains the sweep. The deletion is staged.
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags
  extended with `--disable-blink-features=WebAuthenticationAPI` and
  `--disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI` to
  get past a GitHub passkey/2FA dialog that stalled the e2e browser. Harness
  config only; not in the plan's `expected_files`; no application code involved.

## Seam Boundary Check

- **Approved slice**: the complete CH-001 mechanism — lock helpers, guarded
  removal, guarded snapshot upsert, the repo-owned `sync_snapshot_member` wrapper
  with the boundary repair folded in, timestamp threading in both loops, and the
  FR-2 regression tests.
- **Implemented slice**: inside that slice. Every non-test source change is one
  of D1-D6 or a compile consequence of one.
- **Checklist remainder**: none for CH-001 in the plan's framing. Non-scope items
  stay untouched — CH-002 convergence test, CH-003 removed-count threading, #317
  whole-loop dedup, webhook `member_added` guarding, CH-005/CH-006.
- **Overscope check**: `Pass` with three files outside `expected_files`, none
  separable: `crates/relay-db/src/lib.rs` (one re-export line),
  `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` (2
  call sites), and `agent-tests/github-oauth-canonical-only.test.toml` (browser
  flags added while trying to run the seam's own Tier 3 gate). The harness-config
  change is the one a reviewer may want split out; it carries no application
  behavior.

## Tier and Gate Check

- **Approved tier**: Tier 3 per **Approval Tiers** — changes soft-remove and
  reactivation semantics and post-action DB state of org membership.
- **Actual diff tier**: still Tier 3, same category. No new tier-driving surface:
  no migration, no auth or billing change, no webhook behavior change, no
  Temporal surface. The one user-visible field shift
  (`SnapshotInfo.snapshot_at` source) was accepted in plan D2.
- **Gate status**: plan-side reviewer plus `/discuss` human approval were the
  pre-implementation gates. This report still requires report-reviewer approval
  and `/discuss` human approval before the final commit and any publication. One
  **Verification Policy** requirement is unmet: the Tier 3 paddock run was
  specified before staging and never passed, so the human gate is being asked to
  accept a known verification gap, not a clean run.
- **Risk alignment**: the plan's six risk rows remain addressed by the
  implemented design decisions. The e2e gap is a new risk row below; it does not
  change the tier, it changes what evidence supports it.

## Grounding and Standards

- CH-001, `.sqlx` deletion triage: `crates/relay-db/src/repos/pr_metrics_rollup.rs`
  (~405-460) was read to confirm the deleted cache entry has no live caller. No
  standard governs an orphaned cache entry; best intent used: keep the deletion
  that `cargo sqlx prepare --workspace` produced, and flag it for human
  confirmation rather than hand-restoring a file the tool regenerates.
- All other grounding is per plan Discovery — `docs/dev/architecture.md` for the
  route-owned-tx boundary repair and `identity.rs` for lock-key derivation, both
  already cited there.

## Production Deploy Safety

Stacked seam per **Branching Strategy**: `feat/rl301-ch-001-snapshot-race-guards`
targets the epic branch `feat/rl301`, not `main`, so nothing here reaches
production on this merge. No migration and no schema change, so there is no
forward/backward compatibility step; advisory locks are transaction-scoped and
release on commit or abort. The behavior change is deploy-safe in isolation but
has not been exercised end to end — see the verification gap below.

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

Not staged: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` is
untracked in this worktree and was left unstaged, so the `plan_doc` path in front
matter does not resolve to a tracked file on this branch.

## Verification Completed

Passed:

- `cargo fmt --check` — passed, exit 0, no output. Run
  `0001-fmt-check-20260714T202611Z-9e4b`.
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed;
  cache regenerated with 3 entries added and 3 removed. Run
  `0001-sqlx-prepare-20260714T202618Z-b3a7`.
- `cargo test -p relay-db --features integration` — 143 passed, 0 failed;
  includes all 5 tests in
  `org_membership_snapshot_race_integration_tests.rs` and the updated
  reconciliation suite. Run `0001-integration-db-20260714T202704Z-4c19`.
- `cargo test -p relay-api --features integration` — 127 passed, 0 failed. Run
  `0001-integration-api-20260714T203122Z-d582`.
- `cargo test -p relay-worker --features integration` — 41 passed, 0 failed. Run
  `0001-integration-worker-20260714T203419Z-71fa`.
- `git diff --check` — passed, exit 0, clean. Run
  `0001-git-diff-check-20260714T203633Z-2c8e`.
- `git diff --cached --check` — passed, exit 0, clean after staging. Run
  `0001-git-cached-check-20260714T204101Z-f6d3`.

Failed — Tier 3 e2e, `cd agent-tests && paddock test
github-oauth-canonical-only.test.toml`, six recorded attempts, none passing:

| run-id | failure |
|--------|---------|
| `20260714-194512-083-a71f` | SIGKILL exit 137 during DB reset; disk exhaustion, data volume 98% with 11Gi free; trace stops mid reset-db, no `report.md` |
| `20260714-201207-419-58c3` | 180s readiness timeout on cold-cache `relay-api` compile; `report.md`: Status FAILED, "No steps were executed" |
| `20260714-201355-662-e90a` | 180s readiness timeout, same cold-compile cause; "No steps were executed" |
| `20260714-203841-127-3b6d` | steps 0-2 passed (startup, DB check, landing), then indefinite stall on the GitHub 2FA/passkey dialog; killed, no finalized `report.md` |
| `20260714-210904-548-77b2` | after the Chrome-flag fix, reached the GitHub login form, then `PROVIDER ERROR: provider stream error: Request timed out` in the harness automation provider |
| `20260714-232217-905-e4c8` | harness readiness timeout on `http://localhost:3001/health`; `rustfs-dev-init.sh` timed out waiting for the storage service at `127.0.0.1:9000`; API never started; "No steps were executed" |

**Not covered.** The Tier 3 end-to-end requirement in the plan's Verification
Policy is unmet. No paddock run reached this seam's code: `org.rs`,
`onboarding.rs`, and `sync_org_members.rs` never executed in any of the six
failing runs. Every failure is environmental — disk, cold compile, browser
dialog, automation provider, storage service — and none is evidence that the
seam works or that it does not. The plan required this run *before* staging;
staging proceeded without it. The session summary also reports one earlier
attempt that evening with the same disk-exhaustion failure; no row for it exists
in the run table, so it is not cited here as evidence. 47GB was freed from an
unrelated stale `target/` after the first failure, and the disk cause did not
recur. The coordinator and the user jointly decided after the sixth failure to
report with the e2e requirement open rather than retry indefinitely.

Also not covered: the two-connection race tests exercise the advisory lock under
PostgreSQL, but no verification exercised the identity → membership lock order
across both subsystems holding both locks; the ordering rule is enforced by
convention and the doc comment on
`crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx` only.

## Risk Matrix

New or changed versus the plan's matrix; the plan's six rows remain Addressed.

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Tier 3 e2e suite never passed for this seam | An OAuth/onboarding regression in the guarded path ships unseen; the Tier 3 verification gate rests on integration tests only | Agent must ask user what to do | Open — six recorded failures, all environmental, decision to proceed made jointly with the user |
| `pr_metrics_rollup` `.sqlx` entry deleted by workspace-wide prepare | If some path still needs that cached shape, offline builds of an unrelated module break | Agent must confirm with user | Open — investigated, no live caller found, deletion kept staged |
| Chrome WebAuthn/dialog-suppression flags in the e2e harness | The e2e suite stops covering passkey and WebAuthn behavior, hiding a future auth-dialog regression | Agent may decide | Open — workaround retained; no owner assigned |
| `plan_doc` untracked and unstaged | The approved plan document is absent from the branch, so reviewers cannot open the cited rationale from the repo | Agent must confirm with user | Open — left unstaged deliberately |

## Deferred Cleanup

- `agent-tests/github-oauth-canonical-only.test.toml` — the two Chrome flags are
  a workaround for a GitHub passkey/2FA dialog, not a wanted permanent setting.
  No checklist item owns their removal and no `// TODO @agent:` marker was added,
  because the file is harness config rather than code. Assign an owner at review
  or accept it as permanent.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx`
    — the `EXISTS` guard's boundary condition. `removed_at >= $3` makes a removal
    stamped exactly at the snapshot start win; confirm that is the intended tie
    break.
  - `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — the
    bulk path takes the timestamp guard but no lock (D4). Check the strict
    `<` here against the `>=` in the guarded upsert.
  - `crates/relay-db/src/repos/org.rs:sync_snapshot_member` — transaction scope
    and the order of shadow upsert, display-name repair, and guarded membership
    upsert, since the advisory lock is transaction-scoped and released at commit.
  - `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter`
    — the `pg_locks` handshake polls through the lock holder's own connection to
    stay within a 2-connection pool. That is the seam's only defense against
    race-test flakiness.
  - `crates/relay-api/src/routes/onboarding.rs` — the `SnapshotInfo.snapshot_at`
    value now comes from the DB clock; confirm no consumer treats it as an app
    timestamp.
- **Local verification**
  - The seven passing runs above cover fmt, query-cache prepare, all three
    integration suites, and both whitespace checks; cite those run-ids rather
    than re-deriving commands.
  - The one check worth re-running is the Tier 3 e2e suite, which has no passing
    run. It needs a host with free disk, a warm build cache, and a reachable
    storage service on `127.0.0.1:9000`.
- **Database verification**
  - Against a test DB, confirm a membership soft-removed after a recorded
    snapshot start keeps its `removed_at` after a snapshot upsert for the same
    `(org_id, user_id)`, and that the same upsert through the webhook
    `member_added` path still clears it.

## If Approved

- Proposed commit message:

  ```
  feat(relay-db): guard snapshot membership sync against removal races (RL-301, CH-001)

  Serialize per-(org_id, user_id) membership writes with a transaction-scoped
  advisory lock, stamp removals with clock_timestamp() under that lock, and
  skip snapshot upserts for memberships removed at or after the snapshot's
  DB-clock start. Move the per-member transaction behind the repo-owned
  OrgRepo::sync_snapshot_member pool operation so the onboarding route and the
  worker loop become thin callers. Adds 5 race regression tests.

  The Tier 3 e2e suite did not pass; six attempts failed on environment
  issues and none reached this code.
  ```

- Next seam candidate: CH-002 convergence test. Likely scope is the
  full-reconciliation convergence assertion over the guarded loop, reusing the
  `db_now` and lock-waiter helpers this seam added. Clearing the open e2e gap
  should be sequenced before or alongside it.
