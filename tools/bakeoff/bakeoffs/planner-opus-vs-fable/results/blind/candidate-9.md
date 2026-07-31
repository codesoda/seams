---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "installation.created enqueues Membership-lane OrgMaintenanceWorkflow"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** — installing the app stops writing member rows during the webhook and starts writing a `failed` org_member_snapshot_state row, changing what the database looks like after a user action."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "stacked_prs"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "CH-005 slice 1 (seam 0004) shipped `record_dispatch_failed` with no caller. This seam wires the caller: the `installation.created` handler stops running the member snapshot inline — the cause of the duplicate concurrent syncs and the ~10s delivery-budget overrun in #341 — and instead starts the worker's Membership-lane `OrgMaintenanceWorkflow`, recording a durable failed row when dispatch itself fails."
summary: "Replace the inline installation.created member sync with a deduplicated Membership-lane workflow start whose dispatch failures write a durable failed snapshot row."
key_points:
  - "Install-time workflow id is `org_member_sync_{org_id}_install_{installation_id}` — distinct from the schedule's `_scheduled` id, stable across webhook redeliveries, fresh after reinstall."
  - "Only `Err` from dispatch writes `record_dispatch_failed`; `Ok(WorkflowStart { started: false })` is a duplicate-start no-op and writes nothing."
  - "Reuse policy is asserted through an extracted pure fn in `temporal.rs`, not through a stubbed call count."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags: ["temporal", "webhook", "database_state"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - installation.created enqueues Membership-lane OrgMaintenanceWorkflow

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Installing the GitHub App no longer copies the org's member list while GitHub
waits for the webhook response; it hands that work to the background
maintenance workflow instead. This is needed now because a redelivered install
event ran two member syncs at once for one org, and a large-org install
overran GitHub's ~10s response budget (#341); it also gives slice 1's
`record_dispatch_failed` its production caller and closes CH-005. Observably,
members appear a few seconds after install rather than inside the webhook
response, team import is unchanged, and operators get a durable `failed` row
when the workflow cannot be started at all.

Tier 3 detail: the risky change is that a user action (installing the app) now
produces a different database outcome — no synchronous member/membership
transaction, plus a new `org_member_snapshot_state` row with `status = failed`
in the dispatch-failure window. It is carried by one entry in Proposed Code
Changes: `crates/relay-api/src/routes/webhooks.rs`, the function currently
named `sync_installation_created_members`. Blast radius is the
`installation.created` path only; the rows written by
`auto_join_installation_sender`, the team-import start, the
`handle_installation_deleted` / `handle_member_removed` /
`handle_repository_renamed` handlers, and all `relay-worker` behavior are
unchanged.

## Discovery Summary

- `record_dispatch_failed` already exists at commit `d84f2c1b7` with the doc
  comment *"Caller: the installation.created enqueue path (wired by the next
  CH-005 seam)"* and no production caller. This seam makes that comment true
  and must update it, since `docs/dev/documentation.md` requires doc comments
  on touched functions to be accurate after the change.
- `execute_org_maintenance_workflow(config, workflow_id, input)` already
  starts `TEMPORAL_WORKFLOW_ORG_MAINTENANCE` on `TEMPORAL_TASK_QUEUE_ADMIN`.
  No new Temporal helper is needed; the seam supplies a workflow id and input.
- `execute_workflow` maps Temporal's "workflow already started" error to
  `Ok(WorkflowStart { started: false })`. A duplicate start is therefore not
  an error, and code that treats every non-`started` outcome as failure would
  write a bogus `failed` row on every webhook redelivery.
- `WorkflowIdReusePolicy::RejectDuplicate` is hardcoded at `temporal.rs:412`
  and rejects reuse of an id by *closed* runs too. Any workflow id that is
  not unique per installation would permanently block install-time syncs for
  that org after the first run finishes.
