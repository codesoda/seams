REQUEST_CHANGES — The plan violates the locked dispatch-failure contract, breaks an existing failure path, and omits required approval and verification gates.

1. **blocker — `Seam Boundary` / `crates/api/src/routes/onboarding.rs`:** The context pack identifies `onboarding.rs:644` as a mid-flight failure path whose preserved counters drive the retry banner, but the plan switches it to reset semantics. This would erase valid progress and is not the later `installation.created` dispatch-failure caller required by CH-005.

2. **blocker — `Proposed Code Changes`, conflict branch:** The upsert does not update `started_at` on conflict, while FR-6 requires a fresh `started_at` belonging to the failed dispatch attempt. Existing rows would retain the prior run's timestamp.

3. **blocker — `Design Decisions` 2 / `completed_at = NULL`:** The context pack's admin reader calls `completed_at.expect(...)` for every `failed` row. The proposed failed row therefore panics when rendered; the claim that readers ignore this field is contradicted by the pack.

4. **blocker — `Proposed Code Changes`, SQL binds:** The method binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `status = failed` and the pack says no current writer produces the legacy degraded value. This also directly contradicts the plan's first test assertion against `SNAPSHOT_STATUS_FAILED`.

5. **blocker — front matter `tier`, `tier_rationale`, and `requires_human_approval`:** This seam changes the database after a user action by swapping a production caller, so the locked tier rules make it Tier 3 with human approval before implementation and before commit. The Tier 2/inert/no-caller rationale is also internally contradicted by `expected_files`, the seam boundary, and the proposed onboarding change.

6. **major — `Discovery Summary` and test scope:** The claimed preserve-semantics coverage does not exist: `failed_rerun_never_shows_prior_runs_removed_count` starts a row and immediately fails it, so it never establishes preservation of a prior completed run's nonzero counters or timestamp. Omitting contrast coverage leaves the locked requirement that `record_failed` preserve-progress semantics stay covered unmet.

7. **major — `Test Plan` integration commands:** The direct database test command omits `--features integration`, and the changed-test command omits `RUN_INTEGRATION=1`. Per `docs/web/testing.md` and root `AGENTS.md`, both commands compile away or skip the integration coverage instead of executing it.

8. **major — `Test Plan` SQL verification:** The plan says `cargo sqlx prepare` is unnecessary because the new query is runtime SQL. `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings, even when the expected `.sqlx` diff is empty.

9. **major — front matter `depends_on` and `key_points`:** CH-003 is a locked predecessor of the CH-005 reset slice, and this seam extends the column/reset semantics CH-003 introduced. `depends_on: []` and the claim that the slice has no seam dependency contradict that ordering and the stated stack on PR #2035.

10. **major — `record_dispatch_failed_truncates_oversized_multibyte_reason`:** The repository constant is exactly 2000 bytes, but the proposed parity test requires the stored 3000-byte input to be at most 1000 bytes. That expectation contradicts the reused production limit and would reject correct 2000-byte-cap behavior.

11. **major — missing `Planned Commits` table:** The process rules require every implementation seam plan to include one row per commit slot with scope, files, and a runnable verification command. This implementation plan omits the table; with no `commit_slots` field, one slot is required.

12. **major — test 1 specification / `Identified Risks`:** The proposed test sequence contains no backdating step and asserts `started_at > prior.started_at`, despite the pack warning that adjacent transactions often share a microsecond. The risk table claims the row is backdated, contradicting the actual test specification and leaving the stated test nondeterministic even after the SQL is corrected.

13. **minor — front matter `merge_strategy` and `Dependencies`:** Both sections name stack HEAD `4e7d12c9a`; the authoritative PR #2035/current HEAD is `4e7d21c9a`. The plan is anchored to a nonexistent or stale SHA.

14. **minor — `Test Plan` documentation command:** The repository-prescribed documentation check is `cargo doc --no-deps --workspace`, not the package-only `cargo doc --no-deps -p tempo-db`. The proposed command does not run the required workspace verification.

15. **minor — proposed integration-test IDs:** Test 1 reuses github_id `910007`, which already belongs to `failed_rerun_never_shows_prior_runs_removed_count`. This contradicts the plan's claim that the new tests continue the suite's sequential IDs.

16. **minor — front matter `description`:** The phrases “I will” and “I land” violate the required impersonal seam-plan voice.
