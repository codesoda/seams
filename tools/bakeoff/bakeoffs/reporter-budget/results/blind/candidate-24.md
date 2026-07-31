---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — op fixes membership provenance/write-path semantics both webhook paths inherit in later slices; no production caller wired this slice; risk concentrated in the op's contract. Session precedent: seam 0004 (repo op without caller) was Tier 3."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: stacked_pr
seam_pr_shape: "single PR stacked on PR #421, targeting feat/rl301-ch-004-selector-staleness-fallback"
merge_strategy: "Stack on PR #421: branched from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Adds OrgRepo::upsert_webhook_member with RefreshProviderRole/PreserveExistingActive caller-mode dispatch, supporting types, pub visibility on the advisory-lock key fn, lib.rs re-exports, and 5 repo-level integration tests including the FR-7 genuine two-connection race. No production callsite wired."
summary: "Implemented OrgRepo::upsert_webhook_member and all 5 planned integration tests with no design deviations; all plan verification commands passed."
key_points:
  - "upsert_webhook_member and associated types added to org.rs with full rustdoc; per plan."
  - "All 9 plan verification commands passed; paddock first run failed on harness timeout (no steps executed), re-run passed 5 ok / 0 failed."
  - "Two plan scenarios remain deferred to CH-006 slice 3 with user confirmation required; TODO marker present on PreserveExistingActive variant."
changed_files:
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
verification_summary: "cargo fmt, targeted integration tests (5/5), full relay-db integration suite (148/0), changed-sweep acceptance gate, sqlx cache, git diff --check, cargo doc all passed. Paddock canonical-only: first attempt failed (harness timeout, no steps run); second run passed 5 ok / 0 failed (run 0008-paddock-canonical-only-20260716T113652Z-2b8c)."
followups:
  - "CH-006 slice 2: migrate handle_organization_member_added onto upsert_webhook_member with RefreshProviderRole."
  - "CH-006 slice 3: migrate auto_join_installation_sender onto PreserveExistingActive, retire create_user, resolve removed-row and concurrent-removal semantics with user confirmation before wiring any production caller."
next_seam: "0009 — CH-006 slice 2: wire handle_organization_member_added onto OrgRepo::upsert_webhook_member (RefreshProviderRole)"
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 — Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index — plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there.

## Human Summary

`OrgRepo::upsert_webhook_member` ships: a composed webhook membership write op with `RefreshProviderRole` / `PreserveExistingActive` caller-mode dispatch, all supporting types with rustdoc, and 5 repo-level integration tests including the FR-7 genuine two-connection advisory-lock race against the snapshot shadow-upsert path. No production caller is wired this slice.

Implemented per plan; no design deviations.

All 9 plan verification commands ran. Paddock first attempt failed on a harness readiness timeout (no steps executed); re-run after warm build cache passed 5 ok / 0 failed.

**Tier 3:** The staged diff adds `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member` (and `WebhookMembershipMode`, `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`) — a new pub op that will become the shared membership write path for both webhook handlers in later slices. Blast radius in this slice: zero at runtime — the op is unreachable in production until slices 2/3 wire callers. Two contract decisions (removed-row and concurrent-removal semantics under `PreserveExistingActive`) are out of scope here; they require user confirmation in slice 3 before any production caller is wired, and the `PreserveExistingActive` variant carries the required TODO marker.

## What Changed

**Membership write op — CH-006**
- `crates/relay-db/src/repos/org.rs`: adds `WebhookMembershipMode` enum (`RefreshProviderRole`, `PreserveExistingActive`), `WebhookMemberUpsertInput<'_>` struct, `WebhookMemberUpsertOutcome` struct (all three with item-level rustdoc), private `insert_user_membership_if_absent_tx_with_source` helper, and pub `upsert_webhook_member`. Per plan D1–D4; `PreserveExistingActive` carries the `// TODO @agent: CH-006 slice 3` marker per plan D2.

**Visibility — CH-006**
- `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key`: `fn` → `pub fn`; doc comment added (lock-derivation/observability intent, not out-of-repo locking). Per plan D5.

