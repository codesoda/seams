REQUEST_CHANGES — The plan violates FR-6, changes the wrong production failure path, omits required gates, and contains tests and stack metadata that contradict the authoritative state.

1. **blocker — Proposed Code Changes, `record_dispatch_failed` SQL; FR-6 requires `status = failed`.** The statement binds `SNAPSHOT_STATUS_DEGRADED`, a legacy value with no current writers, while the proposed test expects `SNAPSHOT_STATUS_FAILED`.

2. **blocker — Proposed Code Changes, `ON CONFLICT`; FR-6 requires a fresh `started_at` for the failed attempt.** The conflict branch does not update `started_at`, so an existing row retains the prior run's timestamp despite the method comment and stated contract.

3. **blocker — Design Decision 2; `admin.rs:snapshot_status` expects every `failed` row to carry `completed_at`.** Writing `completed_at = NULL` makes the admin reader panic; the claim that readers ignore this field on failed rows is contradicted by the context pack.

4. **blocker — Seam Boundary and `onboarding.rs` change; the cited call site is an in-progress-run failure path whose preserved counters drive the retry banner.** Replacing its `record_failed` call resets valid progress and is not the later `installation.created` dispatch-failure path named by CH-005.

5. **blocker — `tier`, `requires_human_approval`, and Tier Rationale; the locked tiers classify database state changes after a user action as Tier 3.** This plan changes the onboarding failure write, yet labels the seam Tier 2 and omits both required human approval gates.

6. **major — Discovery Summary and Key Points; the current test suite does not cover preserve-progress conflict semantics.** `failed_rerun_never_shows_prior_runs_removed_count` starts a row with zero counters and asserts only that `members_removed` remains zero; it does not fail over a completed row or prove preservation, despite CH-005 requiring that behavior to stay covered.

7. **major — Test 1 and Identified Risks; Postgres `now()` can match across adjacent transactions.** The specified test flow contains no backdating step, while the risk table claims it backdates the seeded row, so `started_at > prior.started_at` remains flaky even apart from the SQL contract failure.

8. **major — Test 3; `MAX_FAILURE_REASON_LEN` is 2000 bytes, not 1000.** A 3000-byte euro-sign reason truncates to 1998 bytes at a character boundary, contradicting the proposed `<= 1000` assertion.

9. **major — Test Plan; repository instructions require SQL cache verification after every SQL change.** The plan explicitly omits `cargo sqlx prepare --workspace -- --tests --features integration`, contrary to the runtime-query rule.

10. **major — Test Plan; the proposed integration commands do not activate the integration suite.** Direct cargo needs `--features integration`, and the changed-test gate must be `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`; without those gates the tests compile away.

11. **major — Test Plan; documentation verification is scoped to `-p tempo-db`.** The required command is `cargo doc --no-deps --workspace`, so the listed command does not satisfy the documentation gate.

12. **major — `depends_on` and Key Points; the master plan requires CH-003 to land before the CH-005 reset slice.** Declaring no dependency and calling the seam independent contradicts both that locked ordering and the plan's own stack-base dependency.

13. **major — `merge_strategy` and Dependencies; the asserted stack HEAD is wrong.** The plan names `4e7d12c9a`, but PR #2035 and the current checkout are at `4e7d21c9a`.

14. **major — Plan format; required Planned Commits table is absent.** This implementation seam defaults to one commit slot and must specify its scope, files, and runnable verification command.

15. **minor — Proposed integration tests; github_id 910007 is already assigned to `failed_rerun_never_shows_prior_runs_removed_count`.** The claim that the new IDs continue the existing sequence is false.

16. **minor — Front matter, Summary, Tier Rationale, and Seam Boundary.** The plan simultaneously says the seam has no production caller and adds only repository code plus tests, while also including and relying on an `onboarding.rs` production call-site swap.

17. **minor — `description`; seam-plan voice must be impersonal.** The opening phrase “I will add” violates the exact artifact-voice norm.
