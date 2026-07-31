---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires the production organization.member_added webhook membership write path; intended byte parity, but a parity error is exactly a Tier 3 behavior change."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8; PR targets feat/rl301-ch-004-selector-staleness-fallback"
merge_strategy: "stacked_pr"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0009-CH-006-member-added-migration-plan.md"
description: "Seam 0009 implementation: single-file change swapping inline transaction block for OrgRepo::upsert_webhook_member call in RefreshProviderRole mode with collapsed error mapping."
summary: "Migrated handle_organization_member_added onto OrgRepo::upsert_webhook_member; all verifications passed."
key_points:
  - "One file changed: crates/relay-api/src/routes/webhooks.rs (+15/-39)"
  - "Inline tx block replaced with OrgRepo::upsert_webhook_member call, mode RefreshProviderRole"
  - "Four per-stage error strings collapsed to single map_err message per plan D1"
  - "All verification runs passed; webhook integration suite green (125 tests including three member_added tests)"
  - "Slice 3 remains blocked on removed-row/concurrent-removal semantics confirmation"
changed_files: ["crates/relay-api/src/routes/webhooks.rs"]
verification_summary: "Cargo fmt, unit tests, webhook integration tests (125 passed), changed-sweep, sqlx status, cargo doc, git diff check, and paddock canonical-only all passed."
followups: ["Slice 3 (auto_join_installation_sender → PreserveExistingActive) blocked on user confirmation"]
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the full reviewable body.

## Human Summary

Migrated the organization member webhook handler from an inline transaction block to the composed `OrgRepo::upsert_webhook_member` operation in RefreshProviderRole mode, reducing code and centralizing membership write logic.

Implemented per plan — no divergences.

All verification runs passed: cargo fmt, unit tests (relay-api), webhook contract integration tests (125 passed, includes three member_added tests exercising the migrated handler end-to-end), changed-sweep, sqlx check, cargo doc, git diff check, and paddock canonical-only.

**Tier 3 risky change:** Collapsed error mapping — the handler's four granular per-stage error strings (failed-at-begin / failed-at-shadow-upsert / failed-at-membership-upsert / failed-at-commit) are gone; the op propagates one `Failed to upsert webhook member {id} in org {org}: {DbError}` message via `map_err`, which lands in `webhook_deliveries.error_message`, the failure log, and the accepted response. This change is in `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` (the entire route-owned tx block removal and `OrgRepo::upsert_webhook_member` call). Blast radius: operator-visible error text is durable in the webhook delivery record and response; triage context (user id, org id, delivery id, underlying sqlx text) is retained but stage discriminator is lost. Acceptance case D1 in the approved plan, confirmed at the Tier 3 human plan gate.

## What Changed

**Webhook handler membership write path**

- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — replaced `state.pool().begin()` + `IdentityRepo::get_or_create_shadow_user_by_provider_identity_tx` + `OrgRepo::upsert_user_membership_role_by_user_id_tx_with_source` + `tx.commit()` transaction chain with `TenantScope::new(org.id)` and one `OrgRepo::upsert_webhook_member(&scope, state.pool(), WebhookMemberUpsertInput { external_user_id, external_username: &user_payload.login, role, membership_source: ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE, mode: WebhookMembershipMode::RefreshProviderRole })` call. Swapped four per-stage `map_err` strings for single collapsed `map_err` producing `Failed to upsert webhook member {} in org {}: {e}`. Success and unknown-org-noop message paths untouched per plan D2 and D3. Advance CH-006.

**Imports**