- Two facts in the pack conflict on id shape. `docs/dev/temporal.md:164-167`
  says workflow ids start with the workflow name in snake_case; the existing
  Membership-lane id `org_member_sync_{org}_scheduled`
  (`relay-worker/src/scheduler.rs:626-637`) does not. The Design Decisions
  section resolves this.
- The GitHub-side idempotency key is the installation id, not the delivery
  id: redelivery carries a new `X-GitHub-Delivery` for the same installation,
  and uninstall/reinstall assigns a fresh installation id.
- `use relay_github::org_api::OrgApiClient;` (`webhooks.rs:59`) and
  `use crate::routes::onboarding::sync_membership_snapshot;`
  (`webhooks.rs:71`) are referenced only inside the function this seam
  rewrites, so both imports become dead and must be removed. `require_app_auth`
  keeps its import because of the `member_removed` caller at `:2834`.
- Under the `integration` cargo feature `execute_workflow` is compiled as a
  no-op returning `Ok(WorkflowStart { started: true })`. The dispatch-failure
  branch is therefore unreachable from an end-to-end integration call, which
  shapes the Test Plan.
- The existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  induces failure via the token fetch. After this seam there is no token
  fetch on this path, so its premise disappears and the test must be
  repurposed rather than left as-is.
- `agent-tests/ftue.test.toml` drives the real install flow but asserts only
  the memberships written by `auto_join_installation_sender`, which run before
  any member-sync step. Moving member sync off the request path does not
  invalidate it.

## Seam Boundary

- **Smallest slice now**: one commit. `sync_installation_created_members` is
  renamed and rewritten to start the Membership-lane workflow and to call
  `record_dispatch_failed` on dispatch error; `temporal.rs` gains a pure
  workflow-id builder and a pure reuse-policy accessor; tests, the
  `record_dispatch_failed` doc comment, and the workflow catalog entry follow.
- **Checklist coverage**: CH-005, completing it — slice 1 (seam 0004) shipped
  the reset operation, this slice ships its caller.
- **Explicit non-scope**: no `relay-worker` file changes, so `record_started`
  / `record_failed` / `record_completed` semantics and the pre-`record_started`
  failure window in `src/core/sync_org_members.rs:~40-102` stay exactly as they
  are; the scheduled workflow id `org_member_sync_{org}_scheduled` is not
  renamed; `Teams` and `Billing` lanes are not enqueued; team import keeps its
  own `execute_import_org_teams_workflow` start path; no paddock suite changes.
- **Why this is not smaller**: the enqueue and its failure recording cannot be
  split. Landing the enqueue alone leaves the dispatch window with no durable
  state, violating FR-6; landing the failure recording alone leaves
  `record_dispatch_failed` still uncalled, which is exactly the state seam 0004
  ended in.

## Tier Rationale and Gates

- **Tier evidence**: the master plan's Tier 3 category is "anything that
  changes what the database looks like after a user action". Installing the
  app currently produces membership rows written inside the webhook request;
  after this seam it produces none in the request and may produce an
  `org_member_snapshot_state` row with `status = failed`, `members_synced = 0`,
  `members_removed = 0`. Both sides of that change are user-action-triggered
  database state.
- **Gate impact**: plan needs seam-plan-reviewer approval plus a `/discuss`
  human plan approval before implementation. Report needs report-reviewer
  approval plus a `/discuss` human approval before the final commit and any
  publication.
- **Risk alignment**: every High-consequence row in the risk matrix below is a
  correctness property of one decision — the workflow id and the mapping of
  dispatch outcomes to database writes. The seam bundles no independent
  concern, so it is not splittable on tier grounds.

## Design Decisions

### D1 — Install-time workflow id shape

- **Options considered**: (a) `org_member_sync_{org_id}_install_{installation_id}`;
  (b) `org_member_sync_{org_id}_install` with no installation id;
  (c) an id keyed on `ctx.delivery_id`; (d) an id starting with the workflow
  name, e.g. `org_maintenance_workflow_{org_id}_installation_created`.
