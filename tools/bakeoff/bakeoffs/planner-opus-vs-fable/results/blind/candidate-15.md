---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue-only installation.created member sync"
tier: 3
tier_rationale: "Tier 3 because the installation.created user action changes what the database looks like afterwards: inline membership writes stop and a durable `failed` row appears in `org_member_snapshot_state` when dispatch fails, per **Approval Tiers**."
commit_slots: 2
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "stacked_prs"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "CH-005 slice 1 shipped `record_dispatch_failed` with no caller. This seam is slice 2: it converts the `installation.created` handler from an inline member sync into a Membership-lane `OrgMaintenanceWorkflow` dispatch, wires the dispatch-failure path to `record_dispatch_failed`, and fixes the install-time workflow id so redelivered webhooks collapse to one run and never collide with the periodic schedule."
summary: "The `installation.created` handler enqueues a Membership-lane `OrgMaintenanceWorkflow` under an installation-scoped workflow id instead of syncing members inline, recording dispatch failures durably."
key_points:
  - "Install-time workflow id is `org_member_sync_{org_id}_install_{installation_id}`, kept distinct from the scheduler's `org_member_sync_{org}_scheduled` id."
  - "Only `Err` from the start helper is a dispatch failure; `Ok(WorkflowStart { started: false })` is a collapsed redelivery and writes nothing."
  - "The dispatch-failure branch is unreachable under the `integration` feature, so durability is verified at `record_installation_member_sync_failure` against a real DB."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags: ["temporal_dispatch", "webhook_behavior_change", "durable_state_write"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - Enqueue-only installation.created member sync

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Installing the GitHub App no longer syncs the organization's member list while
GitHub waits for a webhook response; it hands that work to the background
Membership sync instead. This closes issue #341, where a redelivered install
event ran two concurrent member syncs for one org and a large-org install blew
past GitHub's ~10s delivery budget. Operators will see member rows appear
shortly after install rather than during it, and the team import that follows
the install is unaffected.

Tier 3, appended. The risky change is that the `installation.created` user
action now writes a `failed` row into `org_member_snapshot_state` when the
background job cannot be started, and stops writing membership rows inline;
the entry carrying it is `crates/relay-api/src/routes/webhooks.rs` →
`record_installation_member_sync_failure`. Blast radius is the
`installation.created` path only: `auto_join_installation_sender` rows, the
team-import start, `handle_installation_deleted`, `handle_member_removed`, and
`handle_repository_renamed` are untouched, and no `crates/relay-worker` file
changes.

## Discovery Summary

- `record_dispatch_failed` is already shipped (`d84f2c1b7`) with no production
  caller, and its doc comment names this seam as the caller it is waiting for.
- Duplicate starts are **not** errors: `execute_workflow` maps Temporal's
  "workflow already started" to `Ok(WorkflowStart { started: false })`.
  "Dispatch failed" therefore means `Err(TemporalError)` and nothing else, or
  every collapsed redelivery would write a spurious `failed` row.
- `record_installation_member_sync_failure` (:2704-2718) performs no DB write
  today — it is `tracing::warn!` plus `relay_errors::capture_message`. FR-6's
  enqueue-window guarantee cannot be met by rewiring the caller alone; the
  recorder itself must gain the durable write.
- Under the `integration` cargo feature `execute_workflow` is compiled as a
  no-op returning `Ok(WorkflowStart { started: true })`. The dispatch-failure
  branch is unreachable from `finish_installation_created_import` in the
  integration suite, so the durable half must be tested at the recorder rather
  than through the handler.
- The existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  asserts a failure at the token-fetch call. This seam deletes that call, so
  the test asserts a behavior that will no longer exist and must be repurposed.
- `use relay_github::org_api::OrgApiClient;` (:59) and
  `use crate::routes::onboarding::sync_membership_snapshot;` (:71) are
  referenced only inside `sync_installation_created_members` and become unused.
  `require_app_auth` stays imported: :2834 on the `member_removed` path still
  calls it.
- The worker's pre-`record_started` window (`src/core/sync_org_members.rs`
  lines ~40-102) still fails without a `record_failed` call. That hole is on
  the worker path and is not this seam's half of FR-6.
