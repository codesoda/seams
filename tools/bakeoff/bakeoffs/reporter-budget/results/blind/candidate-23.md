---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — the op fixes membership provenance/write-path semantics both webhook paths inherit in later slices; session precedent (seam 0004) was Tier 3. Blast radius: none at runtime in this slice (no production caller wired)."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7 (current HEAD); PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md"
description: "Implements OrgRepo::upsert_webhook_member (+ input/output structs, WebhookMembershipMode caller mode, private insert-if-absent helper, pub IdentityRepo::user_identity_advisory_lock_key, and repo-level integration tests including FR-7 genuine two-connection race). Zero production callsite changes this slice."
summary: "OrgRepo::upsert_webhook_member op + race-safe membership write modes implemented and verified; no production callers wired."
key_points:
  - "Diff matches plan exactly across 5 staged files; no design deviations."
  - "TODO @agent marker on PreserveExistingActive variant present as planned."
  - "All 5 integration tests passed; full db suite unaffected (148 tests)."
  - "Paddock suite passed on retry (first attempt harness timeout); no production callers tested (none wired)."
  - "Tier 3 gate: human approval required before commit."
changed_files:
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
verification_summary: "All verification commands passed. Cargo fmt, integration tests (5/5 planned), full db suite (148 tests), acceptance gate, sqlx prepare, cargo doc, git diff check all clean. Paddock canonical-only suite passed on retry (20260716-113652-508-f1d7); first attempt timed out on harness readiness."
followups:
  - "CH-006 slice 2: migrate handle_organization_member_added onto RefreshProviderRole."
  - "CH-006 slice 3: migrate auto_join_installation_sender onto PreserveExistingActive; decide removed-row and concurrent-removal semantics with user confirmation before wiring any production caller."
next_seam: null
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 — Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

The seam implements `OrgRepo::upsert_webhook_member` — a pool-level transaction combining shadow-user upsert (identity advisory lock inside) with mode-dispatched membership write (refresh-only or insert-if-absent), returning shadow and written outcome. All 5 planned integration tests passed, including the genuine two-connection race test (FR-7) proving the advisory-lock pattern under concurrent shadow-upsert contention. No production callers are wired this slice. 

Implemented per plan. Verification completed: all commands passed (cargo fmt, integration suite 5/5, full db 148/148, sqlx, cargo doc, git diff, paddock canonical-only retry). 

**Tier 3 risky change:** `WebhookMembershipMode::PreserveExistingActive` branch adds `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` insert-if-absent path (file `crates/relay-db/src/repos/org.rs:upsert_webhook_member`). Removed-row and concurrent-removal semantics deferred to CH-006 slice 3 with user confirmation; TODO marker present. Blast radius: none at runtime (no caller wired); schema-safe (index and columns pre-existing); data-model impact deferred (slice 3 decision).

## What Changed

**Repository operations:**
- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` — new enum variant `RefreshProviderRole` (byte-parity refresh upsert) and `PreserveExistingActive` (insert-if-absent with TODO marker on removed/concurrent semantics), per plan D2.
- `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput` + `WebhookMemberUpsertOutcome` — input struct (org_id, user_id, external_username, provider, role, membership_source, mode) and outcome struct (shadow user, membership_written flag), per plan D3. Both carry item-level rustdoc.
- `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — new pub pool-level op: tx begin → shadow upsert (identity advisory lock inside) → mode-dispatched write → commit → outcome. Private `insert_user_membership_if_absent_tx_with_source` helper implements insert-if-absent with insight-state ensure only on insertion, per plan D2 and seam-0001 pattern.
- `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` — changed from private to `pub fn`, adding doc comment (lock derivation/observability intent, not out-of-repo locking), per plan D5. No body change.

