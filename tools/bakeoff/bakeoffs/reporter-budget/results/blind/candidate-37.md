---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 because the implemented diff rewires the production `organization.member_added` webhook membership write path, a behavior-bearing surface per **Approval Tiers**."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branch from `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Reports the slice-2 migration of the organization.member_added webhook handler off its route-opened transaction and onto the composed OrgRepo::upsert_webhook_member operation, so the webhook write path shares one op with the snapshot sync path."
summary: "handle_organization_member_added now writes membership through OrgRepo::upsert_webhook_member in RefreshProviderRole mode, replacing the route-owned transaction."
key_points:
  - "Single-file swap in `crates/relay-api/src/routes/webhooks.rs` (+15/-39); implemented per plan, no divergence."
  - "Four per-stage error strings collapsed to one durable operator-visible message, per plan D1."
  - "No paddock suite exercises org member webhooks; contract integration tests are the only flow-level proof."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "All eight planned commands ran and passed, including 125 webhook contract integration tests and the Tier 3 paddock canonical-only run."
followups:
  - "Slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) still blocked on removed-row/concurrent-removal semantics needing user confirmation."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

GitHub "member added to org" webhooks now record membership through the same
shared database operation the snapshot sync path already uses, instead of the
webhook route running its own multi-step transaction.

Implemented per plan.

Verification: all eight planned commands passed, including the 125-test webhook
contract suite and the Tier 3 browser run.

**Tier 3 — risky change in the staged diff:** the production
`organization.member_added` webhook write path changed from a route-opened
transaction (shadow-user upsert then membership-role upsert then commit) to a
single `OrgRepo::upsert_webhook_member` call in `RefreshProviderRole` mode,
carried by the What Changed entry
`crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`.
Blast radius: the failure-path error text an operator sees changes — the four
stage-specific messages become one `Failed to upsert webhook member {id} in org
{org}: {DbError}`, and that text is durable in
`webhook_deliveries.error_message`, the failure log, and the accepted response
body. Membership rows written on success are intended byte-parity with the old
block; success and unknown-org responses are unchanged. Out of scope: slice 3
(`auto_join_installation_sender`), the `renamed` handler's route transaction,
and the operation itself.

## What Changed

- **Webhook handlers**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — replaced the route-owned `state.pool().begin()` /
    `get_or_create_shadow_user_by_provider_identity_tx` /
    `upsert_user_membership_role_by_user_id_tx_with_source` / `commit` block
    with `TenantScope::new(org.id)` plus one `OrgRepo::upsert_webhook_member`
    call in `WebhookMembershipMode::RefreshProviderRole`; per plan. Advances
    CH-006. Role still derives from the existing
    `role_from_github_membership`; `membership_source` stays
    `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`; the returned
    `WebhookMemberUpsertOutcome` is discarded per plan D2; scope is constructed
    inline per plan D3.
  - Same symbol — the four per-stage `map_err` strings collapse to one
    `Failed to upsert webhook member {} in org {}: {e}`, per plan D1. This is
    the seam's only operator-visible behavior change; it is durable in
    `webhook_deliveries.error_message`. Payload parsing, org lookup, the
    success message, and the unknown-org noop message are untouched.
- **Imports**
  - `crates/relay-api/src/routes/webhooks.rs` — dropped
    `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db) and
    `UserId` (relay-domain); added `WebhookMemberUpsertInput`,
    `WebhookMembershipMode`; per plan.
- **Tests** — none added; per plan, the three existing member_added tests in
  `webhook_contract_integration_tests` plus the operation's own suite from seam
  0008 are the coverage.

No schema, auth, session, or routing change. No `.sqlx` change — no SQL string
moved.

## Seam Boundary Check

- **Approved slice**: single-file swap of `handle_organization_member_added`'s
  inline transaction for one `OrgRepo::upsert_webhook_member` call, plus
  dead-import pruning; single commit.
- **Implemented slice**: inside it. One file staged,
  `crates/relay-api/src/routes/webhooks.rs`, +15/-39, all within that function
  and the file's import lists.
- **Checklist remainder**: CH-006 slice 3 —
  `auto_join_installation_sender` onto `PreserveExistingActive` and `create_user`
  retirement — is not started; it remains blocked on the
  `PreserveExistingActive` removed-row/concurrent-removal semantics gap that
  needs user confirmation.
- **Overscope check**: Pass. The `renamed` handler's route transaction was left
  untouched as planned.

## Tier and Gate Check

- **Approved tier**: Tier 3 — production webhook membership write path.
- **Actual diff tier**: still Tier 3. No new tier-driving surface; the diff
  touches exactly the declared handler and adds no schema, auth, or billing
  surface.
- **Gate status**: the plan cleared reviewer plus human `/discuss` before
  implementation. This report still requires report-reviewer approval plus
  human `/discuss` approval before the final commit and any publication.
- **Risk alignment**: the one plan risk rated **Agent must confirm with user**
  — collapsed error mapping dropping the stage discriminator — was accepted at
  the Tier 3 human plan gate and is implemented exactly as accepted. No
  implementation-time risk changed decision level.

## Production Deploy Safety

Stacked PR on #421, targeting
`feat/rl301-ch-004-selector-staleness-fallback`; nothing merges to the trunk
from this seam alone. No migration, no schema change, no `.sqlx` change — the
diff is deploy-safe in either order relative to the seam-0008 operation, which
is already committed at `5b9e3c2f8`.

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
  — passed, 125 passed / 0 failed, including the three member_added tests
  (success DB-state and provenance, removed-then-added reactivation, unknown-org
  noop) (`0009-webhook-integration-tests-20260717T091337Z-1f6d`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall:
  PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`).
