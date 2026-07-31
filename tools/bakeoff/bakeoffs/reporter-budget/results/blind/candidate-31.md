---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 because the implemented diff rewires the production `organization.member_added` webhook membership write path, a behavior surface under **Approval Tiers**."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Reports the implementation of slice 2 of #344: the org member_added webhook handler stops owning its own database transaction and calls the composed OrgRepo::upsert_webhook_member op instead, so the webhook write path and the snapshot sync path share one implementation."
summary: "handle_organization_member_added now delegates its membership write to OrgRepo::upsert_webhook_member in RefreshProviderRole mode; implemented per plan."
key_points:
  - "One file, +15/-39: route-owned tx block replaced by a single composed-op call."
  - "All eight planned verification commands ran and passed, including the webhook contract suite (125 passed)."
  - "Operator-visible failure text for this handler collapses to one message; per-stage discriminator is gone, accepted at the plan gate."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "All 8 planned commands passed: fmt, relay-api unit, webhook contract integration (125 passed), changed sweep, .sqlx status, cargo doc, git diff --check, paddock canonical-only. No paddock suite covers org member webhooks."
followups:
  - "Slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) stays blocked on the removed-row/concurrent-removal semantics question; needs user confirmation before it can be planned."
  - "`renamed` handler still owns a route-level tx; out of RL-301 scope, flagged not fixed."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

When GitHub tells us someone was added to an organization, the service now
records that membership through the same shared routine the snapshot sync
already uses, instead of driving its own multi-step database transaction.
Implemented per plan; no divergence.
Verification: all eight planned commands passed, including the webhook contract
integration suite (125 tests) and the mandatory browser-level canonical-only run.
One accepted consequence: when that write fails, the operator-visible error text
is now a single message instead of four stage-specific ones.

**Tier 3 — risky change in the staged diff.** The webhook write path for
`organization.member_added` changed: the route no longer opens its own
transaction and no longer calls the shadow-user upsert and the membership-role
upsert as two separate statements; it makes one `upsert_webhook_member` call in
`RefreshProviderRole` mode. Carried by the What Changed entry
`crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`.
Blast radius: membership rows written by this webhook (arguments are intended
byte-parity with the removed block), plus the durable failure text stored in
`webhook_deliveries.error_message`, emitted in the failure log, and returned in
the accepted response body for this action — that text loses its
begin/shadow/membership/commit stage discriminator. Success and unknown-org
responses are unchanged. Out of scope: the `renamed` handler's route
transaction, `auto_join_installation_sender` (slice 3), and the op itself.

## What Changed

- **Webhook route behavior**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` —
    replaced the route-owned `state.pool().begin()` /
    `get_or_create_shadow_user_by_provider_identity_tx` /
    `upsert_user_membership_role_by_user_id_tx_with_source` / `commit` sequence
    with `TenantScope::new(org.id)` plus one `OrgRepo::upsert_webhook_member`
    call in `WebhookMembershipMode::RefreshProviderRole`. Advances CH-006. Per
    plan, including D3 (inline scope construction) and D2 (outcome discarded).
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` —
    the four per-stage `map_err` strings are replaced by one
    `Failed to upsert webhook member {} in org {}: {e}`. Per plan D1. This is
    the seam's only operator-visible behavior change; see Human Summary for
    blast radius.
- **Imports**
  - `crates/relay-api/src/routes/webhooks.rs` — dropped
    `ProviderUserIdentityInput`, `ShadowUserUpsertInput` (relay-db) and `UserId`
    (relay-domain); added `WebhookMemberUpsertInput`, `WebhookMembershipMode`.
    Per plan.
- **Tests**
  - None. Per plan: no new tests; the three existing member_added contract
    tests plus seam 0008's op suite carry the proof.

Payload parsing, org lookup, `role_from_github_membership` derivation, the
success message, and the unknown-org noop message are untouched.

## Seam Boundary Check

- **Approved slice**: single-file swap of the `member_added` handler's inline tx
  block for one `OrgRepo::upsert_webhook_member` call, plus dead-import pruning.
  Single commit.
- **Implemented slice**: inside it. The staged diff is one file, +15/-39, all
  within `fn handle_organization_member_added` and the file's import lists.
- **Checklist remainder**: CH-006 slice 3 —
  `auto_join_installation_sender` onto `PreserveExistingActive` and `create_user`
  retirement. Blocked on the `PreserveExistingActive` removed-row /
  concurrent-removal semantics question; needs user confirmation before it can
  be planned.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — production webhook membership write path.
- **Actual diff tier**: still Tier 3. No new tier-driving surface: no schema
  change, no `.sqlx` change (run
  `0009-sqlx-status-check-20260717T091612Z-d09b`), no auth or routing change.
- **Gate status**: plan gate satisfied before implementation (reviewer plus
  human `/discuss`). Report gate outstanding: report-reviewer approval plus
  human `/discuss` approval required before the final commit and any push.
