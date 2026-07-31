---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — op fixes membership provenance/write-path semantics both webhook paths inherit; risk concentrated in op contract; no production caller wired this slice. Precedent: seam 0004 (repo op without caller, Tier 3)."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "Stacked on PR #421; PR targets feat/rl301-ch-004-selector-staleness-fallback"
merge_strategy: "Branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7; merge in stack order"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md"
description: "Adds OrgRepo::upsert_webhook_member (two-mode webhook membership write op), supporting types, private insert-if-absent helper, pub on IdentityRepo::user_identity_advisory_lock_key, lib.rs re-exports, and five repo-level integration tests including the FR-7 two-connection race proof. Zero production callsite changes."
summary: "upsert_webhook_member op and five integration tests implemented per plan; all plan verifications passing."
key_points:
  - "OrgRepo::upsert_webhook_member, WebhookMembershipMode, WebhookMemberUpsertInput, WebhookMemberUpsertOutcome added to org.rs; zero production callsite changes."
  - "All plan commands passed; first paddock run failed on harness readiness timeout (no steps executed), second run passed 5 ok / 0 failed."
  - "PreserveExistingActive removed-row and concurrent-removal semantics deferred to CH-006 slice 3 (user confirmation required before wiring any production caller)."
changed_files:
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
verification_summary: "All plan commands passed (8 runs clean); first paddock run failed on harness readiness timeout before executing any steps; second paddock run passed 5 ok / 0 failed."
followups:
  - "CH-006 slice 3: resolve removed-row and concurrent-removal semantics for PreserveExistingActive with user confirmation before wiring any production caller."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 — Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter is the skim index. Sections below are the full reviewable body.

## Human Summary

`OrgRepo::upsert_webhook_member` — the two-mode webhook membership write op (`RefreshProviderRole` and `PreserveExistingActive`) — shipped with five repo-level integration tests, including the FR-7 genuine two-connection race against the snapshot shadow-upsert path. No production caller is wired this slice.

Implemented per plan. No design deviations.

All plan verification commands passed. First paddock run (`0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run `20260716-102108-331-9a5e`) failed before executing any test steps — harness readiness check timed out at 180s, report.md status FAILED, "No steps were executed". A second run after the build cache warmed (`0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`) passed 5 ok / 0 failed.

**Tier 3 specifics:** `crates/relay-db/src/repos/org.rs` adds `WebhookMembershipMode` (two variants), `WebhookMemberUpsertInput<'_>`, `WebhookMemberUpsertOutcome`, the private `insert_user_membership_if_absent_tx_with_source` helper, and the pub `upsert_webhook_member`. `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` becomes `pub`. Blast radius: no production caller exists — nothing runs this op at runtime this slice. Production data is untouched; risk is confined to the new op contract and the `pub` visibility change on the lock-key fn.

## What Changed

**Membership write op (CH-006)**
- `crates/relay-db/src/repos/org.rs`: adds `WebhookMembershipMode` enum, `WebhookMemberUpsertInput<'_>`, `WebhookMemberUpsertOutcome` (item-level rustdoc on all three); private `insert_user_membership_if_absent_tx_with_source`; pub `upsert_webhook_member` — per plan (D1–D4).
- `crates/relay-db/src/repos/identity.rs`: `user_identity_advisory_lock_key` visibility `fn` → `pub fn`, doc comment added restricting intent to lock-derivation/observability — per plan (D5).
- `crates/relay-db/src/lib.rs`: `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` added to `repos::org` re-export block — per plan.

**Tests (CH-006)**
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new, +365): five planned tests; local `seed_org` and `wait_for_advisory_lock_waiter` helpers duplicated from the seam-0001 race file rather than extracting shared fixture infra — per plan (D6).

**SQLx cache**
- `.sqlx/query-b6e2f81a...2b65.json` (new): cache entry for the insert-if-absent query — per plan; confirmed the only `.sqlx` change (`0008-sqlx-status-check-20260716T101957Z-a2d9`).

## Seam Boundary Check

- **Approved slice**: `upsert_webhook_member` op, supporting types and helpers, `pub` on lock-key fn, lib.rs re-exports, five integration tests. Zero production callsite changes.
- **Implemented slice**: Diff stays inside the approved slice; no callsite changes.
- **Checklist remainder**: Slice 2 migrates `handle_organization_member_added` onto `RefreshProviderRole`; slice 3 migrates `auto_join_installation_sender` onto `PreserveExistingActive` and retires `create_user` — removed-row and concurrent-removal semantics resolved with user confirmation before any production caller is wired.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — per plan rationale (no production caller; risk concentrated in op contract; precedent seam 0004).
- **Actual diff tier**: Tier 3; the diff adds no migration, auth/session change, or production callsite — nothing elevates the tier.
- **Gate status**: Report requires report-reviewer approval plus `/discuss` human approval before the final commit and any publication.
- **Risk alignment**: Two user-confirmation rows remain deferred to CH-006 slice 3 (unchanged from plan); passing paddock run confirms no regression in existing GitHub OAuth flows.

