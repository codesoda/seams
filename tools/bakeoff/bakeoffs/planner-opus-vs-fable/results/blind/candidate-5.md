---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "installation.created enqueues Membership-lane OrgMaintenanceWorkflow"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** — the seam changes what the database looks like after a user action: installing the app now writes org_member_snapshot_state rows via worker dispatch or record_dispatch_failed instead of inline sync."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "single_pr"
seam_pr_shape: stacked_pr
merge_strategy: "Stack on PR #402 — branch from feat/rl301-ch-005-dispatch-failure-reset @ b3f81d42e; PR targets feat/rl301-ch-005-dispatch-failure-reset"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Second and final CH-005 slice. Seam 0004 shipped record_dispatch_failed with no caller; this seam replaces the webhook handler's inline member sync with a Membership-lane workflow dispatch and wires that reset operation into the dispatch-failure branch, closing issue #341's double-run and timeout failure modes."
summary: "The installation.created handler stops syncing org members inline and instead enqueues OrgMaintenanceWorkflow under a redelivery-safe install-time workflow id, durably recording dispatch failures."
key_points:
  - "New install-time workflow id org_member_sync_{org}_install_{installation_id} with RejectDuplicate — distinct from the scheduled id, idempotent across GitHub redeliveries."
  - "Dispatch failure calls record_dispatch_failed (FR-6 enqueue window); team import still starts on any member-sync outcome (FR-4)."
  - "Verification centers on pure workflow-id/reuse-policy unit tests plus a real-DB integration test of the failure row, because the integration feature compiles Temporal dispatch to a no-op."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags: ["temporal-dispatch", "webhook-behavior", "db-state-after-user-action"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - installation.created enqueues Membership-lane OrgMaintenanceWorkflow

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

When a GitHub org installs the app, relay currently syncs the org's member list inside the webhook request itself; large orgs blow GitHub's ~10s delivery budget and redelivered webhooks run the sync twice at once (issue #341). This seam makes the webhook hand member sync to the background worker instead, using a workflow identity that makes redelivered webhooks harmless and never collides with the nightly scheduled sync. If handing off to the worker fails, the failure is written durably to the member-sync status table so operators can see it. Team import still starts no matter what member sync did, and the webhook still answers GitHub with success.

Tier 3 specifics: the risky change is that installing the app now mutates `org_member_snapshot_state` asynchronously via the worker, and on dispatch failure writes a `failed` row directly — a new database outcome for a user action. The carrying entry is `crates/relay-api/src/routes/webhooks.rs`, `enqueue_installation_member_sync`. Blast radius: install-time member-sync timing and `org_member_snapshot_state` contents; the scheduled sync, worker `record_failed` semantics, team import, and webhook response codes are untouched.

## Discovery Summary

- `record_dispatch_failed` shipped in seam 0004 (`d84f2c1b7`) with zero production callers; its doc comment names this seam as the intended wiring point, so this seam must also update that comment to name the real caller (`docs/dev/documentation.md` accuracy rule).
- `execute_org_maintenance_workflow` already exists in `crates/relay-api/src/temporal.rs` with `WorkflowIdReusePolicy::RejectDuplicate` hardcoded inline at :412, and `execute_workflow` already maps Temporal "workflow already started" to `Ok(WorkflowStart { started: false })` — the enqueue path needs no new Temporal plumbing.
- The worker already registers `OrgMaintenanceWorkflow` (all lanes) on `TEMPORAL_TASK_QUEUE_ADMIN` (release 2026.05), so no worker change is needed to consume the enqueue.
- Surprise: the shipped scheduled id `org_member_sync_{org}_scheduled` does not follow `docs/dev/temporal.md:164-167`'s workflow-name-prefix rule (`OrgMaintenanceWorkflow` → `org_maintenance_workflow`); the install-time id must pick a side (Design Decision 1).
- Surprise: under the `integration` cargo feature `execute_workflow` compiles to a no-op returning `Ok(WorkflowStart { started: true })`, so dispatch failure cannot be exercised through the full handler in the integration suite; this forces the test design in Design Decision 6.
- The existing integration test `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import` depends on the inline token fetch failing against an unreachable GitHub base URL; after this seam that failure mode no longer exists, so the test must be repurposed rather than kept.
- On the worker path, failures before `record_started` (org lookup through token fetch, `sync_org_members.rs` ~40-102) propagate with no `record_failed` and rely on Temporal activity retry — locked as-is by FR-6's "as the worker path already does"; explicitly non-scope here.

## Seam Boundary

- **Smallest slice now**: one commit that (a) replaces the inline member sync in `sync_installation_created_members` with a Membership-lane `OrgMaintenanceWorkflow` dispatch, (b) wires `record_dispatch_failed` into the dispatch-failure branch, (c) extracts pure workflow-id and reuse-policy functions with unit tests, and (d) updates the two doc surfaces made stale by (a) and (b).
- **Checklist coverage**: CH-005 — this is the second and final slice; together with seam 0004 it completes the item.
- **Explicit non-scope**: no files under `crates/relay-worker`; no change to `record_failed`, `record_started`, or `record_completed` semantics; no change to the scheduled workflow id, schedule interval, or jitter; no change to `auto_join_installation_sender`, team import, signature verification, or webhook response mapping; no paddock suite edits; the worker's pre-`record_started` durability gap stays as FR-6 locks it.
- **Why this is not smaller**: enqueueing without dispatch-failure recording would violate FR-6 for the enqueue window; recording without enqueueing was seam 0004 and is already shipped; splitting the pure-fn extraction from the dispatch call would leave the acceptance criterion's policy tests with nothing real to assert against.

## Tier Rationale and Gates

- **Tier evidence**: master-plan Approval Tiers category "anything that changes what the database looks like after a user action". Installing the app now produces `org_member_snapshot_state` rows on a different path and schedule than before, and dispatch failure writes a `failed` row that the current handler never writes (`record_installation_member_sync_failure` performs no DB write).
- **Gate impact**: seam-plan reviewer approval plus human `/discuss` plan approval before implementation; report-reviewer approval plus human `/discuss` approval before the final commit.
- **Risk alignment**: every row in the risk matrix stems from the single behavior change (inline → asynchronous member sync with durable dispatch-failure state); nothing is bundled, so the tier reflects one concern and the seam should not split further.

## Design Decisions

### 1. Install-time workflow id: `org_member_sync_{org}_install_{installation_id}`

- **Options considered**: (a) `org_member_sync_{org}_install_{installation_id}`; (b) `org_maintenance_workflow_{org}_install_{installation_id}` per the literal `docs/dev/temporal.md:164-167` prefix rule; (c) any id embedding `delivery_id`.
- **Approach chosen**: (a), built by a new pure fn in `temporal.rs`.
- **Rationale**: (c) loses outright — GitHub redeliveries carry a fresh `X-GitHub-Delivery` per attempt, so a delivery-scoped id would start one workflow per redelivery and reintroduce #341's concurrent double-sync. (b) follows the doc rule but splits the id family: the shipped scheduled id `org_member_sync_{org}_scheduled` already violates that rule, and the locked CH-005 decision is defined as distinctness *from that sibling*; sharing the `org_member_sync_` prefix keeps the pair auditable side by side and the `_install_{installation_id}` vs `_scheduled` suffixes guarantee the locked non-collision in both directions. `installation_id` is the correct idempotency boundary per the doc rule's intent: redelivery of the same install reuses the id (suppressed), while uninstall/reinstall assigns a fresh installation id and therefore a fresh id (a new install legitimately re-syncs).

### 2. Reuse policy: keep `RejectDuplicate`, extracted into a pure fn

- **Options considered**: (a) keep `RejectDuplicate`, extracting the inline value at `temporal.rs:412` into a pure fn; (b) switch the install path to `AllowDuplicate`; (c) parameterize `execute_org_maintenance_workflow` with a policy argument.
- **Approach chosen**: (a).
- **Rationale**: `RejectDuplicate` rejects a start when any prior run — open or closed — used the id, which is exactly the redelivery semantics wanted: a redelivered `installation.created` after the first run closed must not re-run the install sync, because the 24h scheduled Membership lane already owns steady-state convergence. (b) would allow a late manual redelivery to start a second install sync — harmless-looking but precisely the class of duplicate #341 was opened about. (c) adds an API surface with exactly one caller and one value; the acceptance criterion wants the policy *asserted*, and the file's own precedent (`summarize_session_workflow_id_reuse_policy` + its `summarize_session_workflow_allows_closed_retry` unit test) shows extraction-plus-unit-test as the established way to make a policy testable, with zero behavior change for existing callers.

### 3. Duplicate start (`started: false`) is success, not failure

- **Options considered**: treat `Ok(WorkflowStart { started: false })` as (a) success with an info log, or (b) a dispatch failure routed to `record_dispatch_failed`.
- **Approach chosen**: (a).
- **Rationale**: `execute_workflow` already maps "already started" to `Ok`, encoding suppression-as-success; (b) would write a fresh `failed` snapshot row on every GitHub redelivery of a healthy install, corrupting exactly the durable state FR-6 protects. Suppression means a run with this id already exists or existed — the sync is or was in hand.

### 4. Where dispatch failure is recorded

- **Options considered**: (a) a new async helper called from the enqueue fn's `Err` branch; (b) extend `record_installation_member_sync_failure` to also write the DB row; (c) inline the `record_dispatch_failed` call in `finish_installation_created_import` next to the existing failure handling.
- **Approach chosen**: (a) — `record_installation_member_sync_dispatch_failure`, called only from the dispatch `Err` branch inside the enqueue fn.
- **Rationale**: (b) changes a synchronous, unit-tested log/Sentry fn into an async DB writer and would also fire on non-dispatch failures if any are ever added, blurring the FR-6 boundary — `record_dispatch_failed` is specified for the enqueue window only. (c) makes `finish_installation_created_import` distinguish failure kinds its callee already knows, leaking the dispatch/no-dispatch distinction across a function boundary. (a) keeps `finish_installation_created_import`'s control flow byte-for-byte unchanged and gives the integration suite a directly callable seam for the DB assertion (Design Decision 6).

### 5. Rename `sync_installation_created_members` → `enqueue_installation_member_sync`

- **Options considered**: keep the name with a rewritten doc comment, or rename.
- **Approach chosen**: rename; single caller (`finish_installation_created_import`) updates in the same commit.
- **Rationale**: `docs/dev/documentation.md` requires accurate docs on touched functions, and a fn named `sync_..._members` that performs no sync is a standing trap for the next reader; the acceptance criterion "the handler performs no inline ... member-list/member-tx work" is easiest to review when no symbol claims otherwise. Signature and return type stay identical, so the non-blocking caller contract is visibly unchanged in the diff.

### 6. Test strategy: pure fns for policy, direct helper call for the DB row

- **Options considered**: (a) unit-test the extracted workflow-id and reuse-policy fns, integration-test the failure-recording helper directly against a real DB, and repurpose the existing unreachable-app-auth test to prove no inline fetch; (b) stub `execute_org_maintenance_workflow` and assert it was called.
- **Approach chosen**: (a).
- **Rationale**: the acceptance criterion explicitly rejects (b) ("not merely that a stubbed call happened"). (a) is also forced by the codebase: the `integration` feature no-ops `execute_workflow`, so no full-handler test can make dispatch fail; the real assertable surfaces are the pure id/policy contract (Temporal-free, per the `summarize_session_*` precedent) and the actual `failed` row `record_dispatch_failed` writes.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

Two new pure fns plus one call-site substitution; no behavior change for existing callers.

```rust
pub(crate) fn install_member_sync_workflow_id(org_id: &str, installation_id: i64) -> String
// returns format!("org_member_sync_{org_id}_install_{installation_id}")

pub(crate) fn org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy
// returns WorkflowIdReusePolicy::RejectDuplicate
```

- `install_member_sync_workflow_id` takes the same string form used to fill `OrgMaintenanceWorkflowInput.org_id`, so the workflow id and the input always agree on the org identifier; the pack does not pin `OrgId`'s string rendering, so the decision rule is: whatever rendering fills the input fills the id.
- `execute_org_maintenance_workflow` replaces the inline `WorkflowIdReusePolicy::RejectDuplicate` at :412 with a call to `org_maintenance_workflow_id_reuse_policy()`. Queue (`TEMPORAL_TASK_QUEUE_ADMIN`), workflow constant, and signature are unchanged.
- Unit tests land in the existing `mod tests` (Test Plan). Advances CH-005.

### `crates/relay-api/src/routes/webhooks.rs`

- `sync_installation_created_members` is renamed `enqueue_installation_member_sync`; signature unchanged:
  `(state: &AppState, ctx: &InstallationCreatedImportContext<'_>, sync_steps: &[InstallationCreatedSyncStep]) -> Result<(), String>`. New body contract, in order:
  1. The existing `SyncOrgMembers`-absent early return `Ok(())` with the personal-account skip log — unchanged.
  2. Build `OrgMaintenanceWorkflowInput { org_id: <string form of ctx.org_id>, triggered_by: Some("installation_created"), lanes: vec![OrgMaintenanceLane::Membership] }`. `"installation_created"` mirrors the `triggered_by` value team import already passes via `build_import_org_teams_request`.
  3. Call `execute_org_maintenance_workflow` with the `AppConfig` reachable from `AppState` and `install_member_sync_workflow_id(<org string>, ctx.installation_id)`.
  4. `Ok(WorkflowStart { started: true })` → `Ok(())`, info log naming the workflow id.
  5. `Ok(WorkflowStart { started: false })` → `Ok(())`, info log stating the redelivery/duplicate was suppressed. No Sentry, no DB write (Design Decision 3).
  6. `Err(TemporalError)` → `record_installation_member_sync_dispatch_failure(state, ctx, &reason).await` where `reason` includes the error's display form, then return `Err(reason)` so the caller's existing non-blocking failure path (warn + Sentry) and team-import continuation run unchanged (FR-4).
  All of `require_app_auth` (this call site only), `get_installation_token`, `OrgApiClient` construction, and `sync_membership_snapshot` are deleted from this fn — after the seam the handler performs no installation-token fetch and no member-list/member-tx work.
- New helper: `async fn record_installation_member_sync_dispatch_failure(state: &AppState, ctx: &InstallationCreatedImportContext<'_>, reason: &str)` — calls `org_member_snapshot_state::record_dispatch_failed(ctx.scope, <pool from AppState>, reason)`; on `Err(DbError)` it emits `tracing::warn!` plus `relay_errors::capture_message` at warning level and returns. Warning, not error, per `docs/dev/errors.md`: no user data is lost — the 24h scheduled Membership run re-establishes snapshot state — error level stays reserved for data-loss paths. The helper never propagates its own error; the original dispatch error is what the caller reports.
- Imports: delete `use relay_github::org_api::OrgApiClient;` (:59) and `use crate::routes::onboarding::sync_membership_snapshot;` (:71) — both referenced only inside the rewritten fn. `require_app_auth` import stays: the :2834 `member_removed` call site still uses it.
- `finish_installation_created_import`, `record_installation_member_sync_failure`, `non_blocking_install_member_sync_failure`, `auto_join_installation_sender`, `installation_created_sync_steps`, and `start_and_log_installation_team_workflow` are untouched except the one renamed call site. Advances CH-005.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

- Doc comment on `record_dispatch_failed` only: replace *"Caller: the installation.created enqueue path (wired by the next CH-005 seam)."* with the actual caller, `relay-api`'s `record_installation_member_sync_dispatch_failure` on the `installation.created` enqueue path. No SQL, no signature, no behavior change. Advances CH-005.

### `docs/temporal-workflow-catalog.md`

- Extend the `OrgMaintenanceWorkflow` entry: second trigger — `installation.created` webhook, workflow id `org_member_sync_{org}_install_{installation_id}`, lanes `[Membership]`, `triggered_by: "installation_created"`, reuse policy `RejectDuplicate` (redelivery suppressed; reinstall gets a fresh installation id and re-runs). Advances CH-005.

### `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`

- Test changes per Test Plan. This suite gains its first `TestDb::new()` + `test_state(pool)` usage, following the `self_onboarding_integration_tests.rs` pattern (seed via `OrgRepo::upsert_installation_from_webhook`).

## Production Deploy Safety

Stacked PR: branch `feat/rl301-ch-005-enqueue-member-sync` from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets that branch and must not merge before PR #402. No deploy-order coupling between `relay-api` and `relay-worker`: the worker has registered `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` since release 2026.05, so an api deploy carrying this seam dispatches to a consumer that already exists. No migration; `record_dispatch_failed` and the `members_removed` column shipped in the stack's history (seam 0004, CH-003). Rollback is an api redeploy: reverting restores inline sync with no schema or worker implications.

## Test Plan

Unit — `crates/relay-api/src/temporal.rs` `mod tests` (pattern: `summarize_session_workflow_allows_closed_retry`):

- `install_member_sync_workflow_id_is_distinct_from_scheduled` — for the same org, the returned id differs from `org_member_sync_{org}_scheduled` and contains the installation id; asserts the locked CH-005 non-collision.
- `install_member_sync_workflow_id_changes_per_installation` — two installation ids for one org yield two workflow ids; asserts reinstall (fresh installation id) re-enables sync.
- `org_maintenance_workflow_rejects_duplicate_after_close` — `org_maintenance_workflow_id_reuse_policy()` returns `RejectDuplicate`; with the previous two tests this is the acceptance criterion's reuse/duplicate-start assertion, on real policy values rather than a stub.

Unit — `webhooks_tests.rs`: no changes; existing `installation_created_sync_steps` and `non_blocking_install_member_sync_failure` tests must still pass untouched.

Integration — `webhooks_integration_tests.rs` (`--features integration`):

- New `installation_created_dispatch_failure_writes_failed_snapshot_row` — real DB (`TestDb::new()` + `test_state(pool)`, org seeded via `OrgRepo::upsert_installation_from_webhook`); calls `record_installation_member_sync_dispatch_failure` and asserts `get_latest` returns `status = failed`, the passed reason in `failure_reason`, and `members_synced = 0`, `members_removed = 0` — the FR-6 enqueue-window guarantee, asserted on stored rows.
- Rework `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import` → `installation_created_runs_no_inline_member_sync_and_starts_team_import`: same `test_state_unreachable_app_auth` state, full `finish_installation_created_import(state, ctx, false)`; now asserts `Ok` containing "team import workflow started" with **no** member-sync failure. Before the seam this exact state failed at the inline token fetch; passing proves the handler makes no inline installation-token fetch, which is the acceptance criterion's other half.

Verification commands:

- `cargo test -p relay-api`
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` (root `AGENTS.md` acceptance gate)
- `cargo doc --no-deps --workspace` (doc comments change in two crates)
- `cargo sqlx prepare --workspace -- --tests --features integration` — expect zero `.sqlx` diff; the seam adds no SQL strings, and a zero diff proves it.

Slow-path verification: recommended — run paddock `agent-tests/selected-member-invite-lifecycle.test.toml`. It polls `org_member_snapshot_state.status = completed` for 50s against real Temporal + worker, and this seam moves install-time completion from inline (pre-response) to worker-async; the poll budget must be confirmed against the real dispatch-to-completion latency. `ftue.test.toml` needs no run: it asserts only `auto_join_installation_sender` memberships, which this seam does not touch.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Dispatch fails while a scheduled run is mid-flight; `record_dispatch_failed` writes a fresh `failed` row over the scheduled run's `record_started` state | Snapshot status reads `failed` until the worker's terminal `record_failed`/`record_completed` overwrites it; transient, self-healing, no data loss | Agent may decide | Addressed — accepted as-is; the worker's terminal write wins, and seam 0004 fixed this row shape as single-latest-state |
| Worker completes install-time sync slower than paddock's 10×5s poll | `selected-member-invite-lifecycle.test.toml` flakes | Agent must confirm with user | Addressed — slow-path run recommended in Test Plan; if latency exceeds budget, the human decides between poll-budget change and dispatch tuning before merge |
| `RejectDuplicate` permanently blocks manual redelivery from re-running install-time sync for the same installation | Operator redelivery cannot force a member sync; the 24h scheduled run is the only retry | Agent may decide | Addressed — Design Decision 2; documented in the workflow catalog entry |
| Install-time id deviates from `docs/dev/temporal.md`'s workflow-name prefix rule | Reviewer contests the id format | Agent may decide | Addressed — Design Decision 1 names the conflict and picks sibling-family consistency |
| `OrgId` string rendering in the workflow id diverges from the scheduler's `{org}` rendering | Install and scheduled ids could collide only if renderings diverge *and* suffixes matched — suffixes never match, so no collision; worst case is cosmetic inconsistency | Agent may decide | Addressed — decision rule pinned: the rendering that fills `OrgMaintenanceWorkflowInput.org_id` fills the id |
| `record_dispatch_failed` itself fails (DB unavailable) | Enqueue-window failure leaves no durable row for up to 24h | Agent may decide | Addressed — warn + Sentry at warning level per `docs/dev/errors.md`; webhook still succeeds per FR-4; scheduled run self-heals |

## Dependencies

- Seam 0004 committed (`record_dispatch_failed` @ `d84f2c1b7`) — present on the stack base `feat/rl301-ch-005-dispatch-failure-reset`, which this branch forks at `b3f81d42e`.
- Worker registration of `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` (shipped, release 2026.05) — required in production for dispatched runs to execute; not required by any test in this seam.
