---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue-only installation member sync"
tier: 3
tier_rationale: "Tier 3 because a failed workflow dispatch during installation.created now writes a durable failed snapshot row — 'anything that changes what the database looks like after a user action' per the master plan's Approval Tiers."
commit_slots: 1
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from feat/rl301-ch-005-dispatch-failure-reset @ b3f81d42e; PR targets feat/rl301-ch-005-dispatch-failure-reset"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Second and final CH-005 slice. Issue #341 showed a redelivered installation.created running the inline member sync twice concurrently and a large-org install exceeding GitHub's ~10s delivery budget; slice 1 (seam 0004) shipped record_dispatch_failed with no caller so this slice could swap the inline sync for a worker enqueue without a dark window in FR-6's durable-failure guarantee."
summary: "The installation.created handler stops syncing org members inline, enqueues the worker's Membership-lane OrgMaintenanceWorkflow under a dedupe-safe workflow id, and durably records dispatch failures via record_dispatch_failed."
key_points:
  - "Install-time workflow id org_member_sync_{org_id}_install_{installation_id}: distinct from the scheduled id, dedupes redeliveries, survives reinstall."
  - "Reuse policy stays RejectDuplicate, extracted into a pure fn so tests assert the policy itself, not a stubbed start call."
  - "Team import still starts regardless of member-sync outcome; no worker files change."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags: ["temporal-dispatch", "webhook-behavior", "user-action-db-state"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-16"
---

# Seam Plan: 0005 - Enqueue-only installation member sync

Front matter above is the skim index; sections below are the full reviewable
body.

## Human Summary

Installing the GitHub App no longer syncs org members while GitHub waits for
the webhook response; the handler hands member sync to the background worker
and answers GitHub immediately. This closes issue #341: a redelivered install
event can no longer run two member syncs at once, and a large-org install can
no longer blow GitHub's ~10-second delivery budget. If the handoff to the
worker fails, that failure is now written durably so operators and the daily
sync can see and repair it, and team import still starts either way. Users see
member lists appear moments after install instead of during it; nothing else
is user-visible.

Tier 3 specifics: the risky change is that a failed background handoff during
`installation.created` writes a `failed` member-sync state row — a
user-action-driven database state change. It is carried by
`enqueue_installation_member_sync` in `crates/relay-api/src/routes/webhooks.rs`
(Proposed Code Changes, first entry). Blast radius: the member-sync step of the
`installation.created` handler only — sender auto-join, team import, all worker
sync and failure-recording semantics, and the 24h schedule are untouched.

## Discovery Summary

- Seam 0004 shipped `record_dispatch_failed` at `d84f2c1b7` with zero
  production callers; its doc comment already names this seam as the caller.
- `execute_org_maintenance_workflow` already exists in
  `crates/relay-api/src/temporal.rs` with `WorkflowIdReusePolicy::RejectDuplicate`
  hardcoded inline at :412, so no new start helper is needed.
- `execute_workflow` maps Temporal's "workflow already started" error to
  `Ok(WorkflowStart { started: false })`; duplicate suppression is therefore a
  success outcome and never enters the failure path.
- Under the `integration` cargo feature `execute_workflow` is a no-op returning
  `Ok(WorkflowStart { started: true })`, so a dispatch failure cannot be forced
  through the full handler in integration tests; failure recording must be
  tested via an extracted handler against a real pool.
- The existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  asserts failure at the installation-token fetch; that fetch ceases to exist
  after this seam, so the test's premise disappears and it must be rewritten,
  not preserved.
- The worker's pre-`record_started` failure window (`sync_org_members.rs`
  ~40-102: errors propagate with no `record_failed`, Temporal retries) is
  existing behavior that FR-6 explicitly accepts "as the worker path already
  does" — out of scope.
- `auto_join_installation_sender` writes the sender's membership rows before
  any member-sync step, so the paddock `ftue.test.toml` assertions are
  unaffected by making member sync asynchronous.

## Seam Boundary

- **Smallest slice now**: replace the inline member sync inside the
  `installation.created` handler with a Membership-lane
  `OrgMaintenanceWorkflow` enqueue, and wire the first caller of
  `record_dispatch_failed` for the dispatch-failure window. One commit.
- **Checklist coverage**: CH-005, final slice; together with seam 0004 this
  completes the item.
