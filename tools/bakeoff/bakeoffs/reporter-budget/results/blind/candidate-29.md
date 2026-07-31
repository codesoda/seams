---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — the op fixes the membership provenance / write-path semantics both webhook paths inherit in later slices; session precedent (seam 0004, repo op without caller) was Tier 3. Blast radius: none at runtime in this slice — no production caller; risk concentrated in the op's contract."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md"
description: "Seam report for webhook member-upsert repo op (seam 0008, CH-006, RL-301). Implements OrgRepo::upsert_webhook_member with dual membership-write modes, identity advisory-lock integration tests including FR-7 race, and supporting exports. Zero production callsites wired."
summary: "Implemented webhook member-upsert repo op with RefreshProviderRole and PreserveExistingActive modes, dual-mode identity advisory-lock integration test suite (5 tests), identity lock key pubified; all verification passed including Tier 3 canonical-only paddock suite after harness warm-up."
key_points:
  - "OrgRepo::upsert_webhook_member implemented per plan with WebhookMembershipMode enum (RefreshProviderRole, PreserveExistingActive with deferred-slice-3 TODO)."
  - "Five planned integration tests all pass; FR-7 race (tx A holds identity lock uncommitted, task B queues on pool, pg_locks waiter poll, then commit/join) verified without unique violation."
  - "Identity advisory lock key pubified (crates/relay-db/src/repos/identity.rs) with doc comment restricting locking intent; seam-0001 pattern replicated."
  - "Tier 3 canonical-only paddock suite initially timed out (harness readiness 180s), passed on re-run with warm cache (run 20260716-113652-508-f1d7); no production caller wired."
  - "cargo doc: no warnings on touched files; all pre-existing warnings pre-date this diff."
changed_files:
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
verification_summary: "All verification passed: cargo fmt, integration suite (5/5 tests), full db suite (148 tests unaffected), acceptance gate sweep (PASS), sqlx prepare (1 new entry, clean git status), cargo doc (warnings pre-existing), git diff --check (clean), canonical-only paddock (failed on harness timeout, passed on re-run with warm cache, run 20260716-113652-508-f1d7)."
followups: []
next_seam: "CH-006 slice 2: migrate handle_organization_member_added onto RefreshProviderRole (seam plan pending)"
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the full reviewable body.

## Human Summary

Implemented webhook member-upsert repo op (`OrgRepo::upsert_webhook_member`) with dual membership-write modes (RefreshProviderRole and PreserveExistingActive), identity advisory-lock integration test suite (5 tests, including FR-7 genuine two-connection race), and exports for downstream slices. Implemented per plan. All verification passed: unit/integration tests (153 tests, 0 failed), cargo fmt, git diff check, sqlx cache (1 new entry), Tier 3 canonical-only paddock suite (failed on harness timeout, passed on cache warm-up, run 20260716-113652-508-f1d7).

**Exact behavior change (Tier 3):** `crates/relay-db/src/repos/org.rs:upsert_webhook_member` pool-level operation with input struct, two membership-write modes dispatched by caller, outcome struct (shadow user, membership_written flag). `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` pubified. **Blast radius:** none at runtime this slice (no production caller wired); op contract deferred semantics (removed-row, concurrent-removal) decided in CH-006 slice 3 with user confirmation. Schema: one new `sqlx::query!` cache entry (insert-if-absent query), no migration.

## What Changed

**Repository operation — membership write paths:**
- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` enum with `RefreshProviderRole` (byte-parity existing refresh upsert) and `PreserveExistingActive` (new `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` insert-if-absent); PreserveExistingActive variant carries TODO marker: "CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller" — per plan.
- `crates/relay-db/src/repos/org.rs:upsert_webhook_member` pub pool-level op: begin → shadow upsert (identity advisory lock inside, private `insert_user_membership_if_absent_tx_with_source` dispatched by mode) → outcome — per plan.
- `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome` input/output structs with item-level rustdoc; outcome exposes `shadow` (user row) and `membership_written` flag (unconditionally true in refresh mode, insert-derived in preserve mode) — per plan.
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` private helper: `ON CONFLICT` insert-if-absent (rows_affected() == 1 tells caller row was new); calls `InsightStateRepo::ensure_user_insight_state_tx` only when row actually inserted (optimization, not required) — per plan.

**Public interface:**
- `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` fn → pub fn; doc comment added restricting use to lock derivation/observability, not out-of-repo locking — per plan (D5).
- `crates/relay-db/src/lib.rs` exports `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` from `repos::org` re-export block — per plan.

