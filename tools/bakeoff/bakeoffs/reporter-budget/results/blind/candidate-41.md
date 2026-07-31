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
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0009-CH-006-member-added-migration-plan.md"
description: "Seam report for the member_added webhook handler migration from inline transaction to composed OrgRepo operation."
summary: "Migrated handle_organization_member_added to use OrgRepo::upsert_webhook_member; all verifications passed."
key_points:
  - "Swapped inline tx block for composed operation call in single file."
  - "Error mapping collapsed per plan Design Decision D1; confirmed at Tier 3 plan gate."
  - "All 7 verification runs passed; webhook integration tests (125 tests) include 3 member_added scenarios."
  - "Slice 3 remains blocked on PreserveExistingActive semantics confirmation."
changed_files:
  - "crates/relay-api/src/routes/webhooks.rs"
verification_summary: "7 runs passed: fmt, unit, integration, changed-sweep, sqlx status, doc build, paddock canonical-only."
followups: []
next_seam: "CH-006 slice 3 (blocked on user confirmation for PreserveExistingActive removed-row/concurrent-removal semantics)"
created_by: "seam_reporter"
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the full reviewable body.

## Human Summary

The organization member_added webhook handler now invokes the composed `OrgRepo::upsert_webhook_member` operation in RefreshProviderRole mode instead of an inline transaction block, consolidating the membership write path onto the seam-0008 operation.

Implemented per plan.

All 7 verification runs passed: `0009-fmt-check-20260717T091214Z-5e2a`, `0009-unit-tests-api-20260717T091219Z-b84c`, `0009-webhook-integration-tests-20260717T091337Z-1f6d`, `0009-changed-sweep-20260717T091448Z-73ce`, `0009-sqlx-status-check-20260717T091612Z-d09b`, `0009-cargo-doc-20260717T091620Z-4a8e`, `0009-git-diff-check-20260717T091709Z-e6f2`, and `0009-paddock-canonical-only-20260717T091725Z-8c31`.

**Tier 3 behavior change:** The handler's four granular per-stage error strings (failed-at-begin / shadow-upsert / membership-upsert / commit) are replaced by a single `Failed to upsert webhook member {id} in org {org}: {DbError}` message. This text is durable in `webhook_deliveries.error_message`, operator-visible in logs (delivery_id + action), and returned in the accepted response. The collapse was confirmed at the plan's Tier 3 human gate (recorded in plan risk table, status "Surfaced — confirmed at the Tier 3 human plan gate"). `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` carries the change. Blast radius: operator-visible error messages for member_added webhook failures; success and noop messages untouched; no breaking API contract change.

## What Changed

**Webhook membership writes:**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — swapped inline `state.pool().begin()` → `get_or_create_shadow_user_by_provider_identity_tx` → `upsert_user_membership_role_by_user_id_tx_with_source` → `commit` block for one `OrgRepo::upsert_webhook_member(&scope, state.pool(), WebhookMemberUpsertInput { … mode: RefreshProviderRole })` call with collapsed error mapping, per plan D1–D3.
- Imports: removed `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db list), `UserId` (relay-domain list); added `WebhookMemberUpsertInput`, `WebhookMembershipMode` (relay-db list).
- Payload parsing, org lookup, `role` derivation via `role_from_github_membership`, and success/noop messages untouched.

## Seam Boundary Check

**Approved slice:** Single-file change — `handle_organization_member_added` route tx swap plus dead-import pruning. Non-scope: slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`), `renamed` handler route tx.

**Implemented slice:** `crates/relay-api/src/routes/webhooks.rs` only; diff matches plan boundary.

**Checklist remainder:** CH-006 slice 3 remains blocked on user confirmation for `PreserveExistingActive` removed-row/concurrent-removal semantics; not planned yet.

**Overscope check:** Pass.

## Tier and Gate Check

**Approved tier:** 3 — rewires production webhook path; intended byte parity, parity error is behavior change.

**Actual diff tier:** Matches approved tier. No new tier-driving surfaces introduced.

