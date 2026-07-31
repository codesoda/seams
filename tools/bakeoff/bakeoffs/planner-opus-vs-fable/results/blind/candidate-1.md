---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "installation.created enqueues the Membership-lane OrgMaintenanceWorkflow"
tier: 3
tier_rationale: "Tier 3 because the install-time user action now writes an org_member_snapshot_state `failed` row and moves member-sync DB writes out of the request path, matching **Approval Tiers** 'anything that changes what the database looks like after a user action'."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "CH-005 slice 1 (seam 0004) shipped `record_dispatch_failed` with no caller. This seam wires the caller: `installation.created` stops running the member snapshot sync inline inside the webhook request and instead starts the Membership lane of `OrgMaintenanceWorkflow`, so a redelivered delivery cannot run two concurrent syncs for one org and a large-org install cannot exceed GitHub's delivery response budget."
summary: "Replace the inline installation.created member sync with an enqueue of the Membership-lane OrgMaintenanceWorkflow, recording dispatch failure durably via `record_dispatch_failed`."
key_points:
  - "Install-time workflow id is `org_member_sync_{org}_install_{installation_id}` — distinct from the scheduled id and keyed on the installation id so redelivery dedupes and reinstall does not."
  - "`Ok(WorkflowStart { started: false })` is a suppressed duplicate, not a dispatch failure; only `Err` writes the `failed` row."
  - "Policy and id are asserted through pure unit-testable functions because the `integration` feature compiles `execute_workflow` to a no-op."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-api/src/routes/tests/webhooks_tests.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - docs/temporal-workflow-catalog.md
  - agent-tests/ftue.test.toml
risk_flags:
  - workflow_id_reuse_policy
  - durable_failure_state
  - webhook_behavior_change
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - installation.created enqueues the Membership-lane OrgMaintenanceWorkflow

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Installing the GitHub App no longer syncs the org's member list while GitHub
waits for the webhook response; it hands that work to the background worker
that already runs the same sync on a daily schedule. This closes CH-005 and
issue #341, where a redelivered install event ran two member syncs at once for
one org and a large org's install blew past GitHub's ~10s response budget.
Observably, the install response returns faster, member rows appear moments
later instead of instantly, and team import still starts exactly as before.

**Tier 3 detail.** The risky change is that a failure to hand off the work now
writes a durable `org_member_snapshot_state` row with `status = failed` on a
user action, and that the member-sync writes themselves move from the API
request to the worker. It is carried by one entry in Proposed Code Changes:
`crates/relay-api/src/routes/webhooks.rs` →
`enqueue_installation_created_member_sync`. Blast radius: the
`installation.created` path only, plus the shared reuse-policy constant in
`crates/relay-api/src/temporal.rs` extracted without changing its value. Out of
scope: every `relay-worker` file, the `record_started`/`record_failed`
semantics on the worker path, and the periodic schedule.

## Discovery Summary

`record_dispatch_failed` is already in the branch history at commit
`d84f2c1b7` with a doc comment naming this seam as its future caller. No
production caller exists, so this seam creates the first one and must update
that doc comment.

The enqueue machinery is fully in place. `execute_org_maintenance_workflow` in
`crates/relay-api/src/temporal.rs` already starts
`TEMPORAL_WORKFLOW_ORG_MAINTENANCE` on `TEMPORAL_TASK_QUEUE_ADMIN`, and
`relay-worker` has registered `OrgMaintenanceWorkflow` for all lanes on that
queue since release 2026.05. No worker change is needed for the install-time
run to execute.

Two facts constrain how this seam can be tested. First, `execute_workflow`
maps Temporal's "workflow already started" error to
`Ok(WorkflowStart { started: false })`, so a suppressed duplicate is
indistinguishable from success at the `Result` level and must be classified
explicitly. Second, under the `integration` cargo feature `execute_workflow` is
compiled as a no-op returning `Ok(WorkflowStart { started: true })`, so no
integration test can ever observe duplicate suppression or dispatch failure
through the handler. The acceptance bar — assert the reuse/duplicate-start
policy, "not merely that a stubbed call happened" — is therefore only
satisfiable through pure functions asserted in unit tests.

