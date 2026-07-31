---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue installation.created member sync onto the Membership lane"
tier: 3
tier_rationale: "Tier 3 because installing the app now changes what the database looks like after a user action: the enqueue path writes an org_member_snapshot_state failed row and the dispatched worker run writes snapshot rows the install path never produced."
commit_slots: 2
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Seam 0004 shipped `record_dispatch_failed` with no caller. This seam supplies that caller by replacing the inline member sync in the `installation.created` handler with a Membership-lane `OrgMaintenanceWorkflow` dispatch, closing the enqueue half of FR-6 and removing the blocking token fetch that pushed large-org installs past GitHub's delivery budget (issue #341)."
summary: "The installation.created handler enqueues the Membership lane instead of syncing members inline, and records dispatch failures durably."
key_points:
  - "Install-time workflow id is `org_member_sync_{org_id}_install_{installation_id}` under the existing `RejectDuplicate` policy, structurally distinct from the scheduled id."
  - "Dispatch `Err` writes a durable `failed` row via `record_dispatch_failed`; a duplicate start returns `Ok` and writes nothing."
  - "Team-import start, webhook success semantics, and every `relay-worker` file are unchanged."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags:
  - workflow_id_reuse_policy
  - db_write_on_webhook_path
  - temporal_dispatch_failure_handling
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-16"
---

# Seam Plan: 0005 - Enqueue installation.created member sync onto the Membership lane

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Installing the GitHub App no longer syncs org members while GitHub waits for the
webhook response. The handler hands the work to the background Membership job
instead and answers GitHub immediately. This completes CH-005 and fixes issue
#341, where a redelivered install event ran two concurrent member syncs for one
org and a large-org install blew past GitHub's ~10s response budget. Operators
see member counts land seconds after install rather than during it, and a
failure to hand off the job now leaves a visible `failed` row instead of only a
Sentry message.

Tier 3 detail: the risky change is that a user action (app install) now writes to
`org_member_snapshot_state` from the API — a `failed` row via
`record_dispatch_failed` when workflow dispatch errors — and starts a Temporal
workflow under a new workflow id. The carrying entry is
`enqueue_installation_created_member_sync` in
`crates/relay-api/src/routes/webhooks.rs`. Blast radius: the `installation.created`
path only. Out of scope: the scheduled Membership schedule, all `relay-worker`
behavior including `record_failed`, and the `member_removed` and
`repository_renamed` handlers in the same file.

## Discovery Summary

`record_dispatch_failed` (`crates/relay-db/src/repos/org_member_snapshot_state.rs`,
shipped by seam 0004 at `d84f2c1b7`) has no production caller and a doc comment
naming this seam as the caller. It writes a fresh `failed` row with
`members_synced = 0` and `members_removed = 0`, so it is the correct primitive for
a run that never started.

The handler's control flow already satisfies FR-4. In
`finish_installation_created_import` (:2601-2652) the member-sync result is
consumed by `record_installation_member_sync_failure` and then discarded; team
import runs afterwards gated only on `InstallationCreatedSyncStep::StartTeamWorkflow`.
Nothing in that ordering has to change — only the callee behind the first call.

`record_installation_member_sync_failure` (:2704-2718) performs no DB write. It
warns and calls `relay_errors::capture_message`. So today a failed install-time
sync leaves zero durable state, which is exactly the gap FR-6 assigns to CH-005.

Two surprises shape the test plan.

First, `execute_workflow` is compiled as a no-op returning
`Ok(WorkflowStart { started: true })` under the `integration` feature. The
dispatch-failure branch is therefore unreachable from
`webhooks_integration_tests.rs`, and cannot be covered by an integration test at
all.