- **Explicit non-scope**: all `crates/relay-worker` files — the scheduler id at
  `scheduler.rs:626-637`, `core/sync_org_members.rs`,
  `activities/sync_org_members.rs`, and `record_failed` semantics; the
  team-import path; `auto_join_installation_sender`; the other webhook
  handlers; schedule cadence and jitter.
- **Why this is not smaller**: enqueue without the dispatch-failure record
  ships a silent-loss window that violates FR-6's enqueue-window half; the
  failure record without the enqueue has no caller, which was slice 1; and
  removing the inline sync alone would leave installs with no member sync at
  all. The three moves are one behavior swap.

## Tier Rationale and Gates

- **Tier evidence**: master-plan Approval Tiers — "anything that changes what
  the database looks like after a user action". Two such surfaces: dispatch
  failure during a user's app install now writes a `failed`
  `org_member_snapshot_state` row, and install-time membership rows now
  materialize asynchronously via the worker instead of inline.
- **Gate impact**: seam-plan-reviewer approval plus human `/discuss` plan
  approval before implementation; seam-report-reviewer approval plus human
  `/discuss` approval before the final commit and any publication.
- **Risk alignment**: every matrix row below is a facet of the single enqueue
  swap; nothing is bundled that could be split to lower the tier.

## Design Decisions

### D1 — Install-time workflow id: `org_member_sync_{org_id}_install_{installation_id}`

Options considered:
- **A**: `org_member_sync_{org_id}_install_{installation_id}` — same family
  prefix as the scheduled id at `scheduler.rs:626-637`.
- **B**: `org_maintenance_workflow_{org_id}_install_{installation_id}` —
  literal compliance with `docs/dev/temporal.md:164-167`.
- **C**: include `delivery_id` in the id.
- **D**: `org_member_sync_{org_id}_install` with no installation id.

Approach chosen: **A**, produced by a new pure fn
`installation_member_sync_workflow_id` (Proposed Code Changes).

Rationale. The locked CH-005 decision requires only distinctness from
`org_member_sync_{org}_scheduled`, which A and B both satisfy for every input.
A keeps both triggers of the same workflow under the one searchable prefix the
scheduled path already established; B would split one workflow's runs across
two prefixes while the scheduled id is out of scope and cannot be renamed to
match. C loses: GitHub mints a new `X-GitHub-Delivery` id per redelivery
attempt, so a delivery-scoped id would start one run per redelivery and
reinstate the exact concurrent double-sync that opened #341. D loses:
uninstall/reinstall assigns a fresh installation id, and D combined with
RejectDuplicate's closed-run rejection (D2) would permanently block member
sync on any reinstall. The installation id is the business identifier that
gives the run its idempotency boundary, which is the stated intent of the
`docs/dev/temporal.md` rule. A does not literally start with the workflow name
`org_maintenance_workflow`; this is flagged for the plan reviewer, and if the
reviewer holds to the doc's letter, B is the drop-in fallback with every other
decision in this plan unchanged.

### D2 — Reuse policy: keep `RejectDuplicate`, extracted into a pure fn

Options considered: keep `WorkflowIdReusePolicy::RejectDuplicate` (the
existing hardcoded policy at `temporal.rs:412`) vs switch to `AllowDuplicate`.

Approach chosen: keep `RejectDuplicate`, extracted into
`org_maintenance_workflow_reuse_policy()` following the
`summarize_session_workflow_id_reuse_policy()` precedent in the same file.

Rationale. A redelivered `installation.created` carries the same org and
installation ids, so under D1's id RejectDuplicate suppresses the concurrent
duplicate start that caused #341; `execute_workflow` already maps that
rejection to `Ok(WorkflowStart { started: false })`, so suppression is a
success and never touches the failure path. AllowDuplicate loses: it blocks
only concurrent open runs, so a redelivery arriving after the first run closed
would launch a second full member sync with no product need — the 24h schedule
already repairs drift. The cost of RejectDuplicate's open-or-closed rejection
is that a failed install-time run cannot be retried by redelivery for that
installation; accepted because the worker durably records the failure per
FR-6, the schedule re-syncs within 24h, and a reinstall mints a fresh
installation id and therefore a fresh workflow id. Extraction into a pure fn
is what makes the acceptance criterion testable: the test asserts the policy
value itself, not that a stubbed start call happened.

### D3 — Rewrite `sync_installation_created_members` in place, renamed

Options considered: rewrite and rename the existing fn in place vs add a new
fn and rewire `finish_installation_created_import`.