**Integration tests:**
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` new file (+365 lines): five planned tests all pass (`upsert_webhook_member_creates_shadow_user_and_membership`, `upsert_webhook_member_reuses_preexisting_global_shadow_user_without_membership`, `upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` [FR-7 two-connection race], `upsert_webhook_member_reactivates_freshly_removed_membership`, `upsert_webhook_member_preserve_mode_does_not_downgrade_existing_active_manager`). Local `seed_org` and `wait_for_advisory_lock_waiter` helpers mirror seam-0001 race pattern (tx A holds shadow identity lock uncommitted, spawns B through pool, polls `pg_locks` via pubified lock-key fn until B queues ungranted, commits A, joins B, asserts no unique violation, one user + membership rows, active state) — per plan (D6).

**SQLx cache:**
- `.sqlx/query-b6e2f81a...2b65.json` new cache entry for insert-if-absent `sqlx::query!` string — per plan.

No file path/behavior divergence from approved plan.

## Seam Boundary Check

- **Approved slice**: add `OrgRepo::upsert_webhook_member`, input/output structs, `WebhookMembershipMode` enum, private helper, lib.rs exports, pubify identity lock key, integration tests. Zero production callsite changes this slice. Slice 2 migrates `handle_organization_member_added` onto RefreshProviderRole; slice 3 migrates `auto_join_installation_sender` and retires `create_user`, may extend op contract.
- **Implemented slice**: reviewed diff stays strictly inside approved boundary — no production callsites wired, no callers added, all files match plan list.
- **Checklist remainder**: CH-006 slice 2 (callsite migration, callee operator refinement) and slice 3 (removed-row/concurrent-removal semantics with user confirmation, final migration, legacy retirement) remain.
- **Overscope check**: Pass. No changes outside the five approved files. Untracked `agent-tests/paddock.config.worktree.toml` (local harness config) not staged.

## Tier and Gate Check

- **Approved tier**: Tier 3 — op fixes membership provenance / write-path semantics both webhook paths inherit later; session precedent (seam 0004, repo op without caller) was Tier 3. Blast radius: none at runtime (no callsite wired); risk concentrated in op contract.
- **Actual diff tier**: Reviewed diff matches approved tier. Op contract deferral (removed-row, concurrent-removal semantics deferred to slice 3 with user confirmation) is intentional per plan; TODO marker present and readable.
- **Gate status**: Tier 3 plan already required reviewer approval + human `/discuss` gate pre-implementation. Tier 3 report requires report-reviewer approval + human `/discuss` gate pre-final commit. Paddock Tier 3 canonical-only mandatory pre-staging gate: run `20260716-113652-508-f1d7` passed (5 ok, 0 failed); harness readiness timeout on first attempt (run `20260716-102108-331-9a5e`, "No steps were executed"), passed on re-run with warm cache.
- **Risk alignment**: Plan risk matrix tied tier decision to op semantics (vs existing tx block), contract deferral boundaries, and race test stability. All three addressed per plan: semantics identical to refresh upsert (test 4 pins reactivation), contract deferral has explicit TODO and user-confirmation decision gate in slice 3, race test pattern from seam 0001 (proven on clean pool).

## Grounding and Standards

Per plan: session precedent seam 0001 (`sync_snapshot_member`, advisory-lock infra, race-test pattern). Diff consulted no new sources beyond plan citations.

## Production Deploy Safety

Per plan: single PR, stacked on `feat/rl301-ch-004-selector-staleness-fallback`. No production callsites wired; deploy safety is contained to op signature + test coverage. Next slice (CH-006 slice 2) adds callsites.

## Staged Files

- `.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json`
- `crates/relay-db/src/lib.rs`
- `crates/relay-db/src/repos/identity.rs`
- `crates/relay-db/src/repos/org.rs`
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs`

## Verification Completed

