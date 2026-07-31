---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue Membership-lane maintenance workflow from installation.created"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because installing the GitHub App changes what the database looks like afterwards: membership rows stop being written inline and a dispatch failure now writes a `failed` org_member_snapshot_state row."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Issue #341 was filed because a redelivered installation.created ran the inline member sync twice concurrently for one org, and because a large-org install exceeded GitHub's ~10s delivery response budget. This seam removes the inline sync from the webhook handler and replaces it with a Membership-lane OrgMaintenanceWorkflow dispatch whose workflow id makes redeliveries idempotent, and wires the record_dispatch_failed reset operation that seam 0004 shipped without a caller so the enqueue window can no longer lose durable state."
summary: "The installation.created handler stops syncing org members inline and instead starts the Membership-lane OrgMaintenanceWorkflow, recording a durable failed snapshot row when dispatch fails."
key_points:
  - "Install-time workflow id is `org_member_sync_{org_id}_install_{installation_id}` — distinct from the scheduled id, stable across redeliveries, fresh across reinstalls."
  - "A duplicate start (`WorkflowStart { started: false }`) is success, not a dispatch failure; only a `TemporalError` triggers `record_dispatch_failed`."
  - "Verification asserts the id shape and the `RejectDuplicate` policy value directly, because the `integration` feature compiles `execute_workflow` as a no-op."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - docs/temporal-workflow-catalog.md
risk_flags:
  - temporal_dispatch
  - webhook_behavior_change
  - durable_state_write
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0005 - Enqueue Membership-lane maintenance workflow from installation.created

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Installing the GitHub App on an organization no longer copies the member list
during the webhook call; it hands that work to the background maintenance
worker instead. This closes issue #341, where a redelivered install event ran
two concurrent member syncs for one org and where a large org's install ran
past GitHub's ~10s response budget. Operators will see install-time member
lists appear seconds later rather than inside the webhook, and installs of any
org size will answer GitHub promptly. Team import is unaffected and still
starts on every install.

**Tier 3.** The data-state change: after this seam, a successful install writes
no `org_member_snapshot_state` row from the API at all (the worker owns
`record_started`), and an install whose workflow dispatch fails writes a fresh
`failed` row with `members_synced = 0` and `members_removed = 0` via
`record_dispatch_failed`. The single Proposed Code Changes entry carrying that
change is `crates/relay-api/src/routes/webhooks.rs` ::
`enqueue_installation_created_member_sync` (the renamed
`sync_installation_created_members`). Blast radius: the `installation.created`
path only. Out of scope: `handle_installation_deleted`, `handle_member_removed`,
`handle_repository_renamed`, the `auto_join_installation_sender` write, the team
import workflow, the periodic Membership schedule, and every worker-side
`record_failed` semantic.

## Discovery Summary

- `record_dispatch_failed` (`crates/relay-db/src/repos/org_member_snapshot_state.rs`,
  shipped by seam 0004 at `d84f2c1b7`) has no production caller. Its doc
  comment names this seam as the caller, so the comment becomes stale on the
  same commit that satisfies it.
- `execute_org_maintenance_workflow` already exists in
  `crates/relay-api/src/temporal.rs`. This seam needs no new Temporal start
  helper — only a workflow id and an input value.
- `execute_workflow` maps Temporal's "workflow already started" error to
  `Ok(WorkflowStart { started: false })`. Duplicate suppression therefore
  arrives on the `Ok` branch, not the `Err` branch, and any code that treats
  "not started" as failure would write a `failed` row over a healthy run.
- `WorkflowIdReusePolicy::RejectDuplicate` is hardcoded at
  `crates/relay-api/src/temporal.rs:412` and rejects a new start against any
  prior run with the same id, **open or closed**. The workflow id is therefore
  a permanent boundary, not a concurrency lock, which is what forces the
  installation id into the id.
- Under the `integration` cargo feature, `execute_workflow` is compiled as a
  no-op returning `Ok(WorkflowStart { started: true })`. No test in
  `webhooks_integration_tests.rs` can produce a dispatch failure, so the
  failure path cannot be proven end to end inside that suite.
- The existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  induces its failure by pointing app auth at an unreachable address and
  asserting the token fetch fails. This seam deletes the token fetch from the
  handler, so that test's premise disappears and the test must be rewritten,
  not merely re-run.
