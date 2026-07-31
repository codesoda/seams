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
description: "Reports the implemented CH-001 mechanism — per-(org_id, user_id) advisory locks, DB-clock snapshot timestamps, and guarded removal/upsert paths in relay-db, wrapped in a repo-owned pool operation that both sync loops now call — and records that the Tier 3 e2e gate did not pass."
summary: "CH-001 snapshot race guards implemented per plan; unit/integration verification passed, the required Tier 3 paddock e2e run did not."
key_points:
  - "Guarded removal + guarded snapshot upsert land behind `OrgRepo::sync_snapshot_member`; both loops are thin callers."
  - "All seven non-e2e verification runs passed; all six recorded paddock e2e runs FAILED on environment/harness causes, so the Tier 3 e2e requirement is unmet."
  - "Staged diff includes one unrelated `.sqlx` cache deletion (`pr_metrics_rollup`) and one harness-config file outside `expected_files`."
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
verification_summary: "fmt, sqlx prepare, relay-db/relay-api/relay-worker integration suites, and both git diff checks passed; the Tier 3 paddock e2e suite failed in all six recorded runs and never executed this seam's code."
followups:
  - "Rerun `paddock test github-oauth-canonical-only.test.toml` on a healthy host before this seam's changes reach staging."
  - "Confirm the deleted `pr_metrics_rollup` .sqlx entry is genuinely orphaned before the epic branch merges."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-15"
---

# Seam Report: 0001 - Advisory-lock + timestamp guards for snapshot membership races (#310)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

Org membership sync no longer resurrects a member who was removed while a
snapshot was in flight: removals and snapshot writes for the same
(org, user) pair now serialize, and a snapshot only writes memberships whose
last change predates the snapshot's start.

Implemented per plan (D1-D6, no code deviations); three files outside
`expected_files` were touched — a one-line re-export needed to compile, the
worker's own test file, and one e2e harness config line.

`cargo fmt --check`, `cargo sqlx prepare`, the relay-db / relay-api /
relay-worker integration suites, and both `git diff` checks passed. **The
Tier 3 e2e requirement is NOT met**: all six recorded paddock runs failed,
none on this seam's code, and staging proceeded anyway.

**Tier 3 — risky change in the staged diff.** Post-action DB state of
`org_users` changes: `org.rs:soft_remove_user_membership_tx` now stamps
removal timestamps with `clock_timestamp()` under a
`pg_advisory_xact_lock`, and `org.rs:upsert_snapshot_membership_role_by_user_id_tx`
refuses to reactivate a membership whose `removed_at >= snapshot_started_at`
(returns `false` instead of writing). `org.rs:soft_remove_memberships_absent_from`
additionally skips rows with `updated_at >= snapshot_started_at`. Blast
radius: a member removed during an in-flight snapshot stays removed instead of
reappearing, and a stale snapshot can now leave a member un-removed until the
next run. Out of scope: the webhook `member_added` path is deliberately
unguarded and still reactivates, and `SyncOrgMembersOutput` counts are
unchanged — the skip count is tracing-only.

## What Changed

**Membership repo (relay-db) — CH-001**

- `crates/relay-db/src/repos/org.rs:org_membership_advisory_lock_key` /
  `:acquire_org_membership_advisory_lock_tx` — per-(org_id, user_id) advisory
  lock key derivation and acquisition, identity→membership lock order stated in
  the doc comment; per plan D1.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership_tx` — new pub
  tx-level removal that takes the lock and stamps with `clock_timestamp()`; per
  plan D3.
- `crates/relay-db/src/repos/org.rs:soft_remove_user_membership` — pool fn is
  now begin/tx/commit around the above; public signature unchanged, per plan.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — gains
  a `snapshot_started_at` parameter and the `AND ou.updated_at < $3` predicate;
  timestamp guard only, no per-row lock, per plan D4.
- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx`
  — new guarded upsert returning `bool` (`false` = skipped a fresher removal),
  delegating to the unguarded upsert when the EXISTS guard passes; the webhook
  path stays on the unguarded method, per plan D5.
- `crates/relay-db/src/repos/org.rs:sync_snapshot_member` +
  `:SnapshotMemberSyncInput` — new repo-owned pool operation composing shadow
  upsert → display-name repair → guarded membership upsert in one transaction,
  repairing the route-owned-tx boundary violation; per plan D6.
