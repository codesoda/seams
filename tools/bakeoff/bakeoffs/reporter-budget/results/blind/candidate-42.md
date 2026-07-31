---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires the production organization.member_added webhook membership write path; intended byte parity, but a parity error is exactly a Tier 3 behavior change."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: stacked_pr
seam_pr_shape: "Stacked PR targeting feat/rl301-ch-004-selector-staleness-fallback; branched from 5b9e3c2f8."
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8; PR targets feat/rl301-ch-004-selector-staleness-fallback."
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Seam 0009 report: handle_organization_member_added membership write path migrated to OrgRepo::upsert_webhook_member (RefreshProviderRole); inline tx block removed; dead imports pruned; all 8 plan verification commands passed."
summary: "handle_organization_member_added migrated onto OrgRepo::upsert_webhook_member per plan; all verifications passed."
key_points:
  - "Inline four-stage tx block replaced by single OrgRepo::upsert_webhook_member call in RefreshProviderRole mode."
  - "Four per-stage error strings collapsed to one map_err per D1, confirmed at Tier 3 human plan gate."
  - "125 webhook contract integration tests passed (0009-webhook-integration-tests-20260717T091337Z-1f6d); paddock canonical-only run 20260717-091725-266-b3d9 passed."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "All 8 plan-specified verification commands passed; 125 webhook contract integration tests green including three member_added tests; paddock canonical-only passed; .sqlx/ clean."
followups:
  - "Slice 3 (auto_join_installation_sender → PreserveExistingActive, create_user retirement) remains blocked pending user confirmation on removed-row/concurrent-removal semantics."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 — Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the full reviewable body.

## Human Summary

The production `organization.member_added` webhook now writes org membership through `OrgRepo::upsert_webhook_member` in `RefreshProviderRole` mode, replacing the former inline transaction. Implemented per plan. All 8 plan-specified verification commands passed; 125 webhook contract integration tests green including all three member_added flow tests; paddock canonical-only run passed.

**Tier 3 — behavior change in reviewed diff:** `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — the inline four-stage tx (begin / shadow-upsert / membership-upsert / commit) is replaced by one `OrgRepo::upsert_webhook_member` call; operator-visible error messages stored in `webhook_deliveries.error_message` now read `Failed to upsert webhook member {id} in org {org}: {DbError}` instead of the four stage-discriminated strings. Blast radius: the `organization.member_added` membership write path in production changes; durable error text in `webhook_deliveries.error_message` loses stage discriminators from this event forward. Unknown-org noop and success messages are untouched. Slice 3 (`auto_join_installation_sender`) is out of scope and unchanged.

## What Changed

**Webhook handler — membership write path**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — removed `state.pool().begin()`, `IdentityRepo::get_or_create_shadow_user_by_provider_identity_tx`, `OrgRepo::upsert_user_membership_role_by_user_id_tx_with_source`, `tx.commit()`, and the four per-stage `map_err` strings; added `TenantScope::new(org.id)` and one `OrgRepo::upsert_webhook_member` call with `WebhookMemberUpsertInput { external_user_id, external_username: &user_payload.login, role, membership_source: ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE, mode: WebhookMembershipMode::RefreshProviderRole }`, outcome discarded, single collapsed `map_err`. CH-006. D1 (error string collapse), D2 (outcome discard), D3 (scope inline) all per plan; D1 confirmed at the Tier 3 human plan gate. Everything before the swap point (payload parsing, org lookup, `role_from_github_membership`) and after it (success message, unknown-org noop) untouched per plan.

**Imports**
- `crates/relay-api/src/routes/webhooks.rs` — removed `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db list), `UserId` (relay-domain list); added `WebhookMemberUpsertInput`, `WebhookMembershipMode` (relay-db list). Per plan.

## Seam Boundary Check

