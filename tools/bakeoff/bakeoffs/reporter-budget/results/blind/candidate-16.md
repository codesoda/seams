---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the implemented diff sets the membership write-path contract both webhook paths inherit in later slices, matching session precedent seam 0004 (repo op without caller)."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `8f4c2a1d7`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Reports the implementation of the composed webhook member-upsert repository op and its repo-level integration tests, including the two-connection race proof against the snapshot shadow-upsert path. The op exists so slices 2 and 3 can migrate the two webhook callers onto one membership write contract instead of two divergent inline tx blocks."
summary: "Added `OrgRepo::upsert_webhook_member` with caller-mode membership semantics and 5 integration tests; no production caller wired."
key_points:
  - "Implemented per plan across all 4 expected files plus one new `.sqlx` cache entry; no design deviations."
  - "All 10 verification runs green on their recorded outcome; the mandatory paddock suite failed on a harness readiness timeout before any step ran, then passed 5 ok / 0 failed on re-run."
  - "`PreserveExistingActive` carries a `TODO @agent: CH-006` marker — removed-row and concurrent-removal semantics are not production-final and are resolved in slice 3."
changed_files:
  - .sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
  - crates/relay-db/src/lib.rs
  - crates/relay-db/src/repos/identity.rs
  - crates/relay-db/src/repos/org.rs
  - crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
verification_summary: "fmt, targeted and full relay-db integration suites, changed-sweep acceptance gate, sqlx prepare + status, cargo doc, and git diff --check all passed; paddock canonical-only failed once on harness readiness (no steps executed) and passed on re-run (5 ok, 0 failed)."
followups:
  - "CH-006 slice 3: decide removed-row and concurrent-removal semantics for `PreserveExistingActive` with user confirmation, then remove the TODO marker."
next_seam: "CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole`."
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

Added a single repository operation that both GitHub webhook paths will use to
create or refresh an organization member, plus the tests that prove it is safe
when it races the org snapshot sync on the same user. Implemented per plan — no
design deviations. Verification: every planned command ran; all passed, except
the mandatory browser-level suite, which failed its first attempt on a harness
readiness timeout before any test step executed and passed cleanly on re-run.

Tier 3 detail: the reviewed diff adds a new write path — `upsert_webhook_member`
in `crates/relay-db/src/repos/org.rs` — that can insert or reactivate rows in
`users`, `user_identities`, and organization membership, with an insert-if-absent
mode that will not downgrade an existing active membership role. No migration and
no schema change; the only other data-layer artifact is one new `.sqlx` cache
entry. Blast radius at runtime is zero this slice: nothing in production calls
the op, and no user-visible behavior or stored data changes until slice 2 or 3
wires a caller. Out of scope: the removed-row and concurrent-removal semantics of
`PreserveExistingActive`, which are not production-final.

## What Changed

**Repository operation**

- `crates/relay-db/src/repos/org.rs:fn upsert_webhook_member` (CH-006) — new pub
  pool-level op: begin → shadow upsert (identity advisory lock held inside) →
  mode-dispatched membership write → commit → outcome. Per plan (D1, D3).
- `crates/relay-db/src/repos/org.rs:enum WebhookMembershipMode` (CH-006) — caller
  mode; `RefreshProviderRole` reuses the existing refresh upsert,
  `PreserveExistingActive` is the new insert-if-absent path. Per plan (D2).
- `crates/relay-db/src/repos/org.rs:fn insert_user_membership_if_absent_tx_with_source`
  (CH-006) — private helper; same INSERT columns and COALESCE subselects as the
  existing refresh upsert, differing only in
  `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING`. Returns
  whether a row was inserted, and calls
  `InsightStateRepo::ensure_user_insight_state_tx` only on insert. Per plan (D2).
- `crates/relay-db/src/repos/org.rs:struct WebhookMemberUpsertInput` and
  `:struct WebhookMemberUpsertOutcome` (CH-006) — input carries parameterized role
  and `membership_source` with provider hardcoded `"github"`; outcome returns
  `{ shadow, membership_written }`, with `membership_written` unconditionally true
  in refresh mode and insert-derived in preserve mode. Per plan (D3, D4).

Membership-write implication: preserve mode's parity with the existing refresh
path is deliberately narrow — non-concurrent active-row preservation only. The
removed-row and concurrent-removal cases are unresolved and carry a TODO marker
(see Deferred Cleanup).

