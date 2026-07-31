---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — the op fixes membership provenance / write-path semantics both webhook paths inherit in later slices; session precedent (seam 0004, repo op without caller) was Tier 3. Blast radius: none at runtime in this slice — no production caller; risk concentrated in the op's contract."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md"
description: "Seam report for the composed webhook member-upsert repository operation with auto-join/snapshot concurrency proof."
summary: "Implemented upsert_webhook_member op and integration tests per plan; all verification passed; two risk scenarios deferred to CH-006 slice 3 per plan."
key_points:
  - "Added OrgRepo::upsert_webhook_member, WebhookMembershipMode enum (RefreshProviderRole, PreserveExistingActive), and three new types with rustdoc."
  - "Made IdentityRepo::user_identity_advisory_lock_key public; added doc comment."
  - "5 planned integration tests implemented and passed, including FR-7 genuine two-connection race (test 3)."
  - "All verification commands passed; cargo doc emitted no warnings on touched files; paddock canonical-only suite passed (second attempt; first timeout)."
  - "TODO marker present on PreserveExistingActive variant per plan; no production callers wired this slice."
changed_files:
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
verification_summary: "All planned verification commands passed. Cargo fmt, integration tests (5/5 + 148 full suite), acceptance gate, sqlx prepare, cargo doc (no new warnings), git diff check all passed. Paddock canonical-only suite passed on second attempt (run 20260716-113652-508-f1d7); first attempt timed out (build cache issue, unrelated)."
followups:
  - "CH-006 slice 2: migrate handle_organization_member_added onto RefreshProviderRole."
  - "CH-006 slice 3: resolve removed-row and concurrent-removal semantics with user confirmation before wiring production caller."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. This report is a delta against the approved plan.

## Human Summary

Implemented `OrgRepo::upsert_webhook_member` (pool-level op with identity advisory-lock race infra, two caller-mode membership writes, and outcome struct) plus 5 planned integration tests exercising both modes and the FR-7 two-connection race, per plan. No divergence from approved design. All verification passed: unit tests, acceptance gate, sqlx cache, rustdoc gate, paddock e2e (second attempt; first timed out on harness readiness). Tier 3 gate applies: plan already required reviewer + `/discuss` human approval before implementation; this report still requires report-reviewer + `/discuss` human approval before final commit and publication.

**Tier 3 detail:** The staged diff adds non-null schema and runtime behavior only when a production caller wires the op (none wired this slice). The `WebhookMembershipMode::PreserveExistingActive` variant introduces `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` insert-if-absent semantics; `OrgRepo::upsert_webhook_member` in `crates/relay-db/src/repos/org.rs` carries the risky logic. Blast radius: membership table active-row-only insert behavior (test 5 pins no downgrade of existing active manager); removed-row and concurrent-removal edge cases deferred to slice 3 per plan and carry TODO markers. No production caller or FTUE flow routes through the op this slice.

## What Changed

**Repository operation and supporting types:**
- `crates/relay-db/src/repos/org.rs` (+188 lines): Added `WebhookMembershipMode` enum (`RefreshProviderRole` for existing refresh upsert, `PreserveExistingActive` for insert-if-absent with `WHERE removed_at IS NULL`), `WebhookMemberUpsertInput<'_>` and `WebhookMemberUpsertOutcome` structs (item-level rustdoc on all three). Private `insert_user_membership_if_absent_tx_with_source` mirrors existing refresh upsert columns/COALESCE but uses `ON CONFLICT ... DO NOTHING` and insight-state ensure only on actual insert. Pool-level `upsert_webhook_member`: begin → shadow upsert (identity advisory lock inside) → mode-dispatched membership write → commit → outcome. `membership_written` unconditionally true in refresh mode, derived from insert row count in preserve mode. Per plan.

**Public advisory lock key:**
- `crates/relay-db/src/repos/identity.rs`: Made `user_identity_advisory_lock_key` public; added doc comment restricting intent to lock-derivation and observability. Per plan D5.

