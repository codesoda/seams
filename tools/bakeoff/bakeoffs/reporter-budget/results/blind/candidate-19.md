---
artifact: seam_report
issue: RL-301
seam_id: "0008"
title: "Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the implemented diff defines the membership write-path contract both webhook paths inherit in later slices, matching the seam-0004 precedent for a repo op landed without a caller."
checklist_ids: ["CH-006"]
branch: "feat/rl301-ch-006-webhook-member-upsert-op"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #421: branched from `feat/rl301-ch-004-selector-staleness-fallback` @ `8f4c2a1d7`; PR targets `feat/rl301-ch-004-selector-staleness-fallback`"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-rl301.md
plan_path: .seams/RL-301/0008-CH-006-webhook-member-upsert-op-plan.md
description: "Reports the implementation of the composed webhook member-upsert repository op and its concurrency proof, landed with zero production callsite changes so the contract can be reviewed before slices 2 and 3 wire callers onto it."
summary: "Added `OrgRepo::upsert_webhook_member` with caller-mode membership semantics plus 5 repo-level integration tests including the FR-7 two-connection race; implemented per plan."
key_points:
  - "`upsert_webhook_member` plus `WebhookMembershipMode` landed per plan; no production caller wired this slice."
  - "All 10 plan verification commands ran; the first paddock attempt failed on a harness readiness timeout and the re-run passed 5 ok / 0 failed."
  - "Preserve-mode removed-row and concurrent-removal semantics remain deferred to CH-006 slice 3 behind an in-code TODO marker."
changed_files:
  - .sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
  - crates/relay-db/src/lib.rs
  - crates/relay-db/src/repos/identity.rs
  - crates/relay-db/src/repos/org.rs
  - crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
verification_summary: "All 10 plan commands ran. fmt, targeted suite (5/5), full relay-db integration suite (148/148), changed-sweep gate, sqlx prepare + status, cargo doc (pre-existing warnings only), and git diff --check all passed; paddock canonical-only passed on the second attempt after a harness readiness timeout."
followups:
  - "CH-006 slice 3: resolve preserve-mode removed-row and concurrent-removal semantics with user confirmation before wiring a production caller."
