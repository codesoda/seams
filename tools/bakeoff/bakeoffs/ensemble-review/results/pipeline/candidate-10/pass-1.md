REQUEST_CHANGES — The plan misclassifies a Tier 3 change, rewires the wrong production path, and specifies an upsert that violates FR-6 and the terminal-row reader contract.

1. **blocker — Front matter `tier`/`requires_human_approval` and “Tier Rationale and Gates”; the master plan makes every behavior/schema-touching area Tier 3:** This seam changes the database state produced by the onboarding failure path, so Tier 2 and `requires_human_approval: false` violate the locked gate. The rationale also says there is no production caller while `expected_files` and the body add one.

2. **blocker — “Seam Boundary” and `crates/api/src/routes/onboarding.rs`; the context identifies line 644 as a mid-flight failure path whose preserved counters feed the retry banner:** Replacing this call with the reset operation would erase real in-progress context rather than record a pre-run dispatch failure. The actual future dispatch-failure caller is the separately deferred `installation.created` handler, which currently writes no snapshot state.

3. **blocker — “Proposed Code Changes” upsert; FR-6 requires a fresh `started_at` for the failed attempt:** The conflict update never assigns `started_at`, so an existing row retains the prior run's timestamp. The method's central reset contract is therefore not implemented.

4. **blocker — “Proposed Code Changes” bind list; FR-6 requires `status = failed`, and the context says `degraded` is legacy with no current writer:** Binding `SNAPSHOT_STATUS_DEGRADED` writes the wrong state and directly contradicts the proposed tests' `SNAPSHOT_STATUS_FAILED` assertion.

5. **blocker — Design Decision 2 and the SQL's `completed_at = NULL`; `admin.rs:snapshot_status` unconditionally expects `completed_at` for failed rows:** Both cold inserts and conflict updates would create failed/degraded terminal rows that can panic the admin page. The claim that readers ignore `completed_at` on failed rows is contradicted by the documented reader.

6. **major — Discovery Summary and test scope; the master plan requires `record_failed` preserve-progress semantics to remain covered:** The cited `failed_rerun_never_shows_prior_runs_removed_count` test does not start from a completed run or nonzero progress and asserts only that `members_removed` remains zero. Leaving existing tests unmodified does not provide the claimed contrast coverage for preserved `started_at`, `members_synced`, and `members_removed`.

7. **major — Front matter `depends_on: []` and key point “independent of seam 0003”; the master plan requires CH-003 to land before this reset slice:** The reset depends on CH-003's `members_removed` column and semantics, and the stack ledger explicitly places it on seam 0003. Declaring no dependency misstates required ordering.

8. **major — `merge_strategy` and “Dependencies”; the authoritative stack HEAD is `4e7d21c9a`:** The plan names `4e7d12c9a` twice, so its asserted branch point/current HEAD is wrong.

9. **major — “Test Plan” integration commands; repository instructions require the integration feature/environment gates:** `cargo test -p tempo-db --test org_member_snapshot_state_integration_tests` omits `--features integration`, and `./scripts/cargo-agent.sh test --changed` omits `RUN_INTEGRATION=1`. The stated verification can compile the new tests away and does not match the acceptance gate.

10. **major — Discovery Summary and “Test Plan” SQLx claims; `docs/web/database.md` requires SQLx prepare after any SQL change, including runtime query strings:** Omitting `cargo sqlx prepare --workspace -- --tests --features integration` skips a mandatory zero-diff verification. Runtime `sqlx::query` does not waive that process rule.

11. **major — Test 3; `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes:** The proposed `"€".repeat(1000)` expectation of at most 1000 bytes contradicts the reused constant; compliant truncation can store 1998 bytes and fail this test.

12. **major — Test 1 and “Identified Risks”; the context records equal adjacent `now()` timestamps on CI:** The proposed test sequence contains no backdating step, while the risk table claims the completed row is backdated by a fixed interval. Once the upsert correctly refreshes `started_at`, the specified strict `>` assertion remains nondeterministic as written.

13. **major — Plan structure; process norms require a Planned Commits table for every implementation seam plan:** This implementation plan has no such table, despite the default one commit slot, so commit scope, files, and runnable slot verification are unspecified.

14. **minor — Front matter `summary` and `key_points`; the skim index must represent the full plan:** They describe a method-and-tests-only inert slice, while `expected_files` and the body include a production API call-site change. Reviewers cannot rely on the front matter to identify the seam's behavioral surface.

15. **minor — “Test Plan” documentation command; `docs/web/documentation.md` specifies `cargo doc --no-deps --workspace`:** The package-only `cargo doc --no-deps -p tempo-db` command does not run the required workspace verification.

16. **minor — Proposed integration-test IDs; the complete inventory already assigns 910007:** The first new test reuses 910007 while claiming to continue the suite's sequential IDs.

17. **minor — Front matter `description`; the seam-plan voice rule requires impersonal prose:** “I will add” violates the required artifact voice.
