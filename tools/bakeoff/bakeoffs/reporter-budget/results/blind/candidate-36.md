---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires the production organization.member_added webhook membership write path; a parity error is exactly a Tier 3 behavior change."
checklist_ids: ["CH-006"]
branch: feat/rl301-ch-006-member-added-migration
pr_strategy: stacked_pr
seam_pr_shape: single
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Seam 0009 report: migration of handle_organization_member_added from an inline route tx block to OrgRepo::upsert_webhook_member in RefreshProviderRole mode, plus dead-import pruning."
summary: "Migrated handle_organization_member_added onto the composed op per plan; all 8 planned verification commands passed."
key_points:
  - "Inline tx block replaced with OrgRepo::upsert_webhook_member in RefreshProviderRole mode."
  - "Four per-stage error strings collapsed to one map_err; confirmed at Tier 3 human plan gate."
  - "125 webhook contract integration tests passed, including the three member_added tests."
  - "Slice 3 (auto_join_installation_sender → PreserveExistingActive) remains blocked pending user confirmation."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "All 8 planned verification commands passed: fmt, unit, integration (125 tests), changed sweep, sqlx status, doc, diff check, paddock canonical-only."
followups:
  - "CH-006 slice 3: auto_join_installation_sender migration blocked on user confirmation of removed-row/concurrent-removal semantics."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 — Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Front matter above is the skim index — plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there.

## Human Summary

The `organization.member_added` webhook handler now writes membership through `OrgRepo::upsert_webhook_member` in `RefreshProviderRole` mode instead of a private transaction block; dead imports pruned. Implemented per plan. All 8 planned verification commands passed; 125 webhook contract integration tests green, including the three member_added tests that drive the production router end-to-end.

**Tier 3 change in the staged diff:** `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — the handler's failure error text now reads `Failed to upsert webhook member {id} in org {org}: {DbError}` (a single collapsed `map_err`) instead of one of four stage-discriminated strings (begin / shadow-upsert / membership-upsert / commit). This text is stored in `webhook_deliveries.error_message`, emitted to the failure log, and returned in the accepted response body for future failures. Success and unknown-org-noop messages are unchanged. No schema migration; no user-visible behavior change on success; no change to the accepted response shape. Slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`) is out of scope and remains blocked.

## What Changed

**Webhook handler — CH-006**

- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — route-owned tx block removed; replaced with `TenantScope::new(org.id)` (per plan D3) and one `OrgRepo::upsert_webhook_member` call, mode `RefreshProviderRole`, args `external_user_id` / `user_payload.login` / `role` (from existing `role_from_github_membership`) / `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`. `WebhookMemberUpsertOutcome` discarded per plan D2.
- Same function — four per-stage `map_err` strings removed; replaced with a single `map_err` producing `Failed to upsert webhook member {} in org {}: {e}` per plan D1. Stage-discriminator loss accepted at the Tier 3 human plan gate. Everything before the swap point (payload parsing, org lookup, role derivation) and after it (success message, unknown-org noop) is untouched.

**Imports — CH-006**

- Same file, relay-db import list — removed `ProviderUserIdentityInput`, `ShadowUserUpsertInput`; added `WebhookMemberUpsertInput`, `WebhookMembershipMode`. relay-domain list — removed `UserId`. Per plan.

## Seam Boundary Check

- **Approved slice:** Single-file change to `crates/relay-api/src/routes/webhooks.rs` — swap inline tx block for `OrgRepo::upsert_webhook_member` in `RefreshProviderRole` mode plus dead-import pruning. Non-scope: slice 3 (`auto_join_installation_sender`), the `renamed` handler's route tx, any change to the op itself.
- **Implemented slice:** Exactly one file staged, 15 insertions / 39 deletions. Diff stays inside the approved boundary.
- **Checklist remainder:** CH-006 slice 3 deferred; blocked on user confirmation of removed-row/concurrent-removal semantics for `PreserveExistingActive` mode.
- **Overscope check:** Pass. The `renamed` handler's route tx is untouched per plan.