Second, the existing integration test
`installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
manufactures its failure by pointing GitHub's base URL at an unreachable address
and letting the token fetch at :2670-2673 fail. This seam deletes that token
fetch, so the test's premise disappears. It must be rewritten, not merely kept
green.

Third, the two Membership-lane workflow ids will not share a naming stem with
the workflow type. `scheduler.rs:626-637` uses `org_member_sync_{org}_scheduled`,
while `docs/dev/temporal.md:164-167` requires ids to start with the workflow name
in snake_case — `OrgMaintenanceWorkflow` is `org_maintenance_workflow`. The
deviation is pre-existing; see Design Decision 1.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` extracts the install-time workflow id
  and the reuse policy into pure functions in `crates/relay-api/src/temporal.rs`
  with unit tests, changing no behavior. `c2` swaps the handler's inline sync for
  a Membership-lane dispatch, wires `record_dispatch_failed` on dispatch error,
  and updates the affected tests and docs.
- **Checklist coverage**: CH-005. With seam 0004 this completes the item.
- **Explicit non-scope**: the worker's Membership-lane core
  (`crates/relay-worker/src/core/sync_org_members.rs`) and its activity wrapper
  keep their current `record_started` / `record_failed` semantics; the gap where
  pre-`record_started` failures (lines ~40-102) leave no durable row stays open.
  The periodic schedule, its 24h interval, and its jitter are untouched. No
  paddock suite is modified. `record_installation_member_sync_failure` and its
  guard `non_blocking_install_member_sync_failure` keep their current bodies.
- **Why this is not smaller**: removing the inline sync without wiring the
  dispatch would silently drop install-time member sync; wiring the dispatch
  without `record_dispatch_failed` would ship a window that violates FR-6. `c1`
  is the only part separable, and it is separated.

## Tier Rationale and Gates

- **Tier evidence**: the master plan's Approval Tiers category "anything that
  changes what the database looks like after a user action". Installing the app
  now causes an API-side write to `org_member_snapshot_state` on the dispatch-error
  branch, and causes worker-side snapshot rows for an org that previously got none
  until the next scheduled run.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation, and that approval covers both declared slots. After
  implementation: report-reviewer approval plus a `/discuss` human approval before
  the final commit and any publication, per **Review Process**.
- **Risk alignment**: every row in the risk matrix traces to the one dispatch
  boundary. The concerns are not independent and must not be split further.

## Design Decisions

### 1. Install-time workflow id shape

- **Options considered**: (a) `org_member_sync_{org_id}_install_{installation_id}`;
  (b) `org_maintenance_workflow_{org_id}_install_{installation_id}`, literal to
  `docs/dev/temporal.md:164-167`; (c) key on the delivery id,
  `org_member_sync_{org_id}_delivery_{delivery_id}`.
- **Approach chosen**: (a).
- **Rationale**: (c) fails the seam's purpose. GitHub assigns a new
  `X-GitHub-Delivery` id to every redelivery of the same event, so a
  delivery-keyed id gives each redelivery its own idempotency boundary and
  reproduces the concurrent double-sync in issue #341. (b) is doc-literal but puts
  the two Membership-lane ids in different naming families, so an operator cannot
  find an org's install-time and scheduled runs with one prefix. The deviation
  from `docs/dev/temporal.md:164-167` already exists at `scheduler.rs:626-637`
  and (a) does not widen it. Org id plus installation id is precisely the
  "business identifiers that give the run its idempotency boundary" that the doc
  asks for: uninstall-then-reinstall assigns a fresh installation id, which
  correctly reopens the boundary for a genuinely new install. The locked CH-005
  decision is satisfied structurally — `_install_{installation_id}` can never
  equal `_scheduled`, for any org or installation id.
- The `is_replay` parameter of `finish_installation_created_import` is not
  repurposed as a dedupe signal. The workflow id is the sole idempotency
  boundary for this path.

### 2. Reuse policy stays `RejectDuplicate`

- **Options considered**: (a) reuse `execute_org_maintenance_workflow` unchanged
  with its hardcoded `WorkflowIdReusePolicy::RejectDuplicate` (temporal.rs:412);
  (b) add a policy parameter and pass `AllowDuplicate` for the install-time call.
- **Approach chosen**: (a), with the literal at :412 replaced by a call to a new
  pure function so the policy is assertable.
