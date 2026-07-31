---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue-only installation member sync"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the installation.created webhook — a user action — now defers membership writes to the worker and can itself write a failed org_member_snapshot_state row on dispatch failure, changing what the database looks like after that action."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from feat/rl301-ch-005-dispatch-failure-reset @ b3f81d42e; PR targets feat/rl301-ch-005-dispatch-failure-reset"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "Second and final CH-005 slice. Slice 1 (seam 0004) shipped record_dispatch_failed with no caller; this seam replaces the inline member sync in the installation.created handler with a Membership-lane OrgMaintenanceWorkflow enqueue and wires the dispatch-failure path to that reset operation, closing issue #341's duplicate-inline-sync and delivery-timeout failure modes."
summary: "The installation.created handler stops syncing org members inline and instead enqueues the worker's Membership-lane OrgMaintenanceWorkflow, durably recording any dispatch failure via record_dispatch_failed."
key_points:
  - "Install-time workflow id is org_member_sync_{org}_install_{installation_id} — distinct from the scheduled id, stable across redeliveries, fresh per reinstall, and correct under the existing RejectDuplicate policy."
  - "Dispatch failure writes a durable failed snapshot row from the API side (FR-6 enqueue window); team import still starts regardless of member-sync outcome (FR-4)."
  - "Verification centers on unit tests of the id/reuse-policy contract plus a real-DB integration test of the dispatch-failure record; no worker files change."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
