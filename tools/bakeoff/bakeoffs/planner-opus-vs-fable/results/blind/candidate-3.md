---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "installation.created enqueues Membership-lane OrgMaintenanceWorkflow"
tier: 3
tier_rationale: "Tier 3 because a failed dispatch writes a new `failed` row to `org_member_snapshot_state` after a user action, per **Approval Tiers**."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "stacked_prs"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "CH-005 slice 1 shipped `record_dispatch_failed` with no caller. This seam supplies the caller: the `installation.created` handler stops running member sync inline inside GitHub's delivery response window and instead starts the Membership-lane `OrgMaintenanceWorkflow`, closing the FR-6 enqueue window and the #341 duplicate-delivery race."
summary: "Replace the inline `installation.created` member sync with a Membership-lane `OrgMaintenanceWorkflow` start whose failure is recorded via `record_dispatch_failed`."
key_points:
  - "Install-time workflow id is `org_member_sync_{org_id}_install_{installation_id}`; the installation id is what keeps `RejectDuplicate` from permanently suppressing member sync after a reinstall."
  - "Duplicate start returns `Ok(WorkflowStart { started: false })` and is a success — no `failed` row, team import still runs."
  - "The `integration` feature compiles `execute_workflow` to a no-op success, so reuse policy and id shape are pinned by pure unit tests, not by integration stubs."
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
  - temporal_workflow_id_collision
  - durable_failure_state_write
  - webhook_behavior_change
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - installation.created enqueues Membership-lane OrgMaintenanceWorkflow

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

When someone installs the GitHub App on an organization, relay no longer walks
the org's member list while GitHub waits for the webhook response; it hands the
work to the background worker and answers immediately. If relay cannot hand the
work off, it writes a durable "member sync failed" record so the failure is
visible instead of silent. Team import starts either way, exactly as it does
today. This finishes CH-005 by giving the `record_dispatch_failed` operation
shipped in seam 0004 its production caller, and it closes issue #341, where a
redelivered install webhook ran two member syncs at once and a large org blew
past GitHub's ~10s response budget. Operators see install-time member sync
appear in Temporal as a run they can inspect and retry; end users see nothing
new.

**Tier 3 detail.** The risky change is a new database write on a user action:
when workflow dispatch fails, `record_dispatch_failed` inserts a fresh
`org_member_snapshot_state` row with `status = failed`, `members_synced = 0`,
`members_removed = 0`. It is carried by one Proposed Code Changes entry —
`crates/relay-api/src/routes/webhooks.rs`, new
`record_install_member_sync_dispatch_failure`. Blast radius: the
`installation.created` path only. Stored data changes only in
`org_member_snapshot_state`, and only on the dispatch-failure branch. No
migration, no schema change, no change to the worker's own `record_started` /
`record_failed` / `record_completed` behavior, and no change to any other
webhook handler in the file.

## Discovery Summary

- Seam 0004 shipped `record_dispatch_failed` at commit `d84f2c1b7` with a doc
  comment that names this seam as its caller and no production caller. That
  doc comment becomes false the moment this seam lands, so it is in scope.
- `record_installation_member_sync_failure` (webhooks.rs:2704-2718) is
  synchronous, performs no DB write, and returns `()`. It cannot carry FR-6's
  durable guarantee without changing its signature and invalidating its
  existing unit tests on `non_blocking_install_member_sync_failure`.
- `execute_org_maintenance_workflow` already exists in
  `crates/relay-api/src/temporal.rs` and already targets
  `TEMPORAL_TASK_QUEUE_ADMIN`, the queue the worker binary registers
  `OrgMaintenanceWorkflow` on since release 2026.05. No new Temporal plumbing
  is needed — only a workflow id and an input.
- `WorkflowIdReusePolicy::RejectDuplicate` is hardcoded inline at temporal.rs:412
  and rejects a start when any prior run with that id exists, open **or**
  closed. This makes the workflow id's business identifiers load-bearing:
  anything the id omits is permanently deduplicated.
- `execute_workflow` maps "workflow already started" to
  `Ok(WorkflowStart { started: false })`. A duplicate start is therefore not an
  error and must not reach the failure branch.
