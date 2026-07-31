---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "installation.created enqueues Membership-lane OrgMaintenanceWorkflow"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: a user's install action now produces different database state — inline membership writes stop and dispatch failures write a durable failed snapshot row."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from feat/rl301-ch-005-dispatch-failure-reset @ b3f81d42e; PR targets feat/rl301-ch-005-dispatch-failure-reset"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Second and final CH-005 slice. Seam 0004 shipped record_dispatch_failed with no caller; this seam removes the inline install-time member sync that caused issue #341 and wires the enqueue path that 0004's reset operation was built for."
summary: "handle_installation_created stops syncing org members inline and instead starts the worker's Membership-lane OrgMaintenanceWorkflow, durably recording dispatch failures via record_dispatch_failed."
key_points:
  - "Install-time workflow id org_member_sync_{org_id}_install_{installation_id} under RejectDuplicate: dedupes GitHub redeliveries, never collides with the scheduled id, never blocks a reinstall."
  - "Dispatch outcome handling is split into a fn taking Result<WorkflowStart, String> so the durable failed-row write is testable against a real DB despite the integration-feature Temporal no-op."
  - "Verification centers on workflow-id and reuse-policy assertions plus a real-DB failed-row assertion, not stubbed-call checks; team import must still start on every member-sync outcome."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags: ["temporal-dispatch", "webhook-behavior", "user-action-db-state"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - installation.created enqueues Membership-lane OrgMaintenanceWorkflow

Front matter above is the skim index. Sections below are the full reviewable
body.

## Human Summary

When a GitHub org installs the app, relay currently imports the whole member
list inside the webhook request, which broke twice in issue #341: a redelivered
event ran the import concurrently with itself, and a large org blew GitHub's
~10-second response budget. After this seam the webhook only enqueues the same
background member-sync job the nightly schedule already runs, so installs
respond fast and duplicates are rejected by the job system itself. If enqueueing
fails, the failure is written to the member-sync status table so operators and
later runs can see it — the last unrecorded failure window closes. Team import
still starts on every install, whatever member sync does.

Tier 3 specifics: the risky change is that a user's install action now writes
different database state — inline membership writes at install time stop, and a
dispatch failure writes a `failed` row via
`OrgMemberSnapshotState::record_dispatch_failed`. The carrying entry is
`crates/relay-api/src/routes/webhooks.rs`, fn `enqueue_installation_member_sync`
(renamed from `sync_installation_created_members`). Blast radius: the
`installation.created` handler only. The worker's sync core, its `record_failed`
semantics, the periodic schedule, team import, and `auto_join_installation_sender`
are out of scope and unchanged.

## Discovery Summary

- Everything this seam needs already exists with no glue between the pieces:
  `execute_org_maintenance_workflow` starts the right workflow on
  `TEMPORAL_TASK_QUEUE_ADMIN` with `WorkflowIdReusePolicy::RejectDuplicate`;
  `record_dispatch_failed` shipped in seam 0004 with a doc comment naming this
  seam as its caller; the worker has registered `OrgMaintenanceWorkflow` on the
  admin queue since release 2026.05.
- `execute_workflow` already maps Temporal "workflow already started" to
  `Ok(WorkflowStart { started: false })`, so redelivery dedupe needs no new
  error handling — a duplicate start is a success, not a failure.
- Surprise 1: under the `integration` cargo feature `execute_workflow` is a
  no-op returning `Ok(WorkflowStart { started: true })`. No integration test
  can produce a real dispatch failure, which forces the testability split in
  Design Decision 3.
- Surprise 2: the existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  asserts a failure at the installation-token fetch. That fetch ceases to exist
  after this seam, so the test's premise inverts: with unreachable GitHub the
  member-sync step must now succeed, which itself proves no inline GitHub work
  remains.
- Surprise 3: the shipped scheduled workflow id `org_member_sync_{org}_scheduled`
  at `crates/relay-worker/src/scheduler.rs:626-637` does not follow the
  `docs/dev/temporal.md:164-167` rule that ids start with the snake_case
  workflow name. The install-time id must pick a side; Design Decision 1.
- The imports `OrgApiClient` at webhooks.rs:59 and `sync_membership_snapshot`
  at webhooks.rs:71 are referenced only inside the function being rewritten,
  so both are removed. The `require_app_auth` caller at webhooks.rs:2834
  belongs to `member_removed` and stays.

## Seam Boundary

- **Smallest slice now**: rewrite the install-time member-sync step in
  `crates/relay-api/src/routes/webhooks.rs` from inline sync to workflow
  enqueue; record dispatch failures via `record_dispatch_failed`; add the
  workflow-id and reuse-policy pure fns and their tests in
  `crates/relay-api/src/temporal.rs`; update the affected integration tests,
  the seam-0004 doc comment, and the workflow catalog entry. One commit.
- **Checklist coverage**: CH-005 — this slice completes it; slice 1 was
  seam 0004.
- **Explicit non-scope**: no worker files. `crates/relay-worker/src/core/sync_org_members.rs`,
  `src/activities/sync_org_members.rs`, and `src/scheduler.rs` are untouched,
  so worker-side `record_failed` semantics and the pre-`record_started` retry
  window stay exactly as shipped, per FR-6's "as the worker path already does".
  `auto_join_installation_sender`, `handle_installation_deleted`,
  `handle_member_removed`, `handle_repository_renamed`, and the team-import
  start path are untouched.
- **Why this is not smaller**: removing the inline sync without the durable
  dispatch-failure record would violate FR-6's enqueue-window guarantee, and
  recording dispatch failures without removing the inline sync leaves both
  #341 defects in place. The two halves are only correct together, and the
  acceptance criteria test them as one behavior.

## Tier Rationale and Gates

- **Tier evidence**: master-plan Approval Tiers — "anything that changes what
  the database looks like after a user action". The user action is installing
  the app; the state change is twofold: install no longer writes membership
  rows inline, and a failed dispatch now writes a `failed`
  `org_member_snapshot_state` row that previously did not exist.
- **Gate impact**: seam-plan-reviewer approval plus a `/discuss` human plan
  approval before implementation; report-reviewer approval plus a `/discuss`
  human approval before the final commit and any publication.
- **Risk alignment**: every row in the risk matrix concerns the one behavior
  swap — dispatch policy, dispatch-failure durability, and downstream e2e
  timing. Nothing is bundled; the tier reflects a single Tier 3 concern.

## Design Decisions

### 1. Install-time workflow id: `org_member_sync_{org_id}_install_{installation_id}`

- **Options considered**: (a) `org_member_sync_{org_id}_install_{installation_id}`;
  (b) `org_maintenance_workflow_{org_id}_install_{installation_id}` per the
  letter of `docs/dev/temporal.md:164-167`; (c) include the delivery id,
  e.g. `..._install_{delivery_id}`; (d) org-only, `org_member_sync_{org_id}_install`.
- **Approach chosen**: (a).
- **Rationale**: the idempotency boundary is one installation. GitHub
  redeliveries carry a new `X-GitHub-Delivery` id for the same event, so
  option (c) would give every redelivery a fresh workflow id and reproduce
  the #341 concurrent double-run. A reinstall assigns a fresh installation id,
  so option (a) never lets `RejectDuplicate`'s closed-run rejection block a
  legitimate new install; option (d) would block every reinstall forever and
  loses. Option (b) is the only pack-compliant reading of the doc rule, but
  the shipped scheduled id at scheduler.rs:626-637 already uses the
  `org_member_sync_` family, and keeping install and scheduled runs of the
  same subsystem greppable under one prefix outweighs a naming rule the
  sibling id already breaks; renaming the scheduled id is out of scope
  because no worker files may be touched. The locked CH-005 decision requires
  only distinctness from `org_member_sync_{org}_scheduled`, which the
  `_install_{installation_id}` suffix guarantees structurally, and a unit
  test asserts it.

### 2. Reuse policy: keep `RejectDuplicate` by reusing `execute_org_maintenance_workflow` unchanged

- **Options considered**: (a) call the existing
  `execute_org_maintenance_workflow` and keep its `RejectDuplicate`;
  (b) add a parallel start helper using `AllowDuplicate` so a redelivery can
  retry after a closed failed run.
- **Approach chosen**: (a), with the hardcoded policy at temporal.rs:412
  extracted into a pure fn so it is assertable.
- **Rationale**: `RejectDuplicate` is exactly the redelivery-dedupe semantics
  #341 needs — any prior run for this installation, open or closed, rejects a
  new start, and `execute_workflow` maps that rejection to
  `Ok(WorkflowStart { started: false })`, so dedupe is a success path. The
  cost of (a) is that a redelivery cannot re-run member sync after a closed
  failed install-time run; the Membership-lane schedule covers that org
  within 24 hours, so (b) buys a faster manual retry at the price of a second
  start helper and a policy divergence between two callers of the same
  workflow. That trade loses. Extraction follows the
  `summarize_session_workflow_id_reuse_policy()` precedent in the same file
  and is behavior-preserving: the fn returns the identical enum value the
  inline literal supplied.

### 3. Dispatch-outcome handling is a separate fn taking `Result<WorkflowStart, String>`

- **Options considered**: (a) handle the dispatch result inline inside the
  enqueue fn; (b) split outcome handling into
  `record_install_member_sync_dispatch_outcome` taking the dispatch result as
  a parameter, with `TemporalError` stringified at the call site.
- **Approach chosen**: (b).
- **Rationale**: the acceptance criterion demands tests of the
  reuse/duplicate-start policy and the durable failure record, "not merely
  that a stubbed call happened". Under the `integration` feature
  `execute_workflow` cannot fail, so option (a) leaves the
  `record_dispatch_failed` wiring untestable against a real database.
  Option (b) lets an integration test construct `Err("...".into())` and
  `Ok(WorkflowStart { started: false })` directly and assert real
  `org_member_snapshot_state` rows via `get_latest`. `String` rather than
  `TemporalError` in the parameter because the pack does not establish that
  `TemporalError` is constructible in test code, and the enqueue fn's
  existing error currency is already `String`.

### 4. Durable record and error flow live inside the enqueue path; `finish_installation_created_import` keeps its shape

- **Options considered**: (a) record the dispatch failure inside the enqueue
  path and propagate `Err` upward; (b) move failure handling into
  `finish_installation_created_import`.
- **Approach chosen**: (a).
- **Rationale**: `finish_installation_created_import` already implements FR-4
  correctly — a member-sync `Err` triggers
  `record_installation_member_sync_failure` and does not stop team import.
  Keeping the durable write inside the enqueue path means the only change in
  `finish_installation_created_import` is the callee's name, the existing
  non-blocking warn/Sentry path and its unit-tested guard
  `non_blocking_install_member_sync_failure` keep firing unchanged, and the
  FR-4 review surface stays a zero-logic diff. Option (b) rewrites a correct
  function for no benefit.

### 5. `record_dispatch_failed` write failure is captured at error level

- **Options considered**: (a) `relay_errors::capture_message` at default
  warning level; (b) error level.
- **Approach chosen**: (b).
- **Rationale**: `docs/dev/errors.md` reserves error level for data-loss
  paths. A failed `record_dispatch_failed` write loses the only durable trace
  of the member-sync failure, which is precisely the FR-6 guarantee this seam
  exists to close; that is a data-loss path by the doc's own definition. The
  fn still returns `Err` so the warn-path in
  `finish_installation_created_import` also fires.

### 6. Rename `sync_installation_created_members` to `enqueue_installation_member_sync`

Only reasonable approach: `docs/dev/documentation.md` requires doc comments on
touched functions to be accurate, and a fn named "sync" whose body enqueues
would be inaccurate at the identifier level as well. The signature is
unchanged, so the rename is a mechanical call-site update inside one file.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

- New pure fn, exported for use by webhooks.rs and its tests:

  ```rust
  pub fn install_member_sync_workflow_id(org_id: &str, installation_id: i64) -> String
  // returns format!("org_member_sync_{org_id}_install_{installation_id}")
  ```

- New pure fn `pub fn org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy`
  returning `WorkflowIdReusePolicy::RejectDuplicate`. The inline literal at
  :412 in `execute_org_maintenance_workflow` is replaced by a call to it.
  Behavior-preserving; precedent `summarize_session_workflow_id_reuse_policy()`.
- `execute_org_maintenance_workflow`'s signature and queue
  (`TEMPORAL_TASK_QUEUE_ADMIN`) are unchanged.
- Unit tests in the file's existing `mod tests` — see Test Plan.
- Advances CH-005.

### `crates/relay-api/src/routes/webhooks.rs`

- `sync_installation_created_members` (:2655-2701) is renamed to
  `enqueue_installation_member_sync`, signature unchanged:

  ```rust
  async fn enqueue_installation_member_sync(
      state: &AppState,
      ctx: &InstallationCreatedImportContext<'_>,
      sync_steps: &[InstallationCreatedSyncStep],
  ) -> Result<(), String>
  ```

  Pinned body contract: keep the existing early `Ok(())` with the
  personal-account skip log when `sync_steps` lacks
  `InstallationCreatedSyncStep::SyncOrgMembers`. Then build the workflow id
  via `install_member_sync_workflow_id` and the input

  ```rust
  OrgMaintenanceWorkflowInput {
      org_id: ctx.org_id.to_string(),
      triggered_by: Some("installation_created".to_string()),
      lanes: vec![OrgMaintenanceLane::Membership],
  }
  ```

  then call `execute_org_maintenance_workflow`, stringify a `TemporalError`,
  and delegate to `record_install_member_sync_dispatch_outcome`. The
  `triggered_by` value matches the team-import precedent
  `build_import_org_teams_request(.., Some("installation_created"))`. All
  inline sync work is deleted: no `require_app_auth`, no
  `get_installation_token`, no `OrgApiClient`, no
  `sync_membership_snapshot`. The `AppConfig` argument is obtained from
  `state` the same way the team-import start path obtains it for
  `execute_import_org_teams_workflow`.
- New fn:

  ```rust
  async fn record_install_member_sync_dispatch_outcome(
      pool: &PgPool,
      ctx: &InstallationCreatedImportContext<'_>,
      dispatch: Result<WorkflowStart, String>,
  ) -> Result<(), String>
  ```

  Pinned behavior table:
  - `Ok(WorkflowStart { started: true })` → info log with workflow id, org,
    installation, and delivery fields; return `Ok(())`.
  - `Ok(WorkflowStart { started: false })` → info log stating the duplicate
    start was deduped; **no DB write**; return `Ok(())`. A deduped redelivery
    is a success, per Design Decision 2.
  - `Err(reason)` → `record_dispatch_failed(ctx.scope, pool, &reason)`; on
    its `Err`, `relay_errors::capture_message` at error level per Design
    Decision 5; in both sub-cases return `Err(reason)` so the existing
    failure path in `finish_installation_created_import` fires.

  The `PgPool` is obtained from `state` the same way sibling handlers in this
  file obtain it for `OrgRepo` calls.
- `finish_installation_created_import` (:2601-2652): the only change is the
  callee rename. The empty-`sync_steps` early return, the
  `record_installation_member_sync_failure` call on `Err`, the
  `StartTeamWorkflow` gating, and
  `start_and_log_installation_team_workflow` are all byte-identical, which
  preserves FR-4.
- Remove the now-dead imports `use relay_github::org_api::OrgApiClient;`
  (:59) and `use crate::routes::onboarding::sync_membership_snapshot;` (:71).
- `record_installation_member_sync_failure` (:2704-2718) is untouched.
- Advances CH-005.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

- Doc-comment-only change on `record_dispatch_failed`: replace *"Caller: the
  installation.created enqueue path (wired by the next CH-005 seam)."* with a
  sentence naming `record_install_member_sync_dispatch_outcome` in
  `relay-api`'s `installation.created` path as the caller. Required by
  `docs/dev/documentation.md` accuracy. No SQL or code change.

### `docs/temporal-workflow-catalog.md`

- Extend the `OrgMaintenanceWorkflow` entry, which today describes only the
  scheduled trigger, with the install-time trigger: source
  `installation.created` webhook, workflow id
  `org_member_sync_{org_id}_install_{installation_id}`, queue
  `TEMPORAL_TASK_QUEUE_ADMIN`, reuse policy `RejectDuplicate`,
  `triggered_by: "installation_created"`, lanes `[Membership]`, and the
  dispatch-failure durable record via `record_dispatch_failed`.

## Production Deploy Safety

Stacked on PR #402: branch from `feat/rl301-ch-005-dispatch-failure-reset`
@ `b3f81d42e`, PR targets that branch, merge only after #402. No migration;
the seam-0004 base already shipped `record_dispatch_failed`. The behavior swap
is atomic within one binary — the same deploy that stops inline sync starts
enqueuing, so no window exists where installs get neither. The worker side
needs no deploy: `OrgMaintenanceWorkflow` registration on
`TEMPORAL_TASK_QUEUE_ADMIN` has been live since release 2026.05. Rollback is a
revert of this PR; the scheduled sync is unaffected in both directions.

## Test Plan

### Unit — `crates/relay-api/src/temporal.rs` `mod tests`

- `org_maintenance_workflow_rejects_duplicates_including_closed_runs` —
  `org_maintenance_workflow_id_reuse_policy()` returns
  `WorkflowIdReusePolicy::RejectDuplicate`. This is the reuse-policy
  assertion the acceptance criterion demands, on the real fn the start helper
  calls, not a stub.
- `install_member_sync_workflow_id_never_collides_with_scheduled_id` — for
  one org, `install_member_sync_workflow_id` differs from the literal
  `org_member_sync_{org}_scheduled`, with a comment citing
  `crates/relay-worker/src/scheduler.rs:626-637` as the literal's source.
  Enforces the locked CH-005 decision.
- `install_member_sync_workflow_id_is_stable_per_installation` — same org and
  installation id yield the same id; a different installation id yields a
  different id. Encodes the redelivery-dedupe and reinstall boundaries from
  Design Decision 1.

### Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs` (`--features integration`)

- Update `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  → rename to
  `installation_created_enqueues_member_sync_without_github_calls_and_starts_team_import`.
  Keep `test_state_unreachable_app_auth`; call the full
  `finish_installation_created_import(state, ctx, false)`; expected outcome
  flips: the result is now `Ok` and contains "team import workflow started".
  Success with an unreachable GitHub base URL is the proof that no inline
  installation-token fetch or member-list/member-tx work remains.
- New `install_member_sync_dispatch_failure_writes_durable_failed_row` — real
  DB per the `self_onboarding_integration_tests.rs` pattern: `TestDb::new()`,
  `test_state(pool)`, org seeded via
  `OrgRepo::upsert_installation_from_webhook`. Call
  `record_install_member_sync_dispatch_outcome` with `Err`; expect an `Err`
  return, and `get_latest` yielding a row with `status = failed`,
  `failure_reason` containing the reason, `members_synced = 0`,
  `members_removed = 0`. This asserts the durable FR-6 record against real
  rows, not a stubbed call.
- New `install_member_sync_duplicate_start_writes_nothing` — call with
  `Ok(WorkflowStart { started: false })`; expect `Ok` and `get_latest`
  returning `None`. Pins that dedupe is a success and never fakes a failure
  row.

### Verification commands

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — the root
  `AGENTS.md` acceptance gate.
- `cargo doc --no-deps --workspace` — doc-accuracy gate for the renamed fn
  and the updated `record_dispatch_failed` comment.
- `cargo sqlx prepare --workspace -- --tests --features integration` — expect
  a zero `.sqlx` diff; this seam adds no SQL strings, and the run proves it.

### Slow-path verification — recommended

Run paddock `agent-tests/selected-member-invite-lifecycle.test.toml` against
real Temporal + worker. Install-time member sync becomes asynchronous with
this seam, and that suite is the only one polling
`org_member_snapshot_state.status = completed`; its 10×5s budget must absorb
workflow dispatch latency. `agent-tests/ftue.test.toml` needs no run: it
asserts only `auto_join_installation_sender` memberships, which this seam
does not touch.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Scheduled-id literal in the collision unit test drifts from scheduler.rs, which no worker-file rule forbids referencing as code | Test passes against a stale id and the locked distinctness decision is unguarded | Agent may decide | Addressed — test comment cites scheduler.rs:626-637; sharing the format via relay-jobs is deliberately out of scope with worker files frozen |
| `RejectDuplicate` blocks a redelivery from re-running after a closed failed install-time run | Manual redelivery cannot force a member re-sync for that installation | Agent may decide | Addressed — accepted in Design Decision 2; the 24h Membership-lane schedule re-syncs the org, and the Tier 3 human gate reviews the trade |
| paddock member-invite suite flakes because completion is now asynchronous | e2e red on a correct change | Agent may decide | Addressed — slow-path run recommended before merge; 50s poll budget vs. dispatch latency is the specific thing to observe |
| `record_dispatch_failed` write itself fails during a dispatch failure | Enqueue-window failure leaves no durable state, violating FR-6 for that delivery | Agent must confirm with user | Addressed — error-level Sentry capture per Design Decision 5 plus the existing warn path; residual gap is accepted and surfaced at the Tier 3 gate |
| Extracting the reuse-policy fn changes behavior for another caller of `execute_org_maintenance_workflow` | Unknown caller's duplicate-start semantics shift | Agent may decide | Addressed — the fn returns the identical enum value the inline literal at :412 supplied; the refactor is behavior-preserving by construction |
| `AppState` pool/config accessor names are not in the pack | Implementer picks a wrong accessor | Agent may decide | Addressed — decision rule pinned: use the accessors the sibling `OrgRepo` handlers and the team-import start path in webhooks.rs already use |

## Dependencies

- Seam 0004 committed: `record_dispatch_failed` at commit `d84f2c1b7`, present
  on the base branch `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`.
- PR #402 open; this PR stacks on and merges after it.
- External condition, already true in production: the worker registers
  `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` since release
  2026.05.
