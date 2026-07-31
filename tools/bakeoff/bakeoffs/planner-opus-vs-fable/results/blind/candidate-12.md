---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "installation.created enqueues Membership-lane OrgMaintenanceWorkflow"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** 'anything that changes what the database looks like after a user action': the installation.created webhook stops writing member rows inline and instead writes an `org_member_snapshot_state` failed row on dispatch failure while membership rows land asynchronously from the worker."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-installation-member-sync"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "CH-005 slice 1 (seam 0004) shipped `record_dispatch_failed` with no caller. This seam is slice 2: it replaces the inline member sync inside the installation.created handler with a Temporal dispatch of the Membership-lane OrgMaintenanceWorkflow, wires the dispatch-failure path to `record_dispatch_failed`, and fixes the install-time workflow id so it can never collide with the periodic schedule's run."
summary: "Replace the inline installation.created member sync with a Membership-lane OrgMaintenanceWorkflow dispatch whose failures are recorded via `record_dispatch_failed`."
key_points:
  - "Install-time workflow id is `org_member_sync_{org_id}_install_{installation_id}` — installation-scoped so GitHub redelivery dedupes and reinstall re-runs, and distinct from the scheduled id."
  - "`record_dispatch_failed` is called only on `Err` from the start helper; `Ok(started: false)` (duplicate start) writes nothing."
  - "Verification centres on the reuse-policy and workflow-id contracts plus a real-DB assertion on the recorded failed row, not on a stubbed call."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - docs/temporal-workflow-catalog.md
risk_flags:
  - webhook_behavior_change
  - temporal_workflow_id_policy
  - durable_state_write_on_user_action
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-16"
---

# Seam Plan: 0005 - installation.created enqueues Membership-lane OrgMaintenanceWorkflow

Front matter above is the skim index; the sections below are the reviewable body.

## Human Summary

When someone installs the GitHub App on an organisation, relay currently reads
the whole member list during the webhook call and writes memberships before
answering GitHub. This seam hands that work to the background worker instead:
the webhook asks Temporal to run the org's membership sync and returns
immediately. It closes CH-005 and gives the slice-1 reset operation shipped by
seam 0004 its first and only caller.

Observably, large-org installs stop stalling the webhook response against
GitHub's ~10s delivery budget (issue #341), and member rows appear a short
time after install rather than during it. The installing user's own membership
is unaffected because `auto_join_installation_sender` still runs synchronously
before any member-sync step.

**Tier 3 detail.** The risky change is that an `installation.created` delivery
can now write a new `org_member_snapshot_state` row with `status = failed` when
Temporal dispatch fails, and otherwise causes membership rows to be written
later by the worker rather than inline. The single Proposed Code Changes entry
carrying it is `crates/relay-api/src/routes/webhooks.rs` →
`enqueue_installation_created_member_sync` (replacing
`sync_installation_created_members`). Blast radius: the `installation.created`
path only. Out of scope: the periodic schedule, the team-import workflow, the
worker's `record_started` / `record_failed` / `record_completed` semantics, and
every other webhook handler in the file.

## Discovery Summary

- `finish_installation_created_import` (webhooks.rs:2601-2652) already has the
  exact shape this seam needs: member-sync result first, failure logging
  second, team-import start third behind its own `sync_steps` check. FR-4 and
  the "team import must still start" acceptance line are satisfied by keeping
  that order and keeping the member-sync fn's return type `Result<(), String>`.
- `record_installation_member_sync_failure` (:2704-2718) performs no DB write.
  FR-6's enqueue-window guarantee therefore needs a new write; it cannot be
  obtained by re-pointing the existing failure logger.
- `execute_org_maintenance_workflow` already exists in `temporal.rs` and already
  hardcodes `WorkflowIdReusePolicy::RejectDuplicate` at :412. No new start
  helper is needed; only the workflow id and the input are this seam's decision.