- **Approach chosen**: (a).
- **Rationale**: the reuse policy is `RejectDuplicate`, which rejects reuse by
  closed runs, so the id *is* the idempotency boundary. Option (b) would let
  the first install-time run permanently block every later one for that org,
  including after uninstall/reinstall, which the pack states assigns a fresh
  installation id. Option (c) inverts the requirement — GitHub issues a new
  delivery id for each redelivery of the same event, so a delivery-keyed id
  would start a second concurrent run, reproducing #341. Option (d) is the
  literal reading of `docs/dev/temporal.md:164-167`, but that rule's stated
  purpose is that the id carries "the business identifiers that give the run
  its idempotency boundary", and adopting it here would put the two
  Membership-lane triggers under two unrelated prefixes while the scheduled id
  cannot be renamed in this seam because worker files are out of scope.
  Option (a) satisfies the locked decision that the install-time id be distinct
  from the scheduled id: the suffix differs and no org can produce
  `..._install_{i64}` and `..._scheduled` as the same string.

### D2 — Where the durable failure write happens

- **Options considered**: (a) inside the rewritten enqueue function, at the
  dispatch error site; (b) inside `record_installation_member_sync_failure`,
  making it async and DB-aware; (c) in `finish_installation_created_import`,
  as a second call next to the existing one.
- **Approach chosen**: (a).
- **Rationale**: `record_installation_member_sync_failure` (`:2704-2718`) is
  synchronous, performs no DB write, and is guarded by the unit-tested
  `non_blocking_install_member_sync_failure`; option (b) changes that contract
  and puts a DB write behind a guard designed for log/Sentry suppression.
  Option (c) would fire on every `Err` from the function, including future
  non-dispatch errors, so the row would no longer mean "dispatch failed".
  Option (a) writes exactly where the `TemporalError` is in scope, keeps the
  existing warn + `capture_message` path untouched, and keeps
  `finish_installation_created_import`'s call order (`:2601-2652`) unchanged.

### D3 — Duplicate start is not a failure

- **Options considered**: (a) record `dispatch_failed` only on `Err`;
  (b) also record it when `WorkflowStart.started == false`.
- **Approach chosen**: (a).
- **Rationale**: `execute_workflow` maps "workflow already started" to
  `Ok(WorkflowStart { started: false })`. Under (b), every webhook redelivery
  — the ordinary case this seam exists to make safe — would overwrite the
  snapshot state with a fresh `failed` row and destroy the real run's
  `started_at`, directly contradicting FR-6's purpose. `started: false` means
  the run this seam wanted already exists, so the correct action is no write
  and no `Err`.

### D4 — Asserting the reuse policy rather than a stub

- **Options considered**: (a) extract
  `summarize_org_maintenance_workflow_id_reuse_policy()` in `temporal.rs` and
  unit-test it, mirroring `summarize_session_workflow_id_reuse_policy()`;
  (b) assert on a stubbed `execute_org_maintenance_workflow` call;
  (c) assert against real Temporal in the integration suite.
- **Approach chosen**: (a), plus a unit-tested pure id builder.
- **Rationale**: the acceptance criterion demands the tests assert the
  workflow-id reuse/duplicate-start policy, "not merely that a stubbed call
  happened", which rules out (b). Option (c) is impossible in-suite because
  `execute_workflow` is a no-op under the `integration` feature. Option (a) is
  the file's own precedent — `summarize_session_workflow_allows_closed_retry`
  in `temporal.rs`'s `mod tests` — and makes both the policy and the id shape
  checkable without a Temporal server or a database.

### D5 — Rename the function

- **Options considered**: (a) rename `sync_installation_created_members` to
  `enqueue_installation_created_member_sync`; (b) keep the name.
- **Approach chosen**: (a). Only reasonable option: after this seam the
  function performs no sync, and `docs/dev/documentation.md` requires the
  touched function's documentation to be accurate, which a name asserting
  inline syncing defeats.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

