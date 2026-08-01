---
artifact: seam_plan
issue: GH-3107
seam_id: "0004"
title: "Dispatch-failure reset operation on OrgMemberSnapshotStateRepo (#948 slice 1)"
tier: 2
tier_rationale: "Tier 2: the new method has no production caller this seam — deploying it changes no runtime behavior, so despite living in the CH-005 area this slice is a verifiably inert repository addition; the Tier 3 gate belongs at the handler-wiring slice where behavior actually changes."
checklist_ids: ["CH-005"]
branch: "feat/gh3107-ch-005-dispatch-failure-reset"
pr_strategy: "stacked_pr"
seam_pr_shape: stacked_pr
merge_strategy: "Stack on PR #2035: branch from feat/gh3107-ch-003-durable-removed-count @ 4e7d12c9a (current HEAD); PR targets feat/gh3107-ch-003-durable-removed-count"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-gh3107.md
description: "I will add the durable failed-dispatch record CH-005's enqueue-only installation.created handler needs: record_failed's ON CONFLICT branch deliberately preserves in-progress-run context, so calling it after a dispatch failure would show a prior completed run's progress under a failed status. I land the reset mode first as its own slice so its semantics are pinned before the handler switches over."
summary: "Adds OrgMemberSnapshotStateRepo::record_dispatch_failed — a single atomic upsert writing a fresh failed attempt — plus three integration tests in the existing snapshot-state suite."
key_points:
  - "Reset-vs-preserve is the core decision: dispatch failures zero counters and take a fresh started_at, while record_failed's worker-failure preserve-progress SQL stays byte-untouched."
  - "This slice is independent of seam 0003 — it adds a new method and new tests only, so it carries no seam dependency."
  - "The existing suite already pins record_failed's preserve semantics, so this seam's tests cover only the new reset mode."
depends_on: []
expected_files:
  - crates/db/src/repos/org_member_snapshot_state.rs
  - crates/db/tests/org_member_snapshot_state_integration_tests.rs
  - crates/api/src/routes/onboarding.rs
risk_flags: ["state_semantics", "test_determinism"]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-16"
---

# Seam Plan: 0004 - Dispatch-failure reset operation on OrgMemberSnapshotStateRepo (#948 slice 1)

Front matter above is the skim index. Body below is the full reviewable plan.

## Discovery Summary

Read: master plan CH-005 scope area + Locked Decisions (#948 dispatch-failure
paragraph) + FR-6 + Approval Tiers; `crates/db/src/repos/
org_member_snapshot_state.rs`; `crates/db/tests/
org_member_snapshot_state_integration_tests.rs`;
`crates/api/src/routes/onboarding.rs` and
`crates/worker/src/core/sync_org_members.rs` (the two existing
`record_failed` call sites); root `AGENTS.md`, `docs/web/database.md`,
`docs/web/testing.md`.

Findings:

- CH-003 landed the substrate this seam extends: `record_started` returns the
  DB-clock `started_at` and zeroes both counters; `record_completed(scope,
  pool, members_synced, members_removed)` persists both; `record_failed`'s
  `ON CONFLICT` branch updates only `status`/`completed_at`/`failure_reason`,
  preserving `started_at`/`members_synced`/`members_removed`.
- All queries in the repo are runtime `sqlx::query`/`query_scalar`/`query_as`
  (not the `!` macros), so this seam's new SQL creates no `.sqlx` cache
  entries and no `.sqlx` surface needs re-verification.
- The integration suite has an established style: `new_scope(pool, github_id,
  slug)` helper, per-test `TestDb`, sequential github_ids. The existing test
  `failed_rerun_never_shows_prior_runs_removed_count` already pins
  `record_failed`'s preserve-progress conflict behavior over a completed
  run's row, so the preserve side of the contract is covered today and this
  seam does not need a contrast test — its tests cover only the new reset
  mode.
- `MAX_FAILURE_REASON_LEN`/`truncate_reason_to_char_boundary` are file-local
  and reusable as-is.