- Surprise: the scheduled id `org_member_sync_{org}_scheduled`
  (worker `src/scheduler.rs:626-637`) does not satisfy
  `docs/dev/temporal.md:164-167` ("Workflow IDs must start with the workflow
  name in snake_case"), since the workflow name is `OrgMaintenanceWorkflow`.
  The install-time id must pick a side; see Design Decisions.
- Surprise: under the `integration` cargo feature `execute_workflow` is a no-op
  returning `Ok(WorkflowStart { started: true })`. The dispatch-`Err` branch is
  therefore unreachable from an integration test that drives
  `finish_installation_created_import` end to end. The failure-path test must
  target the recording function directly.
- Surprise: the existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  asserts a failure at the installation-token fetch. This seam deletes that
  fetch, so the test's premise disappears and it must be retargeted, not merely
  kept green.
- `use relay_github::org_api::OrgApiClient;` (:59) and
  `use crate::routes::onboarding::sync_membership_snapshot;` (:71) are
  referenced only inside `sync_installation_created_members` and become unused.
  `require_app_auth` keeps its caller at :2834 on the `member_removed` path and
  its import stays.
- `record_dispatch_failed` shipped at `d84f2c1b7` with a doc comment naming this
  seam as its future caller. All queries in that file are runtime `sqlx::query`
  forms, so wiring a caller introduces no `.sqlx` churn.

## Seam Boundary

- **Smallest slice now**: one commit that (a) extracts the install-time workflow
  id and the org-maintenance reuse policy as pure functions in
  `crates/relay-api/src/temporal.rs`, (b) replaces
  `sync_installation_created_members` with an enqueue-only function that starts
  the Membership-lane `OrgMaintenanceWorkflow` and records dispatch failure via
  `record_dispatch_failed`, (c) updates the `record_dispatch_failed` doc comment
  and the `OrgMaintenanceWorkflow` catalog entry, (d) updates the affected
  tests.
- **Checklist coverage**: CH-005, completing it — seam 0004 was slice 1.
- **Explicit non-scope**: worker-side `record_started` / `record_failed` /
  `record_completed` behaviour and every file under `crates/relay-worker`; the
  periodic schedule's id, interval, and jitter; `installation_created_sync_steps`
  and its unit tests; the team-import workflow and
  `start_installation_created_org_teams_workflow`; any retry, backoff, or
  outbox around Temporal dispatch; the browser e2e suites.
- **Why this is not smaller**: deleting the inline sync without the dispatch
  leaves `installation.created` silently not syncing members, and adding the
  dispatch without deleting the inline sync doubles the work for one delivery.
  The `record_dispatch_failed` call cannot be split off either: it is the only
  durable trace of a dispatch that never became a run, so shipping the enqueue
  first would open exactly the FR-6 hole this seam exists to close.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** — "anything that changes what the
  database looks like after a user action". Installing the GitHub App is a user
  action; after this seam the same action can insert an
  `org_member_snapshot_state` row with `status = failed`,
  `members_synced = 0`, `members_removed = 0`, and it moves membership-row
  writes off the request path onto the worker.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication.
- **Risk alignment**: the risk matrix concentrates on one surface — what an
  `installation.created` delivery leaves in the database. Nothing unrelated is
  bundled: the docs and test edits are consequences of that single behaviour
  change, and no worker file is touched.

## Design Decisions

### 1. Install-time workflow id

- **Options considered**: (a) `org_member_sync_{org_id}_installation_created` —
  org-scoped, mirrors the scheduled id's shape; (b)
  `org_member_sync_{org_id}_install_{installation_id}` — installation-scoped;
  (c) `org_maintenance_workflow_{org_id}_install_{installation_id}` — conforms
  to `docs/dev/temporal.md:164-167` by starting with the workflow name;
  (d) include `delivery_id`.
- **Approach chosen**: (b), `org_member_sync_{org_id}_install_{installation_id}`,
  produced by a pure function in `crates/relay-api/src/temporal.rs`.
- **Rationale**: the reuse policy is `RejectDuplicate`, which rejects a new
  start when any prior run with that id exists, open **or closed**. Under (a)
  the first install-time run permanently consumes the org's install-time id, so
  the uninstall/reinstall flow — which the pack states assigns a fresh
  installation id — could never sync members again. Under (b) each installation
  gets its own idempotency boundary, so reinstall re-runs and redelivery does
  not. (d) loses on the same axis in the opposite direction: every redelivery
  attempt carries a new `X-GitHub-Delivery` id, so a delivery-scoped id would
  start a second concurrent run for the same event — precisely the double-sync
  reported in #341. (c) is the closer reading of the naming rule but would make
  the two Membership-lane triggers for one org unrecognisable as a pair in the
  Temporal UI and in operator greps; the id must in any case differ from the
  scheduled one under the locked CH-005 decision, and the `_install_{id}` suffix
  achieves that against the `_scheduled` suffix while keeping the shared
  `org_member_sync_` prefix. The naming-rule divergence is pre-existing in the
  scheduled id; this seam does not resolve it and does not widen it.

### 2. Reuse policy stays `RejectDuplicate`, but stops being an inline literal

- **Options considered**: (a) leave the literal at temporal.rs:412 and assert
  the policy nowhere; (b) extract the policy into a pure function that :412
  calls, and unit-test the function; (c) add a policy parameter to
  `execute_org_maintenance_workflow` so the install-time path can choose
  `AllowDuplicate`.
- **Approach chosen**: (b).
- **Rationale**: the acceptance criterion requires tests that assert the
  workflow-id reuse/duplicate-start policy, "not merely that a stubbed call
  happened". A literal at :412 is not assertable, and the `integration`-feature
  no-op means no test can observe the policy through a real start. Extracting it
  and having :412 call the extracted function makes the unit test assert the
  exact value the start path passes, which is the precedent already set in this
  file by `summarize_session_workflow_id_reuse_policy()` and its test
  `summarize_session_workflow_allows_closed_retry`. (c) is rejected because
  `AllowDuplicate` only blocks concurrent open runs, so a redelivery arriving
  after the first run closed would re-run the full member sync — the #341
  behaviour. The extraction is behaviour-preserving: the value is unchanged and
  no signature changes.

### 3. `record_dispatch_failed` is called on `Err` only

- **Options considered**: (a) record whenever the workflow did not newly start,
  i.e. on `Err` and on `Ok(WorkflowStart { started: false })`; (b) record on
  `Err` only.
- **Approach chosen**: (b).
- **Rationale**: `execute_workflow` maps "workflow already started" to
  `Ok(WorkflowStart { started: false })`, so `started: false` means a prior run
  owns this idempotency boundary and is the authority on the org's snapshot
  state. `record_dispatch_failed` writes a *fresh* `failed` row with
  `members_synced = 0` and `members_removed = 0`; calling it under (a) would
  overwrite a `completed` row from the run that actually did the work every time
  GitHub redelivered the event, manufacturing a false failure. FR-6 asks for
  durable state in "the enqueue window (dispatch failed before any run
  started)", which is exactly the `Err` arm. Invariant to hold: **a duplicate
  start is a success and writes nothing.**

