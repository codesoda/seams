REQUEST_CHANGES — The plan violates locked state semantics, approval gates, caller boundaries, and required verification.

1. **blocker — Front matter `tier`, `requires_human_approval`, and Tier Rationale:** The master plan assigns every behavior/schema-touching area Tier 3 and explicitly says that defining durable-state semantics without a production caller does not lower the tier. Tier 2, `requires_human_approval: false`, and auto-proceed omit both mandatory human gates.

2. **blocker — Proposed SQL `ON CONFLICT` branch vs FR-6:** The conflict update does not write `started_at`, so dispatch failure over an existing row retains the prior run's timestamp. This directly violates the requirement for a fresh `started_at` belonging to the failed attempt.

3. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs` change:** The context identifies this call as an in-progress worker failure that must keep using `record_failed`; dispatch-failure wiring belongs to `webhooks.rs` in the next slice. Replacing it with reset semantics would erase valid in-progress counters and changes production behavior in the wrong seam.

4. **major — Design Decision 2 and proposed SQL vs repository reader contract:** The plan writes `completed_at = NULL`, but all failed writers stamp `now()` and readers treat failed rows as terminal with `completed_at` set. The claim that readers ignore this field is contradicted by the context, and the proposal creates an unsupported durable row shape.

5. **major — Discovery Summary and test scope:** The plan claims `failed_rerun_never_shows_prior_runs_removed_count` pins preserve-over-completed semantics, but both existing failure tests call `record_started` immediately before `record_failed` and therefore preserve only already-zero counters. Omitting a contrast test leaves the locked byte-identical preserve-progress contract unpinned.

6. **major — Test Plan verification commands 2 and 4:** The direct integration-test command lacks `--features integration`, and the acceptance command lacks `RUN_INTEGRATION=1`. The context says these tests otherwise compile away and are silently skipped, so both commands can report green without exercising the suite.

7. **major — Test Plan `.sqlx` decision:** Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after any SQL change, including runtime query strings with an expected zero diff. Declaring preparation unnecessary violates the mandatory SQL verification process.

8. **major — Proposed test 1 and Identified Risks:** The specified sequence captures a completed row and immediately performs the dispatch-failure write, while the risk table claims the seeded timestamp is deliberately backdated without specifying such an operation. The context says adjacent writes cannot support a freshness comparison, so the planned `started_at > prior.started_at` assertion is nondeterministic as written.

9. **major — Proposed truncation test vs `MAX_FAILURE_REASON_LEN`:** The repository cap is exactly 2000 bytes, but the test asserts a reason produced from 3000 bytes is at most 1000 bytes. That expectation contradicts the reused constant and would reject the specified implementation.

10. **major — Front matter `depends_on` and key point 2:** The master-plan ordering requires CH-003 to land before this reset slice because this work extends CH-003's `members_removed` semantics. `depends_on: []` and the claim of independence contradict both that requirement and the plan's own stack-on-PR-#2035 strategy.

11. **major — `merge_strategy` and Dependencies SHA:** Both name `4e7d12c9a`, while the authoritative CH-003 stack HEAD is `4e7d21c9a`. The plan therefore identifies the wrong implementation base and current checkout.

12. **minor — Seam Boundary doc-comment non-scope:** The existing `record_failed` comment says CH-005 will add the reset, and the context says this seam is expected to resolve that forward pointer. Promising to leave the comment untouched makes touched-file documentation stale after the method is added.

13. **minor — Test Plan documentation command:** The required verification is `cargo doc --no-deps --workspace`, but the plan limits it to `-p tempo-db`. The proposed command does not satisfy the repository-wide documentation gate.

14. **minor — Proposed integration-test identifiers:** `910007` is already used by the newest existing test, and new tests must continue from `910008`. Test 1 violates the suite's exact identifier sequence and shifts all three planned assignments.

15. **minor — Front matter `description`:** The description uses first-person voice (`I will`), while the seam-plan format requires impersonal artifact voice.
