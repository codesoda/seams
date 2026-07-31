---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 because the implemented diff rewires the production `organization.member_added` webhook membership write path, which is a behavior-change surface under **Approval Tiers** even at intended parity."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0009-CH-006-member-added-migration-plan.md
description: "Slice 2 of #344 replaces the route-owned transaction inside the organization.member_added webhook handler with the composed OrgRepo::upsert_webhook_member op delivered by seam 0008, so membership writes for this webhook live behind one repository call instead of four handler-managed stages."
summary: "handle_organization_member_added now performs its membership write through a single OrgRepo::upsert_webhook_member call in RefreshProviderRole mode, per plan."
key_points:
  - "One file changed (+15/-39); no new tests, no `.sqlx` change, no schema change."
  - "The four per-stage handler error strings collapse to one operator-visible message, as accepted in plan decision D1."
  - "All eight planned verification commands ran and passed; member_added has no browser-level coverage."
changed_files:
  - crates/relay-api/src/routes/webhooks.rs
verification_summary: "All eight planned commands passed, including `webhook_contract_integration_tests` (125 passed, 0 failed) and the Tier 3 paddock canonical-only run."
followups:
  - "Slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) remains blocked on user confirmation of removed-row/concurrent-removal semantics."
  - "The `renamed` handler still owns a route-level transaction; out of RL-301 scope."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

Membership updates arriving from the GitHub `organization.member_added` webhook
now go through the shared org-membership write operation instead of a
transaction the webhook handler managed itself.

Implemented per plan; no divergence.

Verification: all eight planned commands passed, including the webhook contract
integration suite (125 passed, 0 failed) and the mandatory Tier 3 browser run.

**Tier 3 — exact change:** the reviewed diff replaces the handler's own
`begin`/shadow-user-upsert/membership-upsert/`commit` sequence with one
`OrgRepo::upsert_webhook_member` call in `RefreshProviderRole` mode, and
collapses that handler's four stage-specific failure messages into a single
message. Carried by the What Changed entry
`crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`.

**Blast radius:** on failure, the text stored in
`webhook_deliveries.error_message`, written to the failure log, and returned in
the accepted response body changes from a stage-identifying string to
`Failed to upsert webhook member {id} in org {org}: {DbError}`. Success and
unknown-org behavior, stored membership rows, and response shapes are unchanged.
Out of scope: the `auto_join_installation_sender` path (slice 3) and the
`organization.renamed` handler, both untouched.

## What Changed

- **Webhook handlers**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — swapped the route-opened transaction block for
    `TenantScope::new(org.id)` plus one `OrgRepo::upsert_webhook_member` call in
    `WebhookMembershipMode::RefreshProviderRole`; role still derived by the
    existing `role_from_github_membership`, `membership_source` still
    `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`. Advances CH-006. Per plan
    (arguments, scope construction D3, discarded `WebhookMemberUpsertOutcome`
    D2).
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the four per-stage `map_err` strings are gone; one `map_err` now wraps the
    `DbError` the op propagates. This is the accepted stage-discriminator loss
    from plan decision D1, confirmed at the Tier 3 human plan gate. Operator-
    visible and durable: it is what lands in `webhook_deliveries.error_message`,
    the failure log, and the accepted response.
  - `crates/relay-api/src/routes/webhooks.rs` (imports) — removed
    `ProviderUserIdentityInput`, `ShadowUserUpsertInput`, `UserId`; added
    `WebhookMemberUpsertInput`, `WebhookMembershipMode`. Per plan.

Payload parsing, org lookup, the success message, and the unknown-org noop
message are untouched. No schema, auth, session, or routing change; no `.sqlx`
change; no test file touched.

## Seam Boundary Check

- **Approved slice**: single-file swap of the `member_added` handler's inline
  transaction for one `OrgRepo::upsert_webhook_member` call, plus dead-import
  pruning; single commit.
- **Implemented slice**: staged diff is one file, +15/-39, entirely inside
  `handle_organization_member_added` and the file's import lists. Inside the
  boundary.
- **Checklist remainder**: CH-006 slice 3 —
  `auto_join_installation_sender` onto `PreserveExistingActive` and `create_user`
  retirement — remains unimplemented and still blocked on the removed-row /
  concurrent-removal semantics question that needs user confirmation.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — production webhook membership write path.
- **Actual diff tier**: still Tier 3; no new tier-driving surface. The diff
  changes durable operator-visible error text, which stays within the tier the
  plan already claimed.
