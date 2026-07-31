REQUEST_CHANGES — The plan violates the locked dispatch-failure contract, changes the wrong production path without the required gate, and specifies verification that can pass without exercising the integration suite.

1. **blocker — Proposed Code Changes / FR-6 and status constants:** The upsert binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `status = failed` and the context says `degraded` is legacy-only with no current writer. This also contradicts the proposed test assertion for `SNAPSHOT_STATUS_FAILED`.

2. **blocker — Proposed Code Changes SQL / FR-6:** The conflict branch does not update `started_at`, so an existing row retains the prior attempt's timestamp rather than receiving the fresh timestamp required by FR-6. The method's stated reset semantics and its primary acceptance test cannot hold for the completed-row case.

3. **blocker — Design Decision 2 / snapshot-row readers:** The plan writes `completed_at = NULL` for a `failed` row, while `admin.rs:snapshot_status` unconditionally expects `completed_at` for both `completed` and `failed` statuses. Reading the resulting row on the admin page will panic, contradicting the claim that readers ignore this field.

4. **blocker — Seam Boundary and `onboarding.rs` change / call-site inventory:** The plan replaces the onboarding mid-flight failure writer even though that path has already recorded progress and intentionally uses `record_failed` to preserve counters for its retry banner. Applying reset semantics there destroys the surfaced progress and is not the later `installation.created` dispatch-failure path named by CH-005.

5. **blocker — Tier Rationale and `requires_human_approval` / locked Approval Tiers:** The proposed production call-site swap changes database state after a user action, which is explicitly Tier 3, but the plan declares Tier 2 and disables human approval. Its claim that the seam has no production caller also contradicts its own proposed onboarding change.

6. **major — Discovery Summary and test scope / locked `record_failed` obligation:** The claimed existing preserve-progress coverage does not exist: `failed_rerun_never_shows_prior_runs_removed_count` only starts a row with zero counters and then fails it, rather than failing over a completed row with nonzero progress. Leaving existing tests unmodified fails the locked requirement that `record_failed`'s byte-identical preserve semantics remain covered.

7. **major — Test Plan SQL verification / `docs/web/database.md`:** The plan declares `cargo sqlx prepare` unnecessary, but repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings with an expected zero cache diff. The required SQL verification is absent.

8. **major — Test Plan integration commands / testing and root instructions:** The direct database test omits `--features integration`, and the changed-test acceptance command omits `RUN_INTEGRATION=1`. The context states that integration tests compile away without those gates, so both commands can report green without running the planned tests.

9. **major — `depends_on` and Key Points / locked sub-issue ordering:** The plan declares no dependency on seam 0003 and calls this slice independent, while the master plan requires CH-003 to land before the CH-005 reset because this operation extends CH-003's `members_removed` reset semantics. Stacking on the CH-003 branch does not make the declared dependency claim true.

10. **major — `merge_strategy` and Dependencies / stack state:** The plan identifies the stack HEAD as `4e7d12c9a`; the authoritative CH-003 branch HEAD is `4e7d21c9a`. The recorded base SHA is wrong in both locations.

11. **major — Proposed truncation test / repository constant:** The test expects the stored reason to be at most 1000 bytes, but `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes and the proposed 3000-byte euro-sign input is truncated against that constant. The stated parity test therefore asserts the wrong contract.

12. **major — Proposed timestamp test and Identified Risks / Postgres timing fact:** The enumerated test sequence contains no backdating step, while the risk table claims the completed row is backdated and marks same-tick ordering addressed. Because adjacent transactions can share a microsecond, the submitted `started_at > prior.started_at` plan remains nondeterministic even after the conflict-update omission is corrected.

13. **minor — Proposed integration tests / complete test inventory:** Github ID `910007` is already used by `failed_rerun_never_shows_prior_runs_removed_count`, contrary to the claim that the new IDs continue the sequence. The first unused sequential ID is not the one assigned to test 1.

14. **minor — Test Plan documentation command / `docs/web/documentation.md`:** The plan runs `cargo doc --no-deps -p tempo-db`, while the repository's required verification command is `cargo doc --no-deps --workspace`. The proposed command does not provide the mandated workspace-level evidence.

15. **minor — Front-matter `description` / seam-plan format:** The description uses first-person voice (`I will add`, `I land`) despite the exact process rule that seam artifacts use impersonal voice. The skim index therefore violates the required plan format.