### 4. The Sentry/log path stays where it is; only the DB write is new

- **Options considered**: (a) make `record_installation_member_sync_failure`
  async and put the `record_dispatch_failed` write inside it; (b) keep that
  function synchronous and write-free, and perform the DB write inside the new
  enqueue function before returning `Err`.
- **Approach chosen**: (b).
- **Rationale**: (a) would give a function that today "performs no DB write" a
  pool dependency and an async signature, invalidating its unit-tested guard
  `non_blocking_install_member_sync_failure` and forcing changes at the
  `finish_installation_created_import` call site that this seam otherwise leaves
  byte-identical. (b) keeps one Sentry emission per failed delivery — the
  enqueue function returns `Err(String)` and the existing line at :2652's
  predecessor logs it — and keeps the durable write next to the dispatch that
  produced the reason string.

### 5. Lanes and `triggered_by`

- **Options considered**: `lanes: [Membership]` versus
  `lanes: [Membership, Teams]`.
- **Approach chosen**: `lanes: vec![OrgMaintenanceLane::Membership]` with
  `triggered_by: Some("installation_created")`.
- **Rationale**: only the reasonable option — team import is started separately
  by `start_installation_created_org_teams_workflow` later in the same handler,
  so including `Teams` would run it twice per install. `"installation_created"`
  reuses the exact `triggered_by` string already passed to
  `build_import_org_teams_request` for the install-time team run, keeping one
  vocabulary against the scheduler's `"temporal_schedule"`.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

Two pure functions plus one call-site substitution. Both are private to the
crate unless the tests' module path requires otherwise; neither takes `state`,
`config`, or a pool.

