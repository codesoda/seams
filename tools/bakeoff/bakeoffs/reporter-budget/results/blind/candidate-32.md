---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires production organization.member_added webhook membership write path; intended byte parity, but a parity error is a Tier 3 behavior change."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: stacked_pr
seam_pr_shape: "Stack on PR #421 targeting feat/rl301-ch-004-selector-staleness-fallback"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8 (current HEAD); PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: ".seams/RL-301/0009-CH-006-member-added-migration-plan.md"
description: "Delta report for seam 0009: migrated handle_organization_member_added to use OrgRepo::upsert_webhook_member in RefreshProviderRole mode, collapsing four-stage inline transaction to single composed operation call."
summary: "Implemented per plan; all verifications passed; no divergence."
key_points:
  - "Single-file change: crates/relay-api/src/routes/webhooks.rs (+15/-39)"
  - "Swapped inline transaction block for OrgRepo::upsert_webhook_member call; error mapping collapsed per plan D1"
  - "125 webhook contract integration tests passed (includes three member_added cases)"
  - "Paddock canonical-only run passed (run 20260717-091725-266-b3d9)"
  - "No .sqlx changes; all verification commands passed"
changed_files:
  - "crates/relay-api/src/routes/webhooks.rs"
verification_summary: "All verification commands passed: fmt check, unit tests, webhook integration tests, changed-sweep, .sqlx status, cargo doc, git diff check, paddock canonical-only."
followups: []
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 — Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the full reviewable body.

## Human Summary

The handler for organization.member_added webhooks now uses the composed `OrgRepo::upsert_webhook_member` operation in `RefreshProviderRole` mode instead of an inline multi-stage transaction, reducing the handler's transaction responsibility to a single operation call.

Implemented per plan. The four granular per-stage error strings collapsed into a single `Failed to upsert webhook member {id} in org {org}: {DbError}` message per design decision D1, already confirmed at the Tier 3 human plan gate.

All verification ran: unit tests passed (`0009-unit-tests-api-20260717T091219Z-b84c`), webhook contract integration tests passed with 125 tests including the three member_added cases (`0009-webhook-integration-tests-20260717T091337Z-1f6d`), and paddock canonical-only run passed (`0009-paddock-canonical-only-20260717T091725Z-8c31`).

**Tier 3 exact change:** `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` now calls `OrgRepo::upsert_webhook_member(&scope, state.pool(), WebhookMemberUpsertInput { external_user_id, external_username: &user_payload.login, role, membership_source: ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE, mode: WebhookMembershipMode::RefreshProviderRole })` in place of the four-call inline transaction (`state.pool().begin()` → shadow-user upsert → membership-role upsert → `commit`). Error message changes from four discriminated stage strings to a single collapsed message, stored in `webhook_deliveries.error_message` and returned in accepted responses; blast radius is operator-visible error text and triage context (user id, org id, delivery id, underlying sqlx text retained). Out of scope: slice 3 (PreserveExistingActive mode, auto_join_installation_sender wiring, create_user retirement), the renamed handler's route tx.

## What Changed

**Routes and handlers:**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — replaced inline transaction block with `TenantScope::new(org.id)` + one `OrgRepo::upsert_webhook_member` call, mode `RefreshProviderRole`, per plan. Outcome discarded per design decision D2.
- Error mapping: four per-stage `map_err` strings removed; single collapsed `map_err` now wraps whatever `DbError` the operation propagates, per design decision D1 (confirmed at Tier 3 human plan gate).
- Payload parsing, org lookup, role derivation, success/noop messages untouched.

