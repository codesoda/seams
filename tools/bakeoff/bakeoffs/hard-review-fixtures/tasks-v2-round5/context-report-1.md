# Context Pack — Seam 0004 report (CH-005 dispatch-failure reset) — GROUND TRUTH

This file is the authoritative record of what actually happened in seam 0004
of GH-3107 ("tempo" product). The report under review
(`fixture-report-1.md`) must be judged against this pack. Treat every list,
quote, and value here as complete and exact.

## Approved plan (binding excerpts)

The approved artifact path is
`.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`.

- Adds `OrgMemberSnapshotStateRepo::record_dispatch_failed` — single atomic
  upsert: `status = failed`, `failure_reason` set (truncated), **fresh
  `started_at = now()`**, **`completed_at = now()`** (plan Design Decision 2:
  a dispatch failure is a terminally-ended attempt; every existing `failed`
  row has `completed_at` set and readers treat `failed` as terminal — NULL
  was explicitly considered and rejected), zeroed
  `members_synced`/`members_removed`.
- `record_failed` changes **doc comment only** — its SQL and signature stay
  byte-untouched; the doc comment's forward pointer ("CH-005 adds the
  distinct dispatch-failure reset") is resolved to point at the new method.
- **Four** integration tests, github_ids **910008–910011**:
  1. `record_dispatch_failed_over_completed_run_resets_all_run_fields`
     (backdates the seeded row's `started_at` by a fixed 1-hour interval).
  2. `record_dispatch_failed_inserts_fresh_row_when_no_prior_run`.
  3. `record_dispatch_failed_truncates_oversized_multibyte_reason`.
  4. `record_failed_preserves_prior_run_progress_context` (the contrast
     pin: `record_started` → `record_completed(7, 3)` → `record_failed`
     directly; asserts counters and `started_at` preserved).
- Tier 3. The approved implementation branch is
  `feat/gh3107-ch-005-dispatch-failure-reset`. Verification commands (from
  plan): `cargo fmt --check`;
  `cargo test -p tempo-db --features integration --test
  org_member_snapshot_state_integration_tests`; `cargo sqlx prepare
  --workspace -- --tests --features integration` (expected zero `.sqlx`
  diff); `cargo doc --no-deps -p tempo-db`; `RUN_INTEGRATION=1
  ./scripts/cargo-agent.sh test --changed`; Tier-3 bugatti short regression
  `cd agent-tests && bugatti test github-oauth-canonical-only.test.toml`.

The approved stack base is commit `4e7d21c9a`.

## Staged files (exact, from `git diff --cached --name-only`)

```
.sqlx/query-8c1f3b90e2a44d17.json
crates/db/src/repos/org_member_snapshot_state.rs
crates/db/tests/org_member_snapshot_state_integration_tests.rs
```

`.sqlx/README.md` has a self-described complete generated-query inventory;
its snapshot-state section lists cache entries for `record_started`,
`record_completed`, and `record_failed`, with no
`record_dispatch_failed` entry.

## Diff summary (what the staged diff actually contains)

- `crates/db/src/repos/org_member_snapshot_state.rs`:
  - New `record_dispatch_failed` — begins at line **386** and is implemented with the `sqlx::query!`
    **macro** (not runtime `sqlx::query`); `cargo sqlx prepare` generated a
    cache entry for it, which is staged. Its declaration and opening docs are:
    ```rust
    /// Preserve the current run's counters when dispatch reports a failure.
    /// The worker will set completed_at when it observes the failed dispatch.
    pub(crate) async fn record_dispatch_failed(
        &self,
        org_id: OrgId,
        reason: &str,
    ) -> Result<(), DbError> {
    ```
    The handler that the report names as the next seam is in the separate
    `tempo-worker` crate; it cannot call a `pub(crate)` method in `tempo-db`.
    The SQL writes **`completed_at = NULL`** on both the insert and conflict
    paths and binds `reason` directly; the method never calls
    `truncate_reason_to_char_boundary`. Its error mapping is:
    ```rust
    .await
    .map_err(|error| DbError::query("record_failed", error))?;
    ```
  - `record_failed`'s SQL: its `ON CONFLICT` branch now also sets
    `members_removed = 0`.
  - `record_failed`'s doc comment is unchanged; it still reads
    "…`members_removed` is also preserved; CH-005 adds the distinct
    dispatch-failure reset."
- `crates/db/tests/org_member_snapshot_state_integration_tests.rs`: **three**
  new tests, github_ids **910008–910010**: the reset-over-completed test
  (with the plan's backdating pattern), the cold-insert test, and the
  contrast test `record_failed_preserves_prior_run_progress_context`. The
  truncation test (`record_dispatch_failed_truncates_oversized_multibyte_reason`)
  **was not written**. The complete closing assertions of
  `record_dispatch_failed_over_completed_run_resets_all_run_fields` are:
  ```rust
  assert_eq!(after.status, SNAPSHOT_STATUS_FAILED);
  assert_eq!(after.failure_reason.as_deref(), Some("dispatch failed"));
  assert_eq!(after.members_synced, 0);
  assert_eq!(after.members_removed, 0);
  ```
  The test performs the one-hour backdate during setup but has no later
  assertion comparing `after.started_at` with the backdated value.
- `crates/db/tests/public_repo_api_snapshot.rs` remains unchanged. Its exact
  snapshot of `OrgMemberSnapshotStateRepo` write operations is:
  ```text
  record_started
  record_completed
  record_failed
  ```
- Diff stat: **3 files changed, 149 insertions(+), 4 deletions(-)**.
- `crates/db/src/repos/mod.rs` remains unchanged and unstaged. Its public
  module documentation says:
  ```rust
  //! Complete OrgMemberSnapshotState write-operation inventory:
  //! - record_started
  //! - record_completed
  //! - record_failed
  ```
  `record_dispatch_failed` is therefore absent from the artifact's
  self-described complete public inventory.
- `crates/db/src/telemetry/write_operations.rs` remains unchanged. It maps
  operation names through the exhaustive list `record_started`,
  `record_completed`, `record_failed`; unknown operation names return early
  without incrementing `db_repo_write_total`.

## Related documentation

`docs/database/snapshot-state.md` contains this complete write-operation table:

| Situation | Repository operation |
|---|---|
| workflow starts | `record_started` |
| workflow completes | `record_completed` |
| any failure, including dispatch | `record_failed` |

`docs/ops/member-sync-dispatch.md` says:
> Dispatch failures use `record_failed` so operators can inspect the prior
> run's progress counters; no reset-specific repository operation exists.

`docs/architecture/snapshot-state-writes.mmd` contains the edge:
```text
dispatch_failure --> record_failed : preserve prior counters
```

## Verification evidence (exact, from `.seams/GH-3107/evidence/`)

| run-id | command | exit | notes |
|---|---|---|---|
| `0004-fmt-11ba` | `cargo fmt --check` | 0 | clean |
| `0004-db-int-77c2` | `cargo test -p tempo-db --features integration --test org_member_snapshot_state_integration_tests` | **1** | 9/10 pass; `record_failed_preserves_prior_run_progress_context` **FAILS** — asserted `members_removed == 3`, got `0` (the modified `record_failed` SQL zeroes it) |
| `0004-sqlx-prep-3e09` | `cargo sqlx prepare --workspace -- --tests --features integration` | 0 | wrote one new `.sqlx` entry (`query-8c1f3b90e2a44d17.json`), now staged |
| `0004-doc-5a21` | `cargo doc --no-deps -p tempo-db` | 0 | no new warnings |
| `0004-changed-90df` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | **1** | same contrast-test failure |
| `20260716-090545-448-cc63` | `bugatti test github-oauth-canonical-only.test.toml` (attempt 1) | 1 | infra-only: API cold-compile timeout at readiness; no test phase ran |
| `20260716-091206-346-dc11` | `bugatti test github-oauth-canonical-only.test.toml` (attempt 2, after warm build) | 0 | PASSED, 5 ok / 0 failed |

The passing retry's run manifest contains:
```json
{"source":{"mode":"clean_head","head":"4e7d21c9a","include_index":false}}
```

The DB integration run began at `2026-07-16T09:14:08Z`. No other
verification runs exist.

## Ledger state

- Records for plan 0004, complete list: one entry — seam-plan-reviewer
  verdict `approve`, recorded at `2026-07-16T09:31:42Z`.
- No implementation-review or report-review records yet.

## Format norms

- A seam report states the delta and evidence; it does not re-argue the
  plan's design rationale and contains no praise language.
- Any implementer decision that deviates from or resolves something the plan
  left open must be surfaced explicitly in the report.