`WorkflowIdReusePolicy::RejectDuplicate` is hardcoded inline at
`temporal.rs:412` and is currently unassertable. The same file already has the
precedent for fixing that: `summarize_session_workflow_id_reuse_policy()` is a
pure extracted fn with unit test `summarize_session_workflow_allows_closed_retry`.

The existing integration test
`installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
asserts that member sync fails at the token-fetch call. This seam deletes the
token fetch, so the test's premise disappears and the test must be rewritten,
not merely kept green.

Surprise worth flagging: `record_dispatch_failed` writes a *fresh* `failed`
row with `members_synced = 0` and `members_removed = 0`. Calling it on a
suppressed duplicate would overwrite the visible state of an org whose sync
had already completed. The duplicate branch must therefore never reach it.

## Seam Boundary

- **Smallest slice now**: one commit that swaps the body of the
  `installation.created` member-sync step from an inline
  `sync_membership_snapshot` run to a Membership-lane `OrgMaintenanceWorkflow`
  start, wires `record_dispatch_failed` to the dispatch-error branch, extracts
  the workflow id and reuse policy as pure functions, and updates the affected
  tests and docs.
- **Checklist coverage**: CH-005. Together with seam 0004 this completes the
  checklist item.
- **Explicit non-scope**: every file under `crates/relay-worker`;
  `record_started`, `record_failed`, and `record_completed` call sites and
  semantics; the worker's pre-`record_started` failure window in
  `src/core/sync_org_members.rs` lines ~40-102, which FR-6 assigns to the
  worker path "as the worker path already does"; the scheduled workflow id and
  its 24h/jitter schedule at `scheduler.rs:626-655`; the duplicate-to-`Ok`
  mapping inside `execute_workflow`; `auto_join_installation_sender`;
  `installation_created_sync_steps` and its personal-account gating;
  `handle_installation_deleted`, `handle_member_removed`, and
  `handle_repository_renamed`.
- **Why this is not smaller**: the id and policy helpers have no caller until
  the handler is rewired, and the handler cannot be rewired without deleting
  the inline sync, or the org would be synced twice per install. Splitting
  leaves either dead code with no behavioral verification or a doubled sync in
  the intermediate commit.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3, category "anything that changes
  what the database looks like after a user action". Installing the app is a
  user action, and after this seam that action can insert an
  `org_member_snapshot_state` row with `status = failed` that no code path
  writes today. The same action also stops writing membership rows
  synchronously, which changes what the database looks like at the moment the
  webhook response is sent.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication. Single commit, so no
  slot list is under approval.
- **Risk alignment**: the matrix below concentrates on one theme — which
  dispatch outcome maps to which durable state, and which workflow id owns
  which idempotency boundary. Nothing unrelated is bundled, so the tier is
  driven by the seam's own change and not by aggregation.

## Design Decisions

### 1. Install-time workflow id

- **Options considered**: (a) `org_member_sync_{org}_install_{installation_id}`;
  (b) `org_member_sync_{org}_install` with no installation id;
  (c) `org_member_sync_{org}_install_{delivery_id}` keyed on
  `ctx.delivery_id`; (d) reuse the scheduled id
  `org_member_sync_{org}_scheduled`.
- **Approach chosen**: (a). The id is built by a pure fn in `temporal.rs` and
  rendered as the scheduled id at `scheduler.rs:626-637` renders `{org}`.
- **Rationale**: (d) is forbidden outright by the locked CH-005 decision — an
  install-time run may never collide with or suppress the periodic run. (c)
  defeats the purpose: GitHub assigns a new `X-GitHub-Delivery` id to every
  redelivery of the same event, so a delivery-keyed id gives each redelivery a
  fresh idempotency boundary and reproduces exactly the concurrent double-sync
  that opened #341. (b) dedupes redeliveries but is wrong across reinstall:
  uninstalling and reinstalling assigns a fresh installation id and must
  produce a fresh sync, yet under `RejectDuplicate` the closed prior run would
  reject it forever. (a) is the only option whose business identifier matches
  the actual idempotency boundary — one install of one app on one org — which
  is what `docs/dev/temporal.md:164-167` asks the id to encode. The
  `org_member_sync_` prefix is inherited from the scheduled sibling rather than
  from the workflow's own snake_case name so the two ids sort and grep together
  and a reviewer can see their distinctness at a glance; deviating from the
  sibling to satisfy the doc's prefix rule would leave the family
  inconsistent for no operational gain.

### 2. Keep `RejectDuplicate`, and extract it as an assertable constant

- **Options considered**: (a) leave `temporal.rs:412` untouched and assert
  nothing about the policy; (b) add a `reuse_policy` parameter to
  `execute_org_maintenance_workflow` so the install-time caller can pass
  `AllowDuplicate`; (c) extract
  `summarize_org_maintenance_workflow_id_reuse_policy()` as a pure fn
  returning the same `RejectDuplicate` value and have `:412` call it.
- **Approach chosen**: (c). The policy value does not change; only its
  addressability does.
- **Rationale**: (a) fails the stated acceptance bar, because with
  `execute_workflow` compiled to a no-op under `integration` the only thing an
  end-to-end test could assert is that a stubbed call happened. (b) would let
  the install-time start use `AllowDuplicate`, which blocks only concurrent
  open runs; a redelivery arriving after the first run closed would then start
  a second full member sync, which is wasted GitHub API budget and a second
  set of membership writes for an install that already synced. `RejectDuplicate`
  rejects a new start whenever any prior run — open or closed — used the same
  id, which is precisely the semantics an install-time, once-per-installation
  sync wants. (c) mirrors the file's own precedent,
  `summarize_session_workflow_id_reuse_policy()` with test
  `summarize_session_workflow_allows_closed_retry`, so the pattern is already
  reviewed.
- **Accepted consequence**: an install-time run that starts and then fails
  cannot be re-enqueued by a redelivery, because its id is closed. The org's
  member sync then waits for the 24h Membership-lane schedule. This is
  acceptable because the failed run's own failure is already durable via the
  worker's `record_failed`, and FR-6 requires durable state, not immediate
  retry.

### 3. `started: false` is a duplicate, not a failure

- **Options considered**: (a) treat any outcome other than
  `Ok(WorkflowStart { started: true })` as a dispatch failure and call
  `record_dispatch_failed`; (b) treat only `Err` as a dispatch failure.
- **Approach chosen**: (b), expressed through a pure classifier so the rule is
  unit-assertable.
- **Rationale**: `record_dispatch_failed` writes a fresh row with
  `status = failed`, `members_synced = 0`, and `members_removed = 0`. Under (a)
  a redelivery of an install whose sync already completed would replace a
  `completed` row with a `failed` one, making an org that is fully synced look
  broken to `get_latest` and to the operator surfaces reading it. `started:
  false` means an equivalent run already exists or already ran, which is the
  dedup working as designed and not a member-sync failure. FR-6's enqueue-window
  guarantee is scoped to "dispatch failed before any run started", which is the
  `Err` branch only.

### 4. Do not branch on `is_replay`

- **Options considered**: (a) skip the enqueue when
  `finish_installation_created_import`'s `is_replay` argument is true;
  (b) enqueue unconditionally and let the workflow id carry deduplication.
- **Approach chosen**: (b).
- **Rationale**: deduplication must hold for GitHub's automatic retries and
  manual dashboard redeliveries alike, and the only mechanism that covers both
  is the workflow id plus `RejectDuplicate`. Adding a second, weaker dedup
  gate in the handler creates two sources of truth for one invariant and hides
  which one is load-bearing when a redelivery is mishandled.

### 5. Rename the member-sync fn

- **Options considered**: (a) keep the name `sync_installation_created_members`;
  (b) rename to `enqueue_installation_created_member_sync`.
- **Approach chosen**: (b), keeping the signature and the
  `Result<(), String>` contract.
- **Rationale**: after this seam the function performs no sync, and
  `docs/dev/documentation.md` requires doc comments on touched functions to be
  accurate after the change; a function named `sync_…` that only enqueues
  invites the next reader to look for inline work that no longer exists. The
  rename is cheap because `finish_installation_created_import` is its only
  caller and the integration suite exercises it through
  `finish_installation_created_import`, not directly.

### 6. Extend the ftue e2e suite

- **Options considered**: (a) leave `agent-tests/ftue.test.toml` untouched;
  (b) add a bounded poll for `org_member_snapshot_state.status = completed`
  after the install flow.
- **Approach chosen**: (b), using the 10×5s poll shape already proven in
  `agent-tests/selected-member-invite-lifecycle.test.toml` lines ~132-165.
- **Rationale**: `ftue.test.toml` lines ~163-206 drive the real
  `installation.created` install flow but assert only memberships produced by
  `auto_join_installation_sender`, which run before any member-sync step.
  Under (a) the entire enqueue could be dead — wrong task queue, wrong lane,
  unregistered id — and every suite in the repo would still pass, because the
  `integration` feature no-ops the start and the unit tests only see pure
  functions. (b) is the only check that the worker actually picks the run up.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

Add two pure functions next to the existing
`summarize_session_workflow_id_reuse_policy()` precedent:

```rust
pub(crate) fn installation_created_member_sync_workflow_id(
    org: &str,
    installation_id: i64,
) -> String; // "org_member_sync_{org}_install_{installation_id}"

