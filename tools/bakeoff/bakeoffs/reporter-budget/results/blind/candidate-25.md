---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the implemented diff defines the membership write-path contract both webhook paths inherit in later slices, matching the plan's Tier 3 category."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `8f4c2a1d7`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Records the implementation of the composed webhook member-upsert repository op, its two caller modes, and the two-connection race proof against the snapshot shadow-upsert path. The op exists so slices 2 and 3 can migrate both webhook membership writers onto one contract; this slice wires no production caller."
summary: "Added `OrgRepo::upsert_webhook_member` with `RefreshProviderRole`/`PreserveExistingActive` modes plus 5 repo integration tests, implemented per plan with no production callsite changes."
key_points:
  - "New pool-level op composes shadow-user upsert and mode-dispatched membership write; no production caller wired."
  - "All planned verification passed, including the mandatory Tier 3 paddock run — after a first attempt failed on a harness readiness timeout with no steps executed."
  - "`PreserveExistingActive` semantics for removed rows and concurrent removal remain unresolved and carry the CH-006 slice 3 TODO marker."
changed_files:
  - .sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
  - crates/relay-db/src/lib.rs
  - crates/relay-db/src/repos/identity.rs
  - crates/relay-db/src/repos/org.rs
  - crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
verification_summary: "fmt, targeted and full relay-db integration suites, changed-sweep acceptance gate, sqlx cache prepare/status, cargo doc, diff check, and the Tier 3 paddock canonical-only suite all passed; one earlier paddock attempt failed on a harness readiness timeout before any step ran."
followups:
  - "CH-006 slice 3: resolve removed-row and concurrent-removal semantics for `PreserveExistingActive` with user confirmation, then remove the TODO marker."
next_seam: "CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole`."
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

Added a single database operation that both GitHub webhook paths will use to
create or refresh an organization member, together with the shadow user and
identity records that member needs. Implemented per plan — no design
deviations, and nothing in production calls the new operation yet.
Verification: every planned command passed, including the required
browser-level GitHub OAuth suite (5 ok / 0 failed) after an earlier attempt
of that suite failed on a harness readiness timeout before any step ran.

Tier 3 — risky change in the staged diff: a new pool-level write path,
`crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member`, that opens
a transaction, upserts a shadow user/identity under the identity advisory
lock, writes org membership in one of two caller-selected modes, and commits;
the `PreserveExistingActive` mode adds a new `ON CONFLICT (org_id, user_id)
WHERE removed_at IS NULL DO NOTHING` insert. No migration, no schema change,
no route or auth change. Blast radius: none at runtime — the op has no
production caller in this slice, so no user-visible behavior and no stored
data changes when this merges. Out of scope: the slice 2 and slice 3 caller
migrations, and the removed-row / concurrent-removal semantics of
`PreserveExistingActive`, which are not production-final.

## What Changed

- **Repository op (CH-006)**
  - `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member` — new
    pub pool-level op: begin, shadow upsert, mode-dispatched membership
    write, commit, outcome. Per plan (D1–D4).
  - `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` — new enum;
    `RefreshProviderRole` reuses the existing refresh upsert,
    `PreserveExistingActive` selects the new insert-if-absent path. Per plan
    (D2).
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source`
    — new private helper; same INSERT columns and COALESCE subselects as the
    refresh upsert, differing only in `ON CONFLICT (org_id, user_id) WHERE
    removed_at IS NULL DO NOTHING`, returning `rows_affected() == 1`, and
    calling `InsightStateRepo::ensure_user_insight_state_tx` only when a row
    was inserted. Per plan (D2).
  - `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput` /
    `WebhookMemberUpsertOutcome` — new input and outcome structs;
    `membership_written` is unconditionally true in refresh mode and
    insert-derived in preserve mode. Per plan (D3).
- **Exports and visibility (CH-006)**
  - `crates/relay-db/src/lib.rs` — re-exports the three new `repos::org`
    types. Per plan.
  - `crates/relay-db/src/repos/identity.rs:IdentityRepo::user_identity_advisory_lock_key`
    — `fn` → `pub fn`, doc comment scoping intent to lock derivation and
    observability rather than out-of-repo locking. No body change. Per plan
    (D5).
- **Tests (CH-006)**
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — new
    file with all 5 planned tests plus local `seed_org` and
    `wait_for_advisory_lock_waiter` helpers duplicated from the seam-0001
    race file rather than extracted. Per plan (D6). Test 3 is the FR-7
    genuine two-connection race: tx A holds the identity advisory lock
    uncommitted on the snapshot shadow-upsert path, task B runs through the
    pool, `pg_locks` is polled via the now-pub key fn until B queues
    ungranted, then A commits and B joins.
- **Query cache**
  - `.sqlx/query-b6e2f81a...2b65.json` — one new entry for the
    insert-if-absent query. Only `.sqlx` change.

No production callsite changed, per plan.

## Seam Boundary Check

- **Approved slice**: repository op, its types, lib.rs exports, the `pub`
  lock-key fn, and the 5 repo-level integration tests — zero production
  callsite changes.
- **Implemented slice**: inside it. All 5 staged files are the 4 expected
  files plus the single anticipated `.sqlx` entry; no production caller was
  wired.
- **Checklist remainder**: CH-006 slice 2 (`handle_organization_member_added`
  onto `RefreshProviderRole`) and slice 3
  (`auto_join_installation_sender` onto `PreserveExistingActive`, retire
  `create_user`, decide removed-row/concurrent-removal semantics).
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — write-path/membership-provenance contract
  inherited by later slices; precedent seam 0004.
- **Actual diff tier**: still Tier 3. No new tier-driving surface — no
  migration, no auth/session/routing change, no production caller.
- **Gate status**: plan already carried reviewer plus `/discuss` human
  approval. This report requires report-reviewer approval plus `/discuss`
  human approval before the final commit and any publication. The mandatory
  Tier 3 pre-staging paddock run is recorded below
  (`0008-paddock-canonical-only-20260716T113652Z-2b8c`).
- **Risk alignment**: the plan's risk matrix is unchanged. The two
  user-confirmation rows (preserve mode against a removed row; preserve mode
  racing a concurrent `member_removed`) remain deferred to CH-006 slice 3 and
  are unresolved by this diff; they are safe to defer only because no
  production caller exists in this slice.

## Production Deploy Safety

Stacked PR onto `feat/rl301-ch-004-selector-staleness-fallback` (PR #421);
merges only after its base. Additive, dead code at runtime — no migration and
no caller, so deploying this alone changes no behavior.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

`agent-tests/paddock.config.worktree.toml` is untracked local harness config
in the worktree and is deliberately not staged.

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output
  (`0008-fmt-check-20260716T101422Z-3d8a`).
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests`
  — 5 passed, 0 failed; all 5 planned tests
  (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`).
- `cargo test -p relay-db --features integration` — 148 passed, 0 failed;
  existing snapshot-race and identity suites unaffected
  (`0008-integration-full-db-suite-20260716T101512Z-6b2e`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — Overall:
  PASS (relay-db)
  (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`).