- `crates/relay-db/src/repos/org_member_snapshot_state.rs` uses runtime
  `sqlx::query` forms, and this seam adds no query string, so
  `docs/dev/testing.md:177-190` does not trigger.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` extracts the reuse policy
  hardcoded at `temporal.rs:412` into a pure, unit-tested function with no
  behavior change. `c2` replaces the inline member sync in
  `finish_installation_created_import`'s first step with a Membership-lane
  `OrgMaintenanceWorkflow` dispatch, makes
  `record_installation_member_sync_failure` write through
  `record_dispatch_failed`, and updates tests and the workflow catalog.
- **Checklist coverage**: CH-005. Slice 1 (seam 0004) delivered
  `record_dispatch_failed`; this slice delivers its caller and completes the
  item.
- **Explicit non-scope**: worker-side `record_started` / `record_failed` /
  `record_completed` semantics; the worker's pre-`record_started` failure
  window; the scheduler's 24h Membership schedule and its workflow id; the
  Teams and Billing lanes; the team-import start helper
  `execute_import_org_teams_workflow`; `auto_join_installation_sender`.
- **Why this is not smaller**: `c2` cannot be split. Removing the inline sync
  without the dispatch would silently stop syncing members, and adding the
  dispatch without the `record_dispatch_failed` wiring would ship an
  enqueue window with no durable state, violating FR-6 at the commit boundary.
  `c1` is separable because extracting the policy constant compiles and passes
  with the existing call site unchanged.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** — "anything that changes what the
  database looks like after a user action". Installing the app is a user
  action; after this seam that action writes zero membership rows from the
  sync step and can write a `failed` row into `org_member_snapshot_state`
  through `record_dispatch_failed`. The seam also changes Temporal dispatch
  behavior on a webhook path, so no lower tier applies.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, covering both declared slots. After implementation,
  report-reviewer approval plus a `/discuss` human approval before the final
  commit and any publication.
- **Risk alignment**: every row in the risk matrix below is a consequence of
  the one concern this seam carries — where install-time member sync runs and
  how its failure is recorded. Nothing independent is bundled in, so the tier
  is driven by that single surface and a split would not lower it.

## Design Decisions

### D1 — Install-time workflow id

- **Options considered**: (a) `org_member_sync_{org_id}_install_{installation_id}`;
  (b) `org_member_sync_{org_id}_install_{delivery_id}`;
  (c) a fixed `org_member_sync_{org_id}_installation_created`.
- **Approach chosen**: (a), built by a pure function in `temporal.rs`.
- **Rationale**: the id is the idempotency boundary per
  `docs/dev/temporal.md:164-167`, and the boundary this seam needs is "one
  member sync per installation". (b) loses because GitHub stamps every
  redelivery with a new `X-GitHub-Delivery` id, so a delivery-scoped id
  reproduces #341 exactly — the redelivered event starts a second run. (c)
  loses because `RejectDuplicate` rejects a start whenever any prior run,
  open **or closed**, used that id; an org that uninstalls and reinstalls
  would be permanently unable to run an install-time sync. Installation ids
  are fresh per install, so (a) collapses redeliveries and still admits
  reinstalls. The `org_member_sync_` prefix and org segment mirror the
  scheduler's `org_member_sync_{org}_scheduled`; the `_install_` segment is
  what makes the two ids provably distinct, satisfying the locked CH-005
  decision.

### D2 — Reuse policy for the install-time start

- **Options considered**: (a) reuse `execute_org_maintenance_workflow`
  unchanged with its hardcoded `RejectDuplicate`; (b) add a policy parameter
  and pass `AllowDuplicate` for install-time runs.
- **Approach chosen**: (a).
- **Rationale**: with an installation-scoped id, `RejectDuplicate` gives
  exactly one member sync per installation for all time. (b) loses because
  `AllowDuplicate` only blocks *concurrent* open runs: a redelivery arriving
  after the first run closed would start a redundant full snapshot sync and
  produce a second `record_started`/`record_completed` pair for one install
  event. (b) also forces a signature change on a helper the scheduled path
  does not need changed. The cost of (a) — a permanently failed install-time
  run cannot be retried under the same id — is accepted because the 24h
  Membership schedule runs under a different id and is the recovery path
  (risk R3).

### D3 — Where the durable dispatch-failure write lives

- **Options considered**: (a) call `record_dispatch_failed` inside
  `record_installation_member_sync_failure`, making it `async`; (b) call it
  inline at the dispatch error site inside the enqueue function.
- **Approach chosen**: (a).
- **Rationale**: `finish_installation_created_import` already routes every
  `Err` from the member-sync step into `record_installation_member_sync_failure`
  and then proceeds to team import regardless. Putting the durable write
  behind that single sink keeps one failure path, keeps the unit-tested guard
  `non_blocking_install_member_sync_failure` in the loop, and guarantees that
  any future `Err` variant from the enqueue step is also durably recorded.
  (b) loses because it splits observability from durability across two call
  sites for no benefit today.

### D4 — Making the duplicate-start policy assertable

- **Options considered**: (a) assert the policy through an end-to-end
  integration test; (b) extract pure functions for the id and the policy and
  unit-test those, following the `summarize_session_workflow_id_reuse_policy()`
  precedent in the same file.
- **Approach chosen**: (b).
- **Rationale**: (a) is impossible — under the `integration` feature
  `execute_workflow` never contacts Temporal and always returns
  `Ok(WorkflowStart { started: true })`, so an end-to-end test can only prove a
  stubbed call happened, which the acceptance criterion explicitly rejects.
  (b) asserts the exact values production uses, because the extracted policy
  function replaces the literal at `temporal.rs:412` rather than duplicating
  it, and the id builder is the only construction site for the install-time id.

### D5 — Signature of the pure dispatch-outcome mapper

- **Options considered**: (a) the pure mapper takes
  `Result<WorkflowStart, TemporalError>`; (b) it takes
  `Result<WorkflowStart, String>` and the caller applies `.map_err` at the
  boundary.
- **Approach chosen**: (b).
- **Rationale**: the classification rule — `started: true` and
  `started: false` are both success, `Err` is the only failure — is the
  contestable behavior and must be unit-testable in
  `webhooks_tests.rs`, which has no DB and no Temporal. (a) makes the test
  depend on constructing a `TemporalError`, whose constructibility the Context
  Pack does not establish. (b) leaves only a `.map_err` string conversion
  untested, which carries no policy.

### D6 — Renaming the member-sync step

- **Options considered**: (a) keep `sync_installation_created_members` and
  change its body; (b) rename to
  `enqueue_installation_created_member_sync`.
- **Approach chosen**: (b).
- **Rationale**: `docs/dev/documentation.md` requires doc comments on touched
  functions to be accurate after the change, and a function named `sync_…`
  that performs no sync is inaccurate at the name level, which no doc comment
  repairs. The signature is unchanged, so `finish_installation_created_import`
  keeps its existing order and its `Err` plumbing.

### D7 — Keeping the `SyncOrgMembers` step gate

- **Approach chosen**: only reasonable approach — the enqueue stays behind the
  existing `InstallationCreatedSyncStep::SyncOrgMembers` check with its
  personal-account skip log.
- **Rationale**: the worker's Membership core performs a personal-org check
  before `record_started`, and an `Err` from that region propagates through
  `activities/sync_org_members.rs:50-67` with no `record_failed` call and is
  retried by Temporal. Enqueuing for a personal account would therefore
  produce a retry loop that never records anything.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

Add two pure functions next to `execute_org_maintenance_workflow`, following
the `summarize_session_workflow_id_reuse_policy()` precedent:

```rust
pub(crate) fn summarize_org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy;
pub(crate) fn installation_created_org_maintenance_workflow_id(org_id: &str, installation_id: i64) -> String;
```

- `summarize_org_maintenance_workflow_id_reuse_policy` returns
  `WorkflowIdReusePolicy::RejectDuplicate` and **replaces** the literal
  hardcoded at :412; `execute_org_maintenance_workflow` must call it rather
  than keep a second copy of the value. No behavior change (c1).
- `installation_created_org_maintenance_workflow_id` returns
  `org_member_sync_{org_id}_install_{installation_id}`. The `org_id` argument
  is the same string form carried in `OrgMaintenanceWorkflowInput.org_id`, so
  the id and the workflow input never disagree about which org the run is for.
- `execute_org_maintenance_workflow`'s signature is unchanged: it keeps taking
  `workflow_id: &str`, and keeps starting `TEMPORAL_WORKFLOW_ORG_MAINTENANCE`
  on `TEMPORAL_TASK_QUEUE_ADMIN`. The install-time caller passes the built id.
- Advances CH-005.

### `crates/relay-api/src/routes/webhooks.rs`

Replace `sync_installation_created_members` (:2655-2701) with:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>;
```

