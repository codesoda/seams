---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3: implements foundational write-path semantics for webhook membership; session precedent (seam 0004, repo op without caller) was Tier 3; blast radius contained to the op's contract with no production caller wired this slice."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md"
description: "Seam report for the webhook member-upsert repository operation, including integration tests and concurrency proof against the snapshot shadow-upsert path."
summary: "Implemented OrgRepo::upsert_webhook_member with input/outcome structs, WebhookMembershipMode dispatch, and FR-7 race test; zero production callers wired."
changed_files:
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
verification_summary: "All 5 planned unit tests passed; cargo fmt, integration suite, acceptance gate, sqlx cache, cargo doc (pre-existing warnings only), git diff --check all passed; paddock canonical-only suite passed on second run."
followups: []
next_seam: "CH-006 slice 2 migrates handle_organization_member_added onto RefreshProviderRole."
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op

Front matter above is the skim index. Sections below review the staged diff against the approved plan.

## Human Summary

The seam adds `OrgRepo::upsert_webhook_member` (with input struct, outcome struct, `WebhookMembershipMode` enum for caller-mode dispatch, and private insert-if-absent helper) and five integration tests including an FR-7 genuine two-connection race against the snapshot shadow-upsert path. `IdentityRepo::user_identity_advisory_lock_key` becomes `pub` for the race-test lock-key waiter handshake. No production caller is wired; no design deviations from plan.

Verification: all commands in the plan's gate passed (run IDs `0008-fmt-check-20260716T101422Z-3d8a`, `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`, `0008-integration-full-db-suite-20260716T101512Z-6b2e`, `0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`, `0008-sqlx-prepare-cache-20260716T101902Z-4f7c`, `0008-sqlx-status-check-20260716T101957Z-a2d9`, `0008-cargo-doc-warnings-20260716T102004Z-58b1`, `0008-git-diff-check-20260716T102052Z-c3e6`, `0008-paddock-canonical-only-20260716T113652Z-2b8c`).

**Tier 3 change details**: The exact behavioral change is the new upsert operation with two membership-write modes (`RefreshProviderRole` matching today's member_added tx block byte-for-byte via the existing refresh path; `PreserveExistingActive` using `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` to atomically preserve a committed active row without advisory locks or pre-checks). A call to `upsert_webhook_member` unconditionally creates or reuses the shadow identity and membership record via mode dispatch; `membership_written` boolean in the outcome distinguishes refresh-mode (always true) from preserve-mode (true only if INSERT succeeded, false on conflict). The changes live in `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` enum, and the `upsert_webhook_member` fn. Blast radius is zero at runtime in this slice — no production caller is wired yet; design contract risk (removed-row and concurrent-removal semantics) is explicitly deferred to CH-006 slice 3 with a `// TODO @agent: CH-006 slice 3` marker on the `PreserveExistingActive` variant, as planned.

## What Changed

- **Repository operation definition**: `crates/relay-db/src/repos/org.rs` — added `WebhookMembershipMode` enum (`RefreshProviderRole`, `PreserveExistingActive`); `WebhookMemberUpsertInput<'_>` and `WebhookMemberUpsertOutcome` structs with item-level rustdoc; private `insert_user_membership_if_absent_tx_with_source` helper (INSERT with `ON CONFLICT` do-nothing, ensure insight-state only on insert); `upsert_webhook_member` (pool-level, pub): orchestrates shadow upsert → mode-dispatched membership write → outcome, per plan.
- **Public lock-key function**: `crates/relay-db/src/repos/identity.rs` — `user_identity_advisory_lock_key` changed from private to `pub fn`, with doc comment (observability and lock-derivation intent only, not out-of-repo locking), per plan.
- **Public exports**: `crates/relay-db/src/lib.rs` — added `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to `repos::org` re-export block, per plan.
- **Integration test suite**: `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new file, 365 lines): five tests per plan; local `seed_org` and `wait_for_advisory_lock_waiter` helpers mirror the seam-0001 race-test pattern; test 3 holds transaction A on the snapshot shadow-upsert path with the identity lock uncommitted, spawns transaction B through the pool, polls `pg_locks` via the now-pub key fn until B queues ungranted, commits A, joins B, asserts no unique violation and correct membership state, per plan.
- **Query cache entry**: `.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json` (new) — sqlx cache entry for the insert-if-absent query.

## Seam Boundary Check

- **Approved slice**: CH-006 slice 1 adds the op, input/outcome/mode types, helper, public lock-key fn, lib.rs exports, and integration tests; zero production callers; defers removed-row/concurrent-removal semantics to slice 3.
- **Implemented slice**: staged diff stays within approved boundary; all five planned tests included; no production callsite added.
- **Checklist remainder**: slice 2 wires `handle_organization_member_added` caller onto `RefreshProviderRole`; slice 3 wires `auto_join_installation_sender` onto `PreserveExistingActive` and resolves removed/concurrent-removal semantics with user confirmation.
- **Overscope check**: Pass — no changes beyond slice 1.

## Tier and Gate Check

- **Approved tier**: Tier 3 per approved plan (foundational op contract, no production caller, risk concentrated in contract semantics).
- **Actual diff tier**: Tier 3 — no new tier-driving surfaces introduced; zero production callers wired; advisory-lock and race-test infra proven in seam 0001.
- **Gate status**: Tier 3 plan required reviewer + human approval before implementation (approved). Tier 3 report requires report-reviewer approval + human approval before final commit and publication.
- **Risk alignment**: plan's risk matrix row "Refresh-only contract lets slice 3 downgrade an active manager" addressed by `PreserveExistingActive` mode with test 5 pinning non-downgrade semantics; row "Preserve mode races a concurrent member_removed" deferred to slice 3 with TODO marker and plan-approved user-confirmation decision; all other plan risks addressed (tested op semantics parity, tested reactivation, proven race pattern via seam-0001 precedent).

