---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue Membership-lane OrgMaintenanceWorkflow from installation.created"
tier: 3
tier_rationale: "Tier 3 because installing the app now changes what org_member_snapshot_state contains after the user action, per **Approval Tiers** (\"anything that changes what the database looks like after a user action\")."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-install-member-sync"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from feat/rl301-ch-005-dispatch-failure-reset @ b3f81d42e; PR targets feat/rl301-ch-005-dispatch-failure-reset"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "CH-005 slice 1 shipped record_dispatch_failed with no caller; this seam is the second and final slice that wires it, replacing the inline installation.created member sync with a Temporal enqueue so a redelivered webhook cannot run two concurrent syncs and a large-org install cannot exceed GitHub's delivery response budget (issue #341)."
summary: "The installation.created handler stops syncing members inline and instead starts the Membership-lane OrgMaintenanceWorkflow under an install-scoped workflow id, recording a durable failed row when dispatch itself fails."
key_points:
  - "Install-time workflow id is org_member_sync_{org_id}_install_{installation_id}, disjoint from the scheduler's org_member_sync_{org}_scheduled id, under the existing RejectDuplicate policy."
  - "The API writes only record_dispatch_failed; record_started/record_completed/record_failed stay worker-owned, and no worker file is touched."
  - "Reuse policy, id distinctness, and duplicate-start handling are asserted through extracted pure functions, because the integration feature compiles execute_workflow as a no-op."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
  - agent-tests/ftue.test.toml
risk_flags:
  - webhook_behavior_change
  - temporal_dispatch
  - db_state_after_user_action
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-16"
---

# Seam Plan: 0005 - Enqueue Membership-lane OrgMaintenanceWorkflow from installation.created

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Installing the GitHub App no longer syncs the org's member list while GitHub
waits for a webhook response; it hands the sync to the background worker that
already runs the nightly member sync. This finishes CH-005 by giving the
already-shipped dispatch-failure reset operation its first and only caller, and
it closes issue #341, where a redelivered install event ran two member syncs at
once and a large-org install blew past GitHub's ~10s response budget.
Observably, members appear on the org shortly *after* install rather than
during it, and an install whose sync never started now leaves a visible failed
snapshot state instead of only a log line.

**Tier 3 detail.** The risky change is that a successful install now causes
`org_member_snapshot_state` rows to be written by the worker, and a failed
enqueue causes a `status = failed` row to be written by the API — where the old
inline path wrote no row at all on either outcome. The Proposed Code Changes
entry carrying it is `crates/relay-api/src/routes/webhooks.rs` →
`enqueue_installation_created_member_sync`. Blast radius: the
`installation.created` webhook path, the contents of `org_member_snapshot_state`
for newly installed orgs, and the set of `OrgMaintenanceWorkflow` runs on
`TEMPORAL_TASK_QUEUE_ADMIN`. Out of scope: the worker's own
`record_started`/`record_failed`/`record_completed` semantics, the periodic
schedule in `crates/relay-worker/src/scheduler.rs`, and any retry or backfill of
installs whose dispatch failed.

## Discovery Summary

- `record_dispatch_failed` (`crates/relay-db/src/repos/org_member_snapshot_state.rs`,
  commit `d84f2c1b7`) exists with no production caller, and its doc comment
  names this seam as the caller. That doc comment becomes false the moment the
  caller lands, so it is part of this seam's diff.
- `execute_org_maintenance_workflow` already exists in
  `crates/relay-api/src/temporal.rs` and already starts
  `TEMPORAL_WORKFLOW_ORG_MAINTENANCE` on `TEMPORAL_TASK_QUEUE_ADMIN`. No new
  Temporal client plumbing is needed; only a workflow id and an input value.
- The worker binary already registers `OrgMaintenanceWorkflow` for all lanes on
  `TEMPORAL_TASK_QUEUE_ADMIN` (shipped with the scheduled sync in release
  2026.05), so nothing on the worker side must ship before this seam.
- Surprise 1: `execute_workflow` maps Temporal's "workflow already started"
  error to `Ok(WorkflowStart { started: false })`. A duplicate start is
  therefore *not* an error, and the enqueue path must distinguish three
  outcomes, not two.
- Surprise 2: under the `integration` cargo feature `execute_workflow` is
  compiled as a no-op returning `Ok(WorkflowStart { started: true })`. No
  integration test can observe a dispatch failure or a duplicate start, which is
  exactly what acceptance says must be asserted "not merely that a stubbed call
  happened". This forces the reuse policy, the id, and the outcome mapping into
  pure functions with unit tests.
