---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 because the implemented diff rewires the production `organization.member_added` webhook membership write path, per **Approval Tiers**."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Slice 2 of #344 moves the org member_added webhook handler off its route-opened transaction and onto the composed OrgRepo::upsert_webhook_member op, so the membership write path has one owner and matches the sibling snapshot path."
summary: "handle_organization_member_added now writes through OrgRepo::upsert_webhook_member in RefreshProviderRole mode, with the four per-stage error strings collapsed to one."
key_points:
  - "One file, +15/-39; intended byte parity on the write, per plan."
  - "Operator-visible failure text collapses to a single message; no run exercises that failure path."
  - "Slice 3 (`auto_join_installation_sender`) stays blocked on PreserveExistingActive removed-row semantics."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "Eight runs, all passed: fmt, relay-api unit, webhook contract integration (125 passed), changed-sweep, `.sqlx` status, cargo doc, diff check, paddock canonical-only."
followups:
  - "Slice 3: wire `auto_join_installation_sender` to `PreserveExistingActive` once removed-row/concurrent-removal semantics are confirmed with the user."
  - "`renamed` handler still owns a route-level tx (outside RL-301)."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

The GitHub `organization.member_added` webhook now records membership through the
shared org-membership operation instead of its own hand-rolled transaction, the
same operation the snapshot sync path already uses.

Implemented per plan.

Verification: eight commands ran and all passed, including the webhook contract
integration suite (125 tests) and the mandatory Tier 3 paddock canonical-only run.

**Tier 3 — behavior change in the staged diff:** when the membership write
fails, the operator-visible error text changes from one of four stage-specific
strings (begin / shadow-upsert / membership-upsert / commit) to the single
message `Failed to upsert webhook member {id} in org {org}: {DbError}`. It is
carried by `crates/relay-api/src/routes/webhooks.rs:fn
handle_organization_member_added`.

**Blast radius:** that text is durable and operator-facing — it is stored in
`webhook_deliveries.error_message`, emitted in the failure log, and returned in
the accepted response body. On success nothing user-visible changes; the write
is intended byte parity and the success and unknown-org-noop messages are
untouched. No stored membership data, schema, or SQL changes. Out of scope:
slice 3 (`auto_join_installation_sender`), the `renamed` handler's route
transaction, and the op itself.

**Gap:** no run in this seam exercises the failure path, so the new error text
is unverified by test.

## What Changed

- **Webhook routes**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — replaces the route-opened `state.pool().begin()` → shadow-user upsert →
    membership-role upsert → `commit()` block with `TenantScope::new(org.id)`
    plus one `OrgRepo::upsert_webhook_member` call in
    `WebhookMembershipMode::RefreshProviderRole`; per plan (D3 for the inline
    scope, D2 for discarding `WebhookMemberUpsertOutcome`). Advances CH-006.
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the four per-stage `map_err` strings are gone; one collapsed `map_err`
    wraps the `DbError` the op propagates, per plan D1. This is the seam's only
    intended behavior change. Advances CH-006.
  - `crates/relay-api/src/routes/webhooks.rs` (imports) — dropped
    `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db) and `UserId`
    (relay-domain); added `WebhookMemberUpsertInput`, `WebhookMembershipMode`;
    per plan.

No other file changed. No test file changed — per plan, no new tests.

## Seam Boundary Check

- **Approved slice**: single-file swap of the `member_added` route tx block for
  one `OrgRepo::upsert_webhook_member` call in `RefreshProviderRole` mode, plus
  dead-import pruning.
- **Implemented slice**: inside it — one file, +15/-39, all inside
  `handle_organization_member_added` and the file's import lists.
- **Checklist remainder**: CH-006 slice 3
  (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user`
  retirement) is untouched and still blocked on the removed-row/
  concurrent-removal semantics question that needs user confirmation. The
  `renamed` handler's route tx is out of RL-301 and was flagged, not fixed.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — production webhook write path.
