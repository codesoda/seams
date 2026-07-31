---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** — the implemented diff defines the membership write-path contract both webhook paths inherit in later slices, matching the plan's tier and the seam-0004 precedent."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `8f4c2a1d7`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Reports the implementation of the composed webhook member-upsert repository op for CH-006 slice 1 — the op, its two caller modes, the lock-key visibility change, and the repo-level integration tests including the FR-7 two-connection race — with no production callsite wired in this slice."
summary: "Implemented `OrgRepo::upsert_webhook_member` with both caller modes and 5 new repo integration tests, per plan and with no production caller."
key_points:
  - "Implemented per plan across all 5 staged files; no design deviations."
  - "All plan verification commands passed; the Tier 3 paddock gate failed once on a harness readiness timeout before any steps ran, then passed on re-run."
  - "Preserve-mode removed-row / concurrent-removal semantics remain deferred to CH-006 slice 3 behind an in-code TODO marker."
changed_files:
  - .sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
  - crates/relay-db/src/lib.rs
  - crates/relay-db/src/repos/identity.rs
  - crates/relay-db/src/repos/org.rs
  - crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
verification_summary: "All 9 plan commands passed (run-ids in Verification Completed); the paddock canonical-only gate failed on the first attempt (harness readiness timeout, no steps executed) and passed on re-run `0008-paddock-canonical-only-20260716T113652Z-2b8c`."
followups:
  - "CH-006 slice 3: resolve preserve-mode removed-row and concurrent-removal semantics with user confirmation before wiring a production caller; remove the TODO marker on `WebhookMembershipMode::PreserveExistingActive`."
next_seam: "CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole`."
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

Added a single repository operation that webhook handlers will later use to
create or refresh an organization member, along with the tests that prove it
survives a concurrent membership sync. Implemented per plan — no design
deviations. All repository and formatting checks passed; the mandatory
end-to-end login suite failed once on a harness startup timeout before any
test step ran, and passed on a re-run.

Tier 3 detail. The risky change in the staged diff is a new database write
path: `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member`
creates a shadow user plus an organization membership in one transaction, and
its `PreserveExistingActive` mode writes memberships with `ON CONFLICT
(org_id, user_id) WHERE removed_at IS NULL DO NOTHING` so a committed active
row is never downgraded. `crates/relay-db/src/repos/identity.rs:IdentityRepo::user_identity_advisory_lock_key`
becomes `pub`. Blast radius is nil at runtime: no production code calls the
new op in this slice, no schema migration is included, and no stored data or
user-visible behavior changes. Out of scope: wiring either webhook caller
(slices 2 and 3) and the preserve-mode removed-row / concurrent-removal
semantics, which stay undecided.

## What Changed

- **Repository write path**
  - `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member` — new pool-level op: begin, shadow upsert, mode-dispatched membership write, commit, outcome. CH-006, per plan (D1–D4).
  - `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` — new caller-mode enum; `RefreshProviderRole` reuses the existing refresh upsert, `PreserveExistingActive` is the new insert-if-absent path. Per plan (D2).
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — private helper; same INSERT columns and COALESCE subselects as the refresh upsert, differing only in the `DO NOTHING` conflict clause, and calls `InsightStateRepo::ensure_user_insight_state_tx` only when a row was inserted. Per plan.
  - `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput` / `WebhookMemberUpsertOutcome` — new input/outcome types with item-level rustdoc; `membership_written` is unconditionally true in refresh mode and insert-derived in preserve mode. Per plan (D3).
- **Visibility / exports**
  - `crates/relay-db/src/repos/identity.rs:IdentityRepo::user_identity_advisory_lock_key` — `fn` → `pub fn` with a doc comment restricting intent to lock derivation and observability; no body change. Per plan (D5).
  - `crates/relay-db/src/lib.rs` — re-exports the three new `repos::org` types. Per plan.
- **Query cache**
  - `.sqlx/query-b6e2f81a...2b65.json` — new offline entry for the insert-if-absent `sqlx::query!`; the only `.sqlx` change. Per plan.
- **Tests**
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — new file with the 5 planned tests plus local `seed_org` and `wait_for_advisory_lock_waiter` helpers. Test 3 is the FR-7 genuine two-connection race: tx A holds the identity advisory lock uncommitted on the snapshot shadow-upsert path, task B runs through the pool, `pg_locks` is polled via the now-`pub` key fn until B queues ungranted, then A commits and B joins — asserting no unique violation, one `users` row, one `user_identities` row, and an active membership. Per plan (D6).

No production callsite was changed, per plan.

## Seam Boundary Check

- **Approved slice**: add `upsert_webhook_member` and its supporting types, helper, exports, lock-key visibility change, and repo-level integration tests — zero production callsite changes.
- **Implemented slice**: stays inside it. The staged diff touches four source/test files plus the one expected `.sqlx` entry, all in the plan's `expected_files` set, and wires no caller.
- **Checklist remainder**: CH-006 slice 2 (migrate `handle_organization_member_added` onto `RefreshProviderRole`) and slice 3 (migrate `auto_join_installation_sender` onto `PreserveExistingActive`, retire `create_user`, and settle removed-row / concurrent-removal semantics).
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — repository op establishing the membership write-path contract for later callers.
- **Actual diff tier**: unchanged. No new tier-driving surface: no migration, no auth/session change, no route change, no production caller.
- **Gate status**: the plan cleared reviewer plus `/discuss` human approval before implementation. This report still requires report-reviewer approval and `/discuss` human approval before the final commit and any publication. The Tier 3 mandatory pre-staging paddock run is cited below with its run ID and evidence path.
- **Risk alignment**: risk remains concentrated in the op's contract rather than runtime blast radius, exactly as the plan's tier rationale argued; the two user-confirmation rows stay deferred and unwired.

