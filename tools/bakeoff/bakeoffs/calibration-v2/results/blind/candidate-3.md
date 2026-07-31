REQUEST_CHANGES — The plan violates FR-6, changes the wrong production failure path, and omits mandatory Tier 3 and verification gates.

1. **blocker — Proposed Code Changes / `record_dispatch_failed` SQL; FR-6 requires a fresh `started_at` for the failed attempt.** The `ON CONFLICT` branch never assigns `started_at`, so an existing row retains the prior run's timestamp and directly violates FR-6.

2. **blocker — Proposed Code Changes / binds; the repository constants identify `SNAPSHOT_STATUS_FAILED` as `"failed"` and `SNAPSHOT_STATUS_DEGRADED` as a legacy read-only value.** The method binds `SNAPSHOT_STATUS_DEGRADED`, contradicting FR-6 and both proposed tests' `SNAPSHOT_STATUS_FAILED` assertion.

3. **blocker — Design Decision 2 and SQL; `admin.rs:snapshot_status` unconditionally expects `completed_at` for `failed` rows.** Writing `completed_at = NULL` makes the admin status reader panic; the claim that readers ignore this field on failed rows is false.

4. **blocker — Seam Boundary / `onboarding.rs:644`; the context identifies this as an in-progress-run failure path whose preserved counters feed the retry banner.** Replacing `record_failed` there resets valid progress and changes user-visible database and serving behavior; the dispatch-failure writer is intended for the later `installation.created` handler path, which currently has no snapshot-state failure write.

5. **major — `tier`, `tier_rationale`, and `requires_human_approval`; the locked tiers classify every behavior/schema-touching area of this epic as Tier 3.** This seam changes the database after an onboarding user action and therefore requires Tier 3 human approval; the rationale also contradicts the same plan's production call-site swap.

6. **major — Discovery Summary and test scope; the complete test inventory does not cover preserve-progress conflict semantics.** `failed_rerun_never_shows_prior_runs_removed_count` starts a fresh run, records no nonzero progress, and only asserts a zero removed count, so it cannot prove preservation of either counter or `started_at` as the locked decision requires.

7. **major — `depends_on` and Key Points; the master plan requires CH-003 to land before the CH-005 reset slice.** Declaring no dependency and claiming independence contradicts both that ordering and the stated stack base on seam 0003.

8. **major — Test 1 and Identified Risks; Postgres `now()` can match across adjacent transactions on CI.** The test steps contain no backdating operation, while the risk table claims the completed row is backdated; as submitted, the `started_at > prior.started_at` assertion is nondeterministic once the SQL is made to update `started_at`.

9. **major — Proposed integration-test IDs; the complete suite already assigns github_id `910007` to `failed_rerun_never_shows_prior_runs_removed_count`.** The first new test reuses that ID despite claiming to continue the established sequence.

10. **major — Test 3; `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes.** A proposed assertion that the reused helper stores at most 1000 bytes contradicts the implementation contract and would fail for the specified 3000-byte input.

11. **major — Test Plan / SQLx verification; `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings.** The plan explicitly omits this mandatory zero-diff verification.

12. **major — Test Plan / integration commands; integration suites compile away without `--features integration` or `RUN_INTEGRATION=1`.** Both the direct database test command and `cargo-agent.sh test --changed` omit their required gate, so the proposed acceptance checks do not execute the integration tests.

13. **minor — Test Plan / documentation command; repository instructions require `cargo doc --no-deps --workspace`.** The package-scoped `cargo doc --no-deps -p tempo-db` command does not satisfy the documented verification surface.

14. **major — Plan structure; process norms require every implementation seam plan to include a Planned Commits table.** This implementation plan has no such table despite the default single commit slot.

15. **major — `merge_strategy` and Dependencies; the authoritative current CH-003 HEAD is `4e7d21c9a`.** The plan names `4e7d12c9a` twice, so its asserted stack base SHA is false.

16. **minor — `description`; seam-plan voice must be impersonal.** The front matter begins with “I will,” violating the required artifact style.
