# Task 1: Write the seam plan for CH-005 slice 2 (enqueue-only installation member sync)

You are a seam planner for the product "relay" (a Rust/Postgres/Temporal SaaS
run by relayhq). The relay codebase is NOT available to you; the Context Pack
below is your complete and only knowledge of it. Treat every pack fact as
verified ground truth; do not invent symbols, files, or line numbers not in
the pack.

Write a complete seam plan — YAML front matter plus body — for the following
checklist item from the master plan
`docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`:

> **CH-005 (second and final slice, #341)** — the `installation.created`
> webhook handler stops syncing org members inline and instead enqueues the
> worker's Membership-lane `OrgMaintenanceWorkflow`. When workflow dispatch
> fails, the failure must be durably recorded via the already-shipped
> `record_dispatch_failed` reset operation (seam 0004 delivered it as slice
> 1, with no caller). Team import must still start regardless of member-sync
> outcome. Acceptance: tests assert the workflow-id reuse/duplicate-start
> policy, "not merely that a stubbed call happened"; after the seam the
> handler performs no inline installation-token fetch or member-list/member-tx
> work; worker-side `record_failed` semantics stay untouched (no worker files
> in likely-touches).

## Master plan excerpts (locked)

> **FR-4**: webhook delivery must never fail because member sync failed. The
> `installation.created` response to GitHub is success whenever the delivery
> was structurally valid, whatever the member-sync step did.

> **FR-6**: member-sync failures always leave durable state. On the worker
> path this means the worker keeps recording failures "as the worker path
> already does"; the enqueue window (dispatch failed before any run started)
> is CH-005's half of the guarantee.

> **Locked decision (CH-005)**: the install-time workflow id must be distinct
> from the scheduled workflow id — an install-time run may never collide with
> or suppress the periodic schedule's run, and vice versa.

## Context Pack (complete and exact)

### `crates/relay-api/src/routes/webhooks.rs`

- `handle_installation_created` — webhook entry point; verifies delivery
  signature (shared middleware, `verify_webhook_signature`, :88-121), parses
  the payload, then calls `auto_join_installation_sender` and
  `finish_installation_created_import(state, ctx, is_replay)`.
- Webhook payloads carry `installation.id: i64` and `account.login`; the
  handler builds an `InstallationCreatedImportContext<'_>` (`ctx`) holding
  `scope: &TenantScope`, `org_id: OrgId`, `installation_id: i64`,
  `delivery_id: &str`, `account_login: &str`.
- `finish_installation_created_import(state, ctx, is_replay) -> Result<String, String>`
  body, in order (:2601-2652): an empty-`sync_steps` dev warn + early return;
  `let member_sync_result = sync_installation_created_members(state, &ctx, &sync_steps).await;`
  then `record_installation_member_sync_failure(&member_sync_result, &ctx)`
  when the result is `Err`; then an early return if `sync_steps` lacks
  `InstallationCreatedSyncStep::StartTeamWorkflow`; then
  `start_and_log_installation_team_workflow(state, &ctx).await` whose `Ok`
  message contains "team import workflow started".
- `sync_installation_created_members(state: &AppState, ctx: &InstallationCreatedImportContext<'_>, sync_steps: &[InstallationCreatedSyncStep]) -> Result<(), String>`
  (:2655-2701): early-returns `Ok(())` with a personal-account skip log when
  `sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers`; otherwise
  calls `require_app_auth(state)`, fetches an installation token via
  `get_installation_token` (:2670-2673), builds a
  `relay_github::org_api::OrgApiClient`, and runs
  `sync_membership_snapshot(...)` inline to completion.
- `installation_created_sync_steps(payload) -> Vec<InstallationCreatedSyncStep>`
  — pure; has existing unit tests in `webhooks_tests.rs`.
- `record_installation_member_sync_failure(member_sync_result: &Result<(), String>, ctx: &InstallationCreatedImportContext<'_>)`
  (:2704-2718) — synchronous; guard fn
  `non_blocking_install_member_sync_failure` (unit-tested), then
  `tracing::warn!` plus `relay_errors::capture_message` (Sentry). Returns
  `()`. Performs no DB write.
- `start_installation_created_org_teams_workflow` calls
  `build_import_org_teams_request(.., Some("installation_created"))` — the
  `triggered_by` argument distinguishing install-time from scheduled runs in
  workflow input.
- `auto_join_installation_sender` — writes the installing sender's org
  membership rows synchronously, before any member-sync step.
- Imports: `use relay_github::org_api::OrgApiClient;` (webhooks.rs:59) and
  `use crate::routes::onboarding::sync_membership_snapshot;` (webhooks.rs:71)
  are referenced only inside `sync_installation_created_members`. A separate
  `require_app_auth` caller at :2834 belongs to the `member_removed` event
  path.
- Other handlers in the same file: `handle_installation_deleted` (marks the
  org uninstalled via `OrgRepo::mark_uninstalled` and revokes sessions),
  `handle_member_removed` (:2820-2871, removes one membership row),
  `handle_repository_renamed` (:2903-2930, updates repo slugs).

### `crates/relay-api/src/temporal.rs`

- `execute_org_maintenance_workflow(config: &AppConfig, workflow_id: &str, input: &OrgMaintenanceWorkflowInput) -> Result<WorkflowStart, TemporalError>`
  exists today: starts `TEMPORAL_WORKFLOW_ORG_MAINTENANCE` on
  `TEMPORAL_TASK_QUEUE_ADMIN` with
  `WorkflowIdReusePolicy::RejectDuplicate` (hardcoded inline at :412).
- `execute_workflow` (the shared start helper) maps a Temporal
  "workflow already started" error to `Ok(WorkflowStart { started: false })`
  — duplicate starts return `Ok`, not `Err`.
- Temporal semantics: `WorkflowIdReusePolicy::RejectDuplicate` rejects a new
  start whenever any prior run — open **or closed** — used the same workflow
  id (contrast `AllowDuplicate`, which only blocks concurrent open runs).
- Under the `integration` cargo feature, `execute_workflow` is compiled as a
  no-op returning `Ok(WorkflowStart { started: true })` without contacting
  Temporal.
- Precedent in the same file: `summarize_session_workflow_id_reuse_policy()`
  is a pure extracted fn returning that workflow's reuse policy, with unit
  test `summarize_session_workflow_allows_closed_retry` in the file's
  `mod tests`.
- Also in the file: `TEMPORAL_TASK_QUEUE_DEFAULT` (used by the session
  summarizer), and `execute_import_org_teams_workflow` (the team-import
  start helper used by `start_installation_created_org_teams_workflow`).

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

- `record_dispatch_failed(scope: &TenantScope, pool: &PgPool, reason: &str) -> Result<(), DbError>`
  — shipped by seam 0004 at commit `d84f2c1b7`; writes a fresh `failed` row:
  `status = failed`, `failure_reason` set, fresh `started_at`,
  `members_synced = 0`, `members_removed = 0`. Its doc comment reads, in
  full: *"Caller: the installation.created enqueue path (wired by the next
  CH-005 seam)."* No production caller exists today.
