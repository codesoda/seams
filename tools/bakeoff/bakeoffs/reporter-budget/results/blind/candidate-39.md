---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires the production organization.member_added webhook membership write path; a parity error is a Tier 3 behavior change."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0009-CH-006-member-added-migration-plan.md"
description: "Migration of handle_organization_member_added to use OrgRepo::upsert_webhook_member in RefreshProviderRole mode; dead-import pruning."
summary: "Swapped the inline four-step tx block in handle_organization_member_added for a single OrgRepo::upsert_webhook_member call; all plan verification passed."
key_points:
  - "Single composed op replaces inline begin/shadow-upsert/membership-upsert/commit tx; four per-stage error strings collapsed to one per D1."
  - "All eight plan-prescribed verification runs passed; webhook contract integration tests 125/125, including three member_added tests."
  - "No paddock suite covers org-member webhooks; paddock canonical-only run covers GitHub OAuth only."
changed_files:
  - "crates/relay-api/src/routes/webhooks.rs"
verification_summary: "Eight runs, all passed — fmt, unit, webhook contract integration (125 tests), changed sweep, sqlx status, cargo doc, git diff --check, paddock canonical-only."
followups:
  - "CH-006 slice 3 (auto_join_installation_sender → PreserveExistingActive) remains blocked on removed-row/concurrent-removal semantics user confirmation."
next_seam: null
depends_on: ["0008"]
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 — Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Front matter above is the skim index — plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there.

## Human Summary

The `organization.member_added` webhook handler now writes membership through the shared `OrgRepo::upsert_webhook_member` op instead of an inline three-step transaction. Implemented per plan. Eight plan-prescribed verification runs all passed, including 125 webhook contract integration tests (three member_added scenarios) and a paddock canonical-only run.

**Tier 3 — exact change and blast radius:** The staged diff in `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` replaces the four-step inline tx (begin → `get_or_create_shadow_user_by_provider_identity_tx` → `upsert_user_membership_role_by_user_id_tx_with_source` → commit) with `TenantScope::new(org.id)` and one `OrgRepo::upsert_webhook_member` call in `RefreshProviderRole` mode. The four per-stage operator-visible error strings (failed-at-begin / failed-at-shadow-upsert / failed-at-membership-upsert / failed-at-commit) are replaced by a single `Failed to upsert webhook member {id} in org {org}: {e}` message; this text lands in `webhook_deliveries.error_message`, the failure log, and the accepted response body for all future `member_added` failures. Success behavior, payload parsing, org-lookup, role derivation, success message, and unknown-org noop path are untouched. Slice 3 (`auto_join_installation_sender`, `PreserveExistingActive`) and the `renamed` handler's route tx are out of scope.

## What Changed

**Webhook handler:**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — swapped inline tx block for `TenantScope::new(org.id)` + `OrgRepo::upsert_webhook_member` in `RefreshProviderRole` mode; outcome discarded per D2; single `map_err` per D1; per plan, advancing CH-006.

**Imports:**
- `crates/relay-api/src/routes/webhooks.rs` (relay-db list) — removed `ProviderUserIdentityInput`, `ShadowUserUpsertInput`; added `WebhookMemberUpsertInput`, `WebhookMembershipMode`. Removed `UserId` from relay-domain list. Per plan import pruning.

## Seam Boundary Check

- **Approved slice:** Single-file change to `crates/relay-api/src/routes/webhooks.rs` — swap inline tx block in `handle_organization_member_added` for `OrgRepo::upsert_webhook_member` plus dead-import pruning.
- **Implemented slice:** One file staged, +15/-39, entirely within `fn handle_organization_member_added` and the file's import lists. Within approved slice.
- **Checklist remainder:** CH-006 slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`) deferred; `renamed` handler's route tx is out-of-plan and untouched.
- **Overscope check:** Pass.

## Tier and Gate Check

- **Approved tier:** Tier 3 — rewires production `organization.member_added` webhook membership write path; parity error is a behavior change.
- **Actual diff tier:** Tier 3 confirmed — staged diff replaces a production webhook write path and changes durable operator-visible error text; no new tier-driving surface introduced beyond what the plan rated.
- **Gate status:** Plan gate (reviewer + human `/discuss`) completed before implementation. Report gate still required: report-reviewer approval + human `/discuss` before final commit and publication.
- **Risk alignment:** D1 error-string collapse was "Agent must confirm with user" — confirmed at the Tier 3 human plan gate; all remaining risks rated "Agent may decide," all addressed.

## Production Deploy Safety

Stacked PR targeting `feat/rl301-ch-004-selector-staleness-fallback`; deploy path per plan `merge_strategy`.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

## Verification Completed

- `cargo fmt --check` — passed (`0009-fmt-check-20260717T091214Z-5e2a`; exit 0)
- `cargo test -p relay-api` — passed (`0009-unit-tests-api-20260717T091219Z-b84c`; compiles and passes with pruned imports)
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` — passed (`0009-webhook-integration-tests-20260717T091337Z-1f6d`; 125 passed, 0 failed; includes three `member_added` tests: success DB-state/provenance, removed-then-added reactivation, unknown-org noop)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed (`0009-changed-sweep-20260717T091448Z-73ce`; Overall: PASS relay-api)
- `git status --short .sqlx/` — passed (`0009-sqlx-status-check-20260717T091612Z-d09b`; empty output, no `.sqlx` change)
- `cargo doc --no-deps --workspace` — passed (`0009-cargo-doc-20260717T091620Z-4a8e`; exit 0, no new warnings referencing `webhooks.rs`)
- `git diff --check` — passed (`0009-git-diff-check-20260717T091709Z-e6f2`; exit 0, clean)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — passed (`0009-paddock-canonical-only-20260717T091725Z-8c31`; paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped; report at `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`)

**Coverage note:** The paddock run covers GitHub OAuth login/onboarding only — no `agent-tests/` suite exercises org-member webhooks. `member_added` browser-level coverage is absent; flow-level proof is `0009-webhook-integration-tests-20260717T091337Z-1f6d`. This matches the plan's test plan note and is not a gap introduced in this seam.

**Not run:** `cargo fmt --check` prescribed as `cargo fmt --check` — run matches exactly. No plan command was skipped.

**Untracked, not staged:** `agent-tests/paddock.config.worktree.toml` (local harness config) — not part of this seam.

## Manual Review Guide

**Read closely:**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — the single `map_err` string is the only operator-visible change; confirm the four old stage-discriminator strings are absent from the file and the new message matches the D1 text accepted at the plan gate.
- Same function — confirm `WebhookMemberUpsertInput` args: `external_user_id`, `external_username: &user_payload.login`, `role` (from `role_from_github_membership`), `membership_source: ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`, `mode: WebhookMembershipMode::RefreshProviderRole`. Outcome is discarded (D2).

**Verification to cite at review:**
- Member-added flow proof: `0009-webhook-integration-tests-20260717T091337Z-1f6d` (125 passed, three `member_added` scenarios).
- Paddock coverage scope: `0009-paddock-canonical-only-20260717T091725Z-8c31` — OAuth only; no org-member browser coverage exists per plan.

## If Approved

- **Proposed commit message:** `feat(rl-301/ch-006): migrate handle_organization_member_added to OrgRepo::upsert_webhook_member (slice 2)`
- **Next seam candidate:** CH-006 slice 3 — wire `auto_join_installation_sender` to `OrgRepo::upsert_webhook_member` in `PreserveExistingActive` mode; blocked on user confirmation of removed-row/concurrent-removal semantics before planning can begin.