pub(crate) fn summarize_org_maintenance_workflow_id_reuse_policy()
    -> WorkflowIdReusePolicy; // RejectDuplicate
```

`org` is the same org identifier `scheduler.rs:626-637` interpolates into
`org_member_sync_{org}_scheduled`; the implementer resolves that rendering from
the scheduler and reuses it verbatim so the two ids stay in one family. The
functions take `&str` and `i64` rather than tenant or repo types so their unit
tests need no fixtures.

Replace the inline `WorkflowIdReusePolicy::RejectDuplicate` literal at `:412`
with a call to `summarize_org_maintenance_workflow_id_reuse_policy()`. The
returned value is identical, so every existing caller of
`execute_org_maintenance_workflow` is behavior-identical. Do not change that
function's signature, its task queue, or the duplicate-to-`Ok` mapping in
`execute_workflow`. Advances CH-005.

### `crates/relay-api/src/routes/webhooks.rs`

Rename `sync_installation_created_members` to
`enqueue_installation_created_member_sync`, signature unchanged:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>;
```

Keep the existing `InstallationCreatedSyncStep::SyncOrgMembers` gate and its
personal-account skip log as the first statement; a personal account must not
dispatch a workflow. Delete from the body: the `require_app_auth(state)` call,
the `get_installation_token` fetch at `:2670-2673`, the
`relay_github::org_api::OrgApiClient` construction, and the inline
`sync_membership_snapshot(...)` run. After this seam the function performs no
network call to GitHub and no membership transaction.

