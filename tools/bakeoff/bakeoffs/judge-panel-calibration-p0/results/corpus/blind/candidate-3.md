REQUEST_CHANGES — The plan bypasses a locked human gate, changes the wrong production path, and specifies a reset operation that violates the required row contract.

1. **blocker — Front matter `tier`, `tier_rationale`, and `requires_human_approval`, against Approval Tiers.** The pack classifies every behavior/schema-touching area of this epic as Tier 3 with human approval before implementation and commit; Tier 2, `false`, and auto-proceed are forbidden, independently of the plan’s contradictory production call-site change.

2. **blocker — Discovery Summary, Seam Boundary, and `crates/api/src/routes/onboarding.rs`, against the call-site inventory.** `onboarding.rs:644` handles an in-progress run and preserves counters for the retry banner, not a dispatch that never started; swapping it to reset semantics destroys the displayed progress and changes production behavior outside the reset-only slice.

3. **blocker — Proposed SQL bind, against FR-6 and the status-constant inventory.** The method binds `SNAPSHOT_STATUS_DEGRADED`, while FR-6 requires `failed` and the pack says no current writer produces the legacy `degraded` value; the prescribed implementation also contradicts its test assertion of `SNAPSHOT_STATUS_FAILED`.

4. **blocker — Proposed SQL `ON CONFLICT` clause, against FR-6.** The conflict update omits `started_at`, so an existing row retains the prior run’s timestamp instead of receiving a fresh timestamp for the failed dispatch; the method’s rustdoc and first proposed test therefore contradict the SQL.

5. **blocker — Design Decision 2 and proposed `completed_at = NULL`, against `admin.rs:snapshot_status`.** The admin reader unconditionally expects `completed_at` for every `failed` row, so the claim that readers ignore this field is false and the proposed row can panic the admin page.

6. **major — Discovery Summary and test scope, against the complete existing-test bodies and CH-005’s locked coverage obligation.** `failed_rerun_never_shows_prior_runs_removed_count` starts a zero-progress row and asserts only that `members_removed` remains zero; it does not pin preservation of a completed run’s nonzero progress or `started_at`, leaving the required byte-identical preserve semantics uncovered.

7. **major — Test Plan commands 2 and 4, against the integration-test gates.** The direct command omits `--features integration`, and the cargo-agent acceptance command omits `RUN_INTEGRATION=1`, so both can compile away the integration suite and report success without running the new tests.

8. **major — Test Plan SQL-preparation exclusion, against `docs/web/database.md`.** Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings with an expected zero diff; declaring preparation unnecessary omits a mandatory check.

9. **major — Proposed test `record_dispatch_failed_truncates_oversized_multibyte_reason`, against `MAX_FAILURE_REASON_LEN = 2000`.** The specified 3,000-byte input is truncated to at most 2,000 bytes, not 1,000, so the `≤ 1000 bytes` assertion is incompatible with the reused constant and the planned test cannot pass as written.

10. **major — Proposed test 1 and Identified Risks, against the Postgres clock note.** The test steps compare adjacent DB-clock timestamps without backdating, while the risk table claims the seeded row is backdated; the omitted operation leaves the strict `started_at > prior.started_at` assertion vulnerable to equal microsecond timestamps even after the reset semantics are corrected.

11. **major — `depends_on`, key points, Production Deploy Safety, and Dependencies, against locked sub-issue ordering.** CH-003 must land before this reset because the reset extends its `members_removed` semantics, so `depends_on: []`, “independent of seam 0003,” and “no deploy-ordering constraint” misstate a mandatory dependency.

12. **major — `merge_strategy` and Dependencies SHA, against stack/ledger state.** Both name `4e7d12c9a`, but PR #2035 and the current checkout are exactly `4e7d21c9a`, so the plan identifies the wrong stack base.

13. **major — Missing `Planned Commits` section, against the seam-plan format.** This implementation plan has the default one commit slot but provides no required table containing its scope, files, and runnable verification command.

14. **major — Front-matter `summary`, `key_points`, and `tier_rationale`, against `expected_files` and the Seam Boundary.** The skim index says the seam adds only a method and tests with no production caller, while the same artifact includes and changes `onboarding.rs`; the authoritative index is internally false about the submitted scope.

15. **minor — Proposed integration-test identifiers, against the complete test inventory.** Github ID `910007` is already assigned to `failed_rerun_never_shows_prior_runs_removed_count`, so the claimed continuation of sequential IDs starts with a duplicate.

16. **minor — Test Plan command 3, against `docs/web/documentation.md`.** The required documentation verification is `cargo doc --no-deps --workspace`, not the package-only `cargo doc --no-deps -p tempo-db` command listed here.

17. **minor — Front-matter `description`, against the impersonal artifact-voice rule.** “I will add” violates the required impersonal seam-plan voice.
