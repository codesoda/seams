---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — op fixes membership provenance/write-path semantics both webhook paths inherit in later slices; seam 0004 (repo op without caller) precedent; blast radius is relay-db API surface only this slice."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: stacked_pr
seam_pr_shape: single_commit
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-plan.md
description: "Adds OrgRepo::upsert_webhook_member with RefreshProviderRole/PreserveExistingActive modes, supporting types, pub identity lock-key fn, lib.rs exports, and 5 integration tests including FR-7 two-connection race. No production caller wired."
summary: "upsert_webhook_member op, caller modes, and integration tests (including FR-7 race) added to relay-db; no production callsite changed."
key_points:
  - "No divergences from the approved plan."
  - "All 8 plan verification commands passed; paddock cold-cache run failed on harness readiness (no steps executed), warm-cache re-run passed 5 ok / 0 failed."
  - "PreserveExistingActive removed-row/concurrent-removal semantics deferred to CH-006 slice 3 per plan; TODO marker present."
changed_files:
  - crates/relay-db/src/repos/org.rs
  - crates/relay-db/src/repos/identity.rs
  - crates/relay-db/src/lib.rs
  - crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
  - .sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
verification_summary: "All plan commands passed. Paddock: first attempt FAILED (harness readiness timeout, no steps executed); second attempt PASSED 5 ok / 0 failed."
followups:
  - "CH-006 slice 2: migrate handle_organization_member_added onto RefreshProviderRole."
  - "CH-006 slice 3: resolve PreserveExistingActive removed-row and concurrent-removal semantics with user confirmation before wiring production caller."
next_seam: "0009 — CH-006 slice 2 (handle_organization_member_added migration)"
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 — Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter is the skim index. Sections below are the full reviewable body.

## Human Summary