- **Gate status**: plan gate satisfied (reviewer plus human `/discuss` before
  implementation, where D1's error-text acceptance was confirmed). Report gate
  outstanding: report-reviewer approval plus human `/discuss` approval required
  before the final commit and any publication.
- **Risk alignment**: the only `Agent must confirm with user` row in the plan's
  matrix (collapsed error mapping) is the change this diff actually makes, and
  its confirmation is already recorded at the plan gate. Remaining rows are
  `Agent may decide` and resolved below.

## Production Deploy Safety

Stacked PR: this branch targets `feat/rl301-ch-004-selector-staleness-fallback`
and must not merge ahead of PR #421. No migration, no `.sqlx` change, no deploy
ordering constraint beyond the stack.

## Staged Files

- `crates/relay-api/src/routes/webhooks.rs`

`agent-tests/paddock.config.worktree.toml` is untracked local harness config; it
is present in the worktree and deliberately not staged.

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output
  (`0009-fmt-check-20260717T091214Z-5e2a`).
- `cargo test -p relay-api` — passed; unit suites compile and pass with the
  pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`).
- `cargo test -p relay-api --features integration --test webhook_contract_integration_tests`
  — passed, 125 passed / 0 failed, including the three `member_added` tests
  (success DB-state with provenance, removed-then-added reactivation,
  unknown-org noop) driving the production router
  (`0009-webhook-integration-tests-20260717T091337Z-1f6d`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall:
  PASS (relay-api) (`0009-changed-sweep-20260717T091448Z-73ce`).
- `git status --short .sqlx/` — passed, empty output; no query-string change
  (`0009-sqlx-status-check-20260717T091612Z-d09b`).
- `cargo doc --no-deps --workspace` — passed, exit 0, no new warnings
  referencing `webhooks.rs` (`0009-cargo-doc-20260717T091620Z-4a8e`).
- `git diff --check` — passed, exit 0, clean
  (`0009-git-diff-check-20260717T091709Z-e6f2`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  PASSED; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup, exit 0
  (`0009-paddock-canonical-only-20260717T091725Z-8c31`), paddock run
  `20260717-091725-266-b3d9`, report at
  `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`.

Every command in the plan's verification list ran. No new tests were written;
none were planned.

**Coverage limit.** The paddock canonical-only run exercises GitHub OAuth
login/onboarding, not org member webhooks — no suite in `agent-tests/` drives
`member_added`. It is a drift-regression guard here, not coverage of this
change. The migrated handler has no browser-level coverage; its flow-level proof
is `webhook_contract_integration_tests`
(`0009-webhook-integration-tests-20260717T091337Z-1f6d`), and the op's own
semantics are pinned by seam 0008's suite, which was not re-run in this seam.

No verification run in this seam asserts the new collapsed error text. The
error path is proven only by the op's propagation contract, not by a test that
reads the message.

## Risk Matrix

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Collapsed error text is unverified by any run in this seam | An operator triaging a failed delivery sees a message no test pins; a format regression ships silently | Agent may decide | Open — accepted with D1; the identifying fields (user id, org id, delivery id, sqlx text) are present by construction, but untested |

Plan rows on argument parity, import pruning, and the `renamed` handler are
unchanged and remain Addressed.

## Manual Review Guide

- **Read closely**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added`
    — the argument list passed into `WebhookMemberUpsertInput`. Byte parity with
    the removed inline block is the whole point of the seam; confirm
    `external_user_id`, `external_username`, `role`, and `membership_source`
    match what the deleted calls passed.
  - Same function — the single `map_err`. Judge whether the surviving message
    carries enough triage context now that the stage discriminator is gone.
- **Local verification**
  - Nothing to re-run by hand. The migrated path's evidence is
    `0009-webhook-integration-tests-20260717T091337Z-1f6d`; the drift guard is
    `0009-paddock-canonical-only-20260717T091725Z-8c31` with its report at
    `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md`.

## If Approved

- Proposed commit message:

  ```
  feat(relay-api): route member_added webhook through OrgRepo::upsert_webhook_member

  Replace the route-owned transaction in handle_organization_member_added
  with a single OrgRepo::upsert_webhook_member call in RefreshProviderRole
  mode, and prune the imports the removed block required.

  The handler's four per-stage error strings collapse into one message,
  matching the sibling sync_snapshot_member error contract (plan D1,
  confirmed at the Tier 3 human gate).

  Refs RL-301 CH-006, #344 slice 2.
  ```

- Next seam candidate: none ready. CH-006 slice 3
  (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user`
  retirement) is the next logical step but stays blocked until the user resolves
  `PreserveExistingActive`'s removed-row and concurrent-removal semantics.