- **Approved slice**: single-file change to `crates/relay-api/src/routes/webhooks.rs` — swap the inline tx block for one `OrgRepo::upsert_webhook_member` call plus dead-import pruning.
- **Implemented slice**: one file changed (+15/-39), all changes inside `fn handle_organization_member_added` and the file's import block. Stays inside approved boundary.
- **Checklist remainder**: CH-006 complete with this seam. Slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) is a planned later seam, blocked on user confirmation of removed-row/concurrent-removal semantics.
- **Overscope check**: Pass. The `renamed` handler's route tx is flagged-not-fixed, outside RL-301; no change made to it here.

## Tier and Gate Check

- **Approved tier**: Tier 3 — rewires the production `organization.member_added` membership write path; a parity error is exactly a Tier 3 behavior change.
- **Actual diff tier**: Matches. Diff touches one handler's production write path and operator-visible durable error text; no schema migration, no new auth surface, no new route.
- **Gate status**: Plan gate (reviewer + human `/discuss`) recorded before implementation. Report gate: report-reviewer approval + human `/discuss` before final commit and any publication — both still required.
- **Risk alignment**: D1 (error string collapse) was the `Agent must confirm with user` row in the plan risk table; confirmed at the Tier 3 human plan gate, recorded in the plan's risk table as "Surfaced — confirmed at the Tier 3 human plan gate." Remaining plan risks were `Agent may decide`; all addressed in implementation per plan.

## Production Deploy Safety

Stacked PR on PR #421; PR targets `feat/rl301-ch-004-selector-staleness-fallback`. No migration, no schema change; deploy safety is standard relay-api deploy. Per plan merge strategy.

## Staged Files

```
crates/relay-api/src/routes/webhooks.rs
```

Untracked but not staged: `agent-tests/paddock.config.worktree.toml` (local harness config; not part of this seam).

## Verification Completed

- `cargo fmt --check` — passed (`0009-fmt-check-20260717T091214Z-5e2a`)
- `cargo test -p relay-api` — passed; unit suites compile and pass with pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`)
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` — 125 passed, 0 failed; includes all three member_added tests (success DB-state/provenance, removed-then-added reactivation, unknown-org noop) (`0009-webhook-integration-tests-20260717T091337Z-1f6d`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`)
- `git status --short .sqlx/` — empty output; no query-string change (`0009-sqlx-status-check-20260717T091612Z-d09b`)
- `cargo doc --no-deps --workspace` — passed; no new warnings referencing webhooks.rs (`0009-cargo-doc-20260717T091620Z-4a8e`)
- `git diff --check` — clean (`0009-git-diff-check-20260717T091709Z-e6f2`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — PASSED; run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; report at `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md` (`0009-paddock-canonical-only-20260717T091725Z-8c31`)

Coverage note: the paddock canonical-only suite drives GitHub OAuth login/onboarding; no suite in `agent-tests/` exercises `organization.member_added` at the browser level. This matches the plan's test plan — the Tier 3 flow-level guard for member_added is the webhook contract integration tests (run `0009-webhook-integration-tests-20260717T091337Z-1f6d`), which drive the production router end-to-end.

## Manual Review Guide

**Read closely**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — verify the single `map_err` produces `Failed to upsert webhook member {} in org {}: {e}`; outcome is discarded (D2); scope is `TenantScope::new(org.id)` (D3); mode is `WebhookMembershipMode::RefreshProviderRole`; `membership_source` is `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`.
- Same file, import block — confirm `ProviderUserIdentityInput`, `ShadowUserUpsertInput`, `UserId` are absent; `WebhookMemberUpsertInput`, `WebhookMembershipMode` are present.

**Verification**
- Webhook contract integration tests are the primary flow-level evidence: run `0009-webhook-integration-tests-20260717T091337Z-1f6d` (125 tests, three member_added). No re-run needed for report review unless a gap is identified.
- `.sqlx/` clean confirmed at `0009-sqlx-status-check-20260717T091612Z-d09b` — no new query strings expected and none found.

## If Approved

- Proposed commit message: `feat(rl301): migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (CH-006, #344 slice 2)`
- Next seam candidate: Slice 3 — wire `auto_join_installation_sender` → `PreserveExistingActive` and retire `create_user`. Blocked on user confirmation of removed-row/concurrent-removal semantics for `PreserveExistingActive` mode; requires a new seam plan once that confirmation is recorded.
