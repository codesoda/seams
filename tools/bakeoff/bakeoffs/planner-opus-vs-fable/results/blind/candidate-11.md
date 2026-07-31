---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue-only installation member sync"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** ('anything that changes what the database looks like after a user action'): a failed workflow dispatch after an installation.created webhook now writes a `failed` row to `org_member_snapshot_state`."
commit_slots: 1
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from feat/rl301-ch-005-dispatch-failure-reset @ b3f81d42e; PR targets feat/rl301-ch-005-dispatch-failure-reset (main if the base merges first)."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Second and final CH-005 slice. Seam 0004 shipped record_dispatch_failed with no caller; this seam removes the inline member sync behind issue #341 (duplicate concurrent syncs on redelivery, >10s webhook responses on large orgs) and wires the dispatch-failure path to that shipped reset operation."
summary: "installation.created stops syncing org members inline and instead enqueues the worker's Membership-lane OrgMaintenanceWorkflow, durably recording dispatch failures via record_dispatch_failed."
key_points:
  - "Install-time workflow id `org_member_sync_{org}_install_{installation_id}` plus the existing RejectDuplicate policy dedupes GitHub redeliveries without ever colliding with the scheduled run's id."
  - "Dispatch failure writes a durable failed snapshot row; the webhook response and team import proceed regardless (FR-4)."
  - "Reuse policy and id shape are asserted by pure-fn unit tests because the integration feature compiles Temporal starts as a no-op."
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

# Seam Plan: 0005 - Enqueue-only installation member sync

Front matter above is the skim index; sections below are the full reviewable body.

## Human Summary

When someone installs the relay GitHub App on an org, relay currently imports all org members during the webhook itself. That made large installs blow GitHub's ~10s response budget and made redelivered webhooks run two imports at once (issue #341). After this seam, the webhook hands the import to the background worker that already runs the daily sync, and answers GitHub immediately. Members now appear shortly after install instead of during it; nothing else changes for users. If the hand-off itself fails, relay records that failure durably so operators can see it, and team import still starts either way.

Tier 3 specifics: the risky change is that a failed hand-off writes a `failed` row to `org_member_snapshot_state` after a user action (the install webhook) — carried by `record_installation_member_sync_failure` in `crates/relay-api/src/routes/webhooks.rs`. Blast radius: install-time member-sync timing and `org_member_snapshot_state` rows for the installing org. Out of scope: the scheduled daily sync, all worker behavior, and team import.

## Discovery Summary

- `execute_org_maintenance_workflow` already exists in `crates/relay-api/src/temporal.rs` with `WorkflowIdReusePolicy::RejectDuplicate` hardcoded at :412, and the worker has registered `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` since release 2026.05 — no new Temporal plumbing and no api/worker deploy-ordering constraint.
- `record_dispatch_failed` shipped callerless in seam 0004 (commit `d84f2c1b7`); its doc comment names this seam as the intended caller, so that comment goes stale the moment we wire it.
- Imports `OrgApiClient` (webhooks.rs:59) and `sync_membership_snapshot` (webhooks.rs:71) are referenced only inside `sync_installation_created_members` and become dead; `require_app_auth` keeps a second caller at :2834 (`member_removed` path) and must stay imported.
- The existing integration test `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import` asserts failure at the exact token-fetch call this seam deletes; it must be rewritten, and its rewrite doubles as the "no inline token fetch" acceptance evidence.
- Under the `integration` feature, `execute_workflow` is a no-op returning `Ok(WorkflowStart { started: true })`, so integration tests cannot exercise real dispatch failure or real duplicate rejection; the file's own precedent for this is the pure fn `summarize_session_workflow_id_reuse_policy()` with unit test `summarize_session_workflow_allows_closed_retry`.
- Tension: `docs/dev/temporal.md:164-167` requires workflow ids to start with the workflow name in snake_case, but the shipped scheduled id `org_member_sync_{org}_scheduled` (worker `src/scheduler.rs:626-637`) already violates that rule. Resolved in Design Decision 1.
- `webhooks_integration_tests.rs` uses only `TestDb::lazy_unreachable_pool()` today; the real-DB pattern (`TestDb::new()` + `test_state(pool)`, org seeding via `OrgRepo::upsert_installation_from_webhook`) lives in sibling `self_onboarding_integration_tests.rs` and is imported by this seam's new test.