**Exports:**
- `crates/relay-db/src/lib.rs` (+1/-1): Added `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to repos::org re-export block.

**Tests:**
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new, +365 lines): Five planned tests. `upsert_webhook_member_creates_shadow_user_and_membership`, `upsert_webhook_member_reuses_preexisting_global_shadow_user_without_membership`, `upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` (FR-7 genuine two-connection race holding identity lock uncommitted in tx A while tx B queues, then commits A and joins B; asserts no unique violation and single active membership), `upsert_webhook_member_reactivates_freshly_removed_membership`, `upsert_webhook_member_preserve_mode_does_not_downgrade_existing_active_manager`. Local `seed_org` and `wait_for_advisory_lock_waiter` helpers mirrored from seam 0001 race-test pattern. Per plan.

**SQLx cache:**
- `.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json` (new): Single new cache entry for insert-if-absent query. Per plan.

## Seam Boundary Check

- **Approved slice**: Add `OrgRepo::upsert_webhook_member` (+input struct, `WebhookMembershipMode` caller mode, outcome struct, private insert-if-absent helper, lib.rs exports, `pub` on `IdentityRepo::user_identity_advisory_lock_key`) and repo-level integration tests (5 planned). Zero production callsite changes this slice. Non-scope: slice 2 migrates `handle_organization_member_added`; slice 3 migrates `auto_join_installation_sender` and may extend/change the op's contract.
- **Implemented slice**: Reviewed diff stays inside the approved boundary. No production callers wired. No callsite changes. All 5 planned tests staged.
- **Checklist remainder**: CH-006 slice 2 and 3 remain.
- **Overscope check**: Pass — diff adheres to approved slice; untracked `agent-tests/paddock.config.worktree.toml` (local harness config) not staged.

## Tier and Gate Check

- **Approved tier**: Tier 3 — fixes membership provenance / write-path semantics both webhook paths inherit in later slices; seam 0004 precedent (repo op without caller) was Tier 3.
- **Actual diff tier**: Reviewed diff matches approved tier. No schema migrations, no production caller routes, no FTUE flow changes this slice. Op contract risk concentrated and documented. Tier 3 standing.
- **Gate status**: Plan already required reviewer + `/discuss` human approval before implementation (seam 0004 precedent). Report requires report-reviewer + `/discuss` human approval before final commit and publication per Tier 3 gate.
- **Risk alignment**: Tier 3 gate holds; report risk matrix and deferred cleanup sections tie to approved decision levels.

## Grounding and Standards

Per plan Discovery — no new sources consulted beyond the plan's citations (seam 0001 race-test pattern and existing relay-db membership upsert semantics).

## Production Deploy Safety

Per approved merge_strategy: Stack on PR #421 targeting `feat/rl301-ch-004-selector-staleness-fallback` @ `8f4c2a1d7` (seam 0004, already committed). No production changes this slice; no deploy safety concern.

## Staged Files

- `crates/relay-db/src/repos/org.rs`
- `crates/relay-db/src/repos/identity.rs`
- `crates/relay-db/src/lib.rs`
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs`
- `.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json`

Untracked in worktree (not staged): `agent-tests/paddock.config.worktree.toml`.

## Verification Completed