- **Rationale**: `RejectDuplicate` rejects a start when any prior run with that
  id — open **or closed** — exists. That is the property issue #341 needs: a
  redelivery arriving after the first install-time run has already finished must
  not start a second sync. `AllowDuplicate` blocks only concurrent open runs and
  would let a redelivered event re-sync minutes later. Adding a policy parameter
  would also change the signature for the existing caller, for no behavior the
  install path needs. The pure function follows the in-file precedent
  `summarize_session_workflow_id_reuse_policy()` with its unit test
  `summarize_session_workflow_allows_closed_retry`, and is what makes the
  acceptance requirement — assert the policy, "not merely that a stubbed call
  happened" — testable.

### 3. A duplicate start is not a dispatch failure

- **Options considered**: (a) treat only `Err` as a dispatch failure; (b) treat
  `Ok(WorkflowStart { started: false })` as a failure too and record it.
- **Approach chosen**: (a).
- **Rationale**: `execute_workflow` maps Temporal's "workflow already started"
  error to `Ok(WorkflowStart { started: false })`. That value means the
  idempotency boundary did its job, so per Design Decision 2 it is the intended
  outcome of a redelivery, not a fault. Recording it would write a `failed` row
  with `members_synced = 0` over an org whose sync is running or already done,
  destroying the signal `get_latest` exists to carry. This branch logs and
  returns `Ok(())`.

### 4. Durable failure write and its own failure

- **Options considered**: for a `record_dispatch_failed` call that itself returns
  `Err(DbError)` — (a) log at warning level and continue; (b) log at error level;
  (c) propagate and fail the webhook response.
- **Approach chosen**: (a).
- **Rationale**: (c) is forbidden by FR-4 — the response to GitHub is success
  whenever the delivery was structurally valid, whatever the member-sync step did.
  Between (a) and (b), `docs/dev/errors.md` reserves error level for data-loss
  paths and defaults `capture_message` to warning. A failed snapshot-state write
  loses no user data, and the failure signal still reaches Sentry through the
  unchanged `record_installation_member_sync_failure` call that follows. Warning
  is correct. The dispatch error is still returned to the caller after the
  recording attempt, so the existing warn-and-capture path runs exactly as it does
  today.

### 5. Rename the member-sync function rather than keep its name

- **Options considered**: (a) keep `sync_installation_created_members` and change
  its body; (b) rename to `enqueue_installation_created_member_sync`.
- **Approach chosen**: (b).
- **Rationale**: after this seam the function performs no sync. `docs/dev/documentation.md`
  requires doc comments on touched functions to be accurate after the change, and
  a function named `sync_…` that only enqueues is the same defect in the symbol
  name. The call site in `finish_installation_created_import` is the only caller,
  so the rename is one line of blast radius.

### 6. Lane set is `[Membership]` only

- **Approach chosen**: `lanes: vec![OrgMaintenanceLane::Membership]`; only
  reasonable option.
- **Rationale**: team import keeps its own dispatch through
  `start_and_log_installation_team_workflow`. Including `Teams` would start the
  same import twice per install. `Billing` is outside CH-005.

### 7. Covering the dispatch-failure branch without Temporal

- **Options considered**: (a) an integration test that forces a dispatch error;
  (b) a pure classifier function in `webhooks.rs`, unit-tested.
- **Approach chosen**: (b).
- **Rationale**: (a) is impossible — under the `integration` feature
  `execute_workflow` never contacts Temporal and always returns
  `Ok(WorkflowStart { started: true })`. A pure classifier matches the file's
  existing testable-guard pattern (`installation_created_sync_steps`,
  `non_blocking_install_member_sync_failure`) and lets the three outcomes of
  Design Decision 3 be asserted directly.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs` (CH-005)

Add two pure functions, both unit-testable in the file's existing `mod tests`:

```rust
pub(crate) fn install_org_member_sync_workflow_id(org_id: &str, installation_id: i64) -> String
pub(crate) fn org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy
```

`install_org_member_sync_workflow_id` returns
`org_member_sync_{org_id}_install_{installation_id}` per Design Decision 1.
`org_maintenance_workflow_id_reuse_policy` returns
`WorkflowIdReusePolicy::RejectDuplicate`, and the inline literal at :412 is
replaced by a call to it — the returned value must not change, per Design
Decision 2.

`execute_org_maintenance_workflow` keeps its current signature. If
`WorkflowStart::started` is not readable from `crate::routes::webhooks`, widen
that field to `pub(crate)` here rather than moving dispatch logic into the
route module.

### `crates/relay-api/src/routes/webhooks.rs` (CH-005)

Rename `sync_installation_created_members` to
`enqueue_installation_created_member_sync`, keeping the signature shape:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>
```