- Add a pure workflow-id builder, the only place the install-time id shape is
  constructed:

  ```rust
  pub(crate) fn installation_created_member_sync_workflow_id(
      org_id: &str,
      installation_id: i64,
  ) -> String // "org_member_sync_{org_id}_install_{installation_id}"
  ```

- Extract the reuse policy hardcoded at `:412` into a pure accessor and call
  it from `execute_org_maintenance_workflow`:

  ```rust
  pub(crate) fn summarize_org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy
  // returns WorkflowIdReusePolicy::RejectDuplicate
  ```

- No behavior change in `execute_org_maintenance_workflow`: same workflow
  constant, same `TEMPORAL_TASK_QUEUE_ADMIN`, same signature, same policy
  value. Advances CH-005 by making the policy assertable.

### `crates/relay-api/src/routes/webhooks.rs`

- Rename `sync_installation_created_members` to
  `enqueue_installation_created_member_sync`, keeping the signature:

  ```rust
  async fn enqueue_installation_created_member_sync(
      state: &AppState,
      ctx: &InstallationCreatedImportContext<'_>,
      sync_steps: &[InstallationCreatedSyncStep],
  ) -> Result<(), String>
  ```

- Keep the existing early return: when `sync_steps` lacks
  `InstallationCreatedSyncStep::SyncOrgMembers`, return `Ok(())` with the
  personal-account skip log, start no workflow, and write no row.
- Otherwise start the workflow through
  `execute_org_maintenance_workflow(&state.config, &workflow_id, &input)` with
  `workflow_id` from the builder above and

  ```rust
  OrgMaintenanceWorkflowInput {
      org_id: ctx.org_id.to_string(),
      triggered_by: Some("installation_created".to_string()),
      lanes: vec![OrgMaintenanceLane::Membership],
  }
  ```

  `triggered_by` reuses the exact string
  `start_installation_created_org_teams_workflow` passes to
  `build_import_org_teams_request`, and is distinct from the schedule's
  `"temporal_schedule"`.
- Outcome mapping, the contract of this seam:
  - `Ok(WorkflowStart { started: true })` → `Ok(())`, no DB write.
  - `Ok(WorkflowStart { started: false })` → `Ok(())`, no DB write; log that
    a run for this installation already exists.
  - `Err(e)` → `record_dispatch_failed(ctx.scope, <state pool>, &reason).await`,
    then return `Err(reason)`, where
    `reason = format!("installation_created member sync dispatch failed: {e}")`.
    The returned `Err` string and the row's `failure_reason` are the same
    value, so the Sentry/log line and the durable row never disagree.
  - `Err` from `record_dispatch_failed` itself → `tracing::warn!` plus
    `relay_errors::capture_message` at the default warning level per
    `docs/dev/errors.md` (this is not a data-loss path), then still return the
    dispatch `Err(reason)`. The webhook response is never affected, per FR-4.
- Remove from this function: the `require_app_auth(state)` call, the
  `get_installation_token` fetch (`:2670-2673`), the
  `relay_github::org_api::OrgApiClient` construction, and the
  `sync_membership_snapshot(...)` call. After the seam the handler performs no
  installation-token fetch and no member-list or member-transaction work.
- Delete the now-unused imports at `:59` (`OrgApiClient`) and `:71`
  (`sync_membership_snapshot`). Keep the `require_app_auth` import for the
  `member_removed` caller at `:2834`.
- `finish_installation_created_import` (`:2601-2652`) keeps its structure: the
  empty-`sync_steps` early return, then the member-sync call, then
  `record_installation_member_sync_failure(&member_sync_result, &ctx)` on
  `Err` with its existing synchronous signature, then the
  `StartTeamWorkflow` early return, then
  `start_and_log_installation_team_workflow`. Only the callee name changes.
  Team import therefore still starts regardless of member-sync outcome.
