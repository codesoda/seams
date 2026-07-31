REQUEST_CHANGES — The plan violates locked CH-005 data semantics, introduces a crashing terminal-row shape, and omits mandatory approval and verification gates.

1. **blocker — Proposed Code Changes / `record_dispatch_failed` SQL; FR-6 requires `status = failed`.** The statement binds `SNAPSHOT_STATUS_DEGRADED`, a legacy value with no current writers, while the proposed tests expect `SNAPSHOT_STATUS_FAILED`.

2. **blocker — Proposed Code Changes / `ON CONFLICT`; FR-6 requires a fresh `started_at` for the failed attempt.** The conflict update omits `started_at = EXCLUDED.started_at`, so an existing row retains the prior run's timestamp.

3. **blocker — Design Decision 2 and proposed SQL; `snapshot_status` expects every `failed` row to have `completed_at`.** Writing `completed_at = NULL` makes the admin reader panic at `completed_at.expect("terminal snapshot rows carry completed_at")`; the claim that readers ignore this field on failed rows is false.

4. **blocker — Seam Boundary and `onboarding.rs` change; the context pack identifies this call as an in-progress failure that must preserve progress.** Replacing `record_failed` there zeroes the retry banner's counters, changes production behavior, and violates the locked ordering that the reset operation land before the later handler switch.

5. **blocker — Front matter `tier`, `requires_human_approval`, and Tier Rationale; locked Approval Tiers classify every behavior-touching epic area as Tier 3.** This seam also changes the database after an onboarding action, so Tier 2 auto-proceed and `requires_human_approval: false` bypass both mandatory human gates.

6. **major — Discovery Summary and test scope; the locked decision requires preserve-progress conflict semantics to be covered by tests.** The complete inventory shows `failed_rerun_never_shows_prior_runs_removed_count` starts a row and fails it with zero progress; it does not exercise a completed row or prove preservation of either counter or `started_at`.

7. **major — Test Plan integration commands; repo testing instructions require explicit integration gates.** The direct cargo command omits `--features integration`, and the wrapper command omits `RUN_INTEGRATION=1`, so the database suite compiles away instead of verifying the change.

8. **major — Test Plan SQLx rationale; `docs/web/database.md` requires SQLx preparation after every SQL change.** Omitting `cargo sqlx prepare --workspace -- --tests --features integration` contradicts the required zero-diff verification for new runtime query strings.

9. **major — Proposed truncation test; the repository constant is `MAX_FAILURE_REASON_LEN = 2000` bytes.** Reusing that helper on a 3000-byte input can store 1998 bytes, so the proposed `<= 1000` assertion is not parity and will fail.

10. **major — Front matter `depends_on` and Key Points; the master plan requires CH-003 before this reset slice.** Declaring no dependency and calling the slice independent contradicts both that ordering and the stated stack base on seam 0003.

11. **major — `merge_strategy` and Dependencies; authoritative stack HEAD is `4e7d21c9a`.** The plan twice names nonexistent/wrong SHA `4e7d12c9a`, so its branch point is not reproducible from the recorded ledger state.

12. **major — Plan structure; process norms require a Planned Commits table for every implementation seam plan.** No such table supplies the required commit scope, files, and runnable verification command for the default single commit slot.

13. **minor — Test Plan documentation command; repo instructions require `cargo doc --no-deps --workspace`.** Restricting the command to `-p tempo-db` does not execute the mandated workspace documentation check.

14. **minor — Proposed test 1 versus Identified Risks; adjacent PostgreSQL transactions can share a timestamp.** The proposed test sequence directly compares `started_at > prior.started_at`, while only the risk table claims an unstated backdating step, leaving the executable test specification internally inconsistent.

15. **minor — Proposed integration-test IDs; the complete inventory already assigns github_id `910007`.** Calling `910007` the continuation of the sequence duplicates the existing failed-rerun test rather than continuing at `910008`.

16. **minor — Front-matter skim index and body boundary.** The key point says the seam adds only a method and tests and the tier rationale initially says the method has no production caller, but the expected files and boundary add an onboarding production caller.

17. **minor — Front matter `description`; artifact voice must be impersonal.** The opening “I will add” violates the required plan voice.