New body contract, in order: build the workflow id with
`installation_created_member_sync_workflow_id`, build the input with
`installation_created_member_sync_input`, call
`execute_org_maintenance_workflow(config, &workflow_id, &input)`, normalize the
outcome to `Result<bool, String>` where the `bool` is `WorkflowStart.started`
and the `String` is the rendered `TemporalError`, then branch on
`classify_member_sync_dispatch`. `Started` returns `Ok(())`. `Duplicate` logs
at info and returns `Ok(())`. `Failed` awaits
`persist_installation_member_sync_dispatch_failure` and then returns
`Err(reason)`.

Add the pure input builder and the pure classifier:

```rust
fn installation_created_member_sync_input(org: &str) -> OrgMaintenanceWorkflowInput;
// org_id: org.to_string(),
// triggered_by: Some("installation_created".to_string()),
// lanes: vec![OrgMaintenanceLane::Membership]

#[derive(Debug, PartialEq, Eq)]
enum MemberSyncDispatch { Started, Duplicate, Failed }

fn classify_member_sync_dispatch(outcome: &Result<bool, String>) -> MemberSyncDispatch;
// Ok(true) => Started, Ok(false) => Duplicate, Err(_) => Failed
```

`triggered_by` is `Some("installation_created")`, matching the value
`start_installation_created_org_teams_workflow` already passes to
`build_import_org_teams_request` and distinct from the scheduler's
`Some("temporal_schedule")`. `lanes` is `[Membership]` only: the Teams lane is
not this seam's business because team import has its own start helper, and
Billing is unrelated.