## Production Deploy Safety

Stacked PR on #421, targeting `feat/rl301-ch-004-selector-staleness-fallback`; must not merge to the trunk ahead of its base. Deploying the diff alone is inert — no caller, no migration.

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

- `cargo fmt --check` — passed, exit 0, no output (`0008-fmt-check-20260716T101422Z-3d8a`).
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed, 5 passed / 0 failed, covering all 5 planned tests (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`).
- `cargo test -p relay-db --features integration` — passed, 148 passed / 0 failed; existing snapshot-race and identity suites unaffected (`0008-integration-full-db-suite-20260716T101512Z-6b2e`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`).
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed; cache regenerated with exactly 1 new entry for the insert-if-absent query (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`).
- `git status --short .sqlx/` — passed; exactly one line, the new entry, nothing else (`0008-sqlx-status-check-20260716T101957Z-a2d9`).
- `cargo doc --no-deps --workspace` — passed with warnings, exit 0 (`0008-cargo-doc-warnings-20260716T102004Z-58b1`). relay-db emitted 6 warnings and relay-api 1; all name pre-existing symbols (`session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, an unclosed `IngestionRun` HTML tag, two private-link warnings on `create_discovered_repo` / `create_discovered_repo_with_provider_identity`). No warning references a symbol in `org.rs`, `identity.rs`, or `lib.rs`.
- `git diff --check` — passed, exit 0, clean (`0008-git-diff-check-20260716T102052Z-c3e6`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** on the first attempt (`0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run `20260716-102108-331-9a5e`): the harness readiness check timed out at 180s waiting on the app stack and report.md records Status FAILED with "No steps were executed". No test step ran, so this attempt produced no coverage of any kind.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — PASSED on re-run with a warm build cache, roughly 75 minutes later (`0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`): 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup, exit 0. Evidence: `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.

Coverage not obtained. The canonical-only suite exercises GitHub OAuth login
and onboarding; no step in it calls `upsert_webhook_member`, so its pass
confirms no regression in existing flows rather than any coverage of the new
op. All coverage of the op comes from the 5 repo-level integration tests in
run `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`. Full FTUE
e2e was not run, per plan — no callsite is wired, and flow-level coverage
lands with slices 2 and 3. Preserve-mode behavior against a removed-only row
and against a concurrent `member_removed` is untested by design; those
semantics are not decided yet.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Tier 3 e2e gate passes without touching the new op | Gate evidence is weaker than it appears; a contract defect would not be caught until slice 2/3 wires a caller | Agent may decide | Addressed — stated explicitly above; op coverage rests on the repo integration suite, and no production path can reach the op this slice |
| Paddock harness readiness times out on a cold build cache | Tier 3 gate reads as a failure for infrastructure reasons, risking a misread of the seam's status | Agent may decide | Addressed — first attempt recorded as FAILED with zero steps executed; re-run on a warm cache passed with full evidence |

Otherwise unchanged from the plan; both user-confirmation rows remain deferred to CH-006 slice 3.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` — doc comment carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` The variant's preserve semantics are production-final only for the non-concurrent active-row case; CH-006 slice 3 resolves the rest and removes the marker.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` clause is the whole preserve guarantee; confirm the INSERT columns and COALESCE subselects otherwise match the existing refresh upsert.
  - `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member` — `membership_written` is unconditionally true in refresh mode but derived from `rows_affected() == 1` in preserve mode; check that asymmetry is what callers in slices 2/3 will want.
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — `ensure_user_insight_state_tx` fires only when a row was actually inserted.
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` — verify the `pg_locks` poll waits for B to be *ungranted* before A commits; a poll that returns early would make the race test pass without racing.
  - `crates/relay-db/src/repos/identity.rs:IdentityRepo::user_identity_advisory_lock_key` — the doc comment is the only thing bounding the newly public surface.
- **Local verification**
  - Rather than re-deriving commands, read the recorded evidence: repo coverage in `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` and `0008-integration-full-db-suite-20260716T101512Z-6b2e`; the Tier 3 gate in `0008-paddock-canonical-only-20260716T113652Z-2b8c` with its report at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`, alongside the earlier failed attempt `0008-paddock-canonical-only-20260716T102108Z-7d4f`.
  - Confirm `agent-tests/paddock.config.worktree.toml` is still untracked and unstaged before the commit.

## If Approved

- Proposed commit message:

```
feat(relay-db): add composed webhook member-upsert op with caller modes

Adds OrgRepo::upsert_webhook_member composing the shadow-user upsert with a
mode-dispatched membership write: RefreshProviderRole reuses the existing
refresh upsert, PreserveExistingActive inserts if absent so a committed
active row is never downgraded. Makes
IdentityRepo::user_identity_advisory_lock_key pub for the pg_locks waiter
handshake and adds 5 repo integration tests, including a genuine
two-connection race against the snapshot shadow-upsert path.

No production caller is wired in this slice.

Refs: RL-301, CH-006, #344
```

- Next seam candidate: CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole`, expected scope the webhook handler plus its handler-level tests.