Preserved: the early `Ok(())` return with the personal-account skip log when
`sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers`. Removed: the
`require_app_auth(state)` call, the `get_installation_token` fetch at :2670-2673,
the `OrgApiClient` construction, and the inline `sync_membership_snapshot(...)`
call.

New body contract, in order:

1. Build `OrgMaintenanceWorkflowInput { org_id: ctx.org_id.to_string(), triggered_by: Some("installation_created".to_string()), lanes: vec![OrgMaintenanceLane::Membership] }`.
   The `triggered_by` string matches the value
   `start_installation_created_org_teams_workflow` already passes to
   `build_import_org_teams_request`, so both install-time runs are attributable
   from workflow input alone.
2. Call `execute_org_maintenance_workflow` with the id from
   `install_org_member_sync_workflow_id(&ctx.org_id.to_string(), ctx.installation_id)`
   and the `AppConfig` handle `AppState` already exposes to other Temporal calls
   in this crate. Do not add a new `AppState` field.
3. Classify the result with the new classifier below.
4. On a recorded failure, call
   `record_dispatch_failed(ctx.scope, <the PgPool AppState already exposes to relay-db repo calls>, &reason)`
   before returning `Err(reason)`. Handle its own `Err` per Design Decision 4.

Add the classifier, pure and unit-testable:

```rust
fn installation_created_dispatch_failure_reason<E: std::fmt::Display>(
    dispatch: &Result<bool, E>,
) -> Option<String>
```

The `bool` is `WorkflowStart::started`. Returns `None` for `Ok(true)` and
`Ok(false)`; returns
`Some(format!("installation.created workflow dispatch failed: {e}"))` for
`Err(e)`. The reason is not truncated — column fit is `record_dispatch_failed`'s
concern. The generic bound keeps the function testable without constructing a
`TemporalError`.

`finish_installation_created_import` (:2601-2652) changes only the callee name on
the `member_sync_result` line. Its ordering — empty-`sync_steps` early return,
member sync, `record_installation_member_sync_failure` on `Err`,
`StartTeamWorkflow` gate, then `start_and_log_installation_team_workflow` — is
unchanged, which is what keeps FR-4 and the "team import must still start"
acceptance clause true by construction.

Imports: delete `use relay_github::org_api::OrgApiClient;` (:59) and
`use crate::routes::onboarding::sync_membership_snapshot;` (:71), both referenced
only inside the replaced function. Keep the `require_app_auth` import — the
`member_removed` path at :2834 still calls it. Decision rule for anything else:
remove exactly the imports `cargo check -p relay-api` reports unused after the
change, and no others.

