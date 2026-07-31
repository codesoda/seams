---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the implemented diff defines the membership write-path/provenance contract both webhook paths inherit in later slices, matching the seam-0004 precedent for a repo op landed without a caller."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `8f4c2a1d7`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Reports the implementation of the composed webhook member-upsert repository op and its concurrency proof — the write-path contract slices 2 and 3 will migrate the two webhook callers onto — with no production callsite wired in this slice."
summary: "Landed `OrgRepo::upsert_webhook_member` with both caller modes, its exports, and five repo-level integration tests including the FR-7 two-connection race, per plan."
key_points:
  - "Implemented per plan across all 5 staged files; no design deviations."
  - "All plan verification commands passed; the mandatory Tier 3 paddock suite failed on a harness readiness timeout before executing any step, then passed on re-run."
  - "`PreserveExistingActive` removed-row/concurrent-removal semantics remain deferred to CH-006 slice 3 behind an in-code TODO marker."
changed_files:
  - .sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
  - crates/relay-db/src/lib.rs
  - crates/relay-db/src/repos/identity.rs
  - crates/relay-db/src/repos/org.rs
  - crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
verification_summary: "9 of 10 runs passed; the first paddock canonical-only attempt failed on a harness readiness timeout with no steps executed and the re-run passed 5 ok / 0 failed."
followups:
  - "CH-006 slice 3: resolve `PreserveExistingActive` removed-row and concurrent-removal semantics with user confirmation before wiring a production caller."
next_seam: "CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole`."
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

Added the single repository operation that both GitHub webhook paths will use to create or refresh an org member, with two caller modes: one that refreshes the provider-assigned role, and one that leaves an already-active membership untouched. Nothing in production calls it yet — this slice ships the operation and its tests only. Implemented per plan; no design deviations.

Verification: every planned command passed. The mandatory end-to-end suite failed its first attempt because the test harness never became ready (no test step ran) and passed cleanly on the re-run.

Tier 3 — risky change in the staged diff: a new write path that inserts a `users` shadow row, a `user_identities` row, and an `org_members` row inside one transaction, where the preserve mode's `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` decides whether an existing active membership is overwritten (`crates/relay-db/src/repos/org.rs:upsert_webhook_member`, via `insert_user_membership_if_absent_tx_with_source`). Blast radius: none at runtime — no caller is wired, no schema or migration changed, no user-visible behavior or stored data changes on deploy. Out of scope: preserve-mode behavior when only a removed membership row exists, and preserve-mode racing a concurrent member removal — both are decided in slice 3 with user confirmation.

## What Changed