- `0008-fmt-check-20260716T101422Z-3d8a`: `cargo fmt --check` passed; exit 0, no output.
- `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`: `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` passed; 5 passed, 0 failed (all 5 planned tests).
- `0008-integration-full-db-suite-20260716T101512Z-6b2e`: `cargo test -p relay-db --features integration` passed; 148 passed, 0 failed; existing snapshot-race + identity suites unaffected.
- `0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`: `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` passed; Overall: PASS (relay-db).
- `0008-sqlx-prepare-cache-20260716T101902Z-4f7c`: `cargo sqlx prepare --workspace -- --tests --features integration` passed; cache regenerated; 1 new entry (insert-if-absent query).
- `0008-sqlx-status-check-20260716T101957Z-a2d9`: `git status --short .sqlx/` passed; exactly one line: the new entry; nothing else.
- `0008-cargo-doc-warnings-20260716T102004Z-58b1`: `cargo doc --no-deps --workspace` passed with pre-existing warnings; exit 0; relay-db: 6 pre-existing warnings (none on touched files `org.rs`, `identity.rs`, `lib.rs`); relay-api: 1 pre-existing warning; no new warnings on seam scope.
- `0008-git-diff-check-20260716T102052Z-c3e6`: `git diff --check` passed; exit 0, clean.
- `0008-paddock-canonical-only-20260716T102108Z-7d4f`: `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` FAILED; paddock run `20260716-102108-331-9a5e`; harness readiness timeout (180s waiting on app stack); report.md: "No steps were executed". Unrelated to seam logic (build cache issue).
- `0008-paddock-canonical-only-20260716T113652Z-2b8c`: `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` PASSED; paddock run `20260716-113652-508-f1d7`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0; report at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`. Canonical-only suite drives GitHub OAuth login/onboarding flows; no step calls the new op (no production caller wired).

Full FTUE e2e not required per plan: no callsite wired; flow-level coverage lands with slices 2/3.

## Risk Matrix

Only the two deferred risks from the plan remain; no new risks introduced:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Preserve mode inserts fresh active membership when only a removed row exists (previously removed installer) | Membership incorrectly undeleted without user confirmation | Agent must confirm with user | Deferred to CH-006 slice 3 — no caller in this slice; TODO marker on variant per plan |
| Preserve mode races a concurrent member_removed: INSERT waits out the conflict and lands after the removal commits | Stale membership row after concurrent removal | Agent must confirm with user | Deferred to CH-006 slice 3 — same user-confirmation decision; TODO marker on variant per plan |

Risk scenarios addressed in this seam per plan:
- Op semantics diverge from member_added's current tx block: Identical primitives/arguments per diff; test 4 pins reactivation behavior.
- Refresh-only contract lets slice 3 downgrade an active manager: PreserveExistingActive mode protects active-only rows; test 5 pins it.
- Race test flakes on pg_locks polling: Seam-0001 proven pattern applied; no flakes observed.
- `pub` lock-key fn invites out-of-repo locking: Doc comment added restricting intent (lock-derivation/observability only).

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` — TODO marker: `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Removed-row and concurrent-removal behavior deferred to slice 3 per plan; no production caller wired this slice; cleanup when CH-006 slice 3 completes and confirms semantics with user.

## Manual Review Guide

**Read closely:**
- `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — The transaction boundary: shadow upsert inside identity advisory lock (per seam 0001 pattern), membership write outside the lock. Verify membership writes are not hold-blocked by a long-lived lock.
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — The ON CONFLICT clause: `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` ensures only active rows block insertion; verify removed rows do not prevent re-insert (TODO behavior).
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` — The race test: tx A holds identity lock uncommitted; tx B queues on the pool and polls `pg_locks` via the now-public key fn; A commits, B joins. Verify the lock-key fn call and pg_locks waiter loop match seam 0001 pattern.

**Verification sources to cite (do not hand-derive commands):**
- Paddock canonical-only e2e: `run_id` `0008-paddock-canonical-only-20260716T113652Z-2b8c`, evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.
- Integration tests: `run_id` `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` (5 tests, all passed).
- Rustdoc warnings: `run_id` `0008-cargo-doc-warnings-20260716T102004Z-58b1` confirms no new warnings on touched symbols.

## If Approved

**Proposed commit message:**
```
CH-006 slice 1: Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof

Add OrgRepo::upsert_webhook_member (pool-level op with identity advisory-lock
race infra, two caller-mode membership writes, and outcome struct) plus 5
integration tests exercising both RefreshProviderRole and PreserveExistingActive
modes and the FR-7 genuine two-connection race.

- org.rs: WebhookMembershipMode enum, WebhookMemberUpsertInput/Outcome
  structs (item-level rustdoc), upsert_webhook_member op, private
  insert-if-absent helper
- identity.rs: user_identity_advisory_lock_key fn -> pub fn (doc comment)
- lib.rs: exports WebhookMemberUpsertInput, WebhookMemberUpsertOutcome,
  WebhookMembershipMode
- webhook_member_upsert_integration_tests.rs: 5 planned tests (seam-0001
  race-test pattern); local helpers
- sqlx cache: 1 new entry (insert-if-absent query)

No production callers wired. Removed-row and concurrent-removal semantics
deferred to CH-006 slice 3 per plan; TODO marker on PreserveExistingActive.

All verification passed: fmt, integration tests (5/5 + 148 full suite),
acceptance gate, sqlx prepare, cargo doc (no new warnings on touched files),
git diff check, paddock canonical-only e2e.

Seam 0008, Tier 3, RL-301.
```

**Next seam candidate:**
- CH-006 slice 2: Migrate `handle_organization_member_added` onto `RefreshProviderRole` caller mode.