next_seam: "CH-006 slice 2 — migrate `handle_organization_member_added` onto `RefreshProviderRole`."
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0008 - Composed webhook member-upsert repository op + auto-join/snapshot concurrency proof (#344 slice 1)

Front matter above is the skim index. Sections below are the reviewable body;
this report is a delta against the approved plan.

## Human Summary

Added a single repository operation that both GitHub webhook paths will use to
create or refresh an organization member, with a caller-selected mode that
either refreshes the provider role or preserves an existing active membership.

Implemented per plan — no design deviations.

Every planned verification command ran: the 5 new tests pass, the full
database integration suite passes at 148/148, and the mandatory end-to-end
suite passed on its second attempt after the first attempt died on a harness
readiness timeout before executing any step.

**Tier 3.** The reviewed diff adds a new pool-level write path,
`crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member`, which opens
a transaction, upserts the shadow user/identity, writes membership under the
caller's `WebhookMembershipMode`, and commits. No schema, migration, auth,
billing, or Temporal change is present. Blast radius at runtime is none: no
production callsite is wired this slice, so no user-visible behavior and no
stored data changes when this merges. Out of scope: the preserve-mode
removed-row and concurrent-removal semantics, which are undecided and deferred
to slice 3.

## What Changed

- **Repository write path**
  - `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member` — new
    pub pool-level op composing shadow upsert then mode-dispatched membership
    write in one transaction (CH-006); per plan D1/D3.
  - `crates/relay-db/src/repos/org.rs:WebhookMembershipMode` — new caller-mode
    enum; `RefreshProviderRole` reuses the existing refresh upsert,
    `PreserveExistingActive` is the new insert-if-absent path (CH-006); per
    plan D2.
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source`
    — new private helper; `ON CONFLICT (org_id, user_id) WHERE removed_at IS
    NULL DO NOTHING`, returns whether a row was inserted, and ensures insight
    state only on insert (CH-006); per plan D2.
  - `crates/relay-db/src/repos/org.rs:WebhookMemberUpsertInput` /
    `WebhookMemberUpsertOutcome` — new input/outcome structs carrying
    `shadow` and `membership_written` (CH-006); per plan D3/D4.
- **Visibility**
  - `crates/relay-db/src/repos/identity.rs:IdentityRepo::user_identity_advisory_lock_key`
    — `fn` → `pub fn` with a doc comment restricting intended use to lock
    derivation and observability; no body change (CH-006); per plan D5.
  - `crates/relay-db/src/lib.rs` — re-exports the three new public types from
    `repos::org` (CH-006); per plan.
- **Tests**
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — new
    file with the 5 planned tests and local `seed_org` /
    `wait_for_advisory_lock_waiter` helpers (CH-006); per plan D6.
- **Query cache**
  - `.sqlx/query-b6e2f81a...2b65.json` — one new offline entry for the
    insert-if-absent query; the only `.sqlx` change (CH-006); per plan.

No production callsite was touched, per plan.

## Seam Boundary Check

- **Approved slice**: add `upsert_webhook_member` and its supporting types,
  helper, exports, pub lock-key fn, and repo-level integration tests, with
  zero production callsite changes.
- **Implemented slice**: inside it. The staged diff touches four source files
  plus one generated `.sqlx` entry and contains no caller wiring.
- **Checklist remainder**: CH-006 slice 2 (migrate
  `handle_organization_member_added` onto `RefreshProviderRole`) and slice 3
  (migrate `auto_join_installation_sender` onto `PreserveExistingActive`,
  retire `create_user`, and decide removed-row/concurrent-removal semantics).
- **Overscope check**: Pass.

## Tier and Gate Check

- **Approved tier**: Tier 3 — contract-defining repository op landed without a
  caller.
- **Actual diff tier**: still Tier 3. The diff adds no new tier-driving
  surface: no migration, no route, no auth or session change, no production
  caller.
- **Gate status**: the plan cleared reviewer plus `/discuss` human approval
  before implementation. This report requires report-reviewer approval plus
  `/discuss` human approval before the final commit and any publication. The
  Tier 3 mandatory pre-staging paddock run is cited below.
- **Risk alignment**: the two `Agent must confirm with user` rows in the plan's
  matrix remain deferred rather than decided, which is consistent with landing
  the op with no caller — nothing in production can reach the undecided
  semantics this slice.

## Production Deploy Safety

Stacked PR on `feat/rl301-ch-004-selector-staleness-fallback` (PR #421); merges
in stack order. No migration and no production caller, so the merged diff is
runtime-inert.

## Staged Files

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

`agent-tests/paddock.config.worktree.toml` exists untracked in the worktree as
local harness config and is deliberately not staged.

## Verification Completed

- `cargo fmt --check` — passed, exit 0, no output
  (`0008-fmt-check-20260716T101422Z-3d8a`).
- `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests`
  — 5 passed, 0 failed; all 5 planned tests
  (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`).
- `cargo test -p relay-db --features integration` — 148 passed, 0 failed;
  existing snapshot-race and identity suites unaffected
  (`0008-integration-full-db-suite-20260716T101512Z-6b2e`).
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` — Overall: PASS
  (relay-db) (`0008-acceptance-gate-changed-sweep-20260716T101841Z-e153`).
- `cargo sqlx prepare --workspace -- --tests --features integration` — cache
  regenerated with exactly 1 new entry, the insert-if-absent query
  (`0008-sqlx-prepare-cache-20260716T101902Z-4f7c`).
- `git status --short .sqlx/` — exactly one line, the new entry
  (`0008-sqlx-status-check-20260716T101957Z-a2d9`).
- `cargo doc --no-deps --workspace` — exit 0, passed with warnings:
  relay-db 6, relay-api 1, all naming pre-existing symbols this diff does not
  touch; none reference `org.rs`, `identity.rs`, or `lib.rs` symbols
  (`0008-cargo-doc-warnings-20260716T102004Z-58b1`).
- `git diff --check` — passed, exit 0, clean
  (`0008-git-diff-check-20260716T102052Z-c3e6`).
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  **FAILED** on the first attempt (`0008-paddock-canonical-only-20260716T102108Z-7d4f`,
  paddock run `20260716-102108-331-9a5e`): harness readiness check timed out at
  180s waiting on the app stack and report.md records "No steps were executed".
  No product assertion was exercised by that attempt.
- `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` —
  PASSED on re-run with a warm build cache
  (`0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run
  `20260716-113652-508-f1d7`): 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup, exit
  0; evidence at
  `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`.