- `crates/relay-db/src/repos/org_member_snapshot_state.rs:record_started` — now
  returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` using a
  runtime `query_scalar`, so the snapshot start is DB-clock sourced; per plan
  D2. Macro-free file, no `.sqlx` impact.

**Loop call sites — CH-001**

- `crates/relay-api/src/routes/onboarding.rs` — captures the returned
  `snapshot_started_at`, deletes the route-owned per-member tx block in favour
  of a single `sync_snapshot_member` call, splits
  `members_synced`/`members_skipped_fresh_removal` on the returned bool, threads
  the timestamp into the bulk soft-remove, and drops now-unused identity
  imports. `SnapshotInfo.snapshot_at` is now the DB-clock start (display-only),
  per plan D2.
- `crates/relay-worker/src/core/sync_org_members.rs` — same thin-caller swap;
  `SyncOrgMembersOutput` untouched and the skip count is tracing-only, per plan
  D5.

**Tests — CH-001**

- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs`
  (new) — the 5 planned tests plus `wait_for_membership_lock_waiter`, which
  polls `pg_locks` from the lock holder's own connection for an ungranted waiter
  on the exact advisory key, keeping the genuine two-connection races inside a
  2-connection pool budget; per plan.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs` —
  `db_now` helper, `snapshot_started_at` threaded through all 7 existing call
  sites, plus new
  `soft_remove_skips_membership_updated_after_snapshot_started`; existing
  assertions unchanged, per plan.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs` —
  threads the new `_inner` timestamp parameter through 2 call sites.
  **Not in `expected_files`**; mechanical consequence of the loop signature
  change.

**Outside `expected_files`**

- `crates/relay-db/src/lib.rs` — one-line re-export of
  `SnapshotMemberSyncInput`; required for the loop callers to compile.
- `agent-tests/github-oauth-canonical-only.test.toml` — Chrome launch flags
  extended with `--disable-blink-features=WebAuthenticationAPI` and
  `--disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI` to
  get past a GitHub passkey/2FA dialog that stalled the e2e browser. Harness
  config only; no application code. This change is unrelated to CH-001 and was
  never validated by a passing e2e run.

**`.sqlx/` cache**

- 3 entries added (the two new guarded query shapes and the changed bulk
  soft-remove), 3 removed. Two removals are the pre-change versions of this
  seam's own modified UPDATEs. The third,
  `.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json`,
  caches a `pr_metrics_rollup` cycle-time-percentiles SELECT unrelated to this
  seam; the current
  `crates/relay-db/src/repos/pr_metrics_rollup.rs` (~405-460) builds that query
  at runtime with `format!` and executes it via `sqlx::query_as`, and the cached
  SQL text matches no file in the current tree, so the entry appears to be an
  orphaned pre-refactor artifact swept by the workspace-wide
  `cargo sqlx prepare`. The deletion is staged. Flagged for reviewer
  confirmation — see Manual Review Guide.

## Seam Boundary Check

- **Approved slice**: the complete CH-001 mechanism (lock helpers, guarded
  removal, guarded snapshot upsert, `sync_snapshot_member` boundary repair,
  timestamp threading in both loops, FR-2 regression tests). Single commit.
- **Implemented slice**: inside the approved slice for all application code. It
  additionally carries three files outside `expected_files`: `lib.rs` (one-line
  re-export, compile-required), the worker test file (mechanical signature
  threading), and `agent-tests/github-oauth-canonical-only.test.toml` (harness
  flags, unrelated to CH-001).
- **Checklist remainder**: CH-002 convergence test, CH-003 removed-count
  threading, #317 whole-loop dedup, CH-005, CH-006 — all non-scope per plan.
  Webhook `member_added` stays unguarded by design.
- **Overscope check**: `Pass` for the application diff. The harness-config line
  is separable from CH-001 and is the one item a reviewer may reasonably ask to
  split out; it is retained because it was the fix that let a paddock run reach
  the GitHub login form.

## Tier and Gate Check

- **Approved tier**: Tier 3 — changes soft-remove/reactivation semantics and
  post-action DB state of org membership.
- **Actual diff tier**: still Tier 3, same category. No new tier-driving surface
  (no migration, no auth/billing/Temporal change); the harness-config line adds
  none.