## Seam Boundary

- **Smallest slice now**: replace the inline member sync in `installation.created` with a Membership-lane `OrgMaintenanceWorkflow` enqueue, wire dispatch failures to `record_dispatch_failed`, and land the tests and doc updates that prove the acceptance criteria. One commit.
- **Checklist coverage**: CH-005 (second and final slice; slice 1 was seam 0004).
- **Explicit non-scope**: worker files (scheduler, `sync_org_members` core, activity wrapper), worker `record_failed` semantics, the scheduled sync path, and team-import behavior.
- **Why this is not smaller**: enqueue without failure recording violates FR-6's enqueue-window guarantee; failure recording without a caller was slice 1 and already shipped. The two halves left are one atomic behavior change.

## Tier Rationale and Gates

- **Tier evidence**: `record_dispatch_failed` writes a `failed` row (`status = failed`, `failure_reason` set, fresh `started_at`, zeroed counters) triggered by a user action — the **Approval Tiers** category "anything that changes what the database looks like after a user action". The seam also changes webhook-visible timing and Temporal dispatch behavior.
- **Gate impact**: seam-plan reviewer approval plus a `/discuss` human plan approval before implementation; report-reviewer approval plus a `/discuss` human approval before the final commit and any publication.
- **Risk alignment**: every matrix row below concerns the single enqueue-plus-record behavior; nothing is bundled, so the seam cannot be split to lower the tier.

## Design Decisions

### D1 — Install-time workflow id: `org_member_sync_{org_id}_install_{installation_id}`

- **Options considered**:
  1. `org_member_sync_{org_id}_install_{installation_id}` — sibling of the shipped scheduled id.
  2. `org_maintenance_workflow_...` prefix — literal compliance with `docs/dev/temporal.md:164-167`.
  3. Include the delivery id (`X-GitHub-Delivery`) in the id.
  4. Org-only id with no installation id.
- **Approach chosen**: option 1, built by a new pure fn (see Proposed Code Changes).
- **Rationale**: Option 3 loses dedup entirely — every redelivery attempt carries a fresh delivery id, so `RejectDuplicate` would never fire and #341's concurrent double-sync recurs. Option 4 permanently suppresses install-time sync after uninstall/reinstall, because reinstall assigns a fresh installation id but `RejectDuplicate` rejects against **closed** prior runs with the same id. Option 2 satisfies the doc rule's letter, but the shipped scheduled id already breaks that rule and renaming it requires worker files, which are out of scope; a half-renamed pair splits the Membership lane's ids into two unrelated prefixes for operators searching Temporal. Option 1 keeps both trigger ids in one family, satisfies the doc rule's stated intent — the business identifiers (org + installation) are exactly the idempotency boundary — and satisfies the locked decision: the `_install_{installation_id}` vs `_scheduled` suffix makes collision with the schedule's id impossible for any org token form.

### D2 — Keep `WorkflowIdReusePolicy::RejectDuplicate`, extracted as a pure fn

- **Options considered**: keep `RejectDuplicate`; switch to `AllowDuplicate`.
- **Approach chosen**: keep `RejectDuplicate`, moved from the hardcoded inline at temporal.rs:412 into a pure fn so the policy is unit-testable.
- **Rationale**: `AllowDuplicate` only blocks concurrent open runs, so a manual dashboard redelivery after the first run closes would start a second full sync — the class of duplicate #341 was opened for. `RejectDuplicate` suppresses every redelivery for one installation's lifetime; freshness is backstopped by the 24h schedule, and reinstall is unblocked per D1. It is also the policy `execute_org_maintenance_workflow` already applies, so the scheduled path is untouched. The extraction follows the in-file `summarize_session_workflow_id_reuse_policy()` precedent and is what lets tests assert the policy itself rather than a stubbed call.

### D3 — Duplicate start (`Ok(started: false)`) is success, never a failure record