**Exports**
- `crates/relay-db/src/lib.rs`: adds `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to the `repos::org` re-export block. Per plan.

**Tests — CH-006**
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new): all 5 planned tests plus local `seed_org` and `wait_for_advisory_lock_waiter` helpers. Helpers duplicated rather than extracted per plan D6. Test 3 (FR-7 race) holds tx A on the snapshot shadow-upsert path with the identity advisory lock uncommitted, spawns task B through the pool, polls `pg_locks` via the now-pub lock-key fn, then commits A and joins B.

**SQLx cache**
- `.sqlx/query-b6e2f81a...2b65.json` (new): query cache entry for the insert-if-absent `sqlx::query!` in `insert_user_membership_if_absent_tx_with_source`. Only `.sqlx` change.

## Seam Boundary Check

- **Approved slice:** new op, types, tests, one `.sqlx` entry; zero production callsite changes.
- **Implemented slice:** staged diff matches exactly — 4 expected files plus the one new `.sqlx` entry; no additional files staged.
- **Checklist remainder:** slice 2 (wire `handle_organization_member_added` onto `RefreshProviderRole`) and slice 3 (wire `auto_join_installation_sender` onto `PreserveExistingActive`, retire `create_user`, resolve deferred semantics with user confirmation) remain.
- **Overscope check:** Pass.

## Tier and Gate Check

- **Approved tier:** Tier 3 — op fixes membership write-path semantics inherited by both webhook handlers; session precedent seam 0004.
- **Actual diff tier:** Tier 3 confirmed — no production callsite wired; diff introduces only the new op and its tests.
- **Gate status:** Plan required report-reviewer approval plus `/discuss` human approval before implementation (recorded). Report now requires report-reviewer approval plus `/discuss` human approval before the final commit and any publication.
- **Risk alignment:** blast radius zero at runtime this slice; the two user-confirmation deferred scenarios from the plan remain deferred per the TODO marker; no gate change required.

## Production Deploy Safety

Stacked PR targeting `feat/rl301-ch-004-selector-staleness-fallback`. The new op is unreachable in production: no callsite exists until slices 2/3. Stack merge order must be preserved (PR #421 first).

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

Untracked, not staged: `agent-tests/paddock.config.worktree.toml` (local harness config; not part of the seam).

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0008-fmt-check-20260716T101422Z-3d8a`)
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — 5 passed, 0 failed (all 5 planned tests) (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`)
- `cargo test -p relay-db --features integration` — 148 passed, 0 failed; existing snapshot-race and identity suites unaffected (`0008-integration-full-db-suite-20260716T101512Z-6b2e`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — Overall: PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — cache regenerated; 1 new entry (insert-if-absent query) (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`)
- `git status --short .sqlx/` — exactly one new entry; nothing else (`0008-sqlx-status-check-20260716T101957Z-a2d9`)
- `cargo doc --no-deps --workspace` — exit 0; relay-db: 6 warnings (all pre-existing symbols, none referencing `org.rs`, `identity.rs`, or `lib.rs` symbols from this diff); relay-api: 1 pre-existing warning (`0008-cargo-doc-warnings-20260716T102004Z-58b1`)
- `git diff --check` — passed, exit 0 (`0008-git-diff-check-20260716T102052Z-c3e6`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **first attempt FAILED**: harness readiness check timed out at 180s; paddock run `20260716-102108-331-9a5e`; report.md: Status FAILED, "No steps were executed" (`0008-paddock-canonical-only-20260716T102108Z-7d4f`). **Re-run after warm build cache PASSED**: 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; paddock run `20260716-113652-508-f1d7`; evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` (`0008-paddock-canonical-only-20260716T113652Z-2b8c`).

Paddock canonical-only drives GitHub OAuth login/onboarding flows; no step calls `upsert_webhook_member` (no production caller is wired). Suite passing confirms the existing flow is unaffected by the visibility and re-export changes.

Full FTUE e2e not required per plan: no callsite wired; flow-level coverage lands with slices 2/3.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` — carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Exists because the two deferred plan scenarios (preserved-mode removed-row insert, concurrent-removal race) require user confirmation before slice 3 wires a production caller. CH-006 slice 3 resolves and removes.

## Manual Review Guide

**Read closely**
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` clause and the conditional `InsightStateRepo::ensure_user_insight_state_tx` call (only when `rows_affected() == 1`).
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` test 3 — the `pg_locks` waiter poll via the now-pub `user_identity_advisory_lock_key`; confirm tx A holds the identity advisory lock uncommitted before task B is spawned, and that the join after A commits produces one `users` row, one `user_identities` row, and an active membership with no unique violation.

**Paddock evidence**
- First-attempt failure is a harness timing issue (build cache cold), not a test failure; "No steps were executed" confirms no test state was touched. Second run at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` is the authoritative result (`0008-paddock-canonical-only-20260716T113652Z-2b8c`).

## If Approved

- Proposed commit message: `feat(relay-db): add OrgRepo::upsert_webhook_member with caller-mode dispatch and FR-7 race test (RL-301 CH-006 slice 1)`
- Next seam candidate: CH-006 slice 2 — migrate `handle_organization_member_added` onto `OrgRepo::upsert_webhook_member` with `RefreshProviderRole`; scope is a production callsite change, likely Tier 3.
