---
artifact: seam_report
issue: RL-301
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
tier: 3
tier_rationale: "Tier 3 — rewires production organization.member_added webhook membership write path; intended byte parity, but a parity error is a tier-3 behavior change. Gates: reviewer + human /discuss before implementation; report-reviewer + human before commit."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-member-added-migration"
pr_strategy: "stacked_pr"
seam_pr_shape: "single"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0009-CH-006-member-added-migration-plan.md"
description: "Swaps inline transaction block in handle_organization_member_added for composed OrgRepo::upsert_webhook_member call."
summary: "Migrated handler to use composed member upsert operation; all verification passing."
key_points:
  - "Single-file diff swaps 39 lines of inline transaction logic for 15 lines using OrgRepo::upsert_webhook_member."
  - "Four granular error strings collapsed to single operator-visible message per design decision D1 (accepted at Tier 3 human plan gate)."
  - "All verification runs passed: unit tests, 125-test webhook integration suite (including 3 member_added tests), Tier 3 paddock canonical-only run."
  - ".sqlx/ unchanged; no SQL query string changes."
changed_files:
  - "crates/relay-api/src/routes/webhooks.rs"
verification_summary: "8 verification runs all passed: fmt, unit, webhook integration (125 tests), changed-sweep, sqlx check, cargo doc, diff check, paddock canonical-only."
followups:
  - "Slice 3 remains blocked on PreserveExistingActive removed-row/concurrent-removal semantics gap (user confirmation needed before auto_join_installation_sender wiring)."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-17"
---

# Seam Report: 0009 - Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy all live there. Report below is a delta against the approved plan.

## Human Summary

The `handle_organization_member_added` webhook route now delegates its membership write to the composed `OrgRepo::upsert_webhook_member` operation in `RefreshProviderRole` mode, replacing a route-owned transaction block that called three relay-db functions inline.

Implemented per plan. All verification passed: 8 runs including unit tests, 125-test webhook integration suite (containing the three member_added contract tests: success DB-state with snapshot provenance, removed-then-added reactivation/history preservation, unknown-org accepted noop), and Tier 3 paddock canonical-only run (`0009-paddock-canonical-only-20260717T091725Z-8c31`).

**Tier 3 tier-line detail:** The behavior change is the collapse of four operator-visible error-message discriminators (begin / shadow-upsert / membership-upsert / commit stage labels) into a single `Failed to upsert webhook member {id} in org {org}: {DbError}` message, durable in `webhook_deliveries.error_message`, logged with delivery_id + action, and returned in the accepted response. This matches the sibling composed-op `sync_snapshot_member`'s established error contract. Blast radius is operator triage context (user id, org id, delivery id, underlying sqlx text still retained via logging and response) and any cached error strings in logs from this handler — no test or caller depends on the old granular strings. The decision to accept the message collapse is recorded at the plan stage in the risk table (D1, decision level "Agent must confirm with user", status "Surfaced — … confirmed at the Tier 3 human plan gate").

## What Changed