- **Approach chosen**: `execute_workflow` already maps Temporal's "workflow already started" to `Ok(WorkflowStart { started: false })`; the enqueue fn treats that as success with an info log and writes nothing.
- **Rationale**: only reasonable approach. Treating a suppressed duplicate as failure would call `record_dispatch_failed`, which writes a **fresh** `failed` row — clobbering the snapshot state left by the first delivery's real run. A redelivery must be a no-op on `org_member_snapshot_state`.

### D4 — `record_dispatch_failed` is called from `record_installation_member_sync_failure`, not from the enqueue fn

- **Options considered**: (i) fold the DB write into `record_installation_member_sync_failure`; (ii) call `record_dispatch_failed` inside the enqueue fn on its `Err` path; (iii) call it inline in `finish_installation_created_import`.
- **Approach chosen**: (i) — `record_installation_member_sync_failure` becomes async, takes `&AppState`, and performs guard + Sentry + durable write.
- **Rationale**: `finish_installation_created_import` already routes every member-sync `Err` through exactly this fn, so (i) keeps a single failure-handling site and its call shape intact. (ii) makes the enqueue fn both dispatch and persist while leaving the existing recorder as a second, now-misleading failure site. (iii) grows `finish_installation_created_import` with error handling that every sibling path keeps out of it. Bonus: the fn's name finally matches its behavior, which `docs/dev/documentation.md` requires the updated doc comment to state.

### D5 — Sentry levels: warning for dispatch failure, error for a failed durable write

- **Approach chosen**: the dispatch-failed path keeps `capture_message` at the default warning level; a `DbError` from `record_dispatch_failed` is captured at error level.
- **Rationale**: `docs/dev/errors.md` reserves error level for data-loss paths. A recorded dispatch failure is durable state — warning is correct. A dispatch failure whose durable record also fails leaves **no** durable state, silently breaking FR-6's enqueue-window guarantee — that is the data-loss path the reservation exists for. The webhook response still succeeds in both cases (FR-4).

### D6 — Rename `sync_installation_created_members` to `enqueue_installation_member_sync`

- **Approach chosen**: rename; keep the parameter list and `Result<(), String>` shape.
- **Rationale**: only reasonable approach — the fn no longer syncs anything, and `docs/dev/documentation.md` requires accurate doc comments on touched functions; keeping the old name would make the doc comment either false or contorted. The unchanged signature shape keeps `finish_installation_created_import`'s call site and `Err`-routing logic minimal-diff.

### D7 — Test strategy: pure-fn unit tests for policy/id, direct-call integration test for the durable record