- **Repository op (CH-006)**
  - `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — new pool-level op: begin, shadow upsert (identity advisory lock held inside), mode-dispatched membership write, commit, outcome. Per plan (D1–D4).
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — private insert-if-absent helper; same INSERT columns and COALESCE subselects as the existing refresh upsert, differing only in `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING`, returning `rows_affected() == 1`, and calling `InsightStateRepo::ensure_user_insight_state_tx` only when a row was inserted. Per plan (D2).
  - `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` — `RefreshProviderRole` (byte parity with today's `member_added` tx block) and `PreserveExistingActive`, the latter carrying the `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` marker in its doc comment. Per plan (D2).
  - `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput` / `:WebhookMemberUpsertOutcome` — input struct and `{ shadow, membership_written }` outcome; `membership_written` is unconditionally true in refresh mode and insert-derived in preserve mode. Per plan (D3). All three new public types carry item-level rustdoc.
- **Visibility (CH-006)**
  - `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` — `fn` → `pub fn` with a doc comment restricting intent to lock derivation and observability; no body change. Per plan (D5).
  - `crates/relay-db/src/lib.rs` — re-exports the three new types from the `repos::org` block. Per plan.
- **Tests (CH-006)**
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — new file with the 5 planned tests plus local `seed_org` and `wait_for_advisory_lock_waiter` helpers duplicated from the seam-0001 race file rather than extracted. Per plan (D6). The FR-7 race test holds tx A on the snapshot shadow-upsert path with the identity lock uncommitted, spawns task B on the pool, polls `pg_locks` via the now-`pub` key fn until B queues ungranted, then commits A and joins B, asserting no unique violation and exactly one `users` row, one `user_identities` row, and an active membership.
- **Query cache**
  - `.sqlx/query-b6e2f81a…2b65.json` — the one new cache entry, for the insert-if-absent `sqlx::query!` string. Only `.sqlx` change.

No schema, migration, auth, session, or routing change. The subtle clause is the preserve-mode `ON CONFLICT` predicate, which is deliberately narrow: it preserves a committed active row only, and its removed-row and concurrent-removal behavior is not production-final.

## Seam Boundary Check

- **Approved slice**: add `OrgRepo::upsert_webhook_member` (+ input/outcome structs, caller-mode enum, private insert-if-absent helper, `lib.rs` exports, `pub` on `IdentityRepo::user_identity_advisory_lock_key`) and its repo-level integration tests, with zero production callsite changes.
- **Implemented slice**: inside it. The staged diff touches the 4 expected files plus the single expected `.sqlx` entry; no production caller was wired.
- **Checklist remainder**: CH-006 slice 2 (`handle_organization_member_added` → `RefreshProviderRole`) and slice 3 (`auto_join_installation_sender` → `PreserveExistingActive`, retire `create_user`, and settle removed-row / concurrent-removal semantics).
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — write-path/provenance contract inherited by later slices, per the seam-0004 precedent.
- **Actual diff tier**: unchanged. No new tier-driving surface: no migration, no auth or webhook handler change, no production callsite.
- **Gate status**: the plan cleared reviewer plus `/discuss` human approval before implementation. This report requires report-reviewer approval plus `/discuss` human approval before the final commit and any publication. The mandatory Tier 3 e2e run is cited below.
- **Risk alignment**: risk stays concentrated in the op's contract rather than runtime blast radius, which is why the two user-confirmation rows remain deferred to slice 3 with an in-code TODO instead of being decided here.

## Production Deploy Safety

Stacked on PR #421; this PR targets `feat/rl301-ch-004-selector-staleness-fallback`, not `main`. Safe to merge into the stack in any order relative to later slices: additive code with no production caller, no schema change, and no runtime behavior change on deploy.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

`agent-tests/paddock.config.worktree.toml` exists untracked in the worktree (local harness config) and is deliberately not staged.

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output (`0008-fmt-check-20260716T101422Z-3d8a`).
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` — passed, 5 passed / 0 failed, all 5 planned tests (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`).
- `cargo test -p relay-db --features integration` — passed, 148 passed / 0 failed; existing snapshot-race and identity suites unaffected (`0008-integration-full-db-suite-20260716T101512Z-6b2e`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — passed, Overall: PASS (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`).
- `cargo sqlx prepare --workspace -- --tests --features integration` — passed, cache regenerated with exactly 1 new entry, the insert-if-absent query (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`).
- `git status --short .sqlx/` — passed, exactly one line, the new entry, nothing else (`0008-sqlx-status-check-20260716T101957Z-a2d9`).
- `cargo doc --no-deps --workspace` — passed with warnings, exit 0 (`0008-cargo-doc-warnings-20260716T102004Z-58b1`). relay-db emitted 6 warnings and relay-api 1, all naming symbols this diff never touches (`session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, an unclosed `IngestionRun` HTML tag, two private-link warnings on `create_discovered_repo` / `create_discovered_repo_with_provider_identity`). No warning references `org.rs`, `identity.rs`, or `lib.rs` symbols.
- `git diff --check` — passed, exit 0, clean (`0008-git-diff-check-20260716T102052Z-c3e6`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — **FAILED** on the first attempt (`0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run `20260716-102108-331-9a5e`): the harness readiness check timed out after 180s waiting on the app stack and `report.md` records Status FAILED with "No steps were executed". This was an environment failure, not a test assertion failure — no test step ran, so this attempt produced no coverage.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` — PASSED on re-run roughly 75 minutes later with a warm build cache (`0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run `20260716-113652-508-f1d7`): 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup, exit 0. Evidence: `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.

Not covered: the canonical-only suite drives GitHub OAuth login/onboarding flows and no step in it reaches the new op — nothing in production calls it in this slice. The Tier 3 e2e run therefore proves the existing flows are unbroken, not that the new op behaves correctly end to end; flow-level coverage of the op arrives with slices 2 and 3. Full FTUE e2e was not required per plan for the same reason. Op-level correctness rests on the 5 integration tests in run `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`.

## Risk Matrix

Unchanged from the plan except:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Mandatory Tier 3 e2e exercises no path through the new op | A contract defect in `upsert_webhook_member` reaches the stack unproven at flow level | Agent may decide | Addressed — no production caller exists to exercise; op-level correctness pinned by the 5 integration tests, flow coverage lands with slices 2/3 |
| First paddock attempt failed on harness readiness rather than assertions | A real regression could be mistaken for an environment flake | Agent may decide | Addressed — the failing attempt executed zero steps; the clean re-run (`0008-paddock-canonical-only-20260716T113652Z-2b8c`) is the passing evidence |

The two user-confirmation rows from the plan (preserve mode against a removed row; preserve mode racing a concurrent `member_removed`) remain deferred to CH-006 slice 3, unchanged.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive` — the variant ships with narrow, non-final semantics and carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal semantics (with user confirmation) before wiring a production caller.` It exists now so the op's contract is complete for slice 1; CH-006 slice 3 resolves it.
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:wait_for_advisory_lock_waiter` — duplicated from the seam-0001 race file per plan D6 rather than extracted into shared fixture infra. No checklist item currently owns the extraction; revisit if a third copy appears.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source` — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING` predicate and its `rows_affected() == 1` return. This is the entire preserve-mode contract; confirm the partial index predicate matches the one the conflict target relies on, and that the insight-state ensure is inside the inserted branch only.
  - `crates/relay-db/src/repos/org.rs:upsert_webhook_member` — that `membership_written` is unconditionally true in refresh mode and insert-derived in preserve mode, since slice 3 will branch on it.
  - `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` — the doc comment is the only thing restricting the newly `pub` key fn to lock derivation and observability; check the wording holds that line.
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — the race test's `pg_locks` poll must observe B *ungranted* before A commits; a poll that can pass without ever seeing the waiter would make the test vacuous.
- **Local verification**
  - Evidence for every command is recorded above; re-run rather than hand-deriving equivalents. The op-level proof is `0008-integration-webhook-member-upsert-20260716T101430Z-9c47`; the Tier 3 e2e proof is `0008-paddock-canonical-only-20260716T113652Z-2b8c` with `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.
  - If the e2e suite is re-run locally, expect the harness readiness cost that caused `0008-paddock-canonical-only-20260716T102108Z-7d4f` to time out on a cold cache.
- **Database verification**
  - Optional sanity on the preserve path: with an active `org_members` row present, invoke the op in `PreserveExistingActive` and confirm the row's role and `membership_source` are unchanged and `membership_written` is false — the behavior test 5 pins.

## If Approved

- Proposed commit message:

```
feat(relay-db): add composed webhook member-upsert op with caller modes

Adds OrgRepo::upsert_webhook_member: one transaction covering the identity
shadow upsert and the org membership write, dispatched by
WebhookMembershipMode (RefreshProviderRole preserves byte parity with the
current member_added tx block; PreserveExistingActive inserts-if-absent so a
committed active membership is never downgraded). Exports the new input,
outcome, and mode types; makes IdentityRepo::user_identity_advisory_lock_key
pub for the pg_locks waiter handshake.

No production caller is wired in this slice. Preserve-mode removed-row and
concurrent-removal semantics are marked TODO for CH-006 slice 3.

Adds repo-level integration tests, including an FR-7 two-connection race
against the snapshot shadow-upsert path.

RL-301 CH-006 (slice 1 of 3)
```

- Next seam candidate: CH-006 slice 2 — migrate `handle_organization_member_added` onto `upsert_webhook_member` with `RefreshProviderRole`, the first production callsite, with flow-level coverage.