- **Actual diff tier**: still Tier 3; no new tier-driving surface. No schema,
  auth, billing, or Temporal surface is touched, and `.sqlx/` is unchanged
  (`0009-sqlx-status-check-20260717T091612Z-d09b`).
- **Gate status**: the plan gate (reviewer + human `/discuss`) is already
  satisfied. This report still requires report-reviewer approval plus human
  `/discuss` approval before the final commit and any publication.
- **Risk alignment**: the one risk needing user confirmation — collapsed error
  mapping dropping the stage discriminator — was accepted at the Tier 3 human
  plan gate and the diff implements exactly that acceptance. The human
  pre-commit gate is the last check on it, because no test asserts either the
  old or the new error text.

## Production Deploy Safety

Stacked PR: targets `feat/rl301-ch-004-selector-staleness-fallback`, not `main`,
and must not land ahead of PR #421. No migration and no `.sqlx` change, so there
is no deploy-order constraint beyond the stack order.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

Untracked and deliberately not staged:
`agent-tests/paddock.config.worktree.toml` (local harness config).

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output
  (`0009-fmt-check-20260717T091214Z-5e2a`).
- `cargo test -p relay-api` — passed; unit suites compile and pass with the
  pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`).
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests`
  — passed; 125 passed, 0 failed, including the three `member_added` tests
  (success DB-state with provenance, removed-then-added reactivation,
  unknown-org noop)
  (`0009-webhook-integration-tests-20260717T091337Z-1f6d`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed; Overall:
  PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`).
- `git status --short .sqlx/` — passed; empty output
  (`0009-sqlx-status-check-20260717T091612Z-d09b`).
- `cargo doc --no-deps --workspace` — passed, exit 0; no new warnings
  referencing `webhooks.rs` (`0009-cargo-doc-20260717T091620Z-4a8e`).
- `git diff --check` — passed, exit 0, clean
  (`0009-git-diff-check-20260717T091709Z-e6f2`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  PASSED; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup, exit 0
  (`0009-paddock-canonical-only-20260717T091725Z-8c31`); paddock run
  `20260717-091725-266-b3d9`, report at
  `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`.

Not covered:

- The failure path is untested. No run asserts the collapsed error message, and
  none asserted the four strings it replaces. The Tier 3 behavior change in this
  seam therefore has no automated proof — only the human gate.
- No browser-level coverage of `member_added`. The paddock canonical-only suite
  drives GitHub OAuth login/onboarding, so it is a drift-regression guard here,
  not `member_added` coverage. The flow-level proof is the webhook contract
  integration suite.
- Argument parity between the op call and the removed inline block was
  established by plan-time inspection, not by a run that compares them.

## Manual Review Guide

- **Read closely**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the `WebhookMemberUpsertInput` field-by-field against the deleted inline
    calls: `external_user_id`, `external_username` from `user_payload.login`,
    `role` from the untouched `role_from_github_membership`, and
    `membership_source` = `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`. A wrong
    argument here is a silent membership-data change that the passing tests
    would not necessarily catch.
  - Same function — the single `map_err`. Confirm the message keeps the user id
    and org id, since that is the triage context the stage discriminator no
    longer provides.
- **Local verification**
  - Re-running is not required: the recorded runs above cover the seam. If you
    do re-run, `0009-webhook-integration-tests-20260717T091337Z-1f6d` is the one
    that matters for this handler.

## If Approved

- Proposed commit message:

  ```
  RL-301 0009 (CH-006): migrate member_added onto OrgRepo::upsert_webhook_member

  Swap the route-owned transaction in handle_organization_member_added for a
  single OrgRepo::upsert_webhook_member call in RefreshProviderRole mode and
  prune the now-dead imports. Write arguments are unchanged; the four per-stage
  error strings collapse to one message, accepted at the Tier 3 plan gate.
  ```

- Next seam candidate: none ready. Slice 3
  (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user`
  retirement) stays blocked until the removed-row/concurrent-removal semantics
  of that mode are confirmed with the user.