Approach chosen: rewrite in place as `enqueue_installation_member_sync`,
preserving the `(state, ctx, sync_steps) -> Result<(), String>` contract, the
`InstallationCreatedSyncStep::SyncOrgMembers` guard, and the personal-account
skip log.

Rationale. The ordering inside `finish_installation_created_import`
(:2601-2652) already encodes FR-4: the member step's `Err` feeds
`record_installation_member_sync_failure` and team import runs regardless of
the member result. Preserving the signature leaves that FR-4-bearing sequence
untouched. The new-fn alternative loses because it forces edits to that
sequence for zero contract change. The rename is mandatory, not cosmetic:
`docs/dev/documentation.md` requires accurate doc comments on touched
functions, and "sync" would misdescribe a fn that no longer syncs.

### D4 — Drop the API-side app-auth precheck from the member-sync path

Options considered: keep `require_app_auth` as a fail-fast precheck before
enqueue vs drop it from this path entirely.

Approach chosen: drop it.

Rationale. The worker core already performs its own app-auth presence check
before `record_started` (`sync_org_members.rs` ~40-102), so the precheck
duplicates a check the owning path makes. Keeping it would leave the webhook
path coupled to GitHub-auth state, which is the coupling this seam exists to
remove. With it dropped, the enqueue path's only failure mode is Temporal
dispatch — exactly the window `record_dispatch_failed` was built to cover. The
rewritten integration test (Test Plan) proves the decoupling: an unreachable
GitHub app-auth endpoint no longer fails the member step.

### D5 — Dispatch-failure DB write lives in a new helper, not in `record_installation_member_sync_failure`

Options considered: widen `record_installation_member_sync_failure` to async
plus a pool argument vs add a new helper called at the dispatch `Err` site.

Approach chosen: new helper `record_installation_dispatch_failure`, called on
dispatch `Err` before the enqueue fn returns `Err`.

Rationale. `record_installation_member_sync_failure` (:2704-2718) is a
synchronous, no-DB fn whose guard `non_blocking_install_member_sync_failure`
is unit-tested; widening it changes a shipped contract and couples Sentry
classification to DB writes. Keeping it untouched preserves its existing
warn-plus-`capture_message` behavior, which still fires on the returned `Err`
— so a dispatch failure produces both the durable row and the existing
observability, with each mechanism owned by one fn.

### D6 — Double-failure severity: error-level capture, never a failed delivery

When dispatch fails and `record_dispatch_failed` then returns `DbError`, the
helper logs `tracing::warn!` and calls `relay_errors::capture_message` at
**error** level, and swallows the `DbError`. Rationale: `docs/dev/errors.md`
reserves error level for data-loss paths, and this is the one path where
FR-6's durable-state guarantee is actually lost; warning level loses because
nothing durable remains to find later. Propagating the `DbError` is forbidden
outright: FR-4 says webhook delivery never fails because member sync failed.

## Proposed Code Changes

### `crates/relay-api/src/routes/webhooks.rs` (CH-005)

- Rename `sync_installation_created_members` →
  `enqueue_installation_member_sync`; signature unchanged:

  ```rust
  async fn enqueue_installation_member_sync(
      state: &AppState,
      ctx: &InstallationCreatedImportContext<'_>,
      sync_steps: &[InstallationCreatedSyncStep],
  ) -> Result<(), String>
  ```

  Behavior contract, in order: the `SyncOrgMembers` step guard and
  personal-account skip log stay verbatim; then dispatch via
  `execute_org_maintenance_workflow` using the `AppConfig` that `AppState`
  already carries, the D1 workflow id, and this exact input:

  ```rust
  OrgMaintenanceWorkflowInput {
      org_id: ctx.org_id.to_string(),
      triggered_by: Some("installation_created".to_string()),
      lanes: vec![OrgMaintenanceLane::Membership],
  }
  ```

  `triggered_by` mirrors the team-import precedent
  (`build_import_org_teams_request(.., Some("installation_created"))`).
  Outcome mapping: `Ok(WorkflowStart { started: true })` → `Ok(())` with an
  info log carrying the workflow id and `ctx.delivery_id`;
  `Ok(WorkflowStart { started: false })` → `Ok(())` with an info log noting
  the duplicate start was suppressed, no failure record;
  `Err(TemporalError)` → build a reason string containing the workflow id and
  the error display, `record_installation_dispatch_failure(state, ctx,
  &reason).await`, then return `Err(reason)` so the existing
  `record_installation_member_sync_failure` path still classifies and
  captures it. After this change the fn contains no `require_app_auth`,
  `get_installation_token`, `OrgApiClient`, or `sync_membership_snapshot`
  call — the acceptance's "no inline installation-token fetch or
  member-list/member-tx work".