- The imports at `crates/relay-api/src/routes/webhooks.rs:59`
  (`relay_github::org_api::OrgApiClient`) and `:71`
  (`crate::routes::onboarding::sync_membership_snapshot`) are referenced only
  from the function being rewritten, so both become unused. `require_app_auth`
  keeps a caller at `:2834` on the `member_removed` path and must stay.
- All `org_member_snapshot_state` queries are runtime `sqlx::query` forms, not
  the `!` macros. Adding a caller to `record_dispatch_failed` cannot change
  offline query data.
- The worker's Membership-lane core (`crates/relay-worker/src/core/sync_org_members.rs`)
  runs org lookup, personal-org check, installation load, identity lookup,
  app-auth check, and token fetch at lines ~40-102 — all **before**
  `record_started` at line ~112. Failures in that window propagate through
  `crates/relay-worker/src/activities/sync_org_members.rs:50-67` with no
  `record_failed` call and are retried by Temporal. That window is a worker
  concern and is out of this seam's scope.
- `agent-tests/ftue.test.toml:163-206` drives the real `installation.created`
  flow but reads only the memberships `auto_join_installation_sender` writes,
  and never reads `org_member_snapshot_state`. It therefore stays green across
  this change without asserting anything about it.

## Seam Boundary

- **Smallest slice now**: one commit that (a) adds an install-time workflow id
  builder and an extracted reuse-policy accessor to
  `crates/relay-api/src/temporal.rs`, (b) rewrites
  `sync_installation_created_members` into
  `enqueue_installation_created_member_sync`, which dispatches the
  Membership-lane `OrgMaintenanceWorkflow` and calls `record_dispatch_failed`
  on a dispatch error, (c) drops the now-unused `OrgApiClient` and
  `sync_membership_snapshot` imports, (d) updates the `record_dispatch_failed`
  doc comment and the `docs/temporal-workflow-catalog.md` entry, and (e)
  updates the unit and integration suites.
- **Checklist coverage**: CH-005, second and final slice. With seam 0004, this
  completes CH-005.
- **Explicit non-scope**: worker-side `record_failed` semantics and the
  pre-`record_started` failure window in
  `crates/relay-worker/src/core/sync_org_members.rs`; the periodic schedule id
  and 24h/jitter configuration at `crates/relay-worker/src/scheduler.rs:626-655`;
  the team-import path (`start_and_log_installation_team_workflow`,
  `build_import_org_teams_request`); `auto_join_installation_sender`;
  `installation_created_sync_steps` and its step vocabulary; any new browser e2e
  coverage of install-time snapshot state.
- **Why this is not smaller**: the enqueue swap and the `record_dispatch_failed`
  call are one behavior. Landing the dispatch first would leave the FR-6 enqueue
  window unguarded in a shipped commit. Landing the id and policy helpers first
  would commit dead code with no caller. Removing the two imports is forced by
  the rewrite in the same compilation unit.

## Tier Rationale and Gates

- **Tier evidence**: master-plan Approval Tiers, "anything that changes what
  the database looks like after a user action". Installing the app is a user
  action; after this seam it stops producing inline membership-snapshot writes
  from the API and starts producing a `failed` `org_member_snapshot_state` row
  on dispatch error.
- **Gate impact**: plan reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication.
- **Risk alignment**: the risk matrix concentrates on two decisions — the
  workflow id boundary and the treatment of `started: false` — and both change
  stored state in the wrong direction if wrong. Nothing unrelated is bundled:
  every file in `expected_files` is required by the single behavior change.

## Design Decisions

### D1 — Install-time workflow id shape

- **Options considered**: (a) `org_member_sync_{org_id}_scheduled` reused;
  (b) `org_member_sync_{org_id}_install`; (c)
  `org_member_sync_{org_id}_install_{delivery_id}`; (d)
  `org_member_sync_{org_id}_install_{installation_id}`;
  (e) `org_maintenance_workflow_{org_id}_install_{installation_id}`.