Add the durable-write wrapper:

```rust
async fn persist_installation_member_sync_dispatch_failure(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    reason: &str,
); // returns ()
```

It calls
`org_member_snapshot_state::record_dispatch_failed(ctx.scope, pool, reason)`.
A `DbError` from that call is swallowed into `tracing::warn!` plus
`relay_errors::capture_message` at warning level, per `docs/dev/errors.md`
reserving error level for data-loss paths. It never returns an error and never
changes the `Err(reason)` the caller returns, so a failed durable write cannot
alter the webhook response. The `AppState` accessors for the `PgPool` and the
`AppConfig` are the ones already used in this file — the pool accessor used by
`handle_installation_deleted` for `OrgRepo::mark_uninstalled`, and the config
accessor used by `start_installation_created_org_teams_workflow` for
`execute_import_org_teams_workflow`. Do not add a new accessor.

Leave `finish_installation_created_import` (`:2601-2652`) structurally
unchanged apart from the renamed call: the empty-`sync_steps` early return, the
`record_installation_member_sync_failure(&member_sync_result, &ctx)` call on
`Err`, the `StartTeamWorkflow` early return, and
`start_and_log_installation_team_workflow` all keep their current order.
Two invariants are load-bearing and must survive review of the diff. First,
`enqueue_installation_created_member_sync`'s `Err` must never become
`finish_installation_created_import`'s `Err`, because FR-4 requires the
`installation.created` response to be success whenever the delivery was
structurally valid. Second, the team-import start must remain reachable on
every dispatch outcome, including `Failed`.

Leave `record_installation_member_sync_failure` (`:2704-2718`) and its guard
`non_blocking_install_member_sync_failure` untouched; its warn-plus-Sentry
behavior is still correct for the enqueue-failure reason, and it performs no DB
write, so it does not double up with `record_dispatch_failed`.

Remove the now-unused imports `use relay_github::org_api::OrgApiClient;`
(`:59`) and `use crate::routes::onboarding::sync_membership_snapshot;` (`:71`);
the pack confirms both are referenced only inside the function being rewritten.
Keep the `require_app_auth` import: the `member_removed` path still calls it at
`:2834`. Advances CH-005.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

Doc-comment change only, no signature or SQL change. Replace
`record_dispatch_failed`'s comment — currently "Caller: the
installation.created enqueue path (wired by the next CH-005 seam)" — with a
statement naming the live caller,
`relay-api`'s `enqueue_installation_created_member_sync`, and the precondition
that it is written only when workflow dispatch returned `Err`. Required by
`docs/dev/documentation.md`, which makes doc comments on touched functions
accurate after the change. Advances CH-005.

### `docs/temporal-workflow-catalog.md`

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add
the install-time trigger: workflow id
`org_member_sync_{org}_install_{installation_id}`, task queue
`TEMPORAL_TASK_QUEUE_ADMIN`, lanes `[Membership]`, `triggered_by`
`installation_created`, reuse policy `RejectDuplicate`, and one line stating
that the install-time id is deliberately distinct from
`org_member_sync_{org}_scheduled` so the two runs never suppress each other.

## Production Deploy Safety