- **Risk alignment**: the one "Agent must confirm with user" row (D1 collapsed
  error mapping) was confirmed at the Tier 3 human plan gate, and the
  implemented diff matches what was accepted there. No risk moved level.

## Production Deploy Safety

Stacked PR per **Branching Strategy**: this branch targets
`feat/rl301-ch-004-selector-staleness-fallback` (PR #421), which must land
first. No schema or `.sqlx` change, so the diff is deployable in either order
relative to a database migration. Depends on seam 0008 (`5b9e3c2f8`), already
in the parent branch.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

`agent-tests/paddock.config.worktree.toml` is untracked local harness config,
present in the worktree and deliberately not staged.

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output
  (`0009-fmt-check-20260717T091214Z-5e2a`).
- `cargo test -p relay-api` — passed; unit suites compile and pass with the
  pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`).
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` —
  passed, 125 passed / 0 failed, including the three member_added tests: success
  DB state with snapshot provenance, removed-then-added reactivation with
  history preserved, unknown-org accepted noop
  (`0009-webhook-integration-tests-20260717T091337Z-1f6d`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall:
  PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`).
- `git status --short .sqlx/` — passed, empty output, no `.sqlx` change
  (`0009-sqlx-status-check-20260717T091612Z-d09b`).
- `cargo doc --no-deps --workspace` — passed, exit 0, no new warnings
  referencing `webhooks.rs` (`0009-cargo-doc-20260717T091620Z-4a8e`).
- `git diff --check` — passed, exit 0, clean
  (`0009-git-diff-check-20260717T091709Z-e6f2`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  PASSED, 5 ok / 0 warn / 0 failed / 0 skipped / 1 setup, exit 0
  (`0009-paddock-canonical-only-20260717T091725Z-8c31`); paddock run
  `20260717-091725-266-b3d9`, report at
  `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`.

Every command in the plan's verification list ran. Nothing was skipped.

**Not covered.** The mandatory Tier 3 paddock run drives GitHub OAuth
login/onboarding, not org member webhooks; it is a drift-regression guard here,
not member_added coverage. No suite in `agent-tests/` exercises org member
webhooks. So the flow-level proof for this handler is
`0009-webhook-integration-tests-20260717T091337Z-1f6d` only, and there is no
browser-level evidence for the migrated path. This matches the plan's stated
test strategy.

No verification exercised the new collapsed failure path — no run in the
evidence forces `upsert_webhook_member` to return a `DbError`, so the exact
text of `Failed to upsert webhook member {} in org {}: {e}` is unverified by
execution and rests on the diff read.

## Risk Matrix

Unchanged from the plan. One row is worth re-stating because it is the seam's
only accepted behavior loss.

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Collapsed error mapping drops the begin/shadow/membership/commit stage discriminator from durable operator-visible error text | Triage of a failed member_added delivery cannot tell which stage failed from `webhook_deliveries.error_message` alone | Agent must confirm with user | Accepted; confirmed at the Tier 3 human plan gate, implemented as accepted (D1). No run exercises this path |

## Manual Review Guide

- **Read closely**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` —
    the argument list of the `WebhookMemberUpsertInput` construction. The whole
    seam claims byte parity with the removed inline block; a wrong
    `membership_source`, `role`, or `external_username` argument is the failure
    mode the tests are least likely to catch, since the contract tests assert
    end-state rather than each argument.
  - Same function — confirm `WebhookMembershipMode::RefreshProviderRole` is the
    mode. `PreserveExistingActive` here would change reactivation semantics that
    the removed-then-added contract test covers only for the refresh path.
- **Local verification**
  - Nothing to re-run by hand; the eight run-ids in Verification Completed cover
    the plan's full command list. For the flow-level check specifically, use
    `0009-webhook-integration-tests-20260717T091337Z-1f6d`.
- **Database verification**
  - Not required. `0009-sqlx-status-check-20260717T091612Z-d09b` confirms no
    query string changed, and the contract tests assert the resulting rows.

## If Approved

- Proposed commit message:

```
Stack RL-301: 0009 (CH-006) migrate member_added onto upsert_webhook_member

Replace the route-owned transaction in handle_organization_member_added with
one OrgRepo::upsert_webhook_member call in RefreshProviderRole mode, matching
the sibling snapshot sync path. Prune the imports the removed block owned.

Operator-visible change: the four per-stage failure messages collapse to one
"Failed to upsert webhook member {id} in org {org}: {DbError}", accepted at
the plan gate.

No new tests; the existing webhook contract suite covers the migrated handler.
```

- Next seam candidate: none ready. Slice 3
  (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user`
  retirement) is the next CH-006 work, but it stays blocked until the user
  confirms the `PreserveExistingActive` removed-row and concurrent-removal
  semantics. Route back to the coordinator for that question before planning.