- Surprise 3: `WorkflowIdReusePolicy::RejectDuplicate` is hardcoded inline at
  `temporal.rs:412`, so a test of a policy-returning helper would assert
  something the production path does not read unless the literal is replaced by
  a call to that helper.
- Surprise 4: the worker's `sync_org_members` core runs org lookup, personal-org
  check, installation load, `external_slug` lookup, app-auth check, and token
  fetch (~lines 40-102) *before* `record_started` (~line 112), and failures in
  that prefix propagate with no `record_failed` call. A failing install-time run
  can therefore still leave no durable row after dispatch succeeded; that gap is
  worker-side and stays out of this seam per FR-6's "as the worker path already
  does".
- Surprise 5: the existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  depends on the token fetch failing against an unreachable GitHub base URL.
  After this seam that call is gone, so the test can no longer fail the way it
  asserts and must be rewritten rather than left green by accident.

## Seam Boundary

- **Smallest slice now**: one commit that replaces the body of the
  installation.created member-sync step with a Membership-lane
  `OrgMaintenanceWorkflow` enqueue, records `record_dispatch_failed` when
  dispatch returns `Err`, extracts the workflow-id builder, reuse-policy
  helper, and dispatch-outcome classifier as testable pure functions, and
  updates the tests, the `record_dispatch_failed` doc comment, the workflow
  catalog, and the FTUE e2e assertions to match.
- **Checklist coverage**: CH-005. With seam 0004 (`record_dispatch_failed`,
  `d84f2c1b7`) this completes the item.
- **Explicit non-scope**: the worker's `record_failed`/`record_started`
  semantics and the pre-`record_started` failure gap in
  `crates/relay-worker/src/core/sync_org_members.rs`; the scheduled trigger in
  `crates/relay-worker/src/scheduler.rs`; retry or operator backfill of orgs left
  in `status = failed` by a dispatch failure; the Sentry level and wording of
  `record_installation_member_sync_failure`; the shared `execute_workflow`
  duplicate-to-`Ok` mapping; the `member_removed` path's `require_app_auth`
  caller at `webhooks.rs:2834`.
- **Why this is not smaller**: splitting the temporal.rs helpers from the
  handler swap would land functions with no caller and a handler that still
  fetches installation tokens, so neither half is independently reviewable
  against the acceptance criteria. Splitting the test rewrite out would leave
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  asserting a token fetch that no longer happens.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 — "anything that changes what the
  database looks like after a user action". Installing the app previously wrote
  no `org_member_snapshot_state` row on any member-sync outcome; after this seam
  a dispatch failure writes a `failed` row from the API and a successful
  dispatch causes the worker to write `started` then `completed`/`failed`. It is
  also a webhook behavior change and a new Temporal workflow trigger.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation; report-reviewer approval plus a `/discuss` human approval
  before the final commit and any push or PR (per **Review Process**).
  Verification is verifier-owned and required before staging.
- **Risk alignment**: every row in the risk matrix below is a consequence of the
  single decision to move member sync off the request path. Nothing independent
  is bundled, so the tier is not inflated by aggregation.

## Design Decisions

### D1 — Install-time workflow id

- **Options considered**: (a) `org_member_sync_{org_id}_install_{installation_id}`;
  (b) `org_member_sync_{org_id}_install` with no installation id;
  (c) an id containing the delivery id, e.g.
  `org_member_sync_{org_id}_install_{delivery_id}`;
  (d) `org_maintenance_workflow_{org_id}_install_{installation_id}`, literally
  prefixed with the workflow name per `docs/dev/temporal.md:164-167`.