Untouched in this file: `handle_installation_deleted`, `handle_member_removed`
(:2820-2871), `handle_repository_renamed` (:2903-2930),
`auto_join_installation_sender`, `installation_created_sync_steps`, and
`record_installation_member_sync_failure`.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs` (CH-005)

Doc-comment change only. Replace *"Caller: the installation.created enqueue path
(wired by the next CH-005 seam)"* with the now-true caller:
`enqueue_installation_created_member_sync` in
`crates/relay-api/src/routes/webhooks.rs`. No query, signature, or behavior
change; no new `sqlx::query` string in this seam.

### `docs/temporal-workflow-catalog.md` (CH-005)

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add the
install-time trigger: workflow id `org_member_sync_{org}_install_{installation_id}`,
`triggered_by: "installation_created"`, `lanes: [Membership]`, reuse policy
`RejectDuplicate`, and one line stating that the install-time id can never
collide with `org_member_sync_{org}_scheduled`.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Extract install-time workflow id and reuse policy as pure fns; replace the inline policy literal at :412. No behavior change. | `crates/relay-api/src/temporal.rs` (`install_org_member_sync_workflow_id`, `org_maintenance_workflow_id_reuse_policy`, `execute_org_maintenance_workflow`), `mod tests` in the same file | `./scripts/cargo-agent.sh test --changed` |
| c2 | Swap inline member sync for Membership-lane dispatch, wire `record_dispatch_failed`, update tests and docs. | `crates/relay-api/src/routes/webhooks.rs`, `crates/relay-api/src/routes/tests/webhooks_tests.rs`, `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`, `crates/relay-db/src/repos/org_member_snapshot_state.rs`, `docs/temporal-workflow-catalog.md` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` |

## Production Deploy Safety

Stacked on PR #402. This branch must not merge ahead of
`feat/rl301-ch-005-dispatch-failure-reset`, because `record_dispatch_failed` only
exists there.

No schema change and no new SQL. `members_removed` already exists from CH-003
(`5a1e9d0c3`), in the same stack.

No worker deploy ordering requirement: the worker binary has registered
`OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` since release 2026.05, so
the dispatch target exists before this API change deploys.

The install-time workflow id is new, so no in-flight or closed run can collide
with it at deploy time.

Rollback: reverting the API commits restores the inline sync and stops new
install-time dispatches. Already-dispatched runs complete on the worker and write
their own `record_completed` / `record_failed` rows; nothing is orphaned.

## Test Plan

Unit — `crates/relay-api/src/temporal.rs` `mod tests`:

- `install_org_member_sync_workflow_id_is_distinct_from_scheduled_id` — the id for
  an org never equals `org_member_sync_{org}_scheduled` for that org. Enforces the
  locked CH-005 decision.
- `install_org_member_sync_workflow_id_changes_with_installation_id` — same org,
  two installation ids, two ids. Encodes the reinstall boundary from Design
  Decision 1.
- `org_maintenance_workflow_rejects_duplicate_workflow_ids` — the policy fn returns
  `WorkflowIdReusePolicy::RejectDuplicate`. This is the acceptance clause's
  policy assertion, and it holds without a stubbed Temporal call.

Unit — `crates/relay-api/src/routes/tests/webhooks_tests.rs`:

- `dispatch_failure_reason_is_none_for_started_run` — `Ok(true)` yields `None`.
- `duplicate_start_is_not_a_dispatch_failure` — `Ok(false)` yields `None`. Guards
  Design Decision 3 against regression.
- `dispatch_error_produces_recorded_failure_reason` — `Err` yields `Some`, and the
  reason carries the underlying error text.

Integration (`--features integration`) —
`crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`:

- Rewrite `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`.
  Its unreachable-GitHub premise is dead once the token fetch is removed. Keep the
  name and re-point the assertion: with `test_state_unreachable_app_auth`,
  `finish_installation_created_import(state, ctx, false)` still returns the
  "team import workflow started" message, and the run makes no GitHub call at all.
  Under this feature `execute_workflow` is a no-op returning
  `Ok(WorkflowStart { started: true })`, so this asserts the FR-4 non-blocking
  guarantee on the new code path.
- Add `installation_created_skips_enqueue_for_personal_account` — a payload whose
  `sync_steps` lack `SyncOrgMembers` reaches team import with no dispatch and no
  `org_member_snapshot_state` row.
- Add `installation_created_enqueue_writes_no_snapshot_row_on_success` — using the
  real-DB pattern from `self_onboarding_integration_tests.rs` (`TestDb::new()` plus
  `test_state(pool)`, org seeded with `OrgRepo::upsert_installation_from_webhook`),
  `get_latest` returns `None` after a successful install-time enqueue. The API
  never calls `record_started`; that stays the worker's job.