- `0008-fmt-check-20260716T101422Z-3d8a`: `cargo fmt --check` — passed, exit 0, no output.
- `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`: `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed, 5 passed / 0 failed (all five planned tests).
- `0008-integration-full-db-suite-20260716T101512Z-6b2e`: `cargo test -p relay-db --features integration` — passed, 148 passed / 0 failed; existing snapshot-race + identity suites unaffected.
- `0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`: `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-db).
- `0008-sqlx-prepare-cache-20260716T101902Z-4f7c`: `cargo sqlx prepare --workspace -- --tests --features integration` — passed, cache regenerated; 1 new entry (insert-if-absent query).
- `0008-sqlx-status-check-20260716T101957Z-a2d9`: `git status --short .sqlx/` — passed, exactly one line (the new entry); nothing else.
- `0008-cargo-doc-warnings-20260716T102004Z-58b1`: `cargo doc --no-deps --workspace` — passed with warnings, exit 0; relay-db emitted 6 pre-existing warnings (`session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, unclosed IngestionRun HTML tag, two private-link warnings on `create_discovered_repo` / `create_discovered_repo_with_provider_identity`), none on touched files (org.rs, identity.rs, lib.rs); relay-api emitted 1 pre-existing warning.
- `0008-git-diff-check-20260716T102052Z-c3e6`: `git diff --check` — passed, exit 0, clean.
- `0008-paddock-canonical-only-20260716T102108Z-7d4f`: `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — FAILED, paddock run `20260716-102108-331-9a5e`; harness readiness timeout (180s waiting on app stack); report.md: Status FAILED, "No steps were executed". Canonical-only suite drives GitHub OAuth login/onboarding flows; no step calls new op, no production caller wired.
- `0008-paddock-canonical-only-20260716T113652Z-2b8c`: `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — PASSED, paddock run `20260716-113652-508-f1d7`; 5 ok / 0 warn / 0 failed / 0 skipped / 1 setup; exit 0; Tier 3 canonical-only mandatory pre-staging gate satisfied.

**Scope note:** Full FTUE e2e not required (no callsite wired); flow-level coverage lands with slices 2/3 per plan. Paddock gate: first run timeout was harness readiness on an unwarmed build cache; re-run on same pool with warm cache passed. Both runs on same git state, same code.

## Risk Matrix

Plan risk matrix (all scenarios):
- Op semantics diverge from member_added's current tx block: **Addressed** — identical primitives/arguments per plan; test 4 pins reactivation.
- Refresh-only contract lets slice 3 downgrade active manager: **Addressed** — PreserveExistingActive mode per plan; test 5 pins it.
- Preserve mode inserts fresh active membership (previously removed installer): **Deferred to CH-006 slice 3** — no callsite wired; TODO marker + user-confirmation gate in code.
- Preserve mode races concurrent member_removed: **Deferred to CH-006 slice 3** — same user-confirmation decision; TODO marker on variant.
- Race test flakes on pg_locks polling: **Addressed** — seam-0001 pattern replicated (tx A holds lock uncommitted, B queues on pool, pg_locks waiter poll, A commits, B joins, asserts no unique violation).
- pub lock-key fn invites out-of-repo locking: **Addressed** — doc comment restricts intent to lock derivation/observability.

No new risks vs plan. Matrix unchanged.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` doc comment carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` — CH-006 slice 3 removes marker when semantics finalized.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` — doc comment TODO marker deferring removed-row/concurrent-removal semantics to slice 3 with user-confirmation gate; no production caller can call this variant without that gate decision. Verify intent is clear.
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` clause. Verify partial unique index (active rows only) matches schema + intent.
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` (FR-7) — tx A holds identity advisory lock uncommitted, spawns task B on pool (will queue), polls `pg_locks` until B is ungranted, commits A (releases lock), joins B (acquires lock, completes). Verify pg_locks waiter does not timeout, and no unique violation surfaces.
  - `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` — now pub (was private). Doc comment restricts intent to lock derivation/observability; out-of-repo locking forbidden. Verify comment is present and matches seam-0001 precedent.

- **Local verification**
  - Start from clean state at HEAD (commit message TBD). Run `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests`. Expect 5 passed, 0 failed. Run `cargo test -p relay-db --features integration` (full db suite). Expect 148 passed, 0 failed, unaffected snapshot-race + identity suites.
  - Run `git diff --cached --name-only`. Expect the five staged files above, no others.
  - Run `git diff --cached` and verify no staging artifacts (no local config, no test-only workarounds).

- **Paddock gate (Tier 3, mandatory pre-staging)**
  - Evidence: paddock run `20260716-113652-508-f1d7` (second run, warm cache). Canonical-only suite: 5 ok, 0 failed. No production caller; op not exercised by suite, gate satisfied by coverage of existing paths.

## If Approved

**Proposed commit message:**
```
seam 0008 (CH-006): webhook member-upsert repo op + FR-7 race proof

Add OrgRepo::upsert_webhook_member pool-level operation with dual
membership-write modes (RefreshProviderRole, PreserveExistingActive),
input/output structs, identity advisory-lock integration test suite (5
tests including FR-7 genuine two-connection race), and lib.rs exports.

WebhookMembershipMode::PreserveExistingActive defers removed-row /
concurrent-removal semantics to CH-006 slice 3 (with user confirmation);
TODO marker present in doc comment.

Identity advisory lock key pubified (identity.rs:user_identity_advisory_lock_key)
with intent-restrictive doc comment.

Zero production callsites wired this slice. Schema: one new sqlx cache
entry (insert-if-absent query).

Verification: 5 unit/integration tests passed, full db suite (148 tests)
unaffected, cargo fmt/doc/git checks passed, Tier 3 canonical-only paddock
gate passed (run 20260716-113652-508-f1d7, 5 ok / 0 failed), sqlx cache
regenerated with 1 new entry only.

Addresses: RL-301 membership provenance / write-path semantics fix
(slice 1 of 3); seam 0008 (Tier 3, CH-006).
```

**Next seam candidate:**
- **Checklist ID**: CH-006 slice 2
- **Likely scope**: Migrate `handle_organization_member_added` (webhook callsite) onto `upsert_webhook_member` with RefreshProviderRole mode; parallel to slice 1 semantics refinement, pre-slice-3 user-confirmation gate.
- **Plan path**: Pending approval; likely `.seams/RL-301/0009-CH-006-webhook-callsite-migration-plan.md`.