- New pure fn:

  ```rust
  fn installation_member_sync_workflow_id(org_id: OrgId, installation_id: i64) -> String
  // returns format!("org_member_sync_{org_id}_install_{installation_id}")
  ```

- New helper:

  ```rust
  async fn record_installation_dispatch_failure(
      state: &AppState,
      ctx: &InstallationCreatedImportContext<'_>,
      reason: &str,
  )
  ```

  Calls `record_dispatch_failed(ctx.scope, pool, reason)` using the Postgres
  pool `AppState` already exposes to webhook handlers; on `DbError`, applies
  D6. Returns `()` — best-effort by design.

- Imports: remove `use relay_github::org_api::OrgApiClient;` (:59) and
  `use crate::routes::onboarding::sync_membership_snapshot;` (:71) — the pack
  confirms both are referenced only inside the rewritten fn. The
  `require_app_auth` import stays: the `member_removed` path at :2834 uses it.
  `get_installation_token`'s other references are not enumerated by the pack;
  decision rule: remove its import only if no reference remains in the file
  after the rewrite.

- `finish_installation_created_import` changes only the renamed callee;
  ordering, early returns, `record_installation_member_sync_failure` on `Err`,
  and the "team import workflow started" `Ok` message are untouched.

### `crates/relay-api/src/temporal.rs` (CH-005)

- Extract the inline `WorkflowIdReusePolicy::RejectDuplicate` at :412 into:

  ```rust
  pub(crate) fn org_maintenance_workflow_reuse_policy() -> WorkflowIdReusePolicy
  ```

  `execute_org_maintenance_workflow` calls it; no behavior change. Precedent:
  `summarize_session_workflow_id_reuse_policy()` in the same file.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs` (CH-005)

- Update `record_dispatch_failed`'s doc comment to name the now-live caller
  `enqueue_installation_member_sync`; the shipped "wired by the next CH-005
  seam" phrasing becomes stale the moment this seam lands. No SQL, signature,
  or behavior change.

### `docs/temporal-workflow-catalog.md` (CH-005)

- The `OrgMaintenanceWorkflow` entry gains the install-time trigger: the D1 id
  format, `RejectDuplicate`, Membership lane only, `triggered_by:
  installation_created`. The entry currently describes only the scheduled
  trigger.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Swap inline install-time member sync for Membership-lane enqueue with durable dispatch-failure record; tests and docs | `crates/relay-api/src/routes/webhooks.rs`, `crates/relay-api/src/temporal.rs`, `crates/relay-db/src/repos/org_member_snapshot_state.rs`, `docs/temporal-workflow-catalog.md`, both webhook test suites | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` |

## Production Deploy Safety

Stacked PR targets `feat/rl301-ch-005-dispatch-failure-reset`; it reaches
`main` only with or after PR #402, so `record_dispatch_failed` always exists
before its caller ships. No schema migration. No deploy-ordering constraint
between API and worker: the worker has registered `OrgMaintenanceWorkflow` on
`TEMPORAL_TASK_QUEUE_ADMIN` since release 2026.05, so an API deploy alone
activates the enqueue against an already-listening worker. Rollback is a
straight revert — `record_dispatch_failed` merely loses its caller again.

## Test Plan

Unit, `crates/relay-api/src/routes/tests/webhooks_tests.rs`:

- `installation_member_sync_workflow_id_distinct_from_scheduled` — for one
  org, the install-time id differs from `org_member_sync_{org}_scheduled`;
  covers the locked no-collision decision.
- `installation_member_sync_workflow_id_scoped_to_installation` — identical
  inputs yield identical ids; differing installation ids yield differing ids;
  covers redelivery dedupe and reinstall freshness.

Unit, `crates/relay-api/src/temporal.rs` `mod tests`:

- `org_maintenance_workflow_rejects_duplicate_starts` — asserts
  `org_maintenance_workflow_reuse_policy()` returns `RejectDuplicate`,
  documenting the open-or-closed rejection semantics. With the two id tests
  this satisfies the acceptance clause that tests assert the workflow-id
  reuse/duplicate-start policy, not merely that a stubbed call happened.