**Exports and tests:**
- `crates/relay-db/src/lib.rs` — adds `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to repos::org re-export block.
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — new file with 5 integration tests (all passed) and local helpers `seed_org` + `wait_for_advisory_lock_waiter`, per plan D6. Test 3 holds tx A (shadow upsert + identity lock) uncommitted, spawns B through pool, polls `pg_locks` via the pub key fn until B queues ungranted, commits A, joins B — asserts no unique violation and correct membership outcome.

**Prepared query:**
- `.sqlx/query-b6e2f81a...2b65.json` — one new cache entry for the insert-if-absent `sqlx::query!` string; sole `.sqlx/` change.

## Seam Boundary Check

- **Approved slice**: add `OrgRepo::upsert_webhook_member` + input/output structs, `WebhookMembershipMode` caller mode, private insert-if-absent helper, lib.rs exports, `pub IdentityRepo::user_identity_advisory_lock_key`, and repo-level integration tests including FR-7 race; zero production callsite changes.
- **Implemented slice**: reviewed diff (5 staged files, 560 insertions, 2 deletions) stays exactly inside the approved boundary. No callsite wired. No schema migrations.
- **Checklist remainder**: CH-006 slice 2 (migrate `handle_organization_member_added` onto `RefreshProviderRole`) and slice 3 (migrate `auto_join_installation_sender` onto `PreserveExistingActive`; decide removed-row/concurrent-removal semantics with user confirmation before wiring any production caller).
- **Overscope check**: Pass. Diff is tightly scoped to the op + tests.

## Tier and Gate Check

- **Approved tier**: Tier 3 (op fixes membership provenance/write-path semantics inherited by later webhook paths; session precedent seam 0004 was Tier 3; blast radius none at runtime this slice).
- **Actual diff tier**: reviewed diff remains Tier 3. No new tier-driving surfaces. `PreserveExistingActive` mode's removed-row semantics deferred to slice 3 with explicit TODO and user confirmation gate — scope stays confined.
- **Gate status**: Tier 3 plan gate already satisfied (reviewer + `/discuss` human approval before implementation). Tier 3 report gate requires report-reviewer approval + `/discuss` human approval before final commit and publication.
- **Risk alignment**: All plan risk matrix scenarios addressed or deferred with explicit user-confirmation gate (D2, plan Risk row 3/4). No new risks.

## Production Deploy Safety

Per plan and Branching Strategy: stacked PR on `feat/rl301-ch-004-selector-staleness-fallback` (current HEAD `8f4c2a1d7`). No production callsite wired; zero runtime blast radius this slice. Schema and indices pre-existing (seam 0001 established); no new migrations. Merge behind stacked PR 2x2 coordination gate (CH-004 must land first).

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

## Verification Completed

| run-id | command | outcome | notes |
|--------|---------|---------|-------|
| `0008-fmt-check-20260716T101422Z-3d8a` | `cargo fmt --check` | passed | exit 0, no output |
| `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` | `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` | passed | 5 tests passed (all 5 planned: create_shadow, reuse_shadow, race_concurrent_snapshot, reactivate_removed, preserve_no_downgrade_active_manager) |
| `0008-integration-full-db-suite-20260716T101512Z-6b2e` | `cargo test -p relay-db --features integration` | passed | 148 tests passed; existing snapshot-race + identity suites unaffected |
| `0008-acceptance-gate-changed-sweep-20260716T101841Z-e153` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | passed | Overall: PASS (relay-db) |
| `0008-sqlx-prepare-cache-20260716T101902Z-4f7c` | `cargo sqlx prepare --workspace -- --tests --features integration` | passed | cache regenerated; 1 new entry (insert-if-absent query) |
| `0008-sqlx-status-check-20260716T101957Z-a2d9` | `git status --short .sqlx/` | passed | exactly one line: new entry; no other changes |
| `0008-cargo-doc-warnings-20260716T102004Z-58b1` | `cargo doc --no-deps --workspace` | passed | exit 0; relay-db: 6 pre-existing warnings (none on touched files: org.rs, identity.rs, lib.rs); relay-api: 1 pre-existing warning |
| `0008-git-diff-check-20260716T102052Z-c3e6` | `git diff --check` | passed | exit 0, clean |
| `0008-paddock-canonical-only-20260716T102108Z-7d4f` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | paddock run `20260716-102108-331-9a5e`; harness readiness timeout (180s); report.md: "No steps were executed" |
| `0008-paddock-canonical-only-20260716T113652Z-2b8c` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` (retry) | passed | paddock run `20260716-113652-508-f1d7`; 5 ok / 0 failed / 0 skipped; exit 0; report at agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md |