- **Approach chosen**: (d) — `org_member_sync_{org_id}_install_{installation_id}`.
- **Rationale**: (a) violates the locked CH-005 decision that install-time and
  scheduled ids must be distinct, and under `RejectDuplicate` an install would
  permanently suppress the periodic schedule for that org. (b) also violates it
  only in the reinstall case, but worse: because `RejectDuplicate` rejects
  against closed runs too, the first install's completed run would block the
  member sync of every subsequent reinstall of that org forever. (c) restores
  the exact #341 bug — each redelivery carries a new `X-GitHub-Delivery` id, so
  every redelivery would start its own run, concurrently. (d) is the only option
  whose idempotency boundary matches the business boundary: one installation of
  the app on one org. Redeliveries of the same event share the installation id
  and are duplicate-rejected; uninstall/reinstall assigns a fresh installation
  id and therefore opens a fresh boundary. (e) is what
  `docs/dev/temporal.md:164-167` literally prescribes, but the shipped sibling
  id for this same lane and workflow is `org_member_sync_{org}_scheduled`
  (`crates/relay-worker/src/scheduler.rs:626-637`); matching the sibling so an
  operator finds both triggers of the Membership lane under one prefix beats
  matching a rule the sibling already breaks, and changing the scheduled id is a
  worker file this seam must not touch.
- **Distinctness argument**: the two ids differ in the suffix after
  `org_member_sync_{org}` — `_scheduled` versus `_install_{i64}`. No i64
  rendering equals the literal `scheduled`, so collision is impossible
  regardless of how the org component is rendered.
- **Org component rule**: the org component of the id and
  `OrgMaintenanceWorkflowInput.org_id` must be produced by the identical
  expression from `ctx.org_id`, so the run's id and its input can never
  disagree about which org it is for.

### D2 — Reuse policy stays `RejectDuplicate` and becomes assertable

- **Options considered**: (a) leave `RejectDuplicate` hardcoded at
  `crates/relay-api/src/temporal.rs:412` and assert nothing about it;
  (b) parameterize `execute_org_maintenance_workflow` with a policy argument;
  (c) keep the hardcoded call site and extract the policy into a pure accessor
  that unit tests assert against.
- **Approach chosen**: (c).
- **Rationale**: `RejectDuplicate` is already the correct policy once D1 puts
  the installation id in the id — it is exactly what suppresses a redelivery
  whose earlier run has already completed, which `AllowDuplicate` would not do.
  (b) would change the signature of a helper the scheduled path shares, for no
  behavioral gain, and would let a future caller pick the wrong policy.
  (a) fails the acceptance criterion that tests assert the reuse/duplicate-start
  policy "not merely that a stubbed call happened" — with `execute_workflow`
  compiled as a no-op under `integration`, an end-to-end assertion cannot reach
  the policy at all. (c) follows the file's own precedent,
  `summarize_session_workflow_id_reuse_policy()` with unit test
  `summarize_session_workflow_allows_closed_retry`.

### D3 — `WorkflowStart { started: false }` is success

- **Options considered**: (a) treat `started: false` as a dispatch failure and
  call `record_dispatch_failed`; (b) treat it as success, log it, write nothing;
  (c) treat it as success but capture it to Sentry.
- **Approach chosen**: (b) — return `Ok(())` and emit a `tracing::info!` naming
  the workflow id.
- **Rationale**: `started: false` means a run with that id already exists or has
  already completed, so the durable state for this installation is owned by that
  run through the worker's `record_started` / `record_completed` / `record_failed`
  path. Option (a) would call `record_dispatch_failed`, which writes a *fresh*
  `failed` row with `members_synced = 0` and `members_removed = 0` — overwriting
  a completed or in-progress state with a lie. FR-6 scopes this seam's guarantee
  to "dispatch failed before any run started", which is precisely the `Err`
  branch and not this one. (c) is rejected because a duplicate rejection is the
  designed outcome of a redelivery, so paging on it would make #341's fix look
  like a fault; `docs/dev/errors.md` reserves capture for genuine faults.

### D4 — Where the durable failure write lives

- **Options considered**: (a) inside `record_installation_member_sync_failure`
  (`crates/relay-api/src/routes/webhooks.rs:2704-2718`); (b) inside the enqueue
  function at the dispatch error site; (c) in
  `finish_installation_created_import` alongside the existing `Err` branch.
