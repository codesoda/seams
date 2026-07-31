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
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Records slice 2 of the #344 webhook membership consolidation: the member_added handler's route-owned transaction was replaced by the seam-0008 composed op, so the webhook write path stops managing its own tx and inherits the op's semantics and error contract."
summary: "handle_organization_member_added now writes membership through OrgRepo::upsert_webhook_member in RefreshProviderRole mode, implemented per plan."
key_points:
  - "Single-file swap in `crates/relay-api/src/routes/webhooks.rs` (+15/-39); no other file, no `.sqlx` change, no test change."
  - "Four per-stage error strings collapsed to one message per plan D1; no verification run exercises that failure path."
  - "Slice 3 (`auto_join_installation_sender` / `PreserveExistingActive`) stays blocked on user confirmation."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "All 8 planned commands ran and passed, including `webhook_contract_integration_tests` (125 passed, run `0009-webhook-integration-tests-20260717T091337Z-1f6d`) and paddock canonical-only (run `0009-paddock-canonical-only-20260717T091725Z-8c31`); no run covers the handler's error path or org-member webhooks at browser level."
followups:
  - "Slice 3: wire `auto_join_installation_sender` onto `PreserveExistingActive` and retire `create_user` — blocked on removed-row/concurrent-removal semantics needing user confirmation."
  - "`renamed` handler still opens its own route transaction — outside RL-301."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

When GitHub tells us someone was added to an organization, the membership row
is now written by the shared, already-tested membership operation instead of by
a transaction the webhook route opened and managed itself. Implemented per plan.
All eight planned verification commands passed, including the webhook contract
suite (125 tests) that drives the three member_added cases through the
production router.

Tier 3 — behavior change in the reviewed diff: the operator-visible failure
message for `organization.member_added` changes. Four distinct strings
(failed-at-begin / failed-at-shadow-upsert / failed-at-membership-upsert /
failed-at-commit) become one `Failed to upsert webhook member {id} in org
{org}: {DbError}`. Carried by
`crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`.
Blast radius: that text is durable and operator-facing — it is stored in
`webhook_deliveries.error_message`, logged with delivery_id and action, and
returned in the accepted response body; anyone triaging a failed delivery loses
the stage discriminator, though user id, org id, delivery id and the underlying
sqlx text remain. Success and unknown-org-noop responses are unchanged, and no
stored membership data changes on the success path. Out of scope: slice 3
(`auto_join_installation_sender`), the `renamed` handler's route transaction,
and the op itself.

## What Changed

