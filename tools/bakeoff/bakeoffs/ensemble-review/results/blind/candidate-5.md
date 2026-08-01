REQUEST_CHANGES — The plan violates the locked dispatch-failure boundary, FR-6 row contract, Tier 3 gate, and required verification/process obligations.

1. **blocker — `crates/api/src/routes/onboarding.rs` change; context pack call-site inventory and CH-005 locked decision:** The proposed swap resets an in-progress onboarding run whose preserved counters drive the retry banner; the reset operation must land before the later `installation.created` handler switch. This would erase real progress in production and is not an equivalent failure write.

2. **blocker — `record_dispatch_failed` conflict SQL; FR-6:** The `ON CONFLICT` branch never assigns `started_at`, so an existing row retains the prior run's timestamp. The operation therefore fails the required fresh-attempt timestamp contract on the exact prior-row case it is intended to fix.

3. **blocker — Design Decision 2 and proposed SQL; `admin.rs:snapshot_status` reader contract:** The plan writes `completed_at = NULL` with a terminal `failed` status, while the admin reader unconditionally expects `completed_at` for failed rows. Surfacing such a row can panic, and the claim that readers ignore this field is contradicted by the context pack.

4. **blocker — proposed bind list and test expectations; FR-6 and status constants:** The SQL binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `failed` and the proposed tests assert `SNAPSHOT_STATUS_FAILED`. `degraded` is a legacy read-only value with no current writer, so the implementation and acceptance assertions cannot agree.

5. **blocker — `tier`, `requires_human_approval`, and Tier Rationale; locked Approval Tiers:** This seam changes the database after a user action and changes a production call site in a behavior-touching epic area, which is unconditionally Tier 3. `tier: 2`, `requires_human_approval: false`, and auto-proceed omit both mandatory human approval gates.

6. **major — Discovery Summary and test scope; CH-005 test obligation and complete test inventory:** The existing `failed_rerun_never_shows_prior_runs_removed_count` test does not seed a completed run or nonzero progress and only asserts a zero removed count, so it does not pin preserve-progress conflict semantics. Leaving existing tests untouched fails the locked requirement that `record_failed`'s byte-identical preserve behavior remain covered.

7. **major — `depends_on`, key point 2, and Dependencies; locked sub-issue ordering:** The plan declares no seam dependency and calls the slice independent of seam 0003, but CH-003 must land first because this reset extends its `members_removed` semantics. Naming a stack base does not resolve the contradictory dependency metadata.

8. **major — `merge_strategy` and Dependencies SHA; stack/ledger state:** Both sections name `4e7d12c9a`, but PR #2035 and the current checkout are exactly `4e7d21c9a`. The submitted stack identity is invalid.

9. **major — integration test IDs; complete current test inventory:** Proposed test 1 reuses github_id `910007`, which already belongs to `failed_rerun_never_shows_prior_runs_removed_count`. This violates the suite's sequential unique-ID convention and can create fixture collisions.

10. **major — proposed test 1 and Identified Risks; Postgres timing note:** The specified test sequence only captures the completed state and then asserts `started_at > prior.started_at`; it does not include the risk table's claimed fixed-interval backdating. Adjacent transactions can share a microsecond on CI, so the submitted assertion remains flaky, and the risk status is unsupported by the code plan.

11. **major — reason-hygiene test and repository constants:** The test expects a stored reason of at most 1000 bytes, but `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes. Reusing the existing helper and constant cannot satisfy the stated assertion for the 3000-byte input.

12. **major — Test Plan SQLx omission; `docs/web/database.md`:** The plan says runtime `sqlx::query` needs no SQLx re-verification. Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings, with a zero `.sqlx` diff expected.

13. **major — Test Plan integration commands; `docs/web/testing.md` and root `AGENTS.md`:** The direct database test omits `--features integration`, so the suite compiles away, and the changed-test gate omits `RUN_INTEGRATION=1`. Neither command exercises the new integration behavior required for acceptance.

14. **major — plan structure; seam-plan format norm:** This implementation plan has no Planned Commits table. The format requires one row per commit slot, including scope, files, and a runnable verification command; the absent `commit_slots` field defaults to one rather than removing that obligation.

15. **major — front-matter summary/key points and seam boundary:** The front matter says the addition is inert, has no production caller, changes only a method and tests, and has no seam dependency, while `expected_files` and the body add a production onboarding caller stacked on CH-003. The skim index therefore misstates both review scope and deployment behavior.

16. **minor — Test Plan documentation command; `docs/web/documentation.md`:** `cargo doc --no-deps -p tempo-db` is not the required `cargo doc --no-deps --workspace` verification. The narrower command does not satisfy the documented touched-function check.

17. **minor — front-matter `description`; seam-plan voice norm:** The description begins “I will,” although seam-plan prose must be impersonal. This violates the required artifact voice.