- **Approach chosen**: (a).
- **Rationale**: (c) loses outright — GitHub issues a new `X-GitHub-Delivery`
  id on every redelivery of the same event, so a delivery-scoped id gives every
  redelivery a fresh id and reproduces exactly the concurrent double sync that
  opened #341. (b) loses because uninstall-then-reinstall assigns a fresh
  installation id but would reuse the same workflow id, and
  `RejectDuplicate` rejects a start when any prior run *closed or open* used
  that id, so the reinstall's member sync would be permanently suppressed. (a)
  makes the idempotency boundary "this installation of this org", which is the
  business identity `docs/dev/temporal.md:164-167` asks for: redeliveries
  collapse onto one run, reinstalls get a new one. (d) follows the documented
  prefix rule literally but breaks sibling consistency with the shipped
  scheduled id `org_member_sync_{org}_scheduled`
  (`crates/relay-worker/src/scheduler.rs:626-637`); one workflow with two
  unrelated id prefixes is worse for operators grepping Temporal than one
  documented deviation, and this seam does not touch the worker to rename the
  scheduled id. The suffix also satisfies the locked CH-005 decision: an id
  ending in `_install_{i64}` can never equal one ending in `_scheduled`, so
  install-time and scheduled runs cannot collide or suppress each other.
- **Pinned**: the builder takes the org identifier as `&str` and the caller
  passes the same string it puts in `OrgMaintenanceWorkflowInput.org_id`, so the
  id and the input can never disagree about which org is being synced.

### D2 — Reuse policy

- **Options considered**: (a) keep `WorkflowIdReusePolicy::RejectDuplicate`;
  (b) switch this start to `AllowDuplicate`.
- **Approach chosen**: (a), unchanged.
- **Rationale**: `AllowDuplicate` only blocks a start while a prior run is open,
  so a redelivery arriving after the first run completed would start a second
  full member sync for the same installation — wasted GitHub API budget and a
  second member transaction for no new information. `RejectDuplicate` under the
  D1 id gives at most one install-time run per installation, forever, and
  reinstall is the deliberate escape hatch. The policy is already what
  `execute_org_maintenance_workflow` uses at `temporal.rs:412`, so this decision
  changes no behavior; it only becomes asserted rather than incidental (D3).

### D3 — Making the policy and the id testable

- **Options considered**: (a) assert the policy and id through extracted pure
  functions, mirroring `summarize_session_workflow_id_reuse_policy()` and its
  test `summarize_session_workflow_allows_closed_retry` in `temporal.rs`;
  (b) introduce a Temporal client trait plus a test double so integration tests
  can observe the start call; (c) assert nothing beyond "the enqueue was
  reached".
- **Approach chosen**: (a).
- **Rationale**: (c) is what acceptance explicitly forbids — "not merely that a
  stubbed call happened". (b) is a new indirection layer across the API crate's
  Temporal surface, far larger than this seam and unjustified when the same
  file already carries the extracted-pure-function precedent. Under (a) the
  hardcoded `RejectDuplicate` literal at `temporal.rs:412` is replaced by a call
  to the new helper, so the unit test asserts the value the production start
  actually uses; without that replacement the test would assert a fact about a
  function nothing calls. This is the only way to get real assertions given that
  the `integration` feature compiles `execute_workflow` to a no-op returning
  `Ok(WorkflowStart { started: true })`.

### D4 — Who writes durable state, and on which outcome

- **Options considered**: (a) API writes `record_dispatch_failed` on `Err` only;
  (b) API also writes `record_started` at enqueue time so the row exists before
  the worker picks the run up; (c) API writes `record_failed` on `Err` instead
  of `record_dispatch_failed`.
- **Approach chosen**: (a).
- **Rationale**: (b) races the worker, which calls `record_started` itself
  (`crates/relay-worker/src/core/sync_org_members.rs` ~line 112) and whose
  `record_failed` conflict branch preserves in-progress counters — two
  `record_started` writers for one logical run make `started_at` and those
  counters unattributable, and it would mean the API "starts" runs that the
  worker may never begin. (c) is the worker's operation for a run that already
  started; `record_dispatch_failed` exists precisely because the enqueue window
  has no run and needs a fresh `failed` row with `members_synced = 0` and
  `members_removed = 0`. (a) is also the split FR-6 states: the worker keeps
  recording failures as it already does, and "the enqueue window (dispatch
  failed before any run started) is CH-005's half".
- **Pinned outcomes**: `Err(TemporalError)` → `record_dispatch_failed` then
  return `Err(reason)`; `Ok(WorkflowStart { started: true })` → return `Ok(())`,
  no DB write; `Ok(WorkflowStart { started: false })` → return `Ok(())`, no DB
  write.

### D5 — Duplicate start is success, not failure

- **Options considered**: (a) treat `started: false` as success;
  (b) treat it as a member-sync failure and record a dispatch failure row.
