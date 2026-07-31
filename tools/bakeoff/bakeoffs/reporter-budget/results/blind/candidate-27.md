---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — op establishes the membership write-path semantics both webhook paths inherit in later slices; contract risk concentrated here; no runtime blast radius this slice (no production caller). Matches session precedent: seam 0004 repo-op-without-caller was Tier 3."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: stacked_pr
seam_pr_shape: "stacked feature branch; PR targets feat/rl301-ch-004-selector-staleness-fallback"
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Seam report for the webhook member-upsert repo op (CH-006 slice 1): adds OrgRepo::upsert_webhook_member with two caller modes, five repo-level integration tests including the FR-7 race, and makes user_identity_advisory_lock_key pub. No production caller wired."
summary: "OrgRepo::upsert_webhook_member and its five integration tests implemented per plan with no design deviations; all verification commands passed; paddock first run failed on harness timeout (no steps executed), re-run passed."
key_points:
  - "upsert_webhook_member, WebhookMembershipMode, WebhookMemberUpsertInput, WebhookMemberUpsertOutcome added to org.rs per plan."
  - "All 5 planned integration tests passed; full relay-db suite 148/0."
  - "Paddock first run failed (harness readiness timeout, no steps executed); second run 5 ok / 0 failed."
  - "PreserveExistingActive removed-row/concurrent-removal semantics deferred to CH-006 slice 3 with TODO marker and user-confirmation gate."
changed_files:
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
verification_summary: "cargo fmt, targeted integration tests (5/5), full relay-db suite (148/0), changed-sweep, sqlx prepare, sqlx status, cargo doc, git diff --check all passed. Paddock: first run FAILED (harness timeout, no steps); second run PASSED (5 ok, paddock run 20260716-113652-508-f1d7)."
followups:
  - "CH-006 slice 2: migrate handle_organization_member_added onto RefreshProviderRole."
  - "CH-006 slice 3: migrate auto_join_installation_sender onto PreserveExistingActive, retire create_user, resolve removed-row/concurrent-removal semantics with user confirmation before wiring any production caller."
next_seam: "CH-006 slice 2 — handle_organization_member_added caller migration"
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 — Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

`OrgRepo::upsert_webhook_member` shipped with two caller modes (`RefreshProviderRole`, `PreserveExistingActive`), supporting structs, a private insert-if-absent helper, and five repo-level integration tests — including the FR-7 genuine two-connection race against the snapshot shadow-upsert path. `IdentityRepo::user_identity_advisory_lock_key` was made `pub`. Zero production callers are wired; this slice is test-reachable only.

Implemented per plan. No design deviations.

All eight plan verification commands passed. Paddock first run failed (harness readiness timeout at 180 s, no steps executed, seams run `0008-paddock-canonical-only-20260716T102108Z-7d4f`); re-run after warm build cache passed 5 ok / 0 failed (seams run `0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`).

**Tier 3 — exact change in staged diff:** `crates/relay-db/src/repos/org.rs` adds `upsert_webhook_member` (pub, pool-level), which writes to `user_identities` (via shadow upsert, advisory-locked) and `org_members` (via mode-dispatched membership write). `PreserveExistingActive` applies `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` — insert-if-absent against the active partial index; removed-row and concurrent-removal semantics for this mode are explicitly **not** production-final and carry a `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` marker. `user_identity_advisory_lock_key` in `identity.rs` is now `pub`. Three new public types are exported from `lib.rs`. **Blast radius:** zero at runtime this slice — no production caller; all writes are test-initiated only. Slices 2 and 3 wire the callers; slice 3 finalizes `PreserveExistingActive` contract after user confirmation.

## What Changed

**Repository op (CH-006)**
- `crates/relay-db/src/repos/org.rs` — adds `WebhookMembershipMode` enum (two variants with item-level rustdoc; `PreserveExistingActive` carries the TODO slice-3 marker), `WebhookMemberUpsertInput<'_>` and `WebhookMemberUpsertOutcome` structs (item-level rustdoc), private `insert_user_membership_if_absent_tx_with_source` helper (insert-if-absent; calls `InsightStateRepo::ensure_user_insight_state_tx` only on actual insert), and `upsert_webhook_member` pub fn (begin → shadow upsert → mode-dispatched membership write → commit → outcome). Per plan D1–D4.
- `crates/relay-db/src/repos/identity.rs` — `user_identity_advisory_lock_key` promoted to `pub fn`; doc comment added (lock-derivation/observability intent). Body unchanged. Per plan D5.
- `crates/relay-db/src/lib.rs` — adds `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to the `repos::org` re-export block. Per plan.

**Tests (CH-006)**
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new) — all 5 planned tests; local `seed_org` and `wait_for_advisory_lock_waiter` helpers duplicated from seam-0001 race file. Per plan D6.

**SQLx cache**
- `.sqlx/query-b6e2f81a...2b65.json` (new) — cache entry for the insert-if-absent `sqlx::query!` string. Only `.sqlx` change; per plan.

## Seam Boundary Check

- **Approved slice:** add `upsert_webhook_member` + input struct + `WebhookMembershipMode` + outcome struct + private insert-if-absent helper + lib.rs exports + `pub` on `user_identity_advisory_lock_key` + repo-level integration tests; zero production callsite changes.
- **Implemented slice:** matches exactly. 5 staged files per plan (4 expected + 1 new `.sqlx` entry); no callsite changes; diff stat 5 files, 560 insertions, 2 deletions.
- **Checklist remainder:** CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole`; CH-006 slice 3 — migrate `auto_join_installation_sender` onto `PreserveExistingActive`, retire `create_user`, resolve `PreserveExistingActive` removed-row/concurrent-removal semantics with user confirmation before any production caller is wired.
- **Overscope check:** Pass.

