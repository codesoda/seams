REQUEST_CHANGES — The plan violates the locked dispatch-reset boundary, specifies an upsert that cannot produce the required row shape, omits mandatory gates and verification, and has incorrect base revision and dependency declarations.

## Blockers

1. **Seam Boundary / `crates/api/src/routes/onboarding.rs:644` call-site change**: The context identifies this call site as the onboarding retry-banner path after `record_started` or partial `record_completed`, where preserved counters are shown to users. The plan calls it a never-started dispatch and switches it to reset semantics. This contradicts the documented preserve-progress contract and changes an existing retry banner to discard valid progress rather than represent a run that never started.

2. **Proposed SQL `ON CONFLICT` branch / FR-6 timestamp requirement**: The conflict update resets counters but never assigns `started_at`. On an existing row it retains the prior attempt's timestamp, directly violating FR-6 and the required fresh-timestamp contract that the plan claims to provide.

3. **Proposed SQL status binding / FR-6 and test expectations**: The insert binds `SNAPSHOT_STATUS_DEGRADED`, but FR-6 requires `status = failed` and the context pack says `degraded` is a legacy value with no current writer. The new tests expecting `SNAPSHOT_STATUS_FAILED` cannot pass against this SQL.

4. **Design Decision 2 / proposed SQL `completed_at = NULL` and admin reader panic**: The admin reader computes terminal failed-row duration using `state.completed_at.expect(...)` and will panic when rendering a failed dispatch row with the planned NULL value. The claim that readers ignore this field on failed rows contradicts the context pack.

5. **Front matter `tier`, `requires_human_approval`, and Tier Rationale**: The plan declares Tier 2 with no-human-gate auto-proceed after reviewer approval, while the master plan classifies every behavior/schema-touching area as Tier 3 and requires human approval. The database write and user-visible onboarding retry behavior changes are therefore invalid under the locked plan requirements.

## Majors

6. **Existing-test claim and Test Plan / locked CH-005 coverage**: The cited existing test with github_id 910007 calls only `record_started` followed by `record_failed` and asserts `members_removed == 0`. It neither starts from a completed run nor proves preservation of nonzero progress or `started_at`. The plan's claim that preserve-progress semantics are already pinned is contradicted by the complete test body, and leaving the test unmodified fails the locked requirement that `record_failed`'s byte-identical preserve-progress behavior remain covered.

7. **Test Plan / SQL verification obligation**: The plan declares `cargo sqlx prepare` unnecessary because the new query is runtime SQL. Repository instructions explicitly require that command after any SQL change, including runtime queries, with a zero `.sqlx` diff expected. The mandatory SQL verification is missing.

8. **Test Plan / integration test execution gates**: `cargo test -p tempo-db --test org_member_snapshot_state_integration_tests` lacks `--features integration`, and `./scripts/cargo-agent.sh test --changed` lacks `RUN_INTEGRATION=1`. The context pack says the integration tests compile away without those gates, so these commands do not execute the proposed tests or satisfy the acceptance gate.

9. **Test Plan / documentation scope**: The plan specifies `cargo doc --no-deps -p tempo-db`, but the required documentation verification is `cargo doc --no-deps --workspace`. The narrower command does not perform the prescribed workspace-level documentation check.

10. **Front matter `merge_strategy` and base SHA**: The plan names stack SHA `4e7d12c9a`, but the authoritative current HEAD is `4e7d21c9a`. The stated base revision is not the available seam-0003 head.

11. **Front matter `depends_on` and dependency declaration**: The plan declares no dependency and says the slice is independent of seam 0003, but locked ordering requires CH-003 before this reset because the reset extends CH-003's `members_removed` column and semantics. Being stacked on #2035 does not make the dependency declaration accurate.

12. **Test expectations vs repository constant**: The plan expects the multibyte reason to be stored at `≤ 1000` bytes, but `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes. A 3000-byte multibyte input capped against 2000 violates the proposed assertion.

13. **Test 1 / risk-table timestamp claim and test procedure**: The risk table claims the seeded row is backdated by a fixed interval, but the listed test steps contain no backdating operation. The context also records that adjacent transactions frequently share the same `now()` microsecond, so the stated timestamp assertion is not made deterministic by the specified test procedure.

14. **Seam-plan format / Planned Commits table**: This implementation plan has no Planned Commits table. The process format requires one row per commit slot with scope, files, and a runnable verification command.

## Minors

15. **Integration test identifiers / github_id collision**: Test 1 is assigned github_id `910007`, which already belongs to the existing `failed_rerun_never_shows_prior_runs_removed_count` test. This contradicts the stated per-test inventory convention and creates an avoidable identifier collision.

16. **Front matter and body consistency**: The tier rationale says the method has no production caller, while `expected_files` and the seam boundary describe an onboarding production caller and database state changes. The skim index does not accurately describe the submitted scope.

17. **Front matter `description` / artifact voice**: The description uses first-person voice ("I will add"), while the required seam-plan format mandates impersonal artifact voice.

18. **Identified Risks / reset-semantics row classification**: The table labels reset correctness `Agent may decide`, but status, fresh timestamp, and zero counters are locked FR-6 requirements rather than discretionary. The risk classification understates a mandatory instruction check.