**Canonical-only scope:** GitHub OAuth login/onboarding flows; no step calls the new `upsert_webhook_member` op (none in production either — no callers wired this slice). Test pass confirms no regression in existing auth flow.

**Not covered (per plan):** Full FTUE e2e deferred to slices 2/3 when production callers are wired.

## Risk Matrix

Per plan, all risks addressed or deferred with explicit user-confirmation gate:

| Scenario | Decision level | Status |
|----------|---|---|
| Op semantics diverge from member_added's current tx block | Agent may decide | Addressed — identical primitives/arguments; test 4 (reactivate_freshly_removed) pins reactivation |
| Refresh-only contract lets slice 3 downgrade an active manager | Agent may decide | Addressed — PreserveExistingActive mode + test 5 (preserve_no_downgrade) pins immutability |
| Preserve mode inserts fresh active membership when only a removed row exists | Agent must confirm with user | Deferred to CH-006 slice 3 — no caller wired; TODO marker on variant |
| Preserve mode races a concurrent member_removed: INSERT waits out conflict and lands after removal commits | Agent must confirm with user | Deferred to CH-006 slice 3 — same user-confirmation decision; TODO marker on variant |
| Race test flakes on pg_locks polling | Agent may decide | Addressed — seam-0001 proven pattern; test 3 passed on integration suite |
| pub lock-key fn invites out-of-repo locking | Agent may decide | Addressed — doc comment restricts intent to observability/lock derivation |

## Deferred Cleanup

Code includes `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` on `WebhookMembershipMode::PreserveExistingActive` variant in `crates/relay-db/src/repos/org.rs:upsert_webhook_member`. This is intentional per plan D2 and tied to the user-confirmation gate in slice 3.

## Manual Review Guide

**Read closely:**
- `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — transaction structure (shadow upsert → mode dispatch → commit); mode-conditional `membership_written` outcome flag. Insight-state ensure only on insert (not on reuse).
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` clause; see comment on deferred removed-row semantics.
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` (test 3) — advisory-lock hold/waiter/commit sequence; verify pg_locks polling pattern matches seam-0001 precedent.

**Local verification:**
- All verification runs in the table above can be re-run via the recorded run-ids. To spot-check: `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` should produce 5/5 passed. `cargo doc --no-deps relay-db` should emit zero warnings on touched files.

## If Approved

- **Proposed commit message:**
  ```
  ch-006: Add OrgRepo::upsert_webhook_member op with RefreshProviderRole and 
  PreserveExistingActive modes (slice 1 of 3)
  
  Implements the composed webhook member-upsert repository operation plus 
  input/output structs, membership write modes, and repo-level integration 
  tests including FR-7 genuine two-connection race proof. 
  
  PreserveExistingActive mode's removed-row and concurrent-removal semantics 
  are deferred to slice 3 with user confirmation gate before any production 
  caller is wired; a TODO marker is present on the variant.
  
  Slice 2 will migrate handle_organization_member_added onto RefreshProviderRole.
  Slice 3 will migrate auto_join_installation_sender onto PreserveExistingActive.
  
  Zero production callers this slice; blast radius confined to the op contract.
  
  Fixes RL-301 (#344 slice 1).
  ```

- **Next seam candidate:** CH-006 slice 2 — migrate `handle_organization_member_added` event handler onto `OrgRepo::upsert_webhook_member` with `RefreshProviderRole` mode. Likely Tier 2–3 (single callsite, no new race patterns). Plan should confirm which existing member_added tests become integration tests on the op + plan new verification scope.