- **Approach chosen**: (a).
- **Rationale**: `started: false` means an install-time run for this exact
  installation already exists, which is the intended outcome of a redelivered
  event and the whole point of D1. Recording a `failed` row would overwrite a
  possibly-`completed` state for the org with `members_synced = 0`, destroying
  correct durable state in the normal redelivery case — the opposite of FR-6.
  The distinction must still be visible to operators, so it is logged at info
  with the delivery id; it is not sent to Sentry, because
  `record_installation_member_sync_failure` only fires on `Err` and this is not
  one.

### D6 — Failure reason contents

- **Options considered**: (a) `reason` = a fixed prefix plus the `TemporalError`
  display; (b) additionally embed the delivery id in `reason`.
- **Approach chosen**: (a).
- **Rationale**: the row is keyed per org and is overwritten by the next sync
  attempt, while the delivery id is per attempt and changes on every
  redelivery, so storing it makes the column's meaning attempt-dependent and
  stale on read. The delivery id belongs in the log line and the Sentry
  message, which already carry per-attempt context via `ctx.delivery_id`.

### D7 — Lanes in the workflow input

- **Options considered**: (a) `lanes: vec![OrgMaintenanceLane::Membership]`;
  (b) `lanes: vec![Membership, Teams]`, folding the team import into the same
  run.
