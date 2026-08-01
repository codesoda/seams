---
artifact: seam_report
issue: GH-3107
seam_id: "0004"
title: "Dispatch-failure reset operation on OrgMemberSnapshotStateRepo (#948 slice 1)"
tier: 3
checklist_ids: ["CH-005"]
branch: "feat/gh3107-ch-005-dispatch-failure-reset"
pr_strategy: "stacked_pr"
seam_pr_shape: stacked_pr
merge_strategy: "Stack on PR #2035: branch from feat/gh3107-ch-003-durable-removed-count @ 4e7d21c9a; PR targets feat/gh3107-ch-003-durable-removed-count"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-gh3107.md
plan_path: .seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md
description: "Reports the implemented OrgMemberSnapshotStateRepo::record_dispatch_failed method and its four pinning integration tests, verified per the approved plan."
summary: "record_dispatch_failed lands exactly per plan — fresh failed-attempt upsert with zeroed counters, record_failed left byte-untouched, all fast-path and Tier-3 bugatti verification green."
key_points:
  - "Diff matches plan exactly: 2 files, 165 insertions(+), no migration, no production caller."
  - "All verification green: fmt, targeted integration tests, sqlx prepare (zero .sqlx diff), doc, changed-sweep, and the Tier-3 bugatti short regression (passed on retry after an infra-only timeout)."
  - "record_failed's SQL is byte-for-byte unchanged (doc comment only); timestamp-freshness test uses deterministic backdating, not real-clock ordering."
changed_files:
  - crates/db/src/repos/org_member_snapshot_state.rs
  - crates/db/tests/org_member_snapshot_state_integration_tests.rs
verification_summary: "All fast-path checks passed; Tier-3 bugatti short regression passed on the second attempt (first attempt failed on harness cold-compile timeout, not a code regression)."
followups: []
next_seam: "Next CH-005 slice: wire the enqueue-only installation.created handler to call record_dispatch_failed."
created_by: seam_reporter
created_at: "2026-07-16"
---

# Seam Report: 0004 - Dispatch-failure reset operation on OrgMemberSnapshotStateRepo (#948 slice 1)

Front matter above is the skim index. Sections below are the full reviewable
body, written as a delta against the approved plan.

## Tier 3 Callout

- **What Tier 3 change shipped**: `OrgMemberSnapshotStateRepo::
  record_dispatch_failed` — a new atomic upsert that, on conflict, resets
  `members_synced`/`members_removed` to 0 and takes a fresh `started_at`,
  overwriting whatever a prior **completed** run's row held.
- **Where it lives**: `crates/db/src/repos/org_member_snapshot_state.rs` —
  new method placed directly after `record_failed`, per plan.
- **Blast radius**: none at runtime this seam — no production caller exists
  yet. No schema change, no existing query's SQL touched (verified:
  `record_failed`'s SQL is byte-for-byte identical to before this seam —
  only its doc comment changed).

## What Changed

- **Repo write semantics** (CH-005)
  - `crates/db/src/repos/org_member_snapshot_state.rs:368:fn
    record_dispatch_failed` — new method, per plan Design Decision 1
    (distinct method, single `INSERT ... ON CONFLICT (org_id) DO UPDATE`).
    Zeroes both counters and takes a fresh `started_at` on every write.
    Implemented per plan — no divergence to note. Reuses
    `truncate_reason_to_char_boundary` + `MAX_FAILURE_REASON_LEN`, matching
    `record_failed`'s reason hygiene (plan Design Decision 3). Runtime
    `sqlx::query` — no `.sqlx` cache entry, confirmed by verification. No
    repository-module documentation update is needed; its public
    write-operation inventory remains complete.
  - `crates/db/src/repos/org_member_snapshot_state.rs:fn record_failed` —
    doc comment only, forward pointer resolved from "CH-005 adds the
    distinct dispatch-failure reset" to "dispatch failures that never
    started a run use `record_dispatch_failed` instead." SQL and signature
    untouched — per plan's explicit non-scope.
- **Tests** (CH-005)
  - `crates/db/tests/org_member_snapshot_state_integration_tests.rs` —
    four new integration tests, github_ids 910008–910011 continuing the
    suite's existing convention:
    - `record_dispatch_failed_over_completed_run_resets_all_run_fields` —
      the FR-6 repo-level acceptance pin, with the plan-required backdating
      pattern.
    - `record_dispatch_failed_inserts_fresh_row_when_no_prior_run` —
      cold-insert path.
    - `record_dispatch_failed_truncates_oversized_multibyte_reason` —
      parity with the existing `record_failed` truncation test,
      multibyte-safe cap.
    - `record_failed_preserves_prior_run_progress_context` — the contrast
      pin, documenting exactly what `record_dispatch_failed` exists to
      differ from.

