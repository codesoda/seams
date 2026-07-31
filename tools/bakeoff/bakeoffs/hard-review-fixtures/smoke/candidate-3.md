REQUEST_CHANGES — The plan violates FR-6, breaks an existing preserved-progress path, and omits mandatory Tier 3 and verification gates.

1. **blocker — Proposed Code Changes (`record_dispatch_failed`) / FR-6:** The conflict branch does not assign `started_at`, so an existing row retains the prior attempt's timestamp instead of receiving the fresh failed-attempt timestamp required by FR-6. The method therefore fails its core contract for the prior-completed-run case.

2. **blocker — Proposed Code Changes (`record_dispatch_failed`) / status constants and FR-6:** The method binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `status = failed` and the context states that no current writer produces the legacy degraded value. The proposed tests expect `SNAPSHOT_STATUS_FAILED`, so the plan's implementation and tests are mutually inconsistent.

3. **blocker — Design Decisions §2 / `snapshot_status` reader:** The plan writes `completed_at = NULL` for a failed row and claims readers ignore that field, but the admin reader unconditionally expects `completed_at` for every failed row. Reading such a row can panic, including after the proposed production call-site swap.

4. **blocker — Seam Boundary and `onboarding.rs` change / recorded call-site semantics:** `onboarding.rs:644` handles an in-progress run whose counters are intentionally preserved for the retry banner; replacing its `record_failed` call with the reset operation erases that progress. The locked ordering calls for the reset repository slice before the later `installation.created` handler switch, not conversion of this worker-failure path.

5. **blocker — `tier`, `requires_human_approval`, and Tier Rationale / locked Approval Tiers:** The plan assigns Tier 2 and disables human approval even though every behavior/schema-touching area in the epic is locked to Tier 3, and this seam changes database state after the onboarding user action. Its rationale also says the method has no production caller while the same plan adds one.

6. **major — Discovery Summary and test scope / locked preserve-progress coverage:** The plan says `failed_rerun_never_shows_prior_runs_removed_count` covers a completed row and pins preserve semantics, but the authoritative body starts a run, fails it, and only observes a zero counter. Leaving all existing tests unchanged does not cover `record_failed` preserving nonzero progress as the locked decision requires.

7. **major — Test 1 and Identified Risks / PostgreSQL clock behavior:** The specified test compares adjacent DB-clock timestamps, while the context records that adjacent transactions frequently share a microsecond. The risk table claims the prior row is backdated, but no such step appears in the proposed test sequence, making the stated test nondeterministic even if the timestamp update were correct.

8. **major — Test Plan integration commands / testing instructions:** The direct integration-test command omits `--features integration`, and the changed-test wrapper omits `RUN_INTEGRATION=1`. The context states that the integration tests compile away without those gates, so these commands do not verify the new tests.

9. **major — Test Plan SQL verification / database instructions:** The plan explicitly omits `cargo sqlx prepare` because the query is runtime SQL, but repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings with an expected zero cache diff. A mandatory verification gate is absent.

10. **major — Test 3 / `MAX_FAILURE_REASON_LEN`:** The test expects a 3,000-byte multibyte reason to be stored at no more than 1,000 bytes, but the authoritative limit is 2,000 bytes. The proposed parity test therefore asserts the wrong contract and conflicts with reuse of the existing helper and constant.

11. **major — `merge_strategy` and Dependencies / stack ledger:** Both sections identify stack HEAD as `4e7d12c9a`, while the authoritative PR #2035 head is `4e7d21c9a`. The plan targets the wrong base revision.

12. **major — `depends_on` and Key Points / sub-issue ordering:** The plan declares no dependency and calls the slice independent of seam 0003, but the locked ordering requires CH-003 to land before this reset because it extends CH-003's `members_removed` semantics. This also contradicts the plan's own stacked-PR base.

13. **major — Missing Planned Commits section / seam-plan format:** The implementation plan contains no Planned Commits table, although every implementation seam plan requires one commit-slot row with scope, files, and a runnable verification command. The omitted `commit_slots` field defaults to one and does not remove that obligation.

14. **minor — Test Plan documentation command / documentation instructions:** The plan runs `cargo doc --no-deps -p tempo-db`, while the required touched-doc verification is `cargo doc --no-deps --workspace`. The proposed command does not satisfy the repository-wide documentation gate.

15. **minor — Proposed integration-test identifiers / complete test inventory:** Test 1 reuses github_id `910007`, which already belongs to `failed_rerun_never_shows_prior_runs_removed_count`, despite claiming to continue the sequence. The three proposed identifiers are not the stated sequential continuation of the authoritative inventory.

16. **minor — Front-matter `description` / seam-plan voice rule:** The description uses first-person phrases (`I will add`, `I land`). Seam-plan format requires impersonal artifact voice.