- Under `--features integration`, `execute_workflow` is compiled as a no-op
  returning `Ok(WorkflowStart { started: true })` without contacting Temporal.
  The integration suite consequently cannot observe reuse-policy behavior and
  cannot produce a dispatch `Err`. This shapes the whole test plan and is the
  reason the acceptance criterion ("not merely that a stubbed call happened")
  is met with pure unit tests plus a directly-called recorder.
- The scheduled Membership run uses workflow id `org_member_sync_{org}_scheduled`
  (scheduler.rs:626-637), which does not begin with `org_maintenance_workflow`.
  The shipped id therefore already diverges from `docs/dev/temporal.md:164-167`.
  This seam must choose between matching the shipped sibling and matching the
  documented rule; see Design Decisions.
- `use relay_github::org_api::OrgApiClient;` (webhooks.rs:59) and
  `use crate::routes::onboarding::sync_membership_snapshot;` (webhooks.rs:71)
  are referenced only inside the function this seam replaces, so both imports
  become unused. `require_app_auth` has a second caller at :2834 on the
  `member_removed` path and stays.
- `webhooks_integration_tests.rs` today uses `TestDb::lazy_unreachable_pool()`
  only. The real-DB pattern this seam needs already exists in the sibling suite
  `self_onboarding_integration_tests.rs` (`TestDb::new()` plus `test_state(pool)`).
- `agent-tests/ftue.test.toml:163-206` drives the real install flow but never
  reads `org_member_snapshot_state`; the polling pattern this seam reuses lives
  in `agent-tests/selected-member-invite-lifecycle.test.toml:132-165`.

## Seam Boundary

- **Smallest slice now**: one commit that (1) replaces
  `sync_installation_created_members` with an enqueue-only
  `enqueue_installation_created_member_sync`, (2) adds the pure workflow-id
  builder and reuse-policy accessor in `temporal.rs`, (3) records dispatch
  failure through `record_dispatch_failed`, (4) updates the stale
  `record_dispatch_failed` doc comment and the workflow catalog, and (5) adds
  the unit, integration, and paddock assertions listed in Test Plan.
- **Checklist coverage**: CH-005. With seam 0004 this completes the item.
- **Explicit non-scope**: `crates/relay-worker/**` — no worker file is touched,
  and `record_failed` / `record_started` / `record_completed` semantics are
  unchanged; the scheduled workflow id in scheduler.rs:626-637; the body of
  `record_dispatch_failed`; the `execute_workflow` duplicate-to-`Ok` mapping;
  the worker's pre-`record_started` failure window
  (`crates/relay-worker/src/core/sync_org_members.rs` lines ~40-102), which
  FR-6 assigns to the worker path; `auto_join_installation_sender`;
  `installation_created_sync_steps`; the team-import start path; the other
  handlers in webhooks.rs.
- **Why this is not smaller**: the inline sync cannot be deleted before the
  enqueue exists without leaving `installation.created` with no member sync at
  all, and the enqueue cannot be added before the deletion without running both
  paths for one delivery. Landing the `temporal.rs` helpers as a separate
  earlier commit does not work either: until webhooks.rs calls them they are
  referenced only from `#[cfg(test)] mod tests`, which is a `dead_code` warning
  on the non-test build. The seam therefore declares no `commit_slots`.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3, "anything that changes what the
  database looks like after a user action". Installing the GitHub App is a user
  action; on the dispatch-failure branch this seam causes a new
  `org_member_snapshot_state` row with `status = failed`. The seam is also a
  webhook behavior change on a delivery path GitHub retries.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation begins; after implementation, report-reviewer approval
  plus a `/discuss` human approval before the final commit and any push or PR.
  Verification is required including the flow-boundary paddock run, per
  **Verification Policy**.
- **Risk alignment**: every row in Identified Risks is one of two concerns —
  the identity of the install-time run, and the durability of its failure.
  Both are CH-005's subject, so the tier is not inflated by bundling. Nothing
  in the seam would drop to Tier 2 if removed.

## Design Decisions

### D1 — What business identifiers go into the install-time workflow id

**Options considered.**

1. `org` only, e.g. `org_member_sync_{org_id}_install`.
2. `org` + `delivery_id`.
3. `org` + `installation_id`.

**Approach chosen.** Option 3:
`org_member_sync_{org_id}_install_{installation_id}`.