- Same early return as today when `sync_steps` lacks
  `InstallationCreatedSyncStep::SyncOrgMembers`: `Ok(())` plus the
  personal-account skip log.
- Otherwise builds
  `OrgMaintenanceWorkflowInput { org_id: <ctx.org_id as string>, triggered_by: Some("installation_created".into()), lanes: vec![OrgMaintenanceLane::Membership] }`.
  `triggered_by` matches the value
  `start_installation_created_org_teams_workflow` passes to
  `build_import_org_teams_request`, so both install-time runs are attributable
  to the same trigger. `lanes` is Membership only — Teams is started
  separately by `start_installation_created_org_teams_workflow` and Billing is
  out of scope.
- Calls `execute_org_maintenance_workflow(<config from state>, &workflow_id, &input)`
  with `workflow_id` from
  `installation_created_org_maintenance_workflow_id(org_id, ctx.installation_id)`.
- Performs **no** `require_app_auth`, no `get_installation_token`, no
  `OrgApiClient` construction, and no `sync_membership_snapshot` call.
- Delete the now-unused imports at :59 (`relay_github::org_api::OrgApiClient`)
  and :71 (`crate::routes::onboarding::sync_membership_snapshot`). Keep the
  `require_app_auth` import: :2834 on the `member_removed` path still uses it.

