REQUEST_CHANGES — The plan violates the locked approval gate and seam boundary, and its proposed SQL does not produce a valid FR-6 failed row.

1. **blocker — `tier`, `tier_rationale`, `requires_human_approval`, and Tier Rationale and Gates; the locked Approval Tiers classify every behavior/schema-touching epic area as Tier 3 with human approval.** This CH-005 database-state change cannot be Tier 2 or auto-proceed, and both plan and report stages require human approval.

2. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs`; the context pack identifies this call as an in-progress-run failure that must preserve counters.** Replacing `record_failed` there would erase the retry banner's progress, is not equivalent behavior, and violates the locked requirement that the reset land before its intended handler switch.

3. **blocker — Proposed SQL bind; FR-6 requires `status = failed`, while the plan binds `SNAPSHOT_STATUS_DEGRADED`.** The context pack states that `degraded` is legacy and has no current writer, and the proposed test expects `SNAPSHOT_STATUS_FAILED`.

4. **blocker — Proposed SQL `ON CONFLICT`; FR-6 requires a fresh `started_at` for the failed attempt.** The update clause never assigns `started_at`, so an existing row retains the prior run's timestamp.

5. **blocker — Design Decision 2 and proposed `completed_at = NULL`; `snapshot_status` calls `completed_at.expect(...)` for every failed row.** The claim that readers ignore this field is contradicted by the context pack, and the proposed row would panic the admin surface.

6. **major — Discovery Summary and database test plan; the complete test inventory does not cover `record_failed` preserving nonzero progress or a prior completed row.** `failed_rerun_never_shows_prior_runs_removed_count` starts and immediately fails a zero-counter run, so omitting a preservation test leaves the locked byte-identical preserve contract unverified.

7. **major — Test Plan SQLx verification; repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings.** Declaring SQLx preparation unnecessary omits a mandatory gate.

8. **major — Test Plan integration commands; database integration suites require `--features integration` for direct Cargo and `RUN_INTEGRATION=1` for the wrapper.** Both listed test commands omit their required gate, so they can compile away the relevant tests.

9. **major — Proposed truncation test; `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes, but the test asserts at most 1000 bytes.** A correct truncation of the 3000-byte euro-sign input is 1998 bytes and would fail the proposed assertion.

10. **major — Proposed timestamp test and Identified Risks; PostgreSQL `now()` writes can share a microsecond on CI.** The test steps only capture the completed state, while the risk table claims an unstated backdating step, so `started_at > prior.started_at` remains flaky as specified.

11. **major — `depends_on`, `merge_strategy`, and Dependencies; CH-003 is a required predecessor at `4e7d21c9a`.** The plan declares no seam dependency and twice names the nonexistent `4e7d12c9a` stack SHA.

12. **major — front matter, summary, key points, and seam boundary.** The skim index says the method has no production caller and changes no runtime behavior, while the body and `expected_files` add an onboarding production caller; these are mutually inconsistent review and gate claims.

13. **minor — New integration-test identifiers; 910007 is already assigned to `failed_rerun_never_shows_prior_runs_removed_count`.** The proposed sequence does not continue the complete existing sequence as claimed.

14. **minor — Documentation verification command; repository instructions require `cargo doc --no-deps --workspace`.** The package-only command is not the prescribed verification surface.

15. **minor — front-matter `description`; the seam-plan format requires impersonal artifact voice.** “I will add” violates the exact plan-format norm.
