---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "installation.created enqueues the Membership-lane OrgMaintenanceWorkflow"
tier: 3
tier_rationale: "Tier 3 because installing the app changes what the database holds afterwards — inline membership writes stop and a durable `org_member_snapshot_state` failed row appears in the dispatch-failure window, per **Approval Tiers**."
commit_slots: 2
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Issue #341 was opened because a redelivered `installation.created` ran the inline member sync twice concurrently for one org, and because a large-org install ran past GitHub's ~10s delivery response budget. This seam removes the inline sync from the webhook handler and replaces it with a Temporal dispatch whose workflow id makes redeliveries idempotent, and it gives seam 0004's `record_dispatch_failed` its production caller so the enqueue window stops being a hole in FR-6."
summary: "The `installation.created` handler stops syncing members inline and instead starts the Membership-lane `OrgMaintenanceWorkflow`, durably recording a failed snapshot-state row when dispatch fails."
key_points:
  - "Install-time workflow id is `org_maintenance_workflow_{org_id}_installation_{installation_id}`, keyed on installation id so redeliveries dedupe and reinstalls do not."
  - "`RejectDuplicate` stays the reuse policy but moves out of the inline literal at temporal.rs:412 into a pure fn so tests assert the policy itself, not a stubbed call."
  - "Under the `integration` feature `execute_workflow` is a no-op returning success, so the dispatch-failure branch is factored into a directly callable fn to stay testable."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags: ["temporal", "webhook", "data-state"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0005 - installation.created enqueues the Membership-lane OrgMaintenanceWorkflow

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Installing the GitHub App no longer copies the org's member list inside the webhook request; it hands that work to the background worker that already runs the same sync on a daily schedule. This is the second and final slice of CH-005, and it closes issue #341: a redelivered install event used to run two member syncs at once, and a large org's install could blow past GitHub's ~10 second response budget. Operators will see member rows appear seconds after install rather than during it; the installing user's own membership still lands immediately and inline, and team import is unaffected.

**Tier 3.** The risky change is that `installation.created` stops writing membership rows inline and starts writing an `org_member_snapshot_state` row with `status = failed` when the workflow dispatch itself fails. It is carried by one Proposed Code Changes entry: `enqueue_installation_created_member_sync` in `crates/relay-api/src/routes/webhooks.rs`, replacing `sync_installation_created_members`. Blast radius: the `installation.created` path only — membership rows for the installing org are now written by the worker instead of the API, and one new `org_member_snapshot_state` row per failed dispatch. Out of scope: the worker's own sync and its `record_started`/`record_failed`/`record_completed` behavior, the periodic schedule, every other webhook handler, and all database schema.

## Discovery Summary

- `record_dispatch_failed` already exists at commit `d84f2c1b7` with no production caller, and its doc comment names this seam as the caller that arrives next. This seam supplies that caller and makes the comment true.
- `execute_org_maintenance_workflow` already exists in `crates/relay-api/src/temporal.rs` and already targets `TEMPORAL_WORKFLOW_ORG_MAINTENANCE` on `TEMPORAL_TASK_QUEUE_ADMIN`. The worker has registered `OrgMaintenanceWorkflow` on that queue since release 2026.05. No new Temporal plumbing is needed — only a workflow id, an input, and a call site.
- Surprise, and the reason the test plan is shaped the way it is: under the `integration` cargo feature `execute_workflow` is compiled as a no-op returning `Ok(WorkflowStart { started: true })`. No cargo test — unit or integration — can make dispatch fail. The dispatch-failure branch is therefore given its own named function so a real-DB test can call it directly.
- Second surprise: the existing test `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import` gets its failure from an unreachable GitHub base URL failing the installation-token fetch. After this seam there is no token fetch on this path, so that test can no longer fail the way it asserts. It must be rewritten, and its rewritten form becomes the proof that no GitHub call remains.
- `execute_workflow` maps Temporal's "workflow already started" error to `Ok(WorkflowStart { started: false })`. A rejected duplicate is therefore an `Ok` the call site must classify, not an error it can pass through.
- The scheduled workflow id `org_member_sync_{org}_scheduled` (worker `src/scheduler.rs:626-637`) does not begin with the workflow name in snake_case, so it predates or diverges from `docs/dev/temporal.md:164-167`. That worker file is not in this seam's likely-touches, so the divergence is left alone and the new id follows the documented rule.
- `sync_installation_created_members` is the only reference to `use relay_github::org_api::OrgApiClient;` (webhooks.rs:59) and `use crate::routes::onboarding::sync_membership_snapshot;` (webhooks.rs:71). `require_app_auth` has a second caller at :2834 on the `member_removed` path and must survive.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` extracts the hardcoded `WorkflowIdReusePolicy::RejectDuplicate` at `crates/relay-api/src/temporal.rs:412` into a pure, unit-tested function with no behavior change. `c2` replaces the inline member sync in `installation.created` with a Membership-lane `OrgMaintenanceWorkflow` dispatch, records dispatch failures through `record_dispatch_failed`, updates the touched doc comments and the workflow catalog, and rewrites the affected tests.
- **Checklist coverage**: CH-005. Together with seam 0004 this completes the item.
- **Explicit non-scope**: the worker's `src/core/sync_org_members.rs` pre-`record_started` failure window, in which errors propagate through `src/activities/sync_org_members.rs:50-67` with no `record_failed` call and Temporal retries — that is the worker path FR-6 already delegates to the worker, and no worker file is touched. Also out of scope: the scheduled workflow id, the 24h schedule and its jitter, any `org_member_snapshot_state` schema change, and adding an `org_member_snapshot_state` assertion to `agent-tests/ftue.test.toml` (that suite deliberately asserts only the `auto_join_installation_sender` memberships today, and widening it is a separate change).
- **Why this is not smaller**: the enqueue and the dispatch-failure recording cannot be separate seams. Shipping the enqueue without the recording puts a period in production where a failed dispatch leaves no durable state at all — the exact gap FR-6 assigns to CH-005 — because the inline path that used to leave a partial snapshot is gone. Shipping the recording without the enqueue is seam 0004, already done. Within the seam, `c1` is separable because the policy extraction has no behavior change and no dependency on the webhook rewire; it is not separable into its own seam because its only purpose is to make `c2`'s acceptance assertion possible.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** puts "anything that changes what the database looks like after a user action" at Tier 3. Installing the GitHub App is a user action, and after this seam it (a) no longer writes the org's membership rows during the request and (b) writes an `org_member_snapshot_state` row with `status = failed`, `members_synced = 0`, `members_removed = 0` when dispatch fails. Both are changes to post-action database state.
- **Gate impact**: plan requires seam-plan-reviewer approval plus a `/discuss` human plan approval before implementation, and that approval covers both declared slots. Report requires report-reviewer approval plus a `/discuss` human approval before the final commit and any publication. Slot `c1` records `committing`/`committed --slot c1` against this plan with the `seams verify --seam 0005 --slot c1` run id as evidence; `c2` is the ordinary report-owned commit.
- **Risk alignment**: the matrix below concentrates on two things — the reuse-policy consequence (a failed install-time run cannot be retried under the same installation id until the 24h schedule fires) and the dispatch-failure durability path. Both are single-surface concerns on the `installation.created` handler, so this is one tier-3 seam and not a bundle of independent concerns.

## Design Decisions

### 1. Install-time workflow id

- **Options considered**: (a) `org_maintenance_workflow_{org_id}_installation_{installation_id}`; (b) mirror the sibling naming with `org_member_sync_{org}_installation_created`; (c) include the delivery id, e.g. `..._{delivery_id}`; (d) key on org id alone, e.g. `org_maintenance_workflow_{org_id}_installation_created`.
- **Approach chosen**: (a).
- **Rationale**: `docs/dev/temporal.md:164-167` requires the id to start with the workflow name in snake_case followed by the business identifiers that give the run its idempotency boundary. `OrgMaintenanceWorkflow` in snake_case is `org_maintenance_workflow`, so (b) violates the documented rule; the scheduled id already violates it, but that id lives in a worker file this seam does not touch and copying a divergence forward is not a reason. (c) loses because GitHub assigns a new `X-GitHub-Delivery` id to every redelivery of the same event, so a delivery-keyed id would start a second run on redelivery — that is precisely the concurrent double sync that opened #341. (d) loses because uninstalling and reinstalling the app assigns a fresh installation id, and under `RejectDuplicate` an org-keyed id would refuse the reinstall's sync forever against the closed run from the first install. Installation id is the correct idempotency boundary: it is stable across redeliveries of one install and fresh across reinstalls. The locked CH-005 decision — the install-time id must be distinct from the scheduled id — is satisfied structurally, because `org_maintenance_workflow_` and `org_member_sync_` are different literal prefixes and no org id can make the two strings equal.

### 2. Keep `RejectDuplicate`, but extract it

- **Options considered**: (a) leave the literal at `temporal.rs:412` and assert dispatch behavior only through the call site; (b) extract the policy into a pure function used at :412 and unit-test the function; (c) change the policy to `AllowDuplicate` for install-time starts.
- **Approach chosen**: (b).
- **Rationale**: the acceptance criterion demands tests that assert the workflow-id reuse and duplicate-start policy, "not merely that a stubbed call happened", and under the `integration` feature the stub is all a test can otherwise observe. `summarize_session_workflow_id_reuse_policy()` in the same file is the precedent: a pure extracted fn returning that workflow's reuse policy, covered by `summarize_session_workflow_allows_closed_retry` in the file's `mod tests`. (a) leaves nothing assertable. (c) loses on both correctness and blast radius: `AllowDuplicate` blocks only concurrent open runs, so a redelivery arriving after the first run closed would start a second full member sync, and changing the policy inside `execute_org_maintenance_workflow` would change it for every existing caller of that helper, which this seam has no mandate to touch.
- **Accepted consequence**: `RejectDuplicate` rejects a start whenever any prior run with the same id exists, open or closed. An install-time run that fails is therefore not retryable by redelivering the webhook. Recovery is the 24h Membership schedule, whose id is different and unaffected. This is carried explicitly to the human gate.

### 3. Duplicate rejection is success, not failure

- **Options considered**: (a) treat `Ok(WorkflowStart { started: false })` as success — log, no durable write, no Sentry; (b) treat it as a member-sync failure and call `record_dispatch_failed`.
- **Approach chosen**: (a).
- **Rationale**: FR-6 assigns CH-005 "the enqueue window (dispatch failed before any run started)". A duplicate rejection means a run for this installation already exists, so the enqueue window never opened and the worker path owns that run's `record_started`/`record_failed`/`record_completed` state. (b) is actively harmful: `record_dispatch_failed` writes a *fresh* failed row with `members_synced = 0` and `members_removed = 0`, so recording it on a duplicate would overwrite the visible state of a run that is in progress or already completed successfully.

### 4. Where the durable write lives

- **Options considered**: (a) make the existing `record_installation_member_sync_failure` (:2704-2718) async and add the `record_dispatch_failed` call inside it; (b) write the durable row at the dispatch-failure site, in a dedicated async fn, and leave `record_installation_member_sync_failure` untouched.
- **Approach chosen**: (b).
- **Rationale**: `record_installation_member_sync_failure` gates its `tracing::warn!` and `relay_errors::capture_message` behind the unit-tested guard `non_blocking_install_member_sync_failure`. Durable state must not inherit that gate — FR-6 says member-sync failures *always* leave durable state, so a suppressed warning must still produce a `failed` row. Putting the write inside that function under (a) would either couple it to the guard or require an awkward split inside a function whose synchronous signature and guard are already covered by existing unit tests. (b) also gives the failure branch a name a test can call directly, which is the only way to exercise it given that `execute_workflow` is a no-op under the `integration` feature.
- **Pinned invariant**: on dispatch failure the durable write is unconditional; `non_blocking_install_member_sync_failure` governs only warning and Sentry emission, and neither this seam's write nor its return value consults it.

### 5. Rename rather than repurpose the sync function

- **Options considered**: (a) keep the name `sync_installation_created_members` and change its body; (b) rename it to `enqueue_installation_created_member_sync`.
- **Approach chosen**: (b).
- **Rationale**: after this seam the function performs no sync — it starts one elsewhere. `docs/dev/documentation.md` requires doc comments on touched functions to be accurate after the change, and a function named `sync_...` that only enqueues is a name that lies to every future reader of `finish_installation_created_import`. The rename is free: the function is called exactly once, at :2601-2652.

### 6. Dispatch stays at the same point in the handler

- **Options considered**: (a) keep the call where `sync_installation_created_members` is called today, after `auto_join_installation_sender` and before the team-import step; (b) move the dispatch earlier, before `auto_join_installation_sender`, to shorten the webhook's critical path.
- **Approach chosen**: (a) — the only reasonable choice, stated because the alternative looks attractive.
- **Rationale**: `auto_join_installation_sender` writes the installing sender's membership rows synchronously. Under (a) those rows are committed before dispatch, so the worker's snapshot sync can never observe the org without them. Under (b) the worker's member snapshot could race the sender's rows and reconcile them away. The latency saved by (b) is a few synchronous row writes and does not address the ~10s budget problem, which was the member-list fetch.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs` (CH-005)

Two new functions, both pure, both with the same visibility `execute_org_maintenance_workflow` already has in this module.

```rust
fn summarize_org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy

fn build_installation_created_member_sync_request(
    org_id: &str,
    installation_id: i64,
) -> (String, OrgMaintenanceWorkflowInput)
```

- `summarize_org_maintenance_workflow_id_reuse_policy` returns `WorkflowIdReusePolicy::RejectDuplicate`. `execute_org_maintenance_workflow` calls it in place of the literal currently inline at :412. No behavior change; this is slot `c1`.
- `build_installation_created_member_sync_request` returns the workflow id `org_maintenance_workflow_{org_id}_installation_{installation_id}` and the input `OrgMaintenanceWorkflowInput { org_id: org_id.to_owned(), triggered_by: Some("installation_created"), lanes: vec![OrgMaintenanceLane::Membership] }`.
- Lanes are `[Membership]` and nothing else. The Teams lane is not included because team import on this path runs through `start_installation_created_org_teams_workflow` and `execute_import_org_teams_workflow`; adding `Teams` here would start team work twice per install.
- `triggered_by` is `Some("installation_created")`, matching the string `start_installation_created_org_teams_workflow` already passes to `build_import_org_teams_request` for the same trigger, and distinguishing these runs from the schedule's `Some("temporal_schedule")`.
- Returning the id and the input from one function is the mechanism that keeps them consistent: the `org_id` embedded in the workflow id and the `org_id` in the input are the same argument, so they cannot drift.
- The pack does not fix how `OrgId` renders as a string. The decision rule: the caller forms the org string exactly once and passes it to this function, which uses it for both the id and the input — the implementer picks the conversion that `OrgMaintenanceWorkflowInput.org_id` already requires at any existing construction site, and does not introduce a second conversion.

### `crates/relay-api/src/routes/webhooks.rs` (CH-005)

**`sync_installation_created_members` → `enqueue_installation_created_member_sync`**, same signature shape:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>
```

- Unchanged from today: the early `Ok(())` return with the personal-account skip log when `sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers`.
- Removed entirely: the `require_app_auth(state)` call, the `get_installation_token` fetch (:2670-2673), the `relay_github::org_api::OrgApiClient` construction, and the inline `sync_membership_snapshot(...)` run. After this seam the `installation.created` path performs no installation-token fetch, no member-list fetch, and no membership transaction.
- Added: build the request with `build_installation_created_member_sync_request` from `ctx.org_id` and `ctx.installation_id`, then call `execute_org_maintenance_workflow(config, &workflow_id, &input)`. The `&AppConfig` comes from `state` via the same accessor `start_installation_created_org_teams_workflow` already uses for `execute_import_org_teams_workflow`; no new config plumbing.
- Result mapping, exhaustive:
  - `Ok(start)` with `start.started == true` → `Ok(())`, plus one `tracing::info!` carrying `ctx.delivery_id`, `ctx.account_login`, and the workflow id.
  - `Ok(start)` with `start.started == false` → `Ok(())`, plus one `tracing::info!` marking the duplicate rejection. No database write. No `capture_message`. See Design Decision 3.
  - `Err(TemporalError)` → `Err(record_installation_created_dispatch_failure(...).await)`.
- The function never propagates a `DbError` or a `TemporalError` outward; its error type stays `String` so `finish_installation_created_import` and the webhook response are unchanged, satisfying FR-4.

**New: `record_installation_created_dispatch_failure`**

```rust
async fn record_installation_created_dispatch_failure(
    scope: &TenantScope,
    pool: &PgPool,
    dispatch_error: &str,
) -> String
```

- Builds `reason = format!("installation_created dispatch failed: {dispatch_error}")` and calls `record_dispatch_failed(scope, pool, &reason)`.
- Returns `reason` on `Ok`. On `Err(db_err)` returns `format!("{reason}; durable record failed: {db_err}")` — the durable write failing is reported through the returned error string and the existing warn/Sentry path, and never fails the webhook.
- Returns `String`, not `Result`, by design: there is no caller that could act on a `Result` here without violating FR-4.
- The `pool` and `&TenantScope` come from `state` and `ctx.scope` at the call site, using the same pool accessor the file's other repo calls already use (for example the `OrgRepo::mark_uninstalled` call in `handle_installation_deleted`).

**`finish_installation_created_import` (:2601-2652)** — the only change is the callee name on the `let member_sync_result = ...` line. Order is unchanged: empty-`sync_steps` warn and early return, member-sync step, `record_installation_member_sync_failure(&member_sync_result, &ctx)` on `Err`, the `StartTeamWorkflow` early return, then `start_and_log_installation_team_workflow`. Team import therefore still starts regardless of the member-sync outcome, and the "team import workflow started" message is unaffected.

**`record_installation_member_sync_failure` (:2704-2718)** — unchanged. It stays synchronous, stays behind `non_blocking_install_member_sync_failure`, stays at `capture_message`'s default warning level per `docs/dev/errors.md`, and still performs no database write.

**Imports** — remove `use relay_github::org_api::OrgApiClient;` (:59) and `use crate::routes::onboarding::sync_membership_snapshot;` (:71); the pack establishes that both are referenced only inside the function being rewritten. Keep `require_app_auth`'s import: it still has the caller at :2834 on the `member_removed` path. Add whatever `crates/relay-jobs` and `temporal` items the new call needs. A clean build with no unused-import warnings is part of the acceptance evidence that no inline GitHub work remains.

**Doc comments** — `enqueue_installation_created_member_sync` and `record_installation_created_dispatch_failure` get doc comments stating what they do after the change, per `docs/dev/documentation.md`.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs` (CH-005)

Doc-comment only; no code and no SQL change. `record_dispatch_failed`'s comment currently reads "Caller: the installation.created enqueue path (wired by the next CH-005 seam)." That sentence becomes false the moment this seam lands. Replace it with the actual caller — `enqueue_installation_created_member_sync` in `crates/relay-api/src/routes/webhooks.rs`, via `record_installation_created_dispatch_failure` — and state the condition: workflow dispatch failed before any run started.

### `docs/temporal-workflow-catalog.md` (CH-005)

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add the install-time trigger alongside it: workflow id `org_maintenance_workflow_{org_id}_installation_{installation_id}`, lanes `[Membership]`, `triggered_by: "installation_created"`, task queue `TEMPORAL_TASK_QUEUE_ADMIN`, reuse policy `RejectDuplicate`. State the two facts an on-call reader needs: the id is deliberately distinct from the schedule's `org_member_sync_{org}_scheduled` so the two can never suppress each other, and because `RejectDuplicate` covers closed runs, a failed install-time run is not retried by redelivering the webhook — the 24h schedule is the recovery path.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Extract the `RejectDuplicate` literal at temporal.rs:412 into `summarize_org_maintenance_workflow_id_reuse_policy`, with its unit test. No behavior change. | `crates/relay-api/src/temporal.rs` (`summarize_org_maintenance_workflow_id_reuse_policy`, `execute_org_maintenance_workflow`) | `./scripts/cargo-agent.sh test --changed` |
| c2 | Add the request builder, rewire `installation.created` to enqueue, record dispatch failures durably, update doc comments, catalog, and tests. | `crates/relay-api/src/temporal.rs` (`build_installation_created_member_sync_request`), `crates/relay-api/src/routes/webhooks.rs` (`enqueue_installation_created_member_sync`, `record_installation_created_dispatch_failure`, `finish_installation_created_import`), `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`, `crates/relay-db/src/repos/org_member_snapshot_state.rs`, `docs/temporal-workflow-catalog.md` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` |

## Production Deploy Safety

- Stacked per **Branching Strategy**: branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`, PR targets that branch, and this PR must not merge before PR #402. Merging it first would ship a call to `record_dispatch_failed` that does not exist on `main`.
- No schema change, no migration, no `.sqlx` change. Deploy order between API and worker does not matter: the worker has registered `OrgMaintenanceWorkflow` for all lanes on `TEMPORAL_TASK_QUEUE_ADMIN` since release 2026.05, so an API deployed ahead of anything else enqueues onto a queue that is already being served.
- Rollback is a plain revert. The reverted API resumes inline sync; any workflow already started completes on its own and writes its own snapshot state through the worker path. No half-state to clean up.
- Behavior change visible in production immediately on deploy: `installation.created` responses stop carrying the member-sync work, and member rows for a new install appear asynchronously.

## Test Plan

Unit tests, `crates/relay-api/src/temporal.rs` `mod tests` — no DB, no Temporal, mirroring `summarize_session_workflow_allows_closed_retry`:

- `org_maintenance_workflow_rejects_duplicate_ids_including_closed_runs` — `summarize_org_maintenance_workflow_id_reuse_policy()` returns `WorkflowIdReusePolicy::RejectDuplicate`. This is the assertion the acceptance criterion demands about the reuse policy itself. Belongs to slot `c1`.
- `installation_created_workflow_id_differs_from_scheduled_id` — for one org, the built id starts with `org_maintenance_workflow_` and is not equal to `org_member_sync_{org}_scheduled` formed for the same org. Encodes the locked CH-005 decision.
- `installation_created_workflow_id_is_stable_across_redeliveries` — same org and same installation id produce byte-identical ids, and the id contains no delivery-id component. This is the duplicate-start assertion: identical ids plus `RejectDuplicate` is what makes a redelivery a rejected duplicate.
- `installation_created_workflow_id_changes_on_reinstall` — same org, different installation id, different ids. Proves a reinstall is not permanently suppressed.
- `installation_created_request_targets_membership_lane_only` — `lanes == [OrgMaintenanceLane::Membership]`, `triggered_by == Some("installation_created")`, and `input.org_id` matches the org component of the returned id.

Integration tests, `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`, `integration` feature:

- Rewrite `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import` as `installation_created_enqueue_skips_github_and_starts_team_import`. It keeps `test_state_unreachable_app_auth` and `TestDb::lazy_unreachable_pool()`, calls `finish_installation_created_import(state, ctx, false)`, and expects the member-sync step to succeed and the "team import workflow started" message to appear. The unreachable GitHub base URL is now load-bearing in the opposite direction: success proves no installation-token or member-list call remains. The lazy unreachable pool is also load-bearing — it passes only because the successful enqueue path performs zero database access.
- Add `installation_created_dispatch_failure_records_failed_snapshot_state`, using the real-DB pattern from the sibling `self_onboarding_integration_tests.rs`: `TestDb::new()` plus `test_state(pool)`, seeding the org with `OrgRepo::upsert_installation_from_webhook`. It calls `record_installation_created_dispatch_failure` directly with a representative dispatch error and asserts `get_latest` returns `status = failed`, a `failure_reason` containing `installation_created dispatch failed`, `members_synced == 0`, and `members_removed == 0`. Direct invocation is required, not preferred: `execute_workflow` is a no-op returning `Ok(WorkflowStart { started: true })` under this feature, so no test can drive a dispatch failure through the handler.
- Add `installation_created_dispatch_failure_is_non_blocking_and_proceeds_to_team_import` if and only if the implementer can produce a dispatch `Err` through the handler without adding production fault-injection code. If not, do not add it — the FR-4 half is already covered by the rewritten test above plus the unchanged control flow in `finish_installation_created_import`, and adding a production hook solely to reach the branch is out of scope.

Unchanged and expected to pass without edits: the `installation_created_sync_steps` and `non_blocking_install_member_sync_failure` unit tests in `crates/relay-api/src/routes/tests/webhooks_tests.rs`. Their passing unmodified is the evidence that step gating and failure-suppression semantics were not disturbed.

Verification commands:

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — the acceptance gate from the root `AGENTS.md`.
- `cargo doc --no-deps --workspace` — required by `docs/dev/documentation.md` because doc comments on touched functions change in both `webhooks.rs` and `org_member_snapshot_state.rs`.
- `cargo sqlx prepare --workspace -- --tests --features integration` — run once as a guard and expect a zero `.sqlx` diff. This seam adds no `sqlx::query` string; a non-zero diff means the implementer added SQL the plan did not authorize.

Slow path: **recommended**, one suite. Run `agent-tests/ftue.test.toml`, which drives the real `installation.created` install flow against real Temporal and the worker. It is the only surface that can show the enqueue actually reaching a registered worker on `TEMPORAL_TASK_QUEUE_ADMIN`, because every cargo-level test runs against the `integration` no-op `execute_workflow`. Its existing assertions — the `auto_join_installation_sender` memberships, no `org_member_snapshot_state` read — remain correct and unchanged, and their passing is the FR-4 end-to-end check. `agent-tests/selected-member-invite-lifecycle.test.toml` does not exercise the install flow and is not required for this seam.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An install-time run fails, and `RejectDuplicate` refuses every later start under the same installation id because the closed run exists | The org's members do not sync until the 24h Membership schedule fires; redelivering the webhook does not help | Agent must confirm with user | Addressed — accepted trade-off, documented in the catalog entry, raised explicitly at the Tier 3 human gate |
| The enqueued Membership run reconciles away the installing sender's membership rows | The installer loses access to the org they just installed into | Agent may decide | Addressed — dispatch stays after `auto_join_installation_sender`, so those rows are committed before the workflow can start |
| `record_dispatch_failed` itself returns `DbError` after a dispatch failure | That delivery leaves no durable failure state, an FR-6 gap for one event | Agent must check instructions | Addressed — folded into the returned error string, surfaced through `record_installation_member_sync_failure` at `capture_message`'s default warning level per `docs/dev/errors.md`; never fails the webhook, per FR-4 |
| A duplicate rejection is treated as a failure and writes a fresh `failed` row | A completed or in-progress snapshot state is overwritten with `members_synced = 0`, corrupting the operator's view | Agent may decide | Addressed — Design Decision 3 pins `started == false` as success with no database write |
| The `integration` feature's no-op `execute_workflow` makes the dispatch-failure branch unreachable in cargo tests | The durable-recording path ships untested | Agent may decide | Addressed — the branch is a named async fn a real-DB test calls directly |
| The rewritten integration test passes for the wrong reason, e.g. the member-sync step is skipped rather than enqueued | Green tests over a handler that silently does nothing | Agent may decide | Addressed — the test asserts through `finish_installation_created_import` with `SyncOrgMembers` present, and the unit tests assert the request's lanes and `triggered_by` independently |
| A deploy environment runs an API with this change against a worker not serving `TEMPORAL_TASK_QUEUE_ADMIN` | Dispatch returns `Ok`, no sync ever runs, no failure recorded | Agent must confirm with user | Addressed — the worker has registered `OrgMaintenanceWorkflow` on that queue since release 2026.05; `agent-tests/ftue.test.toml` exercises the real path |
| An unused-import or dead-code warning is suppressed instead of the inline sync code being removed | The handler still links GitHub client code on this path, breaking the acceptance criterion | Agent may decide | Addressed — removal of webhooks.rs:59 and :71 is pinned, and `require_app_auth` is pinned as kept for :2834 |

## Dependencies

- Seam 0004 must be committed and present on the parent branch: `record_dispatch_failed` shipped at `d84f2c1b7` on `feat/rl301-ch-005-dispatch-failure-reset`, and this seam is its first production caller.
- CH-003's `members_removed` column (`5a1e9d0c3`) must be in the stack; the failure-path assertions read it via `get_latest`.
- PR #402 must merge before this seam's PR.
- The worker's `OrgMaintenanceWorkflow` registration on `TEMPORAL_TASK_QUEUE_ADMIN` (release 2026.05) must be live in every environment this deploys to.