```rust
/// Install-time Membership-lane workflow id. Installation-scoped so a GitHub
/// redelivery dedupes and a reinstall (fresh installation id) re-runs.
fn installation_created_member_sync_workflow_id(org_id: &str, installation_id: i64) -> String
// -> format!("org_member_sync_{org_id}_install_{installation_id}")

/// The reuse policy `execute_org_maintenance_workflow` starts every
/// OrgMaintenanceWorkflow run with.
fn org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy
// -> WorkflowIdReusePolicy::RejectDuplicate
```

`execute_org_maintenance_workflow` keeps its signature
`(config: &AppConfig, workflow_id: &str, input: &OrgMaintenanceWorkflowInput) -> Result<WorkflowStart, TemporalError>`;
the inline `WorkflowIdReusePolicy::RejectDuplicate` at :412 is replaced by a call
to `org_maintenance_workflow_id_reuse_policy()`. No other behaviour in this file
changes, and `TEMPORAL_TASK_QUEUE_ADMIN` remains the queue — the worker
registers `OrgMaintenanceWorkflow` there. Advances CH-005.

### `crates/relay-api/src/routes/webhooks.rs`

Replace `sync_installation_created_members` with:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>
```

Contract, in order:

1. Unchanged early return: `Ok(())` plus the existing personal-account skip log
   when `sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers`. No
   dispatch, no DB write, no Sentry.
2. Build `OrgMaintenanceWorkflowInput { org_id: ctx.org_id.to_string(),
   triggered_by: Some("installation_created".to_string()),
   lanes: vec![OrgMaintenanceLane::Membership] }` and the workflow id from
   `installation_created_member_sync_workflow_id(&ctx.org_id.to_string(), ctx.installation_id)`.
3. Call `execute_org_maintenance_workflow`. `Ok(_)` — including
   `WorkflowStart { started: false }` — returns `Ok(())`.
4. `Err(TemporalError)` — call the new recording function below with a reason
   string derived from the `TemporalError`, then return `Err(reason)` so the
   existing `record_installation_member_sync_failure` call in
   `finish_installation_created_import` fires unchanged.

Deleted from this function and not replaced: the `require_app_auth(state)` call,
the `get_installation_token` fetch at :2670-2673, the
`relay_github::org_api::OrgApiClient` construction, and the
`sync_membership_snapshot(...)` call. After this seam the handler performs no
installation-token fetch and no member-list or member-transaction work; the
`require_app_auth` caller at :2834 on the `member_removed` path is untouched.
Remove the now-unused imports at :59 (`OrgApiClient`) and :71
(`sync_membership_snapshot`); keep the `require_app_auth` import.

New sibling function, kept separate so the failure path is reachable from a test
without a Temporal error:

```rust
async fn record_installation_created_dispatch_failure(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    reason: &str,
)
```

It calls
`org_member_snapshot_state::record_dispatch_failed(ctx.scope, pool, reason)`
and returns `()`. Its `Err(DbError)` is logged with `tracing::warn!` and
`relay_errors::capture_message` at the default warning level per
`docs/dev/errors.md`; it is never propagated. Invariant: this function cannot
turn a member-sync failure into a webhook failure (FR-4).

`finish_installation_created_import` (:2601-2652) changes at one line only — the
`sync_installation_created_members(...)` call becomes
`enqueue_installation_created_member_sync(...)`. The `member_sync_result`
binding, the `record_installation_member_sync_failure` call on `Err`, the
`StartTeamWorkflow` early return, and the
`start_and_log_installation_team_workflow` call keep their current order, which
is what preserves "team import must still start regardless of member-sync
outcome" and the "team import workflow started" message. `record_installation_member_sync_failure`
itself, its guard `non_blocking_install_member_sync_failure`,
`installation_created_sync_steps`, and `auto_join_installation_sender` are
unchanged. Advances CH-005.

**Decision rule for the two ambient dependencies.** The `PgPool` passed to
`record_dispatch_failed` and the `&AppConfig` passed to
`execute_org_maintenance_workflow` must be obtained from `state` using the same
accessors already used elsewhere in `webhooks.rs` — the pool accessor
`handle_member_removed` uses for its `OrgRepo` call, and the config accessor the
existing `start_installation_created_org_teams_workflow` path uses. Do not add a
field to `AppState`, do not thread a new parameter through
`finish_installation_created_import`, and do not open a second pool.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

Doc-comment only. `record_dispatch_failed`'s comment currently reads "Caller:
the installation.created enqueue path (wired by the next CH-005 seam)"; replace
it with the now-true statement naming
`relay_api::routes::webhooks::record_installation_created_dispatch_failure` as
the caller and stating that it is called only when the Temporal start returns
`Err`, never on a duplicate start. Function body, signature, and SQL unchanged.
Required by `docs/dev/documentation.md`. Advances CH-005.

### `docs/temporal-workflow-catalog.md`

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add the
install-time trigger: id form `org_member_sync_{org_id}_install_{installation_id}`,
`lanes: [Membership]`, `triggered_by: "installation_created"`, reuse policy
`RejectDuplicate`, task queue `TEMPORAL_TASK_QUEUE_ADMIN`, and one line stating
that install-time and scheduled ids are disjoint by construction so neither run
suppresses the other (locked CH-005 decision). Advances CH-005.

## Production Deploy Safety

Branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; the PR
targets that branch and merges only after PR #402. No migration and no schema
change — `record_dispatch_failed` and the `members_removed` column shipped in
`d84f2c1b7` and `5a1e9d0c3` respectively, both already in the stack, so this
seam cannot reach production ahead of the writer it calls. The API deploy is
independent of the worker: `OrgMaintenanceWorkflow` is already registered on
`TEMPORAL_TASK_QUEUE_ADMIN` by the running worker binary since release 2026.05,
so a dispatch from a newly deployed API is picked up by the currently deployed
worker with no worker change. Rollback is a plain revert; reverting restores the
inline sync and leaves any `failed` rows written in the interim, which the next
scheduled run overwrites through the normal worker path.

## Test Plan

Unit — `crates/relay-api/src/temporal.rs` `mod tests` (no DB, no feature gate):

- `installation_created_member_sync_workflow_id_is_installation_scoped` — the id
  for one `(org_id, installation_id)` pair is stable across calls, and two
  different installation ids for the same org produce different ids. Expected:
  passes; this is the redelivery-dedupe and reinstall-re-run contract.
- `installation_created_member_sync_workflow_id_never_collides_with_scheduled` —
  the produced id ends with `_install_{installation_id}` and does not end with
  `_scheduled`. Expected: passes; this is the locked CH-005 distinctness
  decision, asserted without importing anything from `relay-worker`.
- `org_maintenance_workflow_rejects_closed_duplicate` — asserts
  `org_maintenance_workflow_id_reuse_policy()` is
  `WorkflowIdReusePolicy::RejectDuplicate`, with the test name stating why:
  `RejectDuplicate` rejects prior runs whether open or closed. Mirrors
  `summarize_session_workflow_allows_closed_retry`. Expected: passes.

Unit — `crates/relay-api/src/routes/tests/webhooks_tests.rs`: existing
`installation_created_sync_steps` and `non_blocking_install_member_sync_failure`
tests must still pass unmodified. No new unit test here.

Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`
(`--features integration`):

