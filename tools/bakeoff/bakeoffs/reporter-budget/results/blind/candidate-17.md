---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — the op fixes the membership provenance / write-path semantics both webhook paths inherit in later slices; session precedent (seam 0004) was Tier 3. Blast radius: none at runtime in this slice — no production caller; risk concentrated in the op's contract."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "single_commit"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7"
plan_doc: "docs/plans/2026-07-15-org-member-sync-correctness-rl301.md"
plan_path: ".seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md"
description: "Implements the webhook member-upsert repository operation with concurrent snapshot shadow-upsert race test, per approved plan. No production callers wired; zero runtime blast radius this slice."
summary: "Implemented OrgRepo::upsert_webhook_member with two membership write modes and FR-7 genuine concurrency test; all verification passed on second paddock run."
key_points:
  - "WebhookMembershipMode enum (RefreshProviderRole, PreserveExistingActive) with caller-mode membership write."
  - "OrgRepo::upsert_webhook_member shadows then upserts membership via mode-dispatched write; returns shadow user and membership_written flag."
  - "All 5 planned tests passed; cargo fmt, integration suite, cargo doc, git diff --check all passed."
  - "First paddock run timed out (harness readiness); second run (after 75min cache warm) passed 5 ok / 0 failed."
  - "TODO marker on PreserveExistingActive defers removed/concurrent-removal semantics to CH-006 slice 3 with user confirmation."
changed_files:
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
verification_summary: "All verification passed. Cargo fmt, integration tests (5 planned + 148 full suite), cargo doc (pre-existing warnings only), git diff --check, sqlx cache, and paddock canonical-only (second run) all passed."
followups: ["CH-006 slice 2 wires handle_organization_member_added onto RefreshProviderRole", "CH-006 slice 3 resolves removed/concurrent-removal semantics and wires auto_join_installation_sender"]
next_seam: "CH-006 slice 2"
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof

Front matter above is the skim index — seam plan path, issue, branch, tier, checklist IDs, PR/merge strategy, and plan doc all live there. Sections below are the full reviewable body. This report is a delta against the approved plan; where the diff matched, it is noted per plan.

## Human Summary

Implemented `OrgRepo::upsert_webhook_member` — a repository op that atomically shadows a webhook-supplied user identity and upserts membership via caller-specified mode (refresh existing or preserve-if-absent active). The op is endpoint-agnostic and carries no production caller in this slice; both membership write modes are tested including a genuine two-connection race (FR-7) against the snapshot shadow-upsert path. Implemented per plan; divergence: first paddock run timed out on harness readiness, second run after cache warm passed 5 ok / 0 failed at `20260716-113652-508-f1d7`.

**Tier 3 detail:** `crates/relay-db/src/repos/org.rs:fn upsert_webhook_member` adds an atomic identity-shadowing + membership write pipeline; the `WebhookMembershipMode::PreserveExistingActive` variant executes an INSERT-if-absent (`ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING`) membership write with a TODO marker deferring removed-row / concurrent-removal semantics to slice 3 — no production caller is wired in this slice, so the contract is not yet final. Blast radius: schema-only (new `sqlx` cache entry); zero runtime impact until a caller dispatches a mode.

## What Changed

- **Repository operation:** `crates/relay-db/src/repos/org.rs` (+188/-0) — `WebhookMembershipMode` enum (`RefreshProviderRole`, `PreserveExistingActive`), `WebhookMemberUpsertInput` and `WebhookMemberUpsertOutcome` structs (all with item-level rustdoc), private `insert_user_membership_if_absent_tx_with_source` (uses `ON CONFLICT ... WHERE removed_at IS NULL DO NOTHING`, calls `InsightStateRepo::ensure_user_insight_state_tx` only on insert), public pool-level `upsert_webhook_member` op. Per plan.
- **Advisory lock key made public:** `crates/relay-db/src/repos/identity.rs` (+5/-1) — `user_identity_advisory_lock_key` changed from private to `pub fn`; doc comment added (lock-derivation and observability intent, restricts out-of-repo use). Per plan.
- **Library exports:** `crates/relay-db/src/lib.rs` (+1/-1) — adds `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to `repos::org` re-export block. Per plan.
- **Integration test suite:** `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new, +365) — 5 planned tests; local `seed_org` + `wait_for_advisory_lock_waiter` helpers; test 3 holds tx A on the snapshot shadow-upsert path with the identity lock uncommitted, spawns B through the pool, polls `pg_locks` via the now-pub key fn until B queues ungranted, then commits A and joins B — asserts no unique violation, one `users` row, one `user_identities` row, active membership. Per plan.
- **SQLx cache:** `.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json` (new) — single cache entry for insert-if-absent prepared query. Per plan.

## Seam Boundary Check

**Approved slice:** Implement `OrgRepo::upsert_webhook_member` with both membership write modes (caller-mode dispatch), integration tests including FR-7 concurrency race, zero production callsites.

**Implemented slice:** Diff stays within boundary — all 5 files match expected list, no callsite changes, no schema migration.

**Checklist remainder:** CH-006 slice 2 wires `handle_organization_member_added` onto `RefreshProviderRole` mode; slice 3 wires `auto_join_installation_sender` onto `PreserveExistingActive` mode and retires `create_user` — both slices may extend or change the op's contract (removed-row and concurrent-removal semantics to be decided with user confirmation in slice 3 before any production caller).

**Overscope check:** Pass.