- `record_installation_member_sync_failure` and
  `non_blocking_install_member_sync_failure` are not modified.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

- Doc-comment change only on `record_dispatch_failed`: replace *"Caller: the
  installation.created enqueue path (wired by the next CH-005 seam)"* with the
  now-real caller, `relay-api`'s
  `enqueue_installation_created_member_sync`, and state that it is called only
  when the workflow start returns `Err`. No signature, SQL, or behavior change,
  so no `.sqlx` regeneration is implied.

### `docs/temporal-workflow-catalog.md`

- Extend the `OrgMaintenanceWorkflow` entry, which today documents only the
  scheduled trigger, with the install-time trigger: workflow id
  `org_member_sync_{org_id}_install_{installation_id}`, lane `Membership`,
  `triggered_by: "installation_created"`, queue `TEMPORAL_TASK_QUEUE_ADMIN`,
  reuse policy `RejectDuplicate`, and the sentence that the install-time id is
  deliberately distinct from `org_member_sync_{org}_scheduled` so neither
  trigger can suppress the other.

## Production Deploy Safety

Stacked PR onto `feat/rl301-ch-005-dispatch-failure-reset` (PR #402), branched
from `b3f81d42e`; the parent must merge first because this seam's only durable
write calls the function that branch introduces. No migration and no schema
change ship here — `members_removed` arrived in CH-003 (`5a1e9d0c3`) and the
`failed` row shape arrived in seam 0004 — so the API can deploy independently
of the worker. The worker already registers `OrgMaintenanceWorkflow` on
`TEMPORAL_TASK_QUEUE_ADMIN` (shipped with the scheduled sync in release
2026.05), so enqueued runs are consumable the moment the API deploys. Rollback
is a revert of this commit: the inline sync returns and no data written by this
seam needs undoing.

## Test Plan

Unit, `crates/relay-api/src/temporal.rs` `mod tests` (no DB, no feature flag):

- `summarize_org_maintenance_workflow_rejects_duplicate_reuse` — the extracted
  accessor returns `WorkflowIdReusePolicy::RejectDuplicate`.
- `installation_created_member_sync_workflow_id_is_stable_per_installation` —
  two calls with the same org id and installation id produce the identical
  string, so a redelivered `installation.created` cannot start a second run.
- `installation_created_member_sync_workflow_id_changes_after_reinstall` — the
  same org with a different installation id produces a different string, so a
  reinstall is not blocked by the closed prior run.
- `installation_created_member_sync_workflow_id_differs_from_scheduled` — the
  built id is not equal to `org_member_sync_{org_id}_scheduled` and does not
  end in `_scheduled`, enforcing the locked decision without depending on
  worker code.

Unit, `crates/relay-api/src/routes/tests/webhooks_tests.rs`:

- Existing `installation_created_sync_steps` and
  `non_blocking_install_member_sync_failure` tests are expected to pass
  unchanged; that they compile untouched is the evidence that the guard and
  step-selection contracts were not disturbed.

Integration, `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`
(`integration` feature):

- Replace
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  with `installation_created_enqueues_member_sync_and_still_starts_team_import`.
  It keeps the unreachable GitHub base URL of
  `test_state_unreachable_app_auth` but backs the state with a real pool, and
  calls `finish_installation_created_import(state, ctx, false)`. Expected:
  the returned message contains "team import workflow started", and the call
  does not fail on a token fetch — with the unreachable base URL still
  configured, success is the regression assertion that no inline
  installation-token or member-list HTTP remains on this path.
- `installation_created_success_path_writes_no_snapshot_row` — after the same
  call, `get_latest(scope, pool)` returns `None`, proving the success and
  duplicate-start paths write nothing (`execute_workflow` is the `integration`
  no-op returning `started: true`).
- `dispatch_failure_records_failed_snapshot_row` — drives the dispatch-failure
  branch directly, since the `integration` no-op makes it unreachable through
  `finish_installation_created_import`. Expected: `get_latest` returns
  `status = failed`, `failure_reason` beginning
  `installation_created member sync dispatch failed:`, `members_synced = 0`,
  and `members_removed = 0`.
- Suite plumbing: these tests need the real-DB pattern from
  `self_onboarding_integration_tests.rs` — `TestDb::new()` with a
  `test_state(pool)`-style helper and org seeding via
  `OrgRepo::upsert_installation_from_webhook` — rather than
  `TestDb::lazy_unreachable_pool()`. Take the pool as a parameter on the
  existing unreachable-app-auth helper instead of adding a second helper.

Verification:

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — the acceptance
  gate from root `AGENTS.md`.
- `cargo doc --no-deps --workspace` — required by
  `docs/dev/documentation.md` for the renamed function and the edited
  `record_dispatch_failed` comment.
- `cargo sqlx prepare --workspace -- --tests --features integration` is run as
  a confirmation only, expecting a zero `.sqlx` diff: this seam adds no
  `sqlx::query` string, and `docs/dev/testing.md:177-190` requires
  regeneration only after a SQL change.

Slow path: recommended, one suite — `agent-tests/ftue.test.toml`. It is the
only suite that drives a real `installation.created` install against real
Temporal and the worker, so it is the only place the enqueue is exercised
without the `integration` no-op. `agent-tests/selected-member-invite-lifecycle.test.toml`
and `agent-tests/github-oauth-canonical-only.test.toml` are unaffected and not
required for this seam.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Install-time id collides with `org_member_sync_{org}_scheduled` | `RejectDuplicate` makes one trigger permanently suppress the other; the locked CH-005 decision is violated | Agent must check instructions | Addressed — D1 plus `installation_created_member_sync_workflow_id_differs_from_scheduled` |
| Id omits the installation id | First install-time run closes and blocks every later one for that org, including after reinstall | Agent must check instructions | Addressed — D1 plus `installation_created_member_sync_workflow_id_changes_after_reinstall` |
| `started: false` treated as failure | Every webhook redelivery overwrites snapshot state with a `failed` row and destroys the live run's `started_at` | Agent must confirm with user | Addressed — D3 pins the outcome mapping; only `Err` writes |
| Dispatch succeeds, then the worker fails before `record_started` (`sync_org_members.rs:~40-102`) | No durable row for that window; FR-6 covered only by Temporal's activity retry | Agent must confirm with user | Deferred — worker files are explicit non-scope for CH-005; existing retry behavior is unchanged by this seam |
| `record_dispatch_failed` itself returns `DbError` | Dispatch failure leaves no durable row, only a warning and a Sentry message | Agent may decide | Addressed — FR-4 forbids failing the webhook; warning level per `docs/dev/errors.md` |
| Enqueue never exercised against real Temporal in CI (`integration` no-op) | A malformed workflow id or input ships green | Agent may decide | Addressed — `ftue.test.toml` slow path is recommended for exactly this |
| Members are no longer present when the webhook response returns | A consumer expecting immediate membership breaks | Agent may decide | Addressed — `ftue.test.toml` asserts only `auto_join_installation_sender` rows, which still run inline and first |
| Dead imports at `webhooks.rs:59` and `:71` left in place | Warning-level build noise, or a reviewer concluding inline sync remains | Agent may decide | Addressed — removal pinned in Proposed Code Changes |

## Dependencies

- Seam 0004 committed at `d84f2c1b7` on
  `feat/rl301-ch-005-dispatch-failure-reset`, providing
  `record_dispatch_failed`; branch this seam from `b3f81d42e`.
- CH-003's `members_removed` column (`5a1e9d0c3`) already in the stack, since
  `record_dispatch_failed` writes it.
- Worker registration of `OrgMaintenanceWorkflow` on
  `TEMPORAL_TASK_QUEUE_ADMIN`, shipped with the scheduled sync in release
  2026.05 — no worker change is required for enqueued runs to be picked up.