Add a pure classifier, unit-testable without a DB or Temporal:

```rust
fn installation_member_sync_dispatch_outcome(start: Result<WorkflowStart, String>) -> Result<(), String>;
```

- `Ok(WorkflowStart { started: true })` → `Ok(())`.
- `Ok(WorkflowStart { started: false })` → `Ok(())`. A rejected duplicate is a
  redelivery collapsing onto the run that already exists for this
  installation; it is the designed outcome and must not produce a `failed`
  row.
- `Err(reason)` → `Err(reason)`. The enqueue function applies the
  `TemporalError`-to-`String` conversion before calling this.

Change `record_installation_member_sync_failure` (:2704-2718) to:

```rust
async fn record_installation_member_sync_failure(
    state: &AppState,
    member_sync_result: &Result<(), String>,
    ctx: &InstallationCreatedImportContext<'_>,
);
```

- Keeps the existing `non_blocking_install_member_sync_failure` guard, the
  `tracing::warn!`, and `relay_errors::capture_message`. Level stays warning
  per `docs/dev/errors.md`; this is a deferred sync, not data loss.
- After those, calls
  `record_dispatch_failed(ctx.scope, <pool from state>, &reason)` where
  `reason` is `format!("installation.created member sync dispatch failed: {e}")`
  over the `Err` string.
- A `DbError` from `record_dispatch_failed` is logged and sent to
  `capture_message` at warning level, and is otherwise swallowed. The function
  still returns `()`. Required by FR-4: the `installation.created` response is
  success whenever the delivery was structurally valid.

Change `finish_installation_created_import` (:2601-2652) only where forced:

- Call the renamed enqueue function in the first step's position.
- `.await` the now-async `record_installation_member_sync_failure` and pass
  `state`.
- The empty-`sync_steps` early return, the `StartTeamWorkflow` early return,
  and the `start_and_log_installation_team_workflow` call keep their existing
  order and conditions. The enqueue `Err` must not short-circuit team import.
- `is_replay` handling is unchanged; redelivery idempotency now comes from the
  workflow id, not from the handler.

Advances CH-005.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

Doc-comment only. `record_dispatch_failed`'s comment currently reads *"Caller:
the installation.created enqueue path (wired by the next CH-005 seam)."* The
forward reference is stale once this seam lands; replace it with the actual
caller, `record_installation_member_sync_failure` in
`crates/relay-api/src/routes/webhooks.rs`. Required by
`docs/dev/documentation.md`. No signature, query, or behavior change.

