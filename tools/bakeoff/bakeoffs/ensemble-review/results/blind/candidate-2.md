REQUEST_CHANGES — The plan violates locked approval and state contracts, specifies incorrect SQL, and cannot verify its own acceptance criteria.

1. **blocker — Front matter `tier`, `tier_rationale`, and `requires_human_approval`, versus Approval Tiers.** CH-005 is a behavior-touching area and the onboarding call-site swap changes database state after a user action, so the locked policy makes this Tier 3 with a human gate; Tier 2 auto-proceed is forbidden.

2. **blocker — `Seam Boundary` / `crates/api/src/routes/onboarding.rs`, versus the recorded call-site semantics.** That path fails after progress has been recorded and its retry banner depends on preserved counters, so replacing `record_failed` with the reset operation destroys required in-progress context and changes user-visible behavior. The dispatch-failure handler is the later CH-005 slice and is currently the path with no snapshot writer.

3. **blocker — Proposed repository SQL bind, versus FR-6 and the status constants.** The plan binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `status = failed` and the repository records that `degraded` is legacy-only with no current writer; the proposed tests simultaneously assert `SNAPSHOT_STATUS_FAILED`.

4. **blocker — Design Decision 2 / proposed `completed_at = NULL`, versus `admin.rs:snapshot_status`.** The admin reader unconditionally expects `completed_at` for every `failed` row with `.expect("terminal snapshot rows carry completed_at")`, so the proposed row causes a panic rather than an inert semantic distinction.

5. **blocker — Proposed repository SQL `ON CONFLICT`, versus FR-6.** The conflict branch never updates `started_at`, so an existing row retains the prior run's timestamp instead of receiving the failed attempt's fresh timestamp, directly violating FR-6's fresh `started_at` requirement.

6. **major — Front-matter `tier_rationale`, `summary`, and `key_points`, versus `expected_files` and the body.** The skim index says there is no production caller and that the seam adds only a method and tests, while the submitted boundary modifies a production call site; this contradiction invalidates both the scope index and its inertness argument.

7. **major — Discovery Summary and test scope, versus the complete existing-test inventory.** `failed_rerun_never_shows_prior_runs_removed_count` calls `record_started` then `record_failed` and asserts zero removals; it does not seed a completed run with prior progress. The plan therefore falsely treats preservation over a prior completed run as covered while relying on no contrast test, leaving all existing tests unmodified and failing the locked requirement that worker-failure preserve-progress semantics remain covered by tests.

8. **major — Test 1 and `Identified Risks`, versus the proposed SQL and Postgres timing fact.** Test 1 requires `started_at > prior.started_at`, which the stated conflict SQL cannot satisfy. The listed test steps only call `record_started` and `record_completed`, without the claimed fixed-interval backdating step. Adjacent `now()` values may also be equal on CI, so the submitted test contract is not deterministic.

9. **major — Test 3, versus `MAX_FAILURE_REASON_LEN`.** The test asserts a stored reason of at most 1000 bytes, but the exact repository cap reused by the proposed method is 2000 bytes; 1000 three-byte euro characters can validly truncate to 1998 bytes and fail this assertion.

10. **major — Test Plan commands 2 and 4, versus `docs/web/testing.md` and root `AGENTS.md`.** The direct integration test omits `--features integration`, and the cargo-agent gate omits `RUN_INTEGRATION=1`, so both commands compile the integration suite away instead of exercising the new tests.

11. **major — Test Plan SQLx rationale, versus `docs/web/database.md`.** A new runtime SQL string is still an SQL change, for which `cargo sqlx prepare --workspace -- --tests --features integration` is mandatory even when the expected `.sqlx` diff is empty; the plan explicitly omits that required verification.

12. **major — `Dependencies`, `depends_on`, and key point 2, versus locked sub-issue ordering.** CH-003 must land before this reset slice because this seam extends its `members_removed` semantics, yet the plan declares no dependency and calls itself independent of seam 0003. Stacking on PR #2035 does not remove the required seam dependency.

13. **major — `merge_strategy` and `Dependencies`, versus Stack / ledger state.** Both cite stack HEAD `4e7d12c9a`, but the authoritative current checkout and PR #2035 head are `4e7d21c9a`. The stated base SHA is not the authoritative current checkout and makes the stack base unverifiable.

14. **major — Missing `Planned Commits` table, versus the seam-plan format.** Every implementation seam plan requires one row per commit slot with scope, files, and a runnable verification command; the default one-slot obligation is absent.

15. **minor — Test github IDs, versus the complete suite inventory.** Test 1 reuses existing ID 910007, which the inventory already assigns to `failed_rerun_never_shows_prior_runs_removed_count`. This violates the suite's sequential unique-ID convention and risks test data collision.

16. **minor — Test Plan command 3, versus `docs/web/documentation.md`.** The required documentation verification is `cargo doc --no-deps --workspace`, not the package-scoped `cargo doc --no-deps -p tempo-db` command listed.

17. **minor — Front-matter `description`, versus seam-plan voice rules.** "I will add" is first-person text where the required artifact voice is impersonal.
