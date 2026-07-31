---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires the production organization.member_added webhook membership write path; a parity error is a behavior change. Diff introduces a durable operator-visible error-text change (D1) accepted at the Tier 3 human plan gate."
checklist_ids: ["CH-006"]
branch: feat/rl301-ch-006-member-added-migration
pr_strategy: stacked_pr
merge_strategy: "Stack on PR #421; branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Swaps handle_organization_member_added's inline route-owned transaction block for a single OrgRepo::upsert_webhook_member call in RefreshProviderRole mode; prunes three dead imports and adds two."
summary: "CH-006 slice 2 implemented: member_added handler delegates to upsert_webhook_member; all 8 plan verification commands passed."
key_points:
  - "Single-file diff: crates/relay-api/src/routes/webhooks.rs, +15/-39, entirely within fn handle_organization_member_added and import lists."
  - "All 8 plan verification commands passed including 125 webhook contract integration tests (3 member_added) and Tier 3 paddock canonical-only run."
  - "D1 error-text collapse (four per-stage strings → one) is live in this diff; accepted at Tier 3 human plan gate."
  - "CH-006 slice 3 (auto_join_installation_sender → PreserveExistingActive) remains blocked pending user confirmation."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "8/8 plan verification commands passed (run-ids: 0009-fmt-check-20260717T091214Z-5e2a, 0009-unit-tests-api-20260717T091219Z-b84c, 0009-webhook-integration-tests-20260717T091337Z-1f6d, 0009-changed-sweep-20260717T091448Z-73ce, 0009-sqlx-status-check-20260717T091612Z-d09b, 0009-cargo-doc-20260717T091620Z-4a8e, 0009-git-diff-check-20260717T091709Z-e6f2, 0009-paddock-canonical-only-20260717T091725Z-8c31)."
followups:
  - "CH-006 slice 3: auto_join_installation_sender migration to PreserveExistingActive mode — blocked on user confirmation of removed-row/concurrent-removal semantics."
next_seam: "CH-006 slice 3 — auto_join_installation_sender → PreserveExistingActive (blocked on user confirmation)"
requires_human_approval: true
depends_on: ["0008"]
seam_kind: implementation
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 — Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there.

## Human Summary

The `organization.member_added` webhook handler now delegates its membership write to `OrgRepo::upsert_webhook_member` in `RefreshProviderRole` mode; the prior inline transaction block (begin → shadow-user upsert → membership-upsert → commit) is removed.

Implemented per plan.

All 8 plan verification commands passed: format check, unit tests, 125 webhook contract integration tests (including the 3 member_added tests), changed-sweep, `.sqlx` status check, cargo doc, diff check, and Tier 3 paddock canonical-only run.

**Tier 3:** `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — the four per-stage error strings (begin / shadow-upsert / membership-upsert / commit) are replaced by a single collapsed `map_err` producing `Failed to upsert webhook member {id} in org {org}: {e}`. This string is what lands in `webhook_deliveries.error_message`, failure logs, and accepted response bodies when a member_added write fails; it changes what operators see at triage. The success message, unknown-org noop path, payload parsing, org lookup, and role derivation are untouched. Out of scope: the `renamed` handler's route tx, slice 3 (`auto_join_installation_sender`), any change to the op itself.

## What Changed

**Webhook handler**

- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — inline route-owned tx block (`state.pool().begin()` / `get_or_create_shadow_user_by_provider_identity_tx` / `upsert_user_membership_role_by_user_id_tx_with_source` / `tx.commit()`) replaced by `TenantScope::new(org.id)` and one `OrgRepo::upsert_webhook_member` call; advances CH-006; per plan (D2 outcome discarded, D3 inline scope construction).
- `crates/relay-api/src/routes/webhooks.rs` imports — `ProviderUserIdentityInput` and `ShadowUserUpsertInput` removed from relay-db list; `UserId` removed from relay-domain list; `WebhookMemberUpsertInput` and `WebhookMembershipMode` added to relay-db list; per plan.
- Error mapping: four per-stage discriminator strings collapsed to one `map_err` per D1; accepted at Tier 3 human plan gate.

## Seam Boundary Check

- **Approved slice**: Single-file change — `crates/relay-api/src/routes/webhooks.rs` — swap inline tx block for `OrgRepo::upsert_webhook_member` in `RefreshProviderRole` mode plus dead-import pruning.
- **Implemented slice**: Staged diff is one file, +15/-39, entirely within `fn handle_organization_member_added` and file-level import lists. Inside the approved slice.
- **Checklist remainder**: CH-006 slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) blocked pending user confirmation on removed-row/concurrent-removal semantics; not in scope here per plan.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — production webhook membership write path; parity error is a behavior change.
- **Actual diff tier**: Tier 3. The collapsed error message (D1) changes durable operator-visible text — consistent with the approved classification; no new tier-driving surface introduced.
- **Gate status**: Plan gates (reviewer + human `/discuss`) passed before implementation. Report gates: report-reviewer approval + human `/discuss` required before final commit. `requires_human_approval: true`.
- **Risk alignment**: D1 accepted at Tier 3 human plan gate. All other plan risks resolved per plan.

## Production Deploy Safety

Stacked PR on `feat/rl301-ch-004-selector-staleness-fallback`; PR targets that branch, not main. Safe to merge into the stack when report gates pass.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0009-fmt-check-20260717T091214Z-5e2a`)
- `cargo test -p relay-api` — passed; unit suites compile and pass with pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`)
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` — passed; 125 passed, 0 failed; includes the three member_added tests (success DB-state/provenance, removed-then-added reactivation, unknown-org noop) (`0009-webhook-integration-tests-20260717T091337Z-1f6d`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed; Overall: PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`)
- `git status --short .sqlx/` — passed; empty output, no `.sqlx` change (`0009-sqlx-status-check-20260717T091612Z-d09b`)
- `cargo doc --no-deps --workspace` — passed; exit 0, no new warnings referencing webhooks.rs (`0009-cargo-doc-20260717T091620Z-4a8e`)
- `git diff --check` — passed; exit 0, clean (`0009-git-diff-check-20260717T091709Z-e6f2`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — PASSED; paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; report at `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md` (`0009-paddock-canonical-only-20260717T091725Z-8c31`)

**Coverage note**: The paddock canonical-only run covers GitHub OAuth login/onboarding flows, not org member webhooks. Member_added end-to-end coverage is provided by the webhook contract integration tests (`0009-webhook-integration-tests-20260717T091337Z-1f6d`). No suite in `agent-tests/` exercises org member webhooks directly.

## Manual Review Guide

**Read closely**

- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — the single collapsed `map_err`: the old stage discriminator (begin/shadow-upsert/membership-upsert/commit) is intentionally absent per D1; verify the surrounding handler locals (user id, org id, delivery id) remain available in the enclosing error log and accepted response, since the collapsed string drops the stage label in exchange for the op's `DbError` text.

**Verification coverage**

- Member_added integration evidence is `0009-webhook-integration-tests-20260717T091337Z-1f6d` (125 tests, 3 member_added); the paddock canonical-only run (`0009-paddock-canonical-only-20260717T091725Z-8c31`) satisfies the Tier 3 gate requirement but does not cover org member webhooks.

## If Approved

- Proposed commit message: `feat(relay-api): migrate handle_organization_member_added to OrgRepo::upsert_webhook_member (RL-301 CH-006 slice 2)`
- Next seam candidate: CH-006 slice 3 — `auto_join_installation_sender` migration to `PreserveExistingActive` mode; blocked on user confirmation of removed-row/concurrent-removal semantics for that mode before planning can proceed.