## Tier and Gate Check

- **Approved tier:** Tier 3 — rewires the production `organization.member_added` webhook membership write path.
- **Actual diff tier:** Tier 3. The staged diff changes one handler's write path and the durable error string for future failures; no schema migration, no new auth surface, no billing or Temporal surface.
- **Gate status:** Plan gate (reviewer + human `/discuss`) cleared before implementation per plan. Report gate: report-reviewer approval + human `/discuss` required before final commit and any publication.
- **Risk alignment:** D1 carried `Agent must confirm with user`; confirmed at the Tier 3 human plan gate (recorded in plan risk table, status "Surfaced — confirmed"). Remaining risk rows unchanged from plan.

## Production Deploy Safety

Stacked PR targeting `feat/rl301-ch-004-selector-staleness-fallback`; no deploy until the base branch merges. No schema migration, no feature flag required.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

Untracked, not staged: `agent-tests/paddock.config.worktree.toml` (local harness config; not part of this seam).

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0009-fmt-check-20260717T091214Z-5e2a`)
- `cargo test -p relay-api` — passed; compiles with pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`)
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` — 125 passed, 0 failed; includes the three member_added tests (success DB-state/provenance, removed-then-added reactivation, unknown-org noop) (`0009-webhook-integration-tests-20260717T091337Z-1f6d`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — Overall: PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`)
- `git status --short .sqlx/` — empty; no `.sqlx` change (`0009-sqlx-status-check-20260717T091612Z-d09b`)
- `cargo doc --no-deps --workspace` — passed, exit 0; no new warnings referencing webhooks.rs (`0009-cargo-doc-20260717T091620Z-4a8e`)
- `git diff --check` — clean, exit 0 (`0009-git-diff-check-20260717T091709Z-e6f2`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — 5 ok, 0 failed; run `20260717-091725-266-b3d9`; report at `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md` (`0009-paddock-canonical-only-20260717T091725Z-8c31`)

Coverage note: No suite in `agent-tests/` exercises org member webhooks directly (grep of `agent-tests/*.test.toml` for member_added: none). Member_added flow coverage is entirely the webhook contract integration tests. The paddock run is the Tier 3 mandatory drift-regression guard on the canonical OAuth path, not a member_added flow test.

## Manual Review Guide

**Read closely**

- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — confirm `WebhookMembershipMode::RefreshProviderRole` is passed (not `PreserveExistingActive`, which is the slice 3 mode); confirm the single `map_err` message matches `Failed to upsert webhook member {} in org {}: {e}`; confirm no stage-discriminated error string remains in this function.
- Same file — confirm the `renamed` handler's transaction block is untouched; it appears in the same file and must not have been altered.

**Local verification**

Run `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` from a clean state (same command as `0009-webhook-integration-tests-20260717T091337Z-1f6d`). Expect 125 passed, 0 failed.

## If Approved

Proposed commit message:
```
feat(rl301/ch-006): migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Replaces the handler's inline tx block (begin → shadow upsert → membership
upsert → commit) with TenantScope::new(org.id) and a single
OrgRepo::upsert_webhook_member call in RefreshProviderRole mode.

Prunes ProviderUserIdentityInput, ShadowUserUpsertInput (relay-db) and
UserId (relay-domain); adds WebhookMemberUpsertInput, WebhookMembershipMode.
Outcome discarded (D2). Error mapping collapsed to a single map_err per D1,
confirmed at the Tier 3 human plan gate.

RL-301 CH-006 slice 2. Slice 3 (auto_join_installation_sender →
PreserveExistingActive) remains blocked pending user confirmation of
removed-row/concurrent-removal semantics.
```

Next seam candidate: CH-006 slice 3 — `auto_join_installation_sender` migration to `PreserveExistingActive` mode; requires user confirmation before planning can begin.