## Tier and Gate Check

**Approved tier:** Tier 3 — session precedent (seam 0004, repo op without caller) was Tier 3; this op fixes membership provenance / write-path semantics both webhook paths inherit in later slices.

**Actual diff tier:** Tier 3 — no change to tier-driving surface. The diff introduces only repository op + tests; no production caller or schema migration.

**Gate status:** Plan required reviewer + `/discuss` human approval before implementation (met pre-review); report requires report-reviewer approval + `/discuss` human approval before final commit and any publication per Tier 3 gate.

**Risk alignment:** Per plan; no divergence.

## Production Deploy Safety

No production callers wired in this slice — op is reachable only via internal repo methods. Merge to `feat/rl301-ch-004-selector-staleness-fallback` on PR #421 introduces zero runtime risk per stacked-PR strategy.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

## Verification Completed

| Run ID | Command | Outcome | Evidence |
|--------|---------|---------|----------|
| `0008-fmt-check-20260716T101422Z-3d8a` | `cargo fmt --check` | Passed | exit 0, no output |
| `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` | `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` | Passed | 5 passed, 0 failed (all 5 planned tests) |
| `0008-integration-full-db-suite-20260716T101512Z-6b2e` | `cargo test -p relay-db --features integration` | Passed | 148 passed, 0 failed; existing snapshot-race + identity suites unaffected |
| `0008-acceptance-gate-changed-sweep-20260716T101841Z-e153` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | Passed | Overall: PASS (relay-db) |
| `0008-sqlx-prepare-cache-20260716T101902Z-4f7c` | `cargo sqlx prepare --workspace -- --tests --features integration` | Passed | 1 new entry (insert-if-absent query); cache regenerated |
| `0008-sqlx-status-check-20260716T101957Z-a2d9` | `git status --short .sqlx/` | Passed | Exactly one line: the new entry; nothing else |
| `0008-cargo-doc-warnings-20260716T102004Z-58b1` | `cargo doc --no-deps --workspace` | Passed with warnings | exit 0; relay-db: 6 warnings (pre-existing symbols, none touching `org.rs`, `identity.rs`, `lib.rs`); relay-api: 1 pre-existing warning |
| `0008-git-diff-check-20260716T102052Z-c3e6` | `git diff --check` | Passed | exit 0, clean |
| `0008-paddock-canonical-only-20260716T102108Z-7d4f` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | Failed | paddock run `20260716-102108-331-9a5e`; harness readiness timeout (180s, app stack did not start in time); report.md: Status FAILED, "No steps were executed" — no test coverage this attempt |
| `0008-paddock-canonical-only-20260716T113652Z-2b8c` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | Passed | paddock run `20260716-113652-508-f1d7`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0; report at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` |

**Coverage detail:** First paddock attempt failed before any test step executed (harness readiness timeout on app stack). Retry after ~75 minutes (cache warm) passed 5 ok / 0 failed. The canonical-only suite drives GitHub OAuth login/onboarding flows; no step in it calls the new op (correct — zero production caller in this slice). All verification gates passed on second attempt.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` doc comment carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Per plan, this marker defers removed-row preservation and concurrent-removal race semantics to slice 3; slice 3 will decide these behaviors with user confirmation before any production caller is wired.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:fn upsert_webhook_member` — verify the identity advisory lock is held inside the shadow upsert, tx commits after both operations, and mode-dispatch on membership write.
  - `crates/relay-db/src/repos/org.rs:fn insert_user_membership_if_absent_tx_with_source` — verify the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` clause and that `InsightStateRepo::ensure_user_insight_state_tx` is called only when rows_affected() == 1.
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:test_upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` — the two-connection race: tx A holds the identity lock uncommitted, task B queues via the pool, `pg_locks` poll until B is ungranted, then A commits and B joins; verify no unique violation occurs and the outcome is exactly one user + one active membership.

- **Verify run evidence**
  - Integration test suite passed 5/5 planned tests (run `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`).
  - Full relay-db suite passed 148/148 with no regression (run `0008-integration-full-db-suite-20260716T101512Z-6b2e`).
  - Paddock canonical-only passed on second attempt (run `0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`).
  - SQLx cache contains exactly one new entry (run `0008-sqlx-status-check-20260716T101957Z-a2d9`).

## If Approved

**Proposed commit message:**

```
CH-006: Implement OrgRepo::upsert_webhook_member with caller-mode membership write

Adds OrgRepo::upsert_webhook_member — a repository op that atomically shadows
a webhook-supplied user identity and upserts membership via caller-specified
mode: RefreshProviderRole (byte-parity with existing member_added tx block) or
PreserveExistingActive (insert-if-absent active membership preservation).

Introduces WebhookMembershipMode enum, WebhookMemberUpsertInput/Outcome structs,
private insert-if-absent helper, and IdentityRepo::user_identity_advisory_lock_key
made pub for pg_locks waiter handshake.

Includes integration test suite with FR-7 genuine two-connection concurrency race
(tx A holds identity lock uncommitted; task B via pool; pg_locks poll until B
queued ungranted; A commits; B joins; no unique violation).

No production callers wired this slice. PreserveExistingActive variant carries
TODO marker deferring removed/concurrent-removal semantics to CH-006 slice 3
with user confirmation.

Fixes: RL-301
```

**Next seam candidate:** CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole` mode; includes audit of all incoming webhook payloads and member_added tx block semantics parity.