- **Approach chosen**: (b).
- **Rationale**: `record_installation_member_sync_failure` is synchronous,
  returns `()`, performs no DB write, and is guarded by the unit-tested
  `non_blocking_install_member_sync_failure`; making it async and pool-bearing
  would change a signature with an existing test contract for no benefit. (c)
  would force `finish_installation_created_import` to distinguish dispatch
  failures from other `Err(String)` values it does not otherwise inspect, so the
  ordered body at `:2601-2652` would have to grow a branch. (b) keeps the caller
  body order intact: the enqueue call still yields `Result<(), String>`, the
  existing `Err` branch still runs the warn plus `capture_message`, and the
  durable write happens where the error type is still `TemporalError` and its
  detail is still available for the reason string.

### D5 — Rename and signature of the enqueue function

- **Options considered**: (a) keep the name `sync_installation_created_members`;
  (b) rename to `enqueue_installation_created_member_sync`.
- **Approach chosen**: (b), with the signature otherwise unchanged:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>
```

- **Rationale**: after this seam the function performs no sync, so the old name
  misdescribes it and `docs/dev/documentation.md` requires touched doc comments
  to be accurate. Keeping `Result<(), String>` is what lets
  `finish_installation_created_import` and
  `record_installation_member_sync_failure` stay untouched. The `sync_steps`
  parameter stays because the `InstallationCreatedSyncStep::SyncOrgMembers`
  early return — the personal-account skip — is unchanged behavior that must
  survive: a personal account must not enqueue an org maintenance run.

### D6 — Workflow input shape

- **Approach chosen**: `OrgMaintenanceWorkflowInput { org_id, triggered_by: Some("installation_created"), lanes: vec![OrgMaintenanceLane::Membership] }`.
- **Rationale**: only reasonable shape. `lanes: [Membership]` matches the
  scheduled Membership trigger at `crates/relay-worker/src/scheduler.rs:626-637`,
  and adding `Teams` would duplicate the team import that
  `start_and_log_installation_team_workflow` still owns. `"installation_created"`
  is the string `build_import_org_teams_request(.., Some("installation_created"))`
  already uses for this trigger, so both install-time workflows report the same
  provenance and contrast with the scheduler's `Some("temporal_schedule")`.

### D7 — How the dispatch-failure path is proven

- **Options considered**: (a) an integration test that forces a real Temporal
  dispatch error through `finish_installation_created_import`; (b) a runtime
  fault-injection hook in production code; (c) split the proof — assert the
  failure-reason mapping in a unit test and assert the resulting durable row
  against a real DB in an integration test.
- **Approach chosen**: (c).
- **Rationale**: (a) is impossible — under the `integration` feature
  `execute_workflow` is compiled as a no-op returning
  `Ok(WorkflowStart { started: true })`, so no input can make the dispatch fail
  in that suite. (b) would add a production seam whose only consumer is a test,
  which is a worse trade than split coverage. (c) proves both halves that can
  actually be wrong: the reason string this seam produces, and the row shape
  `record_dispatch_failed` leaves behind for that reason string.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

Two pure additions next to the existing `execute_org_maintenance_workflow`,
plus unit tests in the file's existing `mod tests`, following the
`summarize_session_workflow_id_reuse_policy()` precedent:

```rust
/// Workflow id for the install-time Membership-lane run.
/// Distinct from the scheduled id `org_member_sync_{org}_scheduled`; the
/// installation id is the idempotency boundary, so redeliveries of one
/// installation.created collapse and a reinstall gets a fresh boundary.
pub fn install_member_sync_workflow_id(org_id: &str, installation_id: i64) -> String;