- **Gate status**: plan gates (reviewer approval + human `/discuss`) were
  satisfied before implementation. Report-reviewer approval plus human
  `/discuss` approval are still required before the final commit and any
  publication.
  **The Tier 3 verification gate is not satisfied.** The plan requires the
  paddock suite to pass *before staging*; the diff is staged
  (`0001-git-cached-check-20260714T204101Z-f6d3`) with no passing paddock run.
  The coordinator and user jointly decided to report with the e2e requirement
  open rather than continue retrying. That decision is a human call to
  re-confirm at this gate, not a pass.
- **Risk alignment**: every risk in the plan's matrix is addressed by the
  implemented design as planned, and the race behaviour is covered by the
  relay-db integration run
  (`0001-integration-db-20260714T202704Z-4c19`). The open risk is entirely at
  the e2e layer: the OAuth/onboarding path exercised by paddock has not run
  against this diff.

## Production Deploy Safety

Stacked PR into the `feat/rl301` epic branch per **Branching Strategy**; nothing
reaches a deploy target until the epic branch merges. No migration and no
schema change in this seam, so there is no forward/backward schema step to
sequence. Because the required e2e suite never passed, this seam should not be
promoted past the epic branch until a passing paddock run exists.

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
this worktree and deliberately left unstaged, so the master plan document this
report's `plan_doc` points at is not part of the commit.

## Verification Completed

Passed:

- `cargo fmt --check` — passed, exit 0, no output
  (`0001-fmt-check-20260714T202611Z-9e4b`).
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed;
  cache regenerated, 3 entries added, 3 removed
  (`0001-sqlx-prepare-20260714T202618Z-b3a7`).
- `cargo test -p relay-db --features integration` — 143 passed, 0 failed;
  includes all 5 tests in
  `org_membership_snapshot_race_integration_tests.rs` and the updated
  reconciliation suite (`0001-integration-db-20260714T202704Z-4c19`).
- `cargo test -p relay-api --features integration` — 127 passed, 0 failed
  (`0001-integration-api-20260714T203122Z-d582`).
- `cargo test -p relay-worker --features integration` — 41 passed, 0 failed
  (`0001-integration-worker-20260714T203419Z-71fa`).
- `git diff --check` — passed, exit 0, clean
  (`0001-git-diff-check-20260714T203633Z-2c8e`).
- `git diff --cached --check` — passed, exit 0, clean after staging
  (`0001-git-cached-check-20260714T204101Z-f6d3`).

Failed — Tier 3 e2e, `cd agent-tests && paddock test github-oauth-canonical-only.test.toml`:

| run-id | failure |
|--------|---------|
| `20260714-194512-083-a71f` | SIGKILL (exit 137) during DB reset/compile; disk exhaustion, data volume at 98% / 11Gi free; trace stops mid reset-db, no `report.md` |
| `20260714-201207-419-58c3` | readiness timeout 180s on cold-cache relay-api compile; `report.md`: Status FAILED, "No steps were executed" |
| `20260714-201355-662-e90a` | readiness timeout 180s, same cold-compile cause; "No steps were executed" |
| `20260714-203841-127-3b6d` | steps 0-2 passed (startup / DB check / landing), then indefinite stall on the GitHub 2FA/passkey dialog; killed, no finalized `report.md` |
| `20260714-210904-548-77b2` | after the Chrome-flag fix, reached the GitHub login form, then `PROVIDER ERROR: provider stream error: Request timed out` (harness automation provider) |
| `20260714-232217-905-e4c8` | harness readiness timeout on `http://localhost:3001/health`; `rustfs-dev-init.sh` timed out waiting for storage at 127.0.0.1:9000; API never started; "No steps were executed" |

Not covered:

- **The Tier 3 e2e requirement is unmet.** No paddock run passed. Every failure
  was environmental (disk, cold-compile readiness, storage-service readiness) or
  harness-side (2FA dialog, provider stream timeout); no failure reached
  `org.rs`, `onboarding.rs`, or `sync_org_members.rs`, so the failures are not
  evidence against this diff — but they are equally not evidence for it. The
  OAuth/onboarding flow has not been exercised end-to-end against these changes.
