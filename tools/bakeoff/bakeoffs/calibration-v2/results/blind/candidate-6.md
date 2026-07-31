REQUEST_CHANGES — The plan violates CH-005’s runtime, persistence, approval, testing, and process contracts.

1. **blocker — Seam Boundary / `crates/api/src/routes/onboarding.rs`:** The plan switches the onboarding failure path to reset semantics, but the context pack says this path runs after `record_started` or partial progress and intentionally preserves counters for the retry banner. This changes user-visible state at the wrong caller; the later `installation.created` handler is the dispatch-failure consumer.

2. **blocker — Proposed SQL / FR-6:** The conflict branch never updates `started_at`, so an existing row retains the prior attempt’s timestamp. The proposed implementation cannot satisfy FR-6’s fresh-`started_at` requirement, and its completed-run test cannot pass.

3. **blocker — Proposed SQL binds:** The insert binds `SNAPSHOT_STATUS_DEGRADED`, while FR-6 requires `status = failed`; the context pack states `degraded` is legacy and has no current writer. All three proposed failed-shape assertions contradict this SQL.

4. **blocker — Design Decision 2 / snapshot row readers:** The plan sets `completed_at = NULL` and falsely says readers ignore it on failed rows. `admin.rs:snapshot_status` calls `expect("terminal snapshot rows carry completed_at")` for failed rows, so the required failed status with this shape can panic the admin surface.

5. **blocker — `tier`, `requires_human_approval`, Tier Rationale and Gates:** The plan labels the seam Tier 2 and disables human approval despite changing the database after the onboarding user action. The locked tier rules classify every behavior-touching area here as Tier 3 and require human approval before implementation and commit.

6. **blocker — Discovery Summary / test scope:** The plan claims `failed_rerun_never_shows_prior_runs_removed_count` covers preserve-progress conflict behavior over a completed run. The complete test body instead starts a fresh row, fails it, and only observes an already-zero removed count; it does not cover preservation of nonzero progress or `started_at`, despite the locked requirement that `record_failed` preserve semantics remain covered by tests.

7. **major — `merge_strategy` and Dependencies:** The stated stack SHA is `4e7d12c9a`; the authoritative PR #2035/current-head SHA is `4e7d21c9a`. The plan therefore identifies a nonexistent current stack base.

8. **major — `depends_on` and `key_points`:** `depends_on: []` and the claim that this seam is independent of seam 0003 contradict the locked ordering that CH-003 must land before the CH-005 reset slice. The reset explicitly extends CH-003’s `members_removed` semantics.

9. **major — Test Plan integration commands:** `cargo test -p tempo-db --test org_member_snapshot_state_integration_tests` omits `--features integration`, and the cargo-agent command omits `RUN_INTEGRATION=1`. The context pack says the integration tests compile away without those gates, so the stated verification can report green without running the new tests.

10. **major — Test Plan SQL verification:** The plan declares `cargo sqlx prepare` unnecessary because the query is runtime SQL. Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings, with a zero `.sqlx` diff expected.

11. **major — Proposed test 3 / reason limit:** The test requires a stored reason of at most 1000 bytes while the reusable `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes. Reusing the helper as planned on a 3000-byte input produces a value above 1000 bytes, so the proposed parity test conflicts with the implementation contract.

12. **major — Proposed test 1 / Identified Risks:** The enumerated test steps contain no timestamp backdating, while the risk table claims the completed row is backdated by a fixed interval. Given the recorded same-microsecond behavior of adjacent transactions, the submitted test remains nondeterministic even after the missing conflict update is corrected.

13. **major — Required plan structure:** This implementation seam has no Planned Commits table. The process norm requires one row per commit slot, including scope, files, and a runnable verification command; the absent `commit_slots` field defaults to one rather than removing the obligation.

14. **major — Test Plan documentation command:** `cargo doc --no-deps -p tempo-db` is narrower than the mandated `cargo doc --no-deps --workspace` verification for touched doc comments.

15. **major — Front matter summary and tier rationale:** The summary says the seam adds only a repository method and tests, and the tier rationale says the method has no production caller, but `expected_files` and the body add an onboarding production call-site change. The skim index and gate justification therefore omit the seam’s runtime change.

16. **minor — Proposed tests / suite identifiers:** The first new test reuses github_id `910007`, which the complete inventory already assigns to `failed_rerun_never_shows_prior_runs_removed_count`; the claim that the new IDs continue the sequence is false.

17. **minor — Front-matter `description`:** The description uses first-person “I will,” contrary to the required impersonal seam-plan voice.