/// The reuse policy `execute_org_maintenance_workflow` starts runs with.
pub fn summarize_org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy;
```

`install_member_sync_workflow_id` returns
`org_member_sync_{org_id}_install_{installation_id}`.
`summarize_org_maintenance_workflow_id_reuse_policy` returns
`WorkflowIdReusePolicy::RejectDuplicate` and must be the value used at `:412`;
if the implementer can substitute it at the call site without changing
behavior, do so, otherwise leave `:412` as-is. No signature of
`execute_org_maintenance_workflow` changes. Advances CH-005.

### `crates/relay-api/src/routes/webhooks.rs`

- Rename `sync_installation_created_members` (`:2655-2701`) to
  `enqueue_installation_created_member_sync` with the D5 signature, and update
  the single call site inside `finish_installation_created_import` (`:2601-2652`).
  The call site's position in the body is unchanged: enqueue first, then the
  `Err`-only `record_installation_member_sync_failure`, then the
  `InstallationCreatedSyncStep::StartTeamWorkflow` early return, then
  `start_and_log_installation_team_workflow`. No `?` is introduced anywhere on
  this path, per FR-4.
- New body contract for the renamed function, in order:
  1. Early return `Ok(())` with the existing personal-account skip log when
     `sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers`.
  2. Build the id with `install_member_sync_workflow_id` from `ctx.org_id` and
     `ctx.installation_id`, and the input per D6.
  3. Call `execute_org_maintenance_workflow(config, &workflow_id, &input).await`.
     Take `&AppConfig` from the same `AppState` accessor
     `start_installation_created_org_teams_workflow` already uses; the Context
     Pack does not name that accessor, so reuse the existing one rather than
     introducing a second path to config.
  4. `Ok(WorkflowStart { started: true })` → `tracing::info!` with the workflow
     id, return `Ok(())`.
  5. `Ok(WorkflowStart { started: false })` → `tracing::info!` naming the
     workflow id and the duplicate-start outcome, return `Ok(())` (D3). No DB
     write, no `capture_message`.
  6. `Err(TemporalError)` → build the reason string, call
     `record_dispatch_failed(ctx.scope, pool, &reason).await`, then return
     `Err(reason)`.
- Reason string contract: it must begin with the literal
  `installation.created dispatch failed` so the stored `failure_reason`
  identifies the enqueue window rather than a worker-side failure, and it must
  carry the `TemporalError` display text. It must not contain an installation
  token or any other credential. Extract it as a pure
  `installation_created_dispatch_failure_reason(err: &TemporalError) -> String`
  so it is unit-testable per D7.
- The pool for `record_dispatch_failed` is the `AppState` Postgres pool already
  used by DB-touching handlers in this file, such as the `OrgRepo::mark_uninstalled`
  call in `handle_installation_deleted`. Do not add a new pool accessor.
- A `DbError` from `record_dispatch_failed` is logged and folded into the
  returned `Err(String)`; it never changes the webhook response and never
  short-circuits team import (FR-4). The subsequent
  `record_installation_member_sync_failure` warn plus `capture_message` still
  fires on this path, at the default warning level per `docs/dev/errors.md`,
  because a dispatch failure is recoverable by the 24h schedule and is not data
  loss.
- Delete the imports at `:59` (`relay_github::org_api::OrgApiClient`) and `:71`
  (`crate::routes::onboarding::sync_membership_snapshot`), which have no
  remaining referent. Keep the `require_app_auth` import: `:2834` on the
  `member_removed` path still uses it. Remove any other import left unused by
  the rewrite, including whatever brings in `get_installation_token` if this was
  its last use in the file; the build must be warning-free.
- After this change the function contains no `require_app_auth`, no
  `get_installation_token`, no `OrgApiClient` construction, and no
  `sync_membership_snapshot` call — that absence is the acceptance criterion.
- `record_installation_member_sync_failure` (`:2704-2718`),
  `non_blocking_install_member_sync_failure`,
  `installation_created_sync_steps`, `auto_join_installation_sender`,
  `start_installation_created_org_teams_workflow`, and the signature-verification
  middleware at `:88-121` are unchanged. Advances CH-005.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

Doc-comment only. `record_dispatch_failed`'s comment currently reads *"Caller:
the installation.created enqueue path (wired by the next CH-005 seam)."* Replace
the forward reference with the now-real caller:
`crates/relay-api/src/routes/webhooks.rs` ::
`enqueue_installation_created_member_sync`, and state that it is called only on
the `Err` branch of workflow dispatch, never on a duplicate rejection. No
function body, signature, or SQL changes. Required by `docs/dev/documentation.md`.

### `docs/temporal-workflow-catalog.md`

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add the
install-time trigger: workflow id `org_member_sync_{org_id}_install_{installation_id}`,
lanes `[Membership]`, `triggered_by = "installation_created"`, reuse policy
`RejectDuplicate`, task queue `TEMPORAL_TASK_QUEUE_ADMIN`, and one line stating
that the installation id is the idempotency boundary so redeliveries collapse
and reinstalls do not. Note explicitly that both Membership-lane ids share the
`org_member_sync_` prefix rather than the workflow-name prefix
`docs/dev/temporal.md:164-167` prescribes, so a reader does not treat the
divergence as a bug.

## Production Deploy Safety

- **Stack**: branch `feat/rl301-ch-005-enqueue-member-sync` from
  `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; the PR targets
  `feat/rl301-ch-005-dispatch-failure-reset` (PR #402), per **Branching
  Strategy**. Seam 0004 must be in the base branch because this seam is the
  first caller of `record_dispatch_failed`.
- **No deploy ordering requirement**: the worker binary has registered
  `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` since release
  2026.05, so an API deploy can start dispatching before any worker deploy.
  The reverse is also safe — a worker deploy without this API change simply
  receives no install-time runs.
- **No schema change and no migration**: `record_dispatch_failed` and the
  `members_removed` column (CH-003, `5a1e9d0c3`) are already in the base
  branch. No `.sqlx` change is possible because all queries in
  `org_member_snapshot_state.rs` are runtime `sqlx::query` forms.
- **Rollback**: reverting the commit restores the inline sync, which restores
  the #341 behavior but leaves no incompatible stored state — a `failed` row
  written by `record_dispatch_failed` is the same shape the worker's
  `record_failed` writes.
- **In-flight window**: an install that dispatches under the new code and is
  then rolled back still has a queued Temporal run; the worker handles it
  normally.

## Test Plan

### Unit — `crates/relay-api/src/temporal.rs` `mod tests`

- `install_member_sync_workflow_id_is_distinct_from_scheduled_id` — the built
  id for a given org differs from `org_member_sync_{org}_scheduled`, satisfying
  the locked CH-005 decision.
- `install_member_sync_workflow_id_varies_by_installation_id` — two different
  installation ids for one org produce two different ids, so a reinstall is not
  blocked by the previous installation's closed run.
- `install_member_sync_workflow_id_is_stable_across_redeliveries` — the same
  org and installation id produce the same id regardless of delivery, which is
  what makes `RejectDuplicate` collapse redeliveries.
- `org_maintenance_workflow_rejects_duplicate_including_closed_runs` — asserts
  `summarize_org_maintenance_workflow_id_reuse_policy()` is
  `WorkflowIdReusePolicy::RejectDuplicate`, mirroring
  `summarize_session_workflow_allows_closed_retry`. This plus the two id tests
  is the assertion the acceptance criterion demands, rather than an assertion
  that a stub was called.

### Unit — `crates/relay-api/src/routes/tests/webhooks_tests.rs` (no DB)

- `installation_created_dispatch_failure_reason_names_the_enqueue_window` — the
  reason string begins with `installation.created dispatch failed` and includes
  the underlying Temporal error text.
- Existing `installation_created_sync_steps` and
  `non_blocking_install_member_sync_failure` tests stay unchanged and must still
  pass; a diff to either is a signal the seam overreached.

### Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs` (`integration` feature)

- Replace `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  with `installation_created_enqueues_member_sync_and_proceeds_to_team_import`.
  Its premise (failure at the token fetch) no longer exists. The replacement
  moves this suite off `TestDb::lazy_unreachable_pool()` to the `TestDb::new()`
  plus `test_state(pool)` pattern used by `self_onboarding_integration_tests.rs`,
  seeding the org with `OrgRepo::upsert_installation_from_webhook`. Expected
  outcome: `finish_installation_created_import(state, ctx, false)` returns `Ok`
  whose message contains "team import workflow started", **and**
  `get_latest(scope, pool)` returns `None`. The `None` is the load-bearing
  assertion: it proves the API wrote no snapshot state on the success path, which
  an inline sync could not have satisfied.
- `installation_created_personal_account_does_not_enqueue_member_sync` — with
  `sync_steps` lacking `InstallationCreatedSyncStep::SyncOrgMembers`, the call
  returns `Ok`, `get_latest` is `None`, and team import still starts.
- `dispatch_failure_reason_lands_in_a_failed_snapshot_row` — calls
  `record_dispatch_failed` with the reason produced by
  `installation_created_dispatch_failure_reason`, then asserts `get_latest`
  returns `status = failed`, that `failure_reason` carries the
  `installation.created dispatch failed` marker, and that `members_synced` and
  `members_removed` are both `0`. This is the FR-6 durable-state half that the
  `integration` no-op `execute_workflow` prevents proving inline (D7).

### Verification commands

```bash
RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed
cargo sqlx prepare --workspace -- --tests --features integration   # expect zero .sqlx diff
cargo doc --no-deps --workspace
```

The `cargo sqlx prepare` run is a guard, not an expected change: no new query
string is added and the repo's snapshot queries are runtime forms, so a
non-empty `.sqlx` diff means something unplanned was touched.

### Slow path

Recommended: run `agent-tests/ftue.test.toml:163-206` against real Temporal and
a real worker. It is the only suite that drives the real `installation.created`
install flow, and this seam changes what that flow dispatches. Its existing
assertions cover only `auto_join_installation_sender` memberships, so it proves
the webhook still succeeds and still auto-joins, not that the member sync ran.
Not recommended: `agent-tests/selected-member-invite-lifecycle.test.toml` and
`agent-tests/github-oauth-canonical-only.test.toml`, neither of which exercises
the install path this seam changes.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Install-time id omits the installation id | `RejectDuplicate` rejects against the first install's closed run forever, so every reinstall of that org silently skips member sync | Agent must check instructions | Addressed by D1 and `install_member_sync_workflow_id_varies_by_installation_id` |
| Install-time id keyed on delivery id | Each GitHub redelivery starts its own run; #341's concurrent double sync returns in a new form | Agent must check instructions | Addressed by D1 and `install_member_sync_workflow_id_is_stable_across_redeliveries` |
| Install-time id collides with `org_member_sync_{org}_scheduled` | An install run suppresses the 24h schedule or vice versa, violating the locked CH-005 decision | Agent must confirm with user | Addressed by D1's suffix argument and `install_member_sync_workflow_id_is_distinct_from_scheduled_id` |
| `started: false` treated as a dispatch failure | `record_dispatch_failed` overwrites a completed or in-progress snapshot with a `failed` row carrying zeroed counters — durable state becomes wrong, not merely stale | Agent must confirm with user | Addressed by D3 |
| Dispatch fails and `record_dispatch_failed` also fails | The enqueue window leaves no durable row, weakening FR-6 for that install | Agent must check instructions | Addressed as best-effort: warn plus `capture_message` at default warning level per `docs/dev/errors.md`; the 24h Membership schedule reconverges the org |
| `integration` no-op `execute_workflow` hides a real dispatch defect | The suite is green while production dispatch is misconfigured | Agent may decide | Addressed by asserting id and policy values directly (D2, D7) plus the `ftue.test.toml` slow path |
| Worker fails between the pre-`record_started` lines (~40-102) and `record_started` (~112) | No `record_failed` row is written; the activity retries silently | Agent may decide | Deferred — worker-side window, explicitly out of CH-005 and out of this seam's non-scope |
| Team import stops running when dispatch fails | FR-4 broken: install appears to partially fail | Agent must check instructions | Addressed by keeping `Result<(), String>` and introducing no `?`, verified by `installation_created_enqueues_member_sync_and_proceeds_to_team_import` |
| Id prefix diverges from `docs/dev/temporal.md:164-167` | A future reader treats the naming as a bug, or a new workflow copies the divergence | Agent may decide | Addressed by documenting the divergence in the `docs/temporal-workflow-catalog.md` entry |
| No e2e asserts install-time `org_member_snapshot_state` | A regression where the run is dispatched but never reaches `completed` escapes browser coverage | Agent may decide | Open question — an install-flow poll like `selected-member-invite-lifecycle.test.toml:132-165` is the right coverage and is out of this slice |

## Dependencies

- Seam 0004 (`record_dispatch_failed`, commit `d84f2c1b7`) must be present in
  the base branch `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`.
  This seam is its first and only caller.
- CH-003's `members_removed` column (`5a1e9d0c3`) must be applied wherever the
  integration suite's `TestDb::new()` database is created, because
  `record_dispatch_failed` writes it.
- No worker deploy, schedule change, or Temporal configuration change is
  required: `OrgMaintenanceWorkflow` is already registered on
  `TEMPORAL_TASK_QUEUE_ADMIN`.
