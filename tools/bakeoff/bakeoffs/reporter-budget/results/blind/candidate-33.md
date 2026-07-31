---
seam_id: "0009"
title: "Migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member (#344 slice 2)"
issue: RL-301
tier: 3
checklist_ids: [CH-006]
seam_kind: implementation
branch: feat/rl301-ch-006-member-added-migration
pr_strategy: stacked_pr
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 5b9e3c2f8; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
requires_human_approval: true
depends_on: ["0008"]
expected_files:
  - crates/relay-api/src/routes/webhooks.rs
status: implemented
---

## Human Summary

**What changed.** `handle_organization_member_added` in `crates/relay-api/src/routes/webhooks.rs` had its inline three-step transaction block (begin → `get_or_create_shadow_user_by_provider_identity_tx` → `upsert_user_membership_role_by_user_id_tx_with_source` → commit) replaced by a single `OrgRepo::upsert_webhook_member` call in `RefreshProviderRole` mode. The net change is 15 insertions and 39 deletions in that one file. No other file was modified; no SQL strings changed; no test files were added or altered.

**Tier 3 gate status.** The plan-gate requirement (reviewer + human `/discuss` before implementation) was satisfied before this seam was implemented; the risk table records the D1 error-mapping acceptance as confirmed at that gate. The pre-commit gate (report-reviewer + human) is now pending — this report is the handoff artifact for that gate.

**Risk item requiring human attention before commit.** D1 (error message collapse) was surfaced at the human plan gate and accepted; that acceptance carries forward. No new risk items arose during implementation. The one pre-existing open item — slice 3 (`auto_join_installation_sender` migration, blocked on `PreserveExistingActive` semantics) — remains out of scope and unresolved; it requires separate user confirmation before a follow-on seam can proceed.

**Verification.** All eight planned verification commands ran and passed (run-ids `0009-fmt-check-20260717T091214Z-5e2a` through `0009-paddock-canonical-only-20260717T091725Z-8c31`). The three `webhook_contract_integration_tests` covering `member_added` (success/provenance, reactivation, unknown-org noop) exercised the migrated path end-to-end. No browser-level paddock suite covers org member webhooks; the canonical-only paddock run guards GitHub OAuth onboarding only.

---

## Implementation Delta

**Scope match.** Implementation is exactly the planned single-file boundary. The diff is confined to `fn handle_organization_member_added` and the file-level import lists.

**Swap.** The route-owned `state.pool().begin()`, the two tx-level repo calls with their inline input construction, `tx.commit()`, and the four per-stage `map_err` strings were removed. `TenantScope::new(org.id)` and one `OrgRepo::upsert_webhook_member` call were added per D3 and the plan, passing `external_user_id`, `user_payload.login`, `role` (from the existing `role_from_github_membership`), `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`, and mode `WebhookMembershipMode::RefreshProviderRole`.

**Outcome discard.** `WebhookMemberUpsertOutcome` is discarded; the success message continues to use payload fields only, per D2.

**Untouched.** Payload parsing, org lookup, role derivation via `role_from_github_membership`, the success message, and the unknown-org noop message are unchanged, per plan.

**Imports.** `ProviderUserIdentityInput` and `ShadowUserUpsertInput` removed from the relay-db list; `UserId` removed from the relay-domain list; `WebhookMemberUpsertInput` and `WebhookMembershipMode` added to the relay-db list. No divergence from plan.

**Out-of-scope items.** The `renamed` handler's route transaction was not touched, per plan. Slice 3 remains blocked; not planned here.

**Untracked file.** `agent-tests/paddock.config.worktree.toml` is present in the worktree but not staged. It is a local harness config and is not part of this seam's staged change.

---

## Design Decisions (as-implemented)

**D1 — Error mapping collapse.** The four granular stage-discriminator strings (`failed-at-begin`, `failed-at-shadow-upsert`, `failed-at-membership-upsert`, `failed-at-commit`) are gone from `webhooks.rs`. The single `map_err` now emits `Failed to upsert webhook member {id} in org {org}: {e}`, where `{e}` is the underlying `DbError` text from the op. This message lands in `webhook_deliveries.error_message`, the failure log, and the accepted response body. The discriminator loss was surfaced as an explicit risk, accepted at the Tier 3 human plan gate, and recorded in the plan's risk table with status "Surfaced — confirmed at the Tier 3 human plan gate." Implementation matches that accepted decision exactly.