- **Approach chosen**: (a).
- **Rationale**: (b) would double-run team import, because
  `finish_installation_created_import` still calls
  `start_and_log_installation_team_workflow` after the member-sync step, and it
  would couple two failure domains that FR-4 and the acceptance criteria require
  to stay independent ("team import must still start regardless of member-sync
  outcome"). Membership-only also matches the scheduled trigger's input at
  `scheduler.rs:626-637`, so both triggers exercise the same lane set.
  `triggered_by` is `Some("installation_created")`, reusing the exact string
  `build_import_org_teams_request(.., Some("installation_created"))` already
  uses for install-time provenance, versus the schedule's
  `Some("temporal_schedule")`.

### D8 — Shape of the handler change

- **Options considered**: (a) rename `sync_installation_created_members` to
  `enqueue_installation_created_member_sync`, keep the signature and the
  `Result<(), String>` contract, swap the call site;
  (b) keep the old name with a new body;
  (c) inline the enqueue directly into `finish_installation_created_import`.
- **Approach chosen**: (a).
- **Rationale**: keeping `Result<(), String>` means
  `record_installation_member_sync_failure` and its unit-tested guard
  `non_blocking_install_member_sync_failure` stay wired verbatim, so FR-4 —
  webhook delivery never fails because member sync failed — is preserved by
  construction rather than re-derived. (b) leaves a function named "sync" that
  syncs nothing, which `docs/dev/documentation.md` would then require a doc
  comment to apologise for. (c) would put the token-free enqueue and the
  personal-account step gate inline in a function the pack fixes at :2601-2652,
  losing the unit-testable seam between step selection and dispatch.

### D9 — E2E coverage

- **Options considered**: (a) extend `agent-tests/ftue.test.toml` with an
  `org_member_snapshot_state` poll after install; (b) leave the paddock suites
  untouched; (c) add a new suite for the install-time sync.
- **Approach chosen**: (a).
- **Rationale**: after this seam the only proof that the enqueue actually
  reaches a registered worker on `TEMPORAL_TASK_QUEUE_ADMIN` is an end-to-end
  run against real Temporal, and `ftue.test.toml` (lines ~163-206) is already
  the suite that drives the real `installation.created` install flow. It
  currently asserts only the memberships written by
  `auto_join_installation_sender` before any member-sync step, so it would stay
  green even if the enqueue silently produced no run at all — (b) leaves the
  seam's central behavior unasserted. (c) duplicates the install flow setup for
  no gain. The poll mirrors the 10×5s wait for
  `org_member_snapshot_state.status = completed` already used by
  `agent-tests/selected-member-invite-lifecycle.test.toml` (lines ~132-165).

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs` (CH-005)

Add two pure helpers next to `execute_org_maintenance_workflow`:

```rust
/// Install-time id: distinct from the scheduler's `org_member_sync_{org}_scheduled`.
pub fn install_org_member_sync_workflow_id(org_id: &str, installation_id: i64) -> String;

/// The reuse policy `execute_org_maintenance_workflow` starts runs with.
pub fn summarize_org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy;
```

`install_org_member_sync_workflow_id` returns
`org_member_sync_{org_id}_install_{installation_id}` (D1). Replace the hardcoded
`WorkflowIdReusePolicy::RejectDuplicate` at `:412` with a call to
`summarize_org_maintenance_workflow_id_reuse_policy()`, whose body returns
`RejectDuplicate` — behavior identical, value now asserted (D3). Both helpers
mirror the existing `summarize_session_workflow_id_reuse_policy()` precedent in
this file. `execute_org_maintenance_workflow`'s signature, task queue, and
workflow constant are unchanged.

### `crates/relay-api/src/routes/webhooks.rs` (CH-005)

Rename `sync_installation_created_members` to
`enqueue_installation_created_member_sync`, preserving the signature:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>;
```

Body contract, in order:

1. Unchanged early return `Ok(())` with the existing personal-account skip log
   when `sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers`.
2. Build `OrgMaintenanceWorkflowInput { org_id: <ctx.org_id as String>,
   triggered_by: Some("installation_created".to_string()),
   lanes: vec![OrgMaintenanceLane::Membership] }` (D7) and the workflow id from
   `install_org_member_sync_workflow_id(<same org_id string>, ctx.installation_id)`
   (D1).
3. Call `execute_org_maintenance_workflow(config, &workflow_id, &input).await`.
   Reach `&AppConfig` from `state` the same way
   `start_installation_created_org_teams_workflow` reaches
   `execute_import_org_teams_workflow`; add no new parameter to this function
   and no new field to `InstallationCreatedImportContext`.
4. Classify and act per D4/D5.

No `require_app_auth`, no `get_installation_token`, no `OrgApiClient`
construction, and no `sync_membership_snapshot` call remains in this function —
this is the acceptance clause "no inline installation-token fetch or
member-list/member-tx work".

Add the outcome classifier and its type in the same file:

```rust
enum InstallMemberSyncDispatch { Started, AlreadyDispatched, Failed(String) }

fn classify_install_member_sync_dispatch(
    result: Result<WorkflowStart, TemporalError>,
) -> InstallMemberSyncDispatch;
```

Mapping is exactly D4: `Ok(started: true)` → `Started`;
`Ok(started: false)` → `AlreadyDispatched`; `Err(e)` → `Failed(reason)` where
`reason` is a fixed prefix plus `e`'s `Display`, with no delivery id (D6). Only
`Failed` triggers `record_dispatch_failed(ctx.scope, pool, &reason)` and then a
returned `Err(reason)`; `Started` and `AlreadyDispatched` return `Ok(())` and
touch no DB. Reach the `PgPool` from `state` the same way
`handle_installation_deleted` reaches `OrgRepo::mark_uninstalled`.

Error behavior when `record_dispatch_failed` itself returns `Err(DbError)`: log
at warn with the org, installation id, delivery id, and both errors, then still
return `Err(reason)`. Do not propagate the `DbError` and do not fail the
delivery — FR-4 makes the webhook response success whenever the delivery was
structurally valid.

Call-site change in `finish_installation_created_import` (:2601-2652): the
`sync_installation_created_members` call becomes the renamed function. Every
other statement keeps its order — the empty-`sync_steps` early return,
`record_installation_member_sync_failure(&member_sync_result, &ctx)` on `Err`,
the `StartTeamWorkflow` early return, and
`start_and_log_installation_team_workflow`. `record_installation_member_sync_failure`
is not modified: it stays synchronous, keeps `tracing::warn!` plus
`relay_errors::capture_message` at warning level per `docs/dev/errors.md`, and
still performs no DB write. `auto_join_installation_sender` is untouched and
still runs first.

Remove the now-unused imports `use relay_github::org_api::OrgApiClient;` (:59)
and `use crate::routes::onboarding::sync_membership_snapshot;` (:71); the pack
records these as referenced only inside the replaced function. Keep the
`require_app_auth` import — the `member_removed` path still calls it at :2834.

Doc comment on `enqueue_installation_created_member_sync` states: enqueues the
Membership lane, never fetches an installation token, returns `Err` only when
dispatch failed after a durable `failed` row was attempted.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs` (CH-005)

Doc-comment change only on `record_dispatch_failed`: replace "Caller: the
installation.created enqueue path (wired by the next CH-005 seam)" with the
now-true statement naming
`relay_api::routes::webhooks::enqueue_installation_created_member_sync` as the
caller and the condition (workflow dispatch returned `Err`, no run started).
`docs/dev/documentation.md` requires doc comments on touched functions to be
accurate after the change. No SQL, signature, or query text changes here, so
this seam adds no new runtime `sqlx::query` string.

### `docs/temporal-workflow-catalog.md` (CH-005)

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add the
install-time trigger: workflow id form
`org_member_sync_{org_id}_install_{installation_id}`, lanes `[Membership]`,
`triggered_by = "installation_created"`, reuse policy `RejectDuplicate`, and one
line stating that the install-time id is deliberately disjoint from
`org_member_sync_{org}_scheduled` so the two triggers never suppress each other.

## Production Deploy Safety

- The PR targets `feat/rl301-ch-005-dispatch-failure-reset` (PR #402), so this
  code cannot reach `main` before seam 0004's `record_dispatch_failed`. Merged in
  the other order it would not compile, and the stack ordering is what prevents
  that.
- No worker deploy is required first: the worker already registers
  `OrgMaintenanceWorkflow` for all lanes on `TEMPORAL_TASK_QUEUE_ADMIN`
  (release 2026.05). A worker that is down when an install lands does not lose
  the work — the start call succeeds and Temporal holds the run on the task
  queue.
- No migration and no schema change: `members_removed` shipped in CH-003
  (`5a1e9d0c3`), already in this stack.
- Rollback is a straight revert of this seam's commit; it restores the inline
  sync and leaves any `failed` rows written in the interim, which the periodic
  24h Membership schedule then overwrites on its next run.

## Test Plan

### Unit — `crates/relay-api/src/temporal.rs` `mod tests`

- `install_org_member_sync_workflow_id_never_collides_with_scheduled_id` — the
  built id for a given org differs from `org_member_sync_{org}_scheduled` for
  that same org; enforces the locked CH-005 decision.
- `install_org_member_sync_workflow_id_changes_with_installation_id` — same org,
  two installation ids, two distinct ids; proves reinstall is not suppressed by
  a closed prior run.
- `org_maintenance_workflow_id_reuse_policy_rejects_duplicates` — asserts
  `summarize_org_maintenance_workflow_id_reuse_policy()` is
  `WorkflowIdReusePolicy::RejectDuplicate`, i.e. a redelivery cannot start a
  second run even after the first run closed. Mirrors
  `summarize_session_workflow_allows_closed_retry`.

### Unit — `crates/relay-api/src/routes/tests/webhooks_tests.rs`

- `dispatch_started_is_classified_as_started` — `Ok(started: true)` →
  `Started`, the no-DB-write outcome.
- `duplicate_start_is_classified_as_already_dispatched` — `Ok(started: false)` →
  `AlreadyDispatched`, expected outcome for a redelivered `X-GitHub-Delivery`,
  and explicitly *not* a failure.
- `dispatch_error_is_classified_as_failed_with_reason` — `Err(TemporalError)` →
  `Failed(reason)` whose reason carries the error's display and no delivery id.
- Existing `installation_created_sync_steps` and
  `non_blocking_install_member_sync_failure` tests stay unchanged and must stay
  green; their behavior is not in this seam's diff.

### Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs` (`--features integration`)

- Rewrite `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  as `installation_created_enqueue_does_not_contact_github_or_db_and_proceeds_to_team_import`:
  keep `test_state_unreachable_app_auth` and `TestDb::lazy_unreachable_pool()`,
  call `finish_installation_created_import(state, ctx, false)`, and assert the
  member-sync step returns `Ok` despite GitHub being unreachable and the pool
  being unusable, with the "team import workflow started" message still present.
  Expected outcome: the unreachable GitHub base URL can no longer produce a
  failure, which is the direct assertion that no installation-token fetch
  remains, and the unusable pool proves the success path performs no DB write.
- Add `installation_created_enqueue_leaves_no_snapshot_state_on_successful_dispatch`
  on a real DB, following the `self_onboarding_integration_tests.rs` pattern:
  `TestDb::new()` plus `test_state(pool)`, org seeded with
  `OrgRepo::upsert_installation_from_webhook`. Expected outcome: after
  `finish_installation_created_import`, `get_latest(scope, pool)` is `None` —
  the API wrote nothing, and under the `integration` no-op no worker ran. This
  is the regression guard for D4's "API never writes `record_started`".
- Add `personal_account_installation_enqueues_nothing_and_writes_no_state` on
  the same real-DB pattern: a payload whose steps lack `SyncOrgMembers` leaves
  `get_latest` as `None` and still reaches team import.

### E2E — `agent-tests/ftue.test.toml`

- Extend the install flow (lines ~163-206) with a poll for
  `org_member_snapshot_state.status = completed` for the installed org,
  10×5s, matching `agent-tests/selected-member-invite-lifecycle.test.toml`
  (lines ~132-165). Expected outcome: the enqueued run reaches the registered
  worker and completes. Existing assertions on the memberships written by
  `auto_join_installation_sender` stay as they are.

### Verification commands

```
cargo fmt --check
cargo test -p relay-api
cargo test -p relay-api --features integration
cargo sqlx prepare --workspace -- --tests --features integration   # expect zero .sqlx diff
cargo doc --no-deps --workspace
RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed
```

`cargo sqlx prepare` is run to *prove* the zero diff, not to fix one: this seam
adds no SQL and no new runtime `sqlx::query` string, and a non-empty `.sqlx`
diff means something unplanned changed. `cargo doc --no-deps --workspace` covers
the two doc-comment edits per `docs/dev/documentation.md`.
`RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` is the acceptance
gate from the root `AGENTS.md`.

### Slow path

Recommended and required for this seam: the paddock FTUE run against real
Temporal and a real worker, because it is the only check that the enqueue
produces an actual run — every in-process test path compiles `execute_workflow`
as a no-op. Run it after the extended verifier pass and before the report gate.
`agent-tests/github-oauth-canonical-only.test.toml` is not affected; this seam
touches no OAuth path.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Workflow id includes per-attempt data, so a redelivered `installation.created` starts a second run | Concurrent double member sync — the exact #341 regression | Agent must check instructions | Addressed — D1 excludes the delivery id; unit tests pin the id shape |
| Uninstall/reinstall reuses an id whose prior run closed | `RejectDuplicate` silently suppresses the reinstall's member sync forever | Agent must confirm with user | Addressed — installation id is part of the id (D1), asserted by `install_org_member_sync_workflow_id_changes_with_installation_id` |
| Install-time id collides with `org_member_sync_{org}_scheduled` | Locked CH-005 decision violated; one trigger suppresses the other | Agent must check instructions | Addressed — disjoint suffix, asserted by `install_org_member_sync_workflow_id_never_collides_with_scheduled_id` |
| Dispatch failure treated as a duplicate, or a duplicate treated as a failure | Either no durable row for a real failure, or a `completed` state overwritten with `members_synced = 0` | Agent must check instructions | Addressed — D4/D5 mapping with three classifier unit tests |
| API writes `record_started` alongside the worker | `started_at` and in-progress counters become unattributable across two writers | Agent may decide | Addressed — API writes only `record_dispatch_failed`; guarded by `installation_created_enqueue_leaves_no_snapshot_state_on_successful_dispatch` |
| `record_dispatch_failed` itself errors | The enqueue failure leaves no durable row, weakening FR-6 for that org | Agent may decide | Addressed — warn log with delivery id, `Err` still returned so Sentry fires; delivery response stays success per FR-4 |
| The `Failed` branch is unreachable in-process because `integration` compiles `execute_workflow` as a no-op | The durable-write wiring could regress without any test failing | Agent must confirm with user | Open — classifier unit tests cover the mapping, but no automated test proves `record_dispatch_failed` is actually called; a test double for the Temporal client is out of scope (D3) |
| Member sync is now asynchronous relative to the install response | An operator or user sees an org with only the installing sender's membership for seconds after install | Agent must confirm with user | Addressed — stated in the Human Summary; FTUE polls 10×5s rather than asserting immediately |
| The enqueue lands but the worker fails before `record_started` | No durable row despite a successful dispatch (worker prefix ~lines 40-102) | Agent must confirm with user | Deferred — worker-side, out of scope per FR-6's "as the worker path already does"; Temporal retries the activity |

## Dependencies

- Seam 0004 committed: `record_dispatch_failed` at `d84f2c1b7`, present on
  `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`.
- CH-003's `members_removed` column (`5a1e9d0c3`), already in the stack and
  relied on by `record_dispatch_failed`'s zeroed counters.
- Worker registration of `OrgMaintenanceWorkflow` on
  `TEMPORAL_TASK_QUEUE_ADMIN`, shipped in release 2026.05 — no worker change
  ships with this seam.
- Tier 3 `/discuss` human plan approval recorded before implementation starts.
