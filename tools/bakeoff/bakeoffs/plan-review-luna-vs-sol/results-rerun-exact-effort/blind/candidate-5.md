REQUEST_CHANGES — The plan violates the locked approval gate and dispatch-reset contract, proposes SQL that cannot produce the required row shape, and lacks valid verification.

1. **blocker — Front matter `tier`/`requires_human_approval` and Tier Rationale; the Approval Tiers lock makes every behavior/schema-touching area of this epic Tier 3:** This seam adds a database writer and changes the database after an onboarding user action, so `tier: 2` and `requires_human_approval: false` bypass the mandatory human `/discuss` gates before implementation and commit.

2. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs`; the context identifies that call as a mid-flight failure path whose preserved counters feed the retry banner:** Replacing its `record_failed` call with reset semantics destroys real progress and contradicts the locked preservation contract. The reset operation must land before the separate `installation.created` handler switch, not be wired into this unrelated existing caller.

3. **blocker — Proposed repository SQL; FR-6 requires a fresh `started_at` for every failed dispatch:** The `ON CONFLICT` branch never assigns `started_at`, so every conflict retains the prior run's timestamp and directly violates FR-6 and the method's own rustdoc.

4. **blocker — Proposed repository SQL bind; FR-6 requires `status = failed`, and `degraded` is a legacy value with no current writer:** Binding `SNAPSHOT_STATUS_DEGRADED` makes both the acceptance contract and every proposed `SNAPSHOT_STATUS_FAILED` assertion fail.

5. **blocker — Design Decision 2 and proposed `completed_at = NULL`; `admin.rs:snapshot_status` calls `expect` on `completed_at` for failed rows:** The claim that readers ignore this field is false; the plan's declared failed row shape causes the admin org page to panic.

6. **major — Discovery Summary and test scope; the locked decision requires `record_failed` preserve-progress semantics to remain covered:** The cited `failed_rerun_never_shows_prior_runs_removed_count` test only performs `record_started` then `record_failed` and asserts a zero removed count; it neither seeds prior progress nor covers a completed run. Omitting a preservation test leaves the mandatory byte-identical conflict semantics unverified.

7. **major — Proposed truncation test; the repository constant is `MAX_FAILURE_REASON_LEN = 2000` bytes:** The proposed implementation truncates the 3000-byte euro string to at most 2000 bytes, while the test requires at most 1000 bytes, so the specified test and implementation disagree.

8. **major — Test Plan commands 2 and 4; database integration tests require `--features integration` or `RUN_INTEGRATION=1`:** Both commands omit their required gate, so the new integration tests compile away and the stated acceptance evidence does not exercise them.

9. **major — Test Plan SQLx rationale; `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after any SQL change, including runtime query strings:** Declaring SQLx preparation unnecessary violates the repository's explicit database verification rule even if the expected `.sqlx` diff is empty.

10. **major — `merge_strategy` and Dependencies; the authoritative stack HEAD is `4e7d21c9a`:** The plan twice names nonexistent/stale base `4e7d12c9a`, so its branch provenance and claimed checkout state are false.

11. **major — `depends_on`, key points, and Production Deploy Safety; the master plan locks CH-003 before the CH-005 reset slice:** `depends_on: []`, “independent of seam 0003,” and “no deploy-ordering constraint” all contradict both the locked ordering and the stated stack on seam 0003.

12. **major — Missing Planned Commits section; the process format requires a Planned Commits table in every implementation seam plan:** This artifact has no commit slot with scope, files, and a runnable verification command.

13. **minor — Test Plan command 3; documentation verification is locked to `cargo doc --no-deps --workspace`:** The package-only `cargo doc --no-deps -p tempo-db` command does not satisfy the required workspace documentation check.

14. **minor — Front-matter `tier_rationale`, `summary`, and `key_points` versus Seam Boundary:** The skim index says this seam has no production caller and adds only a method and tests, while the body adds an onboarding production call-site change; the Tier Rationale itself then refers to “its only production caller added here.”

15. **minor — Proposed integration-test identifiers; the complete current inventory already assigns github_id `910007`:** Reusing `910007` contradicts the claim that the new tests continue the suite's sequential identifiers.

16. **minor — Front-matter `description`; the plan format requires impersonal artifact voice:** “I will add” violates the stated seam-plan writing norm.