- Removed: `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db list), `UserId` (relay-domain list). Added: `WebhookMemberUpsertInput`, `WebhookMembershipMode` (relay-db list), per plan.

## Seam Boundary Check

**Approved slice**: Single-file change — swap route-owned tx block for one `OrgRepo::upsert_webhook_member` call in RefreshProviderRole mode, plus dead-import pruning. Non-scope: slice 3 (auto_join_installation_sender → PreserveExistingActive, create_user retirement), the renamed handler's route tx, any change to the op itself.

**Implemented slice**: Reviewed diff stays inside approved boundary. One file changed (`crates/relay-api/src/routes/webhooks.rs`, +15/-39), imports pruned as expected, no test files touched.

**Checklist remainder**: CH-006 completes with this seam. Slice 3 (auto_join_installation_sender → PreserveExistingActive) remains blocked on user confirmation of removed-row/concurrent-removal semantics; not planned yet.

**Overscope check**: Pass — no separable work beyond approved scope.

## Tier and Gate Check

**Approved tier**: Tier 3 — rewires production member_added webhook membership path; intended byte parity, but a parity error is exactly a Tier 3 behavior change.

**Actual diff tier**: Reviewed diff matches Tier 3. No tier escalation.

**Gate status**: Plan gate already satisfied: reviewer + `/discuss` human approval before implementation (acceptance recorded in plan risk table D1). Report gate applies: report-reviewer approval + `/discuss` human approval required before final commit and publication.

**Risk alignment**: D1 (collapsed error mapping, decision level "Agent must confirm with user") confirmed at plan gate per approved plan; this report documents the implementation with that acceptance in place.

## Grounding and Standards

Per plan Discovery — no new sources consulted beyond the plan.

## Production Deploy Safety

Per plan: stacked PR strategy targeting `feat/rl301-ch-004-selector-staleness-fallback`; PR #421 is the integration point. No new deploy gates or checks needed.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

## Verification Completed

- `0009-fmt-check-20260717T091214Z-5e2a`: `cargo fmt --check` — passed, exit 0, no output
- `0009-unit-tests-api-20260717T091219Z-b84c`: `cargo test -p relay-api` — passed; unit suites compile and pass with pruned imports
- `0009-webhook-integration-tests-20260717T091337Z-1f6d`: `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` — passed; 125 passed, 0 failed; includes three member_added tests (success DB-state/provenance, removed-then-added reactivation, unknown-org noop)
- `0009-changed-sweep-20260717T091448Z-73ce`: `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed; Overall: PASS (relay-api)
- `0009-sqlx-status-check-20260717T091612Z-d09b`: `git status --short .sqlx/` — passed; empty output, no `.sqlx` change
- `0009-cargo-doc-20260717T091620Z-4a8e`: `cargo doc --no-deps --workspace` — passed; exit 0, no new warnings referencing webhooks.rs
- `0009-git-diff-check-20260717T091709Z-e6f2`: `git diff --check` — passed; exit 0, clean
- `0009-paddock-canonical-only-20260717T091725Z-8c31`: `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — PASSED; paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0; no browser-level member_added suite in agent-tests (grep of `agent-tests/*.test.toml` confirms this coverage gap)

Scope: Full verification per plan commands completed. No SQL string changed (confirmed by sqlx check). Webhook contract integration tests exercise the migrated handler end-to-end through the production router; paddock canonical-only covers GitHub OAuth login/onboarding but not org member webhooks directly — member_added coverage is via webhook_contract_integration_tests only.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Collapsed error mapping drops the begin/shadow/membership/commit stage discriminator from durable operator-visible error text | Operator loses stage context in webhook_deliveries.error_message and failure logs; triage harder but user/org/delivery ids and underlying sqlx text still present | Agent must confirm with user | Addressed — loss is real and explicit; acceptance case D1; confirmed at the Tier 3 human plan gate |

All other plan risks addressed unchanged per plan.

## Manual Review Guide

**Read closely**

- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — line-by-line argument parity: `external_user_id` flows to the op, `user_payload.login` becomes `external_username`, `role` derivation (via `role_from_github_membership`) unchanged and flows as `role`, `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE` constant used for `membership_source`. Mode explicitly `RefreshProviderRole`, outcome discarded per plan D2.

**Verification to cross-check locally (if needed)**

- Clean state (branch from `5b9e3c2f8`): `cargo test -p relay-api` and `cargo test -p relay-api --features integration --test webhook_contract_integration_tests`. Both suites must pass (unit suite confirms pruned imports are correct; integration suite exercises the migrated handler end-to-end via production router).

## If Approved

**Proposed commit message**:

```
RL-301: Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Replaces inline route-owned transaction block with composed operation in
RefreshProviderRole mode, centralizing membership write logic and reducing
code complexity. Error mapping collapsed from four per-stage strings to one
shared message per D1 acceptance.

- crates/relay-api/src/routes/webhooks.rs: swap tx chain for upsert call
- Imports: -ProviderUserIdentityInput, -ShadowUserUpsertInput, -UserId;
  +WebhookMemberUpsertInput, +WebhookMembershipMode
- Webhook contract integration tests: 125 passed (includes three member_added tests)
- CH-006 complete
```

**Next seam candidate**: Slice 3 (auto_join_installation_sender → PreserveExistingActive, create_user retirement) pending user confirmation of removed-row/concurrent-removal semantics via `/discuss` gate; not planned yet.