**Visibility and exports**

- `crates/relay-db/src/repos/identity.rs:fn user_identity_advisory_lock_key`
  (CH-006) — `fn` → `pub fn`, doc comment added stating lock-derivation and
  observability intent rather than out-of-repo locking. No body change. Per plan
  (D5).
- `crates/relay-db/src/lib.rs` (CH-006) — re-exports `WebhookMemberUpsertInput`,
  `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` from `repos::org`. Per
  plan.

**Tests**

- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new, CH-006)
  — the 5 planned tests, with local `seed_org` and `wait_for_advisory_lock_waiter`
  helpers duplicated rather than extracted. Per plan (D6). Test 3 is the FR-7
  genuine two-connection race: tx A holds the identity advisory lock uncommitted
  on the snapshot shadow-upsert path, task B runs through the pool, `pg_locks` is
  polled until B queues ungranted, then A commits and B joins — asserting no
  unique violation, one `users` row, one `user_identities` row, active membership.

**Query cache**

- `.sqlx/query-b6e2f81a...2b65.json` (new, CH-006) — cache entry for the
  insert-if-absent `sqlx::query!`. Only `.sqlx` change; per plan's expectation of
  exactly one new entry.

## Seam Boundary Check

- **Approved slice**: add `upsert_webhook_member` and its supporting types,
  exports, and repo-level integration tests, with zero production callsite
  changes.
- **Implemented slice**: inside the boundary. The staged diff touches four source
  files and one generated cache entry; no production caller was wired.
- **Checklist remainder**: CH-006 slice 2 (migrate
  `handle_organization_member_added` onto `RefreshProviderRole`) and slice 3
  (migrate `auto_join_installation_sender` onto `PreserveExistingActive`, retire
  `create_user`, and settle removed-row / concurrent-removal semantics).
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — write-path contract inherited by later slices.
- **Actual diff tier**: still Tier 3. The diff adds one new data write path and no
  new tier-driving surface: no migration, no auth/session change, no route change,
  no billing or Temporal surface.
- **Gate status**: the plan cleared reviewer plus `/discuss` human approval before
  implementation. This report requires report-reviewer approval plus `/discuss`
  human approval before the final commit and any publication. The mandatory Tier 3
  pre-staging paddock run is cited below with its run ID and evidence path.
- **Risk alignment**: risk remains concentrated in the op's contract rather than
  runtime blast radius, exactly as the plan's tier rationale assumed — no caller
  exists to exercise it.

## Production Deploy Safety

Stacked on PR #421; targets `feat/rl301-ch-004-selector-staleness-fallback` and
must not merge ahead of it. Deploy-safe in isolation: no migration, no
configuration change, and no production caller, so merging changes no runtime
behavior.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

`agent-tests/paddock.config.worktree.toml` exists untracked in the worktree as
local harness config and is deliberately not staged.

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output
  (`0008-fmt-check-20260716T101422Z-3d8a`).
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests`
  — passed, 5 passed / 0 failed, all 5 planned tests
  (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`).
- `cargo test -p relay-db --features integration` — passed, 148 passed / 0
  failed; existing snapshot-race and identity suites unaffected
  (`0008-integration-full-db-suite-20260716T101512Z-6b2e`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall:
  PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`).
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed;
  cache regenerated with exactly 1 new entry, the insert-if-absent query
  (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`).
- `git status --short .sqlx/` — passed; exactly one line, the new entry, nothing
  else (`0008-sqlx-status-check-20260716T101957Z-a2d9`).
- `cargo doc --no-deps --workspace` — passed with warnings, exit 0
  (`0008-cargo-doc-warnings-20260716T102004Z-58b1`). relay-db emitted 6 warnings
  and relay-api 1; all name pre-existing symbols on files this diff does not
  touch (`session_eligibility_sql`, `search_users_admin_support`,
  `token_usage_sql`, an unclosed `IngestionRun` HTML tag, and two private-link
  warnings on `create_discovered_repo` /
  `create_discovered_repo_with_provider_identity`). No warning references a
  symbol in `org.rs`, `identity.rs`, or `lib.rs`.