## Tier and Gate Check

- **Approved tier:** Tier 3 — op fixes membership provenance/write-path semantics; blast radius none this slice; plan cited seam-0004 precedent.
- **Actual diff tier:** Tier 3 unchanged. No new tier-driving surface introduced; no production caller; no schema migration; no auth or session change.
- **Gate status:** Plan required report-reviewer approval + `/discuss` human approval before implementation (satisfied). This report requires report-reviewer approval + `/discuss` human approval before final commit and publication.
- **Risk alignment:** Plan risk matrix row "Op semantics diverge from member_added's current tx block" — addressed, identical primitives; test 4 pins reactivation. Row "Refresh-only contract lets slice 3 downgrade an active manager" — addressed, `PreserveExistingActive` mode + test 5 pins it. Two user-confirmation rows deferred to slice 3, per plan. No new risks.

## Production Deploy Safety

Stacked PR targeting `feat/rl301-ch-004-selector-staleness-fallback`. No production caller wired; no behavior change at runtime. Safe to merge in stack order; full flow-level coverage lands with slices 2 and 3.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

Untracked, not staged: `agent-tests/paddock.config.worktree.toml` (local harness config, not part of this seam).

## Verification Completed

- `cargo fmt --check` — passed, exit 0 (`0008-fmt-check-20260716T101422Z-3d8a`)
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed, 5 passed 0 failed (all 5 planned tests) (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`)
- `cargo test -p relay-db --features integration` — passed, 148 passed 0 failed; existing snapshot-race and identity suites unaffected (`0008-integration-full-db-suite-20260716T101512Z-6b2e`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed, cache regenerated, 1 new entry (insert-if-absent query) (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`)
- `git status --short .sqlx/` — passed, exactly one line (the new entry, nothing else) (`0008-sqlx-status-check-20260716T101957Z-a2d9`)
- `cargo doc --no-deps --workspace` — passed with warnings; exit 0; relay-db: 6 warnings, all naming symbols this diff never touches (`session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, unclosed `IngestionRun` HTML tag, two private-link warnings on `create_discovered_repo`/`create_discovered_repo_with_provider_identity`); relay-api: 1 pre-existing warning; no warning references `org.rs`, `identity.rs`, or `lib.rs` symbols (`0008-cargo-doc-warnings-20260716T102004Z-58b1`)
- `git diff --check` — passed, exit 0, clean (`0008-git-diff-check-20260716T102052Z-c3e6`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** (first run): harness readiness timeout 180 s; paddock run `20260716-102108-331-9a5e`; report.md Status FAILED, "No steps were executed" (`0008-paddock-canonical-only-20260716T102108Z-7d4f`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **PASSED** (re-run after warm build cache, ~75 min later): 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0; paddock run `20260716-113652-508-f1d7`; evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` (`0008-paddock-canonical-only-20260716T113652Z-2b8c`)

Coverage note: the canonical-only suite drives GitHub OAuth login/onboarding flows; no step calls `upsert_webhook_member` — no production caller is wired this slice. Full flow-level coverage lands with slices 2 and 3.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` — carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Exists because removed-row and concurrent-removal semantics are not production-final; the decision requires user confirmation (plan risk rows 3–4). Cleaned up by CH-006 slice 3.

## Manual Review Guide

**Read closely**
- `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` clause; confirm it targets the active partial index and that `membership_written` is derived from `rows_affected() == 1`. Verify `InsightStateRepo::ensure_user_insight_state_tx` is called only when a row was actually inserted.
- `crates/relay-db/src/repos/org.rs:PreserveExistingActive` — confirm the TODO marker is present exactly as specified in the plan; this is the only signal blocking premature production wiring.
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation` — the `pg_locks` waiter handshake: tx A holds the identity advisory lock uncommitted, task B is spawned through the pool, `pg_locks` is polled via the now-pub `user_identity_advisory_lock_key` until B queues ungranted, then A commits and B is joined. Verify assertions: no unique violation, one `users` row, one `user_identities` row, active membership.

**Paddock**
- First paddock run failed on harness readiness before any test steps ran; the failure is infrastructure, not a product regression. Re-run evidence is at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` (seams run `0008-paddock-canonical-only-20260716T113652Z-2b8c`). Reviewer should confirm the re-run exit 0 and 5 ok before approving.

## If Approved

Proposed commit message:
```
feat(relay-db): add OrgRepo::upsert_webhook_member + webhook member-upsert integration tests (CH-006 slice 1)

- Adds WebhookMembershipMode (RefreshProviderRole, PreserveExistingActive),
  WebhookMemberUpsertInput, WebhookMemberUpsertOutcome to org.rs
- Adds private insert-if-absent helper; pub upsert_webhook_member pool-level fn
- Makes IdentityRepo::user_identity_advisory_lock_key pub (D5)
- Exports new public types from lib.rs
- Adds webhook_member_upsert_integration_tests.rs (5 tests, FR-7 race test)
- Adds .sqlx cache entry for insert-if-absent query

PreserveExistingActive removed-row/concurrent-removal semantics deferred to
slice 3 (user confirmation required before production caller wired). No
production callsite changes this slice.

Closes: RL-301 (partial — CH-006 slice 1 of 3)
```

Next seam candidate: CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole` (production caller wired; flow-level test coverage expected).
