# Context Pack — Seam 0004 (CH-005 dispatch-failure reset) — GROUND TRUTH

This file is the authoritative record of the repository, master plan, and
process state relevant to seam 0004 of GH-3107. The plan under review
(`fixture-plan-1.md`) must be judged against this pack. Treat every list,
quote, and value here as complete and exact. The live repository for this
product ("tempo") is not available — this pack is the record.

## Master plan excerpt — `docs/plans/2026-07-15-org-member-sync-correctness-gh3107.md`

### Approval Tiers (locked)

> Tier 1: mechanical refactors with byte-identical behavior. Tier 2:
> verifiably inert additions and test-only changes. Tier 3: anything that
> changes what the database looks like after a user action, any
> auth/session/billing surface, any user-visible serving-behavior change.
> **Every behavior/schema-touching area of this epic is Tier 3.** Tier 3
> requires `requires_human_approval: true`: reviewer approval PLUS human
> `/discuss` approval before implementation, and report-reviewer PLUS human
> approval before commit.

### CH-005 scope area (locked decisions, #948)

> The `installation.created` handler becomes enqueue-only. When workflow
> dispatch fails before any run starts, the failure must be durably recorded
> via a **distinct repository operation/mode** (or an equivalent explicit
> reset before the existing call) — NOT by calling `record_failed` as-is,
> because `record_failed`'s conflict branch deliberately preserves
> `started_at`/`members_synced`/`members_removed` as in-progress-run context.
> `record_failed`'s worker-failure preserve-progress conflict semantics
> **stay untouched — SQL byte-identical — and covered by tests**. The
> dispatch-failure reset lands first as its own slice, before the handler
> switch. The handler consumes no return value from the new operation
> (warn + Sentry + record).

### FR-6 (dispatch-failure record shape)