## Production Deploy Safety

Stacked PR targets `feat/rl301-ch-004-selector-staleness-fallback`; does not reach main until the stack base lands. No migration, no callsite wired, no runtime change this slice.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

Untracked, not staged: `agent-tests/paddock.config.worktree.toml` (local harness config; not part of this seam).

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output (`0008-fmt-check-20260716T101422Z-3d8a`)
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed, 5 passed / 0 failed (all 5 planned tests) (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`)
- `cargo test -p relay-db --features integration` — passed, 148 passed / 0 failed; existing snapshot-race and identity suites unaffected (`0008-integration-full-db-suite-20260716T101512Z-6b2e`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed, cache regenerated, 1 new entry (insert-if-absent query) (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`)
- `git status --short .sqlx/` — passed, exactly one new line, nothing else (`0008-sqlx-status-check-20260716T101957Z-a2d9`)
- `cargo doc --no-deps --workspace` — passed with warnings, exit 0; relay-db: 6 warnings (all naming pre-existing symbols, none referencing `org.rs`, `identity.rs`, or `lib.rs`); relay-api: 1 pre-existing warning (`0008-cargo-doc-warnings-20260716T102004Z-58b1`)
- `git diff --check` — passed, exit 0, clean (`0008-git-diff-check-20260716T102052Z-c3e6`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** (`0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run `20260716-102108-331-9a5e`): harness readiness check timed out at 180s; report.md status FAILED, "No steps were executed". The failure is a harness-readiness issue, not a product failure — no test steps ran.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **PASSED** (`0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`): 5 ok / 0 warn / 0 failed / 0 skipped / 1 setup; exit 0; evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.

The paddock suite (GitHub OAuth canonical-only) does not exercise the new op — no production caller is wired. The passing run confirms no regression in existing flows. The initial failure was a harness-readiness timeout before any test steps executed; it carries no signal about product behavior.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` — carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` The Preserve-mode contract is intentionally narrow this slice (non-concurrent active-row preservation only); removed-row and concurrent-removal semantics are not production-final. Cleanup: CH-006 slice 3 (with user confirmation before any production caller is wired).

## Manual Review Guide

**Read closely**
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` clause is the Preserve-mode boundary. Confirm `rows_affected() == 1` is the correct `membership_written` derivation and that the insight-state ensure fires only on actual insert.
- `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — mode dispatch: `RefreshProviderRole` calls the existing refresh upsert (unconditional `membership_written = true`); `PreserveExistingActive` calls the insert-if-absent helper (`membership_written` derived from `rows_affected`). Verify the two paths do not share state across the branch.
- `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` — visibility is now `pub`; doc comment restricts intent to lock-derivation/observability. Confirm no caller outside `relay-db` can reach it without crossing the crate boundary.

**Local verification**
- Paddock Tier 3 mandatory pre-staging: use passing run `0008-paddock-canonical-only-20260716T113652Z-2b8c` (paddock `20260716-113652-508-f1d7`; evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`). The first run (`0008-paddock-canonical-only-20260716T102108Z-7d4f`) failed on harness readiness before executing any steps and is not evidence of product behavior.
- FR-7 race test (`upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation`, run `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`): verify the `pg_locks` poll waiter handshake uses the now-`pub` lock-key fn to identify B queued ungranted before A commits, then that no unique violation occurs and exactly one `users` row, one `user_identities` row, and one active membership result.

## If Approved

Proposed commit message:
```
feat(relay-db): add upsert_webhook_member op + FR-7 race proof (CH-006 slice 1)

Adds OrgRepo::upsert_webhook_member with RefreshProviderRole and
PreserveExistingActive modes, supporting input/outcome structs, private
insert-if-absent helper, pub on user_identity_advisory_lock_key, lib.rs
re-exports, and five integration tests including the genuine two-connection
FR-7 race against the snapshot shadow-upsert path. Zero production
callsite changes this slice.

PreserveExistingActive removed-row/concurrent-removal semantics deferred
to CH-006 slice 3 (user confirmation required before wiring a caller).

Resolves: RL-301 (CH-006 slice 1)
```

Next seam candidate: CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole` (first production callsite wire-up; introduces first runtime use of `upsert_webhook_member`).