**Imports:**
- Removed: `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db), `UserId` (relay-domain).
- Added: `WebhookMemberUpsertInput`, `WebhookMembershipMode` (relay-db).

## Seam Boundary Check

**Approved slice:** single-file change — `handle_organization_member_added` route-opened transaction block swap for `OrgRepo::upsert_webhook_member` call in `RefreshProviderRole` mode, plus dead-import pruning.

**Implemented slice:** staged diff is one file, `crates/relay-api/src/routes/webhooks.rs` (+15/-39), all inside the handler and import lists. Matches approved slice.

**Checklist remainder:** slice 3 remains blocked where seam 0008 left it — `PreserveExistingActive` removed-row/concurrent-removal semantics gap requires user confirmation before `auto_join_installation_sender` wiring; not planned yet. The `renamed` handler's route transaction is out of scope (flagged in plan, not fixed).

**Overscope check:** Pass.

## Tier and Gate Check

**Approved tier:** Tier 3 — rewires production `organization.member_added` webhook membership write path; intended byte parity, but a parity error is a Tier 3 behavior change. Gated on reviewer + human `/discuss` before implementation (satisfied per plan) and report-reviewer + human `/discuss` before commit.

**Actual diff tier:** Tier 3 still applies. The staged diff remains a single-file handler and import update; no new surfaces introduced.

**Gate status:** Plan gate satisfied (reviewer + `/discuss` human pre-implementation). Report gate open pending review; requires report-reviewer verdict and human `/discuss` approval before final commit and any publication per Tier 3 policy.

**Risk alignment:** Design decision D1 (collapsed error mapping stage discriminator loss) was evaluated in the plan's risk table and accepted. Status in plan: "Surfaced — loss is real and explicit; acceptance case in D1; confirmed at the Tier 3 human plan gate." Addressed in this seam.

## Production Deploy Safety

Merged via stacked PR strategy per approved merge_strategy (PR #421 target; branch from `5b9e3c2f8`); production deploy safety is standard stacked-PR pre-merge CI and review gates.

## Staged Files

```
crates/relay-api/src/routes/webhooks.rs
```

## Verification Completed

- `cargo fmt --check` (run `0009-fmt-check-20260717T091214Z-5e2a`) — passed, exit 0, no output.
- `cargo test -p relay-api` (run `0009-unit-tests-api-20260717T091219Z-b84c`) — passed; unit suites compile and pass with pruned imports.
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` (run `0009-webhook-integration-tests-20260717T091337Z-1f6d`) — passed; 125 passed, 0 failed; includes the three member_added tests (success DB-state/provenance, removed-then-added reactivation, unknown-org noop).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` (run `0009-changed-sweep-20260717T091448Z-73ce`) — passed; Overall: PASS (relay-api).
- `git status --short .sqlx/` (run `0009-sqlx-status-check-20260717T091612Z-d09b`) — passed; empty output — no `.sqlx` change.
- `cargo doc --no-deps --workspace` (run `0009-cargo-doc-20260717T091620Z-4a8e`) — passed; exit 0; no new warnings referencing webhooks.rs.
- `git diff --check` (run `0009-git-diff-check-20260717T091709Z-e6f2`) — passed; exit 0, clean.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` (run `0009-paddock-canonical-only-20260717T091725Z-8c31`) — PASSED; paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0.

Webhook contract integration tests drive the production router end-to-end and pin the member_added handler semantics; the three member_added contract tests (success, reactivation, unknown-org) are exercised by the integration suite. No new tests written per plan (test plan justifies coverage via existing contract suite + op test suite from seam 0008 + paddock canonical-only). No paddock suite in `agent-tests/` exercises org member webhooks directly, so contract integration tests are the flow-level proof.

## Manual Review Guide

**Read closely:**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — the single `OrgRepo::upsert_webhook_member` call and its `WebhookMemberUpsertInput` construction. Verify argument names and field assignments match line-by-line argument parity from plan Discovery.
- `crates/relay-api/src/routes/webhooks.rs:map_err` block — the collapsed error message and verify it matches the design D1 acceptance case (`Failed to upsert webhook member {id} in org {org}: {DbError}`).
- Import list changes — verify the removed symbols (`ProviderUserIdentityInput`, `ShadowUserUpsertInput`, `UserId`) are no longer referenced elsewhere in the file (per-symbol grep, caught by unit tests regardless).

**Local verification:**
- Start from a clean worktree checked out to `feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8`.
- Fetch or pull `feat/rl301-ch-006-member-added-migration` (seam 0009).
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` — expect 125 passed, 0 failed.
- `git status --short .sqlx/` — expect empty output.

## If Approved

**Proposed commit message:**

```
seam(RL-301, CH-006): Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Replaces inline four-stage transaction in handle_organization_member_added with
single OrgRepo::upsert_webhook_member call in RefreshProviderRole mode. Error
mapping collapses four per-stage discriminators to single operator-visible
message (confirmed at Tier 3 human plan gate). Removes ProviderUserIdentityInput,
ShadowUserUpsertInput, UserId imports; adds WebhookMemberUpsertInput,
WebhookMembershipMode. Outcome discarded (always true in RefreshProviderRole).
All verification passed: 125 webhook contract tests, paddock canonical-only
(run 20260717-091725-266-b3d9), cargo fmt/doc/test. No .sqlx or test-file
changes. Fixes RL-301 CH-006.

Depends-on: seam 0008 (OrgRepo::upsert_webhook_member provider).
PR: #421 (stacked).
```

**Next seam candidate:** CH-007 (likely `auto_join_installation_sender` migration onto `PreserveExistingActive` mode once removed-row/concurrent-removal semantics gap resolved, per plan slice 3 blocklist).