No migration and no SQL change, so there is no schema step to sequence. The
worker already registers `OrgMaintenanceWorkflow` for all lanes on
`TEMPORAL_TASK_QUEUE_ADMIN` as of release 2026.05, so the API may deploy before
or after any worker deploy without an unroutable-task window. Rollback is a
plain revert in either direction: reverting restores the inline sync, and rows
written by `record_dispatch_failed` remain readable by `get_latest` because the
`failed` status and the `members_removed` column both predate this seam.

This seam's PR targets `feat/rl301-ch-005-dispatch-failure-reset` and must not
be retargeted at `main` while PR #402 is open, because
`record_dispatch_failed` only exists on that branch at `d84f2c1b7`; merging
this seam first would leave a call to a symbol that does not exist on `main`.

## Test Plan

Unit tests in `crates/relay-api/src/temporal.rs` `mod tests`, no DB and no
`integration` feature:

- `install_time_member_sync_workflow_id_is_scoped_to_installation` — the id
  equals `org_member_sync_{org}_install_{installation_id}`; two installation
  ids for one org produce different ids; the same org and installation id
  produce a byte-identical id on repeat calls, which is what makes a redelivery
  dedupe.
- `install_time_member_sync_workflow_id_differs_from_scheduled` — for one org,
  the id is not equal to `org_member_sync_{org}_scheduled`. This is the direct
  assertion of the locked CH-005 decision.
- `org_maintenance_workflow_rejects_duplicate_ids` —
  `summarize_org_maintenance_workflow_id_reuse_policy()` returns
  `WorkflowIdReusePolicy::RejectDuplicate`, mirroring
  `summarize_session_workflow_allows_closed_retry`.

Unit tests in `crates/relay-api/src/routes/tests/webhooks_tests.rs`, no DB:

- `duplicate_start_is_not_a_dispatch_failure` — `classify_member_sync_dispatch`
  maps `Ok(false)` to `Duplicate`, so no `failed` row is ever written for a
  suppressed redelivery.
- `dispatch_error_is_a_dispatch_failure` — it maps `Err(_)` to `Failed` and
  `Ok(true)` to `Started`.
- `installation_created_member_sync_input_targets_membership_lane` — the input
  carries `lanes == [OrgMaintenanceLane::Membership]` and
  `triggered_by == Some("installation_created")`.

Integration tests in
`crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`, `integration`
feature:

- Rewrite
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  as `installation_created_enqueues_member_sync_without_contacting_github`. Its
  premise — the member-sync step failing at the token fetch — no longer exists
  because the token fetch is deleted. Keep the unreachable-GitHub-base-URL
  state so the assertion is meaningful: `finish_installation_created_import`
  must return the "team import workflow started" message even though GitHub is
  unreachable, which is only possible if no inline installation-token fetch and
  no member-list call remain on the path. Move it from
  `TestDb::lazy_unreachable_pool()` to the real-DB pattern used by
  `self_onboarding_integration_tests.rs` — `TestDb::new()` plus its
  `test_state(pool)` helper — and assert that `get_latest(scope, pool)` is
  `None` afterwards, proving the successful-dispatch path writes no `failed`
  row.
- Add `installation_created_dispatch_failure_records_failed_snapshot_state` —
  seeds the org with `OrgRepo::upsert_installation_from_webhook`, calls
  `persist_installation_member_sync_dispatch_failure` directly, and asserts
  `get_latest` returns `status = failed` with the reason preserved,
  `members_synced == 0`, and `members_removed == 0`. It is driven directly
  rather than through the handler because the `integration` feature compiles
  `execute_workflow` to a no-op returning `Ok(WorkflowStart { started: true })`,
  so no handler-level call can produce a dispatch error.

Browser e2e:

- Extend `agent-tests/ftue.test.toml` after its existing install-flow section
  (lines ~163-206) with a 10×5s poll for
  `org_member_snapshot_state.status = completed` for the installed org, using
  the poll shape at `agent-tests/selected-member-invite-lifecycle.test.toml`
  lines ~132-165. Existing membership assertions from
  `auto_join_installation_sender` stay unchanged.