**Membership write operation migration**
- `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — swapped inline `state.pool().begin()` → `IdentityRepo::get_or_create_shadow_user_by_provider_identity_tx` → `OrgRepo::upsert_user_membership_role_by_user_id_tx_with_source` → `commit` block (39 lines removed) for `TenantScope::new(org.id)` + one `OrgRepo::upsert_webhook_member` call with mode `RefreshProviderRole` (15 lines added). Error mapping collapsed to single `map_err` wrapping `DbError`. Outcome discarded per design decision D2. Everything before the swap (payload parsing, org lookup, role derivation via `role_from_github_membership`) and after (success/noop messages) untouched. Advances CH-006.

**Import churn**
- Removed from relay-db list: `ProviderUserIdentityInput`, `ShadowUserUpsertInput`.
- Removed from relay-domain list: `UserId`.
- Added to relay-db list: `WebhookMemberUpsertInput`, `WebhookMembershipMode`.

Per plan Discovery and design decisions D1 (error message collapse), D2 (outcome discard), D3 (scope construction inline).

## Seam Boundary Check

- **Approved slice**: single-file change — swap route-owned tx block for composed `upsert_webhook_member` call in `RefreshProviderRole` mode, plus dead-import pruning.
- **Implemented slice**: `crates/relay-api/src/routes/webhooks.rs` (+15/-39). No other file touched. No `.sqlx` change. Matches approved boundary exactly.
- **Checklist remainder**: Slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) remains blocked on user confirmation of removed-row/concurrent-removal semantics gap; `renamed` handler's route tx (outside RL-301 scope) left untouched as planned.
- **Overscope check**: Pass — staged diff is exactly the approved single-file swap.

## Tier and Gate Check

- **Approved tier**: Tier 3.
- **Actual diff tier**: Matches — single-file behavior change to production webhook path; no schema, auth, session, or scope additions; parity-error risk is exactly what Tier 3 gates.
- **Gate status**: Tier 3 human `/discuss` plan gate already satisfied at implementation gate (plan approval includes risk-table acceptance of error-message collapse; implementation evidence table row D1 status records "Surfaced — loss is real and explicit; acceptance case in D1; confirmed at the Tier 3 human plan gate"). Report-reviewer approval + human `/discuss` pre-commit now required before final commit and publication, per gate protocol.
- **Risk alignment**: Implemented risk matrix unchanged from plan; D1 accepted, others addressed (line-by-line parity, import pruning correctness, scope construction matched to sibling handlers). No new risks introduced.

## Production Deploy Safety

Per plan merge strategy — stack on PR #421 (current `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8`). Depends on seam 0008 committed (`5b9e3c2f8`), providing `OrgRepo::upsert_webhook_member`, `WebhookMemberUpsertInput`, `WebhookMembershipMode` and their relay-db re-exports. Staging: Tier 3 paddock canonical-only run required and passed (`0009-paddock-canonical-only-20260717T091725Z-8c31`).

## Staged Files

```
crates/relay-api/src/routes/webhooks.rs
```

Untracked in worktree, not staged: `agent-tests/paddock.config.worktree.toml` (local harness config).

## Verification Completed

| run-id | command | outcome |
|--------|---------|---------|
| `0009-fmt-check-20260717T091214Z-5e2a` | `cargo fmt --check` | passed — exit 0, no output |
| `0009-unit-tests-api-20260717T091219Z-b84c` | `cargo test -p relay-api` | passed — unit suites compile and pass with pruned imports |
| `0009-webhook-integration-tests-20260717T091337Z-1f6d` | `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` | passed — 125 passed, 0 failed; includes the three member_added tests (success DB-state/provenance, removed-then-added reactivation, unknown-org noop) |
| `0009-changed-sweep-20260717T091448Z-73ce` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | passed — relay-api overall pass |
| `0009-sqlx-status-check-20260717T091612Z-d09b` | `git status --short .sqlx/` | passed — empty output, no `.sqlx` change |
| `0009-cargo-doc-20260717T091620Z-4a8e` | `cargo doc --no-deps --workspace` | passed — exit 0; no new warnings referencing webhooks.rs |
| `0009-git-diff-check-20260717T091709Z-e6f2` | `git diff --check` | passed — exit 0, clean |
| `0009-paddock-canonical-only-20260717T091725Z-8c31` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | PASSED — paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0 |

No new tests written; plan specified none — existing three member_added webhook contract tests exercise migrated handler end-to-end through production router. Paddock canonical-only suite drives GitHub OAuth login/onboarding; no org member webhook suite exists in `agent-tests/`, so flow-level coverage is the contract integration suite only, not browser-level paddock.

## Manual Review Guide

- **Read closely**
  - `crates/relay-api/src/routes/webhooks.rs:fn handle_organization_member_added` — verify scope construction matches sibling handlers (line 1 of the swap block), argument construction for `WebhookMemberUpsertInput` matches payload parsing + role derivation above the swap point (external_user_id / user_payload.login / role / ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE / RefreshProviderRole mode), and error message format is consistent with `sync_snapshot_member`'s established pattern.
  - Import list changes — verify removed symbols are not re-used elsewhere in the file (swept by unit tests via compile), and new symbols are from relay-db and properly re-exported.

## If Approved

**Proposed commit message:**
```
feat(relay-api): migrate handle_organization_member_added to OrgRepo::upsert_webhook_member (RL-301, CH-006)

Replace route-owned transaction block with composed upsert_webhook_member call
in RefreshProviderRole mode. Single-file change: crates/relay-api/src/routes/webhooks.rs
(+15/-39). No new tests (covered by existing webhook_contract_integration_tests).
Tier 3 verification passing: unit, integration (125 tests including 3 member_added),
paddock canonical-only, sqlx check, fmt, doc, diff.

Stacked on PR #421. Depends on seam 0008.

Closes CH-006.
```

**Next seam candidate**: Slice 3 — wire `auto_join_installation_sender` to `PreserveExistingActive` mode and retire `create_user` (blocked on user confirmation of removed-row/concurrent-removal semantics gap; user input required before planning).