- **Webhook route handlers**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the route-owned `state.pool().begin()` /
    `get_or_create_shadow_user_by_provider_identity_tx` /
    `upsert_user_membership_role_by_user_id_tx_with_source` / `commit` block is
    replaced by `TenantScope::new(org.id)` plus one
    `OrgRepo::upsert_webhook_member` call in
    `WebhookMembershipMode::RefreshProviderRole`, per plan (CH-006). Role still
    derives from `role_from_github_membership`; `membership_source` stays
    `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`. Scope built inline per plan D3;
    `WebhookMemberUpsertOutcome` discarded per plan D2.
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the four per-stage `map_err` strings collapse into one, per plan D1. This
    is the seam's operator-visible behavior change; see Human Summary.
  - `crates/relay-api/src/routes/webhooks.rs` (imports) — dropped
    `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db) and `UserId`
    (relay-domain); added `WebhookMemberUpsertInput`, `WebhookMembershipMode`
    (relay-db), per plan.

Payload parsing, org lookup, the success message, and the unknown-org noop
message are untouched. No schema, auth, session, or routing change. No `.sqlx`
change.

- **Tests**
  - None. No new tests were written and none were planned, per plan.

## Seam Boundary Check

- **Approved slice**: single-file swap of the member_added route transaction for
  one `OrgRepo::upsert_webhook_member` call, plus dead-import pruning; single
  commit.
- **Implemented slice**: inside it. One file staged,
  `crates/relay-api/src/routes/webhooks.rs`, +15/-39, all inside
  `handle_organization_member_added` and the file's import lists.
- **Checklist remainder**: CH-006 slice 3 —
  `auto_join_installation_sender` onto `PreserveExistingActive` and `create_user`
  retirement — is not done and remains blocked on user confirmation of that
  mode's removed-row/concurrent-removal semantics, unchanged from where seam
  0008 left it.
- **Overscope check**: Pass.

Out-of-plan and deliberately not fixed: the `renamed` handler still opens its
own route transaction, per plan (outside RL-301).

## Tier and Gate Check

- **Approved tier**: Tier 3 — production webhook membership write path.
- **Actual diff tier**: still Tier 3, same surface, no new tier-driving surface.
  Byte parity was intended, and the collapsed error text is a real, plan-accepted
  behavior delta rather than a new one.
- **Gate status**: the plan cleared reviewer plus human `/discuss` before
  implementation. This report requires report-reviewer approval plus human
  `/discuss` approval before the final commit and any publication.
- **Risk alignment**: the one risk carrying a `Agent must confirm with user`
  decision level (D1 error-mapping collapse) was confirmed at the Tier 3 human
  plan gate and is now realised in the diff exactly as accepted; nothing in the
  implementation raised a new confirm-with-user decision.

## Production Deploy Safety

Stacked PR on #421, targeting
`feat/rl301-ch-004-selector-staleness-fallback`; must not merge ahead of its
parent. No migration, no `.sqlx` change, no config change — deploy safety is
ordinary code rollout, and the change is forward/backward compatible at the
database level.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

Untracked and not staged: `agent-tests/paddock.config.worktree.toml` (local
harness config, still present in the worktree).

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output (`0009-fmt-check-20260717T091214Z-5e2a`).
- `cargo test -p relay-api` — passed; unit suites compile and pass with pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`).
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` — passed, 125 passed / 0 failed, including the three member_added tests (success DB-state and provenance, removed-then-added reactivation, unknown-org noop) (`0009-webhook-integration-tests-20260717T091337Z-1f6d`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`).
- `git status --short .sqlx/` — passed, empty output, no `.sqlx` change (`0009-sqlx-status-check-20260717T091612Z-d09b`).
- `cargo doc --no-deps --workspace` — passed, exit 0, no new warnings referencing `webhooks.rs` (`0009-cargo-doc-20260717T091620Z-4a8e`).
- `git diff --check` — passed, exit 0, clean (`0009-git-diff-check-20260717T091709Z-e6f2`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — PASSED, 5 ok / 0 warn / 0 failed / 0 skipped / 1 setup, exit 0; paddock run `20260717-091725-266-b3d9`, report at `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md` (`0009-paddock-canonical-only-20260717T091725Z-8c31`).

Every command in the plan's verification list ran. Not covered:

- **The handler's failure path.** No run in the evidence exercises an error from
  `OrgRepo::upsert_webhook_member`, so the new collapsed error message — the
  seam's operator-visible behavior change — is unverified by test. Its shape is
  reviewed by reading, not proven by a run.
- **Org member webhooks at browser level.** The mandatory Tier 3 paddock run
  drives GitHub OAuth login/onboarding and no suite in `agent-tests/` exercises
  org member webhooks; it is a drift-regression guard only, per plan. Flow-level
  proof for this handler is the contract integration suite above.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Collapsed error mapping drops the begin/shadow/membership/commit stage discriminator from durable operator-visible error text | Delivery-failure triage loses the failing stage; user id, org id, delivery id and sqlx text remain | Agent must confirm with user | Addressed in this seam as accepted at the Tier 3 human plan gate — realised in the diff, and not exercised by any verification run |

Other rows unchanged from the plan.

## Manual Review Guide

- **Read closely**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — argument parity of the `WebhookMemberUpsertInput` against the removed
    inline calls, in particular that `role` still comes from
    `role_from_github_membership` and `membership_source` is still
    `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`. Parity here is the whole seam.
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the single `map_err`. This is the only untested new code path; judge the
    message on whether it is enough to triage a failed delivery without the
    stage discriminator.
  - `crates/relay-api/src/routes/webhooks.rs` (imports) — confirm the three
    removed symbols have no remaining use in the file.
- **Local verification**
  - Behavior evidence is run
    `0009-webhook-integration-tests-20260717T091337Z-1f6d`; the drift guard is
    run `0009-paddock-canonical-only-20260717T091725Z-8c31` with its report at
    `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`. Both are
    recorded — read them rather than re-deriving commands.
  - `agent-tests/paddock.config.worktree.toml` is untracked in the worktree and
    must not appear in the commit.

## If Approved

- Proposed commit message:

```
feat(relay-api): route member_added webhook through upsert_webhook_member

Replace handle_organization_member_added's route-owned transaction with a
single OrgRepo::upsert_webhook_member call in RefreshProviderRole mode, and
prune the imports the inline block needed.

Operator-visible change: the four per-stage error strings collapse to one
"Failed to upsert webhook member {id} in org {org}: {DbError}" message, which
is what lands in webhook_deliveries.error_message, the failure log, and the
accepted response. Accepted at the Tier 3 plan gate; matches the sibling
sync_snapshot_member error contract.

RL-301 CH-006 (#344 slice 2)
```

- Next seam candidate: none ready. Slice 3
  (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user`
  retirement) is the next logical checklist work but is blocked pending user
  confirmation of that mode's removed-row/concurrent-removal semantics; it needs
  that answer before it can be planned.