### `docs/temporal-workflow-catalog.md`

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add
the install-time trigger: workflow id
`org_member_sync_{org_id}_install_{installation_id}`, `lanes: [Membership]`,
`triggered_by: "installation_created"`, reuse policy `RejectDuplicate`, and one
line stating that the install-time id is deliberately distinct from
`org_member_sync_{org}_scheduled` so the two never suppress each other.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Extract the hardcoded `RejectDuplicate` at `temporal.rs:412` into `summarize_org_maintenance_workflow_id_reuse_policy()` and call it from `execute_org_maintenance_workflow`; add its unit test. No behavior change. | `crates/relay-api/src/temporal.rs` (`execute_org_maintenance_workflow`, `summarize_org_maintenance_workflow_id_reuse_policy`, `mod tests`) | `./scripts/cargo-agent.sh test --changed` |
| c2 | Add the install-time workflow-id builder; convert the handler to enqueue-only; wire `record_dispatch_failed`; drop the two dead imports; update tests, the `record_dispatch_failed` doc comment, and the workflow catalog. | `crates/relay-api/src/temporal.rs`, `crates/relay-api/src/routes/webhooks.rs`, `crates/relay-api/src/routes/tests/webhooks_tests.rs`, `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`, `crates/relay-db/src/repos/org_member_snapshot_state.rs`, `docs/temporal-workflow-catalog.md` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` |

The id builder ships in c2, not c1, because it would be an uncalled function
in c1 and a dead-code warning. The policy extraction has a caller the moment
it exists, so it stands alone safely.

## Production Deploy Safety

- This branch must never reach `main` ahead of PR #402: the caller added here
  depends on `record_dispatch_failed`, shipped by seam 0004 at `d84f2c1b7` on
  the base branch. Stacking (PR targets `feat/rl301-ch-005-dispatch-failure-reset`)
  enforces that ordering, and the repo's merge-commit strategy preserves the
  two seams as distinct commits.
- No worker deploy is coupled to this one. The worker binary already registers
  `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` (release 2026.05),
  so the API can enqueue as soon as it is deployed.
- No schema change and no migration; `record_dispatch_failed` writes to the
  existing `org_member_snapshot_state` shape including the `members_removed`
  column from CH-003 (`5a1e9d0c3`).
- Rollback is a plain revert of this seam's commits, which restores the inline
  sync. Runs already enqueued complete normally under the worker, because
  nothing in the worker path changes.

## Test Plan

Unit — `crates/relay-api/src/temporal.rs` `mod tests`:

- `org_maintenance_workflow_id_reuse_policy_rejects_duplicate` — asserts
  `summarize_org_maintenance_workflow_id_reuse_policy()` is
  `WorkflowIdReusePolicy::RejectDuplicate`, which is the value
  `execute_org_maintenance_workflow` now passes. (c1)
- `installation_created_member_sync_workflow_id_is_distinct_from_scheduled` —
  asserts the built id equals `org_member_sync_{org}_install_{installation_id}`
  and is not equal to `org_member_sync_{org}_scheduled` for the same org.
  This is the locked CH-005 decision under test. (c2)
- `installation_created_member_sync_workflow_id_varies_by_installation` —
  asserts two installation ids for one org produce different workflow ids, so
  a reinstall is not blocked by the closed run of the previous installation.
  (c2)

Unit — `crates/relay-api/src/routes/tests/webhooks_tests.rs` (no DB):

- `installation_member_sync_duplicate_start_is_not_a_dispatch_failure` —
  `installation_member_sync_dispatch_outcome(Ok(WorkflowStart { started: false }))`
  is `Ok(())`. Together with the reuse-policy test this is the assertion the
  acceptance criterion demands: the redelivery policy is asserted, not a stub.
- `installation_member_sync_dispatch_error_is_a_failure` — an `Err` input maps
  to `Err` carrying the reason text.
- The `SyncOrgMembers` gate keeps its coverage from the existing
  `installation_created_sync_steps` tests; no new test is added for it, since
  the integration-feature no-op start makes "no dispatch happened"
  unobservable through the handler.

Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`
(`--features integration`):