- Onboarding's failure path (`crates/api/src/routes/onboarding.rs:644`)
  records failures for runs that never started; it should switch to the new
  reset operation in this seam so the first real caller lands with the
  method and its semantics are exercised in production immediately.

## Seam Boundary

- **Smallest slice now**: add
  `OrgMemberSnapshotStateRepo::record_dispatch_failed` (fresh failed-attempt
  upsert), switch the `onboarding.rs:644` failure call to it, and add the
  integration tests that pin the reset semantics.
- **Checklist coverage**: CH-005 (partial — the "distinct repository
  operation/mode" locked decision and the repo-level half of FR-6).
- **Explicit non-scope**: the enqueue-only `installation.created` handler
  rework (`sync_installation_created_members`), the webhook-level
  dispatch-failure test, the workflow-catalog doc update — all next slice.
  Also non-scope: any change to `record_started`/`record_completed`/
  `record_failed` — those functions are untouched entirely, including doc
  comments.
- **Why this is not smaller**: the method without its semantics-pinning tests
  is unreviewable; the tests without the method don't compile.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2 — the method has no runtime effect until called,
  and its only production caller added here (`onboarding.rs:644`) replaces an
  existing failure write with an equivalent one. The Tier 3 human gate
  belongs at the handler-wiring slice, which changes webhook behavior.
- **Gate impact**: plan review by seam-plan-reviewer, auto-proceed on
  approval; report review then commit. No human gate for this seam.

## Design Decisions

1. **Distinct method vs mode parameter vs reset-then-`record_failed`.**
   - Chosen: new `record_dispatch_failed` method, single atomic upsert.
   - Rationale: the locked decision says "distinct repository operation/mode
     … or an equivalent explicit reset before the existing call". A
     two-statement reset leaves a half-reset row on a crash between them; a
     mode parameter forces every existing `record_failed` call site
     (`onboarding.rs:634`, `sync_org_members.rs:132`, tests) to name a mode
     and risks touching the preserve branch's SQL. The new method
     keeps `record_failed` untouched and gives callers a self-describing
     call.
2. **`completed_at = NULL` on the failed dispatch.**
   - Options: `NULL` (attempt never ran) vs `now()` (attempt terminally
     ended).
   - Chosen: `NULL`. A dispatch failure means no run ever started, so there
     is nothing that "completed"; readers ignore `completed_at` on failed
     rows, so the NULL is inert, and it preserves the semantic distinction
     between "failed mid-run" and "never started" in the data itself.
3. **Reason hygiene**: reuse `truncate_reason_to_char_boundary` +
   `MAX_FAILURE_REASON_LEN` with the same trim, identical to `record_failed`.

## Proposed Code Changes

### `crates/db/src/repos/org_member_snapshot_state.rs`

New method on `OrgMemberSnapshotStateRepo`, placed directly after
`record_failed`:

```rust
/// Record a snapshot attempt whose worker dispatch failed before any run
/// started ("dispatch never started", FR-6 / #948). Unlike `record_failed`,
/// this writes a fresh failed attempt: its own `started_at` and zeroed
/// counters, so a prior completed run's progress can never masquerade as
/// the failed dispatch's.
pub async fn record_dispatch_failed(
    scope: &TenantScope,
    pool: &PgPool,
    reason: &str,
) -> Result<(), DbError> {
```

Body mirrors `record_failed`'s shape: trim +
`truncate_reason_to_char_boundary(&mut reason, MAX_FAILURE_REASON_LEN)`, then
one statement:

```sql
INSERT INTO org_member_snapshot_state
    (org_id, status, members_synced, members_removed, started_at, completed_at, failure_reason)
VALUES ($1, $2, 0, 0, now(), NULL, $3)
ON CONFLICT (org_id) DO UPDATE
    SET status = EXCLUDED.status,
        members_synced = 0,
        members_removed = 0,
        completed_at = NULL,
        failure_reason = EXCLUDED.failure_reason
```

Binds: `scope.org_uuid()`, `SNAPSHOT_STATUS_DEGRADED`, `reason`. Runtime
`sqlx::query` — no `.sqlx` entry.

### `crates/api/src/routes/onboarding.rs`

At `:644`, replace the `record_failed(scope, pool, reason)` call with
`record_dispatch_failed(scope, pool, reason)` — the onboarding failure path
records attempts that never produced progress, so the reset semantics are the
correct fit and this gives the method a production caller in the same seam.

### `crates/db/tests/org_member_snapshot_state_integration_tests.rs`

Follow existing style (`new_scope`, per-test `TestDb`, github_ids continuing
the sequence):

1. `record_dispatch_failed_over_completed_run_resets_all_run_fields`
   (github_id 910007) — the FR-6 repo-level acceptance: `record_started` →
   `record_completed(scope, pool, 7, 3)` → capture state →
   `record_dispatch_failed(scope, pool, "temporal dispatch: boom")` → assert
   `status == SNAPSHOT_STATUS_FAILED`, `failure_reason == Some("temporal
   dispatch: boom")`, `members_synced == 0`, `members_removed == 0`, and
   `started_at > prior.started_at` (the fresh attempt's timestamp is newer
   than the completed run's).
2. `record_dispatch_failed_inserts_fresh_row_when_no_prior_run` (910008) —
   no prior row: call it cold, assert the same failed shape and `get_latest`
   returns `Some`.
3. `record_dispatch_failed_truncates_oversized_multibyte_reason` (910009) —
   parity with the existing `record_failed` truncation test:
   `"\u{20AC}".repeat(1000)` → stored reason ≤ 1000 bytes, whole-char
   multiple of 3.

Existing tests unmodified and must stay green.

## Production Deploy Safety

Additive repository surface plus a one-line call-site swap on an existing
failure path — no migration, no `.sqlx` diff, no deploy-ordering constraint.
Revert = delete the method + tests and restore the call site. Stacked PR
targets #2035's branch; merges with the stack.

## Proposed Plan Changes

None.

## Test Plan

- New integration tests as specified above (3 tests, one file).
- Verification commands:
  1. `cargo fmt --check`
  2. `cargo test -p tempo-db --test org_member_snapshot_state_integration_tests`
     — new tests + existing snapshot-state suite.
  3. `cargo doc --no-deps -p tempo-db` — inspect for new warnings on the
     touched file (new rustdoc on `record_dispatch_failed`).
  4. `./scripts/cargo-agent.sh test --changed` — acceptance gate per root
     `AGENTS.md` Validation.
  5. After staging: `git diff --check` / `git diff --cached --check`.
- `cargo sqlx prepare` is unnecessary this seam: all new SQL is runtime
  `sqlx::query`, which carries no `.sqlx` cache entries, so there is no
  `.sqlx` surface to re-verify.
- Expected outcomes: all steps green.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Reset semantics wrong (e.g. preserves a counter) and the next seam builds on them | Stale success metrics shown under `failed` status — the exact FR-6 failure mode | Agent may decide | Addressed (test 1 asserts each field, not just status) |
| `started_at > prior.started_at` assertion flaky if both writes land in the same clock tick | Flaky integration test | Agent may decide | Addressed — test 1 backdates the seeded completed row's `started_at` by a fixed interval before the dispatch-failure write, so the assertion never relies on real-clock ordering |
| Method drifts from what the handler needs (e.g. wants the guard timestamp returned like `record_started`) | Signature churn in the next seam | Agent may decide | Addressed (`()` return matches `record_failed`; no return value consumed per locked decision) |

## Deferred Cleanup

None.

## Dependencies

- Stack base: PR #2035 branch `feat/gh3107-ch-003-durable-removed-count`
  must exist (it does; branch from its current HEAD `4e7d12c9a`).
- Integration-gated tests need a test database (`tempo_test_support::TestDb`).