**Gate status:** Tier 3 plan gate satisfied (human `/discuss` confirmation recorded in plan risk table for D1 error mapping collapse, status "Surfaced — confirmed at the Tier 3 human plan gate"). Tier 3 report gate now applies: report-reviewer plus human `/discuss` approval required before final commit and publication.

**Risk alignment:** D1 (error mapping collapse) is the tier-driving risk. Plan risk table status "Surfaced — loss is real and explicit; acceptance case in D1; confirmed at the Tier 3 human plan gate" — confirmed and resolved.

## Production Deploy Safety

Per plan merge strategy: stack on PR #421 (branch from `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8`). Dependent seam (0008) already committed.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

## Verification Completed

- `cargo fmt --check` (run `0009-fmt-check-20260717T091214Z-5e2a`) — passed, exit 0.
- `cargo test -p relay-api` (run `0009-unit-tests-api-20260717T091219Z-b84c`) — passed; unit suites compile and pass with pruned imports.
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` (run `0009-webhook-integration-tests-20260717T091337Z-1f6d`) — passed; 125 tests, 0 failed; includes the three member_added scenarios (success DB-state/provenance, removed-then-added reactivation, unknown-org noop).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` (run `0009-changed-sweep-20260717T091448Z-73ce`) — passed, Overall: PASS (relay-api).
- `git status --short .sqlx/` (run `0009-sqlx-status-check-20260717T091612Z-d09b`) — passed; empty output — no `.sqlx` change.
- `git diff --check` (run `0009-git-diff-check-20260717T091709Z-e6f2`) — passed, exit 0, clean.
- `cargo doc --no-deps --workspace` (run `0009-cargo-doc-20260717T091620Z-4a8e`) — passed, exit 0; no new warnings referencing webhooks.rs.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` (run `0009-paddock-canonical-only-20260717T091725Z-8c31`) — PASSED; paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; report at `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`.

The three webhook contract member_added tests exercise the migrated handler end-to-end through the production router. No new tests added per plan (seam 0008's 5-test op suite pins the composed operation's semantics). No paddock suite in `agent-tests/` exercises org member webhooks directly; contract integration tests and paddock canonical-only (GitHub OAuth flow) together satisfy Tier 3 verification.

## Manual Review Guide

**Read closely:**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — the error mapping collapse and import surgery. The four per-stage error strings (`map_err` discriminators: begin / shadow-upsert / membership-upsert / commit) are consolidated into one `map_err` wrapping `DbError`. That message is what lands in `webhook_deliveries.error_message`, the failure log, and the accepted response body. Verify the message text matches the plan's D1 acceptance case: `Failed to upsert webhook member {} in org {}: {e}`.

**Local verification:** Start from commit `5b9e3c2f8` (seam 0008 HEAD). Run `cargo test -p relay-api --features integration --test webhook_contract_integration_tests`. Expect: 125 passed, 0 failed, including the three member_added tests.

## If Approved

**Proposed commit message:**
```
feat(relay-api): migrate member_added webhook to OrgRepo::upsert_webhook_member (RL-301 CH-006 slice 2)

Swaps handle_organization_member_added's inline tx block for one call to
OrgRepo::upsert_webhook_member in RefreshProviderRole mode. Error mapping
collapses per Design Decision D1 (confirmed at Tier 3 plan gate).

- `handle_organization_member_added`: replace route-owned tx with composed op call
- Error message: single `Failed to upsert webhook member {id} in org {org}: {DbError}` text
- Imports: remove ProviderUserIdentityInput, ShadowUserUpsertInput, UserId; add WebhookMemberUpsertInput, WebhookMembershipMode
- Tests: no new tests; 125 webhook contract tests pass; paddock canonical-only pass

Depends on seam 0008 (5b9e3c2f8).
Closes #344 (slice 2).
```

**Next seam candidate:** CH-006 slice 3 — `auto_join_installation_sender` → `PreserveExistingActive` mode wiring. Blocked on user confirmation for PreserveExistingActive removed-row/concurrent-removal semantics (seam 0008 plan left this gap open; requires user decision before planning slice 3).