- No evidence path or `report.md` exists for four of the six runs
  (`...a71f`, `...3b6d` produced none; `...58c3`, `...e90a`, `...e4c8` produced a
  `report.md` recording that no steps executed).
- The implementer session also references an earlier attempt that hit the same
  disk-exhaustion cause; it has no row in the verification evidence, so it is
  not cited here as a result.
- The Chrome-flag change to
  `agent-tests/github-oauth-canonical-only.test.toml` has no passing run
  demonstrating it works; run `20260714-210904-548-77b2` shows only that the
  browser got further before failing elsewhere.

## Risk Matrix

Only changes vs the plan's matrix.

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Tier 3 e2e suite never passed against this diff | An OAuth/onboarding regression in the rewritten loop reaches the epic branch undetected by e2e | Agent must confirm with user | **Open** — six recorded runs failed on environment/harness causes; unit + integration coverage only |
| Unrelated `pr_metrics_rollup` `.sqlx` entry deleted by workspace-wide prepare | If the entry is still needed, offline `sqlx` builds of `pr_metrics_rollup` break | Agent must check instructions | Open question — evidence indicates the entry is orphaned (runtime `format!` query), but no build ran with `SQLX_OFFLINE` to prove it |
| Harness-config flags staged inside an application seam | Unvalidated e2e config change ships with unrelated code | Agent may decide | Accepted — one line, harness-only; reviewer may ask to split |

The plan's six rows are unchanged and remain addressed by the implemented
design.

## Manual Review Guide

**Read closely**

- `crates/relay-db/src/repos/org.rs:upsert_snapshot_membership_role_by_user_id_tx`
  — the EXISTS guard's boundary condition (`removed_at >= $3`): confirm equality
  skips rather than reactivates, and that the `false` return is threaded to a
  counter rather than swallowed.
- `crates/relay-db/src/repos/org.rs:acquire_org_membership_advisory_lock_tx`
  — the key derivation and the identity→membership ordering claim in the doc
  comment; check every path that holds both locks obeys it.
- `crates/relay-db/src/repos/org.rs:soft_remove_memberships_absent_from` — the
  bulk path takes the timestamp guard only. Confirm the missing per-row lock is
  acceptable for the bulk case as planned.
- `crates/relay-api/src/routes/onboarding.rs` — the deleted route-owned tx block
  and its replacement: confirm no behaviour was lost when the transaction moved
  behind the repo, and that `SnapshotInfo.snapshot_at` is display-only at every
  consumer.
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs:wait_for_membership_lock_waiter`
  — the `pg_locks` handshake is what makes the two-connection races
  deterministic; a wrong predicate turns a real race test into a silent no-op.

**Database verification**

- Confirm the deleted `pr_metrics_rollup` cache entry is orphaned before
  approving: `rg -l 'merged_prs' crates/relay-db/src/repos/pr_metrics_rollup.rs`
  and build with `SQLX_OFFLINE=true` to confirm nothing resolves that query
  through the cache.

**Local verification**

- The relay-db, relay-api and relay-worker integration results are already
  recorded (`0001-integration-db-20260714T202704Z-4c19`,
  `0001-integration-api-20260714T203122Z-d582`,
  `0001-integration-worker-20260714T203419Z-71fa`); re-run only if the reviewer
  distrusts the recorded runs.
- The outstanding work is a passing
  `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` on a
  host with free disk, a warm build cache, and a reachable storage service.

## If Approved

- Proposed commit message:

  ```
  feat(relay-db): guard snapshot membership writes against concurrent removals

  Serialize per-(org_id, user_id) membership writes with pg_advisory_xact_lock
  and gate snapshot upserts on a DB-clock snapshot start timestamp, so a member
  removed while a snapshot is in flight is no longer resurrected. Move the
  per-member transaction behind OrgRepo::sync_snapshot_member so the API
  onboarding loop and the worker scheduled loop become thin callers.

  Tier 3 e2e (paddock github-oauth-canonical-only) did not pass; six runs failed
  on environment/harness causes without reaching this seam's code.

  Refs RL-301 CH-001 (#310)
  ```

- Next seam candidate: CH-002 convergence test, or a re-run of the Tier 3 e2e
  suite as a verification-only seam if the human gate requires the e2e evidence
  before this work advances past the epic branch.
