REQUEST_CHANGES — The plan violates locked Tier 3 approval, wires reset semantics to the wrong caller, omits the `started_at` reset on conflict, and contains implementation and verification defects.

1. **blocker — Front matter `tier` / `requires_human_approval` and Tier Rationale**: The master plan states every behavior/schema-touching area of this epic is Tier 3 and requires human `/discuss` approval before implementation and human approval before commit. This plan changes persisted snapshot state and sets Tier 2 with `requires_human_approval: false`, so the required process gate is missing.

2. **blocker — `onboarding.rs:644` call-site change / Seam Boundary**: The context identifies this as the onboarding retry-banner path for runs that already recorded progress, where `record_failed` must preserve counters; it is not a dispatch-never-started path. The installation-created handler currently writes no snapshot state and is the later slice that needs the new operation, so this swap both destroys the existing preserved-progress contract and leaves the intended caller unwired.

3. **blocker — Design Decision 2 and proposed SQL `completed_at = NULL`**: `admin.rs:snapshot_status` computes `state.completed_at.expect(...)` for every `failed` row. A failed dispatch row with `completed_at = NULL` therefore panics when the admin surface reads it, contradicting the claim that NULL is inert.

4. **blocker — Proposed SQL and integration-test expectations**: The SQL binds `SNAPSHOT_STATUS_DEGRADED`, but FR-6 requires `status = failed` and the tests assert `SNAPSHOT_STATUS_FAILED`. The context also says `degraded` is a legacy value with no current writer, so the proposed method cannot satisfy its own tests or acceptance shape.

5. **blocker — `record_dispatch_failed` conflict SQL; FR-6 requires a fresh `started_at`**: The `ON CONFLICT` branch never assigns `started_at`, so an existing row retains the prior run's timestamp. This directly ships the stale-attempt identity FR-6 forbids.

6. **major — Proposed method body**: `truncate_reason_to_char_boundary` takes `&mut String`, while the proposed signature has `reason: &str` and the body calls it with `&mut reason`. That code does not compile unless the plan specifies the owned trimmed string conversion.

7. **major — Test scope and existing coverage**: The existing `failed_rerun_never_shows_prior_runs_removed_count` test only starts a run and observes an already-zero removed count; it neither seeds a completed run nor nonzero progress. The plan falsely claims existing coverage of preserve-progress conflict behavior over a completed row, while the locked decision requires that behavior to remain covered.

8. **major — Test 3 assertion against `MAX_FAILURE_REASON_LEN`**: `MAX_FAILURE_REASON_LEN` is 2000 bytes, but the plan requires a 1000-euro-character input to be stored at `≤ 1000` bytes. The specified implementation truncates that input to a whole-character boundary at 1998 bytes, so the stated assertion is wrong and contradicts parity with `record_failed`.

9. **major — Test 1 and Identified Risks**: The test steps assert `started_at > prior.started_at` without describing the claimed backdating operation. The context records that Postgres `now()` is transaction-start time and adjacent transactions frequently share a microsecond, so the proposed test is flaky despite the risk table claiming this was addressed.

10. **major — Test Plan SQLx verification**: The plan declares `cargo sqlx prepare` unnecessary, but the repository rule requires it after any SQL change, including new runtime `sqlx::query` strings, with a zero `.sqlx` diff as the expected result. Omitting that required check violates the process contract.

11. **major — Test Plan verification commands**: The direct integration test omits `--features integration`, and the changed-test gate omits `RUN_INTEGRATION=1`; the context says both otherwise compile integration suites away. The documentation norm also requires `cargo doc --no-deps --workspace`, not the narrower package command listed here.

12. **major — Missing Planned Commits section**: The seam-plan format requires every implementation plan to contain a Planned Commits table with one row per commit slot, scope, files, and runnable verification command. No such table is present.

13. **major — `merge_strategy` and Dependencies**: The plan names stack base SHA `4e7d12c9a`, but the authoritative stack state says the current HEAD and CH-003 commit are `4e7d21c9a`. The stated branch base is not the recorded stack head, declares no seam dependency, and claims no deploy-ordering constraint.

14. **major — Front matter `summary`, `key_points`, and `tier_rationale`**: Front matter must be an accurate skim index. These fields say the seam adds only a method and tests with no production caller, while `expected_files` and the body add an onboarding caller. The index conceals the runtime behavior that determines scope and approval tier.

15. **minor — Proposed test 1 and existing fixture inventory**: The complete current inventory already assigns github_id `910007`; calling it the continuation of the sequence duplicates the existing `failed_rerun_never_shows_prior_runs_removed_count` fixture instead of starting at `910008`.

16. **minor — Front matter `description`**: Artifact voice must be impersonal. The description begins "I will," contrary to the repository's seam-plan writing rule.