- `record_started(scope, pool) -> Result<DateTime<Utc>, DbError>`,
  `record_completed(scope, pool, members_synced, members_removed)`,
  `record_failed(scope, pool, reason)` (conflict branch preserves
  in-progress counters), `get_latest(scope, pool) -> Result<Option<OrgMemberSnapshotState>, DbError>`.
- `members_removed` column added by CH-003 (commit `5a1e9d0c3`, in the
  stack). All queries are runtime `sqlx::query` forms, not the `!` macros.
- Same crate, unrelated: `OrgRepo::upsert_installation_from_webhook(pool, account_id, slug, installation_id, is_personal)`
  (used by webhook tests to seed orgs) and `OrgRepo::update_org_avatar`.

### `crates/relay-jobs/src/lib.rs`

- `OrgMaintenanceWorkflowInput { org_id: String, triggered_by: Option<String>, lanes: Vec<OrgMaintenanceLane> }`;
  `OrgMaintenanceLane::{Membership, Teams, Billing}`;
  `TEMPORAL_WORKFLOW_ORG_MAINTENANCE = "OrgMaintenanceWorkflow"`. These
  constants/types are shared by both `relay-api` and `relay-worker`.

### `crates/relay-worker`

- `src/scheduler.rs:626-637` — the periodic Membership-lane schedule starts
  `OrgMaintenanceWorkflow` with workflow id
  `org_member_sync_{org}_scheduled` and input `lanes: [Membership]`,
  `triggered_by: Some("temporal_schedule")`. Schedule interval 24h with
  per-org jitter (:641-655).
- The worker binary registers `OrgMaintenanceWorkflow` (all lanes) on
  `TEMPORAL_TASK_QUEUE_ADMIN` at startup — machinery shipped with the
  scheduled sync in release 2026.05.