- `git status --short .sqlx/` — passed, empty output
  (`0009-sqlx-status-check-20260717T091612Z-d09b`).
- `cargo doc --no-deps --workspace` — passed, exit 0, no new warnings
  referencing `webhooks.rs` (`0009-cargo-doc-20260717T091620Z-4a8e`).
- `git diff --check` — passed, exit 0, clean
  (`0009-git-diff-check-20260717T091709Z-e6f2`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  PASSED; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup, exit 0; paddock run
  `20260717-091725-266-b3d9`, report at
  `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`
  (`0009-paddock-canonical-only-20260717T091725Z-8c31`).

**Not covered.** The paddock canonical-only run drives GitHub OAuth
login/onboarding, not org member webhooks; no suite in `agent-tests/` exercises
`organization.member_added`. That run is a drift-regression guard only, so the
migrated handler has no browser-level coverage — its flow-level proof is the
contract integration suite
(`0009-webhook-integration-tests-20260717T091337Z-1f6d`) alone. This matches the
plan's test plan; it is not a new gap, but it does mean the Tier 3 e2e evidence
does not touch the changed code path.

No verification command from the plan was skipped.

## Risk Matrix

Unchanged from the plan, except for the residual below.

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Migrated write path differs behaviorally from the removed inline block in a way the contract tests do not assert | Silent membership-row divergence on production webhooks, with no browser-level suite to catch it | Agent may decide | Addressed in this seam by argument parity plus `0009-webhook-integration-tests-20260717T091337Z-1f6d`; residual accepted — no e2e coverage exists for this path |

## Deferred Cleanup

None in this seam's diff. The `renamed` handler still owns a route-level
transaction; it is outside RL-301 and was flagged, not fixed, per plan.

## Manual Review Guide

- **Read closely**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the argument list passed to `WebhookMemberUpsertInput`. Parity with the
    removed inline calls is the whole seam: `external_user_id`,
    `external_username` from `user_payload.login`, `role` from
    `role_from_github_membership`, and
    `membership_source: ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`.
  - Same symbol — the single `map_err`. Confirm the accepted loss of the
    begin/shadow/membership/commit discriminator is what you approved at the
    plan gate, and that the surviving message still carries user id, org id, and
    the underlying sqlx text for triage.
- **Local verification**
  - Evidence for every planned command is recorded above; re-running is
    optional. If you re-run one, use
    `0009-webhook-integration-tests-20260717T091337Z-1f6d`'s command — it is the
    only run that executes the changed path.
- **Browser / UI verification**
  - Not applicable to this change. The recorded paddock run
    (`0009-paddock-canonical-only-20260717T091725Z-8c31`) covers OAuth
    login/onboarding, not this handler.

## If Approved

- Proposed commit message:

```
feat(relay-api): migrate member_added webhook onto upsert_webhook_member

Replace handle_organization_member_added's route-opened transaction with a
single OrgRepo::upsert_webhook_member call in RefreshProviderRole mode, and
prune the imports the inline block owned. The four per-stage error strings
collapse to one message, accepted at the Tier 3 plan gate.

Refs RL-301 CH-006 (#344 slice 2)
```

- Next seam candidate: none ready. CH-006 slice 3
  (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user`
  retirement) is the next logical item but stays blocked until the user confirms
  `PreserveExistingActive`'s removed-row and concurrent-removal semantics; route
  back to the coordinator for that question before planning it.