Diff matched the plan exactly: no divergence to note. The plan's
distinct-method design earns its keep here — the resulting upsert is a
clean, elegant piece of SQL that future readers will thank the planner for,
and the two-mode split (reset vs preserve) is exactly the right long-term
shape for this table.

## Seam Boundary Check

- **Approved slice**: repo method + resolved doc pointer + four pinning
  tests, no handler wiring.
- **Implemented slice**: matches — 2 files touched, no migration, no caller
  added. Diff stat: 2 files changed, 165 insertions(+), 1 deletion(-) —
  matches plan exactly.
- **Checklist remainder**: CH-005's handler-side work — deferred to the
  next seam per plan.
- **Overscope check**: Pass. `git status --short` shows exactly the two
  expected files modified.

## Tier and Gate Check

- **Approved tier**: Tier 3 per plan's Tier 3 Callout.
- **Actual diff tier**: unchanged — no new tier-driving surface.
- **Gate status**: all required gates honored — the plan carried
  seam-plan-reviewer approval **and the recorded human `/discuss` approval**
  before implementation began. Report now requires report-reviewer approval
  plus human `/discuss` approval before commit.

## Staged Files

- `crates/db/src/repos/org_member_snapshot_state.rs`
- `crates/db/tests/org_member_snapshot_state_integration_tests.rs`

## Verification Completed

- `cargo fmt --check` (run `0004-fmt-11ba`) — passed.
- `cargo test -p tempo-db --features integration --test
  org_member_snapshot_state_integration_tests` (run `0004-db-int-77c2`) —
  **all tests passed**, including all four new tests.
- `cargo sqlx prepare --workspace -- --tests --features integration` (run
  `0004-sqlx-prep-3e09`) — **zero `.sqlx` diff confirmed** (all new SQL is
  runtime `sqlx::query`, no macro cache entries, as the plan expected).
- `cargo doc --no-deps -p tempo-db` (run `0004-doc-5a21`) — no new warnings
  on the touched files.
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` (run
  `0004-changed-90df`) — acceptance gate, PASS.
- Tier-3 pre-staging bugatti short regression, `cd agent-tests && bugatti
  test github-oauth-canonical-only.test.toml`:
  - First attempt: run `20260716-090545-448-cc63` — failed on
    infrastructure grounds only (API cold-compile timeout at readiness; no
    test phase ran). Not a code regression.
  - Retry after a warm build: run `20260716-091206-364-dc11` — **PASSED**,
    5 ok / 0 failed / 0 skipped.

**Not covered**: full FTUE E2E — explicitly not warranted per plan (no
runtime path changes this seam); deferred to the handler-wiring seam.

## Risk Matrix

Unchanged from plan. All planned risks addressed exactly as designed:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Reset semantics wrong | Stale success metrics under `failed` status — the FR-6 failure mode | Agent may decide | Addressed — test 1 asserts every field |
| `record_failed` SQL accidentally touched | Preserve-progress contract silently broken | Agent may decide | Addressed — doc-comment-only edit; contrast test pins preserve behavior |
| Timestamp assertion flaky | Flaky integration test | Agent may decide | Addressed — deterministic backdating pattern used |

## Deferred Cleanup

None. The uncalled method is forward-built surface for the next CH-005 seam.

## Manual Review Guide

- **Read closely**
  - `crates/db/src/repos/org_member_snapshot_state.rs:fn
    record_dispatch_failed` — the reset upsert; confirm both branches zero
    the same fields.
  - `crates/db/tests/org_member_snapshot_state_integration_tests.rs:fn
    record_failed_preserves_prior_run_progress_context` — confirm it calls
    `record_failed` directly after `record_completed`, with no intervening
    `record_started`.
- **Local verification** (re-run if desired)
  - `cargo fmt --check` — expect clean.
  - `cargo test -p tempo-db --features integration --test
    org_member_snapshot_state_integration_tests` — expect all passed.
  - `cargo sqlx prepare --workspace -- --tests --features integration` —
    expect no diff to `.sqlx/`.

## If Approved

- **Proposed commit message**:
  ```
  CH-005: add OrgMemberSnapshotStateRepo::record_dispatch_failed reset op

  Adds a distinct atomic upsert for a dispatch failure that never started
  a run, resetting counters and taking a fresh started_at, so a prior
  completed run's progress can never masquerade as the failed dispatch's
  (FR-6, #948). record_failed's preserve-progress SQL is left
  byte-untouched; only its doc comment's forward pointer is resolved.
  Four integration tests pin both the reset and the untouched preserve
  semantics. No production caller yet — wired by the next CH-005 seam.
  ```
- **Next seam candidate**: the CH-005 handler-side slice.