**Rationale.** Option 1 is unsafe under `RejectDuplicate`, which rejects a start
when a prior run with that id exists even after it closed. The first install for
an org would consume the id forever; a later uninstall-and-reinstall would get
`Ok(WorkflowStart { started: false })` and silently never sync members again.
Option 2 defeats the fix: GitHub issues a new `X-GitHub-Delivery` id on every
retry and manual redelivery, so a delivery-keyed id makes each redelivery a
distinct run — precisely the concurrent double sync that opened #341. Option 3
is stable across redeliveries of one install, because the payload's
`installation.id` is identical on every attempt, and fresh across reinstalls,
because reinstalling assigns a new installation id. Those are exactly the two
behaviors CH-005 needs.

### D2 — Prefix of the install-time workflow id

**Options considered.**

1. `org_maintenance_workflow_{org_id}_install_{installation_id}`, matching
   `docs/dev/temporal.md:164-167` ("Workflow IDs must start with the workflow
   name in snake_case").
2. `org_member_sync_{org_id}_install_{installation_id}`, matching the shipped
   scheduled id `org_member_sync_{org}_scheduled`.

**Approach chosen.** Option 2.

**Rationale.** Option 1 satisfies the documented rule literally but would give
the same lane of the same workflow two unrelated id namespaces, because the
scheduled id in scheduler.rs:626-637 is already `org_member_sync_`-prefixed and
this seam may not touch worker files. An operator listing Temporal runs for an
org would then have to know both prefixes to see all Membership-lane runs.
Option 2 keeps one namespace and still satisfies the rule's stated purpose —
"the business identifiers that give the run its idempotency boundary" — with
`{org_id}` and `{installation_id}`. The deviation from the prefix half of the
rule is deliberate, is inherited rather than introduced, and is recorded in the
risk matrix. Realigning both ids onto the documented prefix requires a worker
change and belongs to a later seam.

### D3 — Which org identifier goes in the id

**Options considered.** `ctx.account_login` versus `ctx.org_id`.

**Approach chosen.** `ctx.org_id`.

**Rationale.** An idempotency key may not contain a mutable value. GitHub org
logins are renameable, and the same file already carries a handler for GitHub
renaming things underneath us (`handle_repository_renamed`, :2903-2930). A
rename between two deliveries would produce two ids for one org and reopen the
duplicate-run bug D1 closes. `org_id` is relay's own identifier and is also the
value that fills `OrgMaintenanceWorkflowInput.org_id`, which lets the plan pin
the invariant in D6.

### D4 — Where the durable dispatch-failure write lives

**Options considered.**

1. Make `record_installation_member_sync_failure` async and add the
   `record_dispatch_failed` call inside it.
2. Call `record_dispatch_failed` from the enqueue function's `Err` branch,
   through a small async recorder, and leave
   `record_installation_member_sync_failure` untouched.

**Approach chosen.** Option 2.

**Rationale.** `record_installation_member_sync_failure` is the observability
step: guard function, `tracing::warn!`, `capture_message`, no DB write, and it
is reached from a `&Result<(), String>` after the fact. Option 1 would change
its signature, force its unit-tested guard
(`non_blocking_install_member_sync_failure`) into an async call path, and merge
two reasons to change into one function. Option 2 puts the write where the
`TemporalError` is actually in hand, keeps the existing warn/Sentry step and its
tests byte-identical, and — see Test Plan — yields a function an integration
test can call directly against a real pool, which is the only way to assert the
row given that `--features integration` stubs `execute_workflow` to success.

### D5 — Treatment of a duplicate start

**Options considered.** Treat `Ok(WorkflowStart { started: false })` as a
failure worth a `failed` row, or treat it as success.

**Approach chosen.** Success: log it, return `Ok(())`, write nothing.

**Rationale.** `started: false` means a run with that id already exists, which
under D1's id means member sync for this exact installation was already
dispatched. FR-6 requires durable state when member sync *fails*; a deduplicated
redelivery did not fail. Writing a `failed` row there would invert the fix,
turning every GitHub redelivery — a routine, expected event — into a fresh
`failed` row that overwrites real state. The distinction is only observable
against real Temporal, so it is asserted in the paddock layer, not the
integration layer.

### D6 — Whether the enqueue path branches on `is_replay`

**Approach chosen.** It does not. `finish_installation_created_import` keeps
its `is_replay` parameter and its current handling of it; the enqueue step adds
no branch on it.

**Rationale.** Only reasonable approach: redelivery deduplication is now the
workflow id's job under D1 plus `RejectDuplicate`, and that mechanism covers
GitHub's automatic retries and dashboard redeliveries uniformly. A second,
parameter-driven suppression path would be a same-purpose mechanism with
different coverage, and the two would drift.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs`

Add two pure functions, following the precedent of
`summarize_session_workflow_id_reuse_policy()` in this file — extracted so the
policy is assertable without Temporal:

```rust
pub(crate) fn install_time_org_member_sync_workflow_id(
    org_id: &str,
    installation_id: i64,
) -> String; // "org_member_sync_{org_id}_install_{installation_id}"

pub(crate) fn org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy;
```

`execute_org_maintenance_workflow` calls
`org_maintenance_workflow_id_reuse_policy()` in place of the literal at :412.
The returned value stays `WorkflowIdReusePolicy::RejectDuplicate`, so no
existing caller's behavior changes; the extraction exists so the acceptance
criterion can be met by a unit test rather than a stub observation. Signature of
`execute_org_maintenance_workflow` is unchanged. Task queue stays
`TEMPORAL_TASK_QUEUE_ADMIN`; `TEMPORAL_TASK_QUEUE_DEFAULT` is not used here.

Invariants to hold:

- Every install-time id ends in `_install_{i64}`; every scheduled id ends in
  `_scheduled`. The two families cannot collide for any org identifier value.
  This is the locked CH-005 decision, expressed as a string-shape invariant.
- The id is a pure function of `(org_id, installation_id)`. It reads no clock,
  no delivery id, and no random source.

### `crates/relay-api/src/routes/webhooks.rs`

Replace `sync_installation_created_members` with:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>;
```

The signature deliberately mirrors the function it replaces so
`finish_installation_created_import` (:2601-2652) changes at exactly one call
site, keeps the `member_sync_result` binding and its `Result<(), String>` type,
and keeps its existing statement order: member-sync step, then
`record_installation_member_sync_failure(&member_sync_result, &ctx)` on `Err`,
then the `StartTeamWorkflow` early return, then
`start_and_log_installation_team_workflow`. Nothing else in
`finish_installation_created_import` changes, which is what preserves FR-4 and
the "team import must still start" acceptance clause.

Behavior of the new function, in order:

1. If `sync_steps` lacks `InstallationCreatedSyncStep::SyncOrgMembers`, keep
   today's personal-account skip log and return `Ok(())`. No workflow start, no
   row written.
2. Build one `org_id: String` from `ctx.org_id` and use that single binding both
   for `install_time_org_member_sync_workflow_id` and for
   `OrgMaintenanceWorkflowInput.org_id`, so the id and the input can never
   disagree about which org the run is for.
3. Build the input as
   `OrgMaintenanceWorkflowInput { org_id, triggered_by: Some("installation_created"), lanes: vec![OrgMaintenanceLane::Membership] }`.
   `triggered_by` matches the value
   `start_installation_created_org_teams_workflow` already passes to
   `build_import_org_teams_request`, and is distinct from the schedule's
   `Some("temporal_schedule")`. Lanes is Membership only: Teams is started
   separately by the existing team-import path, and bundling it would couple
   the two outcomes the acceptance criterion requires to stay independent.
4. Call `execute_org_maintenance_workflow(config, &workflow_id, &input)`,
   taking `config: &AppConfig` from `AppState` the same way
   `start_installation_created_org_teams_workflow` does for
   `execute_import_org_teams_workflow`.
5. `Ok(WorkflowStart { started: true })` → `tracing::info!` and `Ok(())`.
6. `Ok(WorkflowStart { started: false })` → `tracing::info!` naming the reused
   workflow id, and `Ok(())`. No `failed` row (D5).
7. `Err(TemporalError)` → build one `reason` string, call
   `record_install_member_sync_dispatch_failure`, then return `Err(reason)`
   with the same string. The same text therefore lands in the DB row, the
   `tracing::warn!`, and the Sentry message, so an operator reading any one of
   them sees the others' content.

Add the recorder:

```rust
async fn record_install_member_sync_dispatch_failure(
    ctx: &InstallationCreatedImportContext<'_>,
    pool: &PgPool,
    reason: &str,
); // infallible to the caller
```

It calls
`org_member_snapshot_state::record_dispatch_failed(ctx.scope, pool, reason)`.
The pool comes from `AppState` the same way `handle_installation_deleted`
obtains one for `OrgRepo::mark_uninstalled`. A `DbError` from
`record_dispatch_failed` is swallowed after `tracing::warn!` plus
`relay_errors::capture_message` at the default warning level: per
`docs/dev/errors.md` error level is reserved for data-loss paths, and per FR-4
the webhook response must be success whenever the delivery was structurally
valid, so this branch may not propagate. The dispatch `Err` is still returned to
the caller in step 7, so team import still runs.

Deletions, required by the acceptance clause that the handler performs no
inline installation-token fetch or member-list/member-tx work:

- the `require_app_auth(state)` call in the replaced function, the
  `get_installation_token` call at :2670-2673, the
  `relay_github::org_api::OrgApiClient` construction, and the
  `sync_membership_snapshot(...)` call;
- the imports at webhooks.rs:59 and webhooks.rs:71, which have no other
  referent once the above are gone. The `require_app_auth` import stays: the
  `member_removed` path calls it at :2834.

No pre-flight app-auth check replaces the deleted one. The worker's Membership
core performs the app-auth presence check and installation-token fetch itself
(`crates/relay-worker/src/core/sync_org_members.rs`, lines ~40-102), and
duplicating it here would restore part of the latency this seam removes.

Doc comments on every touched function must describe the new behavior, per
`docs/dev/documentation.md`.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs`

Doc-comment change only, no code change. `record_dispatch_failed`'s comment
currently reads in full: *"Caller: the installation.created enqueue path (wired
by the next CH-005 seam)."* That becomes false when this seam lands. Replace it
with a statement of the shipped caller — `enqueue_installation_created_member_sync`
in `crates/relay-api/src/routes/webhooks.rs` — and of the condition, which is
Temporal dispatch failure before any run started. Add no SQL and change no
query string, so the `.sqlx` check below must show a zero diff.

### `docs/temporal-workflow-catalog.md`

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add the
install-time trigger: id shape `org_member_sync_{org_id}_install_{installation_id}`,
`triggered_by: "installation_created"`, `lanes: [Membership]`, task queue
`TEMPORAL_TASK_QUEUE_ADMIN`, reuse policy `RejectDuplicate`, and the one-line
consequence that a redelivered `installation.created` reuses the id rather than
starting a second run.

## Production Deploy Safety

No migration and no schema change; `members_removed` already exists from CH-003
(`5a1e9d0c3`, in this stack). No worker deploy ordering constraint: the worker
binary has registered `OrgMaintenanceWorkflow` on `TEMPORAL_TASK_QUEUE_ADMIN`
since release 2026.05, so an API-only deploy has a consumer waiting. Rollback is
a plain revert of this commit — it restores the inline sync, and any run already
started keeps running on the worker and reaches `record_completed` or
`record_failed` on its own. Per **Branching Strategy** nothing here reaches
`main` directly: this branch cuts from `feat/rl301-ch-005-dispatch-failure-reset`
@ `b3f81d42e` and its PR targets that branch, so seam 0004 and this seam land
together or not at all — which matters, because 0004's `record_dispatch_failed`
is dead code without this seam and this seam does not compile without it.

## Test Plan

### Unit — `crates/relay-api/src/temporal.rs` `mod tests`

No DB, no Temporal. These are the tests that satisfy "assert the workflow-id
reuse/duplicate-start policy, not merely that a stubbed call happened", because
`--features integration` compiles `execute_workflow` into a no-op success and
can never observe the policy.

- `org_maintenance_workflow_rejects_closed_duplicates` — asserts
  `org_maintenance_workflow_id_reuse_policy()` is
  `WorkflowIdReusePolicy::RejectDuplicate`, mirroring
  `summarize_session_workflow_allows_closed_retry`. Expected: passes, and fails
  loudly if someone relaxes the policy to `AllowDuplicate`, which would let a
  redelivery start a second concurrent run while the first is open.
- `install_time_workflow_id_never_collides_with_scheduled` — for one org,
  asserts the built id differs from `org_member_sync_{org}_scheduled` and ends
  in `_install_{installation_id}`. Expected: passes. This is the locked CH-005
  decision.
- `install_time_workflow_id_is_stable_across_redeliveries` — same `org_id` and
  same `installation_id` produce byte-identical ids. Expected: passes; this is
  the #341 deduplication property.
- `install_time_workflow_id_varies_by_installation` — same `org_id`, two
  different `installation_id` values, different ids. Expected: passes; this is
  what stops `RejectDuplicate` from permanently suppressing member sync after a
  reinstall.

### Unit — `crates/relay-api/src/routes/tests/webhooks_tests.rs`

- Existing `installation_created_sync_steps` and
  `non_blocking_install_member_sync_failure` tests are expected to pass
  unmodified. If either needs an edit, the seam has changed something it
  declared out of scope and the implementer stops and reports.

### Integration — `crates/relay-api/src/routes/tests/webhooks_integration_tests.rs` (`--features integration`)

- `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  — must be reworked, not deleted. Its current failure mode is the token fetch
  against an unreachable GitHub base URL, and this seam removes that fetch.
  Keep `test_state_unreachable_app_auth` and keep asserting that the "team
  import workflow started" message appears; the point of the test is now that
  the whole `finish_installation_created_import` path completes with GitHub
  unreachable, which is only possible if no installation-token fetch and no
  member-list call remain on the path. Rename it to state that.
- `install_dispatch_failure_records_failed_snapshot_state` — new, using
  `TestDb::new()` and the `test_state(pool)` real-DB pattern from the sibling
  suite `self_onboarding_integration_tests.rs`; seed the org with
  `OrgRepo::upsert_installation_from_webhook`. Calls
  `record_install_member_sync_dispatch_failure` directly with a known reason,
  then asserts via `get_latest` that the row exists with `status = failed`,
  `failure_reason` containing that reason, `members_synced = 0`, and
  `members_removed = 0`. Called directly because `execute_workflow` under this
  feature cannot return `Err`, so there is no way to reach the branch through
  the handler — that limitation is why D4 extracted the recorder.
- `installation_created_enqueue_writes_no_failure_row_on_success` — new, same
  real-DB pattern. Runs `finish_installation_created_import(state, ctx, false)`
  for an org install and asserts `get_latest` returns `None`. Under this feature
  dispatch is a stubbed success, so any row here means the success path is
  writing failure state.
- `installation_created_personal_account_writes_no_failure_row` — new, same
  pattern, with a payload whose `installation_created_sync_steps` omits
  `SyncOrgMembers`; asserts `get_latest` returns `None` and the team-import
  message still appears.

### Browser e2e (paddock)

- `agent-tests/ftue.test.toml` — this seam makes the real install flow produce
  an `org_member_snapshot_state` transition it never produced before, so the
  suite gains an assertion, per **Verification Policy**. Reuse the 10×5s poll
  pattern from `agent-tests/selected-member-invite-lifecycle.test.toml:132-165`.
  Decision rule for the implementer, because the pack does not settle the
  fixture's account type: if the suite's install target is an org install, poll
  for `org_member_snapshot_state.status = completed`; if it installs on a
  personal account, `SyncOrgMembers` is absent and the correct assertion is that
  no `org_member_snapshot_state` row is ever created. Determine which by reading
  the fixture at lines ~163-206. Do not change the fixture, and do not touch the
  existing `auto_join_installation_sender` membership assertions.
- `agent-tests/selected-member-invite-lifecycle.test.toml` — unchanged, expected
  to stay green. It is the only place the real reuse policy is exercised against
  real Temporal and a real worker.

### Verification commands

```
cargo fmt --check
RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed
cargo sqlx prepare --workspace -- --tests --features integration
cargo doc --no-deps --workspace
git diff --check
```

`RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` is the acceptance
gate from root `AGENTS.md`. The `cargo sqlx prepare` run must produce a **zero**
`.sqlx` diff, per `docs/dev/testing.md:177-190`; a non-zero diff means the seam
added or altered a runtime `sqlx::query` string, which it is not supposed to do.
`cargo doc --no-deps --workspace` covers the doc-accuracy requirement in
`docs/dev/documentation.md` for the touched functions and the rewritten
`record_dispatch_failed` comment.

### Slow-path recommendation

Recommended, and required by **Verification Policy** for Tier 3: run the two
paddock suites above from `agent-tests/`. The reason is specific rather than
ceremonial — every mechanism this seam turns on (the reuse policy, the
duplicate-start outcome, the fact that a real worker picks the run off
`TEMPORAL_TASK_QUEUE_ADMIN`) is invisible to `--features integration`, which
stubs `execute_workflow` to unconditional success. Do not run it before plan
approval.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Workflow id omits `installation_id` | Under `RejectDuplicate` the id is consumed by the first install forever; every later reinstall gets `started: false` and never syncs members, silently | Agent must check instructions | Addressed — D1, plus `install_time_workflow_id_varies_by_installation` |
| Workflow id includes `delivery_id` | Each GitHub redelivery starts a distinct run, reproducing the concurrent double sync in #341 | Agent must check instructions | Addressed — D1, plus `install_time_workflow_id_is_stable_across_redeliveries` |
| Install-time id collides with `org_member_sync_{org}_scheduled` | One run suppresses the other, violating the locked CH-005 decision | Agent must check instructions | Addressed — `_install_{i64}` vs `_scheduled` suffix invariant, plus `install_time_workflow_id_never_collides_with_scheduled` |
| Install-time id keeps the `org_member_sync_` prefix rather than the workflow name | Deviates from `docs/dev/temporal.md:164-167`; a future reader may not find install runs by workflow name | Agent must check instructions | Addressed — D2; deviation inherited from scheduler.rs:626-637, documented in `docs/temporal-workflow-catalog.md`, realignment needs a worker change |
| `started: false` treated as a failure | Every routine GitHub redelivery writes a fresh `failed` row over real state, inverting FR-6 | Agent may decide | Addressed — D5, asserted at the paddock layer |
| `record_dispatch_failed` writes a fresh `failed` row while a scheduled run is mid-flight | `get_latest` reports `failed` with zeroed counters while a live run is working; a poller could read the wrong state | Agent may decide | Addressed — accepted; the window is one dispatch attempt, the in-flight run's own `record_completed`/`record_failed` reconciles it, and changing 0004's shipped semantics is out of scope |
| Dispatch-failure branch left untested because `--features integration` stubs `execute_workflow` to `Ok` | An untested write path on a Tier 3 surface | Agent must check instructions | Addressed — D4 extracts `record_install_member_sync_dispatch_failure`, tested directly against a real pool |
| `record_dispatch_failed` itself returns `DbError` | Nothing durable records the failure and, if propagated, the webhook response could fail | Agent may decide | Addressed — swallowed after warn plus warning-level `capture_message`; FR-4 forbids failing the response |
| Imports at webhooks.rs:59 and :71 left in place, or `require_app_auth` removed | Unused-import warnings, or a broken `member_removed` path at :2834 | Agent may decide | Addressed — explicit deletion list; `cargo fmt --check` plus the build catch both |
| ftue fixture turns out to be a personal-account install | A `completed` poll would hang its full 10×5s and fail the suite for the wrong reason | Agent must check instructions | Addressed — decision rule in Test Plan selects the assertion from the fixture's account type |
| Worker failures before `record_started` still leave no durable row | An install-time run can fail on the worker with no `org_member_snapshot_state` evidence | Agent must check instructions | Out of scope — FR-6 assigns this seam only the enqueue window; the worker path keeps recording "as the worker path already does" |

## Dependencies

- Seam 0004 committed at `d84f2c1b7`, providing `record_dispatch_failed`.
  This seam is its only caller and does not compile without it.
- Branch cut from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`
  (current HEAD), PR #402's branch.
- CH-003's `members_removed` column (`5a1e9d0c3`), already in the stack and
  asserted by the new integration tests.
- The worker binary's registration of `OrgMaintenanceWorkflow` on
  `TEMPORAL_TASK_QUEUE_ADMIN`, shipped in release 2026.05. Without a registered
  consumer the enqueue succeeds and nothing ever runs.
