REQUEST_CHANGES — The plan violates the locked state contract, changes the wrong production caller, applies the wrong approval tier, and omits required verification.

1. **blocker — Proposed Code Changes / FR-6:** The conflict branch never assigns `started_at = EXCLUDED.started_at`, so an existing row retains the prior run's timestamp instead of receiving the required fresh failed-attempt timestamp. This directly violates FR-6 for the completed-row case the seam exists to fix.

2. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs` / call-site inventory:** The plan switches onboarding's in-progress worker failure from `record_failed` to reset semantics, but the context pack requires that call site to keep `record_failed`; only the `installation.created` dispatch path uses the new operation in the next slice. The swap would erase progress that the locked preserve contract requires.

3. **blocker — `tier`, `requires_human_approval`, and Tier Rationale / locked Approval Tiers:** This durable-state semantics seam is Tier 3 and requires human approval even before it has a production caller. Declaring Tier 2, auto-proceeding, and setting `requires_human_approval: false` bypass the mandatory pre-implementation and pre-commit gates.

4. **major — Design Decision 2 and proposed SQL / repository reader contract:** The plan writes `completed_at = NULL` for a terminal `failed` row, while every existing failed writer stamps `now()` and readers expect failed rows to have a completion timestamp. The claim that readers ignore this field is contradicted by the context pack, and the proposal creates an unsupported durable shape.

5. **major — Discovery Summary and test scope / existing-test inventory:** The claim that `failed_rerun_never_shows_prior_runs_removed_count` pins preserve-progress behavior over a completed row is false; it calls `record_started` immediately before `record_failed`, so both counters are already zero. Omitting a completed-row contrast test leaves the locked byte-identical preserve semantics unpinned.

6. **major — Test Plan commands 2 and 4 / integration-test norms:** `cargo test -p tempo-db --test org_member_snapshot_state_integration_tests` lacks `--features integration`, and the acceptance command lacks the required `RUN_INTEGRATION=1`. The integration tests can compile away and be silently skipped, so these commands do not verify the planned behavior.

7. **major — Test Plan SQLx omission / `docs/web/database.md`:** The plan declares `cargo sqlx prepare` unnecessary because the new statement uses runtime `sqlx::query`, but repository policy requires `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings. A zero `.sqlx` diff must be verified rather than assumed.

8. **major — Proposed test 1 versus Identified Risks / Postgres timestamp behavior:** The specified test sequence captures the completed row and immediately dispatches, yet only the risk table claims the seeded timestamp will be backdated and no backdating step appears in the test specification. Without the required deliberate backdate, `started_at > prior.started_at` can be flaky for adjacent writes.

9. **major — Proposed test 3 / `MAX_FAILURE_REASON_LEN`:** The test expects the stored reason to be at most 1000 bytes, but the exact repository limit reused by the method is 2000 bytes. A correct implementation can therefore fail the planned test, and the asserted contract is wrong.

10. **major — `depends_on` and key point 2 / locked sub-issue ordering:** The plan says this seam is independent of seam 0003 and sets `depends_on: []`, but CH-003 must land first because this reset extends its `members_removed` semantics. The dependency metadata contradicts both the locked ordering and the stated stacked base.

11. **major — `merge_strategy` and Dependencies / stack ledger:** Both locations name base SHA `4e7d12c9a`, while PR #2035 and the current stack HEAD are exactly `4e7d21c9a`. The plan identifies the wrong commit as its stack base.

12. **minor — Proposed integration-test IDs / suite inventory:** Test 1 reuses github_id 910007, which is already assigned to the newest existing test; new IDs must start at 910008. Three new tests therefore require 910008 through 910010.

13. **minor — Explicit non-scope for `record_failed` doc comments / repository excerpt:** The plan promises to leave `record_failed`'s doc comment untouched even though its forward pointer says CH-005 will add the operation this seam adds. Leaving that comment unchanged makes the touched repository documentation stale rather than resolving the expected pointer.

14. **minor — Test Plan command 3 / documentation verification norm:** `cargo doc --no-deps -p tempo-db` narrows verification to one package, while the repository verification command is `cargo doc --no-deps --workspace`. The planned command does not satisfy the documented workspace check.

15. **minor — Front-matter `description` / seam-plan format:** The description uses first-person voice (`I will`, `I land`) despite the exact format norm requiring impersonal artifact voice.