- Rewrite `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  as `installation_created_enqueues_member_sync_without_github_or_db_calls_and_proceeds_to_team_import`.
  Keep `test_state_unreachable_app_auth` and `TestDb::lazy_unreachable_pool()`
  unchanged, call `finish_installation_created_import(state, ctx, false)`, and
  assert the `Ok` message contains "team import workflow started". The two
  unreachable resources are the assertion: the call can only succeed if the
  handler performs no installation-token fetch, no member-list call, and no
  member transaction. This is the acceptance check that inline work is gone.
- Add `install_member_sync_dispatch_failure_records_failed_snapshot_state`
  using `TestDb::new()` plus `test_state(pool)`, seeding the org with
  `OrgRepo::upsert_installation_from_webhook`, following the
  `self_onboarding_integration_tests.rs` real-DB pattern. Call
  `record_installation_member_sync_failure` with a synthetic
  `Err("...".to_string())` and assert `get_latest` returns `Some` with
  `status = failed`, a `failure_reason` containing the dispatch reason,
  `members_synced = 0`, and `members_removed = 0`. This test exists at the
  recorder rather than the handler because `execute_workflow` is a no-op
  returning `Ok(started: true)` under the `integration` feature, so the
  dispatch-failure branch is unreachable end to end.

Verification commands:

- c1: `./scripts/cargo-agent.sh test --changed`
- c2 acceptance gate: `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`
  (root `AGENTS.md`)
- `cargo doc --no-deps --workspace` — required by
  `docs/dev/documentation.md` because this seam edits doc comments on
  `record_dispatch_failed` and on every renamed or re-signed function in
  `webhooks.rs`.
- `cargo sqlx prepare` is **not** required: `docs/dev/testing.md:177-190`
  triggers on SQL changes including new runtime `sqlx::query` strings, and
  this seam adds none — `record_dispatch_failed` shipped in seam 0004.

Slow path — recommended, run once before the report gate:
`agent-tests/ftue.test.toml`. It drives the real `installation.created` install
flow against real Temporal and the worker, which is the only place the
dispatch, the admin task queue registration, and the worker's Membership lane
meet. Its assertions cover only `auto_join_installation_sender` memberships and
never read `org_member_snapshot_state`, so it should pass unchanged; a failure
there means the enqueue broke the install flow itself. No paddock file is
edited by this seam: `selected-member-invite-lifecycle.test.toml` polls for
`status = completed` on a path this seam does not change, and
`github-oauth-canonical-only.test.toml` has no install flow.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Install-time workflow id collides with `org_member_sync_{org}_scheduled` | The install run suppresses the periodic run or vice versa, violating the locked CH-005 decision | Agent must check instructions | Addressed — `_install_{installation_id}` segment; asserted by `installation_created_member_sync_workflow_id_is_distinct_from_scheduled` |
| Redelivered `installation.created` starts a second member sync | The #341 concurrent-double-sync regression returns | Agent may decide | Addressed — id keyed on `installation_id`, which is stable across redeliveries, plus `RejectDuplicate` |
| `Ok(WorkflowStart { started: false })` treated as a dispatch failure | Every collapsed redelivery writes a spurious `failed` row and pages on a healthy path | Agent must check instructions | Addressed — `installation_member_sync_dispatch_outcome` maps both `Ok` arms to success, unit-tested |
| A failed install-time run can never be retried, because `RejectDuplicate` also rejects closed ids | The org's member list stays stale after a one-off dispatch failure | Agent must confirm with user | Addressed — the 24h Membership schedule runs under a different id and is unaffected; accepted as the recovery path (D2) |
| `record_dispatch_failed` itself returns `DbError` | No durable row for that enqueue window, an FR-6 gap | Agent must check instructions | Addressed — logged and captured at warning level, webhook still responds success per FR-4; the residual gap is a DB outage, not a code path |
| Install-time run overlaps the periodic run for one org | Interleaved `record_started` / `record_completed` rows for a single org | Agent must check instructions | Deferred — worker-side snapshot-state semantics are explicit non-scope for CH-005 |
| Worker fails before `record_started` (`sync_org_members.rs` ~40-102) | No `record_failed` row; Temporal retries the activity | Agent may decide | Deferred — FR-6 assigns that window to the worker path, which this seam leaves untouched |
| Enqueue `Err` short-circuits before team import | Team import stops running on installs where member sync fails, breaking the checklist requirement | Agent may decide | Addressed — `finish_installation_created_import` ordering unchanged; asserted by the rewritten integration test |

## Dependencies

- Seam 0004 must be committed on `feat/rl301-ch-005-dispatch-failure-reset`
  (`d84f2c1b7`, PR #402). This seam's only new DB write calls
  `record_dispatch_failed`, which that seam introduced.
- Branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`.
- No migration, service, or environment prerequisite: the worker already
  registers `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN`, and the
  `members_removed` column landed with CH-003 (`5a1e9d0c3`).
