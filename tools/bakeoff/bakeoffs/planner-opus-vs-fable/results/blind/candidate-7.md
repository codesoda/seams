---
artifact: seam_plan
issue: RL-301
seam_id: "0005"
title: "Enqueue Membership-lane OrgMaintenanceWorkflow from installation.created"
tier: 3
tier_rationale: "Tier 3 because an `installation.created` delivery now changes stored `org_member_snapshot_state` rows on the dispatch-failure path and stops writing membership rows inline, matching the master plan's 'changes what the database looks like after a user action' category in **Approval Tiers**."
checklist_ids: ["CH-005"]
branch: "feat/rl301-ch-005-enqueue-member-sync"
pr_strategy: "pr_per_seam"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #402 — branch from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`; PR targets `feat/rl301-ch-005-dispatch-failure-reset`."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
description: "CH-005's second and final slice wires the caller that seam 0004 shipped without: the installation.created webhook handler stops fetching an installation token and syncing the member snapshot inline, and instead starts the Membership lane of OrgMaintenanceWorkflow under an installation-scoped workflow id, recording a durable failed row through `record_dispatch_failed` when that start errors. It exists because inline sync ran twice concurrently on GitHub redeliveries and blew GitHub's ~10s delivery budget on large orgs (#341), and because FR-6's enqueue window is otherwise uncovered."
summary: "Replace the inline installation.created member sync with a Membership-lane workflow start whose dispatch failures land in org_member_snapshot_state."
key_points:
  - "Workflow id `org_member_sync_{org_id}_install_{installation_id}` — installation-scoped, never delivery-scoped, never colliding with the scheduled id."
  - "Duplicate-rejected starts are success with no DB write; only a `TemporalError` triggers `record_dispatch_failed`."
  - "Under `--features integration` dispatch is a compiled no-op, so the reuse policy and id shape are asserted by pure unit tests, not by stubbed call counting."