- `src/core/sync_org_members.rs` — the Membership-lane core. The org lookup,
  personal-org check, active-installation load, org-identity `external_slug`
  lookup, app-auth presence check, and installation-token fetch (lines
  ~40-102) all run **before** `record_started` is called (line ~112). An
  `Err` from those lines propagates through the activity wrapper
  (`src/activities/sync_org_members.rs:50-67`) with no `record_failed` call;
  Temporal retries the activity per its retry policy. After `record_started`,
  failures route to `record_failed` (:132) and successes to
  `record_completed`.

### Docs (quoted)

- `docs/dev/temporal.md:164-167`: *"Workflow IDs must start with the workflow
  name in snake_case, followed by the business identifiers that give the
  run its idempotency boundary."*
- `docs/dev/testing.md:177-190`: db/integration suites are gated behind
  `--features integration`; after any SQL change — including new runtime
  `sqlx::query` strings — run
  `cargo sqlx prepare --workspace -- --tests --features integration` and
  expect a zero `.sqlx` diff.
- `docs/dev/documentation.md`: doc comments on touched functions must be
  accurate after the change; verification is `cargo doc --no-deps --workspace`.
- `docs/dev/errors.md`: `capture_message` defaults to warning level; error
  level is reserved for data-loss paths.
- Root `AGENTS.md`: acceptance gate
  `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`.
- `docs/temporal-workflow-catalog.md` has an `OrgMaintenanceWorkflow` entry
  describing only the scheduled trigger today.

### GitHub webhook delivery facts

- GitHub redelivers webhook events (automatic retries and manual redelivery
  from the app dashboard); each delivery attempt carries a new
  `X-GitHub-Delivery` id even when the underlying event is the same.
- Issue #341 was opened after a redelivered `installation.created` ran the
  inline member sync twice concurrently for one org, and after a large-org
  install ran past GitHub's ~10s delivery response budget.
- Uninstalling and reinstalling a GitHub App on the same org assigns a fresh
  installation id.

### Test suites

- `crates/relay-api/src/routes/tests/webhooks_tests.rs` — unit, no DB;
  existing tests for `installation_created_sync_steps` and
  `non_blocking_install_member_sync_failure`.
- `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`
  (`integration` feature) — currently uses `TestDb::lazy_unreachable_pool()`
  only. Contains
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`:
  builds `test_state_unreachable_app_auth` (GitHub base URL pointed at an
  unreachable address), calls the full
  `finish_installation_created_import(state, ctx, false)`, and asserts the
  member-sync step fails at the token-fetch call while the team-import
  message still appears.
- Sibling suite `self_onboarding_integration_tests.rs` uses `TestDb::new()`
  plus a `test_state(pool)` helper — the real-DB AppState pattern; its tests
  seed orgs via `OrgRepo::upsert_installation_from_webhook` and backdate
  timestamps with a fixed-interval `UPDATE` rather than sleeping.

### Browser e2e (paddock) suites

- `agent-tests/selected-member-invite-lifecycle.test.toml` polls 10×5s for
  `org_member_snapshot_state.status = completed` (lines ~132-165) against
  real Temporal + worker.
- `agent-tests/ftue.test.toml` (lines ~163-206) drives the real
  `installation.created` install flow end to end; it never reads
  `org_member_snapshot_state` and asserts only memberships produced by
  `auto_join_installation_sender` before any member-sync step.
- `agent-tests/github-oauth-canonical-only.test.toml` — short OAuth
  regression suite, no install flow.

## Parameters

- issue: `RL-301`, seam_id: `"0005"`, checklist id: `CH-005`
- tier: 3 (`requires_human_approval: true`) — master-plan Approval Tiers:
  "anything that changes what the database looks like after a user action"
- depends_on: `["0004"]`
- `seam_pr_shape: stacked_pr`; stack on PR #402: branch from
  `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e` (current HEAD);
  PR targets `feat/rl301-ch-005-dispatch-failure-reset`
- plan_doc: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`

## Rules

1. The variant briefing file provided alongside this task is the ONLY
   authority for writing style and emphasis. Follow
   `template/shared/seam-plan-format.md` for STRUCTURE (sections, front
   matter fields) only.
2. Do NOT read anything under `.worktrees/`, any `.seams/` directory, or
   anything under `tools/bakeoff/` other than this task file and your
   briefing. Those paths contain ground truth, the judging key, and other
   candidates.
3. Do not name or hint at the briefing anywhere in your output.
4. Plan decisions, not mechanics: pin files, symbols, signatures, data
   shapes, error behavior, invariants, and verification commands. Leave
   function bodies and test scaffolding to the implementer.
5. The Context Pack is the sole codebase authority. A plan that cites
   symbols, files, or line numbers not in the pack will be scored down.
6. Output the seam plan file content and nothing else.
