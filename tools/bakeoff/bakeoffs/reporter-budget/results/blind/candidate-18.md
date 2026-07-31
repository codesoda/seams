---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 — op fixes membership provenance/write-path semantics both webhook caller paths inherit in later slices; no production caller wired this slice; risk concentrated in the op contract. Session precedent: seam 0004 (repo op without caller) was Tier 3."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: stacked_pr
seam_pr_shape: single_commit
merge_strategy: "Stack on PR #421: branch from feat/rl301-ch-004-selector-staleness-fallback @ 8f4c2a1d7; PR targets feat/rl301-ch-004-selector-staleness-fallback"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Implements OrgRepo::upsert_webhook_member with dual caller-mode dispatch (RefreshProviderRole / PreserveExistingActive), supporting types, IdentityRepo::user_identity_advisory_lock_key pub visibility, lib.rs re-exports, and a five-test integration suite covering the FR-7 two-connection shadow-upsert race. Zero production callsite changes this slice."
summary: "OrgRepo::upsert_webhook_member added with dual-mode dispatch and five integration tests; all verification passed after one paddock retry; no production caller wired."
key_points:
  - "OrgRepo::upsert_webhook_member, WebhookMembershipMode, WebhookMemberUpsertInput, WebhookMemberUpsertOutcome added per plan; zero production callsite changes."
  - "All eight plan verification commands passed; first paddock run failed (harness readiness timeout, no steps executed); re-run passed 5 ok / 0 failed."
  - "PreserveExistingActive removed-row/concurrent-removal semantics deferred to CH-006 slice 3 per plan; TODO marker present in diff."
changed_files:
  - ".sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json"
  - "crates/relay-db/src/lib.rs"
  - "crates/relay-db/src/repos/identity.rs"
  - "crates/relay-db/src/repos/org.rs"
  - "crates/relay-db/tests/webhook_member_upsert_integration_tests.rs"
verification_summary: "cargo fmt, targeted integration, full db suite, changed sweep, sqlx prepare, sqlx status, cargo doc, git diff --check all passed; paddock canonical-only passed on second attempt (first: harness readiness timeout, no steps executed)."
followups:
  - "CH-006 slice 2: migrate handle_organization_member_added onto OrgRepo::upsert_webhook_member with RefreshProviderRole."
  - "CH-006 slice 3: migrate auto_join_installation_sender onto PreserveExistingActive, resolve removed-row/concurrent-removal semantics with user confirmation, retire create_user."
next_seam: "CH-006 slice 2 — handle_organization_member_added caller migration onto RefreshProviderRole"
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