- Retarget `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  to `installation_created_enqueues_member_sync_and_proceeds_to_team_import`.
  Its premise — a failure at the installation-token fetch — is deleted by this
  seam. Keep `TestDb::lazy_unreachable_pool()` and keep pointing the GitHub base
  URL at an unreachable address via `test_state_unreachable_app_auth`, then
  assert that `finish_installation_created_import(state, ctx, false)` returns
  `Ok` containing "team import workflow started". Expected: passes, and it is a
  live assertion rather than a tautology — the unreachable GitHub base URL plus
  the lazily-unreachable pool mean the test fails if any installation-token
  fetch, member-list call, or DB write is reintroduced on the success path.
- New `installation_created_dispatch_failure_records_failed_snapshot_state`,
  using the `self_onboarding_integration_tests.rs` pattern (`TestDb::new()` plus
  `test_state(pool)`): seed the org with
  `OrgRepo::upsert_installation_from_webhook`, call
  `record_installation_created_dispatch_failure` directly with a synthetic
  reason, then assert via `get_latest` that the row has `status = failed`,
  `failure_reason` containing the reason, `members_synced = 0`, and
  `members_removed = 0`. Expected: passes. This test exists because under the
  `integration` feature `execute_workflow` is compiled as a no-op returning
  `Ok(WorkflowStart { started: true })`, so the dispatch-`Err` branch is
  unreachable through the full handler and FR-6 can only be asserted against the
  recording function.

Verification commands:

```
RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed
cargo doc --no-deps --workspace
```

No SQL is added or altered — `record_dispatch_failed` ships intact from seam
0004, and this seam writes no new `sqlx::query` string — so
`cargo sqlx prepare --workspace -- --tests --features integration` is not
required by `docs/dev/testing.md:177-190`. If implementation nonetheless
introduces any query string, run it and expect a zero `.sqlx` diff.

Slow-path verification: recommended, `agent-tests/ftue.test.toml` only. It is
the one suite that drives the real `installation.created` install flow against
real Temporal and worker, so it is the only place the enqueue is exercised
without the `integration` no-op. It asserts only memberships produced by
`auto_join_installation_sender` and never reads `org_member_snapshot_state`, so
it must stay green unmodified — a failure there means the handler's synchronous
prefix regressed. `agent-tests/selected-member-invite-lifecycle.test.toml` and
`agent-tests/github-oauth-canonical-only.test.toml` need no changes: the former
polls for `status = completed` on a path this seam does not touch, and the
latter has no install flow.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Workflow id omits `installation_id`, so `RejectDuplicate` permanently consumes the org's install-time id | Uninstall/reinstall never re-syncs members; the org's membership silently rots until the next 24h scheduled run | Agent must check instructions | Addressed — Design Decision 1 pins the installation-scoped id |
| Workflow id includes `delivery_id` | Every GitHub redelivery starts a second concurrent run for one event — the #341 double-sync, moved from inline to Temporal | Agent must check instructions | Addressed — Design Decision 1 rejects delivery scoping |
| Install-time id collides with `org_member_sync_{org}_scheduled` | An install-time run suppresses the periodic run or vice versa, violating the locked CH-005 decision | Agent must confirm with user | Addressed — `_install_{id}` vs `_scheduled` suffixes, asserted by `installation_created_member_sync_workflow_id_never_collides_with_scheduled` |
| `record_dispatch_failed` called on `Ok(started: false)` | A redelivery overwrites a `completed` row with `failed`, `members_synced = 0` — a fabricated failure on a healthy org | Agent must confirm with user | Addressed — Design Decision 3 restricts the write to the `Err` arm |
| Temporal start returns `Err` after the server actually accepted the start | A `failed` row is written for a run that is in fact executing; the worker's later `record_started` supersedes it | Agent may decide | Addressed — bounded and self-healing; the window is one worker start and the row carries the dispatch reason |
| `record_dispatch_failed` itself returns `DbError` | The dispatch failure leaves no durable trace, weakening FR-6 for that delivery | Agent must check instructions | Addressed — warn plus `capture_message` at default warning level per `docs/dev/errors.md`; never propagated, so FR-4 holds |
| Dispatch succeeds but the worker fails in `sync_org_members.rs` before `record_started` (org lookup, installation load, app-auth check, token fetch, ~lines 40-102) | No `org_member_snapshot_state` row is written at all; the failure is visible only as Temporal activity retries | Agent must ask user what to do | Open question — outside this seam's enqueue window and outside CH-005; no worker file is in scope. Flag to the human at the Tier 3 gate as a residual FR-6 gap |
| Member rows now appear after the webhook response instead of during it | A client or e2e assertion that read memberships immediately post-install sees fewer rows | Agent may decide | Addressed — `ftue.test.toml` asserts only `auto_join_installation_sender` memberships, which still land synchronously before any member-sync step |

## Dependencies

- Seam 0004 must be committed: it ships `record_dispatch_failed` at `d84f2c1b7`,
  the only durable-write primitive this seam calls. The branch is cut from
  `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`, which contains it.
- The deployed worker must register `OrgMaintenanceWorkflow` on
  `TEMPORAL_TASK_QUEUE_ADMIN` — true since release 2026.05, no action required.