Integration (`--features integration`),
`crates/relay-api/src/routes/tests/webhooks_integration_tests.rs` — the suite
moves from `TestDb::lazy_unreachable_pool()` to the real-DB pattern
(`TestDb::new()` plus a `test_state(pool)` helper, per
`self_onboarding_integration_tests.rs`), seeding orgs via
`OrgRepo::upsert_installation_from_webhook`:

- Rewrite
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  as `installation_created_enqueues_member_sync_and_proceeds_to_team_import` —
  with GitHub app auth pointed at an unreachable address, the full
  `finish_installation_created_import` now returns `Ok` containing "team
  import workflow started"; it previously failed at the token fetch, so
  passing proves no inline token fetch remains (acceptance) and that team
  import is unconditional (FR-4).
- `installation_created_enqueue_leaves_snapshot_state_to_worker` — after a
  successful run, `get_latest` returns `None`: the API writes no snapshot row
  on the success path; state transitions belong to the worker.
- `dispatch_failure_records_failed_snapshot_row` — call
  `record_installation_dispatch_failure` directly against the real pool;
  `get_latest` returns the `failed` row with `failure_reason` set,
  `members_synced = 0`, `members_removed = 0`. Direct invocation is forced:
  under the `integration` feature `execute_workflow` is a no-op `Ok`, so a
  dispatch `Err` is unreachable through the full handler; the `Err` → helper
  wiring is a single branch reviewed in the diff.

Verification commands:

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — the AGENTS.md
  acceptance gate.
- `cargo sqlx prepare --workspace -- --tests --features integration` — expect
  a zero `.sqlx` diff; this seam adds no SQL strings, so any diff is a defect.
- `cargo doc --no-deps --workspace` — doc-comment accuracy on the renamed fn
  and the updated `record_dispatch_failed` comment.

Slow-path verification: recommended. Run paddock `agent-tests/ftue.test.toml`
(real install flow; its assertions cover only `auto_join_installation_sender`
rows, which stay synchronous and precede the member step) and
`agent-tests/selected-member-invite-lifecycle.test.toml` (polls
`org_member_snapshot_state.status = completed` against real Temporal plus
worker, validating the enqueued run completes inside the 10×5s poll window).
This seam moves install-time member sync onto the real worker path that only
paddock exercises end to end.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| A failed install-time run cannot be retried by redelivery under RejectDuplicate's closed-run rejection | Org member list stays stale until the 24h scheduled run | Agent may decide | Addressed — D2: failure is durably recorded, schedule repairs, reinstall gets a fresh id |
| Id prefix `org_member_sync_` vs the `docs/dev/temporal.md:164-167` letter ("must start with the workflow name in snake_case") | Reviewer rejects the id shape | Agent must check instructions | Addressed — D1 pins option B as the drop-in fallback |
| Temporal dispatch and the `record_dispatch_failed` write both fail | FR-6's durable record is lost for that delivery | Agent may decide | Addressed — D6 error-level capture is the backstop; residual risk accepted |
| Paddock lifecycle suite now depends on worker dispatch latency | e2e flake if the run exceeds the 50s poll window | Agent may decide | Addressed — worker registers the workflow at startup, dispatch is immediate; slow-path run recommended |
| `get_installation_token` has callers in webhooks.rs the pack does not enumerate | Import removal breaks compile, or a dead import survives | Agent may decide | Addressed — decision rule in Proposed Code Changes: remove only reference-free imports; `require_app_auth` import must stay for :2834 |
| Deleting the old integration test outright | Loses the FR-4 non-blocking regression coverage | Agent may decide | Addressed — Test Plan rewrites it instead |
| Personal-account installs enqueue pointless Membership runs | Wasted workflow runs on personal orgs | Agent may decide | Addressed — the `SyncOrgMembers` step guard from `installation_created_sync_steps` is preserved verbatim and already unit-tested |

## Dependencies

- Seam 0004 committed at `d84f2c1b7` on `feat/rl301-ch-005-dispatch-failure-reset`
  provides `record_dispatch_failed`; this seam branches from that branch at
  `b3f81d42e`.
- Worker registration of `OrgMaintenanceWorkflow` on
  `TEMPORAL_TASK_QUEUE_ADMIN` — already shipped in release 2026.05, no action
  required.