- `cargo sqlx prepare --workspace -- --tests --features integration` —
  passed; cache regenerated with exactly 1 new entry
  (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`).
- `git status --short .sqlx/` — exactly one line, the new entry, nothing else
  (`0008-sqlx-status-check-20260716T101957Z-a2d9`).
- `cargo doc --no-deps --workspace` — exit 0, passed with warnings:
  relay-db 6 warnings, relay-api 1, all naming symbols this diff does not
  touch; none reference `org.rs`, `identity.rs`, or `lib.rs` symbols
  (`0008-cargo-doc-warnings-20260716T102004Z-58b1`).
- `git diff --check` — passed, exit 0, clean
  (`0008-git-diff-check-20260716T102052Z-c3e6`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  **first attempt FAILED**
  (`0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run
  `20260716-102108-331-9a5e`): harness readiness check timed out at 180s
  waiting on the app stack; report.md status FAILED, "No steps were
  executed", so that attempt verified nothing.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  re-run PASSED after the build cache was warm: 5 ok, 0 warn, 0 failed, 0
  skipped, 1 setup; exit 0
  (`0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run
  `20260716-113652-508-f1d7`, evidence
  `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`).

Not covered: the paddock canonical-only suite drives GitHub OAuth
login/onboarding and no step in it reaches the new op — nothing calls it in
production either, so it has no end-to-end coverage. Flow-level coverage
lands with slices 2/3; full FTUE e2e was not required for this slice per
plan. `PreserveExistingActive` is proven only for non-concurrent active-row
preservation (test 5); removed-row and concurrent-removal behavior is
untested and undecided.

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive`
  — doc comment carries `// TODO @agent: CH-006 slice 3 resolves
  removed/concurrent-removal semantics (with user confirmation) before wiring
  a production caller.` The variant's contract is deliberately narrow and
  must not be wired to a caller until CH-006 slice 3 resolves it.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source`
    — the `WHERE removed_at IS NULL` partial-index predicate on the conflict
    target, and that the insight-state ensure is gated on
    `rows_affected() == 1`.
  - `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member` — the
    asymmetry in `membership_written`: unconditionally true in refresh mode,
    insert-derived in preserve mode.
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs:upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation`
    — the `pg_locks` handshake must confirm B is queued *ungranted* before A
    commits; a mis-scoped poll would make the race test pass vacuously.
  - `crates/relay-db/src/repos/identity.rs:IdentityRepo::user_identity_advisory_lock_key`
    — the doc comment is the only thing restricting the newly public fn's
    intended use.
- **Local verification**
  - Nothing to re-derive by hand; the run-ids above cover fmt, the targeted
    and full relay-db integration suites, the changed sweep, sqlx cache
    state, rustdoc, whitespace, and the Tier 3 paddock suite. Paddock
    evidence:
    `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.

## If Approved

- Proposed commit message:

```
feat(relay-db): add composed webhook member-upsert op with caller modes

Adds OrgRepo::upsert_webhook_member composing the shadow-user upsert with a
caller-selected membership write (RefreshProviderRole byte-parity refresh,
PreserveExistingActive insert-if-absent), plus input/outcome types and
lib.rs exports. Makes IdentityRepo::user_identity_advisory_lock_key pub for
the pg_locks race handshake. New repo integration tests cover creation,
shadow reuse, the FR-7 two-connection race against the snapshot
shadow-upsert path, reactivation, and preserve-mode non-downgrade.

No production callsite changes; PreserveExistingActive removed-row and
concurrent-removal semantics are deferred to CH-006 slice 3.

Refs RL-301, CH-006, #344
```

- Next seam candidate: CH-006 slice 2 — migrate
  `handle_organization_member_added` onto `RefreshProviderRole` and delete
  its inline tx block.