depends_on: ["0004"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
  - crates/relay-api/src/temporal.rs
  - crates/relay-db/src/repos/org_member_snapshot_state.rs
  - crates/relay-api/src/routes/tests/webhooks_integration_tests.rs
  - docs/temporal-workflow-catalog.md
risk_flags:
  - webhook_behavior_change
  - temporal_dispatch
  - db_write_on_user_action
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-15"
---

# Seam Plan: 0005 - Enqueue Membership-lane OrgMaintenanceWorkflow from installation.created

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

When someone installs the GitHub App on an organization, relay no longer walks
that org's member list while GitHub waits for a response — it hands the job to
the background maintenance worker and answers immediately. If handing the job
off fails, the failure is written to the org's member-sync state instead of
only being logged, so an operator can see that a sync never ran. Team import
still starts either way, exactly as it does today.

This is needed now because a redelivered install event ran two member syncs at
once for one org, and a large install exceeded GitHub's ~10s response budget
(#341). Observably: install responses get faster, org members appear a few
seconds later than before instead of during the request, and a failed handoff
now leaves a `failed` row where previously it left only a warning.

**Tier 3 detail.** The risky change is that a user action (installing the app)
can now insert a fresh `status = failed` row into `org_member_snapshot_state`
via `record_dispatch_failed`, and stops performing inline membership writes.
The Proposed Code Changes entry carrying it is
`crates/relay-api/src/routes/webhooks.rs` →
`enqueue_installation_created_member_sync`. Blast radius: the
`installation.created` path only; stored data changes are one snapshot-state
row on dispatch failure and the timing (not the content) of membership rows.
Out of scope: every worker-side write path, the scheduled Membership run, and
the `member_removed`, `installation_deleted`, and `repository_renamed`
handlers.

## Discovery Summary

- Seam 0004 shipped `record_dispatch_failed` at `d84f2c1b7` with a doc comment
  naming this seam as its future caller, and with no production caller today.
  That comment becomes false the moment this seam lands.
- `finish_installation_created_import` (webhooks.rs:2601-2652) already has the
  FR-4 shape this seam needs: the member-sync `Result` feeds only
  `record_installation_member_sync_failure`, never the function's own
  `Result`, and team import runs afterwards regardless. No control-flow change
  is required to keep FR-4 — only the callee changes.
- `record_installation_member_sync_failure` (:2704-2718) is synchronous,
  returns `()`, and performs no DB write. It cannot host the durable write
  without becoming async, which would drag its unit-tested guard fn
  `non_blocking_install_member_sync_failure` along with it.
- `execute_org_maintenance_workflow` already exists in `temporal.rs` with the
  exact signature this seam needs, and hardcodes
  `WorkflowIdReusePolicy::RejectDuplicate` at :412. No new Temporal helper is
  needed; the workflow id is the only free variable.
- **Surprise, and it reshapes the test plan:** under the `integration` cargo
  feature `execute_workflow` is compiled as a no-op returning
  `Ok(WorkflowStart { started: true })` without contacting Temporal. The
  dispatch-failure branch is therefore unreachable in
  `webhooks_integration_tests.rs`, and `started: false` is unreachable there
  too. Anything asserting reuse-policy behavior must be a pure unit test.
- **Surprise:** the existing integration test
  `installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`
  proves its point by making the installation-token fetch fail against an
  unreachable GitHub base URL. This seam deletes that fetch, so the test's
  premise disappears and the test must be repointed, not merely kept green.
- `require_app_auth` has a second caller at :2834 on the `member_removed`
  path, so its import survives this seam. The `OrgApiClient` import
  (webhooks.rs:59) and the `sync_membership_snapshot` import (webhooks.rs:71)
  are referenced only inside the function being rewritten, so both become dead.
- The worker already registers `OrgMaintenanceWorkflow` for all lanes on
  `TEMPORAL_TASK_QUEUE_ADMIN` (shipped in release 2026.05). Nothing about this
  seam requires a worker deploy.
- Reinstalling a GitHub App on the same org assigns a fresh installation id.
  Combined with `RejectDuplicate` rejecting closed as well as open prior runs,
  the installation id is what keeps a reinstall from being permanently
  suppressed by a long-closed run.

## Seam Boundary

- **Smallest slice now**: one commit. Rewrite the `installation.created`
  member-sync step as a Membership-lane `OrgMaintenanceWorkflow` start under an
  installation-scoped workflow id; record dispatch failures via
  `record_dispatch_failed`; add the two pure helpers plus their unit tests;
  repoint the one integration test whose premise the change removes; refresh
  the workflow catalog entry and seam 0004's now-stale doc comment.
- **Checklist coverage**: CH-005. With seam 0004 this completes the item.
- **Explicit non-scope**: any file under `crates/relay-worker` — `record_failed`
  semantics, the pre-`record_started` preflight at
  `src/core/sync_org_members.rs:40-102`, and the scheduled id
  `org_member_sync_{org}_scheduled` at `src/scheduler.rs:626-637` are all
  untouched. Also out: the hardcoded `RejectDuplicate` at `temporal.rs:412`;
  the guard semantics of `non_blocking_install_member_sync_failure`;
  `installation_created_sync_steps`; `auto_join_installation_sender`;
  `sync_membership_snapshot` itself (still used by onboarding); the
  `require_app_auth` call at :2834; any new or changed SQL.
- **Why this is not smaller**: splitting the enqueue from the
  `record_dispatch_failed` wiring would ship a window in which a dispatch
  failure produces no run and no durable row — strictly worse than today's
  inline path, which at least logs and Sentry-captures. FR-6 assigns that
  window to CH-005, so the two halves must land in the same commit.

## Tier Rationale and Gates

- **Tier evidence**: the master plan's Approval Tiers put "anything that
  changes what the database looks like after a user action" at Tier 3. An
  `installation.created` delivery is a user action, and after this seam it can
  insert a fresh `status = failed`, `members_synced = 0`, `members_removed = 0`
  row into `org_member_snapshot_state` that no code path writes today, while
  ceasing to write membership rows inside the request.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation; report-reviewer approval plus a `/discuss` human
  approval before the final commit and any publication, per **Review Process**.
- **Risk alignment**: the matrix below carries one accepted-by-locked-decision
  concurrency risk and one untestable-branch risk; both live on the same
  surface (install-time Membership dispatch), so the tier is not inflated by
  bundling unrelated concerns.

## Design Decisions

### D1 — Idempotency boundary of the install-time workflow id

- **Options considered**: (a) `org_member_sync_{org_id}_install_{installation_id}`;
  (b) delivery-scoped, e.g. including `ctx.delivery_id`; (c) org-scoped only,
  with a constant `_install` suffix.
- **Approach chosen**: (a).
- **Rationale**: (b) reproduces #341. Every GitHub redelivery carries a new
  `X-GitHub-Delivery` id, so a delivery-scoped id makes each redelivery a
  distinct workflow id and starts a second concurrent member sync — the exact
  failure that opened the issue. (c) is broken in the other direction:
  `RejectDuplicate` rejects a start whenever *any* prior run with that id
  exists, open or closed, so once an org's first install-time run closes, every
  future install for that org is permanently suppressed — including after an
  uninstall/reinstall, which the pack confirms issues a fresh installation id.
  (a) collapses redeliveries of one install onto one run and gives a genuine
  reinstall a fresh id. It also satisfies `docs/dev/temporal.md:164-167` by
  following the name prefix with the business identifiers that define the
  boundary: org plus installation.

### D2 — Prefix parity with the scheduled id versus literal workflow-name prefix

- **Options considered**: (a) `org_member_sync_` prefix, matching the shipped
  scheduled id `org_member_sync_{org}_scheduled`; (b)
  `org_maintenance_workflow_` prefix, the literal snake_case of
  `TEMPORAL_WORKFLOW_ORG_MAINTENANCE`.
- **Approach chosen**: (a).
- **Rationale**: the shipped Membership-lane id family already uses
  `org_member_sync_` and lives in the worker, which is explicitly out of scope
  here, so (b) would leave two unrelated-looking id families for one lane and
  break the operator search `org_member_sync_{org}` that today finds every
  Membership run for an org. The locked CH-005 decision requires only that the
  install-time id be distinct from the scheduled id, which (a) satisfies by
  construction. If review rules `docs/dev/temporal.md:164-167` literally, the
  correction is a one-line change to the pure id function plus its unit tests,
  with no call-site or behavior impact.

### D3 — Reuse the existing start helper unchanged

- **Options considered**: (a) call `execute_org_maintenance_workflow` as it
  stands, with its inline `RejectDuplicate`; (b) parameterize the helper with a
  reuse policy so the install-time path could pass `AllowDuplicate`.
- **Approach chosen**: (a).
- **Rationale**: `AllowDuplicate` blocks only concurrent open runs, so a
  redelivery arriving after the first run closed would start a full second
  member sync — the duplicate work #341 exists to remove. (b) also changes a
  signature shared with the scheduled path, widening the blast radius past this
  seam's boundary for no behavioral gain. `RejectDuplicate` is the policy this
  seam wants; the install-time id from D1 is what keeps it from being too
  strict.

### D4 — Where the durable failure write lives

- **Options considered**: (a) inside the new enqueue function, on the
  `Err(TemporalError)` branch, before returning `Err(String)`; (b) inside
  `record_installation_member_sync_failure` (:2704-2718), made async.
- **Approach chosen**: (a).
- **Rationale**: (b) forces an async conversion on a synchronous function whose
  guard `non_blocking_install_member_sync_failure` is unit-tested without a DB,
  and it would fire the reset write for every failure class that function ever
  handles rather than for dispatch failures specifically. (a) keeps the write
  adjacent to the one failure it describes, matching `record_dispatch_failed`'s
  documented contract, and still lets the `Err` propagate so the existing
  warn-plus-`capture_message` observability runs unchanged.

### D5 — `started: false` is success, not failure

- **Options considered**: (a) treat `Ok(WorkflowStart { started: false })` as
  success: log and return `Ok(())`, no DB write; (b) treat it as a failure and
  call `record_dispatch_failed`.
- **Approach chosen**: (a).
- **Rationale**: `started: false` means a run with that id already exists, so
  no dispatch failed and FR-6's enqueue window never opened. (b) would write a
  fresh `failed` row with `members_synced = 0` and `members_removed = 0` over
  an org whose earlier run may already be `completed`, destroying the counters
  CH-003 added and breaking the paddock suite
  `agent-tests/selected-member-invite-lifecycle.test.toml`, which polls for
  `status = completed`.

### D6 — The API never calls `record_started`

- **Options considered**: (a) write nothing to `org_member_snapshot_state` on
  the success path; (b) write a `record_started` row at enqueue time so the row
  reflects the pending run.
- **Approach chosen**: (a).
- **Rationale**: the worker calls `record_started` itself at
  `src/core/sync_org_members.rs:~112`, and (b) would double-write and let the
  API's row be overwritten by the worker's fresh `started_at`. The pre-
  `record_started` preflight failures at lines ~40-102 are covered by Temporal
  activity retries, which the master plan leaves as the worker's half of FR-6.

### D7 — Rename the function rather than repurpose the name

- **Options considered**: (a) rename `sync_installation_created_members` to
  `enqueue_installation_created_member_sync`, keeping the signature shape; (b)
  keep the old name with a new body.
- **Approach chosen**: (a).
- **Rationale**: after this seam the function performs no sync, and
  `docs/dev/documentation.md` requires doc comments on touched functions to be
  accurate after the change — a name asserting inline sync is the same defect
  in a more visible place. Keeping the signature shape
  (`-> Result<(), String>`) means `finish_installation_created_import` changes
  by one identifier, preserving the FR-4 control flow verbatim.

### D8 — Prove the policy with pure functions, not with a stub counter

- **Options considered**: (a) extract two pure functions — the id builder and a
  reuse-policy summarizer — and unit-test them; (b) introduce a Temporal
  injection seam so the integration suite can fake a `TemporalError`; (c)
  assert in the integration suite that a start "happened".
- **Approach chosen**: (a).
- **Rationale**: (c) is exactly what the acceptance criterion forbids, and
  under the `integration` feature it would assert against a compiled no-op that
  always returns `Ok(started: true)` — it can distinguish nothing. (b) adds a
  production abstraction whose only consumer is a test, on a Tier 3 webhook
  path. (a) follows the precedent already in `temporal.rs`:
  `summarize_session_workflow_id_reuse_policy()` with its unit test
  `summarize_session_workflow_allows_closed_retry` in the file's `mod tests`.

## Proposed Code Changes

### `crates/relay-api/src/temporal.rs` (CH-005)

Add two pure functions next to `execute_org_maintenance_workflow`, mirroring
the `summarize_session_workflow_id_reuse_policy()` precedent in the same file:

```rust
/// Install-time Membership-lane workflow id. Distinct by construction from the
/// scheduler's `org_member_sync_{org}_scheduled`.
pub fn install_org_member_sync_workflow_id(org_id: &OrgId, installation_id: i64) -> String;

/// The reuse policy `execute_org_maintenance_workflow` starts under.
pub fn summarize_org_maintenance_workflow_id_reuse_policy() -> WorkflowIdReusePolicy;
```

- Format: `org_member_sync_{org_id}_install_{installation_id}`. The org segment
  uses the same `OrgId` string rendering the codebase already uses for
  `OrgMaintenanceWorkflowInput.org_id`; do not add a new `Display` or `From`
  impl to obtain it, and do not introduce a second rendering.
- `installation_id: i64` is deliberate: `ctx.delivery_id` is `&str`, so a
  delivery-scoped id — the #341 regression — is a compile error at the call
  site rather than a review catch.
- `summarize_org_maintenance_workflow_id_reuse_policy` returns the policy
  hardcoded at :412 and must stay a pure accessor. Do not change :412 itself
  and do not route the production start through the new function.

**Invariants** (each is a unit-test target in the Test Plan):

1. The id depends only on org and installation id; two deliveries of one
   install produce byte-identical ids.
2. A different installation id produces a different id.
3. The id never ends in `_scheduled`: its final segment is an `i64` in decimal,
   so the install-time and scheduled families cannot collide.

### `crates/relay-api/src/routes/webhooks.rs` (CH-005)

Rename `sync_installation_created_members` and replace its body:

```rust
async fn enqueue_installation_created_member_sync(
    state: &AppState,
    ctx: &InstallationCreatedImportContext<'_>,
    sync_steps: &[InstallationCreatedSyncStep],
) -> Result<(), String>;
```

Behavior, pinned:

- Keep the existing early return: when `sync_steps` lacks
  `InstallationCreatedSyncStep::SyncOrgMembers`, log the personal-account skip
  and return `Ok(())`. No workflow start, no DB write.
- Build the id with
  `install_org_member_sync_workflow_id(&ctx.org_id, ctx.installation_id)`.
- Build `OrgMaintenanceWorkflowInput` with
  `lanes: vec![OrgMaintenanceLane::Membership]` and
  `triggered_by: Some("installation_created")` — the same literal
  `start_installation_created_org_teams_workflow` passes to
  `build_import_org_teams_request`, and distinct from the scheduler's
  `"temporal_schedule"`. `Teams` is already covered by the separate team-import
  workflow; `Billing` is unrelated to CH-005.
- Call `execute_org_maintenance_workflow(config, &workflow_id, &input)` with
  the `AppConfig` already reachable from `AppState`.
- Map the three outcomes exactly:
  - `Ok(WorkflowStart { started: true })` → `Ok(())`.
  - `Ok(WorkflowStart { started: false })` → `tracing::info!` naming the
    workflow id and the suppressed duplicate, then `Ok(())`. No DB write (D5).
  - `Err(TemporalError)` → `record_dispatch_failed(ctx.scope, pool, &reason)`
    on the `AppState` pool **first**, then return `Err(reason)`.
- `reason` is a single line containing the literal `installation_created`, the
  workflow id, and the `TemporalError` display text. It must contain no
  installation token, no GitHub credential, and no full payload — it is
  persisted in `failure_reason` and surfaced to operators.
- If `record_dispatch_failed` itself returns `Err(DbError)`, do not propagate a
  transport error to GitHub: fold the `DbError` text into the same returned
  `Err(String)` so the existing warn-plus-Sentry path reports both losses.
- Do not branch on `is_replay`. The pack does not define its provenance, and
  GitHub redeliveries carry fresh delivery ids regardless, so the workflow id
  from D1 is the single duplicate-suppression mechanism. Adding a second one
  would create two disagreeing definitions of "already handled".

Deletions in the same file, required by the acceptance criterion that the
handler performs no inline installation-token fetch or member-list/member-tx
work:

- The `require_app_auth(state)` call inside this function, the
  `get_installation_token` call at :2670-2673, the `OrgApiClient` construction,
  and the `sync_membership_snapshot(...)` call.
- The now-unreferenced imports at :59 (`relay_github::org_api::OrgApiClient`)
  and :71 (`crate::routes::onboarding::sync_membership_snapshot`). Leave the
  `require_app_auth` import: :2834 on the `member_removed` path still uses it.

`finish_installation_created_import` (:2601-2652) changes by one identifier —
the callee name in `let member_sync_result = ...`. Its ordering is unchanged:
empty-`sync_steps` warn and early return, member-sync step,
`record_installation_member_sync_failure` on `Err`, `StartTeamWorkflow` early
return, then `start_and_log_installation_team_workflow`. **Invariant: this
function's `Result` is never derived from the enqueue outcome** — FR-4 depends
on it, and the repointed integration test asserts it.

`record_installation_member_sync_failure` and
`non_blocking_install_member_sync_failure` are unchanged, including the
`capture_message` level: `docs/dev/errors.md` reserves error level for
data-loss paths, and a failed dispatch that leaves a durable `failed` row is
not one.

### `crates/relay-db/src/repos/org_member_snapshot_state.rs` (CH-005, comment only)

`record_dispatch_failed`'s doc comment currently reads *"Caller: the
installation.created enqueue path (wired by the next CH-005 seam)."* That
sentence is false once this seam lands. Replace it with the actual caller
symbol, `relay_api::routes::webhooks::enqueue_installation_created_member_sync`,
and state that it fires only when `execute_org_maintenance_workflow` returns
`Err`. Comment text only — no signature, no query, no SQL string changes.

### `docs/temporal-workflow-catalog.md` (CH-005)

The `OrgMaintenanceWorkflow` entry describes only the scheduled trigger. Add
the install-time trigger: id shape `org_member_sync_{org_id}_install_{installation_id}`,
`lanes: [Membership]`, `triggered_by: "installation_created"`, and the
`RejectDuplicate` consequence — one install-time run per installation id, ever,
with a reinstall getting a fresh id. State that the install-time and scheduled
ids are deliberately disjoint per the locked CH-005 decision.

## Production Deploy Safety

- No migration and no schema change; rollback is code-only. Reverting the
  commit restores inline sync, and any in-flight install-time run keeps
  completing through the worker's ordinary `record_started`/`record_completed`
  path.
- No worker deploy required: `OrgMaintenanceWorkflow` has been registered for
  all lanes on `TEMPORAL_TASK_QUEUE_ADMIN` since release 2026.05, and this seam
  adds no new task queue, workflow type, or activity.
- Merge order is load-bearing: this PR targets
  `feat/rl301-ch-005-dispatch-failure-reset` and must not reach `main` before
  PR #402, because `record_dispatch_failed` exists only there (`d84f2c1b7`).
  Per **Branching Strategy** this repo merges (not squashes), so rebase this
  branch onto `origin/main` after #402 merges.

## Test Plan

New unit tests in `crates/relay-api/src/temporal.rs` `mod tests` (no DB, no
Temporal), alongside `summarize_session_workflow_allows_closed_retry`:

- `install_org_member_sync_workflow_id_is_stable_for_one_installation` — the
  same org and installation id produce identical strings on repeated calls.
- `install_org_member_sync_workflow_id_differs_per_installation` — a reinstall's
  fresh installation id yields a different id, so `RejectDuplicate` cannot
  permanently suppress it.
- `install_org_member_sync_workflow_id_is_not_the_scheduled_id` — the produced
  id does not end in `_scheduled` and contains the `_install_` segment.
- `org_maintenance_workflow_rejects_duplicate_including_closed_runs` —
  `summarize_org_maintenance_workflow_id_reuse_policy()` equals
  `WorkflowIdReusePolicy::RejectDuplicate`, with the assertion message stating
  that closed runs are rejected too. Together with the id tests this is the
  reuse/duplicate-start policy assertion the acceptance criterion demands; none
  of it observes a stubbed call.

Updated integration test in
`crates/relay-api/src/routes/tests/webhooks_integration_tests.rs`
(`integration` feature), replacing
`installation_created_member_sync_failure_is_non_blocking_and_proceeds_to_team_import`,
whose premise (failure at the token fetch) this seam deletes:

- `installation_created_member_sync_enqueues_without_touching_github_or_db` —
  keep `test_state_unreachable_app_auth` and `TestDb::lazy_unreachable_pool()`;
  call `finish_installation_created_import(state, ctx, false)`; expect `Ok`
  whose message contains "team import workflow started". The two unreachable
  resources are the assertion: GitHub is unreachable, so any surviving
  installation-token fetch fails the test, and the pool is unreachable, so any
  DB access on the success path fails it. This is the acceptance check that the
  handler does no inline token fetch and no member-tx work.

New integration test in the same file, using the real-DB pattern from the
sibling suite `self_onboarding_integration_tests.rs` (`TestDb::new()` plus
`test_state(pool)`, org seeded with
`OrgRepo::upsert_installation_from_webhook`):

- `installation_created_enqueue_writes_no_snapshot_state_on_successful_dispatch`
  — after a full `finish_installation_created_import`, `get_latest(scope, pool)`
  returns `None`, proving the enqueue path leaves the worker's row space alone
  and cannot clobber a `completed` row.

Unchanged and expected to stay green without edits: the
`installation_created_sync_steps` and `non_blocking_install_member_sync_failure`
unit tests in `crates/relay-api/src/routes/tests/webhooks_tests.rs`.

**Not testable in this seam, by construction:** the `Err(TemporalError)` branch
and the `started: false` branch. Under `--features integration`,
`execute_workflow` is compiled as a no-op returning
`Ok(WorkflowStart { started: true })`, so neither branch is reachable from any
suite in the workspace. Both are covered by reading at the Tier 3 gate; see the
risk matrix.

Verification:

- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — the acceptance
  gate in root `AGENTS.md`.
- `cargo doc --no-deps --workspace` — required by `docs/dev/documentation.md`
  for the renamed function and the edited `record_dispatch_failed` comment.
- No `cargo sqlx prepare` run is expected: this seam adds and edits no
  `sqlx::query` string. If the implementer finds one is needed, that is a
  divergence to report, and the command is
  `cargo sqlx prepare --workspace -- --tests --features integration` with a
  zero `.sqlx` diff per `docs/dev/testing.md:177-190`.

Slow-path verification is **recommended** — this is the first non-scheduled
producer of Membership-lane runs, and no compiled test can exercise a real
dispatch:

- `agent-tests/ftue.test.toml` — drives the real `installation.created` install
  flow against real Temporal and worker. Its assertions cover only memberships
  from `auto_join_installation_sender`, which runs before the member-sync step
  and is untouched, so it must pass unchanged; a failure here means the enqueue
  broke the handler.
- `agent-tests/selected-member-invite-lifecycle.test.toml` — polls 10×5s for
  `org_member_snapshot_state.status = completed`, so it is the one suite that
  would catch a spurious `failed` row written over a completed run.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An install-time run and the 24h scheduled run overlap for one org; distinct ids mean `RejectDuplicate` does not serialize them | Interleaved `record_started`/`record_completed` writes; the surviving row's counters reflect whichever run finished last | Agent must confirm with user | Addressed — accepted by the locked CH-005 decision that the two ids must never collide; overlap is bounded by the 24h interval with per-org jitter, and both runs converge on the same membership state |
| The `Err(TemporalError)` and `started: false` branches cannot be exercised by any suite, because `execute_workflow` is a compiled no-op under `--features integration` | A wiring defect in `record_dispatch_failed` or in duplicate suppression ships unverified by automation | Agent must confirm with user | Open question — flagged for the Tier 3 human gate; mitigated by keeping both branches to straight-line mapping code with the decision logic pushed into unit-tested pure functions |
| A dispatch failure is followed by a `record_dispatch_failed` that also fails | The org has no run and no durable row, breaching FR-6 for that delivery | Agent may decide | Addressed — both errors are folded into the returned `Err(String)`, so the existing warn plus `capture_message` reports the double failure; FR-4 still holds because the handler's `Result` is unaffected |
| An org's first install-time run fails inside the worker; `RejectDuplicate` blocks any retry under the same installation id | That org's members are not synced until the next scheduled run, up to 24h plus jitter later | Agent must check instructions | Addressed — the durable `failed` row plus the worker's own `record_failed` make the gap visible, and the scheduled Membership lane is the recovery path the master plan already relies on |
| The `org_member_sync_` prefix is judged non-compliant with `docs/dev/temporal.md:164-167` | Workflow ids need renaming after ids are already in Temporal history | Agent must confirm with user | Addressed — decided in D2; the correction is confined to one pure function and its unit tests, and would be caught at the plan gate before any id exists in production |
| Deleting the `OrgApiClient` or `sync_membership_snapshot` import breaks another caller in `webhooks.rs` | Compile failure, caught immediately | Agent may decide | Addressed — the pack states both imports are referenced only inside the rewritten function |

## Dependencies

- Seam 0004 committed at `d84f2c1b7`, providing `record_dispatch_failed`; this
  branch cuts from `feat/rl301-ch-005-dispatch-failure-reset` @ `b3f81d42e`.
- CH-003's `members_removed` column (`5a1e9d0c3`) is already in the stack and is
  read by the row `record_dispatch_failed` writes.
- `OrgMaintenanceWorkflow` registered on `TEMPORAL_TASK_QUEUE_ADMIN` — already
  true since release 2026.05; no deploy step is gated on this seam.