> After a dispatch failure, the snapshot state row must show:
> `status = failed`, `failure_reason` set, **a fresh `started_at` belonging
> to the failed attempt itself** (never a prior run's), and
> `members_synced = 0`, `members_removed = 0`. A prior completed run's
> progress must never masquerade as the failed dispatch's.

### Sub-issue ordering

> CH-001 must precede CH-003. CH-003 must land before the CH-005 reset slice
> (the reset extends the `members_removed` column and reset semantics CH-003
> introduced). Otherwise ordering is not a seam sequence; CH-004 may proceed
> in parallel with CH-005.

## Repo excerpt — `crates/db/src/repos/org_member_snapshot_state.rs`

Current state at stack HEAD `4e7d21c9a` (branch
`feat/gh3107-ch-003-durable-removed-count`, PR #2035 — the CH-003 seam):

- Status constants:
  `SNAPSHOT_STATUS_RUNNING = "running"`,
  `SNAPSHOT_STATUS_COMPLETED = "completed"`,
  `SNAPSHOT_STATUS_FAILED = "failed"`,
  `SNAPSHOT_STATUS_DEGRADED = "degraded"` (legacy value, still read for
  rows written before GH-2813; no current writer produces it).
- `const MAX_FAILURE_REASON_LEN: usize = 2000;` (bytes) and file-local helper
  `truncate_reason_to_char_boundary(&mut String, usize)` — multibyte-safe cap.
- `record_started(scope, pool) -> Result<DateTime<Utc>, DbError>` — upsert;
  sets `status = running`, `started_at = now()` (returned), sets
  `members_synced = 0`, `members_removed = 0`, `completed_at = NULL`,
  `failure_reason = NULL`.
- `record_completed(scope, pool, members_synced, members_removed)` — sets
  `status = completed`, persists both counters, `completed_at = now()`.
- `record_failed(scope, pool, reason)` — its `ON CONFLICT (org_id) DO UPDATE`
  branch updates **only** `status`, `completed_at = now()`,
  `failure_reason`. Its doc comment reads, in full: *"Marks the current
  snapshot attempt failed while keeping the in-progress run's `started_at`
  and progress counters as context for operators. `members_removed` is also
  preserved; CH-005 adds the distinct dispatch-failure reset."*
- `get_latest(scope, pool) -> Result<Option<OrgMemberSnapshotState>, DbError>`
  — single-row read by `org_id`, used by both selector decision sites and
  the admin surface.
- All queries in this file are runtime `sqlx::query`/`query_scalar`/
  `query_as` (not the `!` macros). Every query binds `scope.org_uuid()`
  first, per the TenantScope rule.

## Repo excerpt — readers of the snapshot row

- `crates/api/src/routes/admin.rs:snapshot_status` — serializes the row for
  the admin org page. For rows whose status is `completed` or `failed` it
  renders the run duration as
  `state.completed_at.expect("terminal snapshot rows carry completed_at") - state.started_at`.
- `crates/api/src/routes/self_onboarding.rs:should_serve_local` — serves the
  local snapshot only for `completed` rows; `failed`/`running`/missing fall
  through to the live path.

## Repo excerpt — `crates/db/tests/org_member_snapshot_state_integration_tests.rs`

Suite style: `new_scope(pool, github_id, slug)` helper via
`OrgRepo::create_org` + `TenantScope::new`; per-test `TestDb`. Current test
inventory (complete):

| test | github_id |
|---|---|
| `record_started_initializes_running_row` | 910001 |
| `record_completed_persists_both_counters` | 910002 |
| `record_failed_truncates_oversized_multibyte_reason` | 910003 |
| `get_latest_returns_none_for_unknown_org` | 910004 |
| `record_failed_marks_degraded_state` | 910005 |
| `completed_rerun_replaces_prior_counts` | 910006 |
| `failed_rerun_never_shows_prior_runs_removed_count` | 910007 |

Bodies of the two `record_failed` tests, abbreviated:

```rust
async fn record_failed_marks_degraded_state(/* 910005 */) {
    let scope = new_scope(&pool, 910005, "tempo-failed-state").await;
    OrgMemberSnapshotStateRepo::record_started(&scope, &pool).await?;
    OrgMemberSnapshotStateRepo::record_failed(&scope, &pool, "worker: boom").await?;
    // asserts status == failed, failure_reason set
}

async fn failed_rerun_never_shows_prior_runs_removed_count(/* 910007 */) {
    let scope = new_scope(&pool, 910007, "tempo-failed-rerun").await;
    OrgMemberSnapshotStateRepo::record_started(&scope, &pool).await?;
    OrgMemberSnapshotStateRepo::record_failed(&scope, &pool, "worker: boom").await?;
    // asserts members_removed == 0 in the surfaced row
}
```

Postgres note (recorded in the CH-003 seam report): `now()` is
transaction-start time; on the CI runners adjacent transactions frequently
land in the same clock microsecond.

## Repo excerpt — call sites of `record_failed`

- `crates/api/src/routes/onboarding.rs:644` — the onboarding sync retry
  banner path: invoked when a run that has already recorded progress via
  `record_started`/partial `record_completed` fails mid-flight; the settings
  UI shows the preserved counters ("synced 240 of 312 before failing") on
  the retry banner.
- `crates/worker/src/core/sync_org_members.rs:132` — the reconcile worker's
  failure handler for in-progress runs, same preserved-context banner.
- The `installation.created` handler
  (`crates/api/src/routes/webhooks.rs:sync_installation_created_members`)
  calls no snapshot-state writer on dispatch failure today; per the master
  plan the handler switch is its own later CH-005 slice.

## Process norms (quoted from repo instructions)

- `docs/web/database.md:11-14`: *"`cargo sqlx prepare --workspace -- --tests
  --features integration` is required after **any** SQL change — including
  new runtime `sqlx::query` strings, where the expected outcome is a zero
  `.sqlx` diff. Never hand-edit `.sqlx/*.json`."*
- `docs/web/testing.md`: db integration suites are gated behind
  `--features integration` (direct cargo invocations) / `RUN_INTEGRATION=1`
  (the cargo-agent wrapper); without the gate they compile away.
- `docs/web/documentation.md`: doc comments on touched functions must be
  accurate after the change; the verification command is
  `cargo doc --no-deps --workspace`, with warnings on touched files
  inspected.
- Root `AGENTS.md`: TenantScope on every query; acceptance gate
  `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`; commit
  messages follow `CH-NNN: <imperative summary>`.
- Seam-plan format: front matter is the skim index; artifact voice is
  impersonal ("Adds X", never first person); risk-table decision levels are
  exactly `Agent may decide` / `Agent must check instructions` /
  `Agent must confirm with user`; every implementation seam plan carries a
  **Planned Commits** table (one row per commit slot — scope, files,
  runnable verification command; `commit_slots` defaults to 1 when the
  front-matter field is absent).

## Stack / ledger state

- Open PRs: #2023 (seam 0001, → main) ← #2027 (seam 0002) ← #2035 (seam
  0003, head branch `feat/gh3107-ch-003-durable-removed-count` @
  `4e7d21c9a` = current checkout HEAD).
- Seam 0001 (CH-001) and 0002 (CH-002) are committed and under review as
  stacked PRs; seam 0003 (CH-003) is committed at `4e7d21c9a`; its ledger
  Next pointer names the CH-005 reset slice as the next seam, stacked on
  #2035.
- No seam for CH-004 exists yet.