## Grounding and Standards

Per plan Discovery — no new sources beyond approved plan citations (AGENTS.md, seam-0001 race-test precedent, session experience on repo ops). No new standards consulted.

## Production Deploy Safety

Per plan: zero production callers wired; no data-state change required before slice 2. Safe to merge and deploy at any time.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

## Verification Completed

- `cargo fmt --check` — passed (run `0008-fmt-check-20260716T101422Z-3d8a`, exit 0).
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed (run `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`, all 5 planned tests: `upsert_webhook_member_creates_shadow_user_and_membership`, `upsert_webhook_member_reuses_preexisting_global_shadow_user_without_membership`, `upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation`, `upsert_webhook_member_reactivates_freshly_removed_membership`, `upsert_webhook_member_preserve_mode_does_not_downgrade_existing_active_manager`; 5 passed, 0 failed).
- `cargo test -p relay-db --features integration` — passed (run `0008-integration-full-db-suite-20260716T101512Z-6b2e`, 148 passed, 0 failed; existing snapshot-race and identity suites unaffected).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed (run `0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`, relay-db: PASS).
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed (run `0008-sqlx-prepare-cache-20260716T101902Z-4f7c`, cache regenerated with exactly 1 new entry for the insert-if-absent query).
- `git status --short .sqlx/` — passed (run `0008-sqlx-status-check-20260716T101957Z-a2d9`, exactly one line: the new entry; nothing else).
- `cargo doc --no-deps --workspace` — passed with pre-existing warnings (run `0008-cargo-doc-warnings-20260716T102004Z-58b1`, exit 0; relay-db emitted 6 warnings on `session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, unclosed `IngestionRun` HTML tag, private `create_discovered_repo` links — none on touched files; relay-api 1 pre-existing warning).
- `git diff --check` — passed (run `0008-git-diff-check-20260716T102052Z-c3e6`, exit 0, clean).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — passed on second attempt (run `0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`, 5 ok / 0 warn / 0 failed / 0 skipped / 1 setup, exit 0; evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`). First attempt timed out in harness readiness (run `0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run `20260716-102108-331-9a5e`, "No steps were executed"); cache warmed, re-run passed. The canonical-only suite drives GitHub OAuth login/onboarding flows; no step in it calls the new op (per plan expectation — no production caller wired).

## Risk Matrix

No new or changed risks vs plan. Plan's matrix rows all addressed as stated: op semantics divergence (tested parity), manager downgrade (addressed by PreserveExistingActive mode + test 5), preserve-mode inserted-row-when-only-removed (deferred to slice 3 with TODO marker and user-confirmation note), preserve-mode concurrent-member-removed race (deferred to slice 3 with TODO marker), pg_locks polling flake (proven pattern from seam 0001), pub lock-key fn invitation to out-of-repo locking (doc comment restricts intent).

## Deferred Cleanup

One TODO marker (as planned):

- `crates/relay-db/src/repos/org.rs` — `WebhookMembershipMode::PreserveExistingActive` variant doc comment carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Removed-row preservation and concurrent-removal handling are deferred to slice 3 design review and user confirmation; no production caller will be wired until that decision is made. CH-006 slice 3 removes this marker once semantics are confirmed.

## Manual Review Guide

- **Read closely**: `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — shadow upsert inside identity advisory lock, mode dispatch, outcome return. Verify the two membership-write paths (refresh via existing fn, preserve via new insert-if-absent) match the plan's byte-parity and conflict-only contract.
- **Read closely**: `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` enum variants — the `PreserveExistingActive` doc comment includes the TODO marker; verify its language matches the deferred decision and CH-006 slice 3 boundary.
- **Race test**: `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` — transaction A holds the identity lock uncommitted while B queues; the test polls `pg_locks` and asserts no unique violation and correct final state. Verify test execution and assertion against run `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` evidence.
- **Local verification**: To re-run tests locally: `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` (expect 5 passed, 0 failed). Full suite: `cargo test -p relay-db --features integration` (expect 148 passed, 0 failed). Cache check: `cargo sqlx prepare --workspace -- --tests --features integration` then `git status --short .sqlx/` (expect exactly one new line).

## If Approved

- **Proposed commit message**:
  ```
  feat(relay-db): add webhook member-upsert repository op (CH-006 slice 1)

  Introduce OrgRepo::upsert_webhook_member with WebhookMembershipMode dispatch
  (RefreshProviderRole matching existing member_added semantics; PreserveExistingActive
  for atomic insert-if-absent). Includes five integration tests proving op contract,
  reactivation semantics, and FR-7 race against concurrent snapshot shadow-upsert.

  IdentityRepo::user_identity_advisory_lock_key becomes pub for race-test waiter.

  No production caller wired; removed-row and concurrent-removal semantics deferred
  to CH-006 slice 3 with user confirmation (TODO marker on PreserveExistingActive).

  Fixes RL-301.
  ```

- **Next seam candidate**: CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole` mode, wiring the first production caller with backward-compatibility wrapper; expected Tier 2 (single caller, proven op, no new advisory-lock contract).