**Not covered.** The canonical-only paddock suite drives GitHub OAuth
login/onboarding; no step in it reaches `upsert_webhook_member`. It is a
regression gate on untouched flows, not coverage of the new op. The only
behavioral evidence for the op is the 5 repo-level integration tests. Full FTUE
e2e was not required this slice because no callsite is wired; flow-level
coverage lands with slices 2 and 3.

## Risk Matrix

Plan matrix otherwise unchanged; only the new rows:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The mandatory Tier 3 e2e suite exercises no path through the new op | A contract defect in `upsert_webhook_member` survives to slices 2/3 undetected by e2e | Agent may decide | Addressed — no caller exists to exercise; the op's contract is pinned by the 5 repo-level tests, and flow coverage is a slice 2/3 requirement |
| Paddock harness readiness times out on a cold build cache | A Tier 3 gate reads as a product failure when nothing product-level failed | Agent may decide | Addressed — first attempt executed no steps; re-run on a warm cache passed 5 ok / 0 failed |

## Deferred Cleanup

- `crates/relay-db/src/repos/org.rs:WebhookMembershipMode::PreserveExistingActive`
  — carries `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal
  semantics (with user confirmation) before wiring a production caller.` The
  variant ships with deliberately narrow parity: non-concurrent active-row
  preservation only. Removed by CH-006 slice 3, which decides the removed-row
  and concurrent-removal semantics with user confirmation.

## Manual Review Guide

- **Read closely**
  - `crates/relay-db/src/repos/org.rs:insert_user_membership_if_absent_tx_with_source`
    — the `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO NOTHING`
    clause is the whole preserve-mode guarantee; confirm the INSERT columns and
    COALESCE subselects still match the existing refresh upsert so the two
    modes cannot diverge on provenance.
  - `crates/relay-db/src/repos/org.rs:OrgRepo::upsert_webhook_member` — check
    that `membership_written` is unconditionally true in refresh mode and
    insert-derived in preserve mode; a caller in slice 3 will branch on it.
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs` — test 3
    is the FR-7 proof; confirm the `pg_locks` poll waits for B to queue
    *ungranted* before A commits, otherwise the race is not genuinely
    exercised.
  - `crates/relay-db/src/repos/identity.rs:user_identity_advisory_lock_key` —
    the new doc comment is the only guard against out-of-repo locking now that
    the fn is `pub`.
- **Local verification**
  - Contract evidence is
    `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` and
    `0008-integration-full-db-suite-20260716T101512Z-6b2e`; e2e evidence is
    `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md`. Re-run only
    if the diff changes.
- **Database verification**
  - Test 3's post-conditions are the invariant worth reading: one `users` row,
    one `user_identities` row, one active membership after both connections
    join.

## If Approved

- Proposed commit message:

```
RL-301 0008 (CH-006): add composed webhook member-upsert repo op

Adds OrgRepo::upsert_webhook_member with a caller-selected
WebhookMembershipMode (RefreshProviderRole, PreserveExistingActive),
its input/outcome types, a private insert-if-absent membership helper,
and lib.rs re-exports. Makes IdentityRepo::user_identity_advisory_lock_key
pub for the pg_locks waiter handshake.

Adds 5 repo-level integration tests, including a genuine two-connection
race against the snapshot shadow-upsert path (FR-7).

No production callsite changes; preserve-mode removed-row and
concurrent-removal semantics are deferred to CH-006 slice 3.
```

- Next seam candidate: CH-006 slice 2 — migrate
  `handle_organization_member_added` onto `RefreshProviderRole`, retiring the
  inline tx block in favour of the new op, with flow-level e2e coverage.