The dispatch-error branch has no integration coverage by construction, per Design
Decision 7. Its behavior is pinned by the classifier unit tests plus reading the
one call to `record_dispatch_failed`.

Commands:

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — the acceptance gate
  in root `AGENTS.md`.
- `cargo sqlx prepare --workspace -- --tests --features integration` — required by
  `docs/dev/testing.md:177-190`; this seam adds no `sqlx::query` string, so a
  non-zero `.sqlx` diff means something unplanned changed and is a stop condition.
- `cargo doc --no-deps --workspace` — required by `docs/dev/documentation.md` for
  the `record_dispatch_failed` and renamed-function doc comments.
- `rg -n "get_installation_token|sync_membership_snapshot|OrgApiClient" crates/relay-api/src/routes/webhooks.rs`
  — proves the acceptance clause "no inline installation-token fetch or
  member-list/member-tx work". Expected: zero hits in the `installation.created`
  path, and zero hits for `sync_membership_snapshot` and `OrgApiClient` anywhere in
  the file. Hits belonging to `handle_member_removed` (:2820-2871) are pre-existing
  and out of scope.
- `git diff --stat -- crates/relay-worker` — expected empty, per the acceptance
  clause that no worker files are touched.

Slow-path: recommended, and worth the cost here. Real Temporal dispatch is
exercised nowhere else, because the `integration` feature no-ops `execute_workflow`.
Run the paddock suites `ftue.test.toml` (drives the real `installation.created`
install flow) and `selected-member-invite-lifecycle.test.toml` (polls
`org_member_snapshot_state.status = completed` against real Temporal and worker)
from `agent-tests/`, after approval, before the final commit. Neither suite file
changes: `ftue.test.toml` (:163-206) asserts only the memberships
`auto_join_installation_sender` writes before any member-sync step, so the new
asynchronous path cannot destabilize it.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Install-time id family deviates from `docs/dev/temporal.md:164-167` | Third naming convention for Temporal ids if the doc is later enforced | Agent must confirm with user | Addressed — Design Decision 1; deviation is pre-existing at `scheduler.rs:626-637` and is put to the Tier 3 gate |
| `RejectDuplicate` suppresses a legitimate re-sync after a failed install-time run | Org's members stay stale until the next scheduled run, up to 24h plus jitter | Agent must check instructions | Addressed — the scheduled Membership lane is the recovery path, and the `failed` row from `record_dispatch_failed` makes the window visible to `get_latest` |
| Duplicate start misclassified as failure | A `failed` row with `members_synced = 0` overwrites the state of a healthy in-flight run | Agent may decide | Addressed — Design Decision 3, guarded by `duplicate_start_is_not_a_dispatch_failure` |
| `record_dispatch_failed` itself errors | The enqueue window leaves no durable row, breaking FR-6 for that install | Agent must check instructions | Addressed — Design Decision 4: warn plus Sentry at warning level; webhook still succeeds per FR-4 |
| Worker fails before `record_started` (`sync_org_members.rs` lines ~40-102) | No durable row even though dispatch succeeded; FR-6 gap persists on the worker side | Agent must confirm with user | Deferred — explicit non-scope; the acceptance clause forbids worker files in this seam |
| Rewritten integration test asserts less than the one it replaces | Loss of regression coverage for FR-4 on the install path | Agent may decide | Addressed — Test Plan keeps the FR-4 assertion and adds the personal-account and no-snapshot-row cases |
| Install-time run and scheduled run overlap for one org | Two concurrent Membership syncs for the same org | Agent must check instructions | Open question for the Tier 3 gate — the locked decision mandates distinct ids, so concurrency is permitted by design; the worker's `record_started` / `record_completed` sequencing is unchanged by this seam |

## Dependencies

- Seam 0004 committed at `d84f2c1b7`, which supplies `record_dispatch_failed`.
- Branch cut from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`.
- The worker registering `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN`,
  shipped in release 2026.05. No new worker deploy is required.
