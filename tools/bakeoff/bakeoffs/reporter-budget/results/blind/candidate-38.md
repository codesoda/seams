---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires production organization.member_added webhook membership write path; intended byte parity, but a parity error is exactly a Tier 3 behavior change."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "1 commit (single-slot)"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0009-CH-006-member-added-migration-plan.md"
description: "Migration of handle_organization_member_added webhook handler to use OrgRepo::upsert_webhook_member (RefreshProviderRole mode), collapsing inline transaction management. Single file changed; error mapping consolidated per D1 decision. All verification runs passed."
summary: "Implemented per plan; all 8 verification runs passed."
key_points:
  - "Single-file change to crates/relay-api/src/routes/webhooks.rs."
  - "Swapped inline tx block for OrgRepo::upsert_webhook_member call."
  - "Error message collapsed per D1; confirmed at Tier 3 plan gate."
  - "Verification: all runs passed including 125 webhook contract integration tests."
changed_files:
  - "crates/relay-api/src/routes/webhooks.rs"
verification_summary: "8 verification runs passed: fmt-check, unit-tests-api, webhook-integration-tests (125 passed), changed-sweep, sqlx-status-check (empty), cargo-doc (no new warnings), git-diff-check (clean), paddock-canonical-only (5 ok)."
followups: ["Slice 3 remains blocked: auto_join_installation_sender → PreserveExistingActive, pending user confirmation on removed-row/concurrent-removal semantics (not planned in this seam)."]
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 — Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Migrated the `organization.member_added` webhook handler to use `OrgRepo::upsert_webhook_member` in `RefreshProviderRole` mode, consolidating inline transaction management into the composed operation. Implemented per plan. All 8 verification runs passed, including 125 webhook contract integration tests (covers the three member_added scenarios: success DB-state with snapshot provenance, removed-then-added reactivation, unknown-org noop).

**Tier 3 detail:** The staged diff changes the production `organization.member_added` webhook membership write path. Exact change: error message collapsed from four per-stage discriminators (failed-at-begin / failed-at-shadow-upsert / failed-at-membership-upsert / failed-at-commit) to a single text string (`Failed to upsert webhook member {id} in org {org}: {DbError}`), stored durably in `webhook_deliveries.error_message`, logged with delivery_id + action, returned in the accepted response. Blast radius: operator-visible webhook failure error messages; triage context retained (user id, org id, delivery id, underlying sqlx error). Out of scope: slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`), the `renamed` handler's route tx.

## What Changed

- `crates/relay-api/src/routes/webhooks.rs:handle_organization_member_added` — swapped inline `state.pool().begin()` → shadow-user-upsert → membership-role-upsert → `commit()` transaction block for single `TenantScope::new(org.id)` + `OrgRepo::upsert_webhook_member` call, mode `RefreshProviderRole`, arguments `external_user_id` / `external_username` (from `user_payload.login`) / `role` (via existing `role_from_github_membership`) / `membership_source: ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`. Outcome discarded per D2. Error mapping consolidated: single `map_err` wrapping `DbError` per D1, accepted at Tier 3 plan gate.
- Imports: removed `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db list), `UserId` (relay-domain list); added `WebhookMemberUpsertInput`, `WebhookMembershipMode` (relay-db list).

## Seam Boundary Check

- **Approved slice**: single-file change — route-handler tx block swap to composed op call, dead-import pruning, RefreshProviderRole mode, no schema/routing/operator change.
- **Implemented slice**: staged diff (15 insertions, 39 deletions) matches approved slice exactly.
- **Checklist remainder**: slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) deferred pending user confirmation on removed-row/concurrent-removal semantics.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: 3 (production membership write path rewired; byte parity intended; parity error is Tier 3 behavior change).
- **Actual diff tier**: matches approved — single-file, no schema, no routing, no new external surfaces.
- **Gate status**: Tier 3 plan gate (reviewer + human `/discuss`) completed before implementation. Report gate (report-reviewer + human `/discuss`) applies before final commit and publication.
- **Risk alignment**: D1 (error mapping collapse) required agent confirmation with user. Status per plan risk table: *Surfaced — loss is real and explicit; acceptance case in D1; confirmed at the Tier 3 human plan gate.*

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

## Verification Completed

| run-id | command | outcome |
|--------|---------|---------|
| `0009-fmt-check-20260717T091214Z-5e2a` | `cargo fmt --check` | passed |
| `0009-unit-tests-api-20260717T091219Z-b84c` | `cargo test -p relay-api` | passed (unit suites compile and pass with pruned imports) |
| `0009-webhook-integration-tests-20260717T091337Z-1f6d` | `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` | passed (125 tests; includes three member_added: success/provenance, removed-then-added reactivation, unknown-org noop) |
| `0009-changed-sweep-20260717T091448Z-73ce` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | passed |
| `0009-sqlx-status-check-20260717T091612Z-d09b` | `git status --short .sqlx/` | passed (empty — no query-string change) |
| `0009-cargo-doc-20260717T091620Z-4a8e` | `cargo doc --no-deps --workspace` | passed (no new warnings referencing webhooks.rs) |
| `0009-git-diff-check-20260717T091709Z-e6f2` | `git diff --check` | passed (clean) |
| `0009-paddock-canonical-only-20260717T091725Z-8c31` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | passed (paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed) |

## Manual Review Guide

- **Read closely:** `crates/relay-api/src/routes/webhooks.rs:handle_organization_member_added` — confirm `WebhookMemberUpsertInput` constructor argument order matches `OrgRepo::upsert_webhook_member` signature and payload derivation (external_user_id, login, role, membership_source).
- **Verify imports:** grep each removed symbol (`ProviderUserIdentityInput`, `ShadowUserUpsertInput`, `UserId`) to confirm no other site in the file or the route module depends on them.

## If Approved

- **Proposed commit message:**
  ```
  Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (CH-006)

  Rewrite the organization.member_added webhook handler to use the composed
  OrgRepo::upsert_webhook_member operation in RefreshProviderRole mode,
  consolidating inline transaction management. Error message collapsed from
  four per-stage discriminators to a single "Failed to upsert webhook member"
  string (D1, confirmed at Tier 3 plan gate). Outcome discarded per D2.
  Slice 3 (auto_join_installation_sender, PreserveExistingActive mode)
  deferred pending user confirmation on removed-row semantics.

  Verified: 8 runs passed; 125 webhook contract integration tests (covers
  member_added scenarios); paddock canonical-only run green.
  
  RL-301 #344 slice 2
  ```
- **Next seam candidate:** Slice 3 — `auto_join_installation_sender` → `PreserveExistingActive` mode wiring, `create_user` retirement (blocked on removed-row/concurrent-removal semantics confirmation).