- **Options considered**: pure-fn extraction + direct recorder test; injecting a mock Temporal client to force dispatch failure through the full handler.
- **Approach chosen**: the former.
- **Rationale**: under the `integration` feature `execute_workflow` is compiled as a no-op returning success, so no test through the handler can make dispatch fail or observe duplicate rejection without a mock seam that `execute_workflow` does not have. A mock asserting "dispatch was called" is exactly the "stubbed call happened" pattern the acceptance criterion forbids. Pure fns assert the actual policy value and id shape (the `summarize_session_workflow_allows_closed_retry` precedent), and calling `record_installation_member_sync_failure` directly against a real DB asserts the actual durable row.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs` (CH-005)

- New pure fn `installation_member_sync_workflow_id(org_id: &str, installation_id: i64) -> String` returning `org_member_sync_{org_id}_install_{installation_id}`. Takes `&str` because `OrgMaintenanceWorkflowInput.org_id` is `String`; the caller passes the same string form it puts in the input.
- New pure fn `org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy` returning `RejectDuplicate`. `execute_org_maintenance_workflow` switches its hardcoded inline at :412 to this fn. No behavior change; scheduled-path callers are unaffected.
- Unit tests in the existing `mod tests` (named in Test Plan).

### `crates/relay-api/src/routes/webhooks.rs` (CH-005)

- `sync_installation_created_members` → `enqueue_installation_member_sync(state: &AppState, ctx: &InstallationCreatedImportContext<'_>, sync_steps: &[InstallationCreatedSyncStep]) -> Result<(), String>`. Contract:
  - Early-return `Ok(())` with the personal-account skip log when `sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers` — unchanged.
  - Otherwise: build the workflow id via `installation_member_sync_workflow_id`; build `OrgMaintenanceWorkflowInput { org_id: <ctx.org_id string form>, triggered_by: Some("installation_created"), lanes: vec![OrgMaintenanceLane::Membership] }` — `triggered_by` matches the team-import precedent (`build_import_org_teams_request(.., Some("installation_created"))`) and is distinct from the schedule's `Some("temporal_schedule")`; call `execute_org_maintenance_workflow`.
  - `Ok(WorkflowStart { started: true })` → `Ok(())` with an info log. `started: false` → `Ok(())` with an info log naming the suppressed duplicate (D3). `Err(TemporalError)` → `Err(String)`; the string must contain the workflow id and the Temporal error text (it becomes the durable `failure_reason`).
  - Invariant: the fn performs no `require_app_auth`, no `get_installation_token`, no `OrgApiClient` construction, no `sync_membership_snapshot` — the acceptance criterion "no inline installation-token fetch or member-list/member-tx work".
- Remove now-dead imports `relay_github::org_api::OrgApiClient` (:59) and `crate::routes::onboarding::sync_membership_snapshot` (:71). Keep `require_app_auth` (live caller at :2834).
- `record_installation_member_sync_failure` becomes `async fn record_installation_member_sync_failure(state: &AppState, member_sync_result: &Result<(), String>, ctx: &InstallationCreatedImportContext<'_>)`, still returning `()`. Contract: existing `non_blocking_install_member_sync_failure` guard, `tracing::warn!`, and warning-level `capture_message` unchanged; then `record_dispatch_failed(ctx.scope, pool, reason)` with the `Err` string as `reason`; on `DbError`, log and `capture_message` at error level (D5). It must never propagate an error — FR-4.
- `finish_installation_created_import`: the only edits are the renamed call and awaiting the now-async recorder. The order is preserved exactly: enqueue → record on `Err` → `StartTeamWorkflow` early-return gate → `start_and_log_installation_team_workflow`. Team import therefore still starts regardless of member-sync outcome, and the handler's `Ok` still carries "team import workflow started".
- Doc comments on all touched fns updated per `docs/dev/documentation.md`.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs` (CH-005)

- Doc-comment-only edit: `record_dispatch_failed`'s caller line ("wired by the next CH-005 seam") is replaced with the actual caller, `enqueue_installation_member_sync` path via `record_installation_member_sync_failure` in `crates/relay-api/src/routes/webhooks.rs`. No SQL or signature change.

### `docs/temporal-workflow-catalog.md` (CH-005)

- The `OrgMaintenanceWorkflow` entry gains the install-time trigger: id form `org_member_sync_{org}_install_{installation_id}`, `triggered_by: "installation_created"`, lanes `[Membership]`, `RejectDuplicate`, and the redelivery-dedup / reinstall-fresh-id behavior from D1/D2.

### `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs` (CH-005)

- One rewritten test and one new real-DB test — named in Test Plan.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Replace inline installation member sync with Membership-lane workflow enqueue; wire `record_dispatch_failed`; tests and docs | `crates/relay-api/src/routes/webhooks.rs`, `crates/relay-api/src/temporal.rs`, `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`, `crates/relay-db/src/repos/org_member_snapshot_state.rs`, `docs/temporal-workflow-catalog.md` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` |

## Production Deploy Safety

- No migration: `org_member_snapshot_state` columns shipped with CH-003 (`5a1e9d0c3`) and seam 0004 (`d84f2c1b7`).
- No api/worker deploy ordering: the worker has registered `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` since release 2026.05, so the api may start enqueueing under any deploy order.
- Stacked PR: merges only after base PR #402 merges; the base carries `record_dispatch_failed`, which this seam's code calls.
- Rollback: reverting the api deploy restores inline sync with no schema or worker impact.

## Test Plan

Unit — `crates/relay-api/src/temporal.rs` `mod tests`:

- `org_maintenance_workflow_rejects_duplicate_starts` — `org_maintenance_workflow_id_reuse_policy()` returns `RejectDuplicate`; combined with `execute_workflow`'s existing already-started → `Ok(started: false)` mapping, this pins the duplicate-start semantics the acceptance criterion demands.
- `installation_member_sync_workflow_id_is_distinct_from_scheduled` — for equal org tokens, the install-time id differs from `org_member_sync_{org}_scheduled` (locked decision) and is deterministic for equal `(org_id, installation_id)` (redelivery dedup).
- `installation_member_sync_workflow_id_varies_by_installation` — different installation ids yield different ids (reinstall is not suppressed by a closed prior run under `RejectDuplicate`).

Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs` (`--features integration`):

- Rewrite `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import` as `installation_created_enqueue_makes_no_github_calls_and_starts_team_import`: same `test_state_unreachable_app_auth` setup (GitHub base URL unreachable), full `finish_installation_created_import(state, ctx, false)` now returns `Ok` whose message contains "team import workflow started". The pre-seam test failed at the token fetch under this exact setup, so passing proves the handler performs no installation-token fetch.
- New `installation_member_sync_dispatch_failure_records_failed_snapshot`: `TestDb::new()` + `test_state(pool)` (sibling `self_onboarding_integration_tests.rs` pattern), seed the org via `OrgRepo::upsert_installation_from_webhook`, call `record_installation_member_sync_failure(state, &Err(reason), &ctx)` directly; assert it returns `()` without error (FR-4), then `get_latest` yields `status = failed`, `failure_reason` containing the reason, `members_synced = 0`, `members_removed = 0`.

Unchanged: existing unit tests for `installation_created_sync_steps` and `non_blocking_install_member_sync_failure` in `webhooks_tests.rs` remain valid.

Verification commands:

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — the AGENTS.md acceptance gate.
- `cargo doc --no-deps --workspace` — doc-comment accuracy per `docs/dev/documentation.md`.
- `cargo sqlx prepare --workspace -- --tests --features integration` — expect a zero `.sqlx` diff; no SQL strings change, so a diff means an unplanned query slipped in.

Slow-path verification: recommended. Run paddock `agent-tests/selected-member-invite-lifecycle.test.toml` (polls `org_member_snapshot_state.status = completed` 10×5s against real Temporal + worker — the only suite that observes the now-async enqueue completing) and `agent-tests/ftue.test.toml` (asserts only `auto_join_installation_sender` memberships, which run before any member-sync step; expected unaffected, run as an FR-4 regression guard).

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| `RejectDuplicate` against a closed run suppresses a wanted re-sync via manual redelivery | Members stale until the 24h schedule fires | Agent may decide | Addressed — D2; schedule is the freshness backstop; behavior documented in the workflow catalog |
| Reinstall on the same org suppressed by the prior install's closed run | Install-time sync never runs post-reinstall | Agent may decide | Addressed — reinstall assigns a fresh installation id, giving a new workflow id (D1) |
| `record_dispatch_failed` returns `DbError` after a dispatch failure | No durable state; FR-6's enqueue-window guarantee silently broken | Agent must check instructions | Addressed — error-level `capture_message` per `docs/dev/errors.md` data-loss reservation (D5); webhook still succeeds |
| Dispatch succeeds but the worker fails before `record_started` | No snapshot row until Temporal's activity retries succeed | Agent may decide | Addressed — FR-6 assigns this window to the shipped worker path; no worker files touched |
| Redelivery treated as failure and recorded | Fresh `failed` row clobbers the first run's snapshot state | Agent may decide | Addressed — `Ok(started: false)` is success, no write (D3) |
| Async sync exceeds paddock's 50s poll window | `selected-member-invite-lifecycle` e2e flakes | Agent may decide | Addressed — slow-path run recommended in Test Plan before merge |
| Install-time members now appear asynchronously | Large-org installers see members arrive after, not during, install | Agent may decide | Addressed — the mandated CH-005 behavior; stated as blast radius in Human Summary for the Tier 3 gate |

## Dependencies

- Seam 0004 committed (`d84f2c1b7`): `record_dispatch_failed` must exist on the base branch.
- Base branch `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e` (PR #402) is the branch point and PR target.
- Worker registration of `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN` in production (shipped release 2026.05) — external condition for the enqueued runs to execute.