risk_flags: ["webhook_behavior_change", "temporal_dispatch", "db_state_after_user_action"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - Enqueue-only installation member sync

Front matter above is the skim index. Sections below are the full reviewable
body.

## Human Summary

When a GitHub org installs the app, we currently copy its member list into our
database while GitHub waits for the webhook response. Large orgs blow GitHub's
~10-second budget and redelivered webhooks have run the copy twice at once
(issue #341). After this seam the webhook only queues the same background job
the nightly sync already uses, answers GitHub immediately, and team import
still starts no matter what. If queueing itself fails, we durably record that
failure so the org's sync state is never silently blank.

Tier 3 specifics: the risky change is that a webhook-triggered user action now
writes a `failed` row to `org_member_snapshot_state` when workflow dispatch
fails, and membership rows arrive asynchronously via the worker instead of
inline. The carrying entry is `crates/relay-api/src/routes/webhooks.rs` —
`sync_installation_created_members` rewritten from inline sync to enqueue.
Blast radius: install-time member-sync timing and snapshot-state rows only;
worker `record_failed` semantics, the periodic schedule, and team import
behavior are out of scope. A redelivery after a failed install-time run will
not retry the sync (the duplicate start is absorbed); recovery is the 24h
scheduled run — see Identified Risks.

## Discovery Summary

- `record_dispatch_failed` (seam 0004, commit `d84f2c1b7`) is shipped with
  zero production callers, and its doc comment names this seam as the caller.
- `execute_org_maintenance_workflow` already exists in
  `crates/relay-api/src/temporal.rs` with `WorkflowIdReusePolicy::RejectDuplicate`
  hardcoded inline at :412. `execute_workflow` already maps Temporal
  "workflow already started" to `Ok(WorkflowStart { started: false })`, so
  redelivery dedup needs no new error handling — only a correct workflow id.
- Under the `integration` cargo feature `execute_workflow` compiles to a no-op
  success. Dispatch failure therefore cannot be forced through the full
  handler path in integration builds; this drives the extracted-helper test
  design in Design Decisions.
- The shipped scheduled workflow id `org_member_sync_{org}_scheduled`
  (`crates/relay-worker/src/scheduler.rs:626-637`) does not literally follow
  `docs/dev/temporal.md:164-167` (workflow name is `OrgMaintenanceWorkflow`,
  not `org_member_sync`). The de-facto id family for the Membership lane is
  `org_member_sync_*`.
- Existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  asserts a failure at the installation-token fetch. That fetch is removed by
  this seam, so the test is invalid by design and its rewrite becomes direct
  evidence for the "no inline token fetch" acceptance clause.
- Imports `OrgApiClient` (webhooks.rs:59) and `sync_membership_snapshot`
  (webhooks.rs:71) are referenced only inside
  `sync_installation_created_members` and become removable. `require_app_auth`
  keeps its import: the `member_removed` path calls it at :2834.
- `webhooks_integration_tests.rs` uses only `TestDb::lazy_unreachable_pool()`
  today; the real-DB pattern to adopt is the sibling
  `self_onboarding_integration_tests.rs` (`TestDb::new()` + `test_state(pool)`,
  org seeding via `OrgRepo::upsert_installation_from_webhook`).
- The worker registers `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN`
  since release 2026.05, so the enqueue targets already-deployed machinery.

## Seam Boundary

- **Smallest slice now**: rewrite `sync_installation_created_members` from
  inline sync to Membership-lane workflow enqueue; wire dispatch failure to
  `record_dispatch_failed`; add the workflow-id and reuse-policy contract
  functions plus their tests; update the two documentation surfaces the change
  makes stale. One commit.
- **Checklist coverage**: CH-005 — this is its second and final slice;
  together with seam 0004 it completes the item.
- **Explicit non-scope**: no `crates/relay-worker` files; worker
  `record_failed` / pre-`record_started` retry semantics untouched; the
  scheduled sync and its workflow id untouched; `record_dispatch_failed` SQL
  untouched; team-import path (`start_and_log_installation_team_workflow`)
  untouched; `finish_installation_created_import` control flow untouched.
- **Why this is not smaller**: enqueue without the dispatch-failure record
  violates FR-6's enqueue-window half; the failure record alone was slice 1
  and has no caller; removing the inline sync without the enqueue drops member
  sync entirely. The remaining pieces are one behavior and only cohere
  together.

## Tier Rationale and Gates

- **Tier evidence**: master-plan Approval Tiers — "anything that changes what
  the database looks like after a user action". After a valid
  `installation.created` delivery, membership rows are no longer written
  inline, and `org_member_snapshot_state` gains a `failed` row whenever
  dispatch fails.
- **Gate impact**: plan-reviewer approval plus `/discuss` human plan approval
  before implementation; report-reviewer approval plus `/discuss` human
  approval before the final commit.
- **Risk alignment**: every row in Identified Risks concerns the single
  webhook→enqueue behavior; nothing is bundled, so the seam cannot be split to
  lower the tier.

## Design Decisions

### D1 — Install-time workflow id: `org_member_sync_{org}_install_{installation_id}`

- **Options considered**: (a) suffix with the delivery id; (b) bare
  `org_member_sync_{org}_install`; (c) suffix with the installation id;
  (d) prefix with `org_maintenance_workflow_` per the literal
  `docs/dev/temporal.md` rule.
- **Approach chosen**: (c), built by a pure function (see Proposed Code
  Changes), keeping the `org_member_sync_` family prefix.
- **Rationale**: (a) loses because each redelivery attempt carries a fresh
  `X-GitHub-Delivery` id, so a delivery-id suffix would start one run per
  redelivery — reintroducing exactly the concurrent double sync of issue
  #341. (b) loses because `RejectDuplicate` rejects duplicates against
  closed runs too; uninstall→reinstall assigns a fresh installation id but
  (b)'s id never changes, so a reinstalled org could never get an install-time
  sync again. (c) is stable across redeliveries of one install (dedup) and
  fresh per reinstall (liveness), which is precisely the idempotency boundary
  `docs/dev/temporal.md` asks the id to encode. (d) loses because the shipped
  scheduled id already fixed `org_member_sync_` as the lane's de-facto family;
  a divergent prefix would make the two runs of the same lane un-greppable as
  siblings. The locked CH-005 decision only requires install/scheduled
  distinctness, which the `_install_{installation_id}` vs `_scheduled`
  suffixes provide. The `{org}` segment must render identically to the
  scheduler's `{org}` segment so distinctness rests on the suffix, never on a
  formatting accident.

### D2 — Reuse policy stays `RejectDuplicate`, extracted to a testable function

- **Options considered**: keep `RejectDuplicate`; switch the helper to
  `AllowDuplicate`.
- **Approach chosen**: keep `RejectDuplicate`, hoisted from the inline literal
  at temporal.rs:412 into a pure function so tests can assert it, following
  the `summarize_session_workflow_id_reuse_policy()` precedent in the same
  file.
- **Rationale**: `RejectDuplicate` plus D1's id gives free redelivery dedup —
  the duplicate start maps to `Ok(WorkflowStart { started: false })` via the
  existing `execute_workflow` mapping. `AllowDuplicate` would rerun the sync
  on every post-completion redelivery, and changing
  `execute_org_maintenance_workflow`'s policy would silently change semantics
  for any other caller of that shared helper. The acceptance criterion demands
  tests of the reuse/duplicate-start policy itself; an extracted pure function
  is the only way to assert it without a live Temporal.

### D3 — Duplicate start (`started: false`) is success, not failure

- Only reasonable approach: a prior run with this id — open or closed — owns
  the durable snapshot state (worker `record_started`/`record_failed`/
  `record_completed`), so FR-6 is already satisfied and writing a fresh
  `failed` row via `record_dispatch_failed` would clobber it with a lie.
  The Err arm of dispatch is reserved for real dispatch failures. Consequence
  (no forced resync via manual redelivery) is accepted and surfaced in the
  Human Summary and Identified Risks.

### D4 — Durable record lives in a new helper, not in `record_installation_member_sync_failure`

- **Options considered**: (a) make `record_installation_member_sync_failure`
  async and add the DB write there; (b) a new async helper called from the
  dispatch-Err arm inside `sync_installation_created_members`.
- **Approach chosen**: (b).
- **Rationale**: (a) would repurpose a synchronous, unit-tested log/Sentry
  function (guard `non_blocking_install_member_sync_failure`) into a DB
  writer, changing tested behavior outside this seam's need; it also fires for
  any `Err`, while the durable record must fire only for dispatch failures.
  (b) keeps the existing function and its caller in
  `finish_installation_created_import` byte-identical, and matches
  `record_dispatch_failed`'s doc contract naming "the installation.created
  enqueue path" as its caller.

### D5 — Dispatch-failure DB-error severity: `error`, not `warning`

- Only reasonable approach: `docs/dev/errors.md` reserves error level for
  data-loss paths. If dispatch failed and the `record_dispatch_failed` write
  also fails, no durable trace of the member-sync failure exists — FR-6 is
  breached — so that double-failure is captured at error level. A dispatch
  failure that is successfully recorded stays at warning (state is durable),
  consistent with the existing warn in
  `record_installation_member_sync_failure`.

### D6 — Test seam for the dispatch-failure path: extracted helper + real DB

- **Options considered**: (a) inject a dispatch closure into
  `sync_installation_created_members` so integration tests can force `Err`;
  (b) integration-test the extracted failure-recording helper directly against
  a real DB and leave the trivial Err-arm wiring to review.
- **Approach chosen**: (b).
- **Rationale**: under the `integration` feature `execute_workflow` is a no-op
  success, so (a) requires new injection plumbing whose only consumer is one
  test. (b) tests the substantive new behavior — correct tenant scope, reason
  propagation, and the never-fail swallow contract — against the real
  `org_member_snapshot_state` table, satisfying "not merely that a stubbed
  call happened" together with D1/D2's contract unit tests. The Err→helper
  wiring is a two-line arm any reviewer verifies by reading.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs` (CH-005)

- Add pure function:
  ```rust
  pub fn install_member_sync_workflow_id(org: &str, installation_id: i64) -> String
  ```
  Returns `org_member_sync_{org}_install_{installation_id}`. `org` is the same
  string form the caller places in `OrgMaintenanceWorkflowInput.org_id`, which
  must match the scheduler's `{org}` rendering (D1).
- Extract pure function:
  ```rust
  pub(crate) fn org_maintenance_workflow_reuse_policy() -> WorkflowIdReusePolicy
  ```
  Returns `WorkflowIdReusePolicy::RejectDuplicate`;
  `execute_org_maintenance_workflow` uses it in place of the inline literal at
  :412. No behavior change (D2).
- Unit tests in the existing `mod tests` (see Test Plan).

### `crates/relay-api/src/routes/webhooks.rs` (CH-005)

- `sync_installation_created_members` — signature and the personal-account
  early return (missing `InstallationCreatedSyncStep::SyncOrgMembers`)
  unchanged. Body after the early return is replaced:
  - Delete the `require_app_auth` call, the `get_installation_token` fetch,
    the `OrgApiClient` construction, and the `sync_membership_snapshot` call.
    After this seam the function performs no GitHub HTTP work and no member
    row writes.
  - Build `OrgMaintenanceWorkflowInput { org_id: <ctx.org_id string form>,
    triggered_by: Some("installation_created".to_string()),
    lanes: vec![OrgMaintenanceLane::Membership] }`. `triggered_by` matches the
    `build_import_org_teams_request(.., Some("installation_created"))`
    precedent and is distinct from the scheduler's `"temporal_schedule"`.
    Lanes carry `Membership` only — bundling `Teams` would couple team import
    to member-sync dispatch, which FR-4/acceptance forbid; team import keeps
    its own workflow via the untouched
    `start_and_log_installation_team_workflow`.
  - Dispatch with `execute_org_maintenance_workflow`, workflow id from
    `install_member_sync_workflow_id`, reaching the `AppConfig` the same way
    the team-import start path in this handler already does.
  - Result mapping: `Ok(WorkflowStart { started: true })` → `Ok(())`.
    `Ok(WorkflowStart { started: false })` → `Ok(())` with a duplicate-start
    log at warn or below; no snapshot-state write (D3).
    `Err(e)` → `record_install_member_sync_dispatch_failure(state, ctx,
    &reason).await`, then `Err(reason)` so the existing
    `record_installation_member_sync_failure` warn/Sentry in the caller still
    fires and team import still proceeds (FR-4 path unchanged).
- New helper:
  ```rust
  async fn record_install_member_sync_dispatch_failure(
      state: &AppState,
      ctx: &InstallationCreatedImportContext<'_>,
      reason: &str,
  )
  ```
  Calls `record_dispatch_failed(ctx.scope, pool, reason)` with the `PgPool`
  reached the same way sibling handlers' repo calls in this file reach it.
  Returns `()` always: a `DbError` is captured at error level per D5 and never
  propagates — FR-4 forbids the webhook response depending on this write.
- Remove now-dead imports `use relay_github::org_api::OrgApiClient;` (:59) and
  `use crate::routes::onboarding::sync_membership_snapshot;` (:71). The
  `require_app_auth` import stays for the `member_removed` caller at :2834.
- `finish_installation_created_import`, `installation_created_sync_steps`,
  `record_installation_member_sync_failure`, and `auto_join_installation_sender`
  are not modified. Doc comments on the rewritten function updated per
  `docs/dev/documentation.md`.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs` (CH-005)

- `record_dispatch_failed` doc comment only: replace "(wired by the next
  CH-005 seam)" with the actual caller,
  `record_install_member_sync_dispatch_failure` in
  `crates/relay-api/src/routes/webhooks.rs`. No SQL or signature change, so
  `cargo sqlx prepare` is not triggered per `docs/dev/testing.md`.

### `docs/temporal-workflow-catalog.md` (CH-005)

- `OrgMaintenanceWorkflow` entry: add the install-time trigger alongside the
  scheduled one — both workflow-id shapes
  (`org_member_sync_{org}_scheduled`, `org_member_sync_{org}_install_{installation_id}`),
  the `RejectDuplicate` policy, and the redelivery-dedup consequence.

## Production Deploy Safety

Stacked on PR #402; merges only after #402, in stack order. Deploying the API
change first is safe standalone: the worker has registered
`OrgMaintenanceWorkflow` (all lanes) on `TEMPORAL_TASK_QUEUE_ADMIN` since
release 2026.05, so every enqueue targets an already-registered workflow. No
migration; `record_dispatch_failed` and the `members_removed` column shipped
in the stack (`d84f2c1b7`, `5a1e9d0c3`). Rollback is a plain revert — the
inline path has no successor state to unwind.

## Test Plan

Unit — `crates/relay-api/src/temporal.rs` `mod tests`:

- `install_member_sync_workflow_id_distinct_from_scheduled` — for one org, the
  install id differs from `org_member_sync_{org}_scheduled` (locked CH-005
  decision).
- `install_member_sync_workflow_id_encodes_idempotency_boundary` — same
  `(org, installation_id)` yields the same id (redelivery dedup); a different
  `installation_id` yields a different id (reinstall liveness).
- `org_maintenance_workflow_rejects_closed_duplicates` — asserts the policy is
  `WorkflowIdReusePolicy::RejectDuplicate`, mirroring
  `summarize_session_workflow_allows_closed_retry`. Together these satisfy the
  acceptance clause: the reuse/duplicate-start policy is asserted directly,
  not via a stub.

Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`
(`--features integration`):

- `installation_created_dispatch_failure_records_failed_snapshot_row` — real
  DB (`TestDb::new()` + `test_state(pool)` per the `self_onboarding` pattern),
  org seeded via `OrgRepo::upsert_installation_from_webhook`; call
  `record_install_member_sync_dispatch_failure`; `get_latest` returns a row
  with `status = failed`, `failure_reason` containing the reason,
  `members_synced = 0`, `members_removed = 0` (FR-6 enqueue window).
- Rewrite `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  as `installation_created_enqueues_without_inline_github_and_starts_team_import` —
  keep `test_state_unreachable_app_auth` (unreachable GitHub base URL), call
  the full `finish_installation_created_import(state, ctx, false)`, assert
  `Ok` whose message contains "team import workflow started" and that member
  sync no longer errors. Under the old code the unreachable address failed the
  token fetch; passing now is direct evidence the handler performs no inline
  installation-token fetch or member-list work.

Verification commands:

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` (root
  `AGENTS.md` acceptance gate).
- `cargo doc --no-deps --workspace` (`docs/dev/documentation.md` — three
  functions' doc comments change).
- `cargo sqlx prepare` not required: no SQL string is added or modified.

Slow-path verification: recommended. Run paddock `agent-tests/ftue.test.toml`
(real install flow; asserts only `auto_join_installation_sender` memberships,
which this seam leaves synchronous and untouched — it must stay green) and
`agent-tests/selected-member-invite-lifecycle.test.toml` (polls for
`org_member_snapshot_state.status = completed` against real Temporal + worker;
after this seam that `completed` is produced by the enqueued install-time run,
so it is the end-to-end proof the enqueue reaches the worker).

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| `{org}` renders differently in the install id than in the scheduler's id | Distinctness would rest on a formatting accident and collisions become possible if renderings later converge | Agent may decide | Addressed — D1 pins identical rendering of the shared `{org}` segment; distinctness is carried by the `_install_{installation_id}` vs `_scheduled` suffixes |
| Redelivery after a failed closed install-time run is absorbed (`started: false`) so manual redelivery cannot force a resync | Org stays unsynced until the 24h scheduled run | Agent must confirm with user | Addressed — surfaced in Human Summary for the Tier 3 gate; the failed run left durable state (FR-6) and the schedule recovers within 24h |
| Dispatch fails while a concurrent scheduled run is in progress; `record_dispatch_failed` writes a fresh `failed` row over its state | `get_latest` briefly reports `failed` until the scheduled run's `record_completed` lands | Agent may decide | Addressed — seam 0004's shipped fresh-row semantics, out of scope here; the scheduled run's terminal record supersedes it |
| Old integration test keeps asserting a token-fetch failure that no longer occurs | `--changed` gate fails | Agent may decide | Addressed — rewrite pinned in Test Plan |
| `selected-member-invite-lifecycle` 10×5s poll flakes if the admin queue is slow to run the enqueued workflow | e2e flake misread as regression | Agent may decide | Addressed — suite already runs against real Temporal + worker; slow-path recommendation exists to catch this before commit, and the poll budget is unchanged from today |
| Enqueue no-op under `integration` feature hides a broken Err arm | Dispatch failures silently unrecorded in production | Agent must check instructions | Addressed — D6: helper tested against real DB; the two-line Err-arm wiring is review-verified; contract fns unit-tested without Temporal |

## Dependencies

- Seam 0004 committed on `feat/rl301-ch-005-dispatch-failure-reset`
  (`record_dispatch_failed` at `d84f2c1b7`); this branch starts from that
  branch @ `b3f81d42e`.
- Worker registration of `OrgMaintenanceWorkflow` on
  `TEMPORAL_TASK_QUEUE_ADMIN` (shipped release 2026.05) — already true in all
  environments.
