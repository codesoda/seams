REQUEST_CHANGES — The plan violates the locked dispatch-reset boundary, specifies an upsert that cannot produce the required row shape, and omits mandatory gates and verification.

1. **blocker — Seam Boundary / `crates/api/src/routes/onboarding.rs`:** The context pack says this path handles an in-progress run and deliberately surfaces preserved counters, while the plan calls it a never-started dispatch and switches it to reset semantics. This changes an existing retry banner to discard valid progress and is not the later `installation.created` dispatch-failure path.

2. **blocker — Proposed Code Changes, conflict SQL / FR-6:** The `ON CONFLICT` branch never assigns `started_at`, so an existing row retains the prior run's timestamp. The required fresh timestamp is therefore absent in the exact prior-completed-run case FR-6 targets.

3. **blocker — Proposed Code Changes, binds / status constants:** The plan binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `failed` and the context pack says `degraded` is legacy with no current writer. This also directly contradicts all three proposed tests' expected failed shape.

4. **blocker — Design Decision 2 / admin reader invariant:** The plan writes `completed_at = NULL` for a terminal failed row, but `admin.rs:snapshot_status` unconditionally expects `completed_at` for `failed` and will panic while rendering that row. The claim that readers ignore this field on failed rows is contradicted by the context pack.

5. **blocker — `tier`, `requires_human_approval`, and Tier Rationale:** The locked tiers make every behavior-touching area in this epic Tier 3, and the proposed onboarding call-site swap changes database state after a user action. Tier 2, `requires_human_approval: false`, auto-proceed after reviewer approval, and deferral of the human gates all violate the required plan and report approval process.

6. **major — Existing-test claim and Test Plan / locked CH-005 coverage:** The existing `failed_rerun_never_shows_prior_runs_removed_count` body is `record_started` followed by `record_failed`; it neither starts from a completed run nor proves preservation of nonzero progress or `started_at`. The plan's claim that preserve semantics are already pinned is false, and leaving existing tests unmodified fails the locked requirement that `record_failed`'s byte-identical preserve-progress behavior remain covered.

7. **major — Test Plan, SQL verification:** The plan says runtime SQL makes `cargo sqlx prepare` unnecessary, but repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after any SQL change, including runtime query strings, with a zero `.sqlx` diff expected. The mandatory SQL verification is missing.

8. **major — Test Plan, integration commands:** `cargo test -p tempo-db --test org_member_snapshot_state_integration_tests` lacks `--features integration`, and `./scripts/cargo-agent.sh test --changed` lacks `RUN_INTEGRATION=1`. The context pack says the integration tests compile away without those gates, so these commands do not execute the proposed tests or satisfy the acceptance gate.

9. **major — Test Plan, documentation command:** `cargo doc --no-deps -p tempo-db` does not match the required `cargo doc --no-deps --workspace`. The stated verification omits the repository-mandated workspace documentation check.

10. **major — Front matter `merge_strategy` and Dependencies:** Both locations name stack SHA `4e7d12c9a`, while the authoritative PR #2035/current HEAD SHA is `4e7d21c9a`. The plan identifies the wrong base revision for the stacked seam.

11. **major — Front matter `depends_on` and key point 2:** The plan declares no dependency and says the slice is independent of seam 0003, but locked ordering requires CH-003 before this reset because the reset extends CH-003's `members_removed` column and semantics. Being stacked on #2035 does not make the dependency declaration accurate.

12. **major — Proposed truncation test / repository constant:** The test expects a stored reason of at most 1000 bytes, but `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes. A 3000-byte multibyte input is capped against 2000, so the proposed assertion encodes the wrong contract.

13. **major — Seam-plan format / Planned Commits:** This implementation plan has no Planned Commits table. The format requires one row per commit slot, and the absent `commit_slots` field defaults this plan to one required slot with scope, files, and a runnable verification command.

14. **minor — Proposed test 1 and Identified Risks:** The test specification says to capture the completed state and then call the new method, while the risk table says the seeded row is backdated by a fixed interval; that backdating step appears nowhere in the test procedure. As written, the timing claim is internally inconsistent, and the context pack specifically warns that adjacent `now()` values can be equal.

15. **minor — Proposed tests / fixture identifiers:** Test 1 reuses github_id `910007`, which already belongs to `failed_rerun_never_shows_prior_runs_removed_count`, despite the plan claiming to continue the sequence. The proposed IDs do not follow the stated per-test inventory convention.

16. **minor — Front matter and body consistency:** The tier rationale says the method has no production caller, and the summary describes only a repository method plus tests, while `expected_files` and the seam boundary add an onboarding production caller. The skim index does not accurately describe the submitted scope.

17. **minor — Front matter `description` / artifact voice:** The description begins “I will add,” while the required seam-plan voice is impersonal. This violates the repository's artifact format.

18. **minor — Identified Risks, reset-semantics row:** The table labels reset correctness `Agent may decide`, but status, fresh timestamp, and zero counters are locked FR-6 requirements rather than agent-discretionary decisions. The risk classification understates a mandatory instruction check.