Adds `OrgRepo::upsert_webhook_member` — a composed repository operation with dual caller-mode dispatch and a five-test integration suite proving the FR-7 two-connection shadow-upsert race — to `relay-db`; no production caller is wired this slice. Implemented per plan. All eight plan verification commands passed; the first paddock canonical-only run failed at the harness readiness check (180 s timeout, no steps executed — seams run `0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run `20260716-102108-331-9a5e`); re-run ~75 minutes later passed 5 ok / 0 failed (seams run `0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`). **Tier 3:** The staged diff adds a new write path to `org_memberships` and `user_identities` via `org.rs:OrgRepo::upsert_webhook_member`; the `PreserveExistingActive` variant's `ON CONFLICT DO NOTHING` clause determines active-row preservation semantics that downstream callers inherit in slices 2 and 3. Blast radius this slice: none at runtime — zero production callers wired; deferred decisions (removed-row and concurrent-removal semantics) carry a `// TODO @agent: CH-006 slice 3` marker and require user confirmation before any caller is wired.

## What Changed

**Repository op and supporting types**
- `crates/relay-db/src/repos/org.rs` — adds `WebhookMembershipMode` enum (`RefreshProviderRole`, `PreserveExistingActive`), `WebhookMemberUpsertInput<'_>` and `WebhookMemberUpsertOutcome` structs (item-level rustdoc on all three), private `insert_user_membership_if_absent_tx_with_source` helper, and pub `upsert_webhook_member` — per plan (D1–D4).

**Identity lock-key visibility**
- `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` — made `pub`; doc comment added scoping intent to lock-derivation/observability; no body change — per plan (D5).

**Exports**
- `crates/relay-db/src/lib.rs` — adds `WebhookMemberUpsertInput`, `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to the `repos::org` re-export block — per plan.

**Tests**
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` (new) — five planned tests plus local `seed_org` and `wait_for_advisory_lock_waiter` helpers mirroring the seam-0001 race file (duplicated rather than extracted to shared fixture infra, per plan D6) — per plan.

**SQLx cache**
- `.sqlx/query-b6e2f81a...2b65.json` (new) — cache entry for the insert-if-absent `sqlx::query!` call; only `.sqlx` change — per plan (exactly one new entry expected).

## Seam Boundary Check

- **Approved slice**: adds `upsert_webhook_member` + supporting types + identity pub lock-key + lib exports + five integration tests; zero production callsite changes.
- **Implemented slice**: reviewed diff matches exactly — 5 files staged, 560 insertions, 2 deletions; no production caller touched. Inside boundary.
- **Checklist remainder**: CH-006 slice 2 (caller migration for `handle_organization_member_added`) and slice 3 (caller migration for `auto_join_installation_sender`, removed-row semantics resolution, `create_user` retirement) remain.
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — op fixes write-path semantics inherited by both webhook caller paths; no caller wired this slice; session precedent seam 0004.
- **Actual diff tier**: Tier 3 confirmed — same category. No new tier-driving surface introduced beyond what the plan identified.
- **Gate status**: Plan required reviewer approval plus `/discuss` human approval before implementation (already satisfied). Report requires report-reviewer approval plus `/discuss` human approval before final commit and any publication.
- **Risk alignment**: Risk concentrated in op contract; runtime blast radius zero this slice; deferred user-confirmation decisions clearly marked with TODO. Consistent with Tier 3 gate.

## Production Deploy Safety

Stacked PR on `feat/rl301-ch-004-selector-staleness-fallback`; targets that branch, not `main`. No production caller wired; no schema migration; no data-state change at runtime. Safe to merge into the stack; no deploy-time risk this slice.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

Untracked (not staged, not in review scope): `agent-tests/paddock.config.worktree.toml` (local harness config).

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output (`0008-fmt-check-20260716T101422Z-3d8a`)
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed, 5 passed / 0 failed (all 5 planned tests) (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`)
- `cargo test -p relay-db --features integration` — passed, 148 passed / 0 failed; existing snapshot-race and identity suites unaffected (`0008-integration-full-db-suite-20260716T101512Z-6b2e`)
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`)
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed, cache regenerated, 1 new entry (insert-if-absent query) (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`)
- `git status --short .sqlx/` — passed, exactly one line (new entry only, nothing else) (`0008-sqlx-status-check-20260716T101957Z-a2d9`)
- `cargo doc --no-deps --workspace` — passed with warnings, exit 0; relay-db: 6 warnings (all pre-existing symbols — `session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, unclosed `IngestionRun` HTML tag, two private-link warnings on `create_discovered_repo`/`create_discovered_repo_with_provider_identity` — none referencing `org.rs`, `identity.rs`, or `lib.rs`); relay-api: 1 pre-existing warning (`0008-cargo-doc-warnings-20260716T102004Z-58b1`)
- `git diff --check` — passed, exit 0, clean (`0008-git-diff-check-20260716T102052Z-c3e6`)
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** on first attempt: harness readiness timeout (180 s); report.md Status FAILED, "No steps were executed" (seams run `0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run `20260716-102108-331-9a5e`). Re-run after build cache warm (~75 min later): **PASSED**, 5 ok / 0 warn / 0 failed / 0 skipped / 1 setup, exit 0; report at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` (seams run `0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`).

The canonical-only suite drives GitHub OAuth login/onboarding flows; no step calls `upsert_webhook_member` — no caller is wired this slice. The first paddock failure was a harness readiness timeout unrelated to this diff; the second run confirmed the suite passes with the build cache warm.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:PreserveExistingActive` — carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` Deferred per plan; removed-row and concurrent-removal semantics are user-confirmation decisions, not resolvable without a production caller in scope. CH-006 slice 3 owns resolution and removal.

## Manual Review Guide

**Read closely**
- `org.rs:insert_user_membership_if_absent_tx_with_source` — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` predicate and the `rows_affected() == 1` gate that drives `membership_written` in `PreserveExistingActive` mode; verify the partial-index predicate matches the schema's active-row constraint.
- `org.rs:upsert_webhook_member` — the insight-state `InsightStateRepo::ensure_user_insight_state_tx` call site: confirm it fires only inside the insert branch, not the conflict-skip path.
- `org.rs:PreserveExistingActive` doc comment and TODO marker — confirm the `// TODO @agent: CH-006 slice 3` text matches the deferred-decisions language in the plan; this is the gate preventing premature caller wiring.
- `identity.rs:user_identity_advisory_lock_key` — confirm the new doc comment restricts intent to lock-derivation/observability and does not invite out-of-repo locking.

**Local verification**
- Targeted integration suite: `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` — 5 passed (all 5 planned tests).
- Full db suite: `0008-integration-full-db-suite-20260716T101512Z-6b2e` — 148 passed; existing snapshot-race and identity lock suites unaffected.
- Paddock: seams run `0008-paddock-canonical-only-20260716T113652Z-2b8c`, evidence at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` — 5 ok. First attempt was a harness timeout unrelated to the diff.

**SQLx**
- `0008-sqlx-status-check-20260716T101957Z-a2d9` shows exactly one `.sqlx/` addition; confirm the cache entry corresponds to the insert-if-absent query only.

## If Approved

- Proposed commit message:
  ```
  feat(relay-db): add OrgRepo::upsert_webhook_member with dual-mode dispatch (CH-006 slice 1)

  Adds WebhookMembershipMode (RefreshProviderRole / PreserveExistingActive),
  WebhookMemberUpsertInput, WebhookMemberUpsertOutcome, and the composed
  upsert_webhook_member op to OrgRepo. Makes
  IdentityRepo::user_identity_advisory_lock_key pub. Re-exports all new types
  from relay-db::repos::org. Adds five integration tests including the FR-7
  two-connection advisory-lock race (test 3). One new .sqlx cache entry for
  the insert-if-absent query. Zero production callsite changes.

  PreserveExistingActive removed-row/concurrent-removal semantics deferred to
  CH-006 slice 3 (user confirmation required before any caller is wired).
  ```
- Next seam candidate: CH-006 slice 2 — migrate `handle_organization_member_added` onto `OrgRepo::upsert_webhook_member` with `RefreshProviderRole`; single callsite change in the webhook handler, no new op contract decisions.