- `git diff --check` — passed, exit 0, clean
  (`0008-git-diff-check-20260716T102052Z-c3e6`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  **FAILED on first attempt** (`0008-paddock-canonical-only-20260716T102108Z-7d4f`,
  paddock run `20260716-102108-331-9a5e`): harness readiness check timed out at
  180s waiting on the app stack; report.md status FAILED, "No steps were
  executed". No test step ran, so this attempt produced no coverage evidence
  either way.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — passed
  on re-run roughly 75 minutes later with a warm build cache
  (`0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run
  `20260716-113652-508-f1d7`): 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup, exit 0.
  Evidence: `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.

**Coverage scoping.** The canonical-only paddock suite drives GitHub OAuth login
and onboarding flows; no step in it calls `upsert_webhook_member`. It is the Tier
3 no-regression gate here, not coverage of the new op. The op's only behavioral
coverage is the 5 repo-level integration tests. Per plan, full FTUE e2e is not
required this slice because no callsite is wired; flow-level coverage lands with
slices 2 and 3.

## Risk Matrix

Plan rows are unchanged in status. One new row from implementation evidence:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Paddock harness readiness times out before any step runs, masking a real failure as infrastructure noise | A genuine regression is misread as a flaky start and shipped | Agent may decide | Addressed — the failing attempt executed no steps at all (report.md: "No steps were executed"), so it carries no signal about the diff; the warm-cache re-run (`0008-paddock-canonical-only-20260716T113652Z-2b8c`) is the gating evidence |

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:enum WebhookMembershipMode` — the
  `PreserveExistingActive` variant carries
  `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics
  (with user confirmation) before wiring a production caller.` It exists because
  two contract questions are deliberately unresolved: whether preserve mode should
  insert a fresh active membership when only a removed row exists, and what should
  happen when the insert races a concurrent `member_removed`. Both are
  user-confirmation decisions. Removed by CH-006 slice 3.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:fn insert_user_membership_if_absent_tx_with_source`
    — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING`
    clause is the whole preserve-mode contract; confirm the partial predicate
    matches the active-row index and that `rows_affected() == 1` is the only
    source of `membership_written`.
  - Same function — `ensure_user_insight_state_tx` is called only when a row was
    actually inserted; confirm no path calls it on the DO NOTHING branch.
  - `crates/relay-db/src/repos/org.rs:enum WebhookMembershipMode` — read the
    `PreserveExistingActive` doc comment and its TODO marker; this is the clause
    that scopes what slice 3 may still change.
  - `crates/relay-db/src/repos/identity.rs:fn user_identity_advisory_lock_key` —
    the doc comment is the only guard against out-of-repo locking; check it says
    so plainly.
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — in test
    3, check the `pg_locks` poll waits for B to be queued *ungranted* before A
    commits; a poll that accepts a granted lock would make the race test pass
    without racing.
- **Local verification**
  - The race test is the flake-prone one. Re-run
    `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests`
    a few times from a clean database; expect 5 passed / 0 failed each time, per
    `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`.
  - Do not re-derive the paddock gate by hand; read
    `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` from run
    `0008-paddock-canonical-only-20260716T113652Z-2b8c`, and note the earlier
    failed attempt `0008-paddock-canonical-only-20260716T102108Z-7d4f` executed no
    steps.
- **Database verification**
  - Confirm the single new `.sqlx` entry corresponds to the insert-if-absent query
    and nothing else, per `0008-sqlx-status-check-20260716T101957Z-a2d9`.

## If Approved

- Proposed commit message:

  ```
  feat(relay-db): add composed webhook member-upsert op (RL-301 CH-006 slice 1)

  Add OrgRepo::upsert_webhook_member with caller-selected membership
  semantics: RefreshProviderRole reuses the existing refresh upsert;
  PreserveExistingActive inserts if absent so a committed active
  membership is never downgraded. Returns { shadow, membership_written }.
  Make IdentityRepo::user_identity_advisory_lock_key pub for the pg_locks
  waiter handshake.

  No production caller is wired in this slice. Preserve-mode removed-row
  and concurrent-removal semantics are not production-final and are
  resolved in CH-006 slice 3.

  Adds 5 repo-level integration tests including a genuine two-connection
  race against the snapshot shadow-upsert path (FR-7).
  ```

- Next seam candidate: CH-006 slice 2 — migrate
  `handle_organization_member_added` onto `RefreshProviderRole`, expected to touch
  the webhook handler and its tests and to remove the inline membership tx block
  the new op replaces.