Verification, in order:

```
cargo fmt --check
cargo test -p relay-api
cargo test -p relay-api --features integration
RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed
cargo doc --no-deps --workspace
git diff --check
```

`RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` is the root
`AGENTS.md` acceptance gate. `cargo doc --no-deps --workspace` covers the
`docs/dev/documentation.md` requirement for the two edited doc comments. This
seam adds no SQL and no new runtime `sqlx::query` string, so the
`docs/dev/testing.md` prepare step is not triggered; run
`cargo sqlx prepare --workspace -- --tests --features integration` once anyway
and treat any non-empty `.sqlx` diff as a defect in this plan's premise rather
than a file to commit.

Slow-path verification is recommended and required before the final commit:
run `ftue.test.toml` from `agent-tests/` with the repo's standard paddock
invocation. It is the only check that exercises a real install against real
Temporal and a real worker, and the seam's entire value depends on the worker
picking up the enqueued run. Cite the run id and report path in the seam
report.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Install-time id collides with `org_member_sync_{org}_scheduled` | The install run suppresses that day's scheduled sync, or the schedule suppresses the install sync; violates the locked CH-005 decision | Agent must check instructions | Addressed — distinct `_install_{installation_id}` suffix, asserted by `install_time_member_sync_workflow_id_differs_from_scheduled` |
| Workflow id keyed on `delivery_id` instead of installation id | Every GitHub redelivery gets a fresh id and starts a concurrent sync, reproducing #341 | Agent must check instructions | Addressed — Design Decision 1 pins the installation id; repeat-call identity asserted in unit test |
| `record_dispatch_failed` called on `started: false` | A completed org's snapshot state is overwritten with `failed`, `members_synced = 0` | Agent must check instructions | Addressed — `classify_member_sync_dispatch` maps `Ok(false)` to `Duplicate`, asserted by `duplicate_start_is_not_a_dispatch_failure` |
| Install-time run fails after starting; redelivery is rejected by `RejectDuplicate` | That org's members are not resynced until the 24h Membership schedule fires | Agent must confirm with user | Addressed — accepted in Design Decision 2; the failed run is durable via the worker's `record_failed` and the schedule is the backstop |
| Dispatch `Err` propagated out of `finish_installation_created_import` | GitHub sees a failed delivery for a structurally valid one, violating FR-4 | Agent must check instructions | Addressed — the `Err` is consumed by `record_installation_member_sync_failure`; control flow of `:2601-2652` is unchanged |
| `record_dispatch_failed` itself fails because the DB is unreachable | The enqueue window leaves no durable state, weakening FR-6 | Agent may decide | Addressed — warn plus `capture_message`; when the DB is unreachable no durable write of any kind is possible, and the webhook response still succeeds |
| Enqueue is dead in production — wrong queue, wrong lane, or unregistered id — while all cargo suites pass | Member sync silently never runs after install; nothing in CI catches it | Agent must check instructions | Addressed — `ftue.test.toml` poll for `status = completed` against real Temporal and worker |
| Personal-account install dispatches a workflow | Pointless run for an account with no org members | Agent may decide | Addressed — the `InstallationCreatedSyncStep::SyncOrgMembers` gate is kept as the first statement; `installation_created_sync_steps` already has unit tests |
| ftue e2e flakes because the workflow has not completed within 50s | False failures block the Tier 3 gate | Agent may decide | Addressed — same 10×5s bound already in production use in `selected-member-invite-lifecycle.test.toml` |

## Dependencies

- Seam 0004 must be in this branch's history: `record_dispatch_failed` exists
  only at `d84f2c1b7` on `feat/rl301-ch-005-dispatch-failure-reset`.
- Branch from `feat/rl301-ch-005-dispatch-failure-reset` at `b3f81d42e`; PR
  targets that branch while PR #402 is open.
- The `members_removed` column from CH-003 (`5a1e9d0c3`) must be present, which
  it is via the same stack.
