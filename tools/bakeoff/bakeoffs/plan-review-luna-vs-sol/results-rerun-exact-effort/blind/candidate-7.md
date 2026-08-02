REQUEST_CHANGES — The proposed SQL violates FR-6, the call-site swap corrupts in-progress state, and the plan omits mandatory gates and verification.

1. **blocker — Proposed Code Changes / `org_member_snapshot_state.rs`:** The conflict branch never assigns `started_at`, so an existing row retains the prior run's timestamp, and the method binds legacy `SNAPSHOT_STATUS_DEGRADED` although FR-6 requires `failed` and no current writer may produce `degraded`. This violates two required row fields and contradicts the proposed tests' `SNAPSHOT_STATUS_FAILED` and fresh-timestamp assertions.

2. **blocker — Design Decisions 2 / context-pack admin reader:** The plan writes `completed_at = NULL` while `admin.rs:snapshot_status` unconditionally expects `completed_at` for every `failed` row. Reading a dispatch-failure row on the admin page will panic, contrary to the plan's false claim that readers ignore this field.

3. **blocker — Seam Boundary and `onboarding.rs` change / context-pack call-site inventory:** `onboarding.rs:644` handles a run that already recorded progress and relies on `record_failed` preserving that progress for the retry banner; replacing it with the reset operation erases valid counters. The locked ordering calls for the reset to land alone before the later `installation.created` handler switch, and that handler currently has no snapshot-state failure write.

4. **major — `tier`, `requires_human_approval`, Tier Rationale / master-plan Approval Tiers:** The master plan classifies every behavior/schema-touching area of this epic as Tier 3, and the proposed onboarding swap also changes the database after a user action. Tier 2, auto-proceed, and `requires_human_approval: false` therefore bypass both required human gates; the front matter also says there is no production caller while the body adds one.

5. **major — `depends_on`, `merge_strategy`, Dependencies / context-pack ordering and stack state:** CH-003 must land before this reset slice, yet `depends_on` is empty and the plan calls the slice independent of seam 0003. The asserted base/current HEAD `4e7d12c9a` is also wrong; the exact CH-003 head is `4e7d21c9a`.

6. **major — Discovery Summary and test scope / locked preserve-semantics obligation:** The existing `failed_rerun_never_shows_prior_runs_removed_count` test starts a run, fails it, and only observes an already-zero removed count; it does not cover a completed row or prove preservation of `started_at` or either nonzero counter. Leaving existing tests unmodified fails the locked requirement that `record_failed`'s byte-identical preserve-progress semantics remain covered.

7. **major — Test Plan commands 2 and 4 / repository testing rules:** The direct DB test lacks `--features integration`, and the changed-test wrapper lacks `RUN_INTEGRATION=1`; the context pack states that these tests compile away without those gates. The listed acceptance verification therefore does not execute the integration suite.

8. **major — Test Plan SQLx omission / `docs/web/database.md`:** The plan declares `cargo sqlx prepare` unnecessary because the query is runtime SQL, but repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings with an expected zero cache diff. A mandatory SQL verification is absent.

9. **major — Proposed test 1 versus Identified Risks:** The test specification only captures the completed state before invoking the new method, while the risk table claims it backdates that row by a fixed interval. With adjacent transactions able to share a microsecond, the submitted `started_at > prior.started_at` procedure is flaky even after the production timestamp reset is corrected.

10. **major — Proposed test 3 / repository constant:** The test requires an oversized reason to be at most 1000 bytes, but `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes and the method is specified to reuse it. The asserted limit neither tests parity with `record_failed` nor matches the proposed implementation.

11. **major — Missing Planned Commits section / seam-plan format:** Every implementation seam plan requires a Planned Commits table with scope, files, and a runnable verification command for each commit slot. No such table is present; the absent `commit_slots` field defaults this plan to one required slot.

12. **minor — Test Plan command 3 / documentation instructions:** `cargo doc --no-deps -p tempo-db` does not satisfy the required `cargo doc --no-deps --workspace` verification for touched doc comments.

13. **minor — Proposed integration-test identifiers / complete test inventory:** Github ID 910007 is already used by `failed_rerun_never_shows_prior_runs_removed_count`, so the new sequence does not continue from the existing inventory as claimed.

14. **minor — Front-matter `description` / seam-plan voice rule:** The description uses first-person “I will” even though artifact voice is required to be impersonal.

15. **minor — Design Decisions 1 / context-pack call-site inventory:** The plan cites the onboarding call site as line 634 in its mode-parameter analysis, while the authoritative location is line 644.