`upsert_webhook_member` is now available in `relay-db` as a composed repository op with two caller modes: `RefreshProviderRole` (refresh upsert, byte-parity with today's member_added tx block) and `PreserveExistingActive` (insert-if-absent, preserving a committed active row). Five integration tests ship with it, including the FR-7 genuine two-connection identity-lock race. No production caller is wired this slice.

Implemented per plan.

All 8 plan verification commands passed. Paddock first attempt (`0008-paddock-canonical-only-20260716T102108Z-7d4f`) failed on harness readiness timeout before any test steps ran; second attempt (`0008-paddock-canonical-only-20260716T113652Z-2b8c`) passed 5 ok / 0 failed.

**Tier 3 — exact change in staged diff:** `crates/relay-db/src/repos/org.rs:upsert_webhook_member` and `WebhookMembershipMode` are now `pub` relay-db API. `PreserveExistingActive` implements `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` insert-if-absent semantics; removed-row and concurrent-removal semantics for this mode are explicitly not production-final, marked with `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Blast radius: none at runtime this slice — no production caller exists; relay-db public API surface grows but is unexposed to any call path until slices 2/3 wire callers.

## What Changed

**Repository op (CH-006)**
- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` — new pub enum with two variants; `PreserveExistingActive` carries the slice-3 TODO marker. Per plan (D2).
- `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput` / `WebhookMemberUpsertOutcome` — new pub structs with item-level rustdoc; outcome carries `shadow` and `membership_written` booleans. Per plan (D3).
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — private helper; `ON CONFLICT` partial-index clause differs from refresh path only in `DO NOTHING`; `InsightStateRepo::ensure_user_insight_state_tx` called only when `rows_affected() == 1`. Per plan (D2).
- `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — pub pool-level op; begin → shadow upsert (identity advisory lock inside) → mode-dispatched membership write → commit → outcome. Per plan (D1, D2, D4).

**Identity visibility (CH-006)**
- `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` — `fn` → `pub fn`; doc comment added restricting intent to lock-derivation/observability. Per plan (D5).

**Library exports**
- `crates/relay-db/src/lib.rs` — `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` added to `repos::org` re-export block. Per plan.

**Tests (CH-006)**
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — new file; 5 planned tests plus local `seed_org` and `wait_for_advisory_lock_waiter` helpers mirroring the seam-0001 race file (per plan D6, no shared fixture extraction). FR-7 race test (test 3) holds tx A on the snapshot shadow-upsert path with the identity lock uncommitted, spawns B through the pool, polls `pg_locks` via the now-pub key fn until B queues ungranted, then commits A and joins B.

**SQLx cache**
- `.sqlx/query-b6e2f81a...2b65.json` — one new entry for the insert-if-absent `sqlx::query!` string. Only `.sqlx` change. Per plan.

## Seam Boundary Check

- **Approved slice**: add `upsert_webhook_member` op, input/outcome structs, `WebhookMembershipMode` enum, private insert-if-absent helper, `pub` on `user_identity_advisory_lock_key`, lib.rs exports, and 5 integration tests. Zero production callsite changes.
- **Implemented slice**: diff stays inside the boundary. Five staged source files and one `.sqlx` entry; all are the expected files.
- **Checklist remainder**: CH-006 slices 2 (migrate `handle_organization_member_added` onto `RefreshProviderRole`) and 3 (migrate `auto_join_installation_sender` onto `PreserveExistingActive`, confirm removed-row/concurrent-removal semantics, retire `create_user`) remain.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — op fixes membership provenance/write-path semantics both webhook paths inherit; seam 0004 precedent; risk concentrated in op contract with no runtime caller.
- **Actual diff tier**: Tier 3 confirmed. No new tier-driving surface beyond what the plan assessed. No production caller wired; the new API is unexposed at runtime.
- **Gate status**: Plan required report-reviewer approval plus `/discuss` human approval before implementation (satisfied per ledger). Report requires report-reviewer approval plus `/discuss` human approval before the final commit and any publication.
- **Risk alignment**: All plan risk rows addressed or deferred to slice 3 per plan. No new risks surfaced in the diff.

## Production Deploy Safety

Stacked PR targeting `feat/rl301-ch-004-selector-staleness-fallback`. No production callsite exists in this slice; safe to merge to the target branch once that branch is itself approved and the human gate for this report is cleared.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

Untracked, not staged: `agent-tests/paddock.config.worktree.toml` (local harness config; not part of the seam).

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output (`0008-fmt-check-20260716T101422Z-3d8a`)
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed, 5 passed 0 failed (all 5 planned tests) (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`)
- `cargo test -p relay-db --features integration` — passed, 148 passed 0 failed; existing snapshot-race and identity suites unaffected (`0008-integration-full-db-suite-20260716T101512Z-6b2e`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed, cache regenerated, 1 new entry for insert-if-absent query (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`)
- `git status --short .sqlx/` — passed, exactly one line (the new entry; nothing else) (`0008-sqlx-status-check-20260716T101957Z-a2d9`)
- `cargo doc --no-deps --workspace` — passed with pre-existing warnings; exit 0; relay-db: 6 warnings (all naming symbols this diff never touches — `session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, unclosed `IngestionRun` HTML tag, two private-link warnings on `create_discovered_repo`/`create_discovered_repo_with_provider_identity`); relay-api: 1 pre-existing warning; no warning references `org.rs`, `identity.rs`, or `lib.rs` symbols (`0008-cargo-doc-warnings-20260716T102004Z-58b1`)
- `git diff --check` — passed, exit 0, clean (`0008-git-diff-check-20260716T102052Z-c3e6`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **first attempt FAILED**: paddock run `20260716-102108-331-9a5e`; harness readiness check timed out (180s); report.md status FAILED, "No steps were executed"; cause was cold build cache, not a test failure (`0008-paddock-canonical-only-20260716T102108Z-7d4f`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **second attempt PASSED** ~75 minutes later on warm cache: paddock run `20260716-113652-508-f1d7`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0; evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` (`0008-paddock-canonical-only-20260716T113652Z-2b8c`)

Coverage scope: canonical-only suite drives GitHub OAuth login/onboarding flows; no step in the suite calls `upsert_webhook_member` — no production caller exists this slice. Full flow-level coverage lands with slices 2/3.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:PreserveExistingActive` — `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Present in the diff exactly as the plan specifies. Removed when CH-006 slice 3 confirms semantics and wires the production caller.

## Manual Review Guide

**Read closely**
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — verify the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` partial-index clause matches the actual partial index definition, and that `ensure_user_insight_state_tx` is guarded on `rows_affected() == 1`.
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` — verify pg_locks polling uses the now-pub `user_identity_advisory_lock_key`, that tx A is uncommitted when B is spawned, and that all three post-join assertions (one `users` row, one `user_identities` row, active membership) are present.
- `crates/relay-db/src/repos/org.rs:PreserveExistingActive` — confirm the TODO marker text is verbatim-correct per the plan; it is the audit anchor for the slice-3 user-confirmation gate.

**Local verification**
- Paddock requires a warm build cache to clear the 180s readiness timeout. Start from the second run's evidence: `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`. The cold-cache failure (`0008-paddock-canonical-only-20260716T102108Z-7d4f`) is documented above; no test steps ran in that attempt.

## If Approved

- Proposed commit message: `feat(relay-db): CH-006 slice 1 — upsert_webhook_member op, RefreshProviderRole/PreserveExistingActive modes, FR-7 race test`
- Next seam candidate: CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole` in `relay-api`; first production callsite, expected Tier 3.