**D2 — Outcome discard.** `WebhookMemberUpsertOutcome` is discarded; per plan.

**D3 — Scope construction.** `TenantScope::new(org.id)` constructed inline; per plan, matching sibling handlers.

No new design decisions arose during implementation.

---

## Test Coverage

No new tests were written; none were planned. The three existing `webhook_contract_integration_tests` for `member_added` (success DB-state with snapshot provenance, removed-then-added reactivation and history preservation, unknown-org accepted noop) drove the migrated handler through the production router. Run `0009-webhook-integration-tests-20260717T091337Z-1f6d` reports 125 passed, 0 failed, and explicitly includes these three tests. The op's own 5-test suite (seam 0008) pins the semantics of `OrgRepo::upsert_webhook_member`; that suite's passing state is a dependency precondition, not re-run here.

No paddock suite in `agent-tests/` exercises org member webhooks. The Tier 3 mandatory paddock run (`0009-paddock-canonical-only-20260717T091725Z-8c31`) covers the GitHub OAuth canonical flow only; it serves as the drift-regression guard per plan and provides no direct coverage of the `member_added` path.

---

## Verification Results

All eight plan-specified commands ran and passed.

| run-id | command | outcome |
|--------|---------|---------|
| `0009-fmt-check-20260717T091214Z-5e2a` | `cargo fmt --check` | passed — exit 0 |
| `0009-unit-tests-api-20260717T091219Z-b84c` | `cargo test -p relay-api` | passed — unit suites compile and pass with pruned imports |
| `0009-webhook-integration-tests-20260717T091337Z-1f6d` | `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` | passed — 125 passed, 0 failed; includes three member_added tests |
| `0009-changed-sweep-20260717T091448Z-73ce` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | passed — Overall: PASS (relay-api) |
| `0009-sqlx-status-check-20260717T091612Z-d09b` | `git status --short .sqlx/` | passed — empty output, no `.sqlx` change |
| `0009-cargo-doc-20260717T091620Z-4a8e` | `cargo doc --no-deps --workspace` | passed — exit 0, no new warnings referencing webhooks.rs |
| `0009-git-diff-check-20260717T091709Z-e6f2` | `git diff --check` | passed — exit 0, clean |
| `0009-paddock-canonical-only-20260717T091725Z-8c31` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | passed — 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; run `20260717-091725-266-b3d9` |

No planned command was skipped or substituted.

---

## Risk Table (as-built)

| Scenario | Decision level | Status (as-built) |
|----------|---------------|-------------------|
| Op write differs from removed inline block in some argument | Agent may decide | Closed — argument parity confirmed; contract tests and op test pin it |
| Collapsed error mapping drops stage discriminator from durable operator-visible error text | Agent must confirm with user | Closed — confirmed at Tier 3 human plan gate; D1 implemented as accepted |
| Import pruning removes a still-needed symbol | Agent may decide | Closed — per-symbol grep; unit tests pass with pruned imports (`0009-unit-tests-api-20260717T091219Z-b84c`) |
| `renamed` handler's route tx left behind reads as incomplete | Agent may decide | Unchanged — out-of-plan; flagged not fixed |

No new risk items arose during implementation.

---

## Staging Notes

**Staged:** `crates/relay-api/src/routes/webhooks.rs` (+15/-39). One file; no `.sqlx` change; no test files.

**Not staged:** `agent-tests/paddock.config.worktree.toml` (local harness config; should not be committed).

**Dependency state:** seam 0008 committed at `5b9e3c2f8`, providing `OrgRepo::upsert_webhook_member`, `WebhookMemberUpsertInput`, and `WebhookMembershipMode`. This seam branches from that commit.

**Open:** Slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, `create_user` retirement) remains blocked pending user confirmation on removed-row/concurrent-removal semantics. Not planned in this seam.

**Pre-commit gate:** This report is submitted for report-reviewer + human review per the Tier 3 plan gate requirement. No commit should proceed until that gate clears.
